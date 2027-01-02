/* spec_section_history — one section's history through a release. A port of
 * the Dart reference `spec_section_history.dart`; see
 * include/spec_section_history.h. */
#include "spec_section_history.h"

#include <stdlib.h>
#include <string.h>

#include "spec_embedded.h"
#include "spec_markdown_table.h"
#include "spec_rcy_internal.h"
#include "spec_review_annotations.h"
#include "spec_round_end.h"

const char *
spec_section_history_refusal_code_name(SpecSectionHistoryRefusalCode c) {
  switch (c) {
  case SPEC_SECTION_HISTORY_REFUSAL_REPORT_INVALID:
    return "reportInvalid";
  case SPEC_SECTION_HISTORY_REFUSAL_NOT_ROUND:
    return "notRound";
  case SPEC_SECTION_HISTORY_REFUSAL_MIXED_RELEASES:
    return "mixedReleases";
  default:
    return "";
  }
}

void spec_section_history_refusal_init(SpecSectionHistoryRefusal *r) {
  memset(r, 0, sizeof *r);
}

void spec_section_history_refusal_free(SpecSectionHistoryRefusal *r) {
  free(r->concerns);
  free(r->message);
  spec_section_history_refusal_init(r);
}

static char *jstr(const char *s) {
  return s == NULL ? som_strdup("null") : som_json_encode_str(s);
}

char *spec_section_history_refusal_to_json(const SpecSectionHistoryRefusal *r) {
  char *code = jstr(spec_section_history_refusal_code_name(r->code));
  char *concerns = jstr(r->concerns);
  char *msg = jstr(r->message);
  char *out = rcy_fmt("{\"code\":%s,\"concerns\":%s,\"message\":%s}", code,
                      concerns, msg);
  free(code);
  free(concerns);
  free(msg);
  return out;
}

char *spec_change_report_section_to_json(const SpecChangeReportSection *s) {
  char *doc = jstr(s->document), *path = jstr(s->path), *chain = jstr(s->chain);
  char *start = jstr(s->start), *now = jstr(s->now);
  char *out = rcy_fmt("{\"number\":%d,\"document\":%s,\"path\":%s,\"chain\":%s,"
                      "\"start\":%s,\"now\":%s}",
                      s->number, doc, path, chain, start, now);
  free(doc);
  free(path);
  free(chain);
  free(start);
  free(now);
  return out;
}

void spec_change_report_free(SpecChangeReport *r) {
  free(r->name);
  som_json_free(r->data);
  for (size_t i = 0; i < r->sections_len; i++) {
    SpecChangeReportSection *s = &r->sections[i];
    free(s->document);
    free(s->path);
    free(s->chain);
    free(s->start);
    free(s->now);
  }
  free(r->sections);
  memset(r, 0, sizeof *r);
}

const char *spec_change_report_str(const SpecChangeReport *r, const char *key) {
  return som_json_as_str(som_json_get(r->data, key));
}

const SomJson *spec_change_report_changes(const SpecChangeReport *r) {
  return som_json_get(r->data, "changes");
}

const SomJson *spec_change_report_planning_writes(const SpecChangeReport *r) {
  const SomJson *v = som_json_get(r->data, "planningWrites");
  return v == NULL || v->type != SOM_JSON_ARRAY ? NULL : v;
}

/* ---- reading a report ------------------------------------------------------
 */

typedef struct {
  SomStrList lines;
  SpecChangeReport *out;
  SpecSectionHistoryRefusal *refusal;
  const char *name;
  int cs;      /* the open section's number, -1 none */
  char *title; /* its title */
  char *document, *path, *start, *now;
  int part; /* 0 none, 1 START, 2 NOW */
} Reader;

static int invalid(Reader *r, char *why) {
  r->refusal->code = SPEC_SECTION_HISTORY_REFUSAL_REPORT_INVALID;
  r->refusal->message = rcy_fmt("%s: %s", r->name, why);
  r->refusal->concerns = som_strdup(r->name);
  free(why);
  return 0;
}

static void reader_reset(Reader *r) {
  free(r->title);
  free(r->document);
  free(r->path);
  free(r->start);
  free(r->now);
  r->title = r->document = r->path = r->start = r->now = NULL;
  r->cs = -1;
  r->part = 0;
}

static int finish(Reader *r) {
  if (r->cs < 0)
    return 1;
  if (r->document == NULL || r->path == NULL)
    return invalid(r, rcy_fmt("CS-%d names no Document or Path", r->cs));
  SpecChangeReport *o = r->out;
  o->sections =
      realloc(o->sections, (o->sections_len + 1) * sizeof *o->sections);
  SpecChangeReportSection *s = &o->sections[o->sections_len++];
  s->number = r->cs;
  char *prefix = rcy_fmt("%s: ", r->document);
  s->chain = rcy_starts(r->title, prefix)
                 ? som_strdup(r->title + strlen(prefix))
                 : som_strdup(r->title);
  free(prefix);
  s->document = r->document;
  s->path = r->path;
  s->start = r->start;
  s->now = r->now;
  r->document = r->path = r->start = r->now = NULL;
  reader_reset(r);
  return 1;
}

/* `^(`{3,})([A-Za-z]*)$`: the backtick run's length, 0 when no match. */
static size_t fence_open(const char *line) {
  size_t n = 0;
  while (line[n] == '`')
    n++;
  if (n < 3)
    return 0;
  for (const char *p = line + n; *p; p++) {
    if (!((*p >= 'A' && *p <= 'Z') || (*p >= 'a' && *p <= 'z')))
      return 0;
  }
  return n;
}

