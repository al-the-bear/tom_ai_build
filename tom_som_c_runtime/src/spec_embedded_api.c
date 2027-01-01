/* spec_embedded_api — the SOM document API of embedded members (SOM §11.3
 * rule 7, SOM §12.3 rule 8): see include/spec_embedded_api.h. A port of the
 * Dart reference `spec_embedded.dart` (by way of the C++ runtime's
 * spec_embedded_api.cpp): the definition of a member, the canonical writing,
 * the document API and the binding. */
#include "spec_embedded_api.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_document_yaml.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"
#include "yaml.h"

/* ---- small helpers ------------------------------------------------------- */

static char *ea_cat(const char *a, const char *b, const char *c) {
  SomBuf buf;
  som_buf_init(&buf);
  som_buf_puts(&buf, a);
  som_buf_puts(&buf, b);
  som_buf_puts(&buf, c);
  return som_buf_take(&buf);
}

static void split_nl(const char *s, SomStrList *out) {
  som_strlist_init(out);
  const char *from = s;
  for (;;) {
    const char *nl = strchr(from, '\n');
    if (nl == NULL) {
      som_strlist_push_copy(out, from);
      return;
    }
    som_strlist_push(out, som_strdup_n(from, (size_t)(nl - from)));
    from = nl + 1;
  }
}

static char *indent_line(const char *line) {
  return line[0] == '\0' ? som_strdup("") : ea_cat("  ", line, "");
}

static int is_collection(const SomJson *v) {
  return v != NULL && (v->type == SOM_JSON_ARRAY || v->type == SOM_JSON_OBJECT);
}

static int non_empty_collection(const SomJson *v) {
  return v != NULL &&
         ((v->type == SOM_JSON_ARRAY && v->as.array.len > 0) ||
          (v->type == SOM_JSON_OBJECT && v->as.object.len > 0));
}

/* The next code point of UTF-8 `s` at `*i` (advancing it); a stray byte is
 * read as itself. */
static unsigned long next_cp(const char *s, size_t n, size_t *i) {
  unsigned char c = (unsigned char)s[*i];
  int k = c < 0x80          ? 0
          : (c >> 5) == 6  ? 1
          : (c >> 4) == 14 ? 2
          : (c >> 3) == 30 ? 3
                           : -1;
  if (k <= 0 || *i + (size_t)k >= n) {
    (*i)++;
    return c;
  }
  unsigned long cp = c & (0x3fu >> k);
  for (int q = 1; q <= k; q++)
    cp = (cp << 6) | ((unsigned char)s[*i + (size_t)q] & 0x3f);
  *i += (size_t)k + 1;
  return cp;
}

/* Whether `c` is white space as Dart's and JavaScript's `trim` read it. */
static int is_trim_space(unsigned long c) {
  return (c >= 0x09 && c <= 0x0d) || c == 0x20 || c == 0x85 || c == 0xa0 ||
         c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 ||
         c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000 ||
         c == 0xfeff;
}

static int all_white_space(const char *s) {
  size_t n = strlen(s), i = 0;
  while (i < n) {
    if (!is_trim_space(next_cp(s, n, &i)))
      return 0;
  }
  return 1;
}

/* ---- the core schema ------------------------------------------------------ */

static int one_of(const char *s, const char *const *words) {
  for (size_t i = 0; words[i] != NULL; i++) {
    if (strcmp(s, words[i]) == 0)
      return 1;
  }
  return 0;
}

static int run_of(const char *s, size_t *i, int (*pred)(char)) {
  size_t start = *i;
  while (s[*i] != '\0' && pred(s[*i]))
    (*i)++;
  return *i > start;
}

