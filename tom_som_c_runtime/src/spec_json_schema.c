/* spec_json_schema — implementation. See spec_json_schema.h; a faithful port
 * of the Dart `spec_json_schema.dart` (SpecSchemaResolver,
 * SpecJsonSchemaChecker, specJsonPath). */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
/* getcwd for a relative schema path read from the current folder, which
 * strict `-std=c11` hides otherwise. */
#define _POSIX_C_SOURCE 200809L
#endif

#include "spec_json_schema.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "som_util.h"
#include "yaml.h"

/* ---- small helpers ------------------------------------------------------- */

static char *js_cat3(const char *a, const char *b, const char *c) {
  SomBuf buf;
  som_buf_init(&buf);
  som_buf_puts(&buf, a);
  som_buf_puts(&buf, b);
  som_buf_puts(&buf, c);
  return som_buf_take(&buf);
}

static int js_is_alpha(char ch) {
  return (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z');
}

static int js_is_digit(char ch) { return ch >= '0' && ch <= '9'; }

/* The length of a URI scheme at the start of `s` (letters, digits, `+`, `.`,
 * `-` after a letter), when a `:` follows it; else 0. */
static size_t js_scheme_len(const char *s) {
  if (!js_is_alpha(s[0]))
    return 0;
  size_t i = 1;
  while (js_is_alpha(s[i]) || js_is_digit(s[i]) || s[i] == '+' || s[i] == '.' ||
         s[i] == '-')
    i++;
  return s[i] == ':' ? i : 0;
}

static char *js_trim(const char *s) {
  size_t start = 0, end = strlen(s);
  while (start < end && (s[start] == ' ' || s[start] == '\t' ||
                         s[start] == '\n' || s[start] == '\r'))
    start++;
  while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' ||
                         s[end - 1] == '\n' || s[end - 1] == '\r'))
    end--;
  return som_strdup_n(s + start, end - start);
}

static int js_hex(char ch) {
  if (ch >= '0' && ch <= '9')
    return ch - '0';
  if (ch >= 'a' && ch <= 'f')
    return ch - 'a' + 10;
  if (ch >= 'A' && ch <= 'F')
    return ch - 'A' + 10;
  return -1;
}

/* Percent-decodes `s` (a malformed escape is kept as written). Owned. */
static char *js_percent_decode(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; s[i] != '\0'; i++) {
    if (s[i] == '%' && js_hex(s[i + 1]) >= 0 && js_hex(s[i + 2]) >= 0) {
      som_buf_putc(&b, (char)(js_hex(s[i + 1]) * 16 + js_hex(s[i + 2])));
      i += 2;
    } else {
      som_buf_putc(&b, s[i]);
    }
  }
  return som_buf_take(&b);
}

/* A file path as a `file:` URI (Dart `Uri.file(path).toString()`). Owned. */
static char *js_file_uri(const char *path) {
  static const char *keep = "-._~!$&'()*+,;=:@/";
  static const char *digits = "0123456789ABCDEF";
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "file://");
  for (const unsigned char *p = (const unsigned char *)path; *p != '\0'; p++) {
    if (js_is_alpha((char)*p) || js_is_digit((char)*p) ||
        strchr(keep, *p) != NULL) {
      som_buf_putc(&b, (char)*p);
    } else {
      som_buf_putc(&b, '%');
      som_buf_putc(&b, digits[*p >> 4]);
      som_buf_putc(&b, digits[*p & 15]);
    }
  }
  return som_buf_take(&b);
}

/* The file path of a `file:` URI (Dart `Uri.toFilePath`). Owned. */
static char *js_file_path_of(const char *uri) {
  const char *p = uri + 5; /* past `file:` */
  if (p[0] == '/' && p[1] == '/') {
    p += 2;
    while (*p != '\0' && *p != '/')
      p++;
  }
  size_t n = strcspn(p, "?#");
  char *raw = som_strdup_n(p, n);
  char *out = js_percent_decode(raw);
  free(raw);
  return out;
}

static char *js_read_text(const char *path) {
  FILE *f = fopen(path, "rb");
  if (f == NULL)
    return NULL;
  SomBuf b;
  som_buf_init(&b);
  char chunk[4096];
  size_t n;
  while ((n = fread(chunk, 1, sizeof(chunk), f)) > 0)
    som_buf_putn(&b, chunk, n);
  int failed = ferror(f);
  fclose(f);
  if (failed) {
    som_buf_free(&b);
    return NULL;
  }
  return som_buf_take(&b);
}

/* `path` made absolute against the current folder (Dart `File.absolute`:
 * joined, not normalized). Owned. */
static char *js_absolute(const char *path) {
  if (path[0] == '/')
    return som_strdup(path);
  char cwd[4096];
  if (getcwd(cwd, sizeof(cwd)) == NULL)
    return som_strdup(path);
  return js_cat3(cwd, "/", path);
}

/* ---- URI references (RFC 3986 §5.2, as Dart `Uri.resolveUri`) ----------- */

typedef struct {
  char *scheme; /* NULL when none */
  char *auth;   /* NULL when no authority */
  char *path;
  char *query; /* NULL when none */
} JsUri;

static void js_uri_parse(const char *s, JsUri *u) {
  memset(u, 0, sizeof(*u));
  size_t sl = js_scheme_len(s);
  if (sl > 0) {
    u->scheme = som_strdup_n(s, sl);
    s += sl + 1;
  }
  if (s[0] == '/' && s[1] == '/') {
    s += 2;
    size_t n = strcspn(s, "/?#");
    u->auth = som_strdup_n(s, n);
    s += n;
  }
  size_t n = strcspn(s, "?#");
  u->path = som_strdup_n(s, n);
  s += n;
  if (*s == '?') {
    s++;
    n = strcspn(s, "#");
    u->query = som_strdup_n(s, n);
  }
}

static void js_uri_free(JsUri *u) {
  free(u->scheme);
  free(u->auth);
  free(u->path);
  free(u->query);
}

/* RFC 3986 remove_dot_segments. Owned. */
static char *js_remove_dots(const char *in) {
  SomBuf out;
  som_buf_init(&out);
  const char *p = in;
  while (*p != '\0') {
    if (strncmp(p, "../", 3) == 0) {
      p += 3;
    } else if (strncmp(p, "./", 2) == 0) {
      p += 2;
    } else if (strncmp(p, "/./", 3) == 0) {
      p += 2;
    } else if (strcmp(p, "/.") == 0) {
      p = "/";
    } else if (strncmp(p, "/../", 4) == 0 || strcmp(p, "/..") == 0) {
      p = p[3] == '\0' ? "/" : p + 3;
      while (out.len > 0 && out.data[out.len - 1] != '/')
        out.len--;
      if (out.len > 0)
        out.len--;
      if (out.data != NULL)
        out.data[out.len] = '\0';
    } else if (strcmp(p, ".") == 0 || strcmp(p, "..") == 0) {
      break;
    } else {
      size_t n = 0;
      if (p[0] == '/')
        n = 1;
      n += strcspn(p + n, "/");
      som_buf_putn(&out, p, n);
      p += n;
    }
  }
  return som_buf_take(&out);
}

static char *js_uri_compose(const JsUri *u) {
  SomBuf b;
  som_buf_init(&b);
  if (u->scheme != NULL) {
    som_buf_puts(&b, u->scheme);
    som_buf_putc(&b, ':');
  }
  if (u->auth != NULL) {
    som_buf_puts(&b, "//");
    som_buf_puts(&b, u->auth);
  }
  som_buf_puts(&b, u->path);
  if (u->query != NULL) {
    som_buf_putc(&b, '?');
    som_buf_puts(&b, u->query);
  }
  return som_buf_take(&b);
}