/* `^### <!--\[CS-([0-9]+)\]--> (.*)$`. */
static int section_heading(const char *line, int *number, const char **title) {
  const char *p = "### <!--[CS-";
  if (!rcy_starts(line, p))
    return 0;
  const char *s = line + strlen(p);
  int n = 0, digits = 0;
  while (*s >= '0' && *s <= '9') {
    n = n * 10 + (*s - '0');
    s++;
    digits++;
  }
  if (digits == 0 || !rcy_starts(s, "]--> "))
    return 0;
  *number = n;
  *title = s + 5;
  return 1;
}

/* `^#### <!--\[(START|NOW)-[0-9]+\]-->`: 1 START, 2 NOW, 0 none. */
static int part_heading(const char *line) {
  const char *p = "#### <!--[";
  if (!rcy_starts(line, p))
    return 0;
  const char *s = line + strlen(p);
  int part = 0;
  if (rcy_starts(s, "START-")) {
    part = 1;
    s += 6;
  } else if (rcy_starts(s, "NOW-")) {
    part = 2;
    s += 4;
  } else {
    return 0;
  }
  int digits = 0;
  while (*s >= '0' && *s <= '9') {
    s++;
    digits++;
  }
  return digits > 0 && rcy_starts(s, "]-->") ? part : 0;
}

int spec_change_report_read(const char *markdown, const char *name,
                            SpecSchemaResolver *schemas, SpecChangeReport *out,
                            SpecSectionHistoryRefusal *refusal) {
  memset(out, 0, sizeof *out);
  spec_section_history_refusal_init(refusal);
  out->name = som_strdup(name);
  Reader r;
  memset(&r, 0, sizeof r);
  r.out = out;
  r.refusal = refusal;
  r.name = name;
  r.cs = -1;
  rcy_split(markdown, '\n', &r.lines);
  char *yaml = NULL;
  int in_changes = 0, ok = 1;
  for (size_t k = 0; ok && k < r.lines.len; k++) {
    const char *line = r.lines.items[k];
    size_t open = fence_open(line);
    if (open > 0) {
      size_t close = k + 1;
      while (close < r.lines.len &&
             !(strlen(r.lines.items[close]) == open &&
               strncmp(r.lines.items[close], line, open) == 0))
        close++;
      if (close >= r.lines.len) {
        ok = invalid(
            &r, rcy_fmt("the fenced block at line %zu is not closed", k + 1));
        break;
      }
      SomBuf t;
      som_buf_init(&t);
      for (size_t i = k + 1; i < close; i++) {
        if (i > k + 1)
          som_buf_putc(&t, '\n');
        som_buf_puts(&t, r.lines.items[i]);
      }
      char *text = som_buf_take(&t);
      if (r.cs >= 0 && r.part == 1) {
        free(r.start);
        r.start = text;
      } else if (r.cs >= 0 && r.part == 2) {
        free(r.now);
        r.now = text;
      } else if (in_changes && yaml == NULL) {
        yaml = text;
      } else {
        free(text);
      }
      r.part = 0;
      k = close;
      continue;
    }
    if (rcy_starts(line, "## <!--[CHANGES]-->")) {
      ok = finish(&r);
      in_changes = 1;
      continue;
    }
    int number;
    const char *title;
    if (section_heading(line, &number, &title)) {
      ok = finish(&r);
      r.cs = number;
      r.title = som_strdup(title);
      continue;
    }
    int part = part_heading(line);
    if (part != 0) {
      r.part = part;
      continue;
    }
    if (line[0] == '#') {
      ok = finish(&r);
      in_changes = 0;
      continue;
    }
    if (r.cs < 0)
      continue;
    if (rcy_starts(line, "Document: ")) {
      free(r.document);
      r.document = som_strdup(line + 10);
    } else if (rcy_starts(line, "Path: ")) {
      free(r.path);
      r.path = som_strdup(line + 6);
    }
  }
  if (ok)
    ok = finish(&r);
  reader_reset(&r);
  som_strlist_free(&r.lines);
  if (ok && yaml == NULL)
    ok = invalid(&r, som_strdup("it has no CHANGES section with a block"));
  if (ok) {
    SpecEmbeddedParse p;
    spec_embedded_parse_yaml(yaml, &p);
    if (p.errors_len > 0 || p.value == NULL ||
        p.value->type != SOM_JSON_OBJECT) {
      ok = invalid(&r,
                   som_strdup("its CHANGES block does not read as a YAML map"));
    } else {
      out->data = p.value;
      p.value = NULL;
    }
    spec_embedded_parse_free(&p);
  }
  if (ok) {
    SpecSchemaResolver *own = NULL;
    SpecSchemaResolver *resolver = schemas;
    if (resolver == NULL)
      resolver = own = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    const SpecResolvedSchema *schema =
        spec_schema_resolver_resolve(resolver, SPEC_CHANGE_REPORT_SCHEMA_ID);
    if (schema == NULL) {
      ok = invalid(&r, rcy_fmt("the schema %s is not found",
                               SPEC_CHANGE_REPORT_SCHEMA_ID));
    } else {
      SpecJsonSchemaChecker *checker = spec_json_schema_checker_new(resolver);
      SpecJsonSchemaResult res;
      spec_json_schema_checker_check(checker, out->data, schema,
                                     SPEC_CHANGE_REPORT_SCHEMA_ID, &res);
      if (res.errors_len > 0) {
        const SpecJsonSchemaError *e = &res.errors[0];
        ok = invalid(&r,
                     rcy_fmt("its CHANGES block fails change-report/1.1 "
                             "at %s: %s",
                             e->path[0] == '\0' ? "/" : e->path, e->message));
      }
      spec_json_schema_result_free(&res);
      spec_json_schema_checker_free(checker);
    }
    if (own != NULL)
      spec_schema_resolver_free(own);
  }
  free(yaml);
  if (!ok)
    spec_change_report_free(out);
  return ok;
}

