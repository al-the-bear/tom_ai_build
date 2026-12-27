/* spec_embedded — implementation of the content definition, the block finder
 * and the checks. See spec_embedded.h; a faithful port of the Dart
 * `spec_embedded.dart` (SpecEmbeddedContent.fromDocSpecs,
 * findEmbeddedYamlBlock, checkEmbeddedYaml, checkEmbeddedValue). The YAML
 * reader is spec_embedded_yaml.c. */
#include "spec_embedded.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "som_util.h"

/* ---- the content definition ---------------------------------------------- */

static char *se_trim(const char *s) {
  size_t start = 0, end = strlen(s);
  while (start < end && (s[start] == ' ' || s[start] == '\t' ||
                         s[start] == '\n' || s[start] == '\r'))
    start++;
  while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' ||
                         s[end - 1] == '\n' || s[end - 1] == '\r'))
    end--;
  return som_strdup_n(s + start, end - start);
}

void spec_embedded_content_init(SpecEmbeddedContent *c, const char *media_type,
                                const char *schema, const char *shape,
                                const char *item_key) {
  c->media_type = som_strdup(media_type != NULL ? media_type : "");
  c->schema = som_strdup(schema != NULL ? schema : "");
  c->shape = som_strdup(shape != NULL && shape[0] != '\0' ? shape : "value");
  c->item_key = som_strdup(item_key != NULL ? item_key : "");
}

void spec_embedded_content_free(SpecEmbeddedContent *c) {
  if (c == NULL)
    return;
  free(c->media_type);
  free(c->schema);
  free(c->shape);
  free(c->item_key);
  c->media_type = c->schema = c->shape = c->item_key = NULL;
}

/* Whether a plain scalar's text reads as something other than a string under
 * the YAML 1.2 core schema (null, a boolean or a number). */
static int se_core_non_string(const char *s) {
  static const char *const words[] = {
      "~",     "null",  "Null",  "NULL", "true", "True",  "TRUE",  "false",
      "False", "FALSE", ".inf",  ".Inf", ".INF", "-.inf", "-.Inf", "-.INF",
      "+.inf", "+.Inf", "+.INF", ".nan", ".NaN", ".NAN",  NULL};
  for (size_t i = 0; words[i] != NULL; i++) {
    if (strcmp(words[i], s) == 0)
      return 1;
  }
  /* a number: [-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)? */
  const char *p = s;
  if (*p == '-' || *p == '+')
    p++;
  int digits = 0;
  while (*p >= '0' && *p <= '9') {
    p++;
    digits++;
  }
  if (*p == '.') {
    p++;
    int frac = 0;
    while (*p >= '0' && *p <= '9') {
      p++;
      frac++;
    }
    if (digits == 0 && frac == 0)
      return 0;
  } else if (digits == 0) {
    return 0;
  }
  if (*p == 'e' || *p == 'E') {
    p++;
    if (*p == '-' || *p == '+')
      p++;
    if (!(*p >= '0' && *p <= '9'))
      return 0;
    while (*p >= '0' && *p <= '9')
      p++;
  }
  return *p == '\0';
}

/* Whether a YAML value of the schema reader is a null (an empty value). */
static int se_yaml_is_null(const YamlValue *v) {
  if (v == NULL || v->type == YAML_NULL)
    return 1;
  if (v->type == YAML_MAP && v->plain && v->as.map.len == 0)
    return 1;
  if (v->type == YAML_STR && v->plain &&
      (strcmp(v->as.str, "~") == 0 || strcmp(v->as.str, "null") == 0 ||
       strcmp(v->as.str, "Null") == 0 || strcmp(v->as.str, "NULL") == 0))
    return 1;
  return 0;
}

/* The string a YAML value of the schema reader is, as the core schema reads
 * it; NULL when it is no string. */
static const char *se_yaml_string(const YamlValue *v) {
  if (v == NULL || v->type != YAML_STR)
    return NULL;
  if (v->plain && se_core_non_string(v->as.str))
    return NULL;
  return v->as.str;
}

