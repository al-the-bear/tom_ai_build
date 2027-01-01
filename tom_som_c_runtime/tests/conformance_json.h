/* Shared helpers of the case runners that write a golden log (embedded,
 * release, release marks, change write), included by tests/conformance.c:
 * JSON text built in order and re-read, the comparisons of an outcome with a
 * case's `expect` (key order aside, or compact JSON with its key order), the
 * log escapes, and reading / writing the golden files. A port of the C++
 * runner's conformance_json.hpp.
 *
 * Uses the helpers of conformance.c (Checker, check, read_corpus,
 * g_corpus_dir). */

#include <sys/stat.h>
#include <unistd.h>

/* ---- building JSON text ---------------------------------------------------
 */

/* A JSON object or array built in order: `cj_put` / `cj_push` take an
 * already-encoded value (owned) and `cj_take` answers the text. */
typedef struct {
  SomBuf b;
  int first;
  char close;
} CjOut;

static void cj_obj(CjOut *o) {
  som_buf_init(&o->b);
  som_buf_putc(&o->b, '{');
  o->first = 1;
  o->close = '}';
}

static void cj_arr(CjOut *o) {
  som_buf_init(&o->b);
  som_buf_putc(&o->b, '[');
  o->first = 1;
  o->close = ']';
}

static void cj_put(CjOut *o, const char *key, char *value_owned) {
  if (!o->first)
    som_buf_putc(&o->b, ',');
  o->first = 0;
  char *k = som_json_encode_str(key);
  som_buf_puts(&o->b, k);
  free(k);
  som_buf_putc(&o->b, ':');
  som_buf_puts(&o->b, value_owned);
  free(value_owned);
}

static void cj_push(CjOut *o, char *value_owned) {
  if (!o->first)
    som_buf_putc(&o->b, ',');
  o->first = 0;
  som_buf_puts(&o->b, value_owned);
  free(value_owned);
}

static char *cj_take(CjOut *o) {
  som_buf_putc(&o->b, o->close);
  return som_buf_take(&o->b);
}

static char *cj_str(const char *s) { return som_json_encode_str(s); }

static char *cj_opt_str(const char *s) {
  return s != NULL ? som_json_encode_str(s) : som_strdup("null");
}

static char *cj_bool(int b) { return som_strdup(b ? "true" : "false"); }

static char *cj_int(long long n) { return som_format_i64(n); }

/* An int, `null` for 0 (a line that is not known). */
static char *cj_opt_line(int n) {
  return n != 0 ? som_format_i64(n) : som_strdup("null");
}

/* A JSON array of strings. */
static char *cj_strs(const SomStrList *items) {
  CjOut a;
  cj_arr(&a);
  for (size_t i = 0; i < items->len; i++)
    cj_push(&a, cj_str(items->items[i]));
  return cj_take(&a);
}

/* ---- reading ------------------------------------------------------------- */

static SomJson *cj_parse(const char *text) {
  char *err = NULL;
  SomJson *v = som_json_parse(text, &err);
  if (v == NULL) {
    fprintf(stderr, "internal JSON does not parse: %s: %.200s\n",
            err ? err : "", text);
    free(err);
    exit(3);
  }
  return v;
}

/* Compact JSON in its key order, as Dart's `jsonEncode` writes it. Owned. */
static char *cj_text(const SomJson *v) {
  return v == NULL ? som_strdup("null") : spec_json_encode(v);
}

static int cj_is_null(const SomJson *v) {
  return v == NULL || v->type == SOM_JSON_NULL;
}

/* The string at `k`, or NULL. */
static const char *cj_str_at(const SomJson *o, const char *k) {
  return som_json_as_str(som_json_get(o, k));
}

/* The strings of an array (a non-string as its JSON text). */
static void cj_str_list(const SomJson *v, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    const SomJson *x = som_json_array_at(v, i);
    const char *s = som_json_as_str(x);
    som_strlist_push(out, s != NULL ? som_strdup(s) : cj_text(x));
  }
}