/* ---- the history ------------------------------------------------------------
 */

static const char *rstr(const SpecChangeReport *r, const char *k) {
  return spec_change_report_str(r, k);
}

static const char *or_null(const char *s) { return s == NULL ? "null" : s; }

/* A JSON value as Dart's string interpolation prints it. */
static char *dart_text(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return som_strdup("null");
  if (v->type == SOM_JSON_STR)
    return som_strdup(v->as.str);
  if (v->type == SOM_JSON_BOOL)
    return som_strdup(v->as.boolean ? "true" : "false");
  return spec_json_encode(v);
}

static int json_str_is(const SomJson *v, const char *s) {
  return v != NULL && v->type == SOM_JSON_STR && strcmp(v->as.str, s) == 0;
}

static void round_items(const SpecSectionRound *r, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < r->changes_len; i++) {
    const SomJson *items = som_json_get(r->changes[i], "changeItems");
    for (size_t k = 0; k < som_json_array_len(items); k++) {
      const char *s = som_json_as_str(som_json_array_at(items, k));
      if (s != NULL)
        rcy_add(out, s);
    }
  }
}

static size_t round_unattributed(const SpecSectionRound *r) {
  size_t n = 0;
  for (size_t i = 0; i < r->changes_len; i++) {
    const SomJson *u = som_json_get(r->changes[i], "unattributed");
    n += u != NULL && u->type == SOM_JSON_BOOL && u->as.boolean;
  }
  return n;
}

void spec_section_history_free(SpecSectionHistory *h) {
  free(h->section);
  free(h->document);
  free(h->chain);
  for (size_t i = 0; i < h->rounds_len; i++)
    free(h->rounds[i].changes);
  free(h->rounds);
  free(h->markdown);
  memset(h, 0, sizeof *h);
}

char *spec_section_history_to_json(const SpecSectionHistory *h) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "section", som_json_new_str(h->section));
  som_json_object_put(o, "document",
                      h->document == NULL ? som_json_new_null()
                                          : som_json_new_str(h->document));
  som_json_object_put(o, "chain",
                      h->chain == NULL ? som_json_new_null()
                                       : som_json_new_str(h->chain));
  SomJson *reports = som_json_new_array();
  for (size_t i = 0; i < h->reports_len; i++)
    som_json_array_push(reports, som_json_new_str(h->reports[i]->name));
  som_json_object_put(o, "reports", reports);
  const char *newest = h->reports_len == 0
                           ? NULL
                           : rstr(h->reports[h->reports_len - 1], "toCommit");
  som_json_object_put(o, "newestCommit",
                      newest == NULL ? som_json_new_null()
                                     : som_json_new_str(newest));
  SomJson *rounds = som_json_new_array();
  for (size_t i = 0; i < h->rounds_len; i++) {
    const SpecSectionRound *r = &h->rounds[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "report", som_json_new_str(r->report->name));
    const char *keys[] = {"round", "step", "fromCommit", "toCommit"};
    for (int k = 0; k < 4; k++) {
      const char *v = rstr(r->report, keys[k]);
      som_json_object_put(
          x, keys[k], v == NULL ? som_json_new_null() : som_json_new_str(v));
    }
    som_json_object_put(x, "path", som_json_new_str(r->section->path));
    som_json_object_put(x, "chain", som_json_new_str(r->section->chain));
    SomStrList items;
    round_items(r, &items);
    SomJson *its = som_json_new_array();
    for (size_t k = 0; k < items.len; k++)
      som_json_array_push(its, som_json_new_str(items.items[k]));
    som_strlist_free(&items);
    som_json_object_put(x, "changeItems", its);
    som_json_object_put(x, "unattributed",
                        som_json_new_int((long long)round_unattributed(r)));
    som_json_object_put(x, "added",
                        som_json_new_bool(r->section->start == NULL));
    som_json_object_put(x, "removed",
                        som_json_new_bool(r->section->now == NULL));
    som_json_array_push(rounds, x);
  }
  som_json_object_put(o, "rounds", rounds);
  som_json_object_put(o, "noHistory", som_json_new_bool(h->rounds_len == 0));
  char *out = spec_json_encode(o);
  som_json_free(o);
  return out;
}

/* ---- showing a part
 * ---------------------------------------------------------- */

/* `s` with every `<!--[…]…-->\s*` removed. */
static char *remove_key_values(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  const char *p = s;
  for (;;) {
    const char *at = strstr(p, "<!--[");
    if (at == NULL) {
      som_buf_puts(&b, p);
      break;
    }
    const char *close = strchr(at + 5, ']');
    const char *gt = close == NULL ? NULL : strchr(close + 1, '>');
    if (gt == NULL || gt - 2 < close + 1 || gt[-1] != '-' || gt[-2] != '-') {
      som_buf_putn(&b, p, (size_t)(at + 1 - p));
      p = at + 1;
      continue;
    }
    som_buf_putn(&b, p, (size_t)(at - p));
    p = gt + 1;
    while (rcy_space(*p))
      p++;
  }
  return som_buf_take(&b);
}

/* `s` with every `<a id="[^"]*"></a>\s?` removed. */
static char *remove_anchors(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  const char *p = s;
  for (;;) {
    const char *at = strstr(p, "<a id=\"");
    if (at == NULL) {
      som_buf_puts(&b, p);
      break;
    }
    const char *q = strchr(at + 7, '"');
    if (q == NULL || !rcy_starts(q, "\"></a>")) {
      som_buf_putn(&b, p, (size_t)(at + 1 - p));
      p = at + 1;
      continue;
    }
    som_buf_putn(&b, p, (size_t)(at - p));
    p = q + 6;
    if (rcy_space(*p))
      p++;
  }
  return som_buf_take(&b);
}