static int se_content_fail(const char *type_name, const char *message,
                           char **err) {
  if (err != NULL) {
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "Section type '");
    som_buf_puts(&b, type_name);
    som_buf_puts(&b, "': content: ");
    som_buf_puts(&b, message);
    *err = som_buf_take(&b);
  }
  return 0;
}

int spec_embedded_content_from_docspecs(const char *type_name,
                                        const YamlValue *yaml,
                                        SpecEmbeddedContent *out, char **err) {
  static const char *const keys[] = {"media-type", "schema", "shape",
                                     "item-key", NULL};
  SomStrList unknown;
  som_strlist_init(&unknown);
  for (size_t i = 0;
       yaml != NULL && yaml->type == YAML_MAP && i < yaml->as.map.len; i++) {
    const char *k = yaml->as.map.entries[i].key;
    int known = 0;
    for (size_t j = 0; keys[j] != NULL; j++)
      known = known || strcmp(keys[j], k) == 0;
    if (!known) {
      SomBuf q;
      som_buf_init(&q);
      som_buf_putc(&q, '\'');
      som_buf_puts(&q, k);
      som_buf_putc(&q, '\'');
      som_strlist_push(&unknown, som_buf_take(&q));
    }
  }
  if (unknown.len > 0) {
    char *joined = som_strlist_join(&unknown, ", ");
    SomBuf m;
    som_buf_init(&m);
    som_buf_puts(&m, unknown.len == 1 ? "unknown key " : "unknown keys ");
    som_buf_puts(&m, joined);
    som_buf_puts(&m, " (known: media-type, schema, shape, item-key)");
    char *message = som_buf_take(&m);
    se_content_fail(type_name, message, err);
    free(message);
    free(joined);
    som_strlist_free(&unknown);
    return 0;
  }
  som_strlist_free(&unknown);

  char *required[2] = {NULL, NULL};
  static const char *const required_keys[] = {"media-type", "schema"};
  for (int i = 0; i < 2; i++) {
    const char *value = se_yaml_string(yaml_get(yaml, required_keys[i]));
    char *trimmed = value != NULL ? se_trim(value) : NULL;
    if (trimmed == NULL || trimmed[0] == '\0') {
      free(trimmed);
      free(required[0]);
      SomBuf m;
      som_buf_init(&m);
      som_buf_putc(&m, '\'');
      som_buf_puts(&m, required_keys[i]);
      som_buf_puts(&m, "' is required and must be a string");
      char *message = som_buf_take(&m);
      se_content_fail(type_name, message, err);
      free(message);
      return 0;
    }
    required[i] = trimmed;
  }

  const char *shape = "value";
  const YamlValue *shape_value = yaml_get(yaml, "shape");
  if (!se_yaml_is_null(shape_value)) {
    const char *s = se_yaml_string(shape_value);
    if (s == NULL || (strcmp(s, "list") != 0 && strcmp(s, "map") != 0 &&
                      strcmp(s, "value") != 0)) {
      char *text = yaml_scalar_string(shape_value);
      SomBuf m;
      som_buf_init(&m);
      som_buf_puts(&m, "shape '");
      som_buf_puts(&m, text);
      som_buf_puts(&m, "' is not one of list, map, value");
      char *message = som_buf_take(&m);
      se_content_fail(type_name, message, err);
      free(message);
      free(text);
      free(required[0]);
      free(required[1]);
      return 0;
    }
    shape = s;
  }

  char *item_key = NULL;
  const YamlValue *item_key_value = yaml_get(yaml, "item-key");
  if (!se_yaml_is_null(item_key_value)) {
    const char *s = se_yaml_string(item_key_value);
    item_key = s != NULL ? se_trim(s) : NULL;
    const char *message = NULL;
    if (item_key == NULL || item_key[0] == '\0')
      message = "'item-key' must be a string";
    else if (strcmp(shape, "list") != 0)
      message = "'item-key' is allowed only with 'shape: list'";
    if (message != NULL) {
      se_content_fail(type_name, message, err);
      free(item_key);
      free(required[0]);
      free(required[1]);
      return 0;
    }
  }
  spec_embedded_content_init(out, required[0], required[1], shape, item_key);
  free(item_key);
  free(required[0]);
  free(required[1]);
  return 1;
}