/* JSON equality, key order aside; numbers by value. */
static int cj_same(const SomJson *a, const SomJson *b) {
  if (cj_is_null(a) || cj_is_null(b))
    return cj_is_null(a) && cj_is_null(b);
  int an = a->type == SOM_JSON_INT || a->type == SOM_JSON_FLOAT;
  int bn = b->type == SOM_JSON_INT || b->type == SOM_JSON_FLOAT;
  if (an || bn) {
    if (!(an && bn))
      return 0;
    double x = a->type == SOM_JSON_INT ? (double)a->as.integer : a->as.real;
    double y = b->type == SOM_JSON_INT ? (double)b->as.integer : b->as.real;
    return x == y;
  }
  if (a->type != b->type)
    return 0;
  switch (a->type) {
  case SOM_JSON_BOOL:
    return a->as.boolean == b->as.boolean;
  case SOM_JSON_STR:
    return strcmp(a->as.str, b->as.str) == 0;
  case SOM_JSON_ARRAY:
    if (a->as.array.len != b->as.array.len)
      return 0;
    for (size_t i = 0; i < a->as.array.len; i++) {
      if (!cj_same(a->as.array.items[i], b->as.array.items[i]))
        return 0;
    }
    return 1;
  case SOM_JSON_OBJECT:
    if (a->as.object.len != b->as.object.len)
      return 0;
    for (size_t i = 0; i < a->as.object.len; i++) {
      const SomJson *o = som_json_get(b, a->as.object.members[i].key);
      if (o == NULL || !cj_same(a->as.object.members[i].value, o))
        return 0;
    }
    return 1;
  default:
    return 1;
  }
}

/* Whether the object `o` has the key `k`. */
static int cj_has(const SomJson *o, const char *k) {
  if (o == NULL || o->type != SOM_JSON_OBJECT)
    return 0;
  for (size_t i = 0; i < o->as.object.len; i++) {
    if (strcmp(o->as.object.members[i].key, k) == 0)
      return 1;
  }
  return 0;
}

/* ---- the log ------------------------------------------------------------- */

/* `s` with `\`, line feed, carriage return and tab escaped, appended. */
static void cj_esc_into(SomBuf *b, const char *s) {
  for (const char *p = s; *p != '\0'; p++) {
    switch (*p) {
    case '\\':
      som_buf_puts(b, "\\\\");
      break;
    case '\n':
      som_buf_puts(b, "\\n");
      break;
    case '\r':
      som_buf_puts(b, "\\r");
      break;
    case '\t':
      som_buf_puts(b, "\\t");
      break;
    default:
      som_buf_putc(b, *p);
    }
  }
}

/* A value as Dart's string interpolation prints it: a string as it is, a
 * number as JSON, `true` / `false`, `null`; appended. */
static void cj_dart_into(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v)) {
    som_buf_puts(b, "null");
  } else if (v->type == SOM_JSON_STR) {
    som_buf_puts(b, v->as.str);
  } else if (v->type == SOM_JSON_BOOL) {
    som_buf_puts(b, v->as.boolean ? "true" : "false");
  } else {
    char *t = cj_text(v);
    som_buf_puts(b, t);
    free(t);
  }
}

/* `-` for null, else the escaped Dart text; appended. */
static void cj_opt_into(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v)) {
    som_buf_putc(b, '-');
    return;
  }
  SomBuf t;
  som_buf_init(&t);
  cj_dart_into(&t, v);
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

/* The compact JSON of `v`, appended. */
static void cj_text_into(SomBuf *b, const SomJson *v) {
  char *t = cj_text(v);
  som_buf_puts(b, t);
  free(t);
}

/* ---- files --------------------------------------------------------------- */

static char *cj_read_file(const char *path) {
  FILE *f = fopen(path, "rb");
  if (f == NULL)
    return NULL;
  SomBuf b;
  som_buf_init(&b);
  char chunk[8192];
  size_t n;
  while ((n = fread(chunk, 1, sizeof chunk, f)) > 0)
    som_buf_putn(&b, chunk, n);
  fclose(f);
  return som_buf_take(&b);
}

static void cj_write_file(const char *path, const char *content) {
  FILE *f = fopen(path, "wb");
  if (f == NULL)
    return;
  fwrite(content, 1, strlen(content), f);
  fclose(f);
}

/* Checks `log` against `golden/<dir>/c.log` (rewritten first when the
 * environment variable `update` is `1`) and byte for byte against
 * `golden/<dir>/dart.log`. */