/* The heading text of `line` (`^#+ (.*)$` or a div heading), NULL when it is
 * none. Owned. */
static char *heading_text(const char *line) {
  size_t n = 0;
  while (line[n] == '#')
    n++;
  if (n > 0 && line[n] == ' ')
    return som_strdup(line + n + 1);
  const char *div = "<div class=\"heading";
  if (!rcy_starts(line, div))
    return NULL;
  const char *p = line + strlen(div);
  int digits = 0;
  while (*p >= '0' && *p <= '9') {
    p++;
    digits++;
  }
  if (digits == 0 || *p != '"')
    return NULL;
  p++;
  const char *gt = strchr(p, '>');
  if (gt == NULL)
    return NULL;
  size_t len = strlen(line);
  const char *end = "</div>";
  if (len < 6 || strcmp(line + len - 6, end) != 0)
    return NULL;
  const char *inner = gt + 1;
  const char *stop = line + len - 6;
  /* `(.*)</div>$` greedy: the inner text runs to the last `</div>`. */
  if (stop < inner)
    return NULL;
  return som_strdup_n(inner, (size_t)(stop - inner));
}

static char *display(const char *part) {
  SomStrList lines;
  rcy_split(part, '\n', &lines);
  for (size_t k = 0; k < lines.len; k++) {
    char *line = lines.items[k];
    if (k == 0) {
      char *h = heading_text(line);
      if (h != NULL) {
        char *kv = remove_key_values(h);
        char *nl = rcy_fmt("**Heading:** %s", kv);
        free(kv);
        free(h);
        free(line);
        line = nl;
      }
    }
    lines.items[k] = remove_anchors(line);
    free(line);
  }
  char *out = som_strlist_join(&lines, "\n");
  som_strlist_free(&lines);
  return out;
}

/* The first `<!--\[([^\]]+)\]` id of `line`, NULL when none. Owned. */
static char *heading_id(const char *line) {
  for (const char *p = strstr(line, "<!--["); p != NULL;
       p = strstr(p + 1, "<!--[")) {
    const char *s = p + 5, *e = s;
    while (*e != '\0' && *e != ']')
      e++;
    if (*e == ']' && e > s)
      return som_strdup_n(s, (size_t)(e - s));
  }
  return NULL;
}

/* The cells of a table row, trimmed (split on `|` not after a backslash). */
static void cells_of(const char *row, SomStrList *out) {
  som_strlist_init(out);
  const char *s = row, *e = row + strlen(row);
  while (s < e && rcy_space(*s))
    s++;
  while (e > s && rcy_space(e[-1]))
    e--;
  SomStrList parts;
  som_strlist_init(&parts);
  const char *start = s;
  for (const char *p = s; p <= e; p++) {
    if (p == e || (*p == '|' && (p == s || p[-1] != '\\'))) {
      som_strlist_push(&parts, som_strdup_n(start, (size_t)(p - start)));
      start = p + 1;
    }
  }
  for (size_t i = 1; i + 1 < parts.len; i++) {
    const char *a = parts.items[i], *b = a + strlen(a);
    while (a < b && rcy_space(*a))
      a++;
    while (b > a && rcy_space(b[-1]))
      b--;
    som_strlist_push(out, som_strdup_n(a, (size_t)(b - a)));
  }
  som_strlist_free(&parts);
}

static char *row_view(const char *shown, const SomStrList *ids) {
  SomStrList lines;
  rcy_split(shown, '\n', &lines);
  char *out = NULL;
  for (size_t k = 0; k < lines.len; k++) {
    const char *line = lines.items[k];
    if (line[0] != '|')
      continue;
    SomStrList cells;
    cells_of(line, &cells);
    if (cells.len == 0 || !som_strlist_contains(ids, cells.items[0])) {
      som_strlist_free(&cells);
      continue;
    }
    size_t h = k;
    while (h > 0 && lines.items[h - 1][0] == '|')
      h--;
    if (h + 1 >= k) {
      som_strlist_free(&cells);
      break;
    }
    SomStrList labels;
    cells_of(lines.items[h], &labels);
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "**Heading:** ");
    som_buf_puts(&b, cells.items[0]);
    som_buf_puts(&b, "\n\n| TomSpecField | Value |\n| --- | --- |");
    for (size_t c = 1; c < cells.len && c < labels.len; c++) {
      const char *row[2] = {labels.items[c], cells.items[c]};
      char *r = spec_markdown_table_row(row, 2);
      som_buf_putc(&b, '\n');
      som_buf_puts(&b, r);
      free(r);
    }
    out = som_buf_take(&b);
    som_strlist_free(&labels);
    som_strlist_free(&cells);
    break;
  }
  som_strlist_free(&lines);
  return out;
}

static char *clean(const char *part, const SomStrList *ids) {
  const char *nl = strchr(part, '\n');
  char *first =
      nl == NULL ? som_strdup(part) : som_strdup_n(part, (size_t)(nl - part));
  char *own = heading_id(first);
  free(first);
  char *rc = spec_release_clean_text(part);
  char *nb = spec_remove_annotation_blocks_text(rc);
  char *shown = display(nb);
  free(rc);
  free(nb);
  if (own == NULL || som_strlist_contains(ids, own)) {
    free(own);
    return shown;
  }
  free(own);
  char *row = row_view(shown, ids);
  if (row == NULL)
    return shown;
  free(shown);
  return row;
}

/* ---- the marked difference
 * ---------------------------------------------------- */