/* `ref` resolved against `base`. Owned. */
static char *js_uri_resolve(const char *base, const char *ref) {
  JsUri b, r, t;
  js_uri_parse(base, &b);
  js_uri_parse(ref, &r);
  memset(&t, 0, sizeof(t));
  if (r.scheme != NULL) {
    t.scheme = som_strdup(r.scheme);
    t.auth = r.auth != NULL ? som_strdup(r.auth) : NULL;
    t.path = js_remove_dots(r.path);
    t.query = r.query != NULL ? som_strdup(r.query) : NULL;
  } else {
    if (r.auth != NULL) {
      t.auth = som_strdup(r.auth);
      t.path = js_remove_dots(r.path);
      t.query = r.query != NULL ? som_strdup(r.query) : NULL;
    } else {
      if (r.path[0] == '\0') {
        t.path = som_strdup(b.path);
        t.query = r.query != NULL   ? som_strdup(r.query)
                  : b.query != NULL ? som_strdup(b.query)
                                    : NULL;
      } else {
        if (r.path[0] == '/') {
          t.path = js_remove_dots(r.path);
        } else {
          SomBuf m;
          som_buf_init(&m);
          if (b.auth != NULL && b.path[0] == '\0') {
            som_buf_putc(&m, '/');
          } else {
            const char *slash = strrchr(b.path, '/');
            if (slash != NULL)
              som_buf_putn(&m, b.path, (size_t)(slash - b.path) + 1);
          }
          som_buf_puts(&m, r.path);
          char *merged = som_buf_take(&m);
          t.path = js_remove_dots(merged);
          free(merged);
        }
        t.query = r.query != NULL ? som_strdup(r.query) : NULL;
      }
      t.auth = b.auth != NULL ? som_strdup(b.auth) : NULL;
    }
    t.scheme = b.scheme != NULL ? som_strdup(b.scheme) : NULL;
  }
  char *out = js_uri_compose(&t);
  js_uri_free(&b);
  js_uri_free(&r);
  js_uri_free(&t);
  return out;
}

/* ---- the resolver -------------------------------------------------------- */

typedef struct {
  char *key;
  SpecResolvedSchema *found; /* NULL: looked up, not found */
} JsCacheEntry;

struct SpecSchemaResolver {
  SomStrList override_dirs;
  char *base_dir; /* NULL: the current folder */
  SomStrList bundled_ids;
  SomStrList bundled_texts;
  JsCacheEntry *cache;
  size_t cache_len, cache_cap;
  SomJson **decoded; /* every schema decoded, owned */
  size_t decoded_len, decoded_cap;
};

SpecSchemaResolver *spec_schema_resolver_new(const char *const *override_dirs,
                                             size_t override_dirs_len,
                                             const char *base_dir,
                                             const char *const *bundled_ids,
                                             const char *const *bundled_texts,
                                             size_t bundled_len) {
  SpecSchemaResolver *r = calloc(1, sizeof(SpecSchemaResolver));
  som_strlist_init(&r->override_dirs);
  som_strlist_init(&r->bundled_ids);
  som_strlist_init(&r->bundled_texts);
  for (size_t i = 0; i < override_dirs_len; i++)
    som_strlist_push_copy(&r->override_dirs, override_dirs[i]);
  r->base_dir = base_dir != NULL ? som_strdup(base_dir) : NULL;
  for (size_t i = 0; i < bundled_len; i++) {
    som_strlist_push_copy(&r->bundled_ids, bundled_ids[i]);
    som_strlist_push_copy(&r->bundled_texts, bundled_texts[i]);
  }
  return r;
}

SpecSchemaResolver *
spec_schema_resolver_new_bundled(const char *const *override_dirs,
                                 size_t override_dirs_len,
                                 const char *base_dir) {
  SpecSchemaResolver *r = spec_schema_resolver_new(
      override_dirs, override_dirs_len, base_dir, NULL, NULL, 0);
  for (size_t i = 0; i < spec_bundled_json_schema_count(); i++) {
    som_strlist_push_copy(&r->bundled_ids, spec_bundled_json_schema_id(i));
    som_strlist_push(&r->bundled_texts, spec_bundled_json_schema_text(i));
  }
  return r;
}

char *spec_bundled_json_schema_text(size_t i) {
  const char *const *pieces = spec_bundled_json_schema_pieces(i);
  if (pieces == NULL)
    return NULL;
  SomBuf b;
  som_buf_init(&b);
  for (size_t k = 0; pieces[k] != NULL; k++)
    som_buf_puts(&b, pieces[k]);
  return som_buf_take(&b);
}

char *spec_bundled_json_schema_text_of(const char *id) {
  for (size_t i = 0; i < spec_bundled_json_schema_count(); i++) {
    if (strcmp(spec_bundled_json_schema_id(i), id) == 0)
      return spec_bundled_json_schema_text(i);
  }
  return NULL;
}

static void js_resolved_free(SpecResolvedSchema *s) {
  if (s == NULL)
    return;
  free(s->uri);
  free(s->source);
  free(s->file);
  free(s);
}

void spec_schema_resolver_free(SpecSchemaResolver *r) {
  if (r == NULL)
    return;
  som_strlist_free(&r->override_dirs);
  free(r->base_dir);
  som_strlist_free(&r->bundled_ids);
  som_strlist_free(&r->bundled_texts);
  for (size_t i = 0; i < r->cache_len; i++) {
    free(r->cache[i].key);
    js_resolved_free(r->cache[i].found);
  }
  free(r->cache);
  for (size_t i = 0; i < r->decoded_len; i++)
    som_json_free(r->decoded[i]);
  free(r->decoded);
  free(r);
}

static JsCacheEntry *js_cache_find(SpecSchemaResolver *r, const char *key) {
  for (size_t i = 0; i < r->cache_len; i++) {
    if (strcmp(r->cache[i].key, key) == 0)
      return &r->cache[i];
  }
  return NULL;
}

static const SpecResolvedSchema *js_cache_put(SpecSchemaResolver *r,
                                              const char *key,
                                              SpecResolvedSchema *found) {
  if (r->cache_len == r->cache_cap) {
    r->cache_cap = r->cache_cap ? r->cache_cap * 2 : 8;
    r->cache = realloc(r->cache, r->cache_cap * sizeof(JsCacheEntry));
  }
  r->cache[r->cache_len].key = som_strdup(key);
  r->cache[r->cache_len].found = found;
  r->cache_len++;
  return found;
}

/* Decodes JSON text into a schema the resolver keeps: an object or a
 * boolean; NULL for anything else. */
static const SomJson *js_decode(SpecSchemaResolver *r, const char *text) {
  char *err = NULL;
  SomJson *v = som_json_parse(text, &err);
  free(err);
  if (v == NULL)
    return NULL;
  if (v->type != SOM_JSON_OBJECT && v->type != SOM_JSON_BOOL) {
    som_json_free(v);
    return NULL;
  }
  if (r->decoded_len == r->decoded_cap) {
    r->decoded_cap = r->decoded_cap ? r->decoded_cap * 2 : 8;
    r->decoded = realloc(r->decoded, r->decoded_cap * sizeof(SomJson *));
  }
  r->decoded[r->decoded_len++] = v;
  return v;
}

int spec_schema_is_schema_id(const char *value) {
  return js_scheme_len(value) >= 2;
}

char *spec_schema_without_fragment(const char *uri) {
  const char *hash = strchr(uri, '#');
  return hash == NULL ? som_strdup(uri)
                      : som_strdup_n(uri, (size_t)(hash - uri));
}

char *spec_schema_override_relative_path(const char *id) {
  char *plain = spec_schema_without_fragment(id);
  JsUri u;
  js_uri_parse(plain, &u);
  free(plain);
  SomStrList segments;
  som_strlist_init(&segments);
  const char *p = u.path;
  while (*p != '\0') {
    size_t n = strcspn(p, "/");
    if (n > 0) {
      char *raw = som_strdup_n(p, n);
      som_strlist_push(&segments, js_percent_decode(raw));
      free(raw);
    }
    p += n;
    if (*p == '/')
      p++;
  }
  js_uri_free(&u);
  char *out = NULL;
  if (segments.len >= 3) {
    const char *a = segments.items[segments.len - 3];
    const char *b = segments.items[segments.len - 2];
    const char *c = segments.items[segments.len - 1];
    char *expected = js_cat3(a, ".schema.json", "");
    if (strcmp(c, expected) == 0) {
      SomBuf buf;
      som_buf_init(&buf);
      som_buf_puts(&buf, a);
      som_buf_putc(&buf, '/');
      som_buf_puts(&buf, b);
      som_buf_putc(&buf, '/');
      som_buf_puts(&buf, c);
      out = som_buf_take(&buf);
    }
    free(expected);
  }
  som_strlist_free(&segments);
  return out;
}