static int is_dec(char c) { return c >= '0' && c <= '9'; }
static int is_oct(char c) { return c >= '0' && c <= '7'; }
static int is_hex(char c) {
  return is_dec(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

static int core_int(const char *s) {
  size_t i = 0;
  if (strncmp(s, "0o", 2) == 0) {
    i = 2;
    return run_of(s, &i, is_oct) && s[i] == '\0';
  }
  if (strncmp(s, "0x", 2) == 0) {
    i = 2;
    return run_of(s, &i, is_hex) && s[i] == '\0';
  }
  if (s[i] == '-' || s[i] == '+')
    i++;
  return run_of(s, &i, is_dec) && s[i] == '\0';
}

static int core_float(const char *s) {
  static const char *const special[] = {".inf",  ".Inf",  ".INF",  "-.inf",
                                        "-.Inf", "-.INF", "+.inf", "+.Inf",
                                        "+.INF", ".nan",  ".NaN",  ".NAN",
                                        NULL};
  if (one_of(s, special))
    return 1;
  size_t i = 0;
  if (s[i] == '-' || s[i] == '+')
    i++;
  if (s[i] == '.') {
    i++;
    if (!run_of(s, &i, is_dec))
      return 0;
  } else {
    if (!run_of(s, &i, is_dec))
      return 0;
    if (s[i] == '.') {
      i++;
      run_of(s, &i, is_dec);
    }
  }
  if (s[i] == 'e' || s[i] == 'E') {
    i++;
    if (s[i] == '-' || s[i] == '+')
      i++;
    if (!run_of(s, &i, is_dec))
      return 0;
  }
  return s[i] == '\0';
}

/* Whether `s` is written plain: spec_yaml_is_plain_scalar allows it and the
 * YAML 1.2 core schema reads it as a string. */
static int is_plain_string(const char *s) {
  static const char *const nulls[] = {"~", "null", "Null", "NULL", NULL};
  static const char *const bools[] = {"true",  "True",  "TRUE", "false",
                                      "False", "FALSE", NULL};
  return spec_yaml_is_plain_scalar(s) && !one_of(s, nulls) &&
         !one_of(s, bools) && !core_int(s) && !core_float(s);
}

static char *key_text(const char *key) {
  return is_plain_string(key) ? som_strdup(key)
                              : spec_embedded_double_quoted(key);
}

/* A typed scalar as the review pass prints it. */
static char *review_scalar(const SomJson *v) {
  YamlValue *y = yaml_value_from_json(v);
  char *out = spec_yaml_review_scalar(y);
  yaml_value_free(y);
  return out;
}

/* ---- the definition ------------------------------------------------------ */

static char *non_empty_argument(const SpecAnnotation *a, const char *name) {
  if (a == NULL)
    return som_strdup("");
  const char *v = som_json_as_str(spec_annotation_argument(a, name));
  return som_strdup(v == NULL ? "" : v);
}

int spec_embedded_content_of_field(const SpecField *field,
                                   SpecEmbeddedContent *out) {
  if (field == NULL)
    return 0;
  const SpecAnnotation *a =
      spec_annotations_named(&field->annotations, "ContentType");
  char *type = som_strdup(field->content_type != NULL ? field->content_type
                                                      : "");
  if (type[0] == '\0') {
    free(type);
    type = non_empty_argument(a, "type");
  }
  int embedded = strcmp(type, "Embedded") == 0;
  free(type);
  if (!embedded)
    return 0;
  char *media = non_empty_argument(a, "mediaType");
  char *schema = non_empty_argument(a, "schema");
  char *shape = non_empty_argument(a, "shape");
  char *key = non_empty_argument(a, "itemKey");
  spec_embedded_content_init(out, media, schema,
                             shape[0] == '\0' ? NULL : shape, key);
  free(media);
  free(schema);
  free(shape);
  free(key);
  return 1;
}

int spec_embedded_content_of_meta(const SomContentTypeMeta *meta,
                                  SpecEmbeddedContent *out) {
  if (meta == NULL || !som_content_type_is_embedded(meta))
    return 0;
  spec_embedded_content_init(
      out, meta->media_type, meta->schema,
      meta->shape != NULL && meta->shape[0] != '\0' ? meta->shape : NULL,
      meta->item_key);
  return 1;
}

int spec_embedded_content_at(const SpecModel *model, const char *path,
                             SpecEmbeddedContent *out) {
  SpecReflection refl = spec_reflection_make(model);
  SpecResolution res;
  if (!spec_reflection_resolve(&refl, path, &res))
    return 0;
  int ok = strcmp(res.kind, SPEC_NODE_KIND_CONTENT) == 0 &&
           spec_embedded_content_of_field(res.field, out);
  spec_resolution_free(&res);
  return ok;
}

static char *owner_tail(const char *owner) {
  const char *last = strrchr(owner, '/');
  return som_strdup(last == NULL ? owner : last + 1);
}

char *spec_embedded_section_id(const SpecModel *model, const SpecDocument *doc,
                               const char *path) {
  const char *slash = strrchr(path, '/');
  if (slash == NULL || slash == path)
    return som_strdup(path);
  char *owner = som_strdup_n(path, (size_t)(slash - path));
  const char *stored = spec_document_item_section_id(doc, owner);
  if (stored != NULL) {
    free(owner);
    return som_strdup(stored);
  }
  SpecReflection refl = spec_reflection_make(model);
  SpecResolution res;
  if (spec_reflection_resolve(&refl, owner, &res)) {
    const char *id = NULL;
    if (res.field != NULL && res.field->section_id != NULL &&
        res.field->section_id[0] != '\0')
      id = res.field->section_id;
    else if (res.target_class != NULL && res.target_class->section_id != NULL &&
             res.target_class->section_id[0] != '\0')
      id = res.target_class->section_id;
    else if (res.field == NULL && res.root != NULL &&
             res.root->section_id != NULL && res.root->section_id[0] != '\0')
      id = res.root->section_id;
    char *out = id != NULL ? som_strdup(id) : NULL;
    spec_resolution_free(&res);
    if (out != NULL) {
      free(owner);
      return out;
    }
  }
  char *out = owner_tail(owner);
  free(owner);
  return out;
}

void spec_check_embedded_stored(const char *text,
                                const SpecEmbeddedContent *content,
                                SpecSchemaResolver *resolver,
                                const char *section_id,
                                SpecEmbeddedFindingList *out) {
  if (all_white_space(text)) {
    if (out->len == out->cap) {
      out->cap = out->cap ? out->cap * 2 : 4;
      out->items = realloc(out->items, out->cap * sizeof(SpecEmbeddedFinding));
    }
    out->items[out->len].code = SPEC_EMBEDDED_MISSING;
    out->items[out->len].message = som_strdup("the member holds no value");
    out->items[out->len].line = 0;
    out->len++;
    return;
  }
  if (spec_is_embedded_rendition_text(text)) {
    SomStrList lines;
    split_nl(text, &lines);
    SpecEmbeddedBlock block;
    spec_find_embedded_yaml_block((const char *const *)lines.items, lines.len,
                                  1, &block);
    if (block.problem != NULL) {
      if (out->len == out->cap) {
        out->cap = out->cap ? out->cap * 2 : 4;
        out->items =
            realloc(out->items, out->cap * sizeof(SpecEmbeddedFinding));
      }
      out->items[out->len].code = SPEC_EMBEDDED_MISSING;
      out->items[out->len].message = som_strdup(block.problem);
      out->items[out->len].line = 0;
      out->len++;
    } else {
      spec_check_embedded_yaml(block.content, content, resolver, section_id,
                               block.content_line, out);
    }
    spec_embedded_block_free(&block);
    som_strlist_free(&lines);
    return;
  }
  spec_check_embedded_yaml(text, content, resolver, section_id, 1, out);
}

/* ---- the fenced block of a rendition ------------------------------------- */

int spec_is_embedded_rendition_text(const char *text) {
  const char *line = text;
  for (;;) {
    if (strncmp(line, "```", 3) == 0 || strncmp(line, "~~~", 3) == 0)
      return 1;
    const char *nl = strchr(line, '\n');
    if (nl == NULL)
      return 0;
    line = nl + 1;
  }
}

char *spec_embedded_yaml_fence(const char *text) {
  if (spec_is_embedded_rendition_text(text))
    return som_strdup(text);
  size_t longest = 0;
  SomStrList lines;
  split_nl(text, &lines);
  for (size_t k = 0; k < lines.len; k++) {
    const char *line = lines.items[k];
    size_t i = 0;
    while (line[i] == ' ' || line[i] == '\t' || line[i] == '\n' ||
           line[i] == '\v' || line[i] == '\f' || line[i] == '\r')
      i++;
    size_t n = 0;
    while (line[i + n] == '`')
      n++;
    if (n > longest)
      longest = n;
  }
  som_strlist_free(&lines);
  size_t width = longest + 1 < 3 ? 3 : longest + 1;
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < width; i++)
    som_buf_putc(&b, '`');
  som_buf_puts(&b, "yaml\n");
  som_buf_puts(&b, text);
  som_buf_putc(&b, '\n');
  for (size_t i = 0; i < width; i++)
    som_buf_putc(&b, '`');
  return som_buf_take(&b);
}

char *spec_embedded_text_of_rendition(const char *value) {
  SomStrList lines;
  split_nl(value, &lines);
  SpecEmbeddedBlock block;
  spec_find_embedded_yaml_block((const char *const *)lines.items, lines.len, 1,
                                &block);
  char *out = block.problem == NULL ? som_strdup(block.content)
                                    : som_strdup(value);
  spec_embedded_block_free(&block);
  som_strlist_free(&lines);
  return out;
}

/* ---- canonical writing --------------------------------------------------- */

SpecSchemaView *spec_embedded_schema_view(const SpecEmbeddedContent *content,
                                          SpecSchemaResolver *resolver) {
  if (content == NULL || content->schema == NULL ||
      content->schema[0] == '\0' || resolver == NULL)
    return NULL;
  const SpecResolvedSchema *found =
      spec_schema_resolver_resolve(resolver, content->schema);
  return found == NULL ? NULL
                       : spec_schema_view_of(resolver, found, content->schema);
}

int spec_is_embedded_block_string(const char *s) {
  size_t n = strlen(s);
  if (strchr(s, '\n') == NULL || (n > 0 && s[n - 1] == '\n'))
    return 0;
  size_t i = 0;
  while (i < n) {
    unsigned long c = next_cp(s, n, &i);
    if (c == 0x0a || c == 0x09)
      continue;
    if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 ||
        c == 0x2029)
      return 0;
  }
  SomStrList lines;
  split_nl(s, &lines);
  int ok = 1;
  for (size_t k = 0; k < lines.len && ok; k++) {
    if (lines.items[k][0] != '\0' && all_white_space(lines.items[k]))
      ok = 0;
  }
  if (ok) {
    for (size_t k = 0; k < lines.len; k++) {
      if (lines.items[k][0] != '\0') {
        ok = lines.items[k][0] != ' ';
        break;
      }
    }
  }
  som_strlist_free(&lines);
  return ok;
}