typedef struct {
  char op; /* '=', '-', '+' */
  const char *t;
} Op;

typedef struct {
  Op *items;
  size_t len;
} Ops;

static void lcs(const SomStrList *a, const SomStrList *b, Ops *out) {
  size_t n = a->len, m = b->len;
  int *dp = calloc((n + 1) * (m + 1), sizeof(int));
#define DP(i, j) dp[(i) * (m + 1) + (j)]
  for (size_t ii = n; ii-- > 0;) {
    for (size_t jj = m; jj-- > 0;) {
      if (strcmp(a->items[ii], b->items[jj]) == 0)
        DP(ii, jj) = DP(ii + 1, jj + 1) + 1;
      else
        DP(ii, jj) =
            DP(ii + 1, jj) >= DP(ii, jj + 1) ? DP(ii + 1, jj) : DP(ii, jj + 1);
    }
  }
  out->items = malloc((n + m + 1) * sizeof(Op));
  out->len = 0;
  size_t i = 0, j = 0;
  while (i < n && j < m) {
    if (strcmp(a->items[i], b->items[j]) == 0) {
      out->items[out->len++] = (Op){'=', a->items[i]};
      i++;
      j++;
    } else if (DP(i + 1, j) >= DP(i, j + 1)) {
      out->items[out->len++] = (Op){'-', a->items[i++]};
    } else {
      out->items[out->len++] = (Op){'+', b->items[j++]};
    }
  }
#undef DP
  while (i < n)
    out->items[out->len++] = (Op){'-', a->items[i++]};
  while (j < m)
    out->items[out->len++] = (Op){'+', b->items[j++]};
  free(dp);
}

static void slide(Ops *ops) {
  Op *o = ops->items;
  size_t len = ops->len;
  for (size_t k = 1; k < len; k++) {
    if (o[k].op == '=' || o[k - 1].op != '=')
      continue;
    size_t e = k;
    while (e + 1 < len && o[e + 1].op == o[k].op)
      e++;
    while (k >= 1 && o[k - 1].op == '=' && rcy_blank(o[k - 1].t) &&
           strcmp(o[e].t, o[k - 1].t) == 0) {
      char kind = o[k].op;
      o[k - 1].op = kind;
      o[e].op = '=';
      k--;
      e--;
    }
    k = e;
  }
}

/* The tokens of `s`: white space runs, word runs, single other characters
 * (a UTF-8 sequence counts as one). */
static void tokens(const char *s, SomStrList *out) {
  som_strlist_init(out);
  const unsigned char *p = (const unsigned char *)s;
  while (*p) {
    const unsigned char *q = p;
    if (rcy_space((char)*q)) {
      while (*q && rcy_space((char)*q))
        q++;
    } else if ((*q >= 'A' && *q <= 'Z') || (*q >= 'a' && *q <= 'z') ||
               (*q >= '0' && *q <= '9') || *q == '_') {
      while ((*q >= 'A' && *q <= 'Z') || (*q >= 'a' && *q <= 'z') ||
             (*q >= '0' && *q <= '9') || *q == '_')
        q++;
    } else {
      q++;
      while ((*q & 0xC0) == 0x80)
        q++;
    }
    som_strlist_push(out, som_strdup_n((const char *)p, (size_t)(q - p)));
    p = q;
  }
}

typedef struct {
  SpecReleaseChangeMark **items;
  size_t len;
} MarkRefs;

static void words_of(const char *s, SomStrList *out) {
  SomStrList t;
  tokens(s, &t);
  som_strlist_init(out);
  for (size_t i = 0; i < t.len; i++) {
    if (!rcy_blank(t.items[i]))
      rcy_add(out, t.items[i]);
  }
  som_strlist_free(&t);
}

static int all_in(const SomStrList *x, const SomStrList *y) {
  for (size_t i = 0; i < x->len; i++) {
    if (!som_strlist_contains(y, x->items[i]))
      return 0;
  }
  return 1;
}

static int overlap(const char *a, const char *b) {
  SomStrList x, y;
  words_of(a == NULL ? "" : a, &x);
  words_of(b, &y);
  int r = x.len > 0 && y.len > 0 && (all_in(&x, &y) || all_in(&y, &x));
  som_strlist_free(&x);
  som_strlist_free(&y);
  return r;
}

static char *mark(const char *gone, const char *come, const MarkRefs *marks) {
  SomStrList items;
  som_strlist_init(&items);
  for (size_t i = 0; i < marks->len; i++) {
    const SpecReleaseChangeMark *m = marks->items[i];
    if (overlap(m->removed, gone) || overlap(m->added, come)) {
      for (size_t k = 0; k < m->change_items.len; k++)
        rcy_add(&items, m->change_items.items[k]);
    }
  }
  char *mk = gone[0] == '\0'   ? rcy_fmt("{++%s++}", come)
             : come[0] == '\0' ? rcy_fmt("{--%s--}", gone)
                               : rcy_fmt("{~~%s~>%s~~}", gone, come);
  if (items.len > 0) {
    char *token = spec_format_change_token(&items);
    char *out = rcy_fmt("%s%s", mk, token);
    free(token);
    free(mk);
    mk = out;
  }
  som_strlist_free(&items);
  return mk;
}