const SpecResolvedSchema *spec_schema_resolver_read_file(SpecSchemaResolver *r,
                                                         const char *path,
                                                         const char *source) {
  if (source == NULL)
    source = "path";
  char *absolute = js_absolute(path);
  SomBuf kb;
  som_buf_init(&kb);
  som_buf_puts(&kb, "file:");
  som_buf_puts(&kb, source);
  som_buf_putc(&kb, ':');
  som_buf_puts(&kb, absolute);
  char *key = som_buf_take(&kb);
  JsCacheEntry *hit = js_cache_find(r, key);
  if (hit != NULL) {
    free(key);
    free(absolute);
    return hit->found;
  }
  SpecResolvedSchema *result = NULL;
  char *text = js_read_text(absolute);
  if (text != NULL) {
    const SomJson *decoded = js_decode(r, text);
    if (decoded != NULL) {
      result = calloc(1, sizeof(SpecResolvedSchema));
      result->schema = decoded;
      const char *id = decoded->type == SOM_JSON_OBJECT
                           ? som_json_as_str(som_json_get(decoded, "$id"))
                           : NULL;
      result->uri =
          id != NULL ? spec_schema_without_fragment(id) : js_file_uri(absolute);
      result->source = som_strdup(source);
      result->file = som_strdup(absolute);
    }
    free(text);
  }
  js_cache_put(r, key, result);
  free(key);
  free(absolute);
  return result;
}

static SpecResolvedSchema *js_lookup_uncached(SpecSchemaResolver *r,
                                              const char *id) {
  char *relative = spec_schema_override_relative_path(id);
  if (relative != NULL) {
    for (size_t i = 0; i < r->override_dirs.len; i++) {
      char *path = js_cat3(r->override_dirs.items[i], "/", relative);
      const SpecResolvedSchema *found =
          spec_schema_resolver_read_file(r, path, "override");
      free(path);
      if (found == NULL || found->schema->type != SOM_JSON_OBJECT)
        continue;
      const char *own = som_json_as_str(som_json_get(found->schema, "$id"));
      if (own == NULL)
        continue;
      char *own_plain = spec_schema_without_fragment(own);
      int same = strcmp(own_plain, id) == 0;
      free(own_plain);
      if (same) {
        free(relative);
        /* a copy: the file's cache entry keeps its own */
        SpecResolvedSchema *copy = calloc(1, sizeof(SpecResolvedSchema));
        copy->schema = found->schema;
        copy->uri = som_strdup(found->uri);
        copy->source = som_strdup(found->source);
        copy->file = found->file != NULL ? som_strdup(found->file) : NULL;
        return copy;
      }
    }
    free(relative);
  }
  for (size_t i = 0; i < r->bundled_ids.len; i++) {
    if (strcmp(r->bundled_ids.items[i], id) != 0)
      continue;
    const SomJson *decoded = js_decode(r, r->bundled_texts.items[i]);
    if (decoded == NULL)
      return NULL;
    SpecResolvedSchema *s = calloc(1, sizeof(SpecResolvedSchema));
    s->schema = decoded;
    s->uri = som_strdup(id);
    s->source = som_strdup("bundled");
    s->file = NULL;
    return s;
  }
  return NULL;
}

const SpecResolvedSchema *spec_schema_resolver_lookup_id(SpecSchemaResolver *r,
                                                         const char *id) {
  char *plain = spec_schema_without_fragment(id);
  char *key = js_cat3("id:", plain, "");
  JsCacheEntry *hit = js_cache_find(r, key);
  const SpecResolvedSchema *out;
  if (hit != NULL) {
    out = hit->found;
  } else {
    out = js_cache_put(r, key, js_lookup_uncached(r, plain));
  }
  free(key);
  free(plain);
  return out;
}

const SpecResolvedSchema *spec_schema_resolver_resolve(SpecSchemaResolver *r,
                                                       const char *value) {
  char *v = js_trim(value);
  const SpecResolvedSchema *out;
  if (spec_schema_is_schema_id(v)) {
    if (strncmp(v, "file:", 5) == 0) {
      char *path = js_file_path_of(v);
      out = spec_schema_resolver_read_file(r, path, "path");
      free(path);
    } else {
      out = spec_schema_resolver_lookup_id(r, v);
    }
  } else if (v[0] == '/') {
    out = spec_schema_resolver_read_file(r, v, "path");
  } else {
    char cwd[4096];
    const char *base = r->base_dir;
    if (base == NULL)
      base = getcwd(cwd, sizeof(cwd)) != NULL ? cwd : ".";
    char *path = js_cat3(base, "/", v);
    out = spec_schema_resolver_read_file(r, path, "path");
    free(path);
  }
  free(v);
  return out;
}

/* ---- JSON helpers -------------------------------------------------------- */

static int js_is_number(const SomJson *v) {
  return v != NULL && (v->type == SOM_JSON_INT || v->type == SOM_JSON_FLOAT);
}

static double js_num(const SomJson *v) {
  return v->type == SOM_JSON_INT ? (double)v->as.integer : v->as.real;
}

static int js_is_integer(const SomJson *v) {
  if (v == NULL)
    return 0;
  if (v->type == SOM_JSON_INT)
    return 1;
  return v->type == SOM_JSON_FLOAT && isfinite(v->as.real) &&
         v->as.real == trunc(v->as.real);
}

/* A number as the messages print it: an integral value as a whole number. */
static char *js_number(const SomJson *v) {
  if (v->type == SOM_JSON_INT)
    return som_format_i64(v->as.integer);
  if (js_is_integer(v) && fabs(v->as.real) < 1e15)
    return som_format_i64((long long)v->as.real);
  return yaml_format_double(v->as.real);
}

static void js_encode_into(SomBuf *b, const SomJson *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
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
  case SOM_JSON_FLOAT: {
    char *s = yaml_format_double(v->as.real);
    som_buf_puts(b, s);
    free(s);
    break;
  }
  case SOM_JSON_STR: {
    char *s = som_json_encode_str(v->as.str);
    som_buf_puts(b, s);
    free(s);
    break;
  }
  case SOM_JSON_ARRAY:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      js_encode_into(b, v->as.array.items[i]);
    }
    som_buf_putc(b, ']');
    break;
  case SOM_JSON_OBJECT:
    som_buf_putc(b, '{');
    for (size_t i = 0; i < v->as.object.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      char *k = som_json_encode_str(v->as.object.members[i].key);
      som_buf_puts(b, k);
      free(k);
      som_buf_putc(b, ':');
      js_encode_into(b, v->as.object.members[i].value);
    }
    som_buf_putc(b, '}');
    break;
  }
}

char *spec_json_encode(const SomJson *value) {
  SomBuf b;
  som_buf_init(&b);
  js_encode_into(&b, value);
  return som_buf_take(&b);
}

static const SomJson *js_member(const SomJson *obj, const char *key) {
  if (obj == NULL || obj->type != SOM_JSON_OBJECT)
    return NULL;
  for (size_t i = 0; i < obj->as.object.len; i++) {
    if (strcmp(obj->as.object.members[i].key, key) == 0)
      return obj->as.object.members[i].value;
  }
  return NULL;
}

int spec_json_equal(const SomJson *a, const SomJson *b) {
  if (a == NULL || b == NULL)
    return a == b;
  if (js_is_number(a) && js_is_number(b)) {
    if (a->type == SOM_JSON_INT && b->type == SOM_JSON_INT)
      return a->as.integer == b->as.integer;
    return js_num(a) == js_num(b);
  }
  if (a->type != b->type)
    return 0;
  switch (a->type) {
  case SOM_JSON_NULL:
    return 1;
  case SOM_JSON_BOOL:
    return (a->as.boolean != 0) == (b->as.boolean != 0);
  case SOM_JSON_STR:
    return strcmp(a->as.str, b->as.str) == 0;
  case SOM_JSON_ARRAY:
    if (a->as.array.len != b->as.array.len)
      return 0;
    for (size_t i = 0; i < a->as.array.len; i++) {
      if (!spec_json_equal(a->as.array.items[i], b->as.array.items[i]))
        return 0;
    }
    return 1;
  case SOM_JSON_OBJECT:
    if (a->as.object.len != b->as.object.len)
      return 0;
    for (size_t i = 0; i < a->as.object.len; i++) {
      const SomJson *other = js_member(b, a->as.object.members[i].key);
      if (other == NULL ||
          !spec_json_equal(a->as.object.members[i].value, other))
        return 0;
    }
    return 1;
  default:
    return 0;
  }
}

/* `key` escaped for a JSON Pointer segment (`~` → `~0`, `/` → `~1`). */
static void js_put_pointer_segment(SomBuf *b, const char *key) {
  for (const char *p = key; *p != '\0'; p++) {
    if (*p == '~')
      som_buf_puts(b, "~0");
    else if (*p == '/')
      som_buf_puts(b, "~1");
    else
      som_buf_putc(b, *p);
  }
}

static char *js_pointer_child(const char *pointer, const char *key) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, pointer);
  som_buf_putc(&b, '/');
  js_put_pointer_segment(&b, key);
  return som_buf_take(&b);
}