char *spec_embedded_entry_address(const char *section_id,
                                  const char *key_value) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, section_id);
  som_buf_putc(&b, '#');
  som_buf_puts(&b, key_value);
  return som_buf_take(&b);
}

/* ---- the block ----------------------------------------------------------- */

static int se_blank(const char *s) {
  for (; *s != '\0'; s++) {
    if (*s != ' ' && *s != '\t' && *s != '\r' && *s != '\n' && *s != '\f' &&
        *s != '\v')
      return 0;
  }
  return 1;
}

/* `^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)`: on a match, the fence character, its
 * run length and the (lower-cased, owned) language. */
static int se_opening(const char *line, char *fence_char, size_t *fence_len,
                      char **language) {
  size_t i = 0;
  while (i < 3 && line[i] == ' ')
    i++;
  char ch = line[i];
  if (ch != '`' && ch != '~')
    return 0;
  size_t n = 0;
  while (line[i + n] == ch)
    n++;
  if (n < 3)
    return 0;
  i += n;
  while (line[i] == ' ' || line[i] == '\t' || line[i] == '\r' ||
         line[i] == '\f' || line[i] == '\v')
    i++;
  size_t start = i;
  while (line[i] != '\0' && line[i] != ' ' && line[i] != '\t' &&
         line[i] != '\r' && line[i] != '\f' && line[i] != '\v' &&
         line[i] != '`')
    i++;
  char *lang = som_strdup_n(line + start, i - start);
  for (char *p = lang; *p != '\0'; p++) {
    if (*p >= 'A' && *p <= 'Z')
      *p = (char)(*p - 'A' + 'a');
  }
  *fence_char = ch;
  *fence_len = n;
  *language = lang;
  return 1;
}

/* `^ {0,3}<ch>{len,}\s*$`. */
static int se_closing(const char *line, char ch, size_t len) {
  size_t i = 0;
  while (i < 3 && line[i] == ' ')
    i++;
  size_t n = 0;
  while (line[i + n] == ch)
    n++;
  if (n < len)
    return 0;
  return se_blank(line + i + n);
}

static void se_block_problem(SpecEmbeddedBlock *out, char *problem) {
  out->content = som_strdup("");
  out->content_line = 0;
  out->problem = problem;
}

void spec_find_embedded_yaml_block(const char *const *lines, size_t len,
                                   int first_line, SpecEmbeddedBlock *out) {
  size_t blocks = 0, yaml_blocks = 0, yaml_start = 0, yaml_end = 0;
  int outside = 0;
  size_t i = 0;
  while (i < len) {
    char fence_char;
    size_t fence_len;
    char *language;
    if (!se_opening(lines[i], &fence_char, &fence_len, &language)) {
      if (!se_blank(lines[i]))
        outside = 1;
      i++;
      continue;
    }
    size_t end = i + 1;
    while (end < len && !se_closing(lines[end], fence_char, fence_len))
      end++;
    if (end >= len) {
      free(language);
      SomBuf m;
      som_buf_init(&m);
      som_buf_puts(&m, "the fenced block opened on line ");
      som_buf_puti(&m, (long long)first_line + (long long)i);
      som_buf_puts(&m, " is never closed");
      se_block_problem(out, som_buf_take(&m));
      return;
    }
    blocks++;
    if (strcmp(language, "yaml") == 0) {
      if (yaml_blocks == 0) {
        yaml_start = i;
        yaml_end = end;
      }
      yaml_blocks++;
    }
    free(language);
    i = end + 1;
  }
  if (yaml_blocks == 0) {
    se_block_problem(out, som_strdup("the section holds no fenced yaml block"));
    return;
  }
  if (yaml_blocks > 1) {
    SomBuf m;
    som_buf_init(&m);
    som_buf_puts(&m, "the section holds ");
    som_buf_puti(&m, (long long)yaml_blocks);
    som_buf_puts(&m, " fenced yaml blocks; it must hold exactly one");
    se_block_problem(out, som_buf_take(&m));
    return;
  }
  if (blocks > 1 || outside) {
    se_block_problem(out, som_strdup("the section holds text beside its fenced "
                                     "yaml block; it must hold the block "
                                     "alone"));
    return;
  }
  SomBuf c;
  som_buf_init(&c);
  for (size_t k = yaml_start + 1; k < yaml_end; k++) {
    if (k > yaml_start + 1)
      som_buf_putc(&c, '\n');
    som_buf_puts(&c, lines[k]);
  }
  out->content = som_buf_take(&c);
  out->content_line = first_line + (int)yaml_start + 1;
  out->problem = NULL;
}