static char *marked_line(const char *older, const char *newer,
                         const MarkRefs *marks) {
  SomStrList a, b;
  tokens(older, &a);
  tokens(newer, &b);
  Ops ops;
  lcs(&a, &b, &ops);
  slide(&ops);
  SomBuf out;
  som_buf_init(&out);
  size_t k = 0;
  while (k < ops.len) {
    if (ops.items[k].op == '=') {
      som_buf_puts(&out, ops.items[k].t);
      k++;
      continue;
    }
    SomBuf gone, come;
    som_buf_init(&gone);
    som_buf_init(&come);
    while (k < ops.len) {
      char op = ops.items[k].op;
      if (op == '=') {
        size_t e = k;
        while (e < ops.len && ops.items[e].op == '=' &&
               rcy_blank(ops.items[e].t))
          e++;
        if (e == k || e == ops.len || ops.items[e].op == '=')
          break;
        for (size_t w = k; w < e; w++) {
          som_buf_puts(&gone, ops.items[w].t);
          som_buf_puts(&come, ops.items[w].t);
        }
        k = e;
        continue;
      }
      som_buf_puts(op == '-' ? &gone : &come, ops.items[k].t);
      k++;
    }
    char *g = som_buf_take(&gone), *c = som_buf_take(&come);
    char *m = mark(g, c, marks);
    som_buf_puts(&out, m);
    free(m);
    free(g);
    free(c);
  }
  free(ops.items);
  som_strlist_free(&a);
  som_strlist_free(&b);
  return som_buf_take(&out);
}

static char *marked_diff(const char *older, const char *newer,
                         const MarkRefs *marks) {
  SomStrList a, b, out;
  rcy_split(older, '\n', &a);
  rcy_split(newer, '\n', &b);
  som_strlist_init(&out);
  Ops ops;
  lcs(&a, &b, &ops);
  size_t k = 0;
  while (k < ops.len) {
    if (ops.items[k].op == '=') {
      som_strlist_push_copy(&out, ops.items[k].t);
      k++;
      continue;
    }
    SomStrList gone, come;
    som_strlist_init(&gone);
    som_strlist_init(&come);
    while (k < ops.len && ops.items[k].op != '=') {
      som_strlist_push_copy(ops.items[k].op == '-' ? &gone : &come,
                            ops.items[k].t);
      k++;
    }
    size_t paired = gone.len < come.len ? gone.len : come.len;
    for (size_t p = 0; p < paired; p++)
      som_strlist_push(&out, marked_line(gone.items[p], come.items[p], marks));
    for (size_t g = paired; g < gone.len; g++) {
      if (!rcy_blank(gone.items[g]))
        som_strlist_push(&out, mark(gone.items[g], "", marks));
    }
    for (size_t c = paired; c < come.len; c++) {
      if (rcy_blank(come.items[c]))
        som_strlist_push_copy(&out, come.items[c]);
      else
        som_strlist_push(&out, mark("", come.items[c], marks));
    }
    som_strlist_free(&gone);
    som_strlist_free(&come);
  }
  free(ops.items);
  char *text = som_strlist_join(&out, "\n");
  som_strlist_free(&a);
  som_strlist_free(&b);
  som_strlist_free(&out);
  return text;
}

/* ---- the document
 * -------------------------------------------------------------- */

static void describe(SomBuf *b, const SomJson *c) {
  const SomJson *what = som_json_get(c, "what");
  char *kind = dart_text(som_json_get(c, "kind"));
  som_buf_puts(b, kind);
  free(kind);
  som_buf_putc(b, ' ');
  if (json_str_is(what, "formField")) {
    char *f = dart_text(som_json_get(c, "field"));
    som_buf_puts(b, "form field ");
    som_buf_puts(b, f);
    free(f);
  } else if (json_str_is(what, "item")) {
    const SomJson *sid = som_json_get(c, "sectionId");
    char *t = dart_text(sid == NULL || sid->type == SOM_JSON_NULL
                            ? som_json_get(c, "path")
                            : sid);
    som_buf_puts(b, "item ");
    som_buf_puts(b, t);
    free(t);
  } else if (json_str_is(what, "itemId")) {
    som_buf_puts(b, "section id");
  } else if (what != NULL && what->type == SOM_JSON_STR) {
    som_buf_puts(b, what->as.str);
  }
  const SomJson *items = som_json_get(c, "changeItems");
  if (som_json_array_len(items) > 0) {
    som_buf_puts(b, " (");
    for (size_t i = 0; i < som_json_array_len(items); i++) {
      if (i > 0)
        som_buf_puts(b, ", ");
      char *t = dart_text(som_json_array_at(items, i));
      som_buf_puts(b, t);
      free(t);
    }
    som_buf_putc(b, ')');
  }
  const SomJson *u = som_json_get(c, "unattributed");
  if (u != NULL && u->type == SOM_JSON_BOOL && u->as.boolean)
    som_buf_puts(b, ", unattributed");
}

static char *trim_right_owned(char *s) {
  size_t n = strlen(s);
  while (n > 0 && rcy_space(s[n - 1]))
    n--;
  s[n] = '\0';
  return s;
}