static char *js_pointer_index(const char *pointer, size_t i) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, pointer);
  som_buf_putc(&b, '/');
  som_buf_puti(&b, (long long)i);
  return som_buf_take(&b);
}

/* A pointer segment unescaped (`~1` → `/`, `~0` → `~`). Owned. */
static char *js_unescape_segment(const char *raw, size_t n) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < n; i++) {
    if (raw[i] == '~' && i + 1 < n && raw[i + 1] == '1') {
      som_buf_putc(&b, '/');
      i++;
    } else if (raw[i] == '~' && i + 1 < n && raw[i + 1] == '0') {
      som_buf_putc(&b, '~');
      i++;
    } else {
      som_buf_putc(&b, raw[i]);
    }
  }
  return som_buf_take(&b);
}

/* Dart `int.tryParse` of a decimal index. */
static int js_parse_index(const char *s, long long *out) {
  return som_parse_i64(s, out);
}

static int js_plain_segment(const char *s) {
  if (!(js_is_alpha(s[0]) || s[0] == '_'))
    return 0;
  for (size_t i = 1; s[i] != '\0'; i++) {
    if (!(js_is_alpha(s[i]) || js_is_digit(s[i]) || s[i] == '_' || s[i] == '-'))
      return 0;
  }
  return 1;
}

char *spec_json_path(const char *pointer, const SomJson *value) {
  if (pointer[0] == '\0')
    return som_strdup("$");
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '$');
  const SomJson *current = value;
  const char *p = pointer + 1;
  for (;;) {
    size_t n = strcspn(p, "/");
    char *segment = js_unescape_segment(p, n);
    if (current != NULL && current->type == SOM_JSON_ARRAY) {
      som_buf_putc(&b, '[');
      som_buf_puts(&b, segment);
      som_buf_putc(&b, ']');
      long long index;
      if (js_parse_index(segment, &index) && index >= 0 &&
          (size_t)index < current->as.array.len)
        current = current->as.array.items[index];
      else
        current = NULL;
    } else {
      if (js_plain_segment(segment)) {
        som_buf_putc(&b, '.');
        som_buf_puts(&b, segment);
      } else {
        som_buf_puts(&b, "['");
        for (const char *q = segment; *q != '\0'; q++) {
          if (*q == '\'')
            som_buf_puts(&b, "\\'");
          else
            som_buf_putc(&b, *q);
        }
        som_buf_puts(&b, "']");
      }
      current = js_member(current, segment);
    }
    free(segment);
    p += n;
    if (*p != '/')
      break;
    p++;
  }
  return som_buf_take(&b);
}

/* ---- the checker --------------------------------------------------------- */

/* One schema document: its root, the URI its `$ref`s resolve against, the
 * name it is shown by in a finding, and whether it is draft-07. */
typedef struct {
  const SomJson *root;
  char *uri;
  char *display;
  int draft07;
} JsResource;

typedef struct {
  char *key;
  JsResource *res; /* NULL: the reference resolves to nothing */
} JsResourceEntry;

struct SpecJsonSchemaChecker {
  SpecSchemaResolver *resolver;
  JsResourceEntry *resources;
  size_t resources_len, resources_cap;
  SpecJsonSchemaUnsupported *unsupported;
  size_t unsupported_len, unsupported_cap;
};

/* One schema as the checker walks it: the resource and the node at a JSON
 * Pointer of it (`pointer` owned). */
typedef struct {
  JsResource *res;
  const SomJson *node;
  char *pointer;
} JsLoc;

static JsLoc js_loc_at(const JsLoc *loc, const char *key, const SomJson *node) {
  JsLoc out = {loc->res, node, js_pointer_child(loc->pointer, key)};
  return out;
}

typedef struct {
  SpecJsonSchemaError *items;
  size_t len, cap;
} JsErrors;

static void js_errors_push(JsErrors *e, char *pointer, char *path,
                           char *message) {
  if (e->len == e->cap) {
    e->cap = e->cap ? e->cap * 2 : 8;
    e->items = realloc(e->items, e->cap * sizeof(SpecJsonSchemaError));
  }
  e->items[e->len].pointer = pointer;
  e->items[e->len].path = path;
  e->items[e->len].message = message;
  e->len++;
}

static void js_errors_free(JsErrors *e) {
  for (size_t i = 0; i < e->len; i++) {
    free(e->items[i].pointer);
    free(e->items[i].path);
    free(e->items[i].message);
  }
  free(e->items);
  e->items = NULL;
  e->len = e->cap = 0;
}

SpecJsonSchemaChecker *spec_json_schema_checker_new(SpecSchemaResolver *r) {
  SpecJsonSchemaChecker *c = calloc(1, sizeof(SpecJsonSchemaChecker));
  c->resolver = r;
  return c;
}

static void js_unsupported_clear(SpecJsonSchemaChecker *c) {
  for (size_t i = 0; i < c->unsupported_len; i++) {
    free(c->unsupported[i].keyword);
    free(c->unsupported[i].location);
  }
  c->unsupported_len = 0;
}

void spec_json_schema_checker_free(SpecJsonSchemaChecker *c) {
  if (c == NULL)
    return;
  for (size_t i = 0; i < c->resources_len; i++) {
    free(c->resources[i].key);
    if (c->resources[i].res != NULL) {
      free(c->resources[i].res->uri);
      free(c->resources[i].res->display);
      free(c->resources[i].res);
    }
  }
  free(c->resources);
  js_unsupported_clear(c);
  free(c->unsupported);
  free(c);
}

static JsResourceEntry *js_resource_find(SpecJsonSchemaChecker *c,
                                         const char *key) {
  for (size_t i = 0; i < c->resources_len; i++) {
    if (strcmp(c->resources[i].key, key) == 0)
      return &c->resources[i];
  }
  return NULL;
}

static JsResource *js_resource_put(SpecJsonSchemaChecker *c, const char *key,
                                   JsResource *res) {
  if (c->resources_len == c->resources_cap) {
    c->resources_cap = c->resources_cap ? c->resources_cap * 2 : 8;
    c->resources =
        realloc(c->resources, c->resources_cap * sizeof(JsResourceEntry));
  }
  c->resources[c->resources_len].key = som_strdup(key);
  c->resources[c->resources_len].res = res;
  c->resources_len++;
  return res;
}

static JsResource *js_resource_new(const SomJson *root, const char *uri,
                                   const char *display) {
  JsResource *res = calloc(1, sizeof(JsResource));
  res->root = root;
  res->uri = som_strdup(uri);
  res->display = som_strdup(display);
  const SomJson *schema = js_member(root, "$schema");
  char *text = NULL;
  if (schema != NULL) {
    text = schema->type == SOM_JSON_STR ? som_strdup(schema->as.str)
                                        : spec_json_encode(schema);
  }
  res->draft07 = text != NULL && strstr(text, "draft-07") != NULL;
  free(text);
  return res;
}

static JsResource *js_resource(SpecJsonSchemaChecker *c,
                               const SpecResolvedSchema *schema,
                               const char *name) {
  char *key = js_cat3("root:", schema->uri, "");
  JsResourceEntry *hit = js_resource_find(c, key);
  JsResource *res;
  if (hit != NULL)
    res = hit->res;
  else
    res = js_resource_put(c, key,
                          js_resource_new(schema->schema, schema->uri, name));
  free(key);
  return res;
}

/* The `$ref` strings of `node` (every object at any depth; `enum` and `const`
 * hold data and are skipped), in document order. Borrowed strings. */
static void js_references(const SomJson *n, const char ***out, size_t *len,
                          size_t *cap) {
  if (n == NULL)
    return;
  if (n->type == SOM_JSON_OBJECT) {
    const SomJson *ref = js_member(n, "$ref");
    if (ref != NULL && ref->type == SOM_JSON_STR) {
      if (*len == *cap) {
        *cap = *cap ? *cap * 2 : 8;
        *out = realloc(*out, *cap * sizeof(char *));
      }
      (*out)[(*len)++] = ref->as.str;
    }
    for (size_t i = 0; i < n->as.object.len; i++) {
      const char *k = n->as.object.members[i].key;
      if (strcmp(k, "enum") == 0 || strcmp(k, "const") == 0)
        continue;
      js_references(n->as.object.members[i].value, out, len, cap);
    }
  } else if (n->type == SOM_JSON_ARRAY) {
    for (size_t i = 0; i < n->as.array.len; i++)
      js_references(n->as.array.items[i], out, len, cap);
  }
}

/* The schema a `$ref` in `from` names; 0 when its document or its fragment
 * resolves to nothing (or the fragment is an anchor). */
