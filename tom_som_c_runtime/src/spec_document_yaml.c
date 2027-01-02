/* spec_document_yaml — implementation. See spec_document_yaml.h; a faithful
 * port of the Go `spec_document_yaml.go` (hierarchical format v2). */
#include "spec_document_yaml.h"
#include "spec_embedded_api.h"
#include "spec_embedded_internal.h"

#include <ctype.h>
#include <errno.h>
#include <float.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#include "som_json.h"
#include "spec_paths.h"
#include "spec_reflection.h"
#include "spec_section_id.h"

/* ---- small helpers ------------------------------------------------------- */

static void set_err(char **err, char *owned) {
  if (err != NULL) {
    *err = owned;
  } else {
    free(owned);
  }
}

/* Concatenates a NULL-terminated argument list of strings. Owned result. */
static char *vcat(const char *first, ...) {
  SomBuf b;
  som_buf_init(&b);
  va_list ap;
  va_start(ap, first);
  for (const char *s = first; s != NULL; s = va_arg(ap, const char *)) {
    som_buf_puts(&b, s);
  }
  va_end(ap);
  return som_buf_take(&b);
}

static void put_pad(SomBuf *b, size_t n) {
  for (size_t i = 0; i < n; i++) {
    som_buf_putc(b, ' ');
  }
}

/* Removes the first occurrence of `s` from `l`; 1 when it was present. */
static int strlist_remove_value(SomStrList *l, const char *s) {
  for (size_t i = 0; i < l->len; i++) {
    if (strcmp(l->items[i], s) == 0) {
      som_strlist_remove_at(l, i);
      return 1;
    }
  }
  return 0;
}

void spec_yaml_contents_free(SpecYamlContents *c) {
  spec_document_free(&c->document);
  yaml_value_free(c->review);
  c->review = NULL;
  free(c->model_version);
  c->model_version = NULL;
}

/* ---- shared scalar machinery --------------------------------------------- */

/* js_json_string / yaml_key — JSON.stringify-compatible quoting. */
static char *js_json_string(const char *s) { return som_json_encode_str(s); }

char *spec_yaml_key(const char *key) { return js_json_string(key); }

char *spec_yaml_node_key(const SomMetaNode *node) {
  const char *name =
      node->member_name[0] != '\0' ? node->member_name : node->class_name;
  /* A section/complex node's key carries the full section id: the field-level
   * id if present, else the target class's own id (SOM §12.2 class fallback),
   * mirroring the markdown codec's heading rule. Content/scalar/enum/form and
   * list-item keys keep only their field-level id; the path segment is never
   * affected (see the node's segment()). */
  const char *id = node->section_id;
  if (id[0] == '\0' && (strcmp(node->kind, SOM_META_KIND_SECTION) == 0 ||
                        strcmp(node->kind, SOM_META_KIND_COMPLEX) == 0)) {
    id = node->class_section_id;
  }
  if (id[0] == '\0') {
    return som_strdup(name);
  }
  return vcat(id, " ", name, NULL);
}

/* plainKeyPattern: ^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$
 */
static int key_first(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9') || c == '_';
}
static int key_last(char c) { return key_first(c) || c == '.' || c == '-'; }
static int key_mid(char c) { return key_last(c) || c == ' '; }

char *spec_yaml_plain_key(const char *key) {
  size_t n = strlen(key);
  int plain = n > 0 && key_first(key[0]);
  if (plain && n > 1) {
    plain = key_last(key[n - 1]);
    for (size_t i = 1; plain && i + 1 < n; i++) {
      plain = key_mid(key[i]);
    }
  }
  return plain ? som_strdup(key) : js_json_string(key);
}

char *spec_yaml_dedup_empty_lines(const char *value) {
  SomBuf b;
  som_buf_init(&b);
  size_t i = 0;
  while (value[i] != '\0') {
    if (value[i] == '\n') {
      size_t run = 0;
      while (value[i + run] == '\n') {
        run++;
      }
      size_t emit = run >= 3 ? 2 : run;
      for (size_t k = 0; k < emit; k++) {
        som_buf_putc(&b, '\n');
      }
      i += run;
    } else {
      som_buf_putc(&b, value[i]);
      i++;
    }
  }
  return som_buf_take(&b);
}

/* parsedScalarStr: the string form of a parsed YAML scalar (string verbatim,
 * int formatted, "" for non-scalars). Owned result. */
static char *parsed_scalar_str(const YamlValue *v) {
  return yaml_scalar_string(v);
}

static size_t trailing_newlines(const char *value) {
  size_t n = strlen(value);
  size_t count = 0;
  while (count < n && value[n - 1 - count] == '\n') {
    count++;
  }
  return count;
}

/* Builds a `|2<chomp>` literal block with body at relative indent 2, or NULL
 * when chomping can't reproduce the value's trailing newlines (two or more) —
 * those fall back to JSON quoting. Owned result. */
static char *literal_block(const char *value) {
  size_t trailing = trailing_newlines(value);
  const char *chomp;
  size_t core_len;
  size_t vlen = strlen(value);
  if (trailing == 0) {
    chomp = "-";
    core_len = vlen;
  } else if (trailing == 1) {
    chomp = "";
    core_len = vlen - 1;
  } else {
    return NULL;
  }
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "|2");
  som_buf_puts(&b, chomp);
  /* core.split('\n') */
  size_t start = 0;
  for (size_t i = 0;; i++) {
    if (i == core_len || value[i] == '\n') {
      som_buf_putc(&b, '\n');
      if (i > start) {
        som_buf_puts(&b, "  ");
        som_buf_putn(&b, value + start, i - start);
      }
      if (i == core_len) {
        break;
      }
      start = i + 1;
    }
  }
  return som_buf_take(&b);
}

/* Reports whether re-parsing `_v: <block>` yields exactly `value` (the
 * emitter's correctness guard). */
static int round_trips(const char *block, const char *value) {
  char *probe = vcat("_v: ", block, "\n", NULL);
  YamlValue *parsed = yaml_parse(probe);
  free(probe);
  const YamlValue *v = yaml_get(parsed, "_v");
  const char *s = yaml_as_str(v);
  int ok = (s != NULL && strcmp(s, value) == 0);
  yaml_value_free(parsed);
  return ok;
}

/* Literal block at relative indent 2 when it round-trips, else JSON quoting. */
static char *scalar_repr(const char *value) {
  char *block = literal_block(value);
  if (block != NULL) {
    if (round_trips(block, value)) {
      return block;
    }
    free(block);
  }
  return js_json_string(value);
}

/* Whether `value` is a YAML 1.1 boolean word that YAML 1.2 treats as a plain
 * string. */
static int is_yaml11_bool(const char *value) {
  static const char *const words[] = {"y",  "Y",   "yes", "Yes", "YES", "n",
                                      "N",  "no",  "No",  "NO",  "on",  "On",
                                      "ON", "off", "Off", "OFF"};
  for (size_t i = 0; i < sizeof(words) / sizeof(words[0]); i++) {
    if (strcmp(value, words[i]) == 0) {
      return 1;
    }
  }
  return 0;
}

/* Whether `value` is a YAML 1.1 sexagesimal literal — an int
 * (^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$) when is_float is 0, or a float
 * (^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$) when 1. A dependency-free
 * stand-in for the other ports' regexes. */
static int is_yaml11_sexagesimal(const char *value, int is_float) {
  size_t n = strlen(value);
  size_t i = 0;
  if (n == 0) {
    return 0;
  }
  if (value[i] == '+' || value[i] == '-') {
    i++;
  }
  if (i >= n) {
    return 0;
  }
  if (is_float) {
    if (!isdigit((unsigned char)value[i])) {
      return 0;
    }
  } else if (!(value[i] >= '1' && value[i] <= '9')) {
    return 0;
  }
  i++;
  while (i < n && (isdigit((unsigned char)value[i]) || value[i] == '_')) {
    i++;
  }
  size_t groups = 0;
  while (i < n && value[i] == ':') {
    i++;
    if (i >= n || !isdigit((unsigned char)value[i])) {
      return 0;
    }
    if (value[i] >= '0' && value[i] <= '5' && i + 1 < n &&
        isdigit((unsigned char)value[i + 1])) {
      i += 2;
    } else {
      i++;
    }
    groups++;
  }
  if (groups == 0) {
    return 0;
  }
  if (is_float) {
    if (i >= n || value[i] != '.') {
      return 0;
    }
    i++;
    while (i < n && (isdigit((unsigned char)value[i]) || value[i] == '_')) {
      i++;
    }
  }
  return i == n;
}

/* Whether `value`'s text is a YAML 1.1 special that a 1.1 parser would resolve
 * to a non-string, so it must never be emitted as a plain scalar (one arm of
 * spec_yaml_is_plain_scalar, SOM §12.5). */
static int is_yaml11_special(const char *value) {
  return is_yaml11_bool(value) || is_yaml11_sexagesimal(value, 0) ||
         is_yaml11_sexagesimal(value, 1);
}

/* ---- the plain-scalar rule (SOM §12.5) ----------------------------------- */

/* Decodes the UTF-8 code point at `s[*i]` (`n` bytes in all) and advances `*i`
 * past it; a malformed sequence yields its first byte and advances by one. */
static unsigned long utf8_next(const unsigned char *s, size_t n, size_t *i) {
  unsigned char c = s[*i];
  size_t len;
  unsigned long cp;
  if (c < 0x80) {
    (*i)++;
    return c;
  } else if ((c & 0xE0) == 0xC0) {
    len = 2;
    cp = c & 0x1F;
  } else if ((c & 0xF0) == 0xE0) {
    len = 3;
    cp = c & 0x0F;
  } else if ((c & 0xF8) == 0xF0) {
    len = 4;
    cp = c & 0x07;
  } else {
    (*i)++;
    return c;
  }
  if (*i + len > n) {
    (*i)++;
    return c;
  }
  for (size_t k = 1; k < len; k++) {
    unsigned char cc = s[*i + k];
    if ((cc & 0xC0) != 0x80) {
      (*i)++;
      return c;
    }
    cp = (cp << 6) | (cc & 0x3F);
  }
  *i += len;
  return cp;
}