char *spec_embedded_double_quoted(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '"');
  size_t n = strlen(s), i = 0;
  while (i < n) {
    size_t at = i;
    unsigned long c = next_cp(s, n, &i);
    switch (c) {
    case '"':
      som_buf_puts(&b, "\\\"");
      break;
    case '\\':
      som_buf_puts(&b, "\\\\");
      break;
    case '\n':
      som_buf_puts(&b, "\\n");
      break;
    case '\t':
      som_buf_puts(&b, "\\t");
      break;
    case '\r':
      som_buf_puts(&b, "\\r");
      break;
    case '\b':
      som_buf_puts(&b, "\\b");
      break;
    case '\f':
      som_buf_puts(&b, "\\f");
      break;
    default:
      if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff ||
          c == 0x2028 || c == 0x2029) {
        char hex[16];
        snprintf(hex, sizeof hex, "\\u%04lx", c);
        som_buf_puts(&b, hex);
      } else {
        som_buf_putn(&b, s + at, i - at);
      }
    }
  }
  som_buf_putc(&b, '"');
  return som_buf_take(&b);
}

static int block_reads_back(const SomStrList *lines, const char *value) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "_v: |-\n");
  for (size_t k = 0; k < lines->len; k++) {
    char *l = indent_line(lines->items[k]);
    som_buf_puts(&b, l);
    som_buf_putc(&b, '\n');
    free(l);
  }
  char *text = som_buf_take(&b);
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(text, &p);
  free(text);
  int ok = 0;
  if (p.errors_len == 0 && p.value != NULL &&
      p.value->type == SOM_JSON_OBJECT) {
    const SomJson *v = som_json_get(p.value, "_v");
    ok = v != NULL && v->type == SOM_JSON_STR && strcmp(v->as.str, value) == 0;
  }
  spec_embedded_parse_free(&p);
  return ok;
}