static int js_resolve_ref(SpecJsonSchemaChecker *c, JsResource *from,
                          const char *ref, JsLoc *out) {
  const char *hash = strchr(ref, '#');
  char *doc_part =
      hash == NULL ? som_strdup(ref) : som_strdup_n(ref, (size_t)(hash - ref));
  const char *fragment = hash == NULL ? "" : hash + 1;
  JsResource *res;
  if (doc_part[0] == '\0') {
    res = from;
  } else {
    char *resolved = js_uri_resolve(from->uri, doc_part);
    char *absolute = spec_schema_without_fragment(resolved);
    free(resolved);
    JsResourceEntry *hit = js_resource_find(c, absolute);
    if (hit != NULL) {
      res = hit->res;
    } else {
      const SpecResolvedSchema *found;
      if (strncmp(absolute, "file:", 5) == 0) {
        char *path = js_file_path_of(absolute);
        found = spec_schema_resolver_read_file(c->resolver, path, "path");
        free(path);
      } else {
        found = spec_schema_resolver_lookup_id(c->resolver, absolute);
      }
      res = js_resource_put(
          c, absolute,
          found == NULL ? NULL
                        : js_resource_new(found->schema, found->uri, absolute));
    }
    free(absolute);
  }
  free(doc_part);
  if (res == NULL)
    return 0;
  if (fragment[0] == '\0') {
    out->res = res;
    out->node = res->root;
    out->pointer = som_strdup("");
    return 1;
  }
  if (fragment[0] != '/')
    return 0;
  const SomJson *node = res->root;
  SomBuf pointer;
  som_buf_init(&pointer);
  const char *p = fragment + 1;
  for (;;) {
    size_t n = strcspn(p, "/");
    char *unescaped = js_unescape_segment(p, n);
    char *key = js_percent_decode(unescaped);
    free(unescaped);
    som_buf_putc(&pointer, '/');
    js_put_pointer_segment(&pointer, key);
    long long index;
    if (node != NULL && node->type == SOM_JSON_OBJECT &&
        js_member(node, key) != NULL) {
      node = js_member(node, key);
    } else if (node != NULL && node->type == SOM_JSON_ARRAY &&
               js_parse_index(key, &index)) {
      if (index < 0 || (size_t)index >= node->as.array.len) {
        free(key);
        som_buf_free(&pointer);
        return 0;
      }
      node = node->as.array.items[index];
    } else {
      free(key);
      som_buf_free(&pointer);
      return 0;
    }
    free(key);
    p += n;
    if (*p != '/')
      break;
    p++;
  }
  out->res = res;
  out->node = node;
  out->pointer = som_buf_take(&pointer);
  return 1;
}

char *spec_json_schema_checker_missing_reference(SpecJsonSchemaChecker *c,
                                                 const SpecResolvedSchema *root,
                                                 const char *name) {
  JsResource *start = js_resource(c, root, name);
  JsResource **pending = malloc(sizeof(JsResource *));
  size_t pending_len = 1, pending_cap = 1, head = 0;
  pending[0] = start;
  SomStrList seen;
  som_strlist_init(&seen);
  som_strlist_push_copy(&seen, start->uri);
  char *missing = NULL;
  while (head < pending_len && missing == NULL) {
    JsResource *res = pending[head++];
    const char **refs = NULL;
    size_t refs_len = 0, refs_cap = 0;
    js_references(res->root, &refs, &refs_len, &refs_cap);
    for (size_t i = 0; i < refs_len; i++) {
      JsLoc target;
      if (!js_resolve_ref(c, res, refs[i], &target)) {
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "the schema ");
        som_buf_puts(&b, name);
        som_buf_puts(&b, " refers to ");
        som_buf_puts(&b, refs[i]);
        som_buf_puts(&b, ", which is neither a readable path nor a known $id");
        missing = som_buf_take(&b);
        break;
      }
      free(target.pointer);
      if (!som_strlist_contains(&seen, target.res->uri)) {
        som_strlist_push_copy(&seen, target.res->uri);
        if (pending_len == pending_cap) {
          pending_cap *= 2;
          pending = realloc(pending, pending_cap * sizeof(JsResource *));
        }
        pending[pending_len++] = target.res;
      }
    }
    free(refs);
  }
  free(pending);
  som_strlist_free(&seen);
  return missing;
}

static void js_unsupported_at(SpecJsonSchemaChecker *c, const JsLoc *loc,
                              const char *keyword) {
  char *location = js_cat3(loc->res->display, "#", loc->pointer);
  for (size_t i = 0; i < c->unsupported_len; i++) {
    if (strcmp(c->unsupported[i].location, location) == 0 &&
        strcmp(c->unsupported[i].keyword, keyword) == 0) {
      free(location);
      return;
    }
  }
  if (c->unsupported_len == c->unsupported_cap) {
    c->unsupported_cap = c->unsupported_cap ? c->unsupported_cap * 2 : 4;
    c->unsupported = realloc(
        c->unsupported, c->unsupported_cap * sizeof(SpecJsonSchemaUnsupported));
  }
  c->unsupported[c->unsupported_len].keyword = som_strdup(keyword);
  c->unsupported[c->unsupported_len].location = location;
  c->unsupported_len++;
}

char *spec_json_schema_unsupported_message(const SpecJsonSchemaUnsupported *u) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "the schema keyword \"");
  som_buf_puts(&b, u->keyword);
  som_buf_puts(&b, "\" is not supported (at ");
  som_buf_puts(&b, u->location);
  som_buf_putc(&b, ')');
  return som_buf_take(&b);
}

static const char *const JS_SUPPORTED[] = {"$ref",
                                           "type",
                                           "enum",
                                           "const",
                                           "minLength",
                                           "pattern",
                                           "format",
                                           "minimum",
                                           "maximum",
                                           "minItems",
                                           "uniqueItems",
                                           "items",
                                           "contains",
                                           "required",
                                           "minProperties",
                                           "properties",
                                           "additionalProperties",
                                           "propertyNames",
                                           "allOf",
                                           "anyOf",
                                           "oneOf",
                                           "if",
                                           "then",
                                           "else",
                                           NULL};

static const char *const JS_ANNOTATIONS[] = {
    "$schema", "$id",      "title",    "description",      "$defs",
    "default", "examples", "$comment", "contentMediaType", NULL};

static int js_in(const char *const *set, const char *k) {
  for (size_t i = 0; set[i] != NULL; i++) {
    if (strcmp(set[i], k) == 0)
      return 1;
  }
  return 0;
}

static int js_format_supported(const char *f) {
  return strcmp(f, "date") == 0 || strcmp(f, "uri") == 0;
}

static int js_is_type(const SomJson *v, const char *type) {
  if (strcmp(type, "null") == 0)
    return v->type == SOM_JSON_NULL;
  if (strcmp(type, "boolean") == 0)
    return v->type == SOM_JSON_BOOL;
  if (strcmp(type, "string") == 0)
    return v->type == SOM_JSON_STR;
  if (strcmp(type, "array") == 0)
    return v->type == SOM_JSON_ARRAY;
  if (strcmp(type, "object") == 0)
    return v->type == SOM_JSON_OBJECT;
  if (strcmp(type, "number") == 0)
    return js_is_number(v);
  if (strcmp(type, "integer") == 0)
    return js_is_integer(v);
  return 0;
}

static const char *js_type_name(const SomJson *v) {
  switch (v->type) {
  case SOM_JSON_NULL:
    return "null";
  case SOM_JSON_BOOL:
    return "boolean";
  case SOM_JSON_STR:
    return "string";
  case SOM_JSON_ARRAY:
    return "array";
  case SOM_JSON_OBJECT:
    return "object";
  default:
    return js_is_integer(v) ? "integer" : "number";
  }
}

static int js_format_holds(const char *format, const char *value) {
  if (strcmp(format, "date") == 0) {
    if (strlen(value) != 10)
      return 0;
    for (int i = 0; i < 10; i++) {
      if (i == 4 || i == 7) {
        if (value[i] != '-')
          return 0;
      } else if (!js_is_digit(value[i])) {
        return 0;
      }
    }
    int year = atoi(value);
    int month = (value[5] - '0') * 10 + (value[6] - '0');
    int day = (value[8] - '0') * 10 + (value[9] - '0');
    if (month < 1 || month > 12 || day < 1)
      return 0;
    static const int days[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    int leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    int max = month == 2 && leap ? 29 : days[month - 1];
    return day <= max;
  }
  if (strcmp(format, "uri") == 0) {
    if (!js_is_alpha(value[0]))
      return 0;
    size_t i = 1;
    while (js_is_alpha(value[i]) || js_is_digit(value[i]) || value[i] == '+' ||
           value[i] == '.' || value[i] == '-')
      i++;
    if (value[i] != ':')
      return 0;
    for (i++; value[i] != '\0'; i++) {
      char ch = value[i];
      if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\f' ||
          ch == '\v')
        return 0;
    }
    return 1;
  }
  return 1;
}