static int rule_digit(char c) { return c >= '0' && c <= '9'; }
static int rule_octal(char c) { return c >= '0' && c <= '7'; }
static int rule_hex(char c) {
  return rule_digit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

/* Whether `s[from..n)` is non-empty and every byte satisfies `pred`. */
static int rule_run(const char *s, size_t from, size_t n, int (*pred)(char)) {
  if (from >= n) {
    return 0;
  }
  for (size_t i = from; i < n; i++) {
    if (!pred(s[i])) {
      return 0;
    }
  }
  return 1;
}

/* Whether `s` equals one of the NULL-terminated `words`. */
static int rule_one_of(const char *s, const char *const *words) {
  for (; *words != NULL; words++) {
    if (strcmp(s, *words) == 0) {
      return 1;
    }
  }
  return 0;
}

/* ^(~|null|Null|NULL)$ and ^(true|True|TRUE|false|False|FALSE)$ */
static int rule_core_null_or_bool(const char *v) {
  static const char *const words[] = {"~",     "null",  "Null", "NULL",
                                      "true",  "True",  "TRUE", "false",
                                      "False", "FALSE", NULL};
  return rule_one_of(v, words);
}

/* ^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$ */
static int rule_core_int(const char *v, size_t n) {
  if (n >= 2 && v[0] == '0' && v[1] == 'o' && rule_run(v, 2, n, rule_octal)) {
    return 1;
  }
  if (n >= 2 && v[0] == '0' && v[1] == 'x' && rule_run(v, 2, n, rule_hex)) {
    return 1;
  }
  size_t i = (n > 0 && (v[0] == '-' || v[0] == '+')) ? 1 : 0;
  return rule_run(v, i, n, rule_digit);
}

/* ^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)
 *  |\.(nan|NaN|NAN))$ */
static int rule_core_float(const char *v, size_t n) {
  static const char *const nans[] = {".nan", ".NaN", ".NAN", NULL};
  static const char *const infs[] = {".inf", ".Inf", ".INF", NULL};
  if (rule_one_of(v, nans)) {
    return 1;
  }
  size_t i = (n > 0 && (v[0] == '-' || v[0] == '+')) ? 1 : 0;
  if (rule_one_of(v + i, infs)) {
    return 1;
  }
  if (i < n && v[i] == '.') {
    i++;
    if (i >= n || !rule_digit(v[i])) {
      return 0;
    }
    while (i < n && rule_digit(v[i])) {
      i++;
    }
  } else {
    if (i >= n || !rule_digit(v[i])) {
      return 0;
    }
    while (i < n && rule_digit(v[i])) {
      i++;
    }
    if (i < n && v[i] == '.') {
      i++;
      while (i < n && rule_digit(v[i])) {
        i++;
      }
    }
  }
  if (i < n && (v[i] == 'e' || v[i] == 'E')) {
    i++;
    if (i < n && (v[i] == '-' || v[i] == '+')) {
      i++;
    }
    if (i >= n || !rule_digit(v[i])) {
      return 0;
    }
    while (i < n && rule_digit(v[i])) {
      i++;
    }
  }
  return i == n;
}

/* Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
 * form every runtime prints back identically (see spec_yaml_is_plain_scalar):
 * `true`, `false`, ^-?(0|[1-9][0-9]{0,14})$ (not `-0`), or
 * ^-?(0|[1-9][0-9]*)\.([0-9]+)$ within the digit bounds (not `-0.0`). */
static int rule_canonical_core_scalar(const char *v, size_t n) {
  if (strcmp(v, "true") == 0 || strcmp(v, "false") == 0) {
    return 1;
  }
  if (strcmp(v, "-0") == 0 || strcmp(v, "-0.0") == 0) {
    return 0;
  }
  size_t i = (n > 0 && v[0] == '-') ? 1 : 0;
  /* canonical int */
  if (rule_run(v, i, n, rule_digit) && n - i <= 15 &&
      (n - i == 1 || v[i] != '0')) {
    return 1;
  }
  /* canonical float: whole part, '.', fraction */
  size_t w = i;
  while (w < n && rule_digit(v[w])) {
    w++;
  }
  size_t whole_len = w - i;
  if (whole_len == 0 || (whole_len > 1 && v[i] == '0')) {
    return 0;
  }
  if (w >= n || v[w] != '.' || !rule_run(v, w + 1, n, rule_digit)) {
    return 0;
  }
  const char *fraction = v + w + 1;
  size_t fraction_len = n - (w + 1);
  if (fraction_len > 1 && fraction[fraction_len - 1] == '0') {
    return 0;
  }
  int fraction_zero = fraction_len == 1 && fraction[0] == '0';
  if (whole_len == 1 && v[i] == '0') {
    if (fraction_zero) {
      return 1;
    }
    size_t leading_zeros = 0;
    while (leading_zeros < fraction_len && fraction[leading_zeros] == '0') {
      leading_zeros++;
    }
    return leading_zeros <= 5 && fraction_len - leading_zeros <= 15;
  }
  size_t digits = whole_len + (fraction_zero ? 0 : fraction_len);
  return digits <= 15;
}

int spec_yaml_is_plain_scalar(const char *value) {
  size_t n = strlen(value);
  if (n == 0) {
    return 0;
  }
  const unsigned char *u = (const unsigned char *)value;
  for (size_t i = 0; i < n;) {
    unsigned long c = utf8_next(u, n, &i);
    if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 ||
        c == 0x2029) {
      return 0;
    }
  }
  char first = value[0];
  char last = value[n - 1];
  if (first == ' ' || last == ' ') {
    return 0;
  }
  if (strncmp(value, "---", 3) == 0 || strncmp(value, "...", 3) == 0) {
    return 0;
  }
  if (first == '-') {
    if (n == 1 || value[1] == ' ') {
      return 0;
    }
  } else if (strchr("?:,[]{}#&*!|>'\"%@`", first) != NULL) {
    return 0;
  }
  if (strstr(value, ": ") != NULL || strstr(value, " #") != NULL ||
      last == ':') {
    return 0;
  }
  if (is_yaml11_special(value)) {
    return 0;
  }
  if (rule_core_null_or_bool(value) || rule_core_int(value, n) ||
      rule_core_float(value, n)) {
    return rule_canonical_core_scalar(value, n);
  }
  return 1;
}

/* writeRendered: `<pad><renderedKey>: <first line>` then the remaining repr
 * lines re-indented past key_indent (empty lines stay empty). */
static void write_rendered(SomBuf *out, size_t key_indent,
                           const char *rendered_key, const char *repr) {
  put_pad(out, key_indent);
  som_buf_puts(out, rendered_key);
  som_buf_puts(out, ": ");
  size_t start = 0;
  int first = 1;
  size_t rlen = strlen(repr);
  for (size_t i = 0;; i++) {
    if (i == rlen || repr[i] == '\n') {
      size_t llen = i - start;
      if (first) {
        som_buf_putn(out, repr + start, llen);
        som_buf_putc(out, '\n');
        first = 0;
      } else if (llen == 0) {
        som_buf_putc(out, '\n');
      } else {
        put_pad(out, key_indent);
        som_buf_putn(out, repr + start, llen);
        som_buf_putc(out, '\n');
      }
      if (i == rlen) {
        break;
      }
      start = i + 1;
    }
  }
}

void spec_yaml_write_scalar(SomBuf *out, size_t key_indent, const char *key,
                            const char *value) {
  char *rendered_key = js_json_string(key);
  char *repr = scalar_repr(value);
  write_rendered(out, key_indent, rendered_key, repr);
  free(repr);
  free(rendered_key);
}

/* writeHeader: the file header comment + `version:` line, and the optional
 * `modelVersion:` stamp when non-empty. */
void spec_yaml_write_header(SomBuf *out, const char *model_version) {
  som_buf_puts(
      out, "# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.\n");
  som_buf_puts(out, "version: ");
  som_buf_puti(out, SPEC_YAML_FORMAT_VERSION);
  som_buf_putc(out, '\n');
  if (model_version != NULL && model_version[0] != '\0') {
    char *mv = js_json_string(model_version);
    som_buf_puts(out, "modelVersion: ");
    som_buf_puts(out, mv);
    som_buf_putc(out, '\n');
    free(mv);
  }
}

/* ---- encode ---------------------------------------------------------------
 */

static int is_numeric_or_bool(const char *type_name) {
  return strcmp(type_name, "int") == 0 || strcmp(type_name, "double") == 0 ||
         strcmp(type_name, "num") == 0 || strcmp(type_name, "bool") == 0;
}

/* One encode run: it walks the metadata tree, consuming values from snapshots
 * of the document's stores so anything left unconsumed at the end is a
 * structured error (nothing is silently dropped). */
typedef struct {
  const SpecDocument *doc;
  SomMap content;        /* snapshot copy, consumed as the walk places values */
  SomStrList form_paths; /* remaining unconsumed form paths */
  SomStrList list_paths; /* remaining unconsumed list paths */
  SomMap headlines;      /* snapshot of stored headlines (YRD3), consumed */
  SomMap code_specs;     /* snapshot of stored codeSpecs (codespecs_mapping.md
                            §9.2), consumed */
  SomMap units;          /* snapshot of stored units (SOM §11.2), consumed */
  SomMap changes;        /* snapshot of the heading change ids (SOM §11.2
                            `changes`), comma-joined, consumed */
  SpecSchemaResolver *schemas; /* finds an embedded member's schema; NULL
                                  until needed (then the bundled copies) */
  int owns_schemas;
} YamlEncoder;

static void encoder_init(YamlEncoder *e, const SpecDocument *doc) {
  e->doc = doc;
  som_map_init(&e->content);
  SomStrList paths;
  som_strlist_init(&paths);
  spec_document_content_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *v = spec_document_content(doc, paths.items[i]);
    som_map_set(&e->content, paths.items[i], v != NULL ? v : "");
  }
  som_strlist_free(&paths);
  som_strlist_init(&e->form_paths);
  spec_document_form_paths(doc, &e->form_paths);
  som_strlist_init(&e->list_paths);
  spec_document_list_paths(doc, &e->list_paths);
  som_map_init(&e->headlines);
  SomStrList hpaths;
  som_strlist_init(&hpaths);
  spec_document_headline_paths(doc, &hpaths);
  for (size_t i = 0; i < hpaths.len; i++) {
    const char *h = spec_document_headline(doc, hpaths.items[i]);
    som_map_set(&e->headlines, hpaths.items[i], h != NULL ? h : "");
  }
  som_strlist_free(&hpaths);
  som_map_init(&e->code_specs);
  SomStrList cspaths;
  som_strlist_init(&cspaths);
  spec_document_code_spec_paths(doc, &cspaths);
  for (size_t i = 0; i < cspaths.len; i++) {
    const char *c = spec_document_code_spec(doc, cspaths.items[i]);
    som_map_set(&e->code_specs, cspaths.items[i], c != NULL ? c : "");
  }
  som_strlist_free(&cspaths);
  som_map_init(&e->units);
  SomStrList upaths;
  som_strlist_init(&upaths);
  spec_document_units_paths(doc, &upaths);
  for (size_t i = 0; i < upaths.len; i++) {
    const char *u = spec_document_units(doc, upaths.items[i]);
    som_map_set(&e->units, upaths.items[i], u != NULL ? u : "");
  }
  som_strlist_free(&upaths);
  som_map_init(&e->changes);
  SomStrList chpaths;
  spec_document_changes_paths(doc, &chpaths);
  for (size_t i = 0; i < chpaths.len; i++) {
    const char *c = spec_document_changes_text(doc, chpaths.items[i]);
    som_map_set(&e->changes, chpaths.items[i], c != NULL ? c : "");
  }
  som_strlist_free(&chpaths);
  e->schemas = NULL;
  e->owns_schemas = 0;
}

static SpecSchemaResolver *encoder_schemas(YamlEncoder *e) {
  if (e->schemas == NULL) {
    e->schemas = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    e->owns_schemas = 1;
  }
  return e->schemas;
}

static void encoder_free(YamlEncoder *e) {
  som_map_free(&e->content);
  som_strlist_free(&e->form_paths);
  som_strlist_free(&e->list_paths);
  som_map_free(&e->headlines);
  som_map_free(&e->code_specs);
  som_map_free(&e->units);
  som_map_free(&e->changes);
  if (e->owns_schemas)
    spec_schema_resolver_free(e->schemas);
}

/* Consumes the content snapshot entry at `path`; 1 when present (writing the
 * owned value to `*out`). */
static int encoder_take_content(YamlEncoder *e, const char *path, char **out) {
  const char *v = som_map_get(&e->content, path);
  if (v == NULL) {
    return 0;
  }
  *out = som_strdup(v);
  som_map_remove(&e->content, path);
  return 1;
}

/* Consumes the headline snapshot entry at `path`; 1 when present (writing the
 * owned value to `*out`) (YRD3). */
static int encoder_take_headline(YamlEncoder *e, const char *path, char **out) {
  const char *v = som_map_get(&e->headlines, path);
  if (v == NULL) {
    return 0;
  }
  *out = som_strdup(v);
  som_map_remove(&e->headlines, path);
  return 1;
}

/* Consumes the codeSpec snapshot entry at `path`; 1 when present (writing the
 * owned value to `*out`) (codespecs_mapping.md §9.2). */
static int encoder_take_code_spec(YamlEncoder *e, const char *path,
                                  char **out) {
  const char *v = som_map_get(&e->code_specs, path);
  if (v == NULL) {
    return 0;
  }
  *out = som_strdup(v);
  som_map_remove(&e->code_specs, path);
  return 1;
}

/* Consumes the units snapshot entry at `path`; 1 when present (writing the
 * owned value to `*out`) (SOM §11.2). */
static int encoder_take_units(YamlEncoder *e, const char *path, char **out) {
  const char *v = som_map_get(&e->units, path);
  if (v == NULL) {
    return 0;
  }
  *out = som_strdup(v);
  som_map_remove(&e->units, path);
  return 1;
}