void spec_embedded_block_free(SpecEmbeddedBlock *b) {
  free(b->content);
  free(b->problem);
  b->content = NULL;
  b->problem = NULL;
}

/* ---- findings ------------------------------------------------------------ */

void spec_embedded_finding_list_init(SpecEmbeddedFindingList *l) {
  l->items = NULL;
  l->len = 0;
  l->cap = 0;
}

void spec_embedded_finding_list_free(SpecEmbeddedFindingList *l) {
  for (size_t i = 0; i < l->len; i++)
    free(l->items[i].message);
  free(l->items);
  l->items = NULL;
  l->len = 0;
  l->cap = 0;
}

int spec_embedded_finding_is_warning(const SpecEmbeddedFinding *f) {
  return strcmp(f->code, SPEC_EMBEDDED_COMMENTS) == 0;
}

static void se_add(SpecEmbeddedFindingList *l, const char *code, char *message,
                   int line) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 8;
    l->items = realloc(l->items, l->cap * sizeof(SpecEmbeddedFinding));
  }
  l->items[l->len].code = code;
  l->items[l->len].message = message;
  l->items[l->len].line = line;
  l->len++;
}

static int se_line(SpecEmbeddedLineOf line_of, void *ctx, const char *pointer) {
  return line_of != NULL ? line_of(ctx, pointer) : 0;
}

/* A value as Dart's `toString` writes it (an item key that is not a string,
 * through `SpecDocumentYaml.reviewScalar`). */
static void se_dart_string(SomBuf *b, const SomJson *v) {
  switch (v->type) {
  case SOM_JSON_NULL:
    som_buf_puts(b, "null");
    break;
  case SOM_JSON_BOOL:
    som_buf_puts(b, v->as.boolean ? "true" : "false");
    break;
  case SOM_JSON_INT:
    som_buf_puti(b, v->as.integer);
    break;
  case SOM_JSON_FLOAT:
    if (isnan(v->as.real)) {
      som_buf_puts(b, ".nan");
    } else if (isinf(v->as.real)) {
      som_buf_puts(b, v->as.real > 0 ? ".inf" : "-.inf");
    } else {
      char *s = yaml_format_double(v->as.real);
      som_buf_puts(b, s);
      free(s);
    }
    break;
  case SOM_JSON_STR:
    som_buf_puts(b, v->as.str);
    break;
  case SOM_JSON_ARRAY:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0)
        som_buf_puts(b, ", ");
      se_dart_string(b, v->as.array.items[i]);
    }
    som_buf_putc(b, ']');
    break;
  case SOM_JSON_OBJECT:
    som_buf_putc(b, '{');
    for (size_t i = 0; i < v->as.object.len; i++) {
      if (i > 0)
        som_buf_puts(b, ", ");
      som_buf_puts(b, v->as.object.members[i].key);
      som_buf_puts(b, ": ");
      se_dart_string(b, v->as.object.members[i].value);
    }
    som_buf_putc(b, '}');
    break;
  }
}

static char *se_key_string(const SomJson *v) {
  SomBuf b;
  som_buf_init(&b);
  se_dart_string(&b, v);
  return som_buf_take(&b);
}