/* Unicode code points of a UTF-8 string. */
static size_t js_runes(const char *s) {
  size_t count = 0;
  for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; p++) {
    if ((*p & 0xC0) != 0x80)
      count++;
  }
  return count;
}

static void js_validate(SpecJsonSchemaChecker *c, const JsLoc *loc,
                        const SomJson *instance, const char *pointer,
                        const SomJson *root, JsErrors *errors);

static void js_error(JsErrors *errors, const char *pointer, const SomJson *root,
                     char *message) {
  js_errors_push(errors, som_strdup(pointer), spec_json_path(pointer, root),
                 message);
}

/* Whether `instance` passes `loc` (errors discarded). */
static int js_passes(SpecJsonSchemaChecker *c, const JsLoc *loc,
                     const SomJson *instance, const char *pointer,
                     const SomJson *root) {
  JsErrors errors = {0};
  js_validate(c, loc, instance, pointer, root, &errors);
  int ok = errors.len == 0;
  js_errors_free(&errors);
  return ok;
}

static void js_validate(SpecJsonSchemaChecker *c, const JsLoc *loc,
                        const SomJson *instance, const char *pointer,
                        const SomJson *root, JsErrors *errors) {
  const SomJson *schema = loc->node;
  if (schema == NULL)
    return;
  if (schema->type == SOM_JSON_BOOL) {
    if (!schema->as.boolean)
      js_error(errors, pointer, root,
               som_strdup("No value is allowed by this false schema."));
    return;
  }
  if (schema->type != SOM_JSON_OBJECT)
    return;

  const SomJson *ref = js_member(schema, "$ref");
  int is_ref = ref != NULL && ref->type == SOM_JSON_STR;
  int ref_only = is_ref && loc->res->draft07;
  if (!ref_only) {
    for (size_t i = 0; i < schema->as.object.len; i++) {
      const char *k = schema->as.object.members[i].key;
      if (!js_in(JS_SUPPORTED, k) && !js_in(JS_ANNOTATIONS, k))
        js_unsupported_at(c, loc, k);
    }
  }
  if (is_ref) {
    JsLoc target;
    if (js_resolve_ref(c, loc->res, ref->as.str, &target)) {
      js_validate(c, &target, instance, pointer, root, errors);
      free(target.pointer);
    }
    if (ref_only)
      return;
  }

  SomBuf b;
  /* type */
  const SomJson *type = js_member(schema, "type");
  if (type != NULL) {
    SomStrList types;
    som_strlist_init(&types);
    if (type->type == SOM_JSON_ARRAY) {
      for (size_t i = 0; i < type->as.array.len; i++) {
        const SomJson *t = type->as.array.items[i];
        som_strlist_push(&types, t->type == SOM_JSON_STR ? som_strdup(t->as.str)
                                                         : spec_json_encode(t));
      }
    } else {
      som_strlist_push(&types, type->type == SOM_JSON_STR
                                   ? som_strdup(type->as.str)
                                   : spec_json_encode(type));
    }
    int any = 0;
    for (size_t i = 0; i < types.len && !any; i++)
      any = js_is_type(instance, types.items[i]);
    if (!any) {
      char *joined = som_strlist_join(&types, " or ");
      som_buf_init(&b);
      som_buf_puts(&b, "Expected ");
      som_buf_puts(&b, joined);
      som_buf_puts(&b, "; received ");
      som_buf_puts(&b, js_type_name(instance));
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
      free(joined);
    }
    som_strlist_free(&types);
  }
  /* enum, const */
  const SomJson *enum_values = js_member(schema, "enum");
  if (enum_values != NULL && enum_values->type == SOM_JSON_ARRAY) {
    int any = 0;
    for (size_t i = 0; i < enum_values->as.array.len && !any; i++)
      any = spec_json_equal(enum_values->as.array.items[i], instance);
    if (!any) {
      char *json = spec_json_encode(enum_values);
      js_error(errors, pointer, root,
               js_cat3("Value must be one of ", json, "."));
      free(json);
    }
  }
  const SomJson *konst = js_member(schema, "const");
  if (konst != NULL && !spec_json_equal(konst, instance)) {
    char *json = spec_json_encode(konst);
    js_error(errors, pointer, root, js_cat3("Value must equal ", json, "."));
    free(json);
  }
  /* strings */
  const SomJson *format = js_member(schema, "format");
  if (instance->type == SOM_JSON_STR) {
    const SomJson *min_length = js_member(schema, "minLength");
    if (js_is_number(min_length)) {
      size_t length = js_runes(instance->as.str);
      if ((double)length < js_num(min_length)) {
        char *n = js_number(min_length);
        som_buf_init(&b);
        som_buf_puts(&b, "Text must contain at least ");
        som_buf_puts(&b, n);
        som_buf_puts(&b, js_num(min_length) == 1 ? " Unicode character"
                                                 : " Unicode characters");
        som_buf_puts(&b, "; received ");
        som_buf_puti(&b, (long long)length);
        som_buf_putc(&b, '.');
        js_error(errors, pointer, root, som_buf_take(&b));
        free(n);
      }
    }
    const SomJson *pattern = js_member(schema, "pattern");
    if (pattern != NULL && pattern->type == SOM_JSON_STR) {
      int found = spec_pattern_search(pattern->as.str, instance->as.str);
      if (found < 0) {
        JsLoc at = js_loc_at(loc, "pattern", pattern);
        js_unsupported_at(c, &at, "pattern");
        free(at.pointer);
      } else if (!found) {
        char *json = spec_json_encode(pattern);
        js_error(errors, pointer, root,
                 js_cat3("Text must match the pattern ", json, "."));
        free(json);
      }
    }
    if (format != NULL && format->type == SOM_JSON_STR) {
      if (!js_format_supported(format->as.str)) {
        char *kw = js_cat3("format: ", format->as.str, "");
        js_unsupported_at(c, loc, kw);
        free(kw);
      } else if (!js_format_holds(format->as.str, instance->as.str)) {
        char *json = spec_json_encode(format);
        js_error(errors, pointer, root,
                 js_cat3("Text must be a valid ", json, " value."));
        free(json);
      }
    }
  } else if (format != NULL && format->type == SOM_JSON_STR &&
             !js_format_supported(format->as.str)) {
    char *kw = js_cat3("format: ", format->as.str, "");
    js_unsupported_at(c, loc, kw);
    free(kw);
  }
  /* numbers */
  if (js_is_number(instance)) {
    const SomJson *minimum = js_member(schema, "minimum");
    if (js_is_number(minimum) && js_num(instance) < js_num(minimum)) {
      char *m = js_number(minimum), *v = js_number(instance);
      som_buf_init(&b);
      som_buf_puts(&b, "Number must be at least ");
      som_buf_puts(&b, m);
      som_buf_puts(&b, "; received ");
      som_buf_puts(&b, v);
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
      free(m);
      free(v);
    }
    const SomJson *maximum = js_member(schema, "maximum");
    if (js_is_number(maximum) && js_num(instance) > js_num(maximum)) {
      char *m = js_number(maximum), *v = js_number(instance);
      som_buf_init(&b);
      som_buf_puts(&b, "Number must be at most ");
      som_buf_puts(&b, m);
      som_buf_puts(&b, "; received ");
      som_buf_puts(&b, v);
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
      free(m);
      free(v);
    }
  }
  /* arrays */
  if (instance->type == SOM_JSON_ARRAY) {
    size_t len = instance->as.array.len;
    const SomJson *min_items = js_member(schema, "minItems");
    if (js_is_number(min_items) && (double)len < js_num(min_items)) {
      char *n = js_number(min_items);
      som_buf_init(&b);
      som_buf_puts(&b, "Array must contain at least ");
      som_buf_puts(&b, n);
      som_buf_puts(&b, js_num(min_items) == 1 ? " item" : " items");
      som_buf_puts(&b, "; received ");
      som_buf_puti(&b, (long long)len);
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
      free(n);
    }
    const SomJson *unique = js_member(schema, "uniqueItems");
    if (unique != NULL && unique->type == SOM_JSON_BOOL && unique->as.boolean) {
      int done = 0;
      for (size_t i = 0; i < len && !done; i++) {
        for (size_t j = i + 1; j < len && !done; j++) {
          if (spec_json_equal(instance->as.array.items[i],
                              instance->as.array.items[j])) {
            som_buf_init(&b);
            som_buf_puts(&b, "Array items must be unique; indexes ");
            som_buf_puti(&b, (long long)i);
            som_buf_puts(&b, " and ");
            som_buf_puti(&b, (long long)j);
            som_buf_puts(&b, " contain equal values.");
            js_error(errors, pointer, root, som_buf_take(&b));
            done = 1;
          }
        }
      }
    }
    const SomJson *items = js_member(schema, "items");
    if (items != NULL && items->type == SOM_JSON_ARRAY) {
      js_unsupported_at(c, loc, "items");
    } else if (items != NULL && (items->type == SOM_JSON_OBJECT ||
                                 items->type == SOM_JSON_BOOL)) {
      JsLoc at = js_loc_at(loc, "items", items);
      for (size_t i = 0; i < len; i++) {
        char *child = js_pointer_index(pointer, i);
        js_validate(c, &at, instance->as.array.items[i], child, root, errors);
        free(child);
      }
      free(at.pointer);
    }
    const SomJson *contains = js_member(schema, "contains");
    if (contains != NULL && (contains->type == SOM_JSON_OBJECT ||
                             contains->type == SOM_JSON_BOOL)) {
      JsLoc at = js_loc_at(loc, "contains", contains);
      size_t matches = 0;
      for (size_t i = 0; i < len; i++) {
        char *child = js_pointer_index(pointer, i);
        if (js_passes(c, &at, instance->as.array.items[i], child, root))
          matches++;
        free(child);
      }
      free(at.pointer);
      if (matches == 0)
        js_error(errors, pointer, root,
                 som_strdup("Array must contain at least 1 item matching the "
                            "\"contains\" schema; 0 matched."));
    }
  }
  /* objects */
  if (instance->type == SOM_JSON_OBJECT) {
    const SomJson *required = js_member(schema, "required");
    if (required != NULL && required->type == SOM_JSON_ARRAY) {
      for (size_t i = 0; i < required->as.array.len; i++) {
        const SomJson *name = required->as.array.items[i];
        int present = name->type == SOM_JSON_STR &&
                      js_member(instance, name->as.str) != NULL;
        if (!present) {
          char *json = spec_json_encode(name);
          js_error(errors, pointer, root,
                   js_cat3("Property ", json, " is required."));
          free(json);
        }
      }
    }
    size_t count = instance->as.object.len;
    const SomJson *min_props = js_member(schema, "minProperties");
    if (js_is_number(min_props) && (double)count < js_num(min_props)) {
      char *n = js_number(min_props);
      som_buf_init(&b);
      som_buf_puts(&b, "Object must contain at least ");
      som_buf_puts(&b, n);
      som_buf_puts(&b, js_num(min_props) == 1 ? " property" : " properties");
      som_buf_puts(&b, "; received ");
      som_buf_puti(&b, (long long)count);
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
      free(n);
    }
    const SomJson *properties = js_member(schema, "properties");
    const SomJson *additional = js_member(schema, "additionalProperties");
    for (size_t i = 0; i < count; i++) {
      const char *key = instance->as.object.members[i].key;
      const SomJson *value = instance->as.object.members[i].value;
      char *child = js_pointer_child(pointer, key);
      const SomJson *declared = js_member(properties, key);
      if (properties != NULL && properties->type == SOM_JSON_OBJECT &&
          declared != NULL) {
        JsLoc props = js_loc_at(loc, "properties", properties);
        JsLoc at = js_loc_at(&props, key, declared);
        js_validate(c, &at, value, child, root, errors);
        free(at.pointer);
        free(props.pointer);
      } else if (additional != NULL && additional->type == SOM_JSON_BOOL &&
                 !additional->as.boolean) {
        char *json = som_json_encode_str(key);
        js_error(errors, pointer, root,
                 js_cat3("Additional property ", json, " is not allowed."));
        free(json);
      } else if (additional != NULL && additional->type == SOM_JSON_OBJECT) {
        JsLoc at = js_loc_at(loc, "additionalProperties", additional);
        js_validate(c, &at, value, child, root, errors);
        free(at.pointer);
      }
      free(child);
    }
    const SomJson *property_names = js_member(schema, "propertyNames");
    if (property_names != NULL && (property_names->type == SOM_JSON_OBJECT ||
                                   property_names->type == SOM_JSON_BOOL)) {
      JsLoc at = js_loc_at(loc, "propertyNames", property_names);
      for (size_t i = 0; i < count; i++) {
        const char *key = instance->as.object.members[i].key;
        SomJson name;
        name.type = SOM_JSON_STR;
        name.as.str = (char *)key;
        JsErrors name_errors = {0};
        js_validate(c, &at, &name, pointer, root, &name_errors);
        char *json = som_json_encode_str(key);
        for (size_t k = 0; k < name_errors.len; k++) {
          som_buf_init(&b);
          som_buf_puts(&b, "Property name ");
          som_buf_puts(&b, json);
          som_buf_puts(&b, ": ");
          som_buf_puts(&b, name_errors.items[k].message);
          js_error(errors, pointer, root, som_buf_take(&b));
        }
        free(json);
        js_errors_free(&name_errors);
      }
      free(at.pointer);
    }
  }
  /* combinators */
  const SomJson *all_of = js_member(schema, "allOf");
  if (all_of != NULL && all_of->type == SOM_JSON_ARRAY) {
    JsLoc at = js_loc_at(loc, "allOf", all_of);
    for (size_t i = 0; i < all_of->as.array.len; i++) {
      char index[32];
      snprintf(index, sizeof(index), "%zu", i);
      JsLoc member = js_loc_at(&at, index, all_of->as.array.items[i]);
      js_validate(c, &member, instance, pointer, root, errors);
      free(member.pointer);
    }
    free(at.pointer);
  }
  const SomJson *any_of = js_member(schema, "anyOf");
  if (any_of != NULL && any_of->type == SOM_JSON_ARRAY) {
    JsLoc at = js_loc_at(loc, "anyOf", any_of);
    int any = 0;
    for (size_t i = 0; i < any_of->as.array.len; i++) {
      char index[32];
      snprintf(index, sizeof(index), "%zu", i);
      JsLoc member = js_loc_at(&at, index, any_of->as.array.items[i]);
      if (js_passes(c, &member, instance, pointer, root))
        any = 1;
      free(member.pointer);
    }
    free(at.pointer);
    if (!any) {
      som_buf_init(&b);
      som_buf_puts(&b, "Value must match at least one of ");
      som_buf_puti(&b, (long long)any_of->as.array.len);
      som_buf_puts(&b, " schemas; none matched.");
      js_error(errors, pointer, root, som_buf_take(&b));
    }
  }
  const SomJson *one_of = js_member(schema, "oneOf");
  if (one_of != NULL && one_of->type == SOM_JSON_ARRAY) {
    JsLoc at = js_loc_at(loc, "oneOf", one_of);
    size_t matches = 0;
    for (size_t i = 0; i < one_of->as.array.len; i++) {
      char index[32];
      snprintf(index, sizeof(index), "%zu", i);
      JsLoc member = js_loc_at(&at, index, one_of->as.array.items[i]);
      if (js_passes(c, &member, instance, pointer, root))
        matches++;
      free(member.pointer);
    }
    free(at.pointer);
    if (matches != 1) {
      som_buf_init(&b);
      som_buf_puts(&b, "Value must match exactly one of ");
      som_buf_puti(&b, (long long)one_of->as.array.len);
      som_buf_puts(&b, " schemas; ");
      som_buf_puts(&b, matches == 0 ? "none matched" : "more than one matched");
      som_buf_putc(&b, '.');
      js_error(errors, pointer, root, som_buf_take(&b));
    }
  }
  const SomJson *if_schema = js_member(schema, "if");
  if (if_schema != NULL && (if_schema->type == SOM_JSON_OBJECT ||
                            if_schema->type == SOM_JSON_BOOL)) {
    JsLoc at = js_loc_at(loc, "if", if_schema);
    const char *branch =
        js_passes(c, &at, instance, pointer, root) ? "then" : "else";
    free(at.pointer);
    const SomJson *next = js_member(schema, branch);
    if (next != NULL &&
        (next->type == SOM_JSON_OBJECT || next->type == SOM_JSON_BOOL)) {
      JsLoc nat = js_loc_at(loc, branch, next);
      js_validate(c, &nat, instance, pointer, root, errors);
      free(nat.pointer);
    }
  }
}