/* Consumes the heading change ids at `path`; 1 when present (writing the owned
 * comma-joined value to `*out`) (SOM §11.2). */
static int encoder_take_changes(YamlEncoder *e, const char *path, char **out) {
  const char *v = som_map_get(&e->changes, path);
  if (v == NULL) {
    return 0;
  }
  *out = som_strdup(v);
  som_map_remove(&e->changes, path);
  return 1;
}

/* The heading change ids as the literal `changes` key: a block YAML list, one
 * item per line, each a plain scalar when it self-verifies, else JSON-quoted
 * (SOM §12.3 rule 6). */
static void encoder_write_changes(SomBuf *b, size_t indent,
                                  const char *joined) {
  put_pad(b, indent);
  som_buf_puts(b, "changes:\n");
  SomStrList items;
  spec_split_changes(joined, &items);
  for (size_t i = 0; i < items.len; i++) {
    put_pad(b, indent + 2);
    som_buf_puts(b, "- ");
    if (spec_yaml_is_plain_scalar(items.items[i])) {
      som_buf_puts(b, items.items[i]);
    } else {
      char *q = som_json_encode_str(items.items[i]);
      som_buf_puts(b, q);
      free(q);
    }
    som_buf_putc(b, '\n');
  }
  som_strlist_free(&items);
}

/* writeText: the text value as stored — a self-verified block scalar (or the
 * JSON-quoted fallback). Runs of empty lines are kept (SOM §12.4). */
static void encoder_write_text(SomBuf *b, size_t indent, const char *key,
                               const char *value) {
  char *repr = scalar_repr(value);
  char *pk = spec_yaml_plain_key(key);
  write_rendered(b, indent, pk, repr);
  free(pk);
  free(repr);
}

/* writeValue: a non-text value (SOM §12.5) — plain when
 * spec_yaml_is_plain_scalar allows it, else the text path. The decision is the
 * rule itself, never a re-parse with this port's own reader, so every runtime
 * writes the same bytes. */
static void encoder_write_value(SomBuf *b, size_t indent, const char *key,
                                const char *value) {
  if (spec_yaml_is_plain_scalar(value)) {
    char *pk = spec_yaml_plain_key(key);
    put_pad(b, indent);
    som_buf_puts(b, pk);
    som_buf_puts(b, ": ");
    som_buf_puts(b, value);
    som_buf_putc(b, '\n');
    free(pk);
  } else {
    encoder_write_text(b, indent, key, value);
  }
}

static int encoder_mapping_body(YamlEncoder *e, const SomMetaNode *node,
                                const char *path, size_t indent, char **out,
                                char **err);

/* writeScalarWithMeta: emits a scalar-valued node (content/scalar/enum leaf or
 * scalar list item) that carries a stored headline, codeSpec and/or units as a
 * `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping (YRD3 +
 * codespecs_mapping.md §9.2 + SOM §12.3 rule 6). The headline/codeSpec/units
 * entries are emitted only when the matching has_* flag is set (at least one
 * is at every call site); the
 * content entry is omitted when
 * has_value is 0; `text` selects the text vs value path for content. */
static void encoder_write_scalar_with_meta(
    SomBuf *b, size_t indent, const char *key, const char *headline,
    int has_headline, const char *code_spec, int has_code_spec,
    const char *units, int has_units, const char *changes, int has_changes,
    const char *value, int has_value, int text) {
  char *pk = spec_yaml_plain_key(key);
  put_pad(b, indent);
  som_buf_puts(b, pk);
  som_buf_puts(b, ":\n");
  free(pk);
  if (has_headline) {
    encoder_write_text(b, indent + 2, "headline", headline);
  }
  if (has_code_spec) {
    encoder_write_text(b, indent + 2, "codeSpec", code_spec);
  }
  if (has_units) {
    encoder_write_text(b, indent + 2, "units", units);
  }
  if (has_changes) {
    encoder_write_changes(b, indent + 2, changes);
  }
  if (has_value) {
    if (text) {
      encoder_write_text(b, indent + 2, "content", value);
    } else {
      encoder_write_value(b, indent + 2, "content", value);
    }
  }
}

/* Writes the embedded value `text` under `key` as YAML structure (SOM §12.3
 * rule 8); 0 (with `*err`) when it does not parse. */
static int encoder_write_embedded(YamlEncoder *e, SomBuf *b, size_t indent,
                                  const char *key, const char *text,
                                  const SpecEmbeddedContent *content,
                                  const char *path, char **err) {
  int rendition = spec_is_embedded_rendition_text(text);
  SpecEmbeddedParse parsed;
  memset(&parsed, 0, sizeof parsed);
  if (!rendition)
    spec_embedded_parse_yaml(text, &parsed);
  if (rendition || parsed.errors_len > 0) {
    set_err(err,
            vcat("the embedded value at `", path, "` does not parse as YAML",
                 rendition ? " (it is a section body, not one fenced yaml "
                             "block)"
                           : ": ",
                 rendition ? "" : parsed.errors[0].message,
                 "; it cannot be written as YAML structure", NULL));
    spec_embedded_parse_free(&parsed);
    return 0;
  }
  const SomJson *value = parsed.value;
  SpecSchemaView *view = spec_embedded_schema_view(content, encoder_schemas(e));
  SomStrList lines;
  int ok = spec_embedded_yaml_lines(value, view, &lines);
  spec_schema_view_free(view);
  if (!ok) {
    set_err(err, vcat("the embedded value at `", path,
                      "` holds a number that is not finite", NULL));
    som_strlist_free(&lines);
    spec_embedded_parse_free(&parsed);
    return 0;
  }
  char *rendered = spec_yaml_plain_key(key);
  int non_empty =
      value != NULL &&
      ((value->type == SOM_JSON_ARRAY && value->as.array.len > 0) ||
       (value->type == SOM_JSON_OBJECT && value->as.object.len > 0));
  put_pad(b, indent);
  som_buf_puts(b, rendered);
  size_t from = 0;
  if (non_empty) {
    som_buf_puts(b, ":\n");
  } else {
    som_buf_puts(b, ": ");
    som_buf_puts(b, lines.items[0]);
    som_buf_putc(b, '\n');
    from = 1;
  }
  for (size_t i = from; i < lines.len; i++) {
    if (lines.items[i][0] != '\0') {
      put_pad(b, indent + 2);
      som_buf_puts(b, lines.items[i]);
    }
    som_buf_putc(b, '\n');
  }
  free(rendered);
  som_strlist_free(&lines);
  spec_embedded_parse_free(&parsed);
  return 1;
}

/* Emits an embedded member (SOM §12.3 rule 8): its value as YAML structure
 * under `key`, or — with a stored headline, codeSpec, units and/or change ids
 * — under the literal `content` key of the extended mapping. */
static int encoder_write_embedded_node(
    YamlEncoder *e, SomBuf *b, size_t indent, const char *key,
    const char *headline, int has_headline, const char *code_spec,
    int has_code_spec, const char *units, int has_units, const char *changes,
    int has_changes, const char *value, int has_value,
    const SpecEmbeddedContent *content, const char *path, char **err) {
  if (!has_headline && !has_code_spec && !has_units && !has_changes) {
    return !has_value ||
           encoder_write_embedded(e, b, indent, key, value, content, path, err);
  }
  char *pk = spec_yaml_plain_key(key);
  put_pad(b, indent);
  som_buf_puts(b, pk);
  som_buf_puts(b, ":\n");
  free(pk);
  if (has_headline)
    encoder_write_text(b, indent + 2, "headline", headline);
  if (has_code_spec)
    encoder_write_text(b, indent + 2, "codeSpec", code_spec);
  if (has_units)
    encoder_write_text(b, indent + 2, "units", units);
  if (has_changes)
    encoder_write_changes(b, indent + 2, changes);
  return !has_value || encoder_write_embedded(e, b, indent + 2, "content",
                                              value, content, path, err);
}

static int encoder_write_form(YamlEncoder *e, SomBuf *b, size_t indent,
                              const char *key, const SomMetaNode *node,
                              const char *path, char **err) {
  int present = strlist_remove_value(&e->form_paths, path);
  SomStrList names;
  som_strlist_init(&names);
  spec_document_form_field_names(e->doc, path, &names);
  char *headline = NULL;
  int has_headline = encoder_take_headline(e, path, &headline);
  char *code_spec = NULL;
  int has_code_spec = encoder_take_code_spec(e, path, &code_spec);
  char *units = NULL;
  int has_units = encoder_take_units(e, path, &units);
  char *changes = NULL;
  int has_changes = encoder_take_changes(e, path, &changes);
  /* The form's preamble — the free text before its first field (SOM §11.4
   * rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping under
   * the literal `content` key, exactly as a section's body does. */
  char *content = NULL;
  int has_content = encoder_take_content(e, path, &content);
  if ((!present || names.len == 0) && !has_headline && !has_code_spec &&
      !has_units && !has_changes && !has_content) {
    som_strlist_free(&names);
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 1;
  }
  for (size_t i = 0; i < names.len; i++) {
    const SomFormFieldMeta *field =
        som_form_meta_field_named(node->form, names.items[i]);
    if (field == NULL) {
      set_err(err, vcat("form `", path, "` holds a field `", names.items[i],
                        "` unknown to the model", NULL));
      som_strlist_free(&names);
      free(headline);
      free(code_spec);
      free(units);
      free(changes);
      free(content);
      return 0;
    }
  }
  som_strlist_free(&names);
  if (has_headline &&
      som_form_meta_field_named(node->form, "headline") != NULL) {
    set_err(err, vcat("cannot emit the stored headline at `", path,
                      "`: the form declares a field literally named "
                      "`headline`",
                      NULL));
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 0;
  }
  if (has_code_spec &&
      som_form_meta_field_named(node->form, "codeSpec") != NULL) {
    set_err(err, vcat("cannot emit the stored codeSpec at `", path,
                      "`: the form declares a field literally named "
                      "`codeSpec`",
                      NULL));
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 0;
  }
  if (has_units && som_form_meta_field_named(node->form, "units") != NULL) {
    set_err(err, vcat("cannot emit the stored units at `", path,
                      "`: the form declares a field literally named "
                      "`units`",
                      NULL));
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 0;
  }
  if (has_changes && som_form_meta_field_named(node->form, "changes") != NULL) {
    set_err(err, vcat("cannot emit the stored changes at `", path,
                      "`: the form declares a field literally named "
                      "`changes`",
                      NULL));
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 0;
  }
  if (has_content && som_form_meta_field_named(node->form, "content") != NULL) {
    set_err(err, vcat("cannot emit the preamble content at `", path,
                      "`: the form declares a field literally named "
                      "`content`",
                      NULL));
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    free(content);
    return 0;
  }
  char *pk = spec_yaml_plain_key(key);
  put_pad(b, indent);
  som_buf_puts(b, pk);
  som_buf_puts(b, ":\n");
  free(pk);
  if (has_headline) {
    encoder_write_text(b, indent + 2, "headline", headline);
  }
  free(headline);
  if (has_code_spec) {
    encoder_write_text(b, indent + 2, "codeSpec", code_spec);
  }
  free(code_spec);
  if (has_units) {
    encoder_write_text(b, indent + 2, "units", units);
  }
  free(units);
  if (has_changes) {
    encoder_write_changes(b, indent + 2, changes);
  }
  free(changes);
  if (has_content) {
    encoder_write_text(b, indent + 2, "content", content);
  }
  free(content);
  if (node->form != NULL) {
    for (size_t i = 0; i < node->form->fields_len; i++) {
      const SomFormFieldMeta *f = &node->form->fields[i];
      const char *v = spec_document_form_field(e->doc, path, f->name);
      if (v == NULL) {
        continue;
      }
      if (is_numeric_or_bool(f->type_name)) {
        encoder_write_value(b, indent + 2, f->name, v);
      } else {
        encoder_write_text(b, indent + 2, f->name, v);
      }
    }
  }
  return 1;
}