static int scalar_lines(const SomJson *value, SomStrList *out) {
  if (value == NULL || value->type == SOM_JSON_NULL) {
    som_strlist_push_copy(out, "null");
    return 1;
  }
  if (value->type == SOM_JSON_FLOAT &&
      (isnan(value->as.real) || isinf(value->as.real)))
    return 0;
  if (value->type != SOM_JSON_STR) {
    som_strlist_push(out, review_scalar(value));
    return 1;
  }
  const char *s = value->as.str;
  if (is_plain_string(s)) {
    som_strlist_push_copy(out, s);
    return 1;
  }
  if (spec_is_embedded_block_string(s)) {
    SomStrList lines;
    split_nl(s, &lines);
    if (block_reads_back(&lines, s)) {
      som_strlist_push_copy(out, "|-");
      for (size_t k = 0; k < lines.len; k++)
        som_strlist_push_copy(out, lines.items[k]);
      som_strlist_free(&lines);
      return 1;
    }
    som_strlist_free(&lines);
  }
  som_strlist_push(out, spec_embedded_double_quoted(s));
  return 1;
}

int spec_embedded_yaml_lines(const SomJson *value, const SpecSchemaView *schema,
                             SomStrList *out) {
  som_strlist_init(out);
  if (value != NULL && value->type == SOM_JSON_ARRAY) {
    if (value->as.array.len == 0) {
      som_strlist_push_copy(out, "[]");
      return 1;
    }
    SpecSchemaView *items = spec_schema_view_items(schema);
    int ok = 1;
    for (size_t i = 0; i < value->as.array.len && ok; i++) {
      SomStrList lines;
      ok = spec_embedded_yaml_lines(value->as.array.items[i], items, &lines);
      if (ok) {
        som_strlist_push(out, ea_cat("- ", lines.items[0], ""));
        for (size_t k = 1; k < lines.len; k++)
          som_strlist_push(out, indent_line(lines.items[k]));
      }
      som_strlist_free(&lines);
    }
    spec_schema_view_free(items);
    return ok;
  }
  if (value != NULL && value->type == SOM_JSON_OBJECT) {
    if (value->as.object.len == 0) {
      som_strlist_push_copy(out, "{}");
      return 1;
    }
    SomStrList order;
    spec_schema_view_property_order(schema, &order);
    size_t n = value->as.object.len;
    const SomJsonMember **entries = calloc(n + 1, sizeof(SomJsonMember *));
    size_t len = 0;
    for (size_t k = 0; k < order.len; k++) {
      for (size_t i = 0; i < n; i++) {
        if (strcmp(value->as.object.members[i].key, order.items[k]) == 0) {
          entries[len++] = &value->as.object.members[i];
          break;
        }
      }
    }
    for (size_t i = 0; i < n; i++) {
      if (!som_strlist_contains(&order, value->as.object.members[i].key))
        entries[len++] = &value->as.object.members[i];
    }
    int ok = 1;
    for (size_t e = 0; e < len && ok; e++) {
      const SomJsonMember *m = entries[e];
      SpecSchemaView *child = spec_schema_view_child(schema, m->key);
      SomStrList lines;
      ok = spec_embedded_yaml_lines(m->value, child, &lines);
      spec_schema_view_free(child);
      if (ok) {
        char *rendered = key_text(m->key);
        if (non_empty_collection(m->value)) {
          som_strlist_push(out, ea_cat(rendered, ":", ""));
          for (size_t k = 0; k < lines.len; k++)
            som_strlist_push(out, indent_line(lines.items[k]));
        } else {
          som_strlist_push(out, ea_cat(rendered, ": ", lines.items[0]));
          for (size_t k = 1; k < lines.len; k++)
            som_strlist_push(out, indent_line(lines.items[k]));
        }
        free(rendered);
      }
      som_strlist_free(&lines);
    }
    free(entries);
    som_strlist_free(&order);
    return ok;
  }
  return scalar_lines(value, out);
}