static char *history_text(const char *section,
                          const SpecChangeReportSection *last,
                          const SpecChangeReport *const *reports,
                          size_t reports_len, const SpecSectionRound *rounds,
                          size_t rounds_len, const SomStrList *ids) {
  const SpecChangeReport *first = reports[0];
  SomBuf b;
  som_buf_init(&b);
  SomBuf rl;
  som_buf_init(&rl);
  for (size_t i = 0; i < reports_len; i++) {
    if (i > 0)
      som_buf_puts(&rl, ", ");
    som_buf_puts(&rl, or_null(rstr(reports[i], "round")));
    som_buf_puts(&rl, " (");
    som_buf_puts(&rl, reports[i]->name);
    som_buf_putc(&rl, ')');
  }
  char *rep = som_buf_take(&rl);
  SomBuf rn;
  som_buf_init(&rn);
  for (size_t i = 0; i < rounds_len; i++) {
    if (i > 0)
      som_buf_puts(&rn, ", ");
    som_buf_puts(&rn, or_null(rstr(rounds[i].report, "round")));
  }
  char *rnd = som_buf_take(&rn);
  char *t = rcy_fmt("# <!--[SECTION-HISTORY]--> Section History: %s\n\n"
                    "Product: %s\nVersion: %s\nDocument: %s\nSection: %s\n"
                    "Chain: %s\nReports: %s\nNewestCommit: %s\nRounds: %s\n",
                    last->chain, or_null(rstr(first, "product")),
                    or_null(rstr(first, "version")), last->document, section,
                    last->chain, rep,
                    or_null(rstr(reports[reports_len - 1], "toCommit")), rnd);
  som_buf_puts(&b, t);
  free(t);
  free(rep);
  free(rnd);

  const char *base = rounds[0].section->start;
  const SpecSectionRound *last_round = &rounds[rounds_len - 1];
  int removed = last_round->section->now == NULL;
  const char *newest =
      last_round->section->now != NULL     ? last_round->section->now
      : last_round->section->start != NULL ? last_round->section->start
                                           : "";
  SpecReleaseChangeMarks *all = calloc(rounds_len + 1, sizeof *all);
  MarkRefs marks = {NULL, 0};
  for (size_t i = 0; i < rounds_len; i++) {
    const char *now = rounds[i].section->now;
    spec_release_change_marks_of(now == NULL ? "" : now, &all[i]);
    marks.items =
        realloc(marks.items, (marks.len + all[i].len + 1) * sizeof(void *));
    for (size_t k = 0; k < all[i].len; k++)
      marks.items[marks.len++] = &all[i].items[k];
  }
  const char *first_round = or_null(rstr(rounds[0].report, "round"));
  char *intro =
      base == NULL
          ? rcy_fmt("The section did not exist at the release's base: it was "
                    "added in %s. Every change of the release is marked, each "
                    "naming the change items of the round marks it overlaps.",
                    first_round)
          : rcy_fmt("The section as it stood at the release's base (the start "
                    "of %s), every change of the release marked, each naming "
                    "the change items of the round marks it overlaps.",
                    first_round);
  char *older = clean(base == NULL ? "" : base, ids);
  char *newer = clean(newest, ids);
  char *diff = trim_right_owned(marked_diff(older, newer, &marks));
  t = rcy_fmt("\n## <!--[THROUGH-RELEASE]--> Through the Release\n\n%s\n\n%s\n",
              intro, diff);
  som_buf_puts(&b, t);
  free(t);
  free(intro);
  free(older);
  free(newer);
  free(diff);
  if (removed) {
    SomStrList items;
    round_items(last_round, &items);
    char *its = items.len == 0 ? som_strdup("") : rcy_fmt(" (%s)", "");
    if (items.len > 0) {
      free(its);
      char *j = som_strlist_join(&items, ", ");
      its = rcy_fmt(" (%s)", j);
      free(j);
    }
    t = rcy_fmt("\nRemoved in %s%s%s.\n",
                or_null(rstr(last_round->report, "round")), its,
                round_unattributed(last_round) > 0 ? ", unattributed" : "");
    som_buf_puts(&b, t);
    free(t);
    free(its);
    som_strlist_free(&items);
  }
  SomStrList conflicts;
  som_strlist_init(&conflicts);
  for (size_t i = 0; i < rounds_len; i++) {
    SomStrList blocks;
    const char *now = rounds[i].section->now;
    spec_conflict_blocks_of(now == NULL ? "" : now, &blocks);
    for (size_t k = 0; k < blocks.len; k++) {
      if (!rcy_add(&conflicts, blocks.items[k]))
        continue;
      t = rcy_fmt("\nConflict recorded in %s:\n\n%s\n",
                  or_null(rstr(rounds[i].report, "round")), blocks.items[k]);
      som_buf_puts(&b, t);
      free(t);
    }
    som_strlist_free(&blocks);
  }
  som_strlist_free(&conflicts);

  som_buf_puts(&b, "\n## <!--[ROUNDS]--> Round by Round\n");
  for (size_t k = 0; k < rounds_len; k++) {
    const SpecSectionRound *r = &rounds[k];
    const SpecChangeReportSection *s = r->section;
    SomStrList items;
    round_items(r, &items);
    t = rcy_fmt("\n### <!--[ROUND-%zu]--> %s\n\nReport: %s\n", k + 1,
                or_null(rstr(r->report, "round")), r->report->name);
    som_buf_puts(&b, t);
    free(t);
    const char *step = rstr(r->report, "step");
    if (step != NULL) {
      som_buf_puts(&b, "Step: ");
      som_buf_puts(&b, step);
      som_buf_putc(&b, '\n');
    }
    char *its =
        items.len == 0 ? som_strdup("-") : som_strlist_join(&items, ", ");
    t = rcy_fmt("FromCommit: %s\nToCommit: %s\nPath: %s\nChangeItems: %s\n"
                "Unattributed: %zu\nChanges: ",
                or_null(rstr(r->report, "fromCommit")),
                or_null(rstr(r->report, "toCommit")), s->path, its,
                round_unattributed(r));
    som_buf_puts(&b, t);
    free(t);
    free(its);
    som_strlist_free(&items);
    for (size_t i = 0; i < r->changes_len; i++) {
      if (i > 0)
        som_buf_puts(&b, "; ");
      describe(&b, r->changes[i]);
    }
    som_buf_puts(&b, "\n\n");
    if (s->start == NULL)
      som_buf_puts(&b, "Added in this round.\n\n");
    if (s->now != NULL) {
      char *d = trim_right_owned(display(s->now));
      som_buf_puts(&b, d);
      som_buf_putc(&b, '\n');
      free(d);
    } else {
      char *d = trim_right_owned(display(s->start == NULL ? "" : s->start));
      som_buf_puts(&b, "Removed in this round; it stood:\n\n");
      som_buf_puts(&b, d);
      som_buf_putc(&b, '\n');
      free(d);
    }
  }
  for (size_t i = 0; i < rounds_len; i++)
    spec_release_change_marks_free(&all[i]);
  free(all);
  free(marks.items);
  return som_buf_take(&b);
}