static int encoder_write_list(YamlEncoder *e, SomBuf *b, size_t indent,
                              const char *key, const SomMetaNode *node,
                              const char *path, char **err) {
  strlist_remove_value(&e->list_paths, path);
  char *headline = NULL;
  int has_headline = encoder_take_headline(e, path, &headline);
  char *code_spec = NULL;
  int has_code_spec = encoder_take_code_spec(e, path, &code_spec);
  char *units = NULL;
  int has_units = encoder_take_units(e, path, &units);
  char *changes = NULL;
  int has_changes = encoder_take_changes(e, path, &changes);
  const SomStrList *items = spec_document_list_items(e->doc, path);
  if ((items == NULL || items->len == 0) && !has_headline && !has_code_spec &&
      !has_units && !has_changes) {
    free(headline);
    free(code_spec);
    free(units);
    free(changes);
    return 1;
  }
  char *pk = spec_yaml_plain_key(key);
  put_pad(b, indent);
  som_buf_puts(b, pk);
  som_buf_puts(b, ":\n");
  free(pk);
  if (has_headline) {
    encoder_write_text(b, indent + 2, "headline", headline);
  }
  free(headline);
  if (has_code_spec) {
    encoder_write_text(b, indent + 2, "codeSpec", code_spec);
  }
  free(code_spec);
  if (has_units) {
    encoder_write_text(b, indent + 2, "units", units);
  }
  free(units);
  if (has_changes) {
    encoder_write_changes(b, indent + 2, changes);
  }
  free(changes);
  SomStrList used;
  som_strlist_init(&used);
  som_strlist_push_copy(&used, "headline");
  som_strlist_push_copy(&used, "codeSpec");
  som_strlist_push_copy(&used, "units");
  som_strlist_push_copy(&used, "changes");
  long long pos = 0;
  for (size_t i = 0; items != NULL && i < items->len; i++) {
    const char *item_path = items->items[i];
    pos++;
    const char *stored_id = spec_document_item_section_id(e->doc, item_path);
    char *item_key;
    if (stored_id != NULL) {
      item_key = som_strdup(stored_id);
      if (som_strlist_contains(&used, item_key)) {
        set_err(err, vcat("duplicate list item key `", item_key, "` at `", path,
                          "`", NULL));
        free(item_key);
        som_strlist_free(&used);
        return 0;
      }
      som_strlist_push_copy(&used, item_key);
    } else {
      char *n = som_format_i64(pos);
      item_key = vcat(node->member_name, "-", n, NULL);
      free(n);
      long long bump = pos;
      while (som_strlist_contains(&used, item_key)) {
        bump++;
        free(item_key);
        n = som_format_i64(bump);
        item_key = vcat(node->member_name, "-", n, NULL);
        free(n);
      }
      som_strlist_push_copy(&used, item_key);
    }
    if (node->element_node == NULL) {
      /* Scalar list: the item is a direct value — unless it carries a stored
       * headline, codeSpec and/or units, in which case it becomes a
       * `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping (YRD3 +
       * codespecs_mapping.md §9.2 + SOM §12.3 rule 6). */
      char *v = NULL;
      int has_v = encoder_take_content(e, item_path, &v);
      char *ih = NULL;
      int has_ih = encoder_take_headline(e, item_path, &ih);
      char *ics = NULL;
      int has_ics = encoder_take_code_spec(e, item_path, &ics);
      char *iu = NULL;
      int has_iu = encoder_take_units(e, item_path, &iu);
      char *ich = NULL;
      int has_ich = encoder_take_changes(e, item_path, &ich);
      if (has_ih || has_ics || has_iu || has_ich) {
        encoder_write_scalar_with_meta(b, indent + 2, item_key, ih, has_ih, ics,
                                       has_ics, iu, has_iu, ich, has_ich,
                                       has_v ? v : "", has_v, 0);
      } else {
        encoder_write_value(b, indent + 2, item_key, has_v ? v : "");
      }
      free(ih);
      free(ics);
      free(iu);
      free(ich);
      free(v);
    } else {
      char *sub = NULL;
      if (!encoder_mapping_body(e, node->element_node, item_path, indent + 4,
                                &sub, err)) {
        free(item_key);
        som_strlist_free(&used);
        return 0;
      }
      char *ik = spec_yaml_plain_key(item_key);
      if (sub[0] == '\0') {
        put_pad(b, indent + 2);
        som_buf_puts(b, ik);
        som_buf_puts(b, ": {}\n");
      } else {
        put_pad(b, indent + 2);
        som_buf_puts(b, ik);
        som_buf_puts(b, ":\n");
        som_buf_puts(b, sub);
      }
      free(ik);
      free(sub);
    }
    free(item_key);
  }
  som_strlist_free(&used);
  return 1;
}

/* mappingBody: renders the mapping body of `node` at `path` (root, a
 * collapsed section/complex field, or a list item's element), one line per
 * populated entry at `indent`. Empty when nothing under the node is
 * populated. */
static int encoder_mapping_body(YamlEncoder *e, const SomMetaNode *node,
                                const char *path, size_t indent, char **out,
                                char **err) {
  SomBuf b;
  som_buf_init(&b);

  /* The node's own stored headline — the literal `headline` key (YRD3). */
  char *own_headline = NULL;
  if (encoder_take_headline(e, path, &own_headline)) {
    for (size_t i = 0; i < node->children_len; i++) {
      char *ck = spec_yaml_node_key(node->children[i]);
      int clash = strcmp(ck, "headline") == 0;
      free(ck);
      if (clash) {
        char *name = som_meta_node_debug_name(node);
        set_err(err, vcat("cannot emit the stored headline at `", path,
                          "`: a child of ", name,
                          " also serializes as key `headline`", NULL));
        free(name);
        free(own_headline);
        som_buf_free(&b);
        return 0;
      }
    }
    encoder_write_text(&b, indent, "headline", own_headline);
    free(own_headline);
  }

  /* The node's own stored codeSpec — the literal `codeSpec` key
   * (codespecs_mapping.md §9.2). */
  char *own_code_spec = NULL;
  if (encoder_take_code_spec(e, path, &own_code_spec)) {
    for (size_t i = 0; i < node->children_len; i++) {
      char *ck = spec_yaml_node_key(node->children[i]);
      int clash = strcmp(ck, "codeSpec") == 0;
      free(ck);
      if (clash) {
        char *name = som_meta_node_debug_name(node);
        set_err(err, vcat("cannot emit the stored codeSpec at `", path,
                          "`: a child of ", name,
                          " also serializes as key `codeSpec`", NULL));
        free(name);
        free(own_code_spec);
        som_buf_free(&b);
        return 0;
      }
    }
    encoder_write_text(&b, indent, "codeSpec", own_code_spec);
    free(own_code_spec);
  }

  /* The node's own generation units — the literal `units` key, right after
   * `codeSpec` (SOM §12.3 rule 6). */
  char *own_units = NULL;
  if (encoder_take_units(e, path, &own_units)) {
    for (size_t i = 0; i < node->children_len; i++) {
      char *ck = spec_yaml_node_key(node->children[i]);
      int clash = strcmp(ck, "units") == 0;
      free(ck);
      if (clash) {
        char *name = som_meta_node_debug_name(node);
        set_err(err, vcat("cannot emit the stored units at `", path,
                          "`: a child of ", name,
                          " also serializes as key `units`", NULL));
        free(name);
        free(own_units);
        som_buf_free(&b);
        return 0;
      }
    }
    encoder_write_text(&b, indent, "units", own_units);
    free(own_units);
  }

  /* The node's own heading change ids — the literal `changes` key, a YAML
   * list right after `units` (SOM §12.3 rule 6). */
  char *own_changes = NULL;
  if (encoder_take_changes(e, path, &own_changes)) {
    for (size_t i = 0; i < node->children_len; i++) {
      char *ck = spec_yaml_node_key(node->children[i]);
      int clash = strcmp(ck, "changes") == 0;
      free(ck);
      if (clash) {
        char *name = som_meta_node_debug_name(node);
        set_err(err, vcat("cannot emit the stored changes at `", path,
                          "`: a child of ", name,
                          " also serializes as key `changes`", NULL));
        free(name);
        free(own_changes);
        som_buf_free(&b);
        return 0;
      }
    }
    encoder_write_changes(&b, indent, own_changes);
    free(own_changes);
  }

  /* The node's own body text — the literal `content` key (SOM §12.2). */
  char *own = NULL;
  if (encoder_take_content(e, path, &own)) {
    for (size_t i = 0; i < node->children_len; i++) {
      char *ck = spec_yaml_node_key(node->children[i]);
      int clash = strcmp(ck, "content") == 0;
      free(ck);
      if (clash) {
        char *name = som_meta_node_debug_name(node);
        set_err(err, vcat("cannot emit body text at `", path, "`: a child of ",
                          name, " also serializes as key `content`", NULL));
        free(name);
        free(own);
        som_buf_free(&b);
        return 0;
      }
    }
    encoder_write_text(&b, indent, "content", own);
    free(own);
  }

  for (size_t i = 0; i < node->children_len; i++) {
    const SomMetaNode *child = node->children[i];
    char *child_path = spec_path_join(path, som_meta_node_segment(child));
    char *key = spec_yaml_node_key(child);
    int ok = 1;
    if (strcmp(child->kind, SOM_META_KIND_CONTENT) == 0) {
      char *v = NULL;
      int has_v = encoder_take_content(e, child_path, &v);
      char *h = NULL;
      int has_h = encoder_take_headline(e, child_path, &h);
      char *cs = NULL;
      int has_cs = encoder_take_code_spec(e, child_path, &cs);
      char *u = NULL;
      int has_u = encoder_take_units(e, child_path, &u);
      char *ch = NULL;
      int has_ch = encoder_take_changes(e, child_path, &ch);
      SpecEmbeddedContent embedded;
      if (spec_embedded_content_of_meta(child->content_type, &embedded)) {
        ok = encoder_write_embedded_node(
            e, &b, indent, key, h, has_h, cs, has_cs, u, has_u, ch, has_ch,
            has_v ? v : "", has_v, &embedded, child_path, err);
        spec_embedded_content_free(&embedded);
      } else if (has_h || has_cs || has_u || has_ch) {
        encoder_write_scalar_with_meta(&b, indent, key, h, has_h, cs, has_cs, u,
                                       has_u, ch, has_ch, has_v ? v : "", has_v,
                                       1);
      } else if (has_v) {
        encoder_write_text(&b, indent, key, v);
      }
      free(h);
      free(cs);
      free(u);
      free(ch);
      free(v);
    } else if (strcmp(child->kind, SOM_META_KIND_SCALAR) == 0 ||
               strcmp(child->kind, SOM_META_KIND_ENUM_VALUE) == 0) {
      char *v = NULL;
      int has_v = encoder_take_content(e, child_path, &v);
      char *h = NULL;
      int has_h = encoder_take_headline(e, child_path, &h);
      char *cs = NULL;
      int has_cs = encoder_take_code_spec(e, child_path, &cs);
      char *u = NULL;
      int has_u = encoder_take_units(e, child_path, &u);
      char *ch = NULL;
      int has_ch = encoder_take_changes(e, child_path, &ch);
      if (has_h || has_cs || has_u || has_ch) {
        encoder_write_scalar_with_meta(&b, indent, key, h, has_h, cs, has_cs, u,
                                       has_u, ch, has_ch, has_v ? v : "", has_v,
                                       0);
      } else if (has_v) {
        encoder_write_value(&b, indent, key, v);
      }
      free(h);
      free(cs);
      free(u);
      free(ch);
      free(v);
    } else if (strcmp(child->kind, SOM_META_KIND_FORM) == 0) {
      ok = encoder_write_form(e, &b, indent, key, child, child_path, err);
    } else if (strcmp(child->kind, SOM_META_KIND_SECTION) == 0 ||
               strcmp(child->kind, SOM_META_KIND_COMPLEX) == 0) {
      char *sub = NULL;
      ok = encoder_mapping_body(e, child, child_path, indent + 2, &sub, err);
      if (ok && sub[0] != '\0') {
        char *pk = spec_yaml_plain_key(key);
        put_pad(&b, indent);
        som_buf_puts(&b, pk);
        som_buf_puts(&b, ":\n");
        som_buf_puts(&b, sub);
        free(pk);
      }
      free(sub);
    } else if (strcmp(child->kind, SOM_META_KIND_LIST) == 0) {
      ok = encoder_write_list(e, &b, indent, key, child, child_path, err);
    }
    free(key);
    free(child_path);
    if (!ok) {
      som_buf_free(&b);
      return 0;
    }
  }
  *out = som_buf_take(&b);
  return 1;
}