char *spec_write_embedded_yaml(const SomJson *value,
                               const SpecSchemaView *schema) {
  SomStrList lines;
  if (!spec_embedded_yaml_lines(value, schema, &lines)) {
    som_strlist_free(&lines);
    return NULL;
  }
  SomBuf b;
  som_buf_init(&b);
  if (is_collection(value)) {
    for (size_t i = 0; i < lines.len; i++) {
      if (i > 0)
        som_buf_putc(&b, '\n');
      som_buf_puts(&b, lines.items[i]);
    }
  } else {
    som_buf_puts(&b, lines.items[0]);
    for (size_t i = 1; i < lines.len; i++) {
      som_buf_putc(&b, '\n');
      char *l = indent_line(lines.items[i]);
      som_buf_puts(&b, l);
      free(l);
    }
  }
  som_strlist_free(&lines);
  return som_buf_take(&b);
}

char *spec_embedded_key_string(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return som_strdup("null");
  if (v->type == SOM_JSON_STR)
    return som_strdup(v->as.str);
  SomBuf b;
  som_buf_init(&b);
  if (v->type == SOM_JSON_ARRAY) {
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0)
        som_buf_puts(&b, ", ");
      char *x = spec_embedded_key_string(v->as.array.items[i]);
      som_buf_puts(&b, x);
      free(x);
    }
    som_buf_putc(&b, ']');
    return som_buf_take(&b);
  }
  if (v->type == SOM_JSON_OBJECT) {
    som_buf_putc(&b, '{');
    for (size_t i = 0; i < v->as.object.len; i++) {
      if (i > 0)
        som_buf_puts(&b, ", ");
      som_buf_puts(&b, v->as.object.members[i].key);
      som_buf_puts(&b, ": ");
      char *x = spec_embedded_key_string(v->as.object.members[i].value);
      som_buf_puts(&b, x);
      free(x);
    }
    som_buf_putc(&b, '}');
    return som_buf_take(&b);
  }
  som_buf_free(&b);
  return review_scalar(v);
}

/* ---- the refusal ---------------------------------------------------------- */

void spec_embedded_error_init(SpecEmbeddedError *e) {
  e->code = NULL;
  e->path = NULL;
  e->message = NULL;
  spec_embedded_finding_list_init(&e->findings);
}

void spec_embedded_error_free(SpecEmbeddedError *e) {
  if (e == NULL)
    return;
  free(e->path);
  free(e->message);
  spec_embedded_finding_list_free(&e->findings);
  spec_embedded_error_init(e);
}

void spec_embedded_error_set(SpecEmbeddedError *e, const char *code,
                             const char *path, const char *message,
                             SpecEmbeddedFindingList *findings) {
  if (e == NULL) {
    if (findings != NULL)
      spec_embedded_finding_list_free(findings);
    return;
  }
  spec_embedded_error_free(e);
  e->code = code;
  e->path = som_strdup(path);
  e->message = som_strdup(message);
  if (findings != NULL) {
    e->findings = *findings;
    spec_embedded_finding_list_init(findings);
  }
}

static void findings_push(SpecEmbeddedFindingList *l, const char *code,
                          const char *message, int line) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 4;
    l->items = realloc(l->items, l->cap * sizeof(SpecEmbeddedFinding));
  }
  l->items[l->len].code = code;
  l->items[l->len].message = som_strdup(message);
  l->items[l->len].line = line;
  l->len++;
}

static void parse_findings(const SpecEmbeddedParse *p,
                           SpecEmbeddedFindingList *out) {
  spec_embedded_finding_list_init(out);
  for (size_t i = 0; i < p->errors_len; i++)
    findings_push(out, SPEC_EMBEDDED_PARSE, p->errors[i].message,
                  p->errors[i].line);
}

void spec_embedded_refusing(const SpecEmbeddedFindingList *in,
                            SpecEmbeddedFindingList *out) {
  spec_embedded_finding_list_init(out);
  for (size_t i = 0; i < in->len; i++) {
    if (strcmp(in->items[i].code, SPEC_EMBEDDED_SCHEMA_UNSUPPORTED) != 0)
      findings_push(out, in->items[i].code, in->items[i].message,
                    in->items[i].line);
  }
}

/* ---- the API on SpecDocument --------------------------------------------- */