int spec_section_history(const SpecChangeReport *const *reports,
                         size_t reports_len, const char *section,
                         const char *chain, const char *document,
                         SpecSectionHistory *out,
                         SpecSectionHistoryRefusal *refusal) {
  memset(out, 0, sizeof *out);
  spec_section_history_refusal_init(refusal);
  for (size_t i = 0; i < reports_len; i++) {
    const char *kind = rstr(reports[i], "kind");
    if (kind == NULL || strcmp(kind, "round") != 0) {
      refusal->code = SPEC_SECTION_HISTORY_REFUSAL_NOT_ROUND;
      refusal->message = rcy_fmt("%s is a %s report, not a round report",
                                 reports[i]->name, or_null(kind));
      refusal->concerns = som_strdup(reports[i]->name);
      return 0;
    }
  }
  for (size_t i = 1; i < reports_len; i++) {
    const SpecChangeReport *r = reports[i], *f = reports[0];
    if (!rcy_eq(rstr(r, "product"), rstr(f, "product")) ||
        !rcy_eq(rstr(r, "version"), rstr(f, "version"))) {
      refusal->code = SPEC_SECTION_HISTORY_REFUSAL_MIXED_RELEASES;
      refusal->message = rcy_fmt(
          "%s is of %s %s, %s of %s %s: a history covers one release", r->name,
          or_null(rstr(r, "product")), or_null(rstr(r, "version")), f->name,
          or_null(rstr(f, "product")), or_null(rstr(f, "version")));
      refusal->concerns = som_strdup(r->name);
      return 0;
    }
  }
  out->section = som_strdup(section);
  out->reports = reports;
  out->reports_len = reports_len;
  SomStrList chains;
  som_strlist_init(&chains);
  if (chain != NULL)
    som_strlist_push_copy(&chains, chain);
  SpecSectionRound *found = calloc(reports_len + 1, sizeof *found);
  size_t found_len = 0;
  for (size_t ri = reports_len; ri-- > 0;) {
    const SpecChangeReport *r = reports[ri];
    const SomJson *changes = spec_change_report_changes(r);
    for (size_t si = 0; si < r->sections_len; si++) {
      const SpecChangeReportSection *s = &r->sections[si];
      if (document != NULL && strcmp(s->document, document) != 0)
        continue;
      int hit = chains.len == 0 ? strcmp(s->path, section) == 0
                                : som_strlist_contains(&chains, s->chain);
      if (!hit)
        continue;
      rcy_add(&chains, s->chain);
      SpecSectionRound *round = &found[found_len++];
      round->report = r;
      round->section = s;
      round->changes =
          calloc(som_json_array_len(changes) + 1, sizeof(SomJson *));
      for (size_t k = 0; k < som_json_array_len(changes); k++) {
        const SomJson *c = som_json_array_at(changes, k);
        if (json_str_is(som_json_get(c, "document"), s->document) &&
            json_str_is(som_json_get(c, "section"), s->path))
          round->changes[round->changes_len++] = c;
      }
      for (size_t k = 0; k < round->changes_len; k++) {
        const SomJson *c = round->changes[k];
        if (!json_str_is(som_json_get(c, "what"), "itemId"))
          continue;
        SomStrList segs;
        som_strlist_init(&segs);
        /* split on " > " */
        const char *p = s->chain;
        for (;;) {
          const char *q = strstr(p, " > ");
          if (q == NULL) {
            som_strlist_push_copy(&segs, p);
            break;
          }
          som_strlist_push(&segs, som_strdup_n(p, (size_t)(q - p)));
          p = q + 3;
        }
        const SomJson *nv = som_json_get(c, "new");
        const SomJson *ov = som_json_get(c, "old");
        if (json_str_is(nv, segs.items[segs.len - 1]) && ov != NULL &&
            ov->type == SOM_JSON_STR) {
          free(segs.items[segs.len - 1]);
          segs.items[segs.len - 1] = som_strdup(ov->as.str);
          char *joined = som_strlist_join(&segs, " > ");
          rcy_add(&chains, joined);
          free(joined);
        }
        som_strlist_free(&segs);
      }
      break;
    }
  }
  /* found holds the rounds newest first: reverse them. */
  for (size_t i = 0; i < found_len / 2; i++) {
    SpecSectionRound tmp = found[i];
    found[i] = found[found_len - 1 - i];
    found[found_len - 1 - i] = tmp;
  }
  out->rounds = found;
  out->rounds_len = found_len;
  if (found_len == 0) {
    out->document = rcy_dup(document);
    out->chain = rcy_dup(chain);
    som_strlist_free(&chains);
    return 1;
  }
  const SpecChangeReportSection *last = found[found_len - 1].section;
  out->document = som_strdup(last->document);
  out->chain = som_strdup(last->chain);
  SomStrList ids;
  som_strlist_init(&ids);
  for (size_t i = 0; i < chains.len; i++) {
    const char *c = chains.items[i];
    const char *l = c;
    for (const char *q = strstr(c, " > "); q != NULL; q = strstr(q + 1, " > "))
      l = q + 3;
    rcy_add(&ids, l);
  }
  out->markdown =
      history_text(section, last, reports, reports_len, found, found_len, &ids);
  som_strlist_free(&ids);
  som_strlist_free(&chains);
  return 1;
}