void spec_json_schema_checker_check(SpecJsonSchemaChecker *c,
                                    const SomJson *instance,
                                    const SpecResolvedSchema *root,
                                    const char *name,
                                    SpecJsonSchemaResult *out) {
  js_unsupported_clear(c);
  JsResource *res = js_resource(c, root, name);
  JsLoc loc = {res, res->root, som_strdup("")};
  JsErrors errors = {0};
  SomJson null_value;
  null_value.type = SOM_JSON_NULL;
  const SomJson *value = instance != NULL ? instance : &null_value;
  js_validate(c, &loc, value, "", value, &errors);
  free(loc.pointer);
  out->errors = errors.items;
  out->errors_len = errors.len;
  out->unsupported_len = c->unsupported_len;
  out->unsupported =
      c->unsupported_len == 0
          ? NULL
          : malloc(c->unsupported_len * sizeof(SpecJsonSchemaUnsupported));
  for (size_t i = 0; i < c->unsupported_len; i++) {
    out->unsupported[i].keyword = som_strdup(c->unsupported[i].keyword);
    out->unsupported[i].location = som_strdup(c->unsupported[i].location);
  }
}

void spec_json_schema_result_free(SpecJsonSchemaResult *r) {
  for (size_t i = 0; i < r->errors_len; i++) {
    free(r->errors[i].pointer);
    free(r->errors[i].path);
    free(r->errors[i].message);
  }
  free(r->errors);
  for (size_t i = 0; i < r->unsupported_len; i++) {
    free(r->unsupported[i].keyword);
    free(r->unsupported[i].location);
  }
  free(r->unsupported);
  r->errors = NULL;
  r->errors_len = 0;
  r->unsupported = NULL;
  r->unsupported_len = 0;
}