static int encoder_assert_nothing_left(YamlEncoder *e, char **err) {
  SomStrList leftovers;
  som_strlist_init(&leftovers);
  for (size_t i = 0; i < e->content.len; i++) {
    som_strlist_push(
        &leftovers, vcat("content at `", e->content.entries[i].key, "`", NULL));
  }
  for (size_t i = 0; i < e->form_paths.len; i++) {
    som_strlist_push(&leftovers, vcat("form values at `",
                                      e->form_paths.items[i], "`", NULL));
  }
  for (size_t i = 0; i < e->list_paths.len; i++) {
    som_strlist_push(
        &leftovers, vcat("list items at `", e->list_paths.items[i], "`", NULL));
  }
  for (size_t i = 0; i < e->headlines.len; i++) {
    som_strlist_push(&leftovers, vcat("headline at `",
                                      e->headlines.entries[i].key, "`", NULL));
  }
  for (size_t i = 0; i < e->code_specs.len; i++) {
    som_strlist_push(&leftovers, vcat("codeSpec at `",
                                      e->code_specs.entries[i].key, "`", NULL));
  }
  for (size_t i = 0; i < e->units.len; i++) {
    som_strlist_push(&leftovers,
                     vcat("units at `", e->units.entries[i].key, "`", NULL));
  }
  for (size_t i = 0; i < e->changes.len; i++) {
    som_strlist_push(
        &leftovers, vcat("changes at `", e->changes.entries[i].key, "`", NULL));
  }
  if (leftovers.len == 0) {
    som_strlist_free(&leftovers);
    return 1;
  }
  /* sortStrings (ascending). */
  for (size_t i = 1; i < leftovers.len; i++) {
    for (size_t j = i;
         j > 0 && strcmp(leftovers.items[j], leftovers.items[j - 1]) < 0; j--) {
      char *tmp = leftovers.items[j];
      leftovers.items[j] = leftovers.items[j - 1];
      leftovers.items[j - 1] = tmp;
    }
  }
  char *joined = som_strlist_join(&leftovers, "; ");
  som_strlist_free(&leftovers);
  set_err(err, vcat("document holds values the metadata tree cannot place: ",
                    joined, NULL));
  free(joined);
  return 0;
}

char *encode_yaml(const SpecDocument *document, const SomMetaTree *tree,
                  const char *model_version, char **err) {
  return encode_yaml_with_review(document, tree, model_version, NULL, err);
}

char *encode_yaml_with_review(const SpecDocument *document,
                              const SomMetaTree *tree,
                              const char *model_version,
                              const YamlValue *review, char **err) {
  return encode_yaml_with_schemas(document, tree, model_version, review, NULL,
                                  err);
}

char *encode_yaml_with_schemas(const SpecDocument *document,
                               const SomMetaTree *tree,
                               const char *model_version,
                               const YamlValue *review,
                               SpecSchemaResolver *schemas, char **err) {
  SomBuf out;
  som_buf_init(&out);
  spec_yaml_write_header(&out, model_version);
  YamlEncoder e;
  encoder_init(&e, document);
  e.schemas = schemas;
  char *body = NULL;
  if (!encoder_mapping_body(&e, tree->root, som_meta_node_segment(tree->root),
                            4, &body, err)) {
    encoder_free(&e);
    som_buf_free(&out);
    return NULL;
  }
  if (!encoder_assert_nothing_left(&e, err)) {
    free(body);
    encoder_free(&e);
    som_buf_free(&out);
    return NULL;
  }
  encoder_free(&e);
  /* The root key is the only record of which document root the file is, so
   * an empty document keeps it, with an empty body (SOM §12.3 rule 4). */
  som_buf_puts(&out, "document:\n");
  char *nk = spec_yaml_node_key(tree->root);
  char *pk = spec_yaml_plain_key(nk);
  som_buf_puts(&out, "  ");
  som_buf_puts(&out, pk);
  if (body[0] == '\0') {
    som_buf_puts(&out, ": {}\n");
  } else {
    som_buf_puts(&out, ":\n");
    som_buf_puts(&out, body);
  }
  free(pk);
  free(nk);
  free(body);
  if (review != NULL) {
    spec_yaml_write_review_pass(&out, review);
  }
  return som_buf_take(&out);
}

/* ---- decode ---------------------------------------------------------------
 */

/* Deep-clones a parsed YAML value (the `review:` pass is returned owned). */
static YamlValue *clone_yaml(const YamlValue *v);

static YamlValue *clone_yaml(const YamlValue *v) {
  YamlValue *out = calloc(1, sizeof(YamlValue));
  out->type = v->type;
  switch (v->type) {
  case YAML_MAP:
    out->as.map.len = v->as.map.len;
    out->as.map.cap = v->as.map.len;
    if (v->as.map.len > 0) {
      out->as.map.entries = calloc(v->as.map.len, sizeof(YamlMapEntry));
      for (size_t i = 0; i < v->as.map.len; i++) {
        out->as.map.entries[i].key = som_strdup(v->as.map.entries[i].key);
        out->as.map.entries[i].value = clone_yaml(v->as.map.entries[i].value);
      }
    }
    break;
  case YAML_SEQ:
    out->as.seq.len = v->as.seq.len;
    out->as.seq.cap = v->as.seq.len;
    if (v->as.seq.len > 0) {
      out->as.seq.items = calloc(v->as.seq.len, sizeof(YamlValue *));
      for (size_t i = 0; i < v->as.seq.len; i++) {
        out->as.seq.items[i] = clone_yaml(v->as.seq.items[i]);
      }
    }
    break;
  case YAML_STR:
    out->as.str = som_strdup(v->as.str);
    break;
  case YAML_INT:
    out->as.integer = v->as.integer;
    break;
  case YAML_BOOL:
    out->as.boolean = v->as.boolean;
    break;
  case YAML_NULL:
    break;
  case YAML_FLOAT:
    out->as.real = v->as.real;
    break;
  }
  out->plain = v->plain;
  return out;
}

/* Whether `t` is a YAML 1.2 core-schema float spelling with digits:
 * [-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)? (SOM §12.5). A
 * decimal integer matches too; the caller tries the int forms first. */
static int is_plain_float(const char *t) {
  size_t i = 0;
  if (t[i] == '-' || t[i] == '+') {
    i++;
  }
  size_t int_digits = 0;
  while (t[i] >= '0' && t[i] <= '9') {
    i++;
    int_digits++;
  }
  size_t frac_digits = 0;
  if (t[i] == '.') {
    i++;
    while (t[i] >= '0' && t[i] <= '9') {
      i++;
      frac_digits++;
    }
  }
  if (int_digits == 0 && frac_digits == 0) {
    return 0;
  }
  if (t[i] == 'e' || t[i] == 'E') {
    i++;
    if (t[i] == '-' || t[i] == '+') {
      i++;
    }
    size_t exp_digits = 0;
    while (t[i] >= '0' && t[i] <= '9') {
      i++;
      exp_digits++;
    }
    if (exp_digits == 0) {
      return 0;
    }
  }
  return t[i] == '\0';
}

/* Whether `t` is `<prefix>` followed by one or more digits of `base`
 * (8 → [0-7], 16 → [0-9a-fA-F]). */
static int is_radix_int(const char *t, const char *prefix, int base) {
  size_t n = strlen(prefix);
  if (strncmp(t, prefix, n) != 0 || t[n] == '\0') {
    return 0;
  }
  for (const char *p = t + n; *p != '\0'; p++) {
    int ok = base == 8 ? (*p >= '0' && *p <= '7') : isxdigit((unsigned char)*p);
    if (!ok) {
      return 0;
    }
  }
  return 1;
}

static int str_in(const char *t, const char *const *words, size_t n) {
  for (size_t i = 0; i < n; i++) {
    if (strcmp(t, words[i]) == 0) {
      return 1;
    }
  }
  return 0;
}

static YamlValue *new_float(double d) {
  YamlValue *out = calloc(1, sizeof(YamlValue));
  out->type = YAML_FLOAT;
  out->as.real = d;
  return out;
}

/* Types the plain review scalar `t` by the YAML 1.2 core schema (SOM §12.5):
 * `~` / `null` / `Null` / `NULL` → null; `true|True|TRUE|false|False|FALSE`
 * → bool; `0o[0-7]+` / `0x[0-9a-fA-F]+` → int; a decimal integer outside the
 * signed 64-bit range (the parser leaves it a plain string, never saturated)
 * or a float spelling → float, as do `[-+]?.inf` (any case form) and `.nan`.
 * A decimal integer within range is already a YAML_INT from the parser.
 * Returns NULL when `t` is a string. */
static YamlValue *review_core_scalar(const char *t) {
  static const char *const nulls[] = {"~", "null", "Null", "NULL"};
  static const char *const trues[] = {"true", "True", "TRUE"};
  static const char *const falses[] = {"false", "False", "FALSE"};
  static const char *const infs[] = {".inf", ".Inf", ".INF"};
  static const char *const nans[] = {".nan", ".NaN", ".NAN"};
  if (str_in(t, nulls, 4)) {
    YamlValue *out = calloc(1, sizeof(YamlValue));
    out->type = YAML_NULL;
    return out;
  }
  if (str_in(t, trues, 3) || str_in(t, falses, 3)) {
    YamlValue *out = calloc(1, sizeof(YamlValue));
    out->type = YAML_BOOL;
    out->as.boolean = t[0] == 't' || t[0] == 'T';
    return out;
  }
  if (is_radix_int(t, "0o", 8) || is_radix_int(t, "0x", 16)) {
    int base = t[1] == 'o' ? 8 : 16;
    errno = 0;
    unsigned long long u = strtoull(t + 2, NULL, base);
    if (errno == ERANGE || u > 9223372036854775807ULL) {
      /* Beyond the signed 64-bit range: the nearest double, as for decimal. */
      double d = 0;
      for (const char *p = t + 2; *p != '\0'; p++) {
        int digit = isdigit((unsigned char)*p)
                        ? *p - '0'
                        : tolower((unsigned char)*p) - 'a' + 10;
        d = d * base + digit;
      }
      return new_float(d);
    }
    YamlValue *out = calloc(1, sizeof(YamlValue));
    out->type = YAML_INT;
    out->as.integer = (long long)u;
    return out;
  }
  const char *u = (t[0] == '-' || t[0] == '+') ? t + 1 : t;
  if (str_in(u, infs, 3)) {
    /* strtod accepts "inf" in every locale; no libm needed. */
    double inf = strtod("inf", NULL);
    return new_float(t[0] == '-' ? -inf : inf);
  }
  if (str_in(t, nans, 3)) {
    return new_float(strtod("nan", NULL));
  }
  if (is_plain_float(t)) {
    return new_float(strtod(t, NULL));
  }
  return NULL;
}

/* Deep-clones the `review:` pass, typing its plain scalars the way a YAML
 * 1.2 core-schema reader (the Dart reference's package:yaml) does — SOM
 * §12.5: null, bool, int (decimal within the signed 64-bit range, `0o`
 * octal, `0x` hex), float (a decimal integer beyond 64 bits, a float
 * spelling, `.inf` / `-.inf` / `.nan`), else string; an empty value is null;
 * and a JSON flow collection (`["a"]`, what the review writer emits for a
 * list) → its sequence / map. Quoted and block scalars always stay strings.
 * The `document:` pass is never typed (its scalars are the model's raw
 * text). */