static const char *se_type_article(const SomJson *v) {
  switch (v->type) {
  case SOM_JSON_NULL:
    return "null";
  case SOM_JSON_ARRAY:
    return "a list";
  case SOM_JSON_OBJECT:
    return "a map";
  case SOM_JSON_STR:
    return "a string";
  case SOM_JSON_BOOL:
    return "a boolean";
  default:
    return "a number";
  }
}

static const SomJson *se_member(const SomJson *obj, const char *key) {
  if (obj == NULL || obj->type != SOM_JSON_OBJECT)
    return NULL;
  for (size_t i = 0; i < obj->as.object.len; i++) {
    if (strcmp(obj->as.object.members[i].key, key) == 0)
      return obj->as.object.members[i].value;
  }
  return NULL;
}

void spec_check_embedded_value(const SomJson *value,
                               const SpecEmbeddedContent *content,
                               SpecSchemaResolver *resolver,
                               const char *section_id,
                               SpecEmbeddedLineOf line_of, void *ctx,
                               SpecEmbeddedFindingList *out) {
  SomJson null_value;
  null_value.type = SOM_JSON_NULL;
  if (value == NULL)
    value = &null_value;
  SomBuf b;

  int fits = 1;
  if (strcmp(content->shape, "list") == 0)
    fits = value->type == SOM_JSON_ARRAY;
  else if (strcmp(content->shape, "map") == 0)
    fits = value->type == SOM_JSON_OBJECT;
  if (!fits) {
    som_buf_init(&b);
    som_buf_puts(&b, "$: the value must be a ");
    som_buf_puts(&b, content->shape);
    som_buf_puts(&b, " (shape: ");
    som_buf_puts(&b, content->shape);
    som_buf_puts(&b, "), not ");
    som_buf_puts(&b, se_type_article(value));
    se_add(out, SPEC_EMBEDDED_SCHEMA, som_buf_take(&b),
           se_line(line_of, ctx, ""));
  }

  const char *item_key = content->item_key;
  if (item_key[0] != '\0' && value->type == SOM_JSON_ARRAY) {
    SomStrList seen_keys;
    som_strlist_init(&seen_keys);
    int *seen_lines = NULL;
    for (size_t i = 0; i < value->as.array.len; i++) {
      const SomJson *entry = value->as.array.items[i];
      char pointer[32];
      snprintf(pointer, sizeof(pointer), "/%zu", i);
      int entry_line = se_line(line_of, ctx, pointer);
      const SomJson *key_value = se_member(entry, item_key);
      if (key_value == NULL) {
        som_buf_init(&b);
        som_buf_puts(&b, "$[");
        som_buf_puti(&b, (long long)i);
        som_buf_puts(&b, "]: the entry has no ");
        som_buf_puts(&b, item_key);
        se_add(out, SPEC_EMBEDDED_DUPLICATE_KEY, som_buf_take(&b), entry_line);
        continue;
      }
      char *key = se_key_string(key_value);
      size_t at = 0;
      int found = 0;
      for (; at < seen_keys.len; at++) {
        if (strcmp(seen_keys.items[at], key) == 0) {
          found = 1;
          break;
        }
      }
      if (found) {
        char *address = spec_embedded_entry_address(section_id, key);
        som_buf_init(&b);
        som_buf_puts(&b, address);
        som_buf_puts(&b, ": ");
        som_buf_puts(&b, item_key);
        som_buf_putc(&b, ' ');
        som_buf_puts(&b, key);
        som_buf_puts(&b, " repeats");
        int first = seen_lines[at];
        if (first != 0 || entry_line != 0) {
          som_buf_puts(&b, " (lines ");
          if (first != 0)
            som_buf_puti(&b, first);
          else
            som_buf_putc(&b, '?');
          som_buf_puts(&b, " and ");
          if (entry_line != 0)
            som_buf_puti(&b, entry_line);
          else
            som_buf_putc(&b, '?');
          som_buf_putc(&b, ')');
        }
        se_add(out, SPEC_EMBEDDED_DUPLICATE_KEY, som_buf_take(&b), entry_line);
        free(address);
        free(key);
      } else {
        som_strlist_push(&seen_keys, key);
        seen_lines = realloc(seen_lines, seen_keys.len * sizeof(int));
        seen_lines[seen_keys.len - 1] = entry_line;
      }
    }
    som_strlist_free(&seen_keys);
    free(seen_lines);
  }

  const char *name = content->schema;
  if (name[0] == '\0') {
    se_add(out, SPEC_EMBEDDED_SCHEMA_NOT_FOUND,
           som_strdup("the member names no schema"), 0);
    return;
  }
  const SpecResolvedSchema *root = spec_schema_resolver_resolve(resolver, name);
  if (root == NULL) {
    som_buf_init(&b);
    som_buf_puts(&b, "the schema ");
    som_buf_puts(&b, name);
    som_buf_puts(&b, " is neither a readable path nor a known $id");
    se_add(out, SPEC_EMBEDDED_SCHEMA_NOT_FOUND, som_buf_take(&b), 0);
    return;
  }
  SpecJsonSchemaChecker *checker = spec_json_schema_checker_new(resolver);
  char *missing =
      spec_json_schema_checker_missing_reference(checker, root, name);
  if (missing != NULL) {
    se_add(out, SPEC_EMBEDDED_SCHEMA_NOT_FOUND, missing, 0);
    spec_json_schema_checker_free(checker);
    return;
  }
  SpecJsonSchemaResult result;
  spec_json_schema_checker_check(checker, value, root, name, &result);
  for (size_t i = 0; i < result.unsupported_len; i++) {
    se_add(out, SPEC_EMBEDDED_SCHEMA_UNSUPPORTED,
           spec_json_schema_unsupported_message(&result.unsupported[i]), 0);
  }
  for (size_t i = 0; i < result.errors_len; i++) {
    som_buf_init(&b);
    som_buf_puts(&b, result.errors[i].path);
    som_buf_puts(&b, ": ");
    som_buf_puts(&b, result.errors[i].message);
    se_add(out, SPEC_EMBEDDED_SCHEMA, som_buf_take(&b),
           se_line(line_of, ctx, result.errors[i].pointer));
  }
  spec_json_schema_result_free(&result);
  spec_json_schema_checker_free(checker);
}