int spec_embedded(const SpecDocument *doc, const char *path, SomJson **out,
                  SpecEmbeddedError *err) {
  *out = NULL;
  const char *text = spec_document_content(doc, path);
  if (text == NULL || text[0] == '\0')
    return 1;
  if (spec_is_embedded_rendition_text(text)) {
    spec_embedded_error_set(
        err, SPEC_EMBEDDED_MISSING, path,
        "the stored text is not YAML but a section body that is not one "
        "fenced yaml block",
        NULL);
    return 0;
  }
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(text, &p);
  if (p.errors_len > 0) {
    SpecEmbeddedFindingList f;
    parse_findings(&p, &f);
    spec_embedded_error_set(err, SPEC_EMBEDDED_PARSE, path,
                            p.errors[0].message, &f);
    spec_embedded_parse_free(&p);
    return 0;
  }
  *out = p.value != NULL ? p.value : som_json_new_null();
  p.value = NULL;
  spec_embedded_parse_free(&p);
  return 1;
}

typedef struct {
  const SpecEmbeddedParse *parse;
} LineCtx;

static int line_of_parse(void *ctx, const char *pointer) {
  const LineCtx *c = ctx;
  return spec_embedded_parse_line_of(c->parse, pointer);
}

/* Checks `value` and writes it canonically; NULL with `*err` when refused. */
static char *checked_canonical(const SomJson *value,
                               const SpecEmbeddedContent *def,
                               SpecSchemaResolver *resolver,
                               const char *section_id, const char *path,
                               const SpecEmbeddedParse *parsed,
                               SpecEmbeddedError *err) {
  SpecEmbeddedFindingList all, refusing;
  spec_embedded_finding_list_init(&all);
  LineCtx ctx = {parsed};
  spec_check_embedded_value(value, def, resolver, section_id,
                            parsed != NULL ? line_of_parse : NULL, &ctx, &all);
  spec_embedded_refusing(&all, &refusing);
  spec_embedded_finding_list_free(&all);
  if (refusing.len > 0) {
    const char *code = refusing.items[0].code;
    char *message = som_strdup(refusing.items[0].message);
    spec_embedded_error_set(err, code, path, message, &refusing);
    free(message);
    return NULL;
  }
  spec_embedded_finding_list_free(&refusing);
  SpecSchemaView *view = spec_embedded_schema_view(def, resolver);
  char *out = spec_write_embedded_yaml(value, view);
  spec_schema_view_free(view);
  if (out == NULL)
    spec_embedded_error_set(err, SPEC_EMBEDDED_SCHEMA, path,
                            "a number is not finite", NULL);
  return out;
}

int spec_set_embedded(SpecDocument *doc, const char *path,
                      const SomJson *value, const SpecModel *model,
                      SpecSchemaResolver *schemas, SpecEmbeddedError *err) {
  SpecEmbeddedContent def;
  if (!spec_embedded_content_at(model, path, &def)) {
    char *m = ea_cat(path, ": is no embedded member", "");
    spec_embedded_error_set(err, SPEC_EMBEDDED_NOT_MEMBER, path, m, NULL);
    free(m);
    return 0;
  }
  const char *existing = spec_document_content(doc, path);
  if (existing != NULL && existing[0] != '\0') {
    int rendition = spec_is_embedded_rendition_text(existing);
    SpecEmbeddedParse p;
    memset(&p, 0, sizeof p);
    if (!rendition)
      spec_embedded_parse_yaml(existing, &p);
    if (rendition || p.errors_len > 0) {
      SpecEmbeddedFindingList f;
      if (rendition)
        spec_embedded_finding_list_init(&f);
      else
        parse_findings(&p, &f);
      spec_embedded_error_set(
          err, SPEC_EMBEDDED_PARSE, path,
          "the stored block does not parse; it is not overwritten", &f);
      spec_embedded_parse_free(&p);
      spec_embedded_content_free(&def);
      return 0;
    }
    spec_embedded_parse_free(&p);
  }
  SpecSchemaResolver *made = NULL;
  if (schemas == NULL)
    schemas = made = spec_schema_resolver_new_bundled(NULL, 0, NULL);
  SomJson *null_value = value == NULL ? som_json_new_null() : NULL;
  const SomJson *json = value != NULL ? value : null_value;
  char *section = spec_embedded_section_id(model, doc, path);
  char *text =
      checked_canonical(json, &def, schemas, section, path, NULL, err);
  free(section);
  som_json_free(null_value);
  spec_schema_resolver_free(made);
  spec_embedded_content_free(&def);
  if (text == NULL)
    return 0;
  int ok = spec_document_try_set_content(doc, path, text, err);
  free(text);
  return ok;
}