static void cj_check_log(Checker *c, const char *prefix, const char *dir,
                         const char *log, const char *update) {
  char golden[4608], own[4700], dart[4700], name[512];
  snprintf(golden, sizeof golden, "%s/../golden/%s", g_corpus_dir, dir);
  snprintf(own, sizeof own, "%s/c.log", golden);
  snprintf(dart, sizeof dart, "%s/dart.log", golden);
  const char *flag = getenv(update);
  if (flag != NULL && strcmp(flag, "1") == 0) {
    mkdir(golden, 0755);
    cj_write_file(own, log);
  }
  char *mine = cj_read_file(own);
  snprintf(name, sizeof name, "%s.log == golden/%s/c.log", prefix, dir);
  if (mine == NULL) {
    char detail[256];
    snprintf(detail, sizeof detail, "c.log is missing (%s=1 writes it)",
             update);
    check(c, name, 0, detail);
  } else {
    char *diff = byte_diff(name, log, mine);
    check(c, name, strcmp(mine, log) == 0, diff);
    free(diff);
  }
  free(mine);
  char *dart_log = cj_read_file(dart);
  snprintf(name, sizeof name, "%s.log == golden/%s/dart.log", prefix, dir);
  if (dart_log == NULL) {
    check(c, name, 0, "dart.log missing");
  } else {
    char *diff = byte_diff(name, log, dart_log);
    check(c, name, strcmp(dart_log, log) == 0, diff);
    free(diff);
  }
  free(dart_log);
}

/* The model of the corpus file `name`. */
static SpecModel *cj_load_model(const char *name) {
  char *text = read_corpus(name);
  char *err = NULL;
  SpecModel *m = spec_model_from_json_str(text, &err);
  free(text);
  if (m == NULL) {
    fprintf(stderr, "load model %s: %s\n", name, err ? err : "(null)");
    exit(2);
  }
  return m;
}

/* Checks an outcome (JSON text, owned) against the case's `expect`, key order
 * aside; answers the parsed outcome (owned). An outcome of `{}` is a thrown
 * case and is not compared. */
static SomJson *cj_expect(Checker *c, const char *name, const SomJson *kase,
                          char *outcome_owned, int key_order) {
  SomJson *outcome = cj_parse(outcome_owned);
  free(outcome_owned);
  if (outcome->as.object.len == 0)
    return outcome;
  const SomJson *want = som_json_get(kase, "expect");
  int same;
  char *got_text = cj_text(outcome);
  char *want_text = cj_text(want);
  if (key_order)
    same = strcmp(got_text, want_text) == 0;
  else
    same = cj_same(outcome, want);
  if (!same) {
    SomBuf d;
    som_buf_init(&d);
    som_buf_puts(&d, "got ");
    som_buf_putn(&d, got_text,
                 strlen(got_text) > 1800 ? 1800 : strlen(got_text));
    som_buf_puts(&d, " want ");
    som_buf_putn(&d, want_text,
                 strlen(want_text) > 1800 ? 1800 : strlen(want_text));
    char *detail = som_buf_take(&d);
    check(c, name, 0, detail);
    free(detail);
  } else {
    check(c, name, 1, NULL);
  }
  free(got_text);
  free(want_text);
  return outcome;
}

/* `path` with `.` and `..` segments folded, absolute. Owned. */
static char *cj_normalize(const char *path) {
  char cwd[4096];
  SomBuf full;
  som_buf_init(&full);
  if (path[0] != '/' && getcwd(cwd, sizeof cwd) != NULL) {
    som_buf_puts(&full, cwd);
    som_buf_putc(&full, '/');
  }
  som_buf_puts(&full, path);
  char *text = som_buf_take(&full);
  SomStrList parts;
  som_strlist_init(&parts);
  for (char *seg = text; seg != NULL;) {
    char *slash = strchr(seg, '/');
    if (slash != NULL)
      *slash = '\0';
    if (strcmp(seg, "..") == 0) {
      if (parts.len > 0)
        som_strlist_remove_at(&parts, parts.len - 1);
    } else if (strcmp(seg, ".") != 0 && seg[0] != '\0') {
      som_strlist_push_copy(&parts, seg);
    }
    seg = slash != NULL ? slash + 1 : NULL;
  }
  free(text);
  SomBuf out;
  som_buf_init(&out);
  for (size_t i = 0; i < parts.len; i++) {
    som_buf_putc(&out, '/');
    som_buf_puts(&out, parts.items[i]);
  }
  if (parts.len == 0)
    som_buf_putc(&out, '/');
  som_strlist_free(&parts);
  return som_buf_take(&out);
}