/* The document line of a node of a read value: its YAML line moved by the
 * block's first line. */
typedef struct {
  const SpecEmbeddedParse *parse;
  int first_line;
} SeDocLines;

static int se_doc_line(int first_line, int yaml_line) {
  return yaml_line == 0 ? 0 : first_line + yaml_line - 1;
}

static int se_doc_line_of(void *ctx, const char *pointer) {
  const SeDocLines *d = ctx;
  return se_doc_line(d->first_line,
                     spec_embedded_parse_line_of(d->parse, pointer));
}

void spec_check_embedded_yaml(const char *text,
                              const SpecEmbeddedContent *content,
                              SpecSchemaResolver *resolver,
                              const char *section_id, int first_line,
                              SpecEmbeddedFindingList *out) {
  SpecEmbeddedParse parsed;
  spec_embedded_parse_yaml(text, &parsed);
  if (parsed.errors_len > 0) {
    for (size_t i = 0; i < parsed.errors_len; i++) {
      se_add(out, SPEC_EMBEDDED_PARSE, som_strdup(parsed.errors[i].message),
             se_doc_line(first_line, parsed.errors[i].line));
    }
    spec_embedded_parse_free(&parsed);
    return;
  }
  if (parsed.comment_line != 0) {
    se_add(out, SPEC_EMBEDDED_COMMENTS,
           som_strdup("the YAML block holds comments, which a canonical write "
                      "drops; a remark belongs in a notes field"),
           se_doc_line(first_line, parsed.comment_line));
  }
  SeDocLines lines = {&parsed, first_line};
  spec_check_embedded_value(parsed.value, content, resolver, section_id,
                            se_doc_line_of, &lines, out);
  spec_embedded_parse_free(&parsed);
}