int spec_embedded_entry(const SpecDocument *doc, const char *path,
                        const char *key, const SpecModel *model, SomJson **out,
                        SpecEmbeddedError *err) {
  *out = NULL;
  SpecEmbeddedContent def;
  int has = spec_embedded_content_at(model, path, &def);
  if (!has || def.item_key == NULL || def.item_key[0] == '\0') {
    if (has)
      spec_embedded_content_free(&def);
    char *m = ea_cat(path, ": is no embedded list with a key", "");
    spec_embedded_error_set(err, SPEC_EMBEDDED_NOT_MEMBER, path, m, NULL);
    free(m);
    return 0;
  }
  SomJson *value = NULL;
  if (!spec_embedded(doc, path, &value, err)) {
    spec_embedded_content_free(&def);
    return 0;
  }
  if (value != NULL && value->type == SOM_JSON_ARRAY) {
    for (size_t i = 0; i < value->as.array.len && *out == NULL; i++) {
      const SomJson *entry = value->as.array.items[i];
      if (entry == NULL || entry->type != SOM_JSON_OBJECT)
        continue;
      for (size_t k = 0; k < entry->as.object.len; k++) {
        if (strcmp(entry->as.object.members[k].key, def.item_key) != 0)
          continue;
        char *s = spec_embedded_key_string(entry->as.object.members[k].value);
        int hit = strcmp(s, key) == 0;
        free(s);
        if (hit) {
          *out = som_json_clone(entry);
          break;
        }
      }
    }
  }
  som_json_free(value);
  spec_embedded_content_free(&def);
  return 1;
}

/* ---- every writer through the canonical writing -------------------------- */

int spec_embedded_same_marks(const char *a, const char *b) {
  if (strchr(a, '{') == NULL && strchr(b, '{') == NULL)
    return 1;
  SpecReviewMarks ma, mb;
  spec_review_marks(a, &ma);
  spec_review_marks(b, &mb);
  int same = ma.len == mb.len;
  for (size_t i = 0; same && i < ma.len; i++)
    same = strcmp(ma.items[i].markup, mb.items[i].markup) == 0;
  spec_review_marks_free(&ma);
  spec_review_marks_free(&mb);
  return same;
}

char *spec_embedded_canonical_text(const SpecModel *model, const char *path,
                                   const char *text,
                                   SpecSchemaResolver *schemas) {
  SpecEmbeddedContent def;
  if (!spec_embedded_content_at(model, path, &def))
    return NULL;
  char *out = NULL;
  if (text[0] != '\0' && !spec_is_embedded_rendition_text(text)) {
    SpecEmbeddedParse p;
    spec_embedded_parse_yaml(text, &p);
    if (p.errors_len == 0) {
      SpecSchemaResolver *made = NULL;
      if (schemas == NULL)
        schemas = made = spec_schema_resolver_new_bundled(NULL, 0, NULL);
      SpecSchemaView *view = spec_embedded_schema_view(&def, schemas);
      out = spec_write_embedded_yaml(p.value, view);
      spec_schema_view_free(view);
      spec_schema_resolver_free(made);
      if (out != NULL && !spec_embedded_same_marks(text, out)) {
        free(out);
        out = NULL;
      }
    }
    spec_embedded_parse_free(&p);
  }
  spec_embedded_content_free(&def);
  return out;
}

/* ---- the binding --------------------------------------------------------- */

typedef struct {
  char *path;
  int has;
  SpecEmbeddedContent def;
} BindingDef;

struct SpecEmbeddedBinding {
  size_t refs;
  const SpecModel *model;
  const SomMetaTree *tree;
  SpecSchemaResolver *schemas;
  int owns_schemas;
  BindingDef *defs; /* a cache of the definitions looked up */
  size_t defs_len, defs_cap;
};

static SpecEmbeddedBinding *binding_new(const SpecModel *model,
                                        const SomMetaTree *tree,
                                        SpecSchemaResolver *schemas) {
  SpecEmbeddedBinding *b = calloc(1, sizeof(SpecEmbeddedBinding));
  b->refs = 1;
  b->model = model;
  b->tree = tree;
  if (schemas != NULL) {
    b->schemas = schemas;
  } else {
    b->schemas = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    b->owns_schemas = 1;
  }
  return b;
}

SpecEmbeddedBinding *spec_embedded_binding_new(const SpecModel *model,
                                               SpecSchemaResolver *schemas) {
  return binding_new(model, NULL, schemas);
}

SpecEmbeddedBinding *spec_embedded_binding_of_tree(const SomMetaTree *tree,
                                                   SpecSchemaResolver *schemas) {
  return binding_new(NULL, tree, schemas);
}

void spec_embedded_binding_retain(SpecEmbeddedBinding *b) {
  if (b != NULL)
    b->refs++;
}

void spec_embedded_binding_release(SpecEmbeddedBinding *b) {
  if (b == NULL || --b->refs > 0)
    return;
  for (size_t i = 0; i < b->defs_len; i++) {
    free(b->defs[i].path);
    if (b->defs[i].has)
      spec_embedded_content_free(&b->defs[i].def);
  }
  free(b->defs);
  if (b->owns_schemas)
    spec_schema_resolver_free(b->schemas);
  free(b);
}

SpecSchemaResolver *spec_embedded_binding_schemas(const SpecEmbeddedBinding *b) {
  return b->schemas;
}

typedef struct {
  const SomMetaNode **items;
  size_t len, cap;
} NodeSet;