static YamlValue *clone_review(const YamlValue *v) {
  if (v->type == YAML_MAP && v->plain && v->as.map.len == 0) {
    YamlValue *out = calloc(1, sizeof(YamlValue));
    out->type = YAML_NULL;
    return out;
  }
  if (v->type == YAML_STR && v->plain) {
    const char *t = v->as.str;
    YamlValue *out = review_core_scalar(t);
    if (out == NULL && (t[0] == '[' || t[0] == '{')) {
      SomJson *j = som_json_parse(t, NULL);
      if (j != NULL) {
        out = yaml_value_from_json(j);
        som_json_free(j);
      }
    }
    if (out != NULL) {
      return out;
    }
  }
  if (v->type == YAML_MAP || v->type == YAML_SEQ) {
    YamlValue *out = calloc(1, sizeof(YamlValue));
    out->type = v->type;
    if (v->type == YAML_MAP) {
      out->as.map.len = v->as.map.len;
      out->as.map.cap = v->as.map.len;
      if (v->as.map.len > 0) {
        out->as.map.entries = calloc(v->as.map.len, sizeof(YamlMapEntry));
        for (size_t i = 0; i < v->as.map.len; i++) {
          out->as.map.entries[i].key = som_strdup(v->as.map.entries[i].key);
          out->as.map.entries[i].value =
              clone_review(v->as.map.entries[i].value);
        }
      }
    } else {
      out->as.seq.len = v->as.seq.len;
      out->as.seq.cap = v->as.seq.len;
      if (v->as.seq.len > 0) {
        out->as.seq.items = calloc(v->as.seq.len, sizeof(YamlValue *));
        for (size_t i = 0; i < v->as.seq.len; i++) {
          out->as.seq.items[i] = clone_review(v->as.seq.items[i]);
        }
      }
    }
    return out;
  }
  return clone_yaml(v);
}

static YamlValue *new_empty_map(void) {
  YamlValue *v = calloc(1, sizeof(YamlValue));
  v->type = YAML_MAP;
  return v;
}

/* versionRepr: the raw parsed `version:` value for the unsupported-version
 * error message (a non-scalar mapping renders as "[object Object]",
 * mirroring JS/TS string interpolation). Owned result. */
static char *version_repr(const YamlValue *v) {
  if (v != NULL && v->type == YAML_MAP) {
    return som_strdup("[object Object]");
  }
  return parsed_scalar_str(v);
}

/* decoderScalarOf: coerces a parsed leaf value to the document's string
 * store. The hand-rolled parser yields an empty mapping for a bare `key:`
 * (where a real YAML parser yields null), so an *empty* mapping counts as the
 * empty string; a populated mapping or a sequence is still a structural
 * error. Returns 1 writing owned `*out`, or 0 writing `*err`. */
static int decoder_scalar_of(const YamlValue *value, const char *where,
                             char **out, char **err) {
  if (value == NULL) {
    *out = som_strdup("");
    return 1;
  }
  if (value->type == YAML_SEQ ||
      (value->type == YAML_MAP && value->as.map.len > 0)) {
    set_err(err, vcat("expected a scalar value at `", where, "`", NULL));
    return 0;
  }
  if (value->type == YAML_MAP) {
    *out = som_strdup("");
    return 1;
  }
  *out = parsed_scalar_str(value);
  return 1;
}

typedef struct {
  SpecDocument *doc;
  const SomMetaTree *tree;
  SpecSchemaResolver *schemas; /* NULL until needed (the bundled copies) */
  int owns_schemas;
  /* Why the full reader did not read the document, when it did not (owned;
   * NULL when it read or was not needed). */
  char *full_error;
} YamlDecoder;

static SpecSchemaResolver *decoder_schemas(YamlDecoder *d) {
  if (d->schemas == NULL) {
    d->schemas = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    d->owns_schemas = 1;
  }
  return d->schemas;
}

/* The heading change ids of a `changes:` key (SOM §12.3 rule 6): a YAML list
 * of scalars, each kept as written; a scalar is read as the text of a
 * heading's `changes` value. A mapping with entries, or a list item that is
 * not a scalar, does not read. */
static int decoder_load_changes(YamlDecoder *d, const YamlValue *value,
                                const char *path, char **err) {
  SomStrList items;
  som_strlist_init(&items);
  char *where = vcat(path, " (changes)", NULL);
  int ok = 1;
  if (value != NULL && value->type == YAML_SEQ) {
    for (size_t i = 0; i < value->as.seq.len && ok; i++) {
      char *s = NULL;
      ok = decoder_scalar_of(value->as.seq.items[i], where, &s, err);
      if (ok)
        som_strlist_push(&items, s);
    }
  } else if (value != NULL) {
    char *text = NULL;
    ok = decoder_scalar_of(value, where, &text, err);
    if (ok && text[0] != '\0') {
      som_strlist_free(&items);
      spec_split_changes(text, &items);
    }
    free(text);
  }
  free(where);
  if (ok)
    spec_document_set_changes(d->doc, path, &items);
  som_strlist_free(&items);
  return ok;
}

/* Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
 * mapping holding `content` and at least one of `headline`, `codeSpec`,
 * `units`, `changes`, and no other key, is the extended form of a member that
 * carries them; its `content` is the value. The value is stored as its
 * canonical YAML text (keys in its schema's order). */
static int decoder_load_embedded(YamlDecoder *d,
                                 const SpecEmbeddedContent *content,
                                 const char *path, const char *key,
                                 const YamlValue *value,
                                 const SpecYamlNode *full, char **err) {
  if (d->full_error != NULL) {
    set_err(err, vcat("embedded value `", key, "` at `", path,
                      "`: the document does not read as YAML: ", d->full_error,
                      NULL));
    return 0;
  }
  if (full == NULL) {
    set_err(err, vcat("embedded value `", key, "` at `", path,
                      "`: its node was not found", NULL));
    return 0;
  }
  static const char *const reserved[] = {"headline", "codeSpec", "units",
                                         "changes", "content"};
  const SpecYamlNode *node = full;
  if (spec_yaml_full_is_map(full)) {
    int all_reserved = 1, has_content = 0, has_other = 0;
    size_t n = spec_yaml_full_map_len(full);
    for (size_t i = 0; i < n; i++) {
      char *k = spec_yaml_full_key_text(spec_yaml_full_map_key(full, i));
      int known = 0;
      for (size_t r = 0; k != NULL && r < 5; r++)
        known = known || strcmp(k, reserved[r]) == 0;
      if (k == NULL || !known)
        all_reserved = 0;
      if (k != NULL && strcmp(k, "content") == 0)
        has_content = 1;
      if (k != NULL && strcmp(k, "content") != 0)
        has_other = 1;
      free(k);
    }
    if (all_reserved && has_content && has_other) {
      for (size_t i = 0; i < n; i++) {
        char *k = spec_yaml_full_key_text(spec_yaml_full_map_key(full, i));
        const YamlValue *v = value != NULL && value->type == YAML_MAP
                                 ? yaml_get(value, k)
                                 : NULL;
        int ok = 1;
        char *text = NULL;
        if (strcmp(k, "headline") == 0) {
          char *where = vcat(path, " (headline)", NULL);
          ok = decoder_scalar_of(v, where, &text, err);
          free(where);
          if (ok)
            spec_document_set_headline(d->doc, path, text);
        } else if (strcmp(k, "codeSpec") == 0) {
          char *where = vcat(path, " (codeSpec)", NULL);
          ok = decoder_scalar_of(v, where, &text, err);
          free(where);
          if (ok)
            spec_document_set_code_spec(d->doc, path, text);
        } else if (strcmp(k, "units") == 0) {
          char *where = vcat(path, " (units)", NULL);
          ok = decoder_scalar_of(v, where, &text, err);
          free(where);
          if (ok)
            spec_document_set_units(d->doc, path, text);
        } else if (strcmp(k, "changes") == 0) {
          ok = decoder_load_changes(d, v, path, err);
        } else {
          node = spec_yaml_full_map_value(full, i);
        }
        free(text);
        free(k);
        if (!ok)
          return 0;
      }
    }
  }
  char *verr = NULL;
  SomJson *json = spec_yaml_full_value(node, &verr);
  if (json == NULL) {
    set_err(err, vcat("embedded value `", key, "` at `", path,
                      "`: ", verr != NULL ? verr : "it does not read", NULL));
    free(verr);
    return 0;
  }
  SpecSchemaView *view = spec_embedded_schema_view(content, decoder_schemas(d));
  char *text = spec_write_embedded_yaml(json, view);
  spec_schema_view_free(view);
  som_json_free(json);
  if (text == NULL) {
    set_err(err, vcat("embedded value `", key, "` at `", path,
                      "`: a number is not finite", NULL));
    return 0;
  }
  spec_document_set_content_raw(d->doc, path, text);
  free(text);
  return 1;
}

static const SomMetaNode *decoder_child_by_key(const SomMetaNode *node,
                                               const char *key) {
  for (size_t i = 0; i < node->children_len; i++) {
    char *nk = spec_yaml_node_key(node->children[i]);
    int hit = strcmp(nk, key) == 0;
    free(nk);
    if (hit) {
      return node->children[i];
    }
  }
  return NULL;
}

static char *decoder_expected_keys(const SomMetaNode *node) {
  SomStrList out;
  som_strlist_init(&out);
  for (size_t i = 0; i < node->children_len; i++) {
    char *nk = spec_yaml_node_key(node->children[i]);
    som_strlist_push(&out, vcat("`", nk, "`", NULL));
    free(nk);
  }
  som_strlist_push_copy(&out, "`content`");
  som_strlist_push_copy(&out, "`headline`");
  som_strlist_push_copy(&out, "`codeSpec`");
  som_strlist_push_copy(&out, "`units`");
  som_strlist_push_copy(&out, "`changes`");
  char *joined = som_strlist_join(&out, ", ");
  som_strlist_free(&out);
  return joined;
}

static int decoder_load_mapping(YamlDecoder *d, const SomMetaNode *node,
                                const char *path, const YamlValue *body,
                                const SpecYamlNode *full, char **err);

/* loadScalarWithMeta: loads a headline-/codeSpec-/units-extended scalar node
 * (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only
 * the literal keys `headline`, `codeSpec`, `units` and `content`. */