/* ---- the schema view ----------------------------------------------------- */

/* The checker a view walks with, shared by the views derived from one root. */
typedef struct {
  SpecJsonSchemaChecker *checker;
  size_t refs;
} JsViewState;

struct SpecSchemaView {
  JsViewState *state;
  JsLoc *places;
  size_t len, cap;
};

static void js_view_push(SpecSchemaView *v, JsLoc loc) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 4;
    v->places = realloc(v->places, v->cap * sizeof(JsLoc));
  }
  v->places[v->len++] = loc;
}

static SpecSchemaView *js_view_new(JsViewState *state) {
  SpecSchemaView *v = calloc(1, sizeof(SpecSchemaView));
  v->state = state;
  state->refs++;
  return v;
}

SpecSchemaView *spec_schema_view_of(SpecSchemaResolver *resolver,
                                    const SpecResolvedSchema *root,
                                    const char *name) {
  if (resolver == NULL || root == NULL)
    return NULL;
  JsViewState *state = calloc(1, sizeof(JsViewState));
  state->checker = spec_json_schema_checker_new(resolver);
  SpecSchemaView *v = js_view_new(state);
  JsResource *res = js_resource(state->checker, root, name);
  JsLoc loc = {res, res->root, som_strdup("")};
  js_view_push(v, loc);
  return v;
}

void spec_schema_view_free(SpecSchemaView *v) {
  if (v == NULL)
    return;
  for (size_t i = 0; i < v->len; i++)
    free(v->places[i].pointer);
  free(v->places);
  if (--v->state->refs == 0) {
    spec_json_schema_checker_free(v->state->checker);
    free(v->state);
  }
  free(v);
}

typedef struct {
  JsLoc *items;
  size_t len, cap;
} JsLocs;

static void js_locs_free(JsLocs *l) {
  for (size_t i = 0; i < l->len; i++)
    free(l->items[i].pointer);
  free(l->items);
}

static void js_view_add(SpecJsonSchemaChecker *c, const JsLoc *loc, int depth,
                        JsLocs *out, SomStrList *seen) {
  if (depth > 32 || loc->node == NULL || loc->node->type != SOM_JSON_OBJECT)
    return;
  char *key = js_cat3(loc->res->uri, "#", loc->pointer);
  if (som_strlist_contains(seen, key)) {
    free(key);
    return;
  }
  som_strlist_push(seen, key);
  const SomJson *ref = js_member(loc->node, "$ref");
  if (ref != NULL && ref->type == SOM_JSON_STR) {
    JsLoc target;
    if (js_resolve_ref(c, loc->res, ref->as.str, &target)) {
      js_view_add(c, &target, depth + 1, out, seen);
      free(target.pointer);
    }
    if (loc->res->draft07)
      return;
  }
  const SomJson *all_of = js_member(loc->node, "allOf");
  if (all_of != NULL && all_of->type == SOM_JSON_ARRAY) {
    JsLoc at = js_loc_at(loc, "allOf", all_of);
    for (size_t i = 0; i < all_of->as.array.len; i++) {
      char index[32];
      snprintf(index, sizeof index, "%zu", i);
      JsLoc item = js_loc_at(&at, index, all_of->as.array.items[i]);
      js_view_add(c, &item, depth + 1, out, seen);
      free(item.pointer);
    }
    free(at.pointer);
  }
  if (out->len == out->cap) {
    out->cap = out->cap ? out->cap * 2 : 4;
    out->items = realloc(out->items, out->cap * sizeof(JsLoc));
  }
  JsLoc copy = {loc->res, loc->node, som_strdup(loc->pointer)};
  out->items[out->len++] = copy;
}

static void js_view_expanded(const SpecSchemaView *v, JsLocs *out) {
  memset(out, 0, sizeof *out);
  SomStrList seen;
  som_strlist_init(&seen);
  for (size_t i = 0; i < v->len; i++)
    js_view_add(v->state->checker, &v->places[i], 0, out, &seen);
  som_strlist_free(&seen);
}

void spec_schema_view_property_order(const SpecSchemaView *v, SomStrList *out) {
  som_strlist_init(out);
  if (v == NULL)
    return;
  JsLocs locs;
  js_view_expanded(v, &locs);
  for (size_t i = 0; i < locs.len; i++) {
    const SomJson *properties = js_member(locs.items[i].node, "properties");
    if (properties == NULL || properties->type != SOM_JSON_OBJECT)
      continue;
    for (size_t k = 0; k < properties->as.object.len; k++) {
      const char *name = properties->as.object.members[k].key;
      if (!som_strlist_contains(out, name))
        som_strlist_push_copy(out, name);
    }
  }
  js_locs_free(&locs);
}

SpecSchemaView *spec_schema_view_child(const SpecSchemaView *v,
                                       const char *key) {
  if (v == NULL)
    return NULL;
  SpecSchemaView *view = js_view_new(v->state);
  JsLocs locs;
  js_view_expanded(v, &locs);
  for (size_t i = 0; i < locs.len; i++) {
    const SomJson *properties = js_member(locs.items[i].node, "properties");
    if (properties == NULL || properties->type != SOM_JSON_OBJECT)
      continue;
    const SomJson *value = js_member(properties, key);
    if (value == NULL)
      continue;
    JsLoc at = js_loc_at(&locs.items[i], "properties", properties);
    js_view_push(view, js_loc_at(&at, key, value));
    free(at.pointer);
  }
  js_locs_free(&locs);
  if (view->len == 0) {
    spec_schema_view_free(view);
    return NULL;
  }
  return view;
}

SpecSchemaView *spec_schema_view_items(const SpecSchemaView *v) {
  if (v == NULL)
    return NULL;
  SpecSchemaView *view = js_view_new(v->state);
  JsLocs locs;
  js_view_expanded(v, &locs);
  for (size_t i = 0; i < locs.len; i++) {
    const SomJson *items = js_member(locs.items[i].node, "items");
    if (items != NULL && items->type == SOM_JSON_OBJECT)
      js_view_push(view, js_loc_at(&locs.items[i], "items", items));
  }
  js_locs_free(&locs);
  if (view->len == 0) {
    spec_schema_view_free(view);
    return NULL;
  }
  return view;
}

const char *spec_schema_view_content_media_type(const SpecSchemaView *v) {
  if (v == NULL)
    return "";
  JsLocs locs;
  js_view_expanded(v, &locs);
  const char *out = "";
  for (size_t i = 0; i < locs.len; i++) {
    const SomJson *t = js_member(locs.items[i].node, "contentMediaType");
    if (t != NULL && t->type == SOM_JSON_STR) {
      out = t->as.str;
      break;
    }
  }
  js_locs_free(&locs);
  return out;
}

int spec_schema_view_is_prose(const SpecSchemaView *v) {
  return strcmp(spec_schema_view_content_media_type(v),
                SPEC_PROSE_MEDIA_TYPE) == 0;
}