static int node_seen(NodeSet *s, const SomMetaNode *n) {
  for (size_t i = 0; i < s->len; i++) {
    if (s->items[i] == n)
      return 1;
  }
  if (s->len == s->cap) {
    s->cap = s->cap ? s->cap * 2 : 32;
    s->items = realloc(s->items, s->cap * sizeof(SomMetaNode *));
  }
  s->items[s->len++] = n;
  return 0;
}

static int has_embedded(const SomMetaNode *n, NodeSet *seen) {
  if (n == NULL || node_seen(seen, n))
    return 0;
  if (n->content_type != NULL && som_content_type_is_embedded(n->content_type))
    return 1;
  for (size_t i = 0; i < n->children_len; i++) {
    if (!n->children[i]->recursive && has_embedded(n->children[i], seen))
      return 1;
  }
  return n->element_node != NULL && has_embedded(n->element_node, seen);
}

int spec_tree_has_embedded(const SomMetaTree *tree) {
  NodeSet seen = {NULL, 0, 0};
  int out = has_embedded(tree->root, &seen);
  free(seen.items);
  return out;
}

static const BindingDef *binding_def(const SpecEmbeddedBinding *cb,
                                     const char *path) {
  SpecEmbeddedBinding *b = (SpecEmbeddedBinding *)cb;
  for (size_t i = 0; i < b->defs_len; i++) {
    if (strcmp(b->defs[i].path, path) == 0)
      return &b->defs[i];
  }
  BindingDef d;
  memset(&d, 0, sizeof d);
  d.path = som_strdup(path);
  if (b->model != NULL) {
    d.has = spec_embedded_content_at(b->model, path, &d.def);
  } else {
    const SomMetaNode *node = som_meta_tree_by_path(b->tree, path);
    if (node != NULL && strcmp(node->kind, SOM_META_KIND_CONTENT) == 0)
      d.has = spec_embedded_content_of_meta(node->content_type, &d.def);
  }
  if (b->defs_len == b->defs_cap) {
    b->defs_cap = b->defs_cap ? b->defs_cap * 2 : 8;
    b->defs = realloc(b->defs, b->defs_cap * sizeof(BindingDef));
  }
  b->defs[b->defs_len] = d;
  return &b->defs[b->defs_len++];
}

int spec_embedded_binding_has_content_at(const SpecEmbeddedBinding *b,
                                         const char *path) {
  return binding_def(b, path)->has;
}

int spec_embedded_binding_content_at(const SpecEmbeddedBinding *b,
                                     const char *path,
                                     SpecEmbeddedContent *out) {
  const BindingDef *d = binding_def(b, path);
  if (!d->has)
    return 0;
  spec_embedded_content_init(out, d->def.media_type, d->def.schema,
                             d->def.shape, d->def.item_key);
  return 1;
}

static char *binding_section_id(const SpecEmbeddedBinding *b,
                                const SpecDocument *doc, const char *path) {
  if (b->model != NULL)
    return spec_embedded_section_id(b->model, doc, path);
  const char *slash = strrchr(path, '/');
  if (slash == NULL || slash == path)
    return som_strdup(path);
  char *owner = som_strdup_n(path, (size_t)(slash - path));
  const char *stored = spec_document_item_section_id(doc, owner);
  char *out = NULL;
  if (stored != NULL) {
    out = som_strdup(stored);
  } else {
    const SomMetaNode *node = som_meta_tree_by_path(b->tree, owner);
    if (node != NULL && node->section_id[0] != '\0')
      out = som_strdup(node->section_id);
    else if (node != NULL && node->class_section_id[0] != '\0')
      out = som_strdup(node->class_section_id);
    else
      out = owner_tail(owner);
  }
  free(owner);
  return out;
}

char *spec_embedded_binding_canonical(const SpecEmbeddedBinding *b,
                                      const SpecDocument *doc, const char *path,
                                      const char *text, SpecEmbeddedError *err) {
  const BindingDef *d = binding_def(b, path);
  if (!d->has)
    return som_strdup(text);
  if (spec_is_embedded_rendition_text(text)) {
    spec_embedded_error_set(err, SPEC_EMBEDDED_PARSE, path,
                            "the value is a section body, not YAML", NULL);
    return NULL;
  }
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(text, &p);
  if (p.errors_len > 0) {
    SpecEmbeddedFindingList f;
    parse_findings(&p, &f);
    spec_embedded_error_set(err, SPEC_EMBEDDED_PARSE, path,
                            p.errors[0].message, &f);
    spec_embedded_parse_free(&p);
    return NULL;
  }
  char *section = binding_section_id(b, doc, path);
  char *out = checked_canonical(p.value, &d->def, b->schemas, section, path,
                                &p, err);
  free(section);
  spec_embedded_parse_free(&p);
  if (out != NULL && !spec_embedded_same_marks(text, out)) {
    free(out);
    spec_embedded_error_set(
        err, SPEC_EMBEDDED_PARSE, path,
        "a review mark stands outside a text value of the YAML; the value "
        "cannot be written canonically",
        NULL);
    return NULL;
  }
  return out;
}