static int decoder_load_scalar_with_meta(YamlDecoder *d, const char *path,
                                         const char *key,
                                         const YamlValue *value, char **err) {
  for (size_t i = 0; i < value->as.map.len; i++) {
    const char *name = value->as.map.entries[i].key;
    const YamlValue *v = value->as.map.entries[i].value;
    if (strcmp(name, "headline") == 0) {
      char *where = vcat(path, " (headline)", NULL);
      char *s = NULL;
      int ok = decoder_scalar_of(v, where, &s, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_headline(d->doc, path, s);
      free(s);
    } else if (strcmp(name, "codeSpec") == 0) {
      char *where = vcat(path, " (codeSpec)", NULL);
      char *s = NULL;
      int ok = decoder_scalar_of(v, where, &s, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_code_spec(d->doc, path, s);
      free(s);
    } else if (strcmp(name, "units") == 0) {
      char *where = vcat(path, " (units)", NULL);
      char *s = NULL;
      int ok = decoder_scalar_of(v, where, &s, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_units(d->doc, path, s);
      free(s);
    } else if (strcmp(name, "changes") == 0) {
      if (!decoder_load_changes(d, v, path, err)) {
        return 0;
      }
    } else if (strcmp(name, "content") == 0) {
      char *where = vcat(path, "/content", NULL);
      char *s = NULL;
      int ok = decoder_scalar_of(v, where, &s, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_content(d->doc, path, s);
      free(s);
    } else {
      set_err(err,
              vcat("scalar node `", key, "` at `", path,
                   "` may only hold "
                   "`headline`/`codeSpec`/`units`/`changes`/`content` keys "
                   "when written as a mapping, found `",
                   name, "`", NULL));
      return 0;
    }
  }
  return 1;
}

static int decoder_load_list(YamlDecoder *d, const SomMetaNode *node,
                             const char *path, const YamlValue *items,
                             const SpecYamlNode *full, char **err) {
  size_t member_len = strlen(node->member_name);
  for (size_t i = 0; i < items->as.map.len; i++) {
    const char *key = items->as.map.entries[i].key;
    const YamlValue *value = items->as.map.entries[i].value;
    if (strcmp(key, "headline") == 0) {
      /* The list container's own stored headline (YRD3), not an item. */
      char *where = vcat(path, " (headline)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_headline(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "codeSpec") == 0) {
      /* The list container's own stored codeSpec (codespecs_mapping.md §9.2),
       * not an item. */
      char *where = vcat(path, " (codeSpec)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_code_spec(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "units") == 0) {
      /* The own stored generation units (SOM §11.2). */
      char *where = vcat(path, " (units)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_units(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "changes") == 0) {
      /* The list container's own heading change ids (SOM §11.2). */
      if (!decoder_load_changes(d, value, path, err)) {
        return 0;
      }
      continue;
    }
    /* anonymous: ^<memberName>-[0-9]+$ */
    int anonymous = strncmp(key, node->member_name, member_len) == 0 &&
                    key[member_len] == '-' &&
                    som_is_all_digits(key + member_len + 1);
    char *item_path = NULL;
    if (anonymous) {
      item_path = spec_document_add_list_item(d->doc, path);
    } else {
      SpecSectionIdError id_err;
      spec_section_id_error_init(&id_err);
      item_path = spec_document_add_list_item_with_section_id(d->doc, path, key,
                                                              &id_err);
      if (item_path == NULL) {
        /* Byte-match the Go *SpecSectionIDCollision Error() string. */
        set_err(err,
                vcat("SpecSectionIdCollision: section id \"", key,
                     "\" is already used in list \"", path,
                     "\"; section ids within a list must be unique.", NULL));
        spec_section_id_error_free(&id_err);
        return 0;
      }
      spec_section_id_error_free(&id_err);
    }
    if (node->element_node == NULL) {
      /* Scalar list item: the value is the item itself — or a
       * `{headline: …, content: …}` mapping when it carries a stored
       * headline (YRD3). The hand-rolled parser cannot distinguish a bare
       * `key:` (null) from `key: {}`, so an empty mapping counts as "no
       * value" here. */
      if (value->type == YAML_SEQ) {
        set_err(err, vcat("scalar list item `", key, "` at `", path,
                          "` must hold a scalar", NULL));
        free(item_path);
        return 0;
      }
      if (value->type == YAML_MAP) {
        if (value->as.map.len > 0 &&
            !decoder_load_scalar_with_meta(d, item_path, key, value, err)) {
          free(item_path);
          return 0;
        }
        free(item_path);
        continue;
      }
      char *v = parsed_scalar_str(value);
      spec_document_set_content(d->doc, item_path, v);
      free(v);
      free(item_path);
      continue;
    }
    if (value->type != YAML_MAP) {
      set_err(err,
              vcat("list item `", key, "` at `", path,
                   "` must hold a mapping (use `{}` for an empty item)", NULL));
      free(item_path);
      return 0;
    }
    if (!decoder_load_mapping(d, node->element_node, item_path, value,
                              spec_yaml_full_child(full, key), err)) {
      free(item_path);
      return 0;
    }
    free(item_path);
  }
  return 1;
}

static int decoder_load_child(YamlDecoder *d, const SomMetaNode *child,
                              const char *path, const char *key,
                              const YamlValue *value, const SpecYamlNode *full,
                              char **err) {
  if (strcmp(child->kind, SOM_META_KIND_CONTENT) == 0) {
    SpecEmbeddedContent embedded;
    if (spec_embedded_content_of_meta(child->content_type, &embedded)) {
      int ok = decoder_load_embedded(d, &embedded, path, key, value, full, err);
      spec_embedded_content_free(&embedded);
      return ok;
    }
  }
  if (strcmp(child->kind, SOM_META_KIND_CONTENT) == 0 ||
      strcmp(child->kind, SOM_META_KIND_SCALAR) == 0 ||
      strcmp(child->kind, SOM_META_KIND_ENUM_VALUE) == 0) {
    /* A populated mapping is a headline-/codeSpec-extended scalar node
     * (YRD3 + codespecs_mapping.md §9.2): `{headline: …, codeSpec: …, content:
     * …}`. An empty mapping is the hand-rolled parser's spelling of a bare
     * `key:` and stays
     * the empty scalar. */
    if (value != NULL && value->type == YAML_MAP && value->as.map.len > 0) {
      return decoder_load_scalar_with_meta(d, path, key, value, err);
    }
    char *v = NULL;
    if (!decoder_scalar_of(value, path, &v, err)) {
      return 0;
    }
    spec_document_set_content(d->doc, path, v);
    free(v);
    return 1;
  }
  if (strcmp(child->kind, SOM_META_KIND_FORM) == 0) {
    if (value->type != YAML_MAP) {
      set_err(err, vcat("form `", key, "` at `", path,
                        "` must hold a field mapping", NULL));
      return 0;
    }
    for (size_t i = 0; i < value->as.map.len; i++) {
      const char *name = value->as.map.entries[i].key;
      const SomFormFieldMeta *field =
          som_form_meta_field_named(child->form, name);
      if (field == NULL) {
        if (strcmp(name, "headline") == 0) {
          /* The form section's own stored headline (YRD3). */
          char *where = vcat(path, " (headline)", NULL);
          char *hv = NULL;
          int ok = decoder_scalar_of(value->as.map.entries[i].value, where, &hv,
                                     err);
          free(where);
          if (!ok) {
            return 0;
          }
          spec_document_set_headline(d->doc, path, hv);
          free(hv);
          continue;
        }
        if (strcmp(name, "codeSpec") == 0) {
          /* The form section's own stored codeSpec (codespecs_mapping.md §9.2).
           */
          char *where = vcat(path, " (codeSpec)", NULL);
          char *cv = NULL;
          int ok = decoder_scalar_of(value->as.map.entries[i].value, where, &cv,
                                     err);
          free(where);
          if (!ok) {
            return 0;
          }
          spec_document_set_code_spec(d->doc, path, cv);
          free(cv);
          continue;
        }
        if (strcmp(name, "units") == 0) {
          /* The own stored generation units (SOM §11.2). */
          char *where = vcat(path, " (units)", NULL);
          char *cv = NULL;
          int ok = decoder_scalar_of(value->as.map.entries[i].value, where, &cv,
                                     err);
          free(where);
          if (!ok) {
            return 0;
          }
          spec_document_set_units(d->doc, path, cv);
          free(cv);
          continue;
        }
        if (strcmp(name, "changes") == 0) {
          /* The form's own heading change ids (SOM §11.2) — only reachable
           * when the model declares no field literally named `changes`. */
          if (!decoder_load_changes(d, value->as.map.entries[i].value, path,
                                    err)) {
            return 0;
          }
          continue;
        }
        if (strcmp(name, "content") == 0) {
          /* The form section's preamble (SOM §11.4 rule 7 / §12.2). A declared
           * field literally named `content` wins — it is resolved above. */
          char *where = vcat(path, "/content", NULL);
          char *pv = NULL;
          int ok = decoder_scalar_of(value->as.map.entries[i].value, where, &pv,
                                     err);
          free(where);
          if (!ok) {
            return 0;
          }
          spec_document_set_content(d->doc, path, pv);
          free(pv);
          continue;
        }
        set_err(err, vcat("form `", path, "` has no field `", name,
                          "` in the model", NULL));
        return 0;
      }
      char *where = vcat(path, ".", name, NULL);
      char *v = NULL;
      int ok =
          decoder_scalar_of(value->as.map.entries[i].value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_form_field(d->doc, path, name, v);
      free(v);
    }
    return 1;
  }
  if (strcmp(child->kind, SOM_META_KIND_SECTION) == 0 ||
      strcmp(child->kind, SOM_META_KIND_COMPLEX) == 0) {
    if (value->type != YAML_MAP) {
      set_err(err, vcat("section `", key, "` at `", path,
                        "` must hold a mapping, not a scalar", NULL));
      return 0;
    }
    return decoder_load_mapping(d, child, path, value, full, err);
  }
  if (strcmp(child->kind, SOM_META_KIND_LIST) == 0) {
    if (value->type != YAML_MAP) {
      set_err(err, vcat("list `", key, "` at `", path,
                        "` must hold an item mapping", NULL));
      return 0;
    }
    return decoder_load_list(d, child, path, value, full, err);
  }
  return 1;
}

static int decoder_load_mapping(YamlDecoder *d, const SomMetaNode *node,
                                const char *path, const YamlValue *body,
                                const SpecYamlNode *full, char **err) {
  for (size_t i = 0; i < body->as.map.len; i++) {
    const char *key = body->as.map.entries[i].key;
    const YamlValue *value = body->as.map.entries[i].value;
    const SomMetaNode *child = decoder_child_by_key(node, key);
    if (child != NULL) {
      char *child_path = spec_path_join(path, som_meta_node_segment(child));
      int ok = decoder_load_child(d, child, child_path, key, value,
                                  spec_yaml_full_child(full, key), err);
      free(child_path);
      if (!ok) {
        return 0;
      }
      continue;
    }
    if (strcmp(key, "content") == 0) {
      char *where = vcat(path, "/content", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_content(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "headline") == 0) {
      char *where = vcat(path, " (headline)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_headline(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "codeSpec") == 0) {
      char *where = vcat(path, " (codeSpec)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_code_spec(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "units") == 0) {
      char *where = vcat(path, " (units)", NULL);
      char *v = NULL;
      int ok = decoder_scalar_of(value, where, &v, err);
      free(where);
      if (!ok) {
        return 0;
      }
      spec_document_set_units(d->doc, path, v);
      free(v);
      continue;
    }
    if (strcmp(key, "changes") == 0) {
      if (!decoder_load_changes(d, value, path, err)) {
        return 0;
      }
      continue;
    }
    char *name = som_meta_node_debug_name(node);
    char *expected = decoder_expected_keys(node);
    set_err(err,
            vcat("key `", key, "` under `", path, "` matches no member of ",
                 name, " (expected one of: ", expected, ")", NULL));
    free(expected);
    free(name);
    return 0;
  }
  return 1;
}

int decode_yaml(const char *yaml_text, const SomMetaTree *tree,
                SpecYamlContents *out, char **err) {
  return decode_yaml_with_schemas(yaml_text, tree, NULL, out, err);
}

int decode_yaml_with_schemas(const char *yaml_text, const SomMetaTree *tree,
                             SpecSchemaResolver *schemas, SpecYamlContents *out,
                             char **err) {
  /* Blank input is not a mapping (Go leaves root nil for blank text). */
  const char *p = yaml_text;
  while (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n') {
    p++;
  }
  YamlValue *root = NULL;
  if (*p != '\0') {
    /* The text is read before the tree is looked at: a line the reader cannot
     * read refuses the document (yamlstrict1), never a shorter document. */
    YamlSyntaxError syntax;
    root = yaml_parse_checked(yaml_text, &syntax);
    if (root == NULL) {
      set_err(err, syntax.message);
      return 0;
    }
  }
  if (root == NULL || root->type != YAML_MAP) {
    yaml_value_free(root);
    set_err(
        err,
        som_strdup(
            "not a *.tomspecs.yaml mapping (expected version/document keys)"));
    return 0;
  }

  const YamlValue *version = yaml_get(root, "version");
  char *vstr = parsed_scalar_str(version);
  if (version == NULL || strcmp(vstr, "2") != 0) {
    char *msg;
    if (version == NULL) {
      msg = som_strdup("missing `version:` (expected version: 2)");
    } else if (strcmp(vstr, "1") == 0) {
      msg = som_strdup("format version 1 (flat path-map) is no longer "
                       "supported; re-save the document in the hierarchical "
                       "v2 format");
    } else {
      char *repr = version_repr(version);
      msg = vcat("unsupported format version `", repr, "` (expected 2)", NULL);
      free(repr);
    }
    free(vstr);
    yaml_value_free(root);
    set_err(err, msg);
    return 0;
  }
  free(vstr);

  char *stamp = parsed_scalar_str(yaml_get(root, "modelVersion"));

  /* An absent key stays NULL so encode writes no pass; a present one —
   * `review: {}`, or a bare `review:` (an empty map flagged `plain`, which
   * `clone_review` would type as null) — is an empty map, written back. */
  const YamlValue *rev = yaml_get(root, "review");
  YamlValue *review = rev == NULL ? NULL
                      : (rev->type == YAML_MAP && rev->as.map.len > 0)
                          ? clone_review(rev)
                          : new_empty_map();

  SpecDocument document;
  spec_document_init(&document);
  free(document.model_version);
  document.model_version = som_strdup(stamp);

  const YamlValue *doc_pass = yaml_get(root, "document");
  if (doc_pass != NULL && doc_pass->type != YAML_MAP) {
    set_err(err, som_strdup("`document:` must be a mapping"));
    goto fail;
  }
  if (doc_pass != NULL && doc_pass->as.map.len > 0) {
    char *root_key = spec_yaml_node_key(tree->root);
    if (doc_pass->as.map.len != 1 ||
        strcmp(doc_pass->as.map.entries[0].key, root_key) != 0) {
      SomStrList found;
      som_strlist_init(&found);
      for (size_t i = 0; i < doc_pass->as.map.len; i++) {
        som_strlist_push(&found,
                         vcat("`", doc_pass->as.map.entries[i].key, "`", NULL));
      }
      char *joined = som_strlist_join(&found, ", ");
      som_strlist_free(&found);
      set_err(err, vcat("expected the single document root key `", root_key,
                        "`, found: ", joined, NULL));
      free(joined);
      free(root_key);
      goto fail;
    }
    const YamlValue *body = doc_pass->as.map.entries[0].value;
    if (body->type != YAML_MAP) {
      set_err(err, vcat("root `", root_key,
                        "` must hold a mapping, not a scalar", NULL));
      free(root_key);
      goto fail;
    }
    free(root_key);
    YamlDecoder d = {&document, tree, schemas, 0, NULL};
    /* An embedded member's node is any YAML (flow collections, anchors,
     * quoted and folded scalars), which the codec's own reader does not
     * cover: a document whose tree has one is also read by the full reader,
     * walked beside the first. */
    SpecYamlFull *whole = NULL;
    const SpecYamlNode *full = NULL;
    if (spec_tree_has_embedded(tree)) {
      whole = spec_yaml_full_read(yaml_text, &d.full_error);
      if (whole != NULL)
        full = spec_yaml_full_child(
            spec_yaml_full_child(spec_yaml_full_root(whole), "document"),
            doc_pass->as.map.entries[0].key);
    }
    int loaded = decoder_load_mapping(
        &d, tree->root, som_meta_node_segment(tree->root), body, full, err);
    spec_yaml_full_free(whole);
    free(d.full_error);
    if (d.owns_schemas)
      spec_schema_resolver_free(d.schemas);
    if (!loaded) {
      goto fail;
    }
  }

  yaml_value_free(root);
  out->document = document;
  out->review = review;
  out->model_version = stamp;
  return 1;

fail:
  spec_document_free(&document);
  yaml_value_free(review);
  free(stamp);
  yaml_value_free(root);
  return 0;
}

/* ---- review pass ----------------------------------------------------------
 */

static int cmp_cstr(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}

/* The map's keys, byte-sorted (borrowed pointers; free the array only). */
static const char **sorted_keys(const YamlValue *map) {
  const char **keys = calloc(map->as.map.len + 1, sizeof(char *));
  for (size_t i = 0; i < map->as.map.len; i++) {
    keys[i] = map->as.map.entries[i].key;
  }
  qsort(keys, map->as.map.len, sizeof(char *), cmp_cstr);
  return keys;
}

/* JSON flow rendering of a review value (Dart `jsonEncode`: no spaces,
 * insertion-ordered maps). */
static void write_review_json(SomBuf *b, const YamlValue *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  switch (v->type) {
  case YAML_MAP:
    som_buf_putc(b, '{');
    for (size_t i = 0; i < v->as.map.len; i++) {
      if (i > 0) {
        som_buf_putc(b, ',');
      }
      char *k = js_json_string(v->as.map.entries[i].key);
      som_buf_puts(b, k);
      free(k);
      som_buf_putc(b, ':');
      write_review_json(b, v->as.map.entries[i].value);
    }
    som_buf_putc(b, '}');
    break;
  case YAML_SEQ:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.seq.len; i++) {
      if (i > 0) {
        som_buf_putc(b, ',');
      }
      write_review_json(b, v->as.seq.items[i]);
    }
    som_buf_putc(b, ']');
    break;
  case YAML_STR: {
    char *q = js_json_string(v->as.str);
    som_buf_puts(b, q);
    free(q);
    break;
  }
  case YAML_INT:
  case YAML_BOOL:
  case YAML_NULL:
  case YAML_FLOAT: {
    char *t = yaml_scalar_string(v);
    som_buf_puts(b, t);
    free(t);
    break;
  }
  }
}

/* A review scalar in the canonical form that reads back as the same value
 * (SOM §12.5): `null`, `true` / `false`, an int in decimal, and a float as
 * `yaml_format_double` lays it out (shortest round-tripping digits in
 * JavaScript's Number.prototype.toString layout, `.0` appended to a whole
 * value in fixed notation) except that the non-finite values take their YAML
 * spellings `.nan`, `.inf` and `-.inf` (`Infinity` would read back as a
 * string). A string is returned verbatim. Owned. */
char *spec_yaml_review_scalar(const YamlValue *v) {
  if (v->type == YAML_FLOAT) {
    double d = v->as.real;
    if (d != d) {
      return som_strdup(".nan");
    }
    if (d > DBL_MAX || d < -DBL_MAX) {
      return som_strdup(d > 0 ? ".inf" : "-.inf");
    }
  }
  return yaml_scalar_string(v);
}

/* Whether a review string may be written plain: an identifier
 * (^[A-Za-z_][A-Za-z0-9_]*$) that no YAML 1.1 / 1.2 reader takes for
 * something other than a string. */
static int review_plain_token(const char *s) {
  if (!(isalpha((unsigned char)s[0]) || s[0] == '_')) {
    return 0;
  }
  for (const char *p = s; *p != '\0'; p++) {
    if (!(isalnum((unsigned char)*p) || *p == '_')) {
      return 0;
    }
  }
  static const char *const words[] = {"true", "false", "null", "yes", "no",
                                      "on",   "off",   "y",    "n"};
  for (size_t i = 0; i < sizeof(words) / sizeof(words[0]); i++) {
    const char *w = words[i];
    const char *p = s;
    while (*p != '\0' && *w != '\0' &&
           tolower((unsigned char)*p) == (unsigned char)*w) {
      p++;
      w++;
    }
    if (*p == '\0' && *w == '\0') {
      return 0;
    }
  }
  return 1;
}

static void write_review_value(SomBuf *b, size_t indent,
                               const char *rendered_key, const YamlValue *v) {
  if (v != NULL && v->type == YAML_MAP) {
    if (v->as.map.len == 0) {
      put_pad(b, indent);
      som_buf_puts(b, rendered_key);
      som_buf_puts(b, ": {}\n");
      return;
    }
    put_pad(b, indent);
    som_buf_puts(b, rendered_key);
    som_buf_puts(b, ":\n");
    const char **fields = sorted_keys(v);
    for (size_t i = 0; i < v->as.map.len; i++) {
      char *pk = spec_yaml_plain_key(fields[i]);
      write_review_value(b, indent + 2, pk, yaml_get(v, fields[i]));
      free(pk);
    }
    free(fields);
    return;
  }
  if (v != NULL && v->type == YAML_STR && !review_plain_token(v->as.str)) {
    char *repr = scalar_repr(v->as.str);
    write_rendered(b, indent, rendered_key, repr);
    free(repr);
    return;
  }
  put_pad(b, indent);
  som_buf_puts(b, rendered_key);
  som_buf_puts(b, ": ");
  if (v == NULL || v->type == YAML_NULL) {
    som_buf_puts(b, "null");
  } else if (v->type == YAML_SEQ) {
    write_review_json(b, v);
  } else {
    /* bool / int / float, or a plain-safe identifier string. */
    char *t = spec_yaml_review_scalar(v);
    som_buf_puts(b, t);
    free(t);
  }
  som_buf_putc(b, '\n');
}

void spec_yaml_write_review_pass(SomBuf *out, const YamlValue *review) {
  if (review == NULL || review->type != YAML_MAP || review->as.map.len == 0) {
    som_buf_puts(out, "review: {}\n");
    return;
  }
  som_buf_puts(out, "review:\n");
  const char **keys = sorted_keys(review);
  for (size_t i = 0; i < review->as.map.len; i++) {
    char *rk = js_json_string(keys[i]);
    write_review_value(out, 2, rk, yaml_get(review, keys[i]));
    free(rk);
  }
  free(keys);
}

/* Whether a review path no longer resolves: the model cannot resolve one of
 * its prefixes, or a prefix lands on a list item the document does not hold. */
static int review_path_stale(const SpecReflection *refl,
                             const SpecDocument *document, const char *path) {
  size_t len = strlen(path);
  for (size_t end = 0; end <= len; end++) {
    if (end < len && path[end] != '/') {
      continue;
    }
    char *prefix = som_strdup_n(path, end);
    SpecResolution res;
    if (!spec_reflection_resolve(refl, prefix, &res)) {
      free(prefix);
      return 1;
    }
    int stale = 0;
    if (strcmp(res.kind, SPEC_NODE_KIND_LIST_ITEM_COMPLEX) == 0 ||
        strcmp(res.kind, SPEC_NODE_KIND_LIST_ITEM_SCALAR) == 0) {
      const char *dash = strrchr(prefix, '-');
      if (dash != NULL) {
        char *list_path = som_strdup_n(prefix, (size_t)(dash - prefix));
        const SomStrList *items = spec_document_list_items(document, list_path);
        stale = items == NULL || !som_strlist_contains(items, prefix);
        free(list_path);
      }
    }
    spec_resolution_free(&res);
    free(prefix);
    if (stale) {
      return 1;
    }
  }
  return 0;
}

void spec_yaml_stale_review_paths(const SpecModel *model,
                                  const SpecDocument *document,
                                  const YamlValue *review, SomStrList *out) {
  som_strlist_init(out);
  if (review == NULL || review->type != YAML_MAP) {
    return;
  }
  SpecReflection refl = spec_reflection_make(model);
  for (size_t i = 0; i < review->as.map.len; i++) {
    const char *key = review->as.map.entries[i].key;
    if (review_path_stale(&refl, document, key)) {
      som_strlist_push_copy(out, key);
    }
  }
  if (out->len > 1) {
    qsort(out->items, out->len, sizeof(char *), cmp_cstr);
  }
}

YamlValue *spec_yaml_rekey_review(const YamlValue *review,
                                  const SomStrList *renamed_from,
                                  const SomStrList *renamed_to) {
  YamlValue *out = calloc(1, sizeof(YamlValue));
  out->type = YAML_MAP;
  if (review == NULL || review->type != YAML_MAP) {
    return out;
  }
  for (size_t i = 0; i < review->as.map.len; i++) {
    char *key = spec_rekey_path(review->as.map.entries[i].key, renamed_from,
                                renamed_to);
    YamlValue *value = clone_yaml(review->as.map.entries[i].value);
    size_t at = out->as.map.len;
    for (size_t j = 0; j < out->as.map.len; j++) {
      if (strcmp(out->as.map.entries[j].key, key) == 0) {
        at = j;
        break;
      }
    }
    if (at < out->as.map.len) {
      free(key);
      yaml_value_free(out->as.map.entries[at].value);
      out->as.map.entries[at].value = value;
      continue;
    }
    if (out->as.map.len == out->as.map.cap) {
      out->as.map.cap = out->as.map.cap ? out->as.map.cap * 2 : 4;
      out->as.map.entries =
          realloc(out->as.map.entries, out->as.map.cap * sizeof(YamlMapEntry));
    }
    out->as.map.entries[out->as.map.len].key = key;
    out->as.map.entries[out->as.map.len].value = value;
    out->as.map.len++;
  }
  return out;
}
