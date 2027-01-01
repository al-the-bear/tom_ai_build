/* spec_document_markdown — implementation. See spec_document_markdown.h; a
 * faithful 1:1 port of the Go `spec_document_markdown.go` (the DocSpecs
 * markdown codec). The Go regexps are reproduced as hand-rolled scanners so the
 * runtime stays zero-dependency C11.
 *
 * Every `List<T>` field maps to a two-level md hierarchy: a `<!--[FOO-LST]-->`
 * container heading (SOM §11.2/§11.5) at the owner's child level, holding the
 * numbered item headings one level deeper, with item-element children one level
 * deeper again. The container carries no body of its own; item identity is
 * purely positional. */
#include "spec_document_markdown.h"
#include "spec_embedded_api.h"
#include "spec_document_markdown_internal.h"

#include <ctype.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

#include "docspecs_validator.h"
#include "spec_meta_bridge.h"
#include "spec_model.h"
#include "spec_paths.h"
#include "spec_section_id.h"
#include "spec_markdown_table.h"
#include "spec_value_markdown.h"

/* ---- small helpers ------------------------------------------------------- */

static void set_err(char **err, char *owned) {
  if (err != NULL) {
    *err = owned;
  } else {
    free(owned);
  }
}

/* Concatenates three strings into a freshly-owned buffer (a small stand-in for
 * Go's `a + b + c`). */
static char *vcat3(const char *a, const char *b, const char *c) {
  SomBuf sb;
  som_buf_init(&sb);
  som_buf_puts(&sb, a);
  som_buf_puts(&sb, b);
  som_buf_puts(&sb, c);
  return som_buf_take(&sb);
}

/* Builds the unterminated-fence error message for a content path, matching the
 * Go text byte-for-byte. */
static char *vcat_path_fence_err(const char *path) {
  return vcat3("content at \"", path,
               "\" contains an unterminated fenced code block; it cannot be "
               "represented in the DocSpecs markdown format");
}

static int is_upper(char c) { return c >= 'A' && c <= 'Z'; }
static int is_lower(char c) { return c >= 'a' && c <= 'z'; }
static int is_digit(char c) { return c >= '0' && c <= '9'; }
static int is_alpha(char c) { return is_upper(c) || is_lower(c); }
static char to_lower_c(char c) {
  return is_upper(c) ? (char)(c - 'A' + 'a') : c;
}
static char to_upper_c(char c) {
  return is_lower(c) ? (char)(c - 'a' + 'A') : c;
}

/* Go's unicode.IsSpace for the ASCII bytes the regexps `\s` matches. */
static int is_ws(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' ||
         c == '\f';
}

static char *lower_dup(const char *s) {
  size_t n = strlen(s);
  char *out = (char *)malloc(n + 1);
  for (size_t i = 0; i < n; i++) {
    out[i] = to_lower_c(s[i]);
  }
  out[n] = '\0';
  return out;
}

static char *itoa_dup(long long v) { return som_format_i64(v); }

/* strings.TrimSpace on ASCII whitespace. Owned. */
static char *trim_space(const char *s) {
  size_t n = strlen(s);
  size_t start = 0;
  while (start < n && is_ws(s[start])) {
    start++;
  }
  while (n > start && is_ws(s[n - 1])) {
    n--;
  }
  return som_strdup_n(s + start, n - start);
}

/* ---- string list of owned lines ----------------------------------------- */

typedef struct {
  char **items;
  size_t len;
  size_t cap;
} LineVec;

static void lv_init(LineVec *v) {
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}
static void lv_push(LineVec *v, char *owned) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 8;
    v->items = (char **)realloc(v->items, v->cap * sizeof(char *));
  }
  v->items[v->len++] = owned;
}
static void lv_free(LineVec *v) {
  for (size_t i = 0; i < v->len; i++) {
    free(v->items[i]);
  }
  free(v->items);
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}

/* strings.Split(text, "\n") into owned line copies. */
static void split_lines(const char *text, LineVec *out) {
  lv_init(out);
  const char *start = text;
  for (const char *p = text;; p++) {
    if (*p == '\n' || *p == '\0') {
      lv_push(out, som_strdup_n(start, (size_t)(p - start)));
      if (*p == '\0') {
        break;
      }
      start = p + 1;
    }
  }
}

/* ======================================================================== */
/* Regex-equivalent scanners                                                 */
/* ======================================================================== */

/* mdTrailingWSRE = `\s+$` — strip trailing ASCII whitespace. Owned. */
static char *strip_trailing_ws(const char *s) {
  size_t n = strlen(s);
  while (n > 0 && is_ws(s[n - 1])) {
    n--;
  }
  return som_strdup_n(s, n);
}

/* mdDocspecCommentRE = `^<!--\s*docspec:.*-->\s*$`. */
static int is_docspec_comment(const char *s) {
  const char *p = s;
  if (strncmp(p, "<!--", 4) != 0) {
    return 0;
  }
  p += 4;
  while (is_ws(*p)) {
    p++;
  }
  if (strncmp(p, "docspec:", 8) != 0) {
    return 0;
  }
  /* `.*-->` with `.` not matching newline; a single line has no newline. Find
   * the last "-->" then require only trailing whitespace after it. */
  const char *last = NULL;
  for (const char *q = p; *q != '\0'; q++) {
    if (q[0] == '-' && q[1] == '-' && q[2] == '>') {
      last = q;
    }
  }
  if (last == NULL) {
    return 0;
  }
  const char *tail = last + 3;
  while (*tail != '\0') {
    if (!is_ws(*tail)) {
      return 0;
    }
    tail++;
  }
  return 1;
}

/* mdHeadingLineRE = `^(#+)\s+(.*)$`. On match writes the hash count to `*level`
 * and an owned rest (group 2) to `*rest`, returns 1. */
static int match_heading_line(const char *s, int *level, char **rest) {
  size_t hashes = 0;
  while (s[hashes] == '#') {
    hashes++;
  }
  if (hashes == 0) {
    return 0;
  }
  const char *p = s + hashes;
  /* `\s+` — at least one whitespace. */
  if (!is_ws(*p)) {
    return 0;
  }
  size_t ws = 0;
  while (is_ws(p[ws])) {
    ws++;
  }
  *level = (int)hashes;
  *rest = som_strdup(p + ws);
  return 1;
}

/* mdHeadlineCommentRE = `^<!--\[([^\]]+)\]([^>]*)-->\s*(.*)$`. On match writes
 * owned group 1 (id) to `*id`, owned group 2 (the raw key=value region between
 * the id bracket and the closing `-->`, "" when absent — codespecs_mapping.md
 * §9.2 `codeSpec`) to `*region`, and owned TrimSpace'd group 3 (the heading
 * title, "" when absent — YRD3) to `*title`, returns 1. `s` should already be
 * TrimSpace'd. `region` / `title` may each be NULL when the caller does not
 * need it.
 *
 * The middle group is `[^>]*` — safe because the region's only values are
 * quoted code locations / identifiers, never a raw `>`; so the closing `-->`
 * is the first `>` at or after the id bracket. */
static int match_headline_comment(const char *s, char **id, char **region,
                                  char **title) {
  if (strncmp(s, "<!--[", 5) != 0) {
    return 0;
  }
  const char *p = s + 5;
  const char *close = strchr(p, ']');
  if (close == NULL || close == p) {
    return 0; /* [^\]]+ requires at least one char */
  }
  /* The middle `([^>]*)` region: from just past `]` up to the first `>` (the
   * `>` of `-->`); the region contains no `>`. Require the `>` to be preceded
   * by `--` (i.e. a real `-->` terminator). */
  const char *region_start = close + 1;
  const char *gt = strchr(region_start, '>');
  if (gt == NULL || gt < region_start + 2 || gt[-1] != '-' || gt[-2] != '-') {
    return 0;
  }
  *id = som_strdup_n(p, (size_t)(close - p));
  /* The region excludes the trailing `--` that belongs to `-->`. */
  const char *region_end = gt - 2;
  if (region != NULL) {
    *region = som_strdup_n(region_start, (size_t)(region_end - region_start));
  }
  if (title != NULL) {
    const char *t = gt + 1;
    while (is_ws(*t)) {
      t++;
    }
    /* TrimSpace the remainder (leading ws consumed above). */
    size_t len = strlen(t);
    while (len > 0 && is_ws(t[len - 1])) {
      len--;
    }
    *title = som_strdup_n(t, len);
  }
  return 1;
}

/* The value of `key` in a heading-comment key=value region, read as the
 * pattern `key(?:"([^"]*)"|'([^']*)'|([^,\s>]+))` reads it: a double-quoted,
 * single-quoted or bare value, trimmed. A quote that is never closed is no
 * quoted value, so the bare form reads it; an occurrence whose value matches
 * none of the three forms is passed over and the search goes on, as a regular
 * expression's first match would. With `at_boundary` the key must start the
 * region or follow whitespace. Returns an owned value, or an owned "" when no
 * occurrence matches. */
static char *md_key_value_of(const char *region, const char *key,
                             bool at_boundary) {
  size_t key_len = strlen(key);
  for (const char *p = strstr(region, key); p != NULL; p = strstr(p + 1, key)) {
    if (at_boundary && p != region && !is_ws(p[-1])) {
      continue;
    }
    const char *v = p + key_len;
    const char *start = NULL;
    const char *end = NULL;
    if (*v == '"' && strchr(v + 1, '"') != NULL) {
      start = v + 1;
      end = strchr(start, '"');
    } else if (*v == '\'' && strchr(v + 1, '\'') != NULL) {
      start = v + 1;
      end = strchr(start, '\'');
    } else {
      /* bare: [^,\s>]+ (at least one character) */
      start = v;
      end = v;
      while (*end != '\0' && *end != ',' && !is_ws(*end) && *end != '>') {
        end++;
      }
      if (end == start) {
        continue;
      }
    }
    while (start < end && is_ws(*start)) {
      start++;
    }
    size_t len = (size_t)(end - start);
    while (len > 0 && is_ws(start[len - 1])) {
      len--;
    }
    return som_strdup_n(start, len);
  }
  return som_strdup("");
}

/* mdCodeSpecRE = `codeSpec=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))` — the
 * `codeSpec` value of a heading-comment key=value region
 * (codespecs_mapping.md §9.2), mirroring the tom_doc_scanner key=value
 * grammar. */
char *spec_markdown_code_spec_of(const char *region) {
  return md_key_value_of(region, "codeSpec=", false);
}

/* mdUnitsRE = `(?:^|\s)units=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))` — the
 * `units` value of a heading-comment key=value region (SOM §11.2). The key
 * must start the region or follow whitespace, so a `units=` inside a quoted
 * codeSpec value is not read as the key. */
char *spec_markdown_units_of(const char *region) {
  return md_key_value_of(region, "units=", true);
}

char *spec_markdown_changes_of(const char *region) {
  return md_key_value_of(region, "changes=", true);
}

/* mdFenceOpenRE = "^ {0,3}(`{3,}|~{3,})" — writes the run char and length. */
static int match_fence_open(const char *s, char *ch, size_t *run) {
  size_t i = 0;
  while (i < 3 && s[i] == ' ') {
    i++;
  }
  char c = s[i];
  if (c != '`' && c != '~') {
    return 0;
  }
  size_t n = 0;
  while (s[i + n] == c) {
    n++;
  }
  if (n < 3) {
    return 0;
  }
  *ch = c;
  *run = n;
  return 1;
}

/* mdEscapableRE = `^\\*#` — optional run of backslashes then `#` at col 0. */
static int match_escapable(const char *s) {
  size_t i = 0;
  while (s[i] == '\\') {
    i++;
  }
  return s[i] == '#';
}

/* mdEscapedHeadingRE = `^\\+#` — one-or-more backslashes then `#`. */
static int match_escaped_heading(const char *s) {
  if (s[0] != '\\') {
    return 0;
  }
  size_t i = 0;
  while (s[i] == '\\') {
    i++;
  }
  return s[i] == '#';
}

/* ---- the reading view's lines (SOM §11.1, §11.2) ------------------------- */

static char *replace_all(const char *s, const char *from, const char *to);

int spec_markdown_is_readable_comment(const char *line) {
  if (strncmp(line, "<!--", 4) != 0)
    return 0;
  const char *p = line + 4;
  while (is_ws(*p))
    p++;
  if (strncmp(p, "readable:", 9) != 0)
    return 0;
  size_t n = strlen(line);
  return n >= 7 && (size_t)(p + 9 - line) <= n - 3 &&
         strcmp(line + n - 3, "-->") == 0;
}

int spec_markdown_is_lint_comment(const char *line) {
  if (strncmp(line, "<!--", 4) != 0)
    return 0;
  const char *p = line + 4;
  while (is_ws(*p))
    p++;
  if (strncmp(p, "markdownlint-", 13) != 0)
    return 0;
  size_t n = strlen(line);
  return n >= 7 && (size_t)(p + 13 - line) <= n - 3 &&
         strcmp(line + n - 3, "-->") == 0;
}

int spec_markdown_heading_div(const char *line, int *level, char **inner) {
  static const char open[] = "<div class=\"heading";
  if (strncmp(line, open, sizeof(open) - 1) != 0)
    return 0;
  const char *p = line + sizeof(open) - 1;
  if (!(*p >= '0' && *p <= '9'))
    return 0;
  long n = 0;
  while (*p >= '0' && *p <= '9') {
    if (n < 100000)
      n = n * 10 + (*p - '0');
    p++;
  }
  if (*p != '"')
    return 0;
  p++;
  while (*p != '\0' && *p != '>')
    p++; /* `[^>]*` */
  if (*p != '>')
    return 0;
  p++;
  size_t len = strlen(p);
  if (len < 6 || strcmp(p + len - 6, "</div>") != 0)
    return 0;
  if (n < 7)
    return 0;
  if (level != NULL)
    *level = (int)n;
  if (inner != NULL) {
    /* `&lt;`, `&gt;`, then `&amp;` decoded. */
    char *raw = som_strdup_n(p, len - 6);
    char *a = replace_all(raw, "&lt;", "<");
    char *b = replace_all(a, "&gt;", ">");
    *inner = replace_all(b, "&amp;", "&");
    free(raw);
    free(a);
    free(b);
  }
  return 1;
}

int spec_markdown_escapable_div(const char *line) {
  size_t k = 0;
  while (line[k] == '\\')
    k++;
  char *rest = strip_trailing_ws(line + k);
  int out = spec_markdown_heading_div(rest, NULL, NULL);
  free(rest);
  return out;
}

char *spec_markdown_heading_div_indent(int depth) {
  int quarter = (depth - 6) * 3;
  int whole = quarter / 4;
  static const char *const frac[4] = {"", ".25", ".5", ".75"};
  SomBuf b;
  som_buf_init(&b);
  som_buf_puti(&b, (long long)whole);
  som_buf_puts(&b, frac[quarter % 4]);
  return som_buf_take(&b);
}

/* mdLabelShapedRE = `^ *[A-Za-z][A-Za-z0-9_]*:`. */
static int match_label_shaped(const char *s) {
  size_t i = 0;
  while (s[i] == ' ') {
    i++;
  }
  if (!is_alpha(s[i])) {
    return 0;
  }
  i++;
  while (is_alpha(s[i]) || is_digit(s[i]) || s[i] == '_') {
    i++;
  }
  return s[i] == ':';
}

/* mdContinuationLabelRE = `^ +[A-Za-z][A-Za-z0-9_]*:` — needs 1+ leading
 * space. */
static int match_continuation_label(const char *s) {
  if (s[0] != ' ') {
    return 0;
  }
  return match_label_shaped(s);
}

/* mdFieldLabelRE = `^([A-Za-z][A-Za-z0-9_]*): ?(.*)$`. On match writes owned
 * group 1 (label) to `*label` and owned group 2 (value) to `*value`. */
static int match_field_label(const char *s, char **label, char **value) {
  if (!is_alpha(s[0])) {
    return 0;
  }
  size_t i = 1;
  while (is_alpha(s[i]) || is_digit(s[i]) || s[i] == '_') {
    i++;
  }
  if (s[i] != ':') {
    return 0;
  }
  size_t name_end = i;
  i++; /* past ':' */
  if (s[i] == ' ') {
    i++; /* optional single space */
  }
  *label = som_strdup_n(s, name_end);
  *value = som_strdup(s + i);
  return 1;
}

/* mdLeadingNLRE `^\n+`→`` and mdTrailingNLRE `\n+$`→``, matching
 * prepareValue. Blank lines inside the value are kept (SOM §11.3). Owned. */
static char *strip_outer_newlines(const char *value) {
  size_t n = strlen(value);
  size_t start = 0;
  while (start < n && value[start] == '\n') {
    start++;
  }
  while (n > start && value[n - 1] == '\n') {
    n--;
  }
  return som_strdup_n(value + start, n - start);
}

/* mdLeadingBlankLnRE `^([ \t]*\n)+` and mdTrailingBlankLnRE `(\n[ \t]*)+$`:
 * strip leading/trailing blank lines from `joined`. Owned. */
static char *strip_blank_lines(const char *joined) {
  size_t n = strlen(joined);
  size_t start = 0;
  /* leading: repeat of ([ \t]*\n). */
  for (;;) {
    size_t j = start;
    while (joined[j] == ' ' || joined[j] == '\t') {
      j++;
    }
    if (joined[j] == '\n') {
      start = j + 1;
    } else {
      break;
    }
  }
  /* trailing: repeat of (\n[ \t]*), anchored at end. Find the smallest `end`
   * such that joined[end..n) consists of one-or-more `\n[ \t]*` groups. Scan
   * backwards. */
  size_t end = n;
  for (;;) {
    size_t j = end;
    while (j > start && (joined[j - 1] == ' ' || joined[j - 1] == '\t')) {
      j--;
    }
    if (j > start && joined[j - 1] == '\n') {
      end = j - 1;
    } else {
      break;
    }
  }
  if (end < start) {
    end = start;
  }
  return som_strdup_n(joined + start, end - start);
}

/* ======================================================================== */
/* Fence tracker (public API)                                                */
/* ======================================================================== */

void spec_markdown_fence_init(SpecMarkdownFenceTracker *t) {
  t->ch = 0;
  t->size = 0;
}

int spec_markdown_fence_in_fence(const SpecMarkdownFenceTracker *t) {
  return t->ch != 0;
}

void spec_markdown_fence_feed(SpecMarkdownFenceTracker *t, const char *line) {
  char ch;
  size_t run;
  if (!match_fence_open(line, &ch, &run)) {
    return;
  }
  if (t->ch == 0) {
    t->ch = ch;
    t->size = run;
    return;
  }
  char *trimmed = trim_space(line);
  size_t tn = strlen(trimmed);
  int all_same = tn > 0;
  for (size_t i = 0; i < tn; i++) {
    if (trimmed[i] != t->ch) {
      all_same = 0;
      break;
    }
  }
  if (ch == t->ch && run >= t->size && all_same) {
    t->ch = 0;
    t->size = 0;
  }
  free(trimmed);
}

/* ======================================================================== */
/* Naming helpers (SOM §11.2 / §11.5) */
/* ======================================================================== */

char *spec_markdown_title_case(const char *name) {
  /* Split at each upper-case boundary (buf != "" then upper starts a word),
   * then upper-case each word's first char. */
  SomBuf out;
  som_buf_init(&out);
  size_t i = 0;
  int first_word = 1;
  while (name[i] != '\0') {
    /* start of a word: emit first char upper-cased */
    size_t start = i;
    /* the first char of the word */
    i++;
    /* consume until the next upper-case boundary (an upper char with a
     * non-empty buffer) */
    while (name[i] != '\0' && !is_upper(name[i])) {
      i++;
    }
    if (!first_word) {
      som_buf_putc(&out, ' ');
    }
    first_word = 0;
    som_buf_putc(&out, to_upper_c(name[start]));
    som_buf_putn(&out, name + start + 1, i - start - 1);
  }
  return som_buf_take(&out);
}

/* The DocSpecs schema id of a `@Document` name (SOM §11.1): every run of
 * characters other than letters and digits becomes one dash, and dashes at
 * either end go, the generator's rule for the shipped schema folders
 * (`Architecture & Technology Specification` →
 * `architecture-technology-specification`). */
char *spec_markdown_kebab_case(const char *title) {
  SomBuf o;
  som_buf_init(&o);
  int dash_pending = 0;
  for (size_t k = 0; title[k] != '\0'; k++) {
    char c = to_lower_c(title[k]);
    if (is_lower(c) || is_digit(c)) {
      if (dash_pending && o.len > 0) {
        som_buf_putc(&o, '-');
      }
      dash_pending = 0;
      som_buf_putc(&o, c);
    } else {
      dash_pending = 1;
    }
  }
  return som_buf_take(&o);
}

char *spec_markdown_item_title_stem(const char *element_class_name) {
  size_t n = strlen(element_class_name);
  const char *stem = element_class_name;
  char *tmp = NULL;
  if (n > 5 && strcmp(element_class_name + n - 5, "Entry") == 0) {
    tmp = som_strdup_n(element_class_name, n - 5);
    stem = tmp;
  }
  char *out = spec_markdown_title_case(stem);
  free(tmp);
  return out;
}

char *spec_markdown_form_label(const char *field_name) {
  if (field_name[0] == '\0') {
    return som_strdup("");
  }
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, to_upper_c(field_name[0]));
  som_buf_puts(&b, field_name + 1);
  return som_buf_take(&b);
}

/* ======================================================================== */
/* Codec object                                                              */
/* ======================================================================== */

/* The codec of the export or parse in progress (the innermost), or NULL. */
static MdCodec *g_md_active = NULL;

/* Whether the value at `path` is an embedded member (SOM §11.3 rule 7) of the
 * model the codec in progress reads; cached per path. */
static int md_is_embedded_path(const char *path) {
  MdCodec *c = g_md_active;
  if (c == NULL)
    return 0;
  const char *known = som_map_get(&c->embedded_paths, path);
  if (known != NULL)
    return known[0] == '1';
  SpecEmbeddedContent def;
  int is = spec_embedded_content_at(c->model, path, &def);
  if (is)
    spec_embedded_content_free(&def);
  som_map_set(&c->embedded_paths, path, is ? "1" : "0");
  return is;
}

static void codec_init(MdCodec *c, const SpecModel *model,
                       const SpecDocument *document) {
  c->model = model;
  c->document = document;
  c->trees = NULL;
  c->trees_len = 0;
  c->trees_cap = 0;
  c->heading_paths = NULL;
  c->heading_divs = 0;
  c->readable_header = NULL;
  c->current_root = NULL;
  c->current_tree = NULL;
  som_strlist_init(&c->content_paths);
  som_strlist_init(&c->form_paths);
  som_strlist_init(&c->list_paths);
  som_strlist_init(&c->units_paths);
  som_strlist_init(&c->changes_paths);
  som_strlist_init(&c->headline_paths);
  c->reach = NULL;
  c->reach_len = 0;
  c->reach_cap = 0;
  c->file_stem = NULL;
  c->document_files = NULL;
  c->link_targets = NULL;
  c->linked_markers = 1;
  c->generated_parts = 1;
  c->nav = NULL;
  c->gen = NULL;
  c->sync_loaded = 0;
  c->sync_ok = 0;
  memset(&c->sync_set, 0, sizeof(c->sync_set));
  c->empty_document = NULL;
  som_map_init(&c->embedded_paths);
  c->previous_active = g_md_active;
  g_md_active = c;
}

static void codec_free(MdCodec *c) {
  for (size_t i = 0; i < c->trees_len; i++) {
    free(c->trees[i].root_type);
    som_meta_tree_free(c->trees[i].tree);
  }
  free(c->trees);
  som_strlist_free(&c->content_paths);
  som_strlist_free(&c->form_paths);
  som_strlist_free(&c->list_paths);
  som_strlist_free(&c->units_paths);
  som_strlist_free(&c->changes_paths);
  som_strlist_free(&c->headline_paths);
  som_map_free(&c->embedded_paths);
  g_md_active = (MdCodec *)c->previous_active;
  for (size_t i = 0; i < c->reach_len; i++) {
    free(c->reach[i].root_type);
    som_map_free(&c->reach[i].names);
  }
  free(c->reach);
  spec_mdi_gen_free(c->gen);
  spec_mdi_nav_free(c->nav);
  if (c->sync_ok)
    spec_document_set_free(&c->sync_set);
  if (c->empty_document != NULL) {
    spec_document_free(c->empty_document);
    free(c->empty_document);
  }
}

/* Returns the cached / newly-built tree for `root_type`, or NULL writing
 * `*err`. */
static SomMetaTree *codec_tree_for(MdCodec *c, const char *root_type,
                                   char **err) {
  for (size_t i = 0; i < c->trees_len; i++) {
    if (strcmp(c->trees[i].root_type, root_type) == 0) {
      return c->trees[i].tree;
    }
  }
  SomMetaTree *tree = som_build_meta_tree(c->model, root_type, err);
  if (tree == NULL) {
    return NULL;
  }
  if (c->trees_len == c->trees_cap) {
    c->trees_cap = c->trees_cap ? c->trees_cap * 2 : 4;
    c->trees = (TreeEntry *)realloc(c->trees, c->trees_cap * sizeof(TreeEntry));
  }
  c->trees[c->trees_len].root_type = som_strdup(root_type);
  c->trees[c->trees_len].tree = tree;
  c->trees_len++;
  return tree;
}

/* ---- transparency + heading id ------------------------------------------ */

/* headingIdOf: field-level id, else target-class id for section/complex, else
 * the segment. Owned result. */
static char *heading_id_of(MdCodec *c, const SomMetaNode *node) {
  (void)c;
  if (node->section_id[0] != '\0') {
    return som_strdup(node->section_id);
  }
  if (strcmp(node->kind, SOM_META_KIND_SECTION) == 0 ||
      strcmp(node->kind, SOM_META_KIND_COMPLEX) == 0) {
    /* The class id is the node's class_section_id, as the YAML key uses —
     * never class_named(node->class_name): a wrapper section (TextSection,
     * ...) carries its OWNER's class name, and that lookup returned the
     * owner's id. */
    if (node->class_section_id != NULL && node->class_section_id[0] != '\0') {
      return som_strdup(node->class_section_id);
    }
  }
  return som_strdup(som_meta_node_segment(node));
}

static int is_transparent_section(MdCodec *c, const SomMetaNode *n) {
  if (strcmp(n->kind, SOM_META_KIND_SECTION) != 0 &&
      strcmp(n->kind, SOM_META_KIND_COMPLEX) != 0) {
    return 0;
  }
  if (n->section_id[0] != '\0') {
    return 0;
  }
  /* class_section_id, not class_named(n->class_name): see heading_id_of. A
   * wrapper section (TextSection, ...) has neither id, so it is transparent
   * (SOM §11.6). */
  (void)c;
  return n->class_section_id == NULL || n->class_section_id[0] == '\0';
}

static int is_transparent_value(const SomMetaNode *n) {
  return n->section_id[0] == '\0' &&
         (strcmp(n->kind, SOM_META_KIND_CONTENT) == 0 ||
          strcmp(n->kind, SOM_META_KIND_SCALAR) == 0 ||
          strcmp(n->kind, SOM_META_KIND_ENUM_VALUE) == 0 ||
          strcmp(n->kind, SOM_META_KIND_FORM) == 0);
}

static int is_value_leaf(const char *kind) {
  return strcmp(kind, SOM_META_KIND_CONTENT) == 0 ||
         strcmp(kind, SOM_META_KIND_SCALAR) == 0 ||
         strcmp(kind, SOM_META_KIND_ENUM_VALUE) == 0;
}

static void nrv_init(NodeRelVec *v) {
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}
static void nrv_push(NodeRelVec *v, const SomMetaNode *node, char *rel) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 4;
    v->items = (NodeRel *)realloc(v->items, v->cap * sizeof(NodeRel));
  }
  v->items[v->len].node = node;
  v->items[v->len].rel = rel;
  v->len++;
}
static void nrv_free(NodeRelVec *v) {
  for (size_t i = 0; i < v->len; i++) {
    free(v->items[i].rel);
  }
  free(v->items);
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}

/* bodySlots collect helper. */
static void body_slots_collect(MdCodec *c, const SomMetaNode *n,
                               const char *prefix, NodeRelVec *out) {
  for (size_t i = 0; i < n->children_len; i++) {
    const SomMetaNode *child = n->children[i];
    if (child->recursive) {
      continue;
    }
    const char *seg = som_meta_node_segment(child);
    char *rel =
        prefix[0] != '\0' ? spec_path_join(prefix, seg) : som_strdup(seg);
    if (is_transparent_value(child)) {
      nrv_push(out, child, rel);
    } else if (is_transparent_section(c, child)) {
      char *rel2 = som_strdup(rel);
      nrv_push(out, child, rel);
      body_slots_collect(c, child, rel2, out);
      free(rel2);
    } else {
      free(rel);
    }
  }
}

static void body_slots(MdCodec *c, const SomMetaNode *node, NodeRelVec *out) {
  nrv_init(out);
  body_slots_collect(c, node, "", out);
}

/* effectiveChildren collect helper. */
static void effective_children_collect(MdCodec *c, const SomMetaNode *n,
                                       const char *prefix, NodeRelVec *out) {
  for (size_t i = 0; i < n->children_len; i++) {
    const SomMetaNode *child = n->children[i];
    if (child->recursive) {
      continue;
    }
    const char *seg = som_meta_node_segment(child);
    char *rel =
        prefix[0] != '\0' ? spec_path_join(prefix, seg) : som_strdup(seg);
    if (is_transparent_value(child)) {
      free(rel);
      continue;
    }
    if (is_transparent_section(c, child)) {
      effective_children_collect(c, child, rel, out);
      free(rel);
    } else {
      nrv_push(out, child, rel);
    }
  }
}

static void effective_children(MdCodec *c, const SomMetaNode *node,
                               NodeRelVec *out) {
  nrv_init(out);
  effective_children_collect(c, node, "", out);
}

/* ======================================================================== */
/* Export                                                                    */
/* ======================================================================== */

/* The effective DEFAULT title of `node` (YRD4): the `@Headline` default when
   authored, else the name derivation. The stored headline (checked by callers
   first) always wins over this. Owned result. */
static char *md_title_of(const SomMetaNode *node) {
  if (node->headline[0] != '\0') {
    return som_strdup(node->headline);
  }
  const char *name =
      node->member_name[0] != '\0' ? node->member_name : node->class_name;
  return spec_markdown_title_case(name);
}

/* The effective default item-title stem of list `node` (YRD4): the element
   class's `@Headline` default when authored, else the SOM §11.5 derivation
   (element class name with `Entry` dropped; member name for scalar lists).
   Owned result. */
static char *md_item_stem_of(const SomMetaNode *node) {
  const SomMetaNode *element = node->element_node;
  if (element != NULL) {
    if (element->headline[0] != '\0') {
      return som_strdup(element->headline);
    }
    return spec_markdown_item_title_stem(element->class_name);
  }
  const char *member = node->member_name[0] != '\0'
                           ? node->member_name
                           : som_meta_node_segment(node);
  return spec_markdown_title_case(member);
}

/* headingTitle: resolves the heading title for a node at `path` — the
 * document's STORED headline when present, else the derived title (YRD3).
 * Owned result. */
static char *heading_title(MdCodec *c, const char *path,
                           const SomMetaNode *node) {
  const char *h = spec_document_headline(c->document, path);
  if (h != NULL && h[0] != '\0') {
    return som_strdup(h);
  }
  return md_title_of(node);
}

static char *md_anchor_of(MdCodec *c, const char *path);

/* Emits `#{depth} <!--[id]{ codeSpec="…"}{ units="…"}--> <a id="ANCHOR"></a>
 * title`, recording `path` (the document path the heading renders) when the
 * codec keeps a heading map. When `code_spec` is non-NULL and non-empty it is
 * written as a ` codeSpec="…"` key inside the headline comment
 * (codespecs_mapping.md §9.2); byte-identical to before when empty/NULL. A
 * non-empty `units` follows as a second key, ` units="…"` (SOM §11.2). */
/* The `linked` marker follows the heading (SOM §11.11), then a generated table
 * opening its section (SOM §11.12). `section_table`: the heading's children
 * are written as a section table. */
static void md_write_heading(MdCodec *c, SomBuf *b, int depth, const char *id,
                             const char *title, const char *path,
                             const char *code_spec, const char *units,
                             int section_table) {
  if (c->heading_paths != NULL) {
    som_strlist_push_copy(c->heading_paths, path);
  }
  int div = c->heading_divs && depth > 6;
  if (div) {
    /* A styled-div heading (SOM §11.2, DocSpecs *Styled-div headings*): one
     * line, the title HTML-escaped, the indent growing with the depth. */
    char *indent = spec_markdown_heading_div_indent(depth);
    som_buf_puts(b, "<div class=\"heading");
    som_buf_puti(b, (long long)depth);
    som_buf_puts(b, "\" style=\"margin:1em 0 0.5em;padding-left:");
    som_buf_puts(b, indent);
    som_buf_puts(b, "em;font-weight:bold\"><!--[");
    free(indent);
  } else {
    for (int i = 0; i < depth; i++) {
      som_buf_putc(b, '#');
    }
    som_buf_puts(b, " <!--[");
  }
  som_buf_puts(b, id);
  som_buf_putc(b, ']');
  if (code_spec != NULL && code_spec[0] != '\0') {
    som_buf_puts(b, " codeSpec=\"");
    som_buf_puts(b, code_spec);
    som_buf_putc(b, '"');
  }
  if (units != NULL && units[0] != '\0') {
    som_buf_puts(b, " units=\"");
    som_buf_puts(b, units);
    som_buf_putc(b, '"');
  }
  /* SOM §11.2: the heading change ids follow codeSpec and units. */
  const char *changes = c->document != NULL
                            ? spec_document_changes_text(c->document, path)
                            : NULL;
  if (changes != NULL) {
    som_buf_puts(b, " changes=\"");
    som_buf_puts(b, changes);
    som_buf_putc(b, '"');
  }
  som_buf_puts(b, "--> ");
  /* Reading view (DI-3): the section id as an HTML anchor after the id
   * comment and its keys, qualified below a list item or a `@SameAs` copy
   * (SOM §11.2), so `#<ID>` links jump in every viewer. */
  if (c->current_tree != NULL) {
    char *anchor = md_anchor_of(c, path);
    som_buf_puts(b, "<a id=\"");
    som_buf_puts(b, anchor);
    som_buf_puts(b, "\"></a> ");
    free(anchor);
  }
  /* A heading is one line: a stored headline's line breaks travel as `<br>`. */
  for (const char *q = title; *q != '\0'; q++) {
    if (*q == '\n') {
      som_buf_puts(b, "<br>");
    } else if (div && *q == '&') {
      som_buf_puts(b, "&amp;");
    } else if (div && *q == '<') {
      som_buf_puts(b, "&lt;");
    } else if (div && *q == '>') {
      som_buf_puts(b, "&gt;");
    } else {
      som_buf_putc(b, *q);
    }
  }
  if (div)
    som_buf_puts(b, "</div>");
  som_buf_putc(b, '\n');
  som_buf_putc(b, '\n');
  if (c->nav != NULL && c->linked_markers) {
    SomStrList entries;
    spec_mdi_nav_entries(c->nav, c, path, section_table, &entries);
    if (entries.len > 0) {
      char *joined = som_strlist_join(&entries, "; ");
      som_buf_putc(b, '[');
      som_buf_puts(b, joined);
      som_buf_puts(b, "]{.linked}\n\n");
      free(joined);
    } else if (spec_mdi_nav_markable(c->nav, c, path)) {
      som_buf_puts(b, SPEC_MDI_LINKED_PLACEHOLDER "\n\n");
    }
    som_strlist_free(&entries);
  }
  if (c->gen != NULL && spec_mdi_is_generated_place(c->nav, c, path)) {
    const char *block = spec_mdi_gen_block(c->gen, c, path);
    som_buf_puts(b, block != NULL ? block : SPEC_MDI_DERIVED_PLACEHOLDER);
    som_buf_puts(b, "\n\n");
  }
}

/* Whether a generated part stands at or beneath `path` of the current export,
 * which writes its heading even without a value. */
static int md_forced(MdCodec *c, const char *path) {
  return c->gen != NULL && spec_mdi_gen_forces(c->gen, c, path);
}

/* prepareValue: trim leading/trailing blank lines, escape heading-like lines
 * outside fences.
 * Returns 1 writing owned `*out`; on an unterminated fence returns 0 writing
 * `*err`. */
/* `^
 * *\|\s*(?:Section\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$`
 * (any case):
 * a value line shaped like a layout table header (SOM §11.4), which the
 * emitter escapes with one space and the parser unescapes. Defined with the
 * parser's layout matchers below. */
static int match_layout_header_shaped(const char *line);

static int prepare_value(const char *given, const char *path, char **out,
                         char **err) {
  /* An embedded member's YAML is the one fenced `yaml` block of its section
   * (SOM §11.3 rule 7), passed through verbatim. */
  char *fenced =
      md_is_embedded_path(path) ? spec_embedded_yaml_fence(given) : NULL;
  const char *value = fenced != NULL ? fenced : given;
  char *trimmed = strip_outer_newlines(value);
  free(fenced);
  LineVec lines;
  split_lines(trimmed, &lines);
  free(trimmed);
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < lines.len; i++) {
    const char *line = lines.items[i];
    if (i > 0) {
      som_buf_putc(&b, '\n');
    }
    if (spec_markdown_fence_in_fence(&fence)) {
      som_buf_puts(&b, line);
    } else if (match_escapable(line) || spec_markdown_escapable_div(line)) {
      som_buf_putc(&b, '\\');
      som_buf_puts(&b, line);
    } else if (match_layout_header_shaped(line)) {
      /* DI-2 (SOM §11.4): a value line is never a layout table. */
      som_buf_putc(&b, ' ');
      som_buf_puts(&b, line);
    } else {
      som_buf_puts(&b, line);
    }
    spec_markdown_fence_feed(&fence, line);
  }
  int in_fence = spec_markdown_fence_in_fence(&fence);
  lv_free(&lines);
  char *joined = som_buf_take(&b);
  if (in_fence) {
    free(joined);
    set_err(err, vcat_path_fence_err(path));
    return 0;
  }
  *out = joined;
  return 1;
}

/* isInlineCode: whether a code field's `value` is written as an inline code
 * span (SOM §11.4 rule 8): it is non-empty and on one line. A multi-line value
 * keeps the prose rendering — a code span cannot cross a line break without
 * markdown joining the lines. */
static int is_inline_code(const char *value) {
  return value[0] != '\0' && strchr(value, '\n') == NULL;
}

/* encodeCodeSpan: `value` as a CommonMark inline code span — delimited by one
 * backtick more than the longest backtick run inside it, and padded with one
 * space on each side when it begins or ends with a backtick or a space (the
 * padding CommonMark strips again, so the span's content is exactly `value`).
 * Returns an owned string. */
static char *encode_code_span(const char *value) {
  size_t longest = 0;
  size_t run = 0;
  for (const char *q = value; *q != '\0'; q++) {
    if (*q == '`') {
      run++;
      if (run > longest) {
        longest = run;
      }
    } else {
      run = 0;
    }
  }
  size_t n = strlen(value);
  int pad = n > 0 && (value[0] == '`' || value[0] == ' ' ||
                      value[n - 1] == '`' || value[n - 1] == ' ');
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i <= longest; i++) {
    som_buf_putc(&b, '`');
  }
  if (pad) {
    som_buf_putc(&b, ' ');
  }
  som_buf_puts(&b, value);
  if (pad) {
    som_buf_putc(&b, ' ');
  }
  for (size_t i = 0; i <= longest; i++) {
    som_buf_putc(&b, '`');
  }
  return som_buf_take(&b);
}

/* ---- reading view: the emitter's tables (SOM §11.4, §11.5) --------------- */

static void qualify_anchor(const char *scope, const char *section,
                           const char *id, int container, int item, int copy,
                           char **anchor, char **new_scope);
static int is_copy_node(const MdCodec *c, const SomMetaNode *n);
static char *replace_all(const char *s, const char *from, const char *to);
static char *first_undeclared_form_field(MdCodec *c, const SomMetaNode *node,
                                         const char *path);

/* `^\s*([-*+]\s|\d+[.)]\s|>|```|~~~|:::)`: a one-line value Markdown reads as
 * a block (a list item, a quote, a fence, a fenced div). */
static int md_block_start(const char *s) {
  size_t i = 0;
  while (is_ws(s[i]))
    i++;
  char c = s[i];
  if ((c == '-' || c == '*' || c == '+') && is_ws(s[i + 1]) &&
      s[i + 1] != '\0') {
    return 1;
  }
  if (is_digit(c)) {
    size_t k = i;
    while (is_digit(s[k]))
      k++;
    if ((s[k] == '.' || s[k] == ')') && s[k + 1] != '\0' && is_ws(s[k + 1])) {
      return 1;
    }
  }
  if (c == '>')
    return 1;
  return strncmp(s + i, "```", 3) == 0 || strncmp(s + i, "~~~", 3) == 0 ||
         strncmp(s + i, ":::", 3) == 0;
}

/* `^(?:\||#{1,6}(?:\s|$)|=+$|(?:[-*_]\s*){3,}$|<)`: a line that is a block of
 * its own, or would make the line above one. */
static int md_wrapped_line_block(const char *s) {
  if (s[0] == '|' || s[0] == '<')
    return 1;
  size_t h = 0;
  while (s[h] == '#')
    h++;
  if (h >= 1 && h <= 6 && (s[h] == '\0' || is_ws(s[h])))
    return 1;
  if (s[0] == '=') {
    size_t k = 0;
    while (s[k] == '=')
      k++;
    if (s[k] == '\0')
      return 1;
  }
  size_t marks = 0, k = 0;
  while (s[k] == '-' || s[k] == '*' || s[k] == '_') {
    marks++;
    k++;
    while (s[k] != '\0' && is_ws(s[k]))
      k++;
  }
  return marks >= 3 && s[k] == '\0';
}

/* `value` on one line when it is one paragraph wrapped over several lines
 * (no blank line, no block line, no hard break, no line starting or ending
 * with whitespace): its soft breaks become spaces (SOM §11.4). NULL for any
 * other value, a one-line value among them. Owned. */
static char *md_wrapped_paragraph_joined(const char *value) {
  if (strchr(value, '\n') == NULL)
    return NULL;
  LineVec lines;
  split_lines(value, &lines);
  int ok = 1;
  for (size_t i = 0; i < lines.len && ok; i++) {
    const char *l = lines.items[i];
    size_t n = strlen(l);
    if (n == 0 || is_ws(l[0]) || is_ws(l[n - 1]) || l[n - 1] == '\\' ||
        md_block_start(l) || md_wrapped_line_block(l)) {
      ok = 0;
    }
  }
  char *out = NULL;
  if (ok) {
    SomBuf b;
    som_buf_init(&b);
    for (size_t i = 0; i < lines.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ' ');
      som_buf_puts(&b, lines.items[i]);
    }
    out = som_buf_take(&b);
  }
  lv_free(&lines);
  return out;
}

/* Whether `value` of form field `f` is written as a table row: not when the
 * field is `multiParagraph`, nor when the value holds a line break other than
 * the soft breaks of one wrapped paragraph (a `code` value keeps every line
 * break), is a block of Markdown, holds `\|` or holds `<!--`. */
static int md_is_cell_value(const SomFormFieldMeta *f, const char *value) {
  if (f->multi_paragraph)
    return 0;
  if (strstr(value, "\\|") != NULL || strstr(value, "<!--") != NULL)
    return 0;
  if (strchr(value, '\n') != NULL) {
    if (f->code)
      return 0;
    char *joined = md_wrapped_paragraph_joined(value);
    if (joined == NULL)
      return 0;
    free(joined);
  }
  return !md_block_start(value);
}

/* `s` with every `|` written `\|`. Owned. */
static char *md_escape_pipes(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *q = s; *q != '\0'; q++) {
    if (*q == '|')
      som_buf_putc(&b, '\\');
    som_buf_putc(&b, *q);
  }
  return som_buf_take(&b);
}

/* The table cell for `value`: a wrapped paragraph on one line, a `code` value
 * as its inline code span, a `url` value that is one URL as its autolink,
 * every `|` written `\|`. Owned. */
static char *md_cell_text(const SomFormFieldMeta *f, const char *value) {
  char *joined = md_wrapped_paragraph_joined(value);
  const char *v = joined != NULL ? joined : value;
  char *text = f->code && is_inline_code(v) ? encode_code_span(v)
               : f->url                     ? spec_url_autolink(v)
                                            : som_strdup(v);
  char *out = md_escape_pipes(text);
  free(text);
  free(joined);
  return out;
}

/* `^[A-Z][A-Z0-9]*(-[A-Z0-9]+)*$`: a section id as a reference holds it. */
static int md_id_shape(const char *s) {
  if (!is_upper(s[0]))
    return 0;
  size_t i = 1;
  for (;;) {
    while (is_upper(s[i]) || is_digit(s[i]))
      i++;
    if (s[i] == '\0')
      return 1;
    if (s[i] != '-')
      return 0;
    i++;
    if (!(is_upper(s[i]) || is_digit(s[i])))
      return 0;
  }
}

/* The class names the meta tree of `root_type` reaches, as a set (cached). */
static void md_reach_walk(const SomMetaNode *n, SomMap *found) {
  som_map_set(found, n->class_name, "1");
  if (n->recursive)
    return;
  for (size_t i = 0; i < n->children_len; i++)
    md_reach_walk(n->children[i], found);
  if (n->element_node != NULL)
    md_reach_walk(n->element_node, found);
}

static const SomMap *md_reached_by(MdCodec *c, const char *root_type) {
  for (size_t i = 0; i < c->reach_len; i++) {
    if (strcmp(c->reach[i].root_type, root_type) == 0)
      return &c->reach[i].names;
  }
  char *err = NULL;
  SomMetaTree *tree = codec_tree_for(c, root_type, &err);
  free(err);
  if (c->reach_len == c->reach_cap) {
    c->reach_cap = c->reach_cap ? c->reach_cap * 2 : 4;
    c->reach = realloc(c->reach, c->reach_cap * sizeof(*c->reach));
  }
  MdReach *r = &c->reach[c->reach_len++];
  r->root_type = som_strdup(root_type);
  som_map_init(&r->names);
  if (tree != NULL)
    md_reach_walk(tree->root, &r->names);
  return &r->names;
}

static const char *md_class_by_section_id(const MdCodec *c, const char *sid) {
  for (size_t i = 0; i < c->model->classes_len; i++) {
    const SpecClass *cls = c->model->classes_in_order[i];
    if (strcmp(cls->section_id, sid) == 0)
      return cls->name;
  }
  return NULL;
}

/* The rendition file of `root`: `<file stem>.<root id in lower
 * case>.tomspecs.md` (without the stem when it is empty), or the name the
 * codec's document files give it (keyed by the root's section id, then its
 * type). */
static char *md_file_of_root(MdCodec *c, const SpecRoot *root) {
  const char *id = root->section_id[0] != '\0' ? root->section_id : root->type;
  if (c->document_files != NULL) {
    const char *mapped = som_map_get(c->document_files, id);
    if (mapped == NULL)
      mapped = som_map_get(c->document_files, root->type);
    if (mapped != NULL)
      return som_strdup(mapped);
  }
  char *lower = lower_dup(id);
  char *out = vcat3(lower, ".tomspecs", ".md");
  free(lower);
  if (c->file_stem != NULL && c->file_stem[0] != '\0') {
    char *stemmed = vcat3(c->file_stem, ".", out);
    free(out);
    out = stemmed;
  }
  return out;
}

/* The root a reference to `class_name` points into: the root other than the
 * current one that reaches the class, the most specific (fewest classes)
 * first; never the CodeSpecs projection. NULL when none. */
static const SpecRoot *md_root_for(MdCodec *c, const char *class_name) {
  if (class_name == NULL)
    return NULL;
  const SpecRoot *best = NULL;
  size_t best_size = 0;
  for (size_t i = 0; i < c->model->roots_len; i++) {
    const SpecRoot *r = &c->model->roots[i];
    if (c->current_root != NULL &&
        strcmp(r->type, c->current_root->type) == 0) {
      continue;
    }
    const SpecClass *cls = spec_model_class_named(c->model, r->type);
    if (cls != NULL && spec_annotations_named(&cls->annotations,
                                              "CodeSpecsProjection") != NULL) {
      continue;
    }
    const SomMap *reach = md_reached_by(c, r->type);
    if (som_map_get(reach, class_name) == NULL)
      continue;
    if (best == NULL || reach->len < best_size) {
      best = r;
      best_size = reach->len;
    }
  }
  return best;
}

/* The anchor of the heading `id` names in `root`'s rendition: `id` itself,
 * else the one qualified anchor ending in `/<id>` (SOM §11.2); NULL when the
 * codec's link targets list neither, or more than one ends in it. Without
 * link targets the id is taken as it is. Owned. */
static char *md_target_anchor(MdCodec *c, const SpecRoot *root,
                              const char *id) {
  if (c->link_targets == NULL)
    return som_strdup(id);
  const SomMap *anchors = spec_link_targets_get(
      c->link_targets,
      root->section_id[0] != '\0' ? root->section_id : root->type);
  if (anchors == NULL)
    anchors = spec_link_targets_get(c->link_targets, root->type);
  return anchors == NULL ? NULL : spec_mdi_resolve_anchor(anchors, id);
}

/* `[ID](<file>#<anchor>)` for a reference id of form field `f`,
 * `[ID](#<anchor>)` when the target lives in the document being rendered;
 * NULL when no target of `f` names a section id (`<SECTIONID>.@sectionId`).
 * The anchor is the id, or the qualified anchor of the one heading whose
 * anchor ends in it (an item below a list item, SOM §11.2); a link with no
 * such heading is written as the id alone. Owned. */
static char *md_link(MdCodec *c, const SomFormFieldMeta *f, const char *id) {
  static const char suffix[] = ".@sectionId";
  size_t sl = sizeof(suffix) - 1;
  SomStrList class_ids;
  som_strlist_init(&class_ids);
  for (size_t i = 0; i < f->refers_to_len; i++) {
    const char *t = f->refers_to[i];
    size_t n = strlen(t);
    if (n >= sl && strcmp(t + n - sl, suffix) == 0) {
      som_strlist_push(&class_ids, som_strdup_n(t, n - sl));
    }
  }
  if (class_ids.len == 0) {
    som_strlist_free(&class_ids);
    return NULL;
  }
  char *out = NULL;
  for (size_t i = 0; i < class_ids.len && out == NULL; i++) {
    const char *cn = md_class_by_section_id(c, class_ids.items[i]);
    if (cn != NULL && c->current_root != NULL &&
        som_map_get(md_reached_by(c, c->current_root->type), cn) != NULL) {
      out = spec_mdi_reference_placeholder(id, NULL);
    }
  }
  if (out == NULL) {
    const SpecRoot *target =
        md_root_for(c, md_class_by_section_id(c, class_ids.items[0]));
    char *anchor = target != NULL ? md_target_anchor(c, target, id) : NULL;
    if (target == NULL) {
      out = spec_mdi_reference_placeholder(id, NULL);
    } else if (anchor == NULL) {
      /* A link into another document is written only when the set's link
       * targets hold its anchor; else the id stays, plain. */
      out = som_strdup(id);
    } else {
      char *file = md_file_of_root(c, target);
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "[");
      som_buf_puts(&b, id);
      som_buf_puts(&b, "](");
      som_buf_puts(&b, file);
      som_buf_puts(&b, "#");
      som_buf_puts(&b, anchor);
      som_buf_puts(&b, ")");
      out = som_buf_take(&b);
      free(file);
    }
    free(anchor);
  }
  som_strlist_free(&class_ids);
  return out;
}

/* `value` as a table cell, every reference id of a `refersTo` field written
 * as a link to its section (DI-14). Owned. */
static char *md_linked_cell_text(MdCodec *c, const SomFormFieldMeta *f,
                                 const char *value) {
  if (f->refers_to_len == 0 || f->code)
    return md_cell_text(f, value);
  char *joined = md_wrapped_paragraph_joined(value);
  const char *v = joined != NULL ? joined : value;
  SomStrList ids;
  som_strlist_init(&ids);
  const char *q = v;
  for (;;) {
    const char *comma = strchr(q, ',');
    const char *e = comma != NULL ? comma : q + strlen(q);
    char *raw = som_strdup_n(q, (size_t)(e - q));
    som_strlist_push(&ids, trim_space(raw));
    free(raw);
    if (comma == NULL)
      break;
    q = comma + 1;
  }
  int all = ids.len > 0;
  for (size_t i = 0; i < ids.len && all; i++)
    all = md_id_shape(ids.items[i]);
  char *out = NULL;
  if (all) {
    SomBuf b;
    som_buf_init(&b);
    for (size_t i = 0; i < ids.len; i++) {
      char *link = md_link(c, f, ids.items[i]);
      if (link == NULL) {
        som_buf_free(&b);
        all = 0;
        break;
      }
      if (i > 0)
        som_buf_puts(&b, ", ");
      som_buf_puts(&b, link);
      free(link);
    }
    if (all)
      out = som_buf_take(&b);
  }
  if (out == NULL)
    out = md_cell_text(f, v);
  som_strlist_free(&ids);
  free(joined);
  return out;
}

/* The anchor of the heading `path` names (SOM §11.2): the section id, or its
 * qualified form below a list item or a `@SameAs` copy, from the export's
 * navigation (one anchor walk, cached). Owned. */
static char *md_anchor_of(MdCodec *c, const char *path) {
  return spec_mdi_nav_anchor_of(c->nav, c, path);
}

/* The document's paths of one kind, loaded once per export. */
static int md_has_under(const SomStrList *keys, const char *prefix,
                        const char *except) {
  size_t pl = strlen(prefix);
  for (size_t i = 0; i < keys->len; i++) {
    const char *k = keys->items[i];
    if (strncmp(k, prefix, pl) != 0 || (k[pl] != '\0' && k[pl] != '/'))
      continue;
    if (except != NULL && strcmp(k, except) == 0)
      continue;
    return 1;
  }
  return 0;
}

static int md_has_keys(MdCodec *c, const char *path) {
  const char *cs = spec_document_code_spec(c->document, path);
  const char *u = spec_document_units(c->document, path);
  return (cs != NULL && cs[0] != '\0') || (u != NULL && u[0] != '\0') ||
         spec_document_changes_text(c->document, path) != NULL;
}

/* Whether the item at `item_path` holds values only in its form at
 * `form_path`, all of them table cells: no other content, form, list or
 * units below it, no `codeSpec` / `units`, no headline other than the item's
 * own when `allow_headline`. */
static int md_is_form_only_item(MdCodec *c, const SomMetaNode *form,
                                const char *item_path, const char *form_path,
                                int allow_headline) {
  if (md_has_under(&c->content_paths, item_path, NULL))
    return 0;
  if (md_has_under(&c->list_paths, item_path, NULL))
    return 0;
  if (md_has_under(&c->units_paths, item_path, NULL))
    return 0;
  if (md_has_under(&c->changes_paths, item_path, NULL))
    return 0;
  if (md_has_under(&c->form_paths, item_path, form_path))
    return 0;
  if (md_has_under(&c->headline_paths, item_path,
                   allow_headline ? item_path : NULL)) {
    return 0;
  }
  if (md_has_keys(c, item_path) || md_has_keys(c, form_path))
    return 0;
  char *undeclared = first_undeclared_form_field(c, form, form_path);
  if (undeclared != NULL) {
    free(undeclared);
    return 0;
  }
  int any = 0;
  for (size_t i = 0; form->form != NULL && i < form->form->fields_len; i++) {
    const SomFormFieldMeta *f = &form->form->fields[i];
    const char *value =
        spec_document_form_field(c->document, form_path, f->name);
    if (value == NULL)
      continue;
    if (!md_is_cell_value(f, value))
      return 0;
    any = 1;
  }
  return any;
}

/* The item class's own form (a transparent body slot), or NULL when the class
 * carries none or more than one; writes the slot's rel (owned). */
static const SomMetaNode *md_item_form(MdCodec *c, const SomMetaNode *element,
                                       char **rel) {
  NodeRelVec slots;
  body_slots(c, element, &slots);
  const SomMetaNode *found = NULL;
  size_t count = 0;
  for (size_t i = 0; i < slots.len; i++) {
    if (strcmp(slots.items[i].node->kind, SOM_META_KIND_FORM) == 0) {
      if (++count == 1) {
        found = slots.items[i].node;
        *rel = som_strdup(slots.items[i].rel);
      }
    }
  }
  nrv_free(&slots);
  if (count != 1) {
    if (count > 1)
      free(*rel);
    *rel = NULL;
    return NULL;
  }
  return found;
}

/* `<a id="ANCHOR"></a>` + `text`. Owned. */
static char *md_anchored(MdCodec *c, const char *path, const char *text) {
  char *anchor = md_anchor_of(c, path);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "<a id=\"");
  som_buf_puts(&b, anchor);
  som_buf_puts(&b, "\"></a>");
  som_buf_puts(&b, text);
  free(anchor);
  return som_buf_take(&b);
}

/* A list whose every item holds only one reference id becomes one `refs` div
 * of links in list order (BP-11). All or nothing; returns whether written. */
static int md_write_reference_line(MdCodec *c, SomBuf *b,
                                   const SomMetaNode *node,
                                   const SomStrList *items,
                                   const char *pattern) {
  const SomMetaNode *element = node->element_node;
  if (element == NULL || element->recursive)
    return 0;
  const SomMetaNode *ref = NULL;
  char *ref_rel = NULL;
  NodeRelVec eff;
  effective_children(c, element, &eff);
  for (size_t i = 0; i < eff.len && ref == NULL; i++) {
    const SomMetaNode *child = eff.items[i].node;
    if (strcmp(child->kind, SOM_META_KIND_FORM) == 0 && child->form != NULL &&
        child->form->fields_len == 1 &&
        child->form->fields[0].refers_to_len > 0) {
      int is_ref = 0;
      for (size_t k = 0; k < child->extra_len; k++) {
        if (strcmp(child->extra[k].annotation, "Reference") == 0)
          is_ref = 1;
      }
      if (is_ref) {
        ref = child;
        ref_rel = som_strdup(eff.items[i].rel);
      }
    }
  }
  nrv_free(&eff);
  if (ref == NULL)
    return 0;
  const SomFormFieldMeta *field = &ref->form->fields[0];
  const char *member = node->member_name[0] != '\0'
                           ? node->member_name
                           : som_meta_node_segment(node);
  SomStrList links;
  som_strlist_init(&links);
  int ok = 1;
  for (size_t i = 0; i < items->len && ok; i++) {
    const char *item_path = items->items[i];
    char *ref_path = vcat3(item_path, "/", ref_rel);
    const char *stored = spec_document_item_section_id(c->document, item_path);
    char *positional = spec_effective_list_item_section_id(
        NULL, pattern[0] != '\0' ? pattern : NULL, (long long)i + 1, member);
    if (stored != NULL && strcmp(stored, positional) != 0)
      ok = 0;
    if (ok && (md_has_under(&c->content_paths, item_path, NULL) ||
               md_has_under(&c->list_paths, item_path, NULL) ||
               md_has_under(&c->units_paths, item_path, NULL) ||
               md_has_under(&c->changes_paths, item_path, NULL) ||
               md_has_under(&c->headline_paths, item_path, NULL) ||
               md_has_under(&c->form_paths, item_path, ref_path) ||
               md_has_keys(c, item_path) || md_has_keys(c, ref_path))) {
      ok = 0;
    }
    if (ok) {
      SomStrList names;
      spec_document_form_field_names(c->document, ref_path, &names);
      if (names.len != 1 || strcmp(names.items[0], field->name) != 0)
        ok = 0;
      som_strlist_free(&names);
    }
    if (ok) {
      const char *raw =
          spec_document_form_field(c->document, ref_path, field->name);
      char *id = trim_space(raw != NULL ? raw : "");
      if (!md_id_shape(id)) {
        ok = 0;
      } else {
        char *link = md_link(c, field, id);
        som_strlist_push(&links, link != NULL ? link : som_strdup(id));
      }
      free(id);
    }
    free(positional);
    free(ref_path);
  }
  if (ok) {
    som_buf_puts(b, "::: {.refs}\n");
    char *joined = som_strlist_join(&links, ", ");
    som_buf_puts(b, joined);
    free(joined);
    som_buf_puts(b, "\n:::\n\n");
  }
  som_strlist_free(&links);
  free(ref_rel);
  return ok;
}

/* A list whose every item is one form of table cells becomes a `records` div
 * with one table: `Id` (with its anchor), `Title` when any item has a stored
 * headline, one column per declared field any item populates (BP-11). All or
 * nothing; returns whether written. */
static int md_write_record_table(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                                 const SomStrList *items, const char *pattern) {
  const SomMetaNode *element = node->element_node;
  if (element == NULL || element->recursive)
    return 0;
  char *rel = NULL;
  const SomMetaNode *form = md_item_form(c, element, &rel);
  if (form == NULL)
    return 0;
  for (size_t i = 0; i < items->len; i++) {
    char *fp = vcat3(items->items[i], "/", rel);
    int only = md_is_form_only_item(c, form, items->items[i], fp, 1);
    free(fp);
    if (!only) {
      free(rel);
      return 0;
    }
  }
  size_t nf = form->form != NULL ? form->form->fields_len : 0;
  int *column = calloc(nf ? nf : 1, sizeof(int));
  int with_title = 0;
  for (size_t i = 0; i < items->len; i++) {
    char *fp = vcat3(items->items[i], "/", rel);
    for (size_t f = 0; f < nf; f++) {
      if (spec_document_form_field(c->document, fp,
                                   form->form->fields[f].name) != NULL) {
        column[f] = 1;
      }
    }
    free(fp);
    if (spec_document_headline(c->document, items->items[i]) != NULL)
      with_title = 1;
  }
  SomStrList header;
  som_strlist_init(&header);
  som_strlist_push_copy(&header, "Id");
  if (with_title)
    som_strlist_push_copy(&header, "Title");
  for (size_t f = 0; f < nf; f++) {
    if (!column[f])
      continue;
    som_strlist_push(&header,
                     spec_markdown_form_label(form->form->fields[f].name));
  }
  /* The div's fences stand apart from the table: a table touching other
   * lines is not one to a Markdown linter (MD058), and the closing fence
   * would read as a row of it. */
  som_buf_puts(b, "::: {.records}\n\n");
  spec_markdown_table_put_row(b, (const char *const *)header.items, header.len);
  som_buf_putc(b, '\n');
  SomStrList dashes;
  som_strlist_init(&dashes);
  for (size_t k = 0; k < header.len; k++)
    som_strlist_push_copy(&dashes, "---");
  spec_markdown_table_put_row(b, (const char *const *)dashes.items, dashes.len);
  som_buf_putc(b, '\n');
  som_strlist_free(&dashes);
  som_strlist_free(&header);
  const char *member = node->member_name[0] != '\0'
                           ? node->member_name
                           : som_meta_node_segment(node);
  for (size_t i = 0; i < items->len; i++) {
    const char *item_path = items->items[i];
    char *id = spec_effective_list_item_section_id(
        spec_document_item_section_id(c->document, item_path),
        pattern[0] != '\0' ? pattern : NULL, (long long)i + 1, member);
    /* A summary naming its detail element by its own id links it from the Id
     * cell (SOM §11.5, §11.11). */
    char *id_cell = NULL;
    if (c->nav != NULL) {
      const char *dash = strrchr(item_path, '-');
      char *list_path =
          dash != NULL ? som_strdup_n(item_path, (size_t)(dash - item_path))
                       : som_strdup(item_path);
      id_cell =
          spec_mdi_nav_summary_id_cell(c->nav, c, item_path, list_path, id);
      free(list_path);
    }
    if (id_cell == NULL)
      id_cell = md_anchored(c, item_path, id);
    SomStrList cells;
    som_strlist_init(&cells);
    som_strlist_push(&cells, id_cell);
    free(id);
    if (with_title) {
      const char *hl = spec_document_headline(c->document, item_path);
      char *br = replace_all(hl != NULL ? hl : "", "\n", "<br>");
      som_strlist_push(&cells, md_escape_pipes(br));
      free(br);
    }
    char *fp = vcat3(item_path, "/", rel);
    for (size_t f = 0; f < nf; f++) {
      if (!column[f])
        continue;
      const SomFormFieldMeta *fm = &form->form->fields[f];
      const char *v = spec_document_form_field(c->document, fp, fm->name);
      som_strlist_push(&cells, v == NULL ? som_strdup("")
                                         : md_linked_cell_text(c, fm, v));
    }
    free(fp);
    spec_markdown_table_put_row(b, (const char *const *)cells.items, cells.len);
    som_buf_putc(b, '\n');
    som_strlist_free(&cells);
  }
  som_buf_puts(b, "\n:::\n\n");
  free(column);
  free(rel);
  return 1;
}

/* The rows of one form for a section table (`| <cell> | Label | Value |`, the
 * section cell on the first row only). */
static void md_section_rows(MdCodec *c, SomStrList *rows,
                            const char *section_cell, const SomMetaNode *form,
                            const char *form_path) {
  int first = 1;
  for (size_t i = 0; form->form != NULL && i < form->form->fields_len; i++) {
    const SomFormFieldMeta *f = &form->form->fields[i];
    const char *value =
        spec_document_form_field(c->document, form_path, f->name);
    if (value == NULL)
      continue;
    char *label = spec_markdown_form_label(f->name);
    char *cell = md_linked_cell_text(c, f, value);
    const char *cells[3] = {first ? section_cell : "", label, cell};
    som_strlist_push(rows, spec_markdown_table_row(cells, 3));
    free(label);
    free(cell);
    first = 0;
  }
}

/* A section whose populated children are all single forms of table cells
 * with default headlines (or lists of such single-form items) becomes one
 * `| Section | TomSpecField | Value |` table after its own body; the
 * children's headings are not written. All or nothing; returns whether
 * written. */
static int md_write_section_table(MdCodec *c, SomBuf *b,
                                  const SomMetaNode *node, const char *path) {
  SomStrList rows;
  som_strlist_init(&rows);
  size_t children = 0;
  int ok = 1;
  NodeRelVec eff;
  effective_children(c, node, &eff);
  for (size_t i = 0; i < eff.len && ok; i++) {
    const SomMetaNode *child = eff.items[i].node;
    char *child_path = spec_path_join(path, eff.items[i].rel);
    if (!spec_document_has_values_under(c->document, child_path)) {
      free(child_path);
      continue;
    }
    children++;
    char *child_id = heading_id_of(c, child);
    if (strcmp(child->kind, SOM_META_KIND_FORM) == 0) {
      if (!md_is_form_only_item(c, child, child_path, child_path, 0)) {
        ok = 0;
      } else {
        char *cell = md_anchored(c, child_path, child_id);
        md_section_rows(c, &rows, cell, child, child_path);
        free(cell);
      }
    } else if (strcmp(child->kind, SOM_META_KIND_LIST) == 0) {
      const SomMetaNode *element = child->element_node;
      char *rel2 = NULL;
      const SomMetaNode *form = NULL;
      if (element == NULL || element->recursive ||
          spec_document_headline(c->document, child_path) != NULL ||
          md_has_keys(c, child_path) ||
          (form = md_item_form(c, element, &rel2)) == NULL) {
        ok = 0;
      } else {
        const SomStrList *items =
            spec_document_list_items(c->document, child_path);
        const char *pattern = child->section_id_pattern;
        if (pattern[0] == '\0')
          pattern = element->section_id_pattern;
        const char *member = child->member_name[0] != '\0'
                                 ? child->member_name
                                 : som_meta_node_segment(child);
        for (size_t k = 0; items != NULL && k < items->len && ok; k++) {
          const char *item_path = items->items[k];
          char *fp = vcat3(item_path, "/", rel2);
          if (!md_is_form_only_item(c, form, item_path, fp, 0)) {
            ok = 0;
          } else {
            char *item_id = spec_effective_list_item_section_id(
                spec_document_item_section_id(c->document, item_path),
                pattern[0] != '\0' ? pattern : NULL, (long long)k + 1, member);
            char *text = vcat3(child_id, " / ", item_id);
            char *cell = md_anchored(c, item_path, text);
            md_section_rows(c, &rows, cell, form, fp);
            free(cell);
            free(text);
            free(item_id);
          }
          free(fp);
        }
      }
      free(rel2);
    } else {
      ok = 0;
    }
    free(child_id);
    free(child_path);
  }
  nrv_free(&eff);
  if (ok && (children == 0 || rows.len == 0))
    ok = 0;
  if (ok) {
    som_buf_puts(b,
                 "| Section | TomSpecField | Value |\n| --- | --- | --- |\n");
    for (size_t i = 0; i < rows.len; i++) {
      som_buf_puts(b, rows.items[i]);
      som_buf_putc(b, '\n');
    }
    som_buf_putc(b, '\n');
  }
  som_strlist_free(&rows);
  return ok;
}

/* Forward decls. */
static int write_children(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                          const char *base_path, int depth, char **err);
static int write_section_body(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                              const char *path, char **err);

/* writeBody: prepared value + blank line, no-op when blank. */
static int write_body(MdCodec *c, SomBuf *b, const char *value,
                      const char *path, char **err) {
  (void)c;
  char *prepared = NULL;
  if (!prepare_value(value, path, &prepared, err)) {
    return 0;
  }
  if (prepared[0] == '\0') {
    free(prepared);
    return 1;
  }
  som_buf_puts(b, prepared);
  som_buf_putc(b, '\n');
  som_buf_putc(b, '\n');
  free(prepared);
  return 1;
}

/* undeclaredFormFields: the first stored field name at form `path` that `node`
 * does not declare, in sorted order (SOM §9, "Form-field order"); NULL when
 * every stored field is declared. Owned result.
 *
 * The emit walk is meta-driven — it iterates the model's declared fields — so a
 * stored field the model does not know is invisible to it and cannot be dropped
 * *loudly*. Seeing it at all needs this deliberate reverse check: store keys
 * minus meta keys, which is the check the yaml codec already has (SOM §12.8).
 * `spec_document_form_field_names` is byte-sorted, so the first hit is the
 * sorted-first one — the same field the other eight ports report. */
static char *first_undeclared_form_field(MdCodec *c, const SomMetaNode *node,
                                         const char *path) {
  SomStrList names;
  spec_document_form_field_names(c->document, path, &names);
  char *found = NULL;
  for (size_t i = 0; i < names.len && found == NULL; i++) {
    int declared = 0;
    if (node->form != NULL) {
      for (size_t fi = 0; fi < node->form->fields_len && !declared; fi++) {
        if (strcmp(node->form->fields[fi].name, names.items[i]) == 0) {
          declared = 1;
        }
      }
    }
    if (!declared) {
      found = som_strdup(names.items[i]);
    }
  }
  som_strlist_free(&names);
  return found;
}

/* checkFormDeclared: 0 (writing `*err`) when the form at `path` holds a field
 * the model does not declare (SOM §9, "Form-field order" — md refuses, matching
 * yaml).
 *
 * Emitting it is impossible: the DocSpecs markdown grammar has no spelling for
 * a field outside the model, and omitting it would lose a stored value in a
 * file that looks complete. On import a partial document is normal and the
 * codec reports-and-skips (SOM §11.7); on export the document is complete and a
 * lossy rendering is a trap, so the codec refuses instead. */
static int check_form_declared(MdCodec *c, const SomMetaNode *node,
                               const char *path, char **err) {
  char *name = first_undeclared_form_field(c, node, path);
  if (name == NULL) {
    return 1;
  }
  if (err != NULL) {
    char *head = vcat3("form at \"", path, "\" holds a field \"");
    *err = vcat3(head, name,
                 "\" unknown to the model; it cannot be represented in the "
                 "DocSpecs markdown format");
    free(head);
  }
  free(name);
  return 0;
}

/* formHasValues: whether the `@Form` node at `path` has anything to emit — its
 * preamble content (SOM §11.4 rule 7 — the DocSpecs `${text[]}` region), or any
 * populated field.
 *
 * An undeclared stored field counts too — not because it can be emitted, but so
 * the section is still *visited* and `write_form` refuses. Without it a form
 * holding nothing but undeclared fields would vanish unseen, which is the
 * silent drop this check exists to prevent. */
static int form_has_values(MdCodec *c, const SomMetaNode *node,
                           const char *path) {
  if (spec_document_content(c->document, path) != NULL) {
    return 1;
  }
  if (node->form != NULL) {
    for (size_t i = 0; i < node->form->fields_len; i++) {
      if (spec_document_form_field(c->document, path,
                                   node->form->fields[i].name) != NULL) {
        return 1;
      }
    }
  }
  char *undeclared = first_undeclared_form_field(c, node, path);
  if (undeclared == NULL) {
    return 0;
  }
  free(undeclared);
  return 1;
}

/* writeForm: a `@Form` section body (SOM §11.4): the preamble, then the
 * declared fields in model order — each run of consecutive cell values one
 * `| TomSpecField | Value |` table, each paragraph value a `Field:` group at
 * its place (table – text – table). Groups are one blank line apart. Returns
 * 0 (writing `*err`) when the form holds a field the model does not declare. */
static int write_form(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                      const char *path, char **err) {
  if (!check_form_declared(c, node, path, err)) {
    return 0;
  }
  size_t nfields = node->form != NULL ? node->form->fields_len : 0;
  SomStrList groups; /* each group's lines joined by '\n' */
  som_strlist_init(&groups);
  SomBuf table;
  som_buf_init(&table);
  int in_table = 0;
#define END_TABLE()                                                            \
  do {                                                                         \
    if (in_table) {                                                            \
      som_strlist_push(&groups, som_buf_take(&table));                         \
      som_buf_init(&table);                                                    \
      in_table = 0;                                                            \
    }                                                                          \
  } while (0)
  for (size_t fi = 0; fi < nfields; fi++) {
    const SomFormFieldMeta *f = &node->form->fields[fi];
    const char *value = spec_document_form_field(c->document, path, f->name);
    if (value == NULL) {
      continue;
    }
    char *label = spec_markdown_form_label(f->name);
    if (md_is_cell_value(f, value)) {
      if (!in_table) {
        som_buf_puts(&table, "| TomSpecField | Value |\n| --- | --- |");
        in_table = 1;
      }
      char *cell = md_linked_cell_text(c, f, value);
      som_buf_puts(&table, "\n| ");
      som_buf_puts(&table, label);
      som_buf_puts(&table, " | ");
      som_buf_puts(&table, cell);
      som_buf_puts(&table, " |");
      free(cell);
      free(label);
      continue;
    }
    END_TABLE();
    /* SOM §11.4 rule 8: a single-line code value is written as an inline code
     * span, so markdown leaves it literal (`](` is not a link). */
    char *prepared = NULL;
    char *autolinked = f->url ? spec_url_autolink(value) : NULL;
    if (f->code && is_inline_code(value)) {
      prepared = encode_code_span(value);
    } else if (!prepare_value(autolinked != NULL ? autolinked : value, path,
                              &prepared, err)) {
      free(autolinked);
      free(label);
      som_buf_free(&table);
      som_strlist_free(&groups);
      return 0;
    }
    free(autolinked);
    LineVec plines;
    split_lines(prepared, &plines);
    free(prepared);
    SomBuf g;
    som_buf_init(&g);
    som_buf_puts(&g, label);
    som_buf_puts(&g, ": ");
    som_buf_puts(&g, plines.len > 0 ? plines.items[0] : "");
    for (size_t li = 1; li < plines.len; li++) {
      /* A continuation line that could be mistaken for a field-label line
       * gains one leading space; parse strips it. */
      som_buf_putc(&g, '\n');
      if (match_label_shaped(plines.items[li]))
        som_buf_putc(&g, ' ');
      som_buf_puts(&g, plines.items[li]);
    }
    som_strlist_push(&groups, som_buf_take(&g));
    lv_free(&plines);
    free(label);
  }
  END_TABLE();
#undef END_TABLE
  som_buf_free(&table);

  const char *preamble = spec_document_content(c->document, path);
  if (preamble != NULL) {
    char *prepared = NULL;
    if (!prepare_value(preamble, path, &prepared, err)) {
      som_strlist_free(&groups);
      return 0;
    }
    if (prepared[0] != '\0') {
      /* Every preamble line gets the same label-shaped escape a continuation
       * line gets: the parser reaches a field label before it knows which text
       * is preamble, so a `Word:` line at column 0 would mis-split. */
      LineVec plines;
      split_lines(prepared, &plines);
      for (size_t li = 0; li < plines.len; li++) {
        const char *line = plines.items[li];
        if (match_label_shaped(line)) {
          som_buf_putc(b, ' ');
        }
        som_buf_puts(b, line);
        som_buf_putc(b, '\n');
      }
      lv_free(&plines);
      if (groups.len > 0) {
        som_buf_putc(b, '\n');
      }
    }
    free(prepared);
  }
  for (size_t i = 0; i < groups.len; i++) {
    if (i > 0)
      som_buf_putc(b, '\n');
    som_buf_puts(b, groups.items[i]);
    som_buf_putc(b, '\n');
  }
  som_buf_putc(b, '\n');
  som_strlist_free(&groups);
  return 1;
}

/* The body slot unmarked body text binds to on import (SOM §11.6): the first
 * non-form slot; with none, the form on the `content` member, else the first
 * form; with no slot at all the owner itself (`.`). Borrowed from `slots` (or
 * a string literal). */
static const char *default_body_rel(const NodeRelVec *slots) {
  for (size_t i = 0; i < slots->len; i++) {
    if (strcmp(slots->items[i].node->kind, SOM_META_KIND_FORM) != 0) {
      return slots->items[i].rel;
    }
  }
  for (size_t i = 0; i < slots->len; i++) {
    if (strcmp(slots->items[i].rel, "content") == 0) {
      return slots->items[i].rel;
    }
  }
  return slots->len == 0 ? "." : slots->items[0].rel;
}

/* Whether form slot `slots->items[k]` declares a field name (case-insensitive)
 * that another form slot of the region also declares. */
static int form_slot_collides(const NodeRelVec *slots, size_t k) {
  const SomMetaNode *own = slots->items[k].node;
  if (own->form == NULL) {
    return 0;
  }
  for (size_t o = 0; o < slots->len; o++) {
    const SomMetaNode *other = slots->items[o].node;
    if (strcmp(other->kind, SOM_META_KIND_FORM) != 0 || other->form == NULL ||
        strcmp(slots->items[o].rel, slots->items[k].rel) == 0) {
      continue;
    }
    for (size_t fi = 0; fi < own->form->fields_len; fi++) {
      char *a = lower_dup(own->form->fields[fi].name);
      int hit = 0;
      for (size_t gi = 0; gi < other->form->fields_len && !hit; gi++) {
        char *bl = lower_dup(other->form->fields[gi].name);
        hit = strcmp(a, bl) == 0;
        free(bl);
      }
      free(a);
      if (hit) {
        return 1;
      }
    }
  }
  return 0;
}

static void write_slot_marker(SomBuf *b, const char *rel) {
  som_buf_puts(b, "<!-- slot: ");
  som_buf_puts(b, rel);
  som_buf_puts(b, " -->\n\n");
}

/* One text unit of a body region (the owner's own content, or a content
 * slot): skipped when absent or blank; preceded by a slot marker after
 * anything already written or when `rel` is not the region's default target;
 * label-shaped lines gain one escape space when the region has a form. */
static int write_region_text(SomBuf *b, const char *rel, const char *value,
                             const char *value_path, const char *default_rel,
                             int has_forms, int *written, char **err) {
  if (value == NULL) {
    return 1;
  }
  char *prepared = NULL;
  if (!prepare_value(value, value_path, &prepared, err)) {
    return 0;
  }
  if (prepared[0] == '\0') {
    free(prepared);
    return 1;
  }
  if (*written || strcmp(rel, default_rel) != 0) {
    write_slot_marker(b, rel);
  }
  LineVec lines;
  split_lines(prepared, &lines);
  free(prepared);
  for (size_t li = 0; li < lines.len; li++) {
    if (has_forms && match_label_shaped(lines.items[li])) {
      som_buf_putc(b, ' ');
    }
    som_buf_puts(b, lines.items[li]);
    som_buf_putc(b, '\n');
  }
  lv_free(&lines);
  som_buf_putc(b, '\n');
  *written = 1;
  return 1;
}

/* writeSectionBody: the body region of a section heading — the section path's
 * own content value plus every transparent body slot (id-less content text and
 * form blocks, hoisted through transparent sections) in model order.
 *
 * A slot whose text the parser would otherwise bind elsewhere is preceded by a
 * slot marker (SOM §11.6): text after anything already written, a form
 * preamble that is not the region's default target, and a form whose labels
 * another form of the region shares. A body the parser reads correctly without
 * markers gets none. */
static int write_section_body(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                              const char *path, char **err) {
  NodeRelVec slots;
  body_slots(c, node, &slots);
  if (slots.len == 0) {
    nrv_free(&slots);
    const char *value = spec_document_content(c->document, path);
    return value == NULL || write_body(c, b, value, path, err);
  }
  int has_forms = 0;
  const char *first_form_rel = NULL;
  for (size_t i = 0; i < slots.len; i++) {
    if (strcmp(slots.items[i].node->kind, SOM_META_KIND_FORM) == 0) {
      if (first_form_rel == NULL) {
        first_form_rel = slots.items[i].rel;
      }
      has_forms = 1;
    }
  }
  const char *default_rel = default_body_rel(&slots);
  int written = 0;
  int ok = write_region_text(b, ".", spec_document_content(c->document, path),
                             path, default_rel, has_forms, &written, err);
  for (size_t i = 0; ok && i < slots.len; i++) {
    const char *rel = slots.items[i].rel;
    const SomMetaNode *sn = slots.items[i].node;
    char *slot_path = spec_path_join(path, rel);
    if (strcmp(sn->kind, SOM_META_KIND_FORM) != 0) {
      ok = write_region_text(b, rel,
                             spec_document_content(c->document, slot_path),
                             slot_path, default_rel, has_forms, &written, err);
    } else if (form_has_values(c, sn, slot_path)) {
      const char *preamble = spec_document_content(c->document, slot_path);
      int has_preamble = 0;
      if (preamble != NULL) {
        char *prepared = NULL;
        if (prepare_value(preamble, slot_path, &prepared, err)) {
          has_preamble = prepared[0] != '\0';
          free(prepared);
        } else {
          ok = 0;
        }
      }
      if (ok) {
        int needs_marker;
        if (has_preamble) {
          needs_marker = written || strcmp(rel, default_rel) != 0;
        } else {
          needs_marker = form_slot_collides(&slots, i) &&
                         (written || strcmp(first_form_rel, rel) != 0);
        }
        if (needs_marker) {
          write_slot_marker(b, rel);
        }
        ok = write_form(c, b, sn, slot_path, err);
        written = 1;
      }
    }
    free(slot_path);
  }
  nrv_free(&slots);
  return ok;
}

/* Emits list `node` as its `-LST` container heading (SOM §11.2/§11.5) at
   `depth`, wrapping the numbered item headings one level deeper. The container
   is a real section — the id the generated schema keys its container type by —
   but carries no content of its own (schema content min/max-text-length 0).
   Item identity is purely positional. */
static int write_list_items(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                            const char *list_path, int depth, char **err) {
  const SomStrList *items = spec_document_list_items(c->document, list_path);
  size_t n = items != NULL ? items->len : 0;
  if (n == 0 && !md_forced(c, list_path)) {
    return 1;
  }
  static const SomStrList no_items = {NULL, 0, 0};
  if (items == NULL)
    items = &no_items;
  /* The container heading: its id is the list's `-LST` @SectionId (else the
     member segment for a pattern-less list); its title is the member name
     (or the stored headline, YRD3). */
  {
    char *chid = heading_id_of(c, node);
    char *ctitle = heading_title(c, list_path, node);
    md_write_heading(c, b, depth, chid, ctitle, list_path,
                     spec_document_code_spec(c->document, list_path),
                     spec_document_units(c->document, list_path), 0);
    free(chid);
    free(ctitle);
  }
  /* Item heading stem. Complex lists derive it from the element class name
     (SOM §11.5, `Entry` dropped). A scalar list (shape 6) has no element class
     — its element type_name is literally `String`, which would render "String
     1", "String 2". Derive the stem from the list FIELD instead (its member
     name, Title-Cased like the container heading) so a populated scalar list
     gets meaningful per-item headings (YRC5). An element-class @Headline
     default wins over both derivations (YRD4). Owned buffer freed once below.
   */
  const SomMetaNode *element = node->element_node;
  char *stem = md_item_stem_of(node);
  const char *pattern = node->section_id_pattern;
  if (pattern[0] == '\0' && element != NULL) {
    pattern = element->section_id_pattern;
  }
  const char *member_stem = node->member_name[0] != '\0'
                                ? node->member_name
                                : som_meta_node_segment(node);
  /* Reading view (BP-11): a list of references is one `refs` line, a list of
   * single-form items one `records` table. */
  if (md_write_reference_line(c, b, node, items, pattern) ||
      md_write_record_table(c, b, node, items, pattern)) {
    free(stem);
    return 1;
  }
  for (size_t i = 0; i < n; i++) {
    const char *item_path = items->items[i];
    long long pos = (long long)i + 1;
    /* YRD3: a stored @SectionId IS the item's md heading
       id; the positional derivation is only the fallback. Shared with the
       instance-tier reference check, which must resolve `@sectionId`
       references against exactly this id. */
    const char *stored_id =
        spec_document_item_section_id(c->document, item_path);
    char *item_id = spec_effective_list_item_section_id(stored_id, pattern, pos,
                                                        member_stem);
    /* YRD3: a stored per-item headline overrides the derived "stem pos"
       title. */
    const char *item_headline = spec_document_headline(c->document, item_path);
    char *title;
    if (item_headline != NULL && item_headline[0] != '\0') {
      title = som_strdup(item_headline);
    } else {
      char *pos_str = itoa_dup(pos);
      title = vcat3(stem, " ", pos_str);
      free(pos_str);
    }
    /* Items sit one level below the container heading. */
    int section_table = 0;
    if (element != NULL && !element->recursive) {
      SomBuf scratch;
      som_buf_init(&scratch);
      section_table = md_write_section_table(c, &scratch, element, item_path);
      som_buf_free(&scratch);
    }
    md_write_heading(c, b, depth + 1, item_id, title, item_path,
                     spec_document_code_spec(c->document, item_path),
                     spec_document_units(c->document, item_path),
                     section_table);
    free(title);
    free(item_id);
    if (element == NULL) {
      const char *v = spec_document_content(c->document, item_path);
      if (!write_body(c, b, v != NULL ? v : "", item_path, err)) {
        free(stem);
        return 0;
      }
    } else {
      if (!write_section_body(c, b, element, item_path, err)) {
        free(stem);
        return 0;
      }
      if (!element->recursive &&
          !md_write_section_table(c, b, element, item_path)) {
        /* Item-element children go one level deeper again. */
        if (!write_children(c, b, element, item_path, depth + 2, err)) {
          free(stem);
          return 0;
        }
      }
    }
  }
  free(stem);
  return 1;
}

static int write_children(MdCodec *c, SomBuf *b, const SomMetaNode *node,
                          const char *base_path, int depth, char **err) {
  NodeRelVec eff;
  effective_children(c, node, &eff);
  int ok = 1;
  for (size_t i = 0; i < eff.len && ok; i++) {
    const SomMetaNode *child = eff.items[i].node;
    char *path = spec_path_join(base_path, eff.items[i].rel);
    if (!spec_document_has_values_under(c->document, path) &&
        !md_forced(c, path)) {
      free(path);
      continue;
    }
    const char *kind = child->kind;
    if (strcmp(kind, SOM_META_KIND_CONTENT) == 0 ||
        strcmp(kind, SOM_META_KIND_SCALAR) == 0 ||
        strcmp(kind, SOM_META_KIND_ENUM_VALUE) == 0) {
      const char *value = spec_document_content(c->document, path);
      if (value == NULL && md_forced(c, path))
        value = "";
      if (value == NULL) {
        free(path);
        continue;
      }
      char *hid = heading_id_of(c, child);
      char *title = heading_title(c, path, child);
      md_write_heading(c, b, depth, hid, title, path,
                       spec_document_code_spec(c->document, path),
                       spec_document_units(c->document, path), 0);
      free(hid);
      free(title);
      ok = write_body(c, b, value, path, err);
    } else if (strcmp(kind, SOM_META_KIND_FORM) == 0) {
      if (!form_has_values(c, child, path)) {
        free(path);
        continue;
      }
      char *hid = heading_id_of(c, child);
      char *title = heading_title(c, path, child);
      md_write_heading(c, b, depth, hid, title, path,
                       spec_document_code_spec(c->document, path),
                       spec_document_units(c->document, path), 0);
      free(hid);
      free(title);
      ok = write_form(c, b, child, path, err);
    } else if (strcmp(kind, SOM_META_KIND_SECTION) == 0 ||
               strcmp(kind, SOM_META_KIND_COMPLEX) == 0) {
      SomBuf scratch;
      som_buf_init(&scratch);
      int section_table = md_write_section_table(c, &scratch, child, path);
      som_buf_free(&scratch);
      char *hid = heading_id_of(c, child);
      char *title = heading_title(c, path, child);
      md_write_heading(c, b, depth, hid, title, path,
                       spec_document_code_spec(c->document, path),
                       spec_document_units(c->document, path), section_table);
      free(hid);
      free(title);
      ok = write_section_body(c, b, child, path, err);
      /* A section of single-form children is one section table. */
      if (ok && !md_write_section_table(c, b, child, path)) {
        ok = write_children(c, b, child, path, depth + 1, err);
      }
    } else if (strcmp(kind, SOM_META_KIND_LIST) == 0) {
      ok = write_list_items(c, b, child, path, depth, err);
    }
    free(path);
  }
  nrv_free(&eff);
  return ok;
}

/* `s` (consumed) with its trailing whitespace replaced by one newline: the
 * last section's blank line would make two (MD012). Owned. */
static char *md_one_final_newline(char *s) {
  size_t n = strlen(s);
  while (n > 0 && (s[n - 1] == ' ' || s[n - 1] == '\t' || s[n - 1] == '\n' ||
                   s[n - 1] == '\r' || s[n - 1] == '\v' || s[n - 1] == '\f'))
    n--;
  char *out = som_strdup_n(s, n + 1);
  out[n] = '\n';
  free(s);
  return out;
}

/* The anchor a reference `[id]` links to among the rendition's anchors
 * (`ctx`, a SomMap set); NULL for none. */
static char *md_value_anchor_of(const char *id, void *ctx) {
  return spec_mdi_resolve_anchor((const SomMap *)ctx, id);
}

static char *export_root_impl(MdCodec *c, const SpecRoot *root, char **err) {
  SomMetaTree *tree = codec_tree_for(c, root->type, err);
  if (tree == NULL) {
    return NULL;
  }
  const SomMetaNode *node = tree->root;
  c->current_root = root;
  c->current_tree = tree;
  spec_mdi_gen_free(c->gen);
  spec_mdi_nav_free(c->nav);
  c->nav = spec_mdi_nav_new(c->model, root, tree);
  c->gen = c->generated_parts ? spec_mdi_gen_new(c->nav) : NULL;
  som_strlist_free(&c->content_paths);
  som_strlist_free(&c->form_paths);
  som_strlist_free(&c->list_paths);
  som_strlist_free(&c->units_paths);
  som_strlist_free(&c->changes_paths);
  som_strlist_free(&c->headline_paths);
  spec_document_content_paths(c->document, &c->content_paths);
  spec_document_changes_paths(c->document, &c->changes_paths);
  spec_document_form_paths(c->document, &c->form_paths);
  spec_document_list_paths(c->document, &c->list_paths);
  spec_document_units_paths(c->document, &c->units_paths);
  spec_document_headline_paths(c->document, &c->headline_paths);
  SomBuf b;
  som_buf_init(&b);
  char *kebab = spec_markdown_kebab_case(root->title);
  char *version = som_model_version_string(c->model->model_version,
                                           c->model->model_version_label);
  som_buf_puts(&b, "<!-- docspec: ");
  som_buf_puts(&b, kebab);
  som_buf_putc(&b, '/');
  som_buf_puts(&b, version);
  som_buf_puts(&b, " -->\n");
  free(kebab);
  free(version);
  if (c->readable_header != NULL) {
    som_buf_puts(&b, c->readable_header);
    som_buf_putc(&b, '\n');
  }
  som_buf_puts(&b, SPEC_MARKDOWN_LINT_SCOPE_COMMENT "\n");
  const char *root_seg = som_meta_node_segment(node);
  /* YRD3: a stored headline at the root path overrides the root title; the
     root class's @Headline default (YRD4) sits between the two. */
  const char *root_headline = spec_document_headline(c->document, root_seg);
  md_write_heading(
      c, &b, 1, root_seg,
      (root_headline != NULL && root_headline[0] != '\0')
          ? root_headline
          : (node->headline[0] != '\0' ? node->headline : root->title),
      root_seg, spec_document_code_spec(c->document, root_seg),
      spec_document_units(c->document, root_seg), 0);
  int ok = write_section_body(c, &b, node, root_seg, err) &&
           write_children(c, &b, node, root_seg, 2, err);
  spec_mdi_gen_free(c->gen);
  spec_mdi_nav_free(c->nav);
  c->gen = NULL;
  c->nav = NULL;
  c->current_root = NULL;
  c->current_tree = NULL;
  if (!ok) {
    som_buf_free(&b);
    return NULL;
  }
  /* References first: the linked pass reads the paragraphs they stand in. */
  char *resolved =
      spec_mdi_resolve_linked_placeholders(spec_mdi_resolve_reference_links(
          spec_mdi_resolve_derived_placeholders(som_buf_take(&b))));
  /* A stored reference `[ID]` is written as a link to its heading (SOM §11.3,
   * *Markdown inside a value*); the parser reads it back as `[ID]`. */
  SomMap anchors;
  som_map_init(&anchors);
  spec_mdi_rendition_anchors(resolved, &anchors);
  if (anchors.len > 0) {
    char *linked =
        spec_link_value_references(resolved, md_value_anchor_of, &anchors);
    free(resolved);
    resolved = linked;
  }
  som_map_free(&anchors);
  return md_one_final_newline(resolved);
}

char *spec_markdown_export_root(const SpecModel *model,
                                const SpecDocument *document,
                                const SpecRoot *root, char **err) {
  MdCodec c;
  codec_init(&c, model, document);
  char *out = export_root_impl(&c, root, err);
  codec_free(&c);
  return out;
}

/* A heading line as `md_write_heading` writes it: `^#+ <!--\[`. Body text never
 * matches outside a fence — heading-like body lines are escaped (SOM §11.3). */
static int is_emitted_heading(const char *line, size_t len) {
  size_t i = 0;
  while (i < len && line[i] == '#')
    i++;
  if (i > 0)
    return len - i >= 6 && memcmp(line + i, " <!--[", 6) == 0;
  /* `<div class="heading[0-9]+"[^>]*><!--\[` (SOM §11.2). */
  static const char open[] = "<div class=\"heading";
  size_t k = sizeof(open) - 1;
  if (len < k || memcmp(line, open, k) != 0)
    return 0;
  size_t d = k;
  while (d < len && line[d] >= '0' && line[d] <= '9')
    d++;
  if (d == k || d >= len || line[d] != '"')
    return 0;
  d++;
  while (d < len && line[d] != '>')
    d++;
  return len - d >= 6 && memcmp(line + d, "><!--[", 6) == 0;
}

int spec_markdown_export_root_with_map(const SpecModel *model,
                                       const SpecDocument *document,
                                       const SpecRoot *root,
                                       SpecMarkdownRendition *out, char **err) {
  return spec_markdown_export_root_with_options(model, document, root, NULL,
                                                out, err);
}

int spec_markdown_export_root_with_options(
    const SpecModel *model, const SpecDocument *document, const SpecRoot *root,
    const SpecMarkdownExportOptions *options, SpecMarkdownRendition *out,
    char **err) {
  out->markdown = NULL;
  out->headings = NULL;
  out->headings_len = 0;
  SomStrList paths;
  som_strlist_init(&paths);
  MdCodec c;
  codec_init(&c, model, document);
  c.heading_paths = &paths;
  if (options != NULL) {
    c.heading_divs = options->heading_divs;
    c.readable_header = options->readable_header;
    c.file_stem = options->file_stem;
    c.document_files = options->document_files;
    c.link_targets = options->link_targets;
    c.linked_markers = !options->no_linked_markers;
    c.generated_parts = !options->no_generated_parts;
  }
  char *markdown = export_root_impl(&c, root, err);
  codec_free(&c);
  if (markdown == NULL) {
    som_strlist_free(&paths);
    return 0;
  }
  /* Pair the recorded paths, in order, with the heading lines of the finished
   * text — fenced lines are body, never a heading. */
  out->markdown = markdown;
  if (paths.len > 0) {
    out->headings = (SpecMarkdownHeadingPath *)malloc(
        paths.len * sizeof(SpecMarkdownHeadingPath));
  }
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  size_t next = 0;
  int line_no = 1;
  const char *p = markdown;
  while (*p != '\0' && next < paths.len) {
    const char *nl = strchr(p, '\n');
    size_t len = nl != NULL ? (size_t)(nl - p) : strlen(p);
    char *line = som_strdup_n(p, len);
    if (!spec_markdown_fence_in_fence(&fence) &&
        is_emitted_heading(line, len)) {
      out->headings[out->headings_len].line = line_no;
      out->headings[out->headings_len].path = paths.items[next];
      paths.items[next] = NULL; /* ownership moved into the rendition */
      out->headings_len++;
      next++;
    }
    spec_markdown_fence_feed(&fence, line);
    free(line);
    if (nl == NULL)
      break;
    p = nl + 1;
    line_no++;
  }
  som_strlist_free(&paths);
  return 1;
}

const char *spec_markdown_rendition_path_at_line(const SpecMarkdownRendition *r,
                                                 int line) {
  /* Headings are stored in ascending line order: the last one at or above
   * `line` is the section the line belongs to. */
  const char *found = NULL;
  for (size_t i = 0; i < r->headings_len; i++) {
    if (r->headings[i].line > line)
      break;
    found = r->headings[i].path;
  }
  return found;
}

void spec_markdown_rendition_free(SpecMarkdownRendition *r) {
  free(r->markdown);
  for (size_t i = 0; i < r->headings_len; i++) {
    free(r->headings[i].path);
  }
  free(r->headings);
  r->markdown = NULL;
  r->headings = NULL;
  r->headings_len = 0;
}

/* ======================================================================== */
/* Result accessors                                                          */
/* ======================================================================== */

void spec_markdown_result_free(SpecMarkdownResult *r) {
  document_json_free(&r->staged);
  for (size_t i = 0; i < r->rejections_len; i++) {
    free(r->rejections[i].reason);
    free(r->rejections[i].message);
    free(r->rejections[i].anchor);
  }
  free(r->rejections);
  r->rejections = NULL;
  r->rejections_len = 0;
  r->rejections_cap = 0;
  som_strlist_free(&r->root_prefixes);
  som_map_free(&r->kept_content);
  free(r->readable_header);
  r->readable_header = NULL;
}

int spec_markdown_result_is_clean(const SpecMarkdownResult *r) {
  return r->rejections_len == 0;
}

size_t spec_markdown_result_applied_count(const SpecMarkdownResult *r) {
  size_t n = r->staged.content.len;
  for (size_t i = 0; i < r->staged.forms_len; i++) {
    n += r->staged.forms[i].fields.len;
  }
  return n;
}

const DocumentJson *spec_markdown_result_document(const SpecMarkdownResult *r) {
  return &r->staged;
}

char *spec_markdown_rejection_display(const SpecMarkdownRejection *rej) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "line ");
  som_buf_puti(&b, (long long)rej->line);
  som_buf_puts(&b, ": ");
  som_buf_puts(&b, rej->reason);
  if (rej->anchor != NULL && rej->anchor[0] != '\0') {
    som_buf_puts(&b, " (");
    som_buf_puts(&b, rej->anchor);
    som_buf_putc(&b, ')');
  }
  som_buf_puts(&b, " \xE2\x80\x94 "); /* U+2014 em-dash */
  som_buf_puts(&b, rej->message);
  return som_buf_take(&b);
}

/* ======================================================================== */
/* Import (parse)                                                            */
/* ======================================================================== */

/* A rejected block kept for review, its holders, and its place in a frame. */
typedef struct MdKeptBlock MdKeptBlock;

typedef struct {
  MdKeptBlock **items; /* borrowed (the parser owns every block) */
  size_t len, cap;
} MdBlockList;

typedef struct {
  size_t at; /* the body index the block stands before */
  MdKeptBlock *block;
  size_t end; /* the end of the body lines it replaces (`at`: none) */
} MdKeptMark;

/* mdListState: per-list bookkeeping while parsing. */
typedef struct {
  char *list_path;  /* owned */
  SomStrList items; /* item paths, insertion order */
  SomMap ids;       /* item path → stored id */
  long long max_n;
} MdListState;

/* mdFrame: one open section. */
typedef struct {
  int level;
  const SomMetaNode *node; /* NULL for ignored / unresolvable */
  char *path;              /* owned, "" when ignored */
  size_t line;
  int ignored;
  LineVec body;
  /* Rejected blocks to keep in this frame's text (RN-11), and for an ignored
   * frame the blocks of its ignored children, kept after its own. */
  MdKeptMark *kept;
  size_t kept_len, kept_cap;
  MdBlockList deferred;
  /* The qualified-anchor scope (SOM §11.2): the ids joined by '/' a heading
   * below this one prefixes its anchor with, NULL for none; and the section
   * id a copy's anchor is qualified by. Both owned, NULL when unset. */
  char *anchor_scope;
  char *anchor_section;
  /* Whether its body opened with a generated block (SOM §11.12): the heading
   * stands for the block, so an empty value is no rejection. */
  int generated;
} MdFrame;

typedef struct {
  MdCodec *codec;
  DocumentJson staged; /* content/forms/lists */
  SpecMarkdownRejection *rejections;
  size_t rejections_len;
  size_t rejections_cap;
  SomStrList root_prefixes;

  /* live lists, in first-seen order (drives listsJson output order) */
  MdListState *lists;
  size_t lists_len;
  size_t lists_cap;

  /* frame stack */
  MdFrame *stack;
  size_t stack_len;
  size_t stack_cap;

  SpecMarkdownFenceTracker fence;
  int current_form_idx;
  /* The `units` value (SOM §11.2) of the heading being opened, borrowed from
   * `parser_open_heading` for the duration of that call; NULL otherwise. It is
   * staged wherever that heading's codeSpec is staged. */
  const char *heading_units;
  /* The `changes="…"` value (SOM §11.2) of the heading being opened, as
   * written, borrowed like `heading_units`; NULL or "" otherwise. */
  const char *heading_changes;
  /* The fields given so far per form ("<form path>\x1f<field>"), for the
   * given-twice rule (SOM §11.4). */
  SomMap given;
  /* Rejected blocks (RN-11): the source lines, every block made (owned),
   * the blocks reported and not yet placed, the text before the root
   * heading, and the result's kept content. */
  const LineVec *src;
  MdKeptBlock **all_blocks;
  size_t all_blocks_len, all_blocks_cap;
  MdBlockList pending;
  MdBlockList orphans;
  SomMap kept_content;
  /* The navigation of each root parsed, for its markable places (owned). */
  MdNav **navs;
  const SpecRoot **nav_roots;
  size_t navs_len;
} MdParser;

static void parser_push_rejection(MdParser *p, size_t line, const char *reason,
                                  const char *message, const char *anchor) {
  if (p->rejections_len == p->rejections_cap) {
    p->rejections_cap = p->rejections_cap ? p->rejections_cap * 2 : 4;
    p->rejections = (SpecMarkdownRejection *)realloc(
        p->rejections, p->rejections_cap * sizeof(SpecMarkdownRejection));
  }
  SpecMarkdownRejection *rej = &p->rejections[p->rejections_len++];
  rej->line = line;
  rej->reason = som_strdup(reason);
  rej->message = som_strdup(message);
  rej->anchor = som_strdup(anchor != NULL ? anchor : "");
}

/* byte-sorted set insert (matches the Go map-keyed RootPrefixes → sorted). */
static void root_prefix_insert(MdParser *p, const char *s) {
  size_t lo = 0, hi = p->root_prefixes.len;
  while (lo < hi) {
    size_t mid = lo + (hi - lo) / 2;
    int cmp = strcmp(p->root_prefixes.items[mid], s);
    if (cmp == 0) {
      return;
    }
    if (cmp < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  SomStrList *l = &p->root_prefixes;
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 4;
    l->items = (char **)realloc(l->items, l->cap * sizeof(char *));
  }
  memmove(&l->items[lo + 1], &l->items[lo], (l->len - lo) * sizeof(char *));
  l->items[lo] = som_strdup(s);
  l->len++;
}

static MdListState *parser_list_state(MdParser *p, const char *list_path) {
  for (size_t i = 0; i < p->lists_len; i++) {
    if (strcmp(p->lists[i].list_path, list_path) == 0) {
      return &p->lists[i];
    }
  }
  if (p->lists_len == p->lists_cap) {
    p->lists_cap = p->lists_cap ? p->lists_cap * 2 : 4;
    p->lists =
        (MdListState *)realloc(p->lists, p->lists_cap * sizeof(MdListState));
  }
  MdListState *s = &p->lists[p->lists_len++];
  s->list_path = som_strdup(list_path);
  som_strlist_init(&s->items);
  som_map_init(&s->ids);
  s->max_n = 0;
  return s;
}

/* ---- restore value (parse-side) ----------------------------------------- */

static int match_layout_header_escaped(const char *line);

static char *restore_value(char *const *body, size_t body_len) {
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < body_len; i++) {
    const char *line = body[i];
    if (i > 0) {
      som_buf_putc(&b, '\n');
    }
    if (!spec_markdown_fence_in_fence(&fence) &&
        (match_escaped_heading(line) ||
         (line[0] == '\\' && spec_markdown_escapable_div(line)))) {
      som_buf_puts(&b, line + 1);
    } else if (!spec_markdown_fence_in_fence(&fence) &&
               match_layout_header_escaped(line)) {
      som_buf_puts(&b, line + 1); /* DI-2: the emitter's one escape space. */
    } else {
      som_buf_puts(&b, line);
    }
    spec_markdown_fence_feed(&fence, line);
  }
  char *joined = som_buf_take(&b);
  char *out = strip_blank_lines(joined);
  free(joined);
  return out;
}

/* decodeCodeSpan: the inverse of the emitter's code span (SOM §11.4 rule 8).
 * A single-line `value` delimited by equal backtick runs loses them, and one
 * padding space on each side when both are present. Anything else — a value
 * written by hand without a span — is kept as written. Takes ownership of
 * `value` and returns an owned string. */
static char *decode_code_span(char *value) {
  if (strchr(value, '\n') != NULL) {
    return value;
  }
  size_t n = strlen(value);
  size_t lead = 0;
  while (lead < n && value[lead] == '`') {
    lead++;
  }
  if (lead == 0 || lead == n) {
    return value;
  }
  size_t trail = 0;
  while (trail < n - lead && value[n - 1 - trail] == '`') {
    trail++;
  }
  if (trail != lead) {
    return value;
  }
  size_t start = lead;
  size_t len = n - lead - trail;
  if (len >= 2 && value[start] == ' ' && value[start + len - 1] == ' ') {
    int all_spaces = 1;
    for (size_t i = 0; i < len; i++) {
      if (value[start + i] != ' ') {
        all_spaces = 0;
        break;
      }
    }
    if (!all_spaces) {
      start++;
      len -= 2;
    }
  }
  char *out = (char *)malloc(len + 1);
  memcpy(out, value + start, len);
  out[len] = '\0';
  free(value);
  return out;
}

/* Whether `s` is blank (whitespace only). */
static int trim_is_blank(const char *s) {
  for (const char *q = s; *q != '\0'; q++) {
    if (!is_ws(*q))
      return 0;
  }
  return 1;
}

/* ---- rejected blocks kept for review (SOM §11.7, DocSpecs RN-11) --------- */

/* A rejected block an import that accepts rejections keeps: the source lines
 * it held and what its `rejected` div records for a resolution. The parser
 * owns every block (`all_blocks`); frames, the hold and keepers borrow them. */
struct MdKeptBlock {
  char *reason; /* owned copy of the rejection's */
  size_t line;
  char *message; /* owned */
  LineVec lines; /* the source lines of the block, as written */
  char *field;   /* the field given twice, or the field a near miss names */
  char *section; /* the child section a near-miss section-table cell names */
  char *kept;    /* for a field given twice: the form holding the kept value */
};

static MdKeptBlock *kept_block_new(MdParser *p, size_t line, const char *reason,
                                   const char *message) {
  MdKeptBlock *b = calloc(1, sizeof(MdKeptBlock));
  b->reason = som_strdup(reason);
  b->line = line;
  b->message = som_strdup(message);
  lv_init(&b->lines);
  if (p->all_blocks_len == p->all_blocks_cap) {
    p->all_blocks_cap = p->all_blocks_cap ? p->all_blocks_cap * 2 : 8;
    p->all_blocks =
        realloc(p->all_blocks, p->all_blocks_cap * sizeof(MdKeptBlock *));
  }
  p->all_blocks[p->all_blocks_len++] = b;
  return b;
}

static void kept_block_free(MdKeptBlock *b) {
  free(b->reason);
  free(b->message);
  lv_free(&b->lines);
  free(b->field);
  free(b->section);
  free(b->kept);
  free(b);
}

static void kept_block_set_lines(MdKeptBlock *b, char *const *lines,
                                 size_t from, size_t to) {
  lv_free(&b->lines);
  lv_init(&b->lines);
  for (size_t k = from; k < to; k++)
    lv_push(&b->lines, som_strdup(lines[k]));
}

static void block_list_push(MdBlockList *l, MdKeptBlock *b) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 4;
    l->items = realloc(l->items, l->cap * sizeof(MdKeptBlock *));
  }
  l->items[l->len++] = b;
}

static void frame_keep(MdFrame *f, size_t at, MdKeptBlock *b, size_t end) {
  if (f->kept_len == f->kept_cap) {
    f->kept_cap = f->kept_cap ? f->kept_cap * 2 : 4;
    f->kept = realloc(f->kept, f->kept_cap * sizeof(MdKeptMark));
  }
  f->kept[f->kept_len].at = at;
  f->kept[f->kept_len].block = b;
  f->kept[f->kept_len].end = end;
  f->kept_len++;
}

/* Reports a rejection and holds its block (RN-11): `lines[from, to)` are the
 * source lines it held (NULL: the rejection's own source line). */
static MdKeptBlock *parser_reject(MdParser *p, size_t line, const char *reason,
                                  const char *message, const char *anchor,
                                  char *const *lines, size_t from, size_t to) {
  parser_push_rejection(p, line, reason, message, anchor);
  MdKeptBlock *b = kept_block_new(p, line, reason, message);
  if (lines != NULL) {
    kept_block_set_lines(b, lines, from, to);
  } else if (p->src != NULL && line >= 1 && line <= p->src->len) {
    lv_push(&b->lines, som_strdup(p->src->items[line - 1]));
  }
  block_list_push(&p->pending, b);
  return b;
}

/* The held blocks in source order (stable), the hold emptied: written to
 * `out` (init by the callee; free its array). */
static void parser_take_pending(MdParser *p, MdBlockList *out) {
  *out = p->pending;
  p->pending.items = NULL;
  p->pending.len = 0;
  p->pending.cap = 0;
  /* insertion sort: stable by line */
  for (size_t i = 1; i < out->len; i++) {
    MdKeptBlock *b = out->items[i];
    size_t j = i;
    while (j > 0 && out->items[j - 1]->line > b->line) {
      out->items[j] = out->items[j - 1];
      j--;
    }
    out->items[j] = b;
  }
}

/* Places the held blocks before `frame`'s body index `at`; with `replace_end`
 * they take the place of the body lines up to it. */
static void parser_mark_pending(MdParser *p, MdFrame *frame, size_t at,
                                size_t replace_end) {
  MdBlockList taken;
  parser_take_pending(p, &taken);
  for (size_t i = 0; i < taken.len; i++) {
    frame_keep(frame, at, taken.items[i], replace_end);
  }
  free(taken.items);
}

/* Whether `a` becomes `b` by at most one insertion, deletion or substitution.
 */
static int one_edit(const char *a, const char *b) {
  size_t la = strlen(a), lb = strlen(b);
  if ((la > lb ? la - lb : lb - la) > 1)
    return 0;
  size_t i = 0, j = 0;
  int edits = 0;
  while (i < la && j < lb) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++edits > 1)
      return 0;
    if (la > lb) {
      i++;
    } else if (lb > la) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return edits + (int)(la - i) + (int)(lb - j) <= 1;
}

/* `s` lower-cased without whitespace, `_` and `-`. Owned. */
static char *near_norm(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *q = s; *q != '\0'; q++) {
    if (is_ws(*q) || *q == '_' || *q == '-')
      continue;
    som_buf_putc(&b, to_lower_c(*q));
  }
  return som_buf_take(&b);
}

/* The declared name one edit (or only case and separators) away from
 * `label`, when exactly one is (what a *Rename to* choice offers, RN-11).
 * Owned, or NULL. */
static char *near_miss(const char *label, const char *const *names,
                       size_t names_len) {
  char *nl = near_norm(label);
  char *ll = lower_dup(label);
  const char *hit = NULL;
  int count = 0;
  for (size_t i = 0; i < names_len; i++) {
    const char *n = names[i];
    if (strcmp(n, label) == 0)
      continue;
    int dup = 0;
    for (size_t k = 0; k < i; k++) {
      if (strcmp(names[k], n) == 0)
        dup = 1;
    }
    if (dup)
      continue;
    char *nn = near_norm(n);
    char *nlow = lower_dup(n);
    int match = strcmp(nn, nl) == 0 || one_edit(nlow, ll);
    free(nn);
    free(nlow);
    if (match) {
      hit = n;
      count++;
    }
  }
  free(nl);
  free(ll);
  return count == 1 ? som_strdup(hit) : NULL;
}

/* `^ {0,3}:{3,}`: the length of the colon run, 0 when none. */
static size_t kd_colons(const char *s) {
  size_t i = 0;
  while (i < 3 && s[i] == ' ')
    i++;
  size_t n = 0;
  while (s[i + n] == ':')
    n++;
  return n >= 3 ? n : 0;
}

/* `^ {0,3}:{3,}[ \t]*$`. */
static int kd_div_close(const char *s) {
  size_t i = 0;
  while (i < 3 && s[i] == ' ')
    i++;
  size_t n = 0;
  while (s[i] == ':') {
    i++;
    n++;
  }
  if (n < 3)
    return 0;
  while (s[i] == ' ' || s[i] == '\t')
    i++;
  return s[i] == '\0';
}

/* `^ {0,3}:{3,}[ \t]*(?:\{.*\}|[A-Za-z][A-Za-z0-9_-]*)[ \t]*$`. */
static int kd_div_open(const char *s) {
  size_t i = 0;
  while (i < 3 && s[i] == ' ')
    i++;
  size_t n = 0;
  while (s[i] == ':') {
    i++;
    n++;
  }
  if (n < 3)
    return 0;
  while (s[i] == ' ' || s[i] == '\t')
    i++;
  size_t len = strlen(s);
  size_t e = len;
  while (e > i && (s[e - 1] == ' ' || s[e - 1] == '\t'))
    e--;
  if (s[i] == '{') {
    if (e < i + 2 || s[e - 1] != '}')
      return 0;
    for (size_t k = i + 1; k < e - 1; k++) {
      if (s[k] == '\r')
        return 0;
    }
    return 1;
  }
  if (!is_alpha(s[i]))
    return 0;
  size_t k = i + 1;
  while (k < e &&
         (is_alpha(s[k]) || is_digit(s[k]) || s[k] == '_' || s[k] == '-')) {
    k++;
  }
  return k == e;
}

/* `s` with `"` written `'`. Owned. */
static char *single_quoted(const char *s) {
  char *out = som_strdup(s);
  for (char *q = out; *q != '\0'; q++) {
    if (*q == '"')
      *q = '\'';
  }
  return out;
}

/* The block as a `rejected` div: `reason`, `line`, then `field` / `section` /
 * `kept` where they apply, then `label` (the report's message, its double
 * quotes written as single ones). A fence the block does not close, or
 * closes without opening, is written escaped (`\:::`, RN-9); the div's
 * fences are longer than any fence inside it (RN-7). */
static void kept_block_div(const MdKeptBlock *b, LineVec *out) {
  lv_init(out);
  size_t s = 0, e = b->lines.len;
  while (s < e && trim_is_blank(b->lines.items[s]))
    s++;
  while (e > s && trim_is_blank(b->lines.items[e - 1]))
    e--;
  size_t n = e - s;
  char **inner = calloc(n ? n : 1, sizeof(char *));
  for (size_t k = 0; k < n; k++)
    inner[k] = som_strdup(b->lines.items[s + k]);
  unsigned char *unpaired = calloc(n ? n : 1, 1);
  size_t *open = calloc(n ? n : 1, sizeof(size_t));
  size_t open_len = 0;
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  for (size_t k = 0; k < n; k++) {
    if (!spec_markdown_fence_in_fence(&fence)) {
      if (kd_div_close(inner[k])) {
        if (open_len == 0) {
          unpaired[k] = 1;
        } else {
          open_len--;
        }
      } else if (kd_div_open(inner[k])) {
        open[open_len++] = k;
      }
    }
    spec_markdown_fence_feed(&fence, inner[k]);
  }
  for (size_t k = 0; k < open_len; k++)
    unpaired[open[k]] = 1;
  size_t longest = 0;
  for (size_t k = 0; k < n; k++) {
    if (unpaired[k]) {
      /* `^( {0,3}):` -> `$1\:` */
      size_t sp = 0;
      while (sp < 3 && inner[k][sp] == ' ')
        sp++;
      if (inner[k][sp] == ':') {
        SomBuf x;
        som_buf_init(&x);
        som_buf_putn(&x, inner[k], sp);
        som_buf_putc(&x, '\\');
        som_buf_puts(&x, inner[k] + sp);
        free(inner[k]);
        inner[k] = som_buf_take(&x);
      }
      continue;
    }
    size_t run = kd_colons(inner[k]);
    if (run > longest)
      longest = run;
  }
  size_t ncolons = longest >= 3 ? longest + 1 : 3;
  SomBuf colons;
  som_buf_init(&colons);
  for (size_t k = 0; k < ncolons; k++)
    som_buf_putc(&colons, ':');
  char *fence_s = som_buf_take(&colons);
  SomBuf head;
  som_buf_init(&head);
  som_buf_puts(&head, fence_s);
  som_buf_puts(&head, " {.rejected reason=\"");
  som_buf_puts(&head, b->reason);
  som_buf_puts(&head, "\" line=\"");
  som_buf_puti(&head, (long long)b->line);
  som_buf_putc(&head, '"');
  const char *names[3] = {"field", "section", "kept"};
  const char *vals[3] = {b->field, b->section, b->kept};
  for (int k = 0; k < 3; k++) {
    if (vals[k] == NULL)
      continue;
    char *q = single_quoted(vals[k]);
    som_buf_putc(&head, ' ');
    som_buf_puts(&head, names[k]);
    som_buf_puts(&head, "=\"");
    som_buf_puts(&head, q);
    som_buf_putc(&head, '"');
    free(q);
  }
  char *label = single_quoted(b->message);
  som_buf_puts(&head, " label=\"");
  som_buf_puts(&head, label);
  som_buf_puts(&head, "\"}");
  free(label);
  lv_push(out, som_buf_take(&head));
  for (size_t k = 0; k < n; k++)
    lv_push(out, inner[k]);
  lv_push(out, fence_s);
  free(inner);
  free(unpaired);
  free(open);
}

/* One div written into a part at a position. */
typedef struct {
  size_t part; /* the keeper's part key */
  size_t at;
  LineVec div;
} MdInsert;

typedef struct {
  MdInsert *items;
  size_t len, cap;
} MdInserts;

static void inserts_add(MdInserts *v, size_t part, size_t at,
                        const MdKeptBlock *b) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 4;
    v->items = realloc(v->items, v->cap * sizeof(MdInsert));
  }
  v->items[v->len].part = part;
  v->items[v->len].at = at;
  kept_block_div(b, &v->items[v->len].div);
  v->len++;
}

static void inserts_free(MdInserts *v) {
  for (size_t i = 0; i < v->len; i++)
    lv_free(&v->items[i].div);
  free(v->items);
}

/* `part` with the divs of `ins` for `key` written in at their positions, a
 * blank line between a div and the text around it; the lines whose
 * `replaced` flag is set are left out. Writes `out` (init by the callee). */
static void kept_merge(char *const *part, size_t part_len, const MdInserts *ins,
                       size_t key, const unsigned char *replaced,
                       LineVec *out) {
  lv_init(out);
  int blank_due = 0;
  for (size_t k = 0; k <= part_len; k++) {
    for (size_t i = 0; ins != NULL && i < ins->len; i++) {
      if (ins->items[i].part != key || ins->items[i].at != k)
        continue;
      if (out->len > 0 && !trim_is_blank(out->items[out->len - 1])) {
        lv_push(out, som_strdup(""));
      }
      for (size_t d = 0; d < ins->items[i].div.len; d++) {
        lv_push(out, som_strdup(ins->items[i].div.items[d]));
      }
      blank_due = 1;
    }
    if (k == part_len || (replaced != NULL && replaced[k]))
      continue;
    if (blank_due && !trim_is_blank(part[k]))
      lv_push(out, som_strdup(""));
    blank_due = 0;
    lv_push(out, som_strdup(part[k]));
  }
}

/* Where one frame's rejected blocks go (RN-11): the frame's marks by body
 * index (stable), and the divs written into each part. */
typedef struct {
  MdKeptMark *marks;
  size_t marks_len;
  size_t next;
  MdInserts inserts;
} MdKeeper;

static void keeper_init(MdKeeper *k, const MdFrame *frame) {
  k->marks_len = frame->kept_len;
  k->marks = k->marks_len ? malloc(k->marks_len * sizeof(MdKeptMark)) : NULL;
  for (size_t i = 0; i < k->marks_len; i++)
    k->marks[i] = frame->kept[i];
  for (size_t i = 1; i < k->marks_len; i++) {
    MdKeptMark m = k->marks[i];
    size_t j = i;
    while (j > 0 && k->marks[j - 1].at > m.at) {
      k->marks[j] = k->marks[j - 1];
      j--;
    }
    k->marks[j] = m;
  }
  k->next = 0;
  k->inserts.items = NULL;
  k->inserts.len = 0;
  k->inserts.cap = 0;
}

static void keeper_free(MdKeeper *k) {
  free(k->marks);
  inserts_free(&k->inserts);
}

/* Writes `b` into part `key` (currently `len` lines) at its end. */
static void keeper_keep(MdKeeper *k, size_t key, size_t len,
                        const MdKeptBlock *b) {
  inserts_add(&k->inserts, key, len, b);
}

/* Writes the frame's blocks standing before body index `up_to` into part
 * `key` (currently `len` lines). */
static void keeper_drain(MdKeeper *k, size_t up_to, size_t key, size_t len) {
  while (k->next < k->marks_len && k->marks[k->next].at <= up_to) {
    keeper_keep(k, key, len, k->marks[k->next].block);
    k->next++;
  }
}

static int keeper_has(const MdKeeper *k, size_t key) {
  for (size_t i = 0; i < k->inserts.len; i++) {
    if (k->inserts.items[i].part == key)
      return 1;
  }
  return 0;
}

/* The restored value of one part with the kept divs written in. Owned. */
static char *keeper_part_value(const MdKeeper *k, size_t key, char *const *part,
                               size_t part_len) {
  if (!keeper_has(k, key))
    return restore_value(part, part_len);
  LineVec merged;
  kept_merge(part, part_len, &k->inserts, key, NULL, &merged);
  char *v = restore_value(merged.items, merged.len);
  lv_free(&merged);
  return v;
}

/* ---- form-field lookup (case-insensitive) ------------------------------- */

/* Returns the model form field matching `label` (case-insensitive) in node's
 * form, or NULL. */
static const SomFormFieldMeta *form_field_ci(const SomMetaNode *node,
                                             const char *label) {
  if (node->form == NULL) {
    return NULL;
  }
  char *lower = lower_dup(label);
  const SomFormFieldMeta *found = NULL;
  for (size_t i = 0; i < node->form->fields_len; i++) {
    char *fl = lower_dup(node->form->fields[i].name);
    int hit = strcmp(fl, lower) == 0;
    free(fl);
    if (hit) {
      found = &node->form->fields[i];
      break;
    }
  }
  free(lower);
  return found;
}

/* ---- staged setters ----------------------------------------------------- */

static void staged_set_content(MdParser *p, const char *path,
                               const char *value) {
  som_map_set(&p->staged.content, path, value);
}

static void staged_set_form(MdParser *p, const char *form_path,
                            const char *field, const char *value) {
  SomMap *fields = document_json_form_fields(&p->staged, form_path);
  som_map_set(fields, field, value);
}

/* ---- reading view: layout tables (SOM §11.4, §11.5) --------------------- */

static int anon_member_match(const char *member, const char *id,
                             long long *num);
static char *parser_open_item(MdParser *p, int level, const char *list_path,
                              const SomMetaNode *list_node, long long n,
                              const char *stored_id, int has_n,
                              const char *title, const char *code_spec,
                              size_t line, int push);

/* `^\|\s*(?:(Section)\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$`
 * (any case; `DocSpecsField` is the field column's other name, the DocSpecs
 * specification's *Form Tables*; the writer writes `TomSpecField`) after the
 * leading spaces `mode` allows: 0 none (the layout table
 * header, column 0), 1 any number (a value line shaped like one), 2 at least
 * one (a value line the emitter escaped). Writes whether the header names a
 * `Section` column. */
static int ci_word_at(const char *s, size_t *i, const char *word) {
  size_t k = 0;
  while (word[k] != '\0') {
    if (to_lower_c(s[*i + k]) != to_lower_c(word[k]))
      return 0;
    k++;
  }
  *i += k;
  return 1;
}

static void skip_ws(const char *s, size_t *i) {
  while (s[*i] != '\0' && is_ws(s[*i]))
    (*i)++;
}

static int header_rest(const char *s, size_t i, int with_section) {
  skip_ws(s, &i);
  if (with_section) {
    if (!ci_word_at(s, &i, "Section"))
      return 0;
    skip_ws(s, &i);
    if (s[i] != '|')
      return 0;
    i++;
    skip_ws(s, &i);
  }
  if (!ci_word_at(s, &i, "TomSpecField") &&
      !ci_word_at(s, &i, "DocSpecsField")) {
    return 0;
  }
  skip_ws(s, &i);
  if (s[i] != '|')
    return 0;
  i++;
  skip_ws(s, &i);
  if (!ci_word_at(s, &i, "Value"))
    return 0;
  skip_ws(s, &i);
  if (s[i] == '|')
    i++;
  skip_ws(s, &i);
  return s[i] == '\0';
}

static int match_layout_header(const char *line, int mode, int *is_section) {
  size_t i = 0;
  while (line[i] == ' ')
    i++;
  if (mode == 0 && i != 0)
    return 0;
  if (mode == 2 && i == 0)
    return 0;
  if (line[i] != '|')
    return 0;
  i++;
  if (header_rest(line, i, 1)) {
    if (is_section)
      *is_section = 1;
    return 1;
  }
  if (header_rest(line, i, 0)) {
    if (is_section)
      *is_section = 0;
    return 1;
  }
  return 0;
}

/* `^ {0,3}\|`: a line that continues a table. */
static int match_table_line(const char *line) {
  size_t i = 0;
  while (i < 3 && line[i] == ' ')
    i++;
  return line[i] == '|';
}

/* `^:?-+:?$`. */
static int is_delimiter_cell(const char *c) {
  size_t n = strlen(c), i = 0;
  if (n > 0 && c[0] == ':')
    i++;
  size_t e = n;
  if (e > i && c[e - 1] == ':')
    e--;
  if (e <= i)
    return 0;
  for (size_t k = i; k < e; k++) {
    if (c[k] != '-')
      return 0;
  }
  return 1;
}

/* The cells of a table row: split on every `|` not preceded by a backslash,
 * the outer pipes dropped, each cell trimmed; `\|` stays in the cell. */
static void row_cells(const char *line, SomStrList *out) {
  som_strlist_init(out);
  char *t = trim_space(line);
  size_t n = strlen(t);
  size_t a = 0;
  if (n > 0 && t[0] == '|')
    a = 1;
  if (n > a && t[n - 1] == '|' && !(n >= 2 && t[n - 2] == '\\'))
    n--;
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = a; i < n; i++) {
    char c = t[i];
    if (c == '\\' && i + 1 < n && t[i + 1] == '|') {
      som_buf_puts(&b, "\\|");
      i++;
    } else if (c == '|') {
      char *cell = som_buf_take(&b);
      som_strlist_push(out, trim_space(cell));
      free(cell);
    } else {
      som_buf_putc(&b, c);
    }
  }
  char *cell = som_buf_take(&b);
  som_strlist_push(out, trim_space(cell));
  free(cell);
  free(t);
}

/* One body row of a table: its line index and its cells. */
typedef struct {
  size_t index;
  SomStrList cells;
} MdRow;

typedef struct {
  SomStrList header;
  MdRow *rows;
  size_t rows_len;
  size_t end; /* the index after the table */
} MdTable;

static void md_table_free(MdTable *t) {
  som_strlist_free(&t->header);
  for (size_t i = 0; i < t->rows_len; i++)
    som_strlist_free(&t->rows[i].cells);
  free(t->rows);
  t->rows = NULL;
  t->rows_len = 0;
}

/* Reads the table whose header is `lines[start]`: the header cells, the body
 * rows with their line indexes, and the index after the table; a broken
 * delimiter row or a row of another cell count is a `malformedBlock`. Line
 * `k` of `lines` is source line `line_base + k`. */
static void read_table(MdParser *p, char *const *lines, size_t len,
                       size_t start, size_t line_base, const char *anchor,
                       MdTable *out) {
  size_t end = start + 1;
  while (end < len && match_table_line(lines[end]))
    end++;
  out->end = end;
  out->rows = NULL;
  out->rows_len = 0;
  row_cells(lines[start], &out->header);
  int is_delimiter = 0;
  size_t delimiter_len = 0;
  if (start + 1 < end) {
    SomStrList d;
    row_cells(lines[start + 1], &d);
    is_delimiter = 1;
    for (size_t i = 0; i < d.len; i++) {
      if (!is_delimiter_cell(d.items[i]))
        is_delimiter = 0;
    }
    delimiter_len = d.len;
    som_strlist_free(&d);
  }
  if (!is_delimiter || delimiter_len != out->header.len) {
    parser_reject(p, line_base + start, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                  !is_delimiter
                      ? "table without its delimiter row"
                      : "table whose delimiter row does not match its "
                        "header",
                  anchor, lines, start, end);
    return;
  }
  if (end > start + 2)
    out->rows = calloc(end - start - 2, sizeof(MdRow));
  for (size_t i = start + 2; i < end; i++) {
    SomStrList cells;
    row_cells(lines[i], &cells);
    if (cells.len != out->header.len) {
      SomBuf msg;
      som_buf_init(&msg);
      som_buf_puts(&msg, "table row with ");
      som_buf_puti(&msg, (long long)cells.len);
      som_buf_puts(&msg, " cells, the header has ");
      som_buf_puti(&msg, (long long)out->header.len);
      char *m = som_buf_take(&msg);
      parser_reject(p, line_base + i, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK, m,
                    anchor, lines, i, i + 1);
      free(m);
      som_strlist_free(&cells);
      continue;
    }
    out->rows[out->rows_len].index = i;
    out->rows[out->rows_len].cells = cells;
    out->rows_len++;
  }
}

/* `s` with every `from` replaced by `to`. Owned result. */
static char *replace_all(const char *s, const char *from, const char *to) {
  SomBuf b;
  som_buf_init(&b);
  size_t fl = strlen(from);
  const char *q = s;
  const char *hit;
  while ((hit = strstr(q, from)) != NULL) {
    som_buf_putn(&b, q, (size_t)(hit - q));
    som_buf_puts(&b, to);
    q = hit + fl;
  }
  som_buf_puts(&b, q);
  return som_buf_take(&b);
}

/* `\[[^\]]+\]\([^)]*\)` at s[*i]: writes the link text's range and advances
 * past the link. */
static int link_at(const char *s, size_t *i, size_t *ta, size_t *tb) {
  size_t k = *i;
  if (s[k] != '[')
    return 0;
  k++;
  size_t a = k;
  while (s[k] != '\0' && s[k] != ']')
    k++;
  if (s[k] != ']' || k == a)
    return 0;
  size_t b = k;
  k++;
  if (s[k] != '(')
    return 0;
  k++;
  while (s[k] != '\0' && s[k] != ')')
    k++;
  if (s[k] != ')')
    return 0;
  *ta = a;
  *tb = b;
  *i = k + 1;
  return 1;
}

/* `^\[[^\]]+\]\([^)]*\)(, \[[^\]]+\]\([^)]*\))*$`: on a match writes the link
 * texts joined by ", " to `*texts`. */
static int link_cell(const char *s, char **texts) {
  SomBuf b;
  som_buf_init(&b);
  size_t i = 0, ta, tb;
  for (;;) {
    if (!link_at(s, &i, &ta, &tb)) {
      som_buf_free(&b);
      return 0;
    }
    if (b.len > 0)
      som_buf_puts(&b, ", ");
    som_buf_putn(&b, s + ta, tb - ta);
    if (s[i] == '\0')
      break;
    if (s[i] != ',' || s[i + 1] != ' ') {
      som_buf_free(&b);
      return 0;
    }
    i += 2;
  }
  *texts = som_buf_take(&b);
  return 1;
}

/* A cell's value for field `f`: `\|` unescaped, a reference field's links
 * read as their link texts, a `code` field's code span decoded, a `url`
 * field's autolink read as the bare URL (SOM §11.4). Owned. */
static char *cell_value(const char *cell, const SomFormFieldMeta *f) {
  char *text = replace_all(cell, "\\|", "|");
  char *texts = NULL;
  if (f->refers_to_len > 0 && !f->code && link_cell(text, &texts)) {
    free(text);
    return texts;
  }
  if (f->code)
    return decode_code_span(text);
  if (f->url) {
    char *bare = spec_normalize_url_value(text);
    free(text);
    return bare;
  }
  return text;
}

/* A cell's id with the renderer's anchor (`<a id="X"></a>X`) removed and a
 * link the cell is read as its text (`[X](<file>#X)`, SOM §11.5). Owned. */
static char *cell_id(const char *cell) {
  const char *r = cell;
  if (strncmp(cell, "<a id=\"", 7) == 0) {
    const char *q = strchr(cell + 7, '"');
    if (q != NULL && strncmp(q, "\"></a>", 6) == 0) {
      r = q + 6;
      while (*r != '\0' && is_ws(*r))
        r++;
    }
  }
  /* `^\[([^\]]+)\]\([^)\s]*\)$` */
  if (r[0] == '[') {
    const char *close = strchr(r + 1, ']');
    if (close != NULL && close > r + 1 && close[1] == '(') {
      const char *e = close + 2;
      while (*e != '\0' && *e != ')' && !is_ws(*e))
        e++;
      if (*e == ')' && e[1] == '\0')
        return som_strdup_n(r + 1, (size_t)(close - r - 1));
    }
  }
  return som_strdup(r);
}

/* Whether `field` of the form at `form_path` was given before; reports the
 * repeat (`malformedBlock`, the first occurrence kept) when it was. */
static int given_twice(MdParser *p, const char *form_path, const char *field,
                       size_t line) {
  SomBuf key;
  som_buf_init(&key);
  som_buf_puts(&key, form_path);
  som_buf_putc(&key, '\x1f');
  som_buf_puts(&key, field);
  char *k = som_buf_take(&key);
  int seen = som_map_get(&p->given, k) != NULL;
  if (!seen) {
    som_map_set(&p->given, k, "1");
    free(k);
    return 0;
  }
  free(k);
  char *msg = vcat3("field \"", field, "\" given twice");
  MdKeptBlock *b = parser_reject(p, line, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                                 msg, form_path, NULL, 0, 0);
  b->field = som_strdup(field);
  b->kept = som_strdup(form_path);
  free(msg);
  return 1;
}

/* Stages one row of a form table (or a section table): `label` names one of
 * `fields` (any case). */
static void stage_row(MdParser *p, const char *form_path,
                      const SomFormFieldMeta *const *fields, size_t fields_len,
                      const char *label, const char *cell, size_t line) {
  const SomFormFieldMeta *f = NULL;
  char *lower = lower_dup(label);
  for (size_t i = 0; i < fields_len && f == NULL; i++) {
    char *fl = lower_dup(fields[i]->name);
    if (strcmp(fl, lower) == 0)
      f = fields[i];
    free(fl);
  }
  free(lower);
  if (f == NULL) {
    char *msg = vcat3("row \"", label, "\" names no field of this form");
    MdKeptBlock *b = parser_reject(p, line, SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                                   msg, form_path, NULL, 0, 0);
    const char **names = malloc((fields_len ? fields_len : 1) * sizeof(char *));
    for (size_t i = 0; i < fields_len; i++)
      names[i] = fields[i]->name;
    b->field = near_miss(label, names, fields_len);
    free((void *)names);
    free(msg);
    return;
  }
  char *value = cell_value(cell, f);
  if (value[0] != '\0' && !given_twice(p, form_path, f->name, line)) {
    staged_set_form(p, form_path, f->name, value);
  }
  free(value);
}

/* The fields of a form node as a pointer array (owned array, borrowed
 * fields). */
static const SomFormFieldMeta **form_fields_of(const SomMetaNode *node,
                                               size_t *len) {
  *len = node != NULL && node->form != NULL ? node->form->fields_len : 0;
  if (*len == 0)
    return NULL;
  const SomFormFieldMeta **out = malloc(*len * sizeof(*out));
  for (size_t i = 0; i < *len; i++)
    out[i] = &node->form->fields[i];
  return out;
}

/* The item class's own form (its class-level `@Form`, a transparent body
 * slot), or NULL when the class carries none or more than one. Writes the
 * slot's rel (owned). */
static const SomMetaNode *item_form(MdCodec *c, const SomMetaNode *element,
                                    char **rel) {
  NodeRelVec slots;
  nrv_init(&slots);
  body_slots(c, element, &slots);
  const SomMetaNode *found = NULL;
  size_t count = 0;
  for (size_t i = 0; i < slots.len; i++) {
    if (strcmp(slots.items[i].node->kind, SOM_META_KIND_FORM) == 0) {
      count++;
      if (count == 1) {
        found = slots.items[i].node;
        *rel = som_strdup(slots.items[i].rel);
      }
    }
  }
  nrv_free(&slots);
  if (count != 1) {
    if (count > 1)
      free(*rel);
    *rel = NULL;
    return NULL;
  }
  return found;
}

/* How an item `id` of `list_node` is read, as a heading's, a records row's or
 * a section-table row's: the item number it names (`*has_n`; else the next
 * free one) and the id it stores (`*stored`, borrowed from `id`, or ""). The
 * `<member>-<n>` fallback id is positional and stores nothing; any other id —
 * the `@SectionIdPattern` resolved with a number included — is stored, on the
 * next item (YRD3: stored ids round-trip through md as well as yaml; the path
 * is only the item's position, SOM §11.6). */
static void item_identity(const SomMetaNode *list_node, const char *id,
                          long long *n, int *has_n, const char **stored) {
  const char *member = list_node->member_name[0] != '\0'
                           ? list_node->member_name
                           : som_meta_node_segment(list_node);
  *n = 0;
  if (anon_member_match(member, id, n)) {
    *has_n = 1;
    *stored = "";
    return;
  }
  *n = 0;
  *has_n = 0;
  *stored = id;
}

static MdListState *parser_find_list_state(MdParser *p, const char *list_path) {
  for (size_t i = 0; i < p->lists_len; i++) {
    if (strcmp(p->lists[i].list_path, list_path) == 0)
      return &p->lists[i];
  }
  return NULL;
}

/* Sets body line `k` of `frame` to "". */
static void blank_body_line(MdFrame *frame, size_t k) {
  free(frame->body.items[k]);
  frame->body.items[k] = som_strdup("");
}

/* The form a section-table `Section` cell names under `node`: writes the form
 * path (owned) and its fields (owned array); 0 when it names none. */
static int section_table_target(MdParser *p, MdFrame *frame,
                                const SomMetaNode *node, const char *section,
                                char **form_path,
                                const SomFormFieldMeta ***fields,
                                size_t *fields_len) {
  /* `section.split(/\s*\/\s*\/)` */
  SomStrList parts;
  som_strlist_init(&parts);
  {
    const char *q = section;
    for (;;) {
      const char *slash = strchr(q, '/');
      size_t len = slash != NULL ? (size_t)(slash - q) : strlen(q);
      char *raw = som_strdup_n(q, len);
      size_t a = 0, b = strlen(raw);
      if (parts.len > 0) {
        while (a < b && is_ws(raw[a]))
          a++;
      }
      if (slash != NULL) {
        while (b > a && is_ws(raw[b - 1]))
          b--;
      }
      som_strlist_push(&parts, som_strdup_n(raw + a, b - a));
      free(raw);
      if (slash == NULL)
        break;
      q = slash + 1;
    }
  }
  int found = 0;
  NodeRelVec eff;
  effective_children(p->codec, node, &eff);
  for (size_t i = 0; i < eff.len && !found; i++) {
    const SomMetaNode *child = eff.items[i].node;
    char *child_id = heading_id_of(p->codec, child);
    if (parts.len == 1 && strcmp(child->kind, SOM_META_KIND_FORM) == 0 &&
        strcmp(child_id, section) == 0) {
      *form_path = spec_path_join(frame->path, eff.items[i].rel);
      *fields = form_fields_of(child, fields_len);
      found = 1;
    } else if (parts.len == 2 && strcmp(child->kind, SOM_META_KIND_LIST) == 0 &&
               strcmp(child_id, parts.items[0]) == 0) {
      const SomMetaNode *element = child->element_node;
      char *form_rel = NULL;
      const SomMetaNode *form =
          element != NULL ? item_form(p->codec, element, &form_rel) : NULL;
      if (form == NULL) {
        free(child_id);
        break; /* `return null` */
      }
      long long n = 0;
      int has_n = 0;
      const char *stored = "";
      item_identity(child, parts.items[1], &n, &has_n, &stored);
      char *list_path = spec_path_join(frame->path, eff.items[i].rel);
      char *item_path = NULL;
      MdListState *state = parser_find_list_state(p, list_path);
      if (state != NULL) {
        size_t lp = strlen(list_path);
        for (size_t k = 0; k < state->items.len && item_path == NULL; k++) {
          const char *ip = state->items.items[k];
          const char *sid = som_map_get(&state->ids, ip);
          const char *have = sid != NULL       ? sid
                             : strlen(ip) > lp ? ip + lp + 1
                                               : "";
          if (strcmp(have, parts.items[1]) == 0)
            item_path = som_strdup(ip);
        }
      }
      if (item_path == NULL) {
        item_path = parser_open_item(p, 0, list_path, child, n, stored, has_n,
                                     "", "", frame->line, 0);
      }
      *form_path = vcat3(item_path, "/", form_rel);
      *fields = form_fields_of(form, fields_len);
      found = 1;
      free(item_path);
      free(list_path);
      free(form_rel);
    }
    free(child_id);
  }
  nrv_free(&eff);
  som_strlist_free(&parts);
  return found;
}

/* The child a section-table `Section` cell naming none is a near miss of
 * (RN-11): a child form section's id, or `<LIST> / <ITEM>` with a near list
 * id. Owned, or NULL. */
static char *near_section(MdParser *p, const SomMetaNode *node,
                          const char *section) {
  SomStrList parts;
  som_strlist_init(&parts);
  const char *q = section;
  for (;;) {
    const char *slash = strchr(q, '/');
    const char *e = slash != NULL ? slash : q + strlen(q);
    const char *a = q;
    if (parts.len > 0) {
      while (a < e && is_ws(*a))
        a++;
    }
    const char *b = e;
    if (slash != NULL) {
      while (b > a && is_ws(b[-1]))
        b--;
    }
    som_strlist_push(&parts, som_strdup_n(a, (size_t)(b - a)));
    if (slash == NULL)
      break;
    q = slash + 1;
  }
  char *out = NULL;
  if (parts.len <= 2) {
    const char *want = parts.len == 1 ? SOM_META_KIND_FORM : SOM_META_KIND_LIST;
    NodeRelVec eff;
    effective_children(p->codec, node, &eff);
    SomStrList ids;
    som_strlist_init(&ids);
    for (size_t i = 0; i < eff.len; i++) {
      if (strcmp(eff.items[i].node->kind, want) == 0) {
        som_strlist_push(&ids, heading_id_of(p->codec, eff.items[i].node));
      }
    }
    char *hit =
        near_miss(parts.items[0], (const char *const *)ids.items, ids.len);
    if (hit != NULL && parts.len == 2) {
      out = vcat3(hit, " / ", parts.items[1]);
      free(hit);
    } else {
      out = hit;
    }
    som_strlist_free(&ids);
    nrv_free(&eff);
  }
  som_strlist_free(&parts);
  return out;
}

/* Reads and removes every section table of `frame`'s body (SOM §11.5). */
static void extract_section_tables(MdParser *p, MdFrame *frame,
                                   const SomMetaNode *node) {
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  size_t base = frame->line + 1;
  for (size_t i = 0; i < frame->body.len; i++) {
    const char *line = frame->body.items[i];
    int is_section = 0;
    if (spec_markdown_fence_in_fence(&fence) ||
        !match_layout_header(line, 0, &is_section) || !is_section) {
      spec_markdown_fence_feed(&fence, line);
      continue;
    }
    MdTable table;
    read_table(p, frame->body.items, frame->body.len, i, base, frame->path,
               &table);
    char *form_path = NULL;
    const SomFormFieldMeta **fields = NULL;
    size_t fields_len = 0;
    int skip = 0;
    /* The rejected section's block: its row and the rows continuing it. */
    MdKeptBlock *skipped = NULL;
    for (size_t r = 0; r < table.rows_len; r++) {
      const MdRow *row = &table.rows[r];
      char *section = cell_id(row->cells.items[0]);
      size_t line_no = base + row->index;
      if (section[0] == '\0' && skip) {
        if (skipped != NULL) {
          lv_push(&skipped->lines, som_strdup(frame->body.items[row->index]));
        }
        free(section);
        continue;
      }
      if (section[0] != '\0') {
        free(form_path);
        form_path = NULL;
        free((void *)fields);
        fields = NULL;
        fields_len = 0;
        int ok = section_table_target(p, frame, node, section, &form_path,
                                      &fields, &fields_len);
        skip = !ok;
        if (!ok) {
          char *msg = vcat3("section-table row names no child section of \"",
                            frame->path, "\"");
          skipped = parser_reject(
              p, line_no, SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION, msg, section,
              frame->body.items, row->index, row->index + 1);
          skipped->section = near_section(p, node, section);
          free(msg);
          free(section);
          continue;
        }
      } else if (form_path == NULL) {
        parser_reject(p, line_no, SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION,
                      "section-table row names no section", frame->path,
                      frame->body.items, row->index, row->index + 1);
        free(section);
        continue;
      }
      free(section);
      if (skip)
        continue;
      stage_row(p, form_path, fields, fields_len, row->cells.items[1],
                row->cells.items[2], line_no);
    }
    free(form_path);
    free((void *)fields);
    for (size_t k = i; k < table.end; k++)
      blank_body_line(frame, k);
    /* What the table rejected is kept where the table stood. */
    parser_mark_pending(p, frame, i, i);
    i = table.end - 1;
    md_table_free(&table);
  }
}

/* ---- reading view: list bodies, `refs` and `records` (SOM §11.5) -------- */

/* `^:{3,}\s*(?:\{\.(refs|records)\}|(refs|records))\s*$`: writes the kind. */
static int match_list_div_open(const char *line, const char **kind) {
  size_t i = 0;
  while (line[i] == ':')
    i++;
  if (i < 3)
    return 0;
  skip_ws(line, &i);
  int braced = 0;
  if (line[i] == '{' && line[i + 1] == '.') {
    braced = 1;
    i += 2;
  }
  if (strncmp(line + i, "refs", 4) == 0) {
    *kind = "refs";
    i += 4;
  } else if (strncmp(line + i, "records", 7) == 0) {
    *kind = "records";
    i += 7;
  } else {
    return 0;
  }
  if (braced) {
    if (line[i] != '}')
      return 0;
    i++;
  }
  skip_ws(line, &i);
  return line[i] == '\0';
}

/* `^:{3,}\s*$`. */
static int match_list_div_close(const char *line) {
  size_t i = 0;
  while (line[i] == ':')
    i++;
  if (i < 3)
    return 0;
  skip_ws(line, &i);
  return line[i] == '\0';
}

static int has_extra(const SomMetaNode *n, const char *annotation) {
  for (size_t i = 0; i < n->extra_len; i++) {
    if (strcmp(n->extra[i].annotation, annotation) == 0)
      return 1;
  }
  return 0;
}

static int is_reference_form(const SomMetaNode *n) {
  return strcmp(n->kind, SOM_META_KIND_FORM) == 0 && n->form != NULL &&
         n->form->fields_len == 1 && n->form->fields[0].refers_to_len > 0 &&
         has_extra(n, "Reference");
}

/* The reference field of `element`'s items, with the rel of its form
 * (owned); NULL when its items are no references. */
static const SomFormFieldMeta *
reference_field(MdCodec *c, const SomMetaNode *element, char **rel) {
  const SomFormFieldMeta *found = NULL;
  NodeRelVec slots;
  nrv_init(&slots);
  body_slots(c, element, &slots);
  for (size_t i = 0; i < slots.len && found == NULL; i++) {
    if (is_reference_form(slots.items[i].node)) {
      found = &slots.items[i].node->form->fields[0];
      *rel = som_strdup(slots.items[i].rel);
    }
  }
  nrv_free(&slots);
  if (found != NULL)
    return found;
  NodeRelVec eff;
  effective_children(c, element, &eff);
  for (size_t i = 0; i < eff.len && found == NULL; i++) {
    if (is_reference_form(eff.items[i].node)) {
      found = &eff.items[i].node->form->fields[0];
      *rel = som_strdup(eff.items[i].rel);
    }
  }
  nrv_free(&eff);
  return found;
}

/* A `refs` div: ids split on commas and whitespace, links read as their
 * texts. `inner` is the div's body; `at` the body index of its opening. */
static void stage_reference_line(MdParser *p, MdFrame *frame,
                                 const SomMetaNode *list_node,
                                 char *const *inner, size_t inner_len,
                                 size_t at, size_t close) {
  size_t line_no = frame->line + 1 + at;
  const SomMetaNode *element = list_node->element_node;
  char *ref_rel = NULL;
  const SomFormFieldMeta *ref =
      element != NULL ? reference_field(p->codec, element, &ref_rel) : NULL;
  if (ref == NULL) {
    parser_reject(p, line_no, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                  "a refs div in a list whose items are not references",
                  frame->path, frame->body.items, at, close + 1);
    return;
  }
  SomBuf joined;
  som_buf_init(&joined);
  for (size_t k = 0; k < inner_len; k++) {
    if (k > 0)
      som_buf_putc(&joined, ' ');
    som_buf_puts(&joined, inner[k]);
  }
  char *all = som_buf_take(&joined);
  SomStrList ids;
  som_strlist_init(&ids);
  size_t i = 0;
  while (all[i] != '\0') {
    while (all[i] != '\0' && (all[i] == ',' || is_ws(all[i])))
      i++;
    size_t a = i;
    while (all[i] != '\0' && all[i] != ',' && !is_ws(all[i]))
      i++;
    if (i > a) {
      char *token = som_strdup_n(all + a, i - a);
      /* `_LINK_TEXT.exec(token)`: the first link anywhere in the token. */
      char *id = NULL;
      for (size_t k = 0; token[k] != '\0' && id == NULL; k++) {
        size_t at_k = k, ta, tb;
        if (link_at(token, &at_k, &ta, &tb))
          id = som_strdup_n(token + ta, tb - ta);
      }
      som_strlist_push(&ids, id != NULL ? id : som_strdup(token));
      free(token);
    }
  }
  free(all);
  if (ids.len == 0) {
    parser_reject(p, line_no, SPEC_MARKDOWN_REJECT_MISSING_VALUE,
                  "an empty refs div", frame->path, frame->body.items, at,
                  close + 1);
    som_strlist_free(&ids);
    free(ref_rel);
    return;
  }
  const char *pattern = list_node->section_id_pattern;
  if (pattern[0] == '\0' && element != NULL)
    pattern = element->section_id_pattern;
  const char *member = list_node->member_name[0] != '\0'
                           ? list_node->member_name
                           : som_meta_node_segment(list_node);
  for (size_t n = 1; n <= ids.len; n++) {
    char *positional = spec_effective_list_item_section_id(
        NULL, pattern[0] != '\0' ? pattern : NULL, (long long)n, member);
    long long num = 0;
    int has_n = 0;
    const char *stored = "";
    item_identity(list_node, positional, &num, &has_n, &stored);
    char *item_path = parser_open_item(p, 0, frame->path, list_node, num,
                                       stored, has_n, "", "", frame->line, 0);
    char *form_path = strcmp(ref_rel, ".") == 0
                          ? som_strdup(item_path)
                          : vcat3(item_path, "/", ref_rel);
    staged_set_form(p, form_path, ref->name, ids.items[n - 1]);
    free(form_path);
    free(item_path);
    free(positional);
  }
  som_strlist_free(&ids);
  free(ref_rel);
}

/* A `records` div: one table, `Id` first, `Title` optionally second. */
static void stage_record_table(MdParser *p, MdFrame *frame,
                               const SomMetaNode *list_node, char *const *inner,
                               size_t inner_len, size_t at, size_t close) {
  size_t open_line = frame->line + 1 + at;
  size_t base = open_line + 1; /* inner line k is source line base + k */
  size_t start = 0;
  while (start < inner_len) {
    char *t = trim_space(inner[start]);
    int empty = t[0] == '\0';
    free(t);
    if (!empty)
      break;
    start++;
  }
  if (start >= inner_len || !match_table_line(inner[start])) {
    parser_reject(p, open_line, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                  "a records div holding no table", frame->path,
                  frame->body.items, at, close + 1);
    return;
  }
  SomStrList header;
  row_cells(inner[start], &header);
  if (strcmp(header.items[0], "Id") != 0) {
    parser_reject(p, open_line, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                  "a records table whose first column is not Id", frame->path,
                  frame->body.items, at, close + 1);
    som_strlist_free(&header);
    return;
  }
  const SomMetaNode *element = list_node->element_node;
  char *form_rel = NULL;
  const SomMetaNode *form =
      element != NULL ? item_form(p->codec, element, &form_rel) : NULL;
  if (form == NULL) {
    parser_reject(p, open_line, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                  "a records div in a list whose items have no single form",
                  frame->path, frame->body.items, at, close + 1);
    som_strlist_free(&header);
    return;
  }
  int with_title = header.len > 1 && strcmp(header.items[1], "Title") == 0;
  size_t first_column = with_title ? 2 : 1;
  size_t columns_len =
      header.len > first_column ? header.len - first_column : 0;
  const SomFormFieldMeta **columns =
      columns_len ? malloc(columns_len * sizeof(*columns)) : NULL;
  for (size_t c = 0; c < columns_len; c++) {
    const SomFormFieldMeta *f =
        form_field_ci(form, header.items[first_column + c]);
    if (f == NULL) {
      char *msg = vcat3("records column \"", header.items[first_column + c],
                        "\" names no field of the items");
      /* The table is skipped whole, so the whole div is kept. */
      MdKeptBlock *b =
          parser_reject(p, base + start, SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                        msg, frame->path, frame->body.items, at, close + 1);
      const char **names =
          malloc((form->form->fields_len ? form->form->fields_len : 1) *
                 sizeof(char *));
      for (size_t k = 0; k < form->form->fields_len; k++) {
        names[k] = form->form->fields[k].name;
      }
      b->field = near_miss(header.items[first_column + c], names,
                           form->form->fields_len);
      free((void *)names);
      free(msg);
      free((void *)columns);
      free(form_rel);
      som_strlist_free(&header);
      return;
    }
    columns[c] = f;
  }
  som_strlist_free(&header);
  MdTable table;
  read_table(p, inner, inner_len, start, base, frame->path, &table);
  char *stem = md_item_stem_of(list_node);
  for (size_t r = 0; r < table.rows_len; r++) {
    const MdRow *row = &table.rows[r];
    char *id = cell_id(row->cells.items[0]);
    long long n = 0;
    int has_n = 0;
    const char *stored = "";
    item_identity(list_node, id, &n, &has_n, &stored);
    char *item_path = parser_open_item(p, 0, frame->path, list_node, n, stored,
                                       has_n, "", "", base + row->index, 0);
    if (with_title) {
      char *unescaped = replace_all(row->cells.items[1], "\\|", "|");
      char *title = replace_all(unescaped, "<br>", "\n");
      free(unescaped);
      const char *number = item_path + strlen(frame->path) + 1;
      char *deflt = vcat3(stem, " ", number);
      if (title[0] != '\0' && strcmp(title, deflt) != 0) {
        som_map_set(&p->staged.headlines, item_path, title);
      }
      free(deflt);
      free(title);
    }
    char *form_path = vcat3(item_path, "/", form_rel);
    for (size_t c = 0; c < columns_len; c++) {
      char *value = cell_value(row->cells.items[first_column + c], columns[c]);
      if (value[0] != '\0')
        staged_set_form(p, form_path, columns[c]->name, value);
      free(value);
    }
    free(form_path);
    free(item_path);
    free(id);
  }
  free(stem);
  md_table_free(&table);
  free((void *)columns);
  free(form_rel);
}

/* A list container's body: one `refs` or `records` div stands for its items. */
static void finalize_list_body(MdParser *p, MdFrame *frame,
                               const SomMetaNode *list_node) {
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  for (size_t i = 0; i < frame->body.len; i++) {
    const char *line = frame->body.items[i];
    const char *kind = NULL;
    if (spec_markdown_fence_in_fence(&fence) ||
        !match_list_div_open(line, &kind)) {
      spec_markdown_fence_feed(&fence, line);
      continue;
    }
    size_t line_no = frame->line + 1 + i;
    size_t close = frame->body.len;
    for (size_t k = i + 1; k < frame->body.len; k++) {
      if (match_list_div_close(frame->body.items[k])) {
        close = k;
        break;
      }
    }
    if (close == frame->body.len) {
      /* The fence's lines read as text; kept, they are the rejected div
       * (the container's parent holds it, see finalize_frame). */
      char *msg = vcat3("unclosed ", kind, " fence");
      parser_reject(p, line_no, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK, msg,
                    frame->path, frame->body.items, i, frame->body.len);
      free(msg);
      parser_mark_pending(p, frame, i, frame->body.len);
      return;
    }
    int beside_text = 0;
    for (size_t k = 0; k < frame->body.len; k++) {
      if (k >= i && k <= close)
        continue;
      char *t = trim_space(frame->body.items[k]);
      if (t[0] != '\0')
        beside_text = 1;
      free(t);
    }
    MdListState *state = parser_find_list_state(p, frame->path);
    int has_items = state != NULL && state->items.len > 0;
    if (beside_text || has_items) {
      SomBuf msg;
      som_buf_init(&msg);
      som_buf_puts(&msg, "a ");
      som_buf_puts(&msg, kind);
      som_buf_puts(&msg, " div beside ");
      som_buf_puts(&msg, has_items ? "item headings" : "other text");
      som_buf_puts(&msg, " in a list container");
      char *m = som_buf_take(&msg);
      parser_reject(p, line_no, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK, m,
                    frame->path, frame->body.items, i, close + 1);
      free(m);
      for (size_t k = i; k <= close; k++)
        blank_body_line(frame, k);
      parser_mark_pending(p, frame, close + 1, close + 1);
      return;
    }
    char *const *inner = frame->body.items + i + 1;
    size_t inner_len = close - i - 1;
    if (strcmp(kind, "refs") == 0) {
      stage_reference_line(p, frame, list_node, inner, inner_len, i, close);
    } else {
      stage_record_table(p, frame, list_node, inner, inner_len, i, close);
    }
    for (size_t k = i; k <= close; k++)
      blank_body_line(frame, k);
    /* What the div rejected is kept after it. */
    parser_mark_pending(p, frame, close + 1, close + 1);
    return;
  }
}

static int match_layout_header_shaped(const char *line) {
  return match_layout_header(line, 1, NULL);
}

static int match_layout_header_escaped(const char *line) {
  return match_layout_header(line, 2, NULL);
}

/* ---- finalize form ------------------------------------------------------ */

/* finalizeForm: parses an id-bearing `@Form` section's body — `FieldName:`
 * paragraphs and form-table rows bind to the named fields wherever they stand
 * (SOM §11.4); the text that belongs to no field — before the first field, or
 * after a table — is the form's preamble, its own content (rule 7), its parts
 * joined by one blank line. A field given twice keeps its first value. */
static void finalize_form(MdParser *p, MdFrame *frame, const SomMetaNode *node,
                          const char *path) {
  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  const SomFormFieldMeta *current_field = NULL;
  int discard = 0;
  LineVec current;
  lv_init(&current);
  size_t declared_len = 0;
  const SomFormFieldMeta **declared = form_fields_of(node, &declared_len);
  /* The preamble's parts: the text before the first field, and text a table
   * interrupts. */
  LineVec *parts = malloc(sizeof(LineVec));
  size_t parts_len = 1;
  lv_init(&parts[0]);
  size_t base = frame->line + 1;
  /* Rejected blocks go to the preamble at their place (RN-11); a field given
   * twice is kept whole, its label line and continuation. */
  MdKeeper keeper;
  keeper_init(&keeper, frame);
  MdKeptBlock *discarded = NULL;
  size_t discard_start = 0;
  size_t at = 0;

#define FORM_FLUSH()                                                           \
  do {                                                                         \
    if (current_field != NULL && !discard) {                                   \
      char *value = restore_value(current.items, current.len);                 \
      if (current_field->code) {                                               \
        value = decode_code_span(value);                                       \
      } else if (current_field->url) {                                         \
        char *bare = spec_normalize_url_value(value);                          \
        free(value);                                                           \
        value = bare;                                                          \
      }                                                                        \
      if (value[0] != '\0') {                                                  \
        staged_set_form(p, path, current_field->name, value);                  \
      }                                                                        \
      free(value);                                                             \
    }                                                                          \
    if (discard && discarded != NULL) {                                        \
      kept_block_set_lines(discarded, frame->body.items, discard_start, at);   \
      keeper_keep(&keeper, parts_len - 1, parts[parts_len - 1].len,            \
                  discarded);                                                  \
      discarded = NULL;                                                        \
    }                                                                          \
    lv_free(&current);                                                         \
    lv_init(&current);                                                         \
    discard = 0;                                                               \
  } while (0)

  for (size_t i = 0; i < frame->body.len; i++) {
    const char *line = frame->body.items[i];
    at = i;
    keeper_drain(&keeper, i, parts_len - 1, parts[parts_len - 1].len);
    if (!spec_markdown_fence_in_fence(&fence)) {
      int is_section = 0;
      if (match_layout_header(line, 0, &is_section) && !is_section) {
        FORM_FLUSH();
        current_field = NULL;
        parts = realloc(parts, (parts_len + 1) * sizeof(LineVec));
        lv_init(&parts[parts_len++]);
        MdTable table;
        read_table(p, frame->body.items, frame->body.len, i, base, path,
                   &table);
        for (size_t r = 0; r < table.rows_len; r++) {
          stage_row(p, path, declared, declared_len,
                    table.rows[r].cells.items[0], table.rows[r].cells.items[1],
                    base + table.rows[r].index);
        }
        {
          MdBlockList taken;
          parser_take_pending(p, &taken);
          for (size_t k = 0; k < taken.len; k++) {
            keeper_keep(&keeper, parts_len - 1, parts[parts_len - 1].len,
                        taken.items[k]);
          }
          free(taken.items);
        }
        i = table.end - 1;
        md_table_free(&table);
        continue;
      }
      char *label = NULL;
      char *value = NULL;
      if (match_field_label(line, &label, &value)) {
        const SomFormFieldMeta *field = form_field_ci(node, label);
        if (field != NULL) {
          FORM_FLUSH();
          current_field = field;
          discard = given_twice(p, path, field->name, base + i);
          if (discard) {
            discarded =
                p->pending.len > 0 ? p->pending.items[--p->pending.len] : NULL;
            discard_start = i;
          }
          lv_push(&current, value);
          value = NULL;
          spec_markdown_fence_feed(&fence, line);
          free(label);
          continue;
        }
        free(label);
        free(value);
      }
    }
    /* continuation: strip one escape space of a label-shaped line */
    LineVec *target = current_field == NULL ? &parts[parts_len - 1] : &current;
    if (!spec_markdown_fence_in_fence(&fence) &&
        match_continuation_label(line)) {
      lv_push(target, som_strdup(line + 1));
    } else {
      lv_push(target, som_strdup(line));
    }
    spec_markdown_fence_feed(&fence, line);
  }
  at = frame->body.len;
  FORM_FLUSH();
#undef FORM_FLUSH
  keeper_drain(&keeper, at, parts_len - 1, parts[parts_len - 1].len);
  lv_free(&current);
  SomBuf b;
  som_buf_init(&b);
  SomBuf kb;
  som_buf_init(&kb);
  int any_kept = 0;
  for (size_t k = 0; k < parts_len; k++) {
    if (keeper_has(&keeper, k))
      any_kept = 1;
  }
  for (size_t k = 0; k < parts_len; k++) {
    char *v = restore_value(parts[k].items, parts[k].len);
    if (v[0] != '\0') {
      if (b.len > 0)
        som_buf_puts(&b, "\n\n");
      som_buf_puts(&b, v);
    }
    free(v);
    if (any_kept) {
      char *kv = keeper_part_value(&keeper, k, parts[k].items, parts[k].len);
      if (kv[0] != '\0') {
        if (kb.len > 0)
          som_buf_puts(&kb, "\n\n");
        som_buf_puts(&kb, kv);
      }
      free(kv);
    }
    lv_free(&parts[k]);
  }
  free(parts);
  char *preamble = som_buf_take(&b);
  if (preamble[0] != '\0')
    staged_set_content(p, path, preamble);
  free(preamble);
  char *kept = som_buf_take(&kb);
  if (any_kept && kept[0] != '\0')
    som_map_set(&p->kept_content, path, kept);
  free(kept);
  keeper_free(&keeper);
  free((void *)declared);
}

/* ---- finalize body slots ------------------------------------------------ */

/* mdSlotMarkerRE = `^<!-- slot: (\S+) -->$` (SOM §11.6). On match returns an
 * owned copy of the rel (a body slot's path relative to its owner, or `.`). */
static char *match_slot_marker(const char *line) {
  static const char prefix[] = "<!-- slot: ";
  static const char suffix[] = " -->";
  size_t plen = sizeof(prefix) - 1;
  if (strncmp(line, prefix, plen) != 0) {
    return NULL;
  }
  const char *rel = line + plen;
  size_t n = 0;
  while (rel[n] != '\0' && !is_ws(rel[n])) {
    n++;
  }
  if (n == 0 || strcmp(rel + n, suffix) != 0) {
    return NULL;
  }
  return som_strdup_n(rel, n);
}

/* One run of unlabelled body text and the path it binds to. */
typedef struct {
  char *path; /* owned */
  LineVec lines;
} MdTextPart;

typedef struct {
  MdTextPart *items;
  size_t len;
  size_t cap;
} MdTextParts;

/* Opens a new text part targeting `path` (taken over); returns its index. */
static size_t text_parts_open(MdTextParts *v, char *path) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 4;
    v->items = (MdTextPart *)realloc(v->items, v->cap * sizeof(MdTextPart));
  }
  v->items[v->len].path = path;
  lv_init(&v->items[v->len].lines);
  return v->len++;
}

static void text_parts_free(MdTextParts *v) {
  for (size_t i = 0; i < v->len; i++) {
    free(v->items[i].path);
    lv_free(&v->items[i].lines);
  }
  free(v->items);
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}

/* The field `label` (any case) names in the form slots, searched from the
 * current form on and wrapping; writes the slot's index. NULL when none. */
static const SomFormFieldMeta *find_slot_field(MdParser *p,
                                               const NodeRelVec *forms,
                                               const char *label, int *idx) {
  const SomFormFieldMeta *found = NULL;
  char *lower = lower_dup(label);
  for (size_t k = 0; k < forms->len && found == NULL; k++) {
    size_t at = ((size_t)p->current_form_idx + k) % forms->len;
    const SomMetaNode *fn = forms->items[at].node;
    if (fn->form == NULL)
      continue;
    for (size_t fi = 0; fi < fn->form->fields_len; fi++) {
      char *fl = lower_dup(fn->form->fields[fi].name);
      int hit = strcmp(fl, lower) == 0;
      free(fl);
      if (hit) {
        found = &fn->form->fields[fi];
        *idx = (int)at;
        break;
      }
    }
  }
  free(lower);
  return found;
}

/* Binds a heading's body region against the owner's transparent body slots
 * (SOM §11.6): `FieldName:` lines matching a transparent form's fields route
 * to that form (nearest form in slot order, wrapping); a slot marker
 * (`<!-- slot: <rel> -->`) sends the text after it to the named slot — a
 * content slot, a form's preamble, or the owner itself (`.`) — and ends any
 * open field. Unmarked text binds to the first content slot; with no content
 * slot it is a form's preamble (SOM §11.4 rule 7) — the form slot named
 * `content`, else the first form slot. Only an owner with no slot at all takes
 * the text on its own path. In a region with any form, a label-shaped text
 * line has its one escape space stripped. A target opened more than once gets
 * its parts joined by one blank line. */
static void finalize_body_slots(MdParser *p, MdFrame *frame,
                                NodeRelVec *slots) {
  /* form slots (borrowed nodes, copied rels), in slot order */
  NodeRelVec forms;
  nrv_init(&forms);
  for (size_t i = 0; i < slots->len; i++) {
    if (strcmp(slots->items[i].node->kind, SOM_META_KIND_FORM) == 0) {
      nrv_push(&forms, slots->items[i].node, som_strdup(slots->items[i].rel));
    }
  }
  const char *default_rel = default_body_rel(slots);

  SpecMarkdownFenceTracker fence;
  spec_markdown_fence_init(&fence);
  const char *current_field = NULL;
  char *current_form_path = NULL;
  int current_code = 0;
  int have_field = 0;
  int discard = 0;
  LineVec current;
  lv_init(&current);
  MdTextParts parts = {NULL, 0, 0};
  size_t content_part =
      text_parts_open(&parts, strcmp(default_rel, ".") == 0
                                  ? som_strdup(frame->path)
                                  : spec_path_join(frame->path, default_rel));

  p->current_form_idx = 0;
  /* Rejected blocks go to the unlabelled text at their place (RN-11); a
   * field given twice is kept whole, its label line and continuation. */
  MdKeeper keeper;
  keeper_init(&keeper, frame);
  MdKeptBlock *discarded = NULL;
  size_t discard_start = 0;
  size_t at = 0;

#define SLOTS_FLUSH()                                                          \
  do {                                                                         \
    if (have_field && !discard) {                                              \
      char *v = restore_value(current.items, current.len);                     \
      if (current_code) {                                                      \
        v = decode_code_span(v);                                               \
      }                                                                        \
      if (v[0] != '\0') {                                                      \
        staged_set_form(p, current_form_path, current_field, v);               \
      }                                                                        \
      free(v);                                                                 \
    }                                                                          \
    if (discard && discarded != NULL) {                                        \
      kept_block_set_lines(discarded, frame->body.items, discard_start, at);   \
      keeper_keep(&keeper, content_part, parts.items[content_part].lines.len,  \
                  discarded);                                                  \
      discarded = NULL;                                                        \
    }                                                                          \
    lv_free(&current);                                                         \
    lv_init(&current);                                                         \
    discard = 0;                                                               \
  } while (0)

  for (size_t i = 0; i < frame->body.len; i++) {
    const char *line = frame->body.items[i];
    at = i;
    keeper_drain(&keeper, i, content_part, parts.items[content_part].lines.len);
    if (!spec_markdown_fence_in_fence(&fence)) {
      char *rel = match_slot_marker(line);
      if (rel != NULL) {
        int is_owner = strcmp(rel, ".") == 0;
        size_t slot_idx = slots->len;
        for (size_t k = 0; !is_owner && k < slots->len; k++) {
          if (strcmp(slots->items[k].rel, rel) == 0) {
            slot_idx = k;
            break;
          }
        }
        if (is_owner || slot_idx < slots->len) {
          SLOTS_FLUSH();
          have_field = 0;
          current_field = NULL;
          free(current_form_path);
          current_form_path = NULL;
          if (!is_owner && strcmp(slots->items[slot_idx].node->kind,
                                  SOM_META_KIND_FORM) == 0) {
            for (size_t k = 0; k < forms.len; k++) {
              if (strcmp(forms.items[k].rel, rel) == 0) {
                p->current_form_idx = (int)k;
                break;
              }
            }
          }
          content_part = text_parts_open(
              &parts, is_owner ? som_strdup(frame->path)
                               : spec_path_join(frame->path, rel));
          free(rel);
          continue;
        }
        free(rel);
      }
      int is_section = 0;
      if (forms.len > 0 && match_layout_header(line, 0, &is_section) &&
          !is_section) {
        /* A form table ends the open field (SOM §11.4); its rows bind like
         * `Field:` labels, each to the nearest form declaring it. */
        SLOTS_FLUSH();
        have_field = 0;
        current_field = NULL;
        free(current_form_path);
        current_form_path = NULL;
        size_t base = frame->line + 1;
        MdTable table;
        read_table(p, frame->body.items, frame->body.len, i, base, frame->path,
                   &table);
        for (size_t r = 0; r < table.rows_len; r++) {
          const char *row_label = table.rows[r].cells.items[0];
          int hit_idx = -1;
          const SomFormFieldMeta *hit =
              find_slot_field(p, &forms, row_label, &hit_idx);
          size_t row_line = base + table.rows[r].index;
          if (hit == NULL) {
            char *msg =
                vcat3("row \"", row_label, "\" names no field of this form");
            MdKeptBlock *kb =
                parser_reject(p, row_line, SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                              msg, frame->path, frame->body.items,
                              table.rows[r].index, table.rows[r].index + 1);
            SomStrList names;
            som_strlist_init(&names);
            for (size_t fs = 0; fs < forms.len; fs++) {
              const SomMetaNode *fn = forms.items[fs].node;
              for (size_t fi = 0; fn->form != NULL && fi < fn->form->fields_len;
                   fi++) {
                som_strlist_push_copy(&names, fn->form->fields[fi].name);
              }
            }
            kb->field = near_miss(row_label, (const char *const *)names.items,
                                  names.len);
            som_strlist_free(&names);
            free(msg);
            continue;
          }
          p->current_form_idx = hit_idx;
          char *form_path =
              spec_path_join(frame->path, forms.items[hit_idx].rel);
          stage_row(p, form_path, &hit, 1, row_label,
                    table.rows[r].cells.items[1], row_line);
          free(form_path);
        }
        /* What the table rejected is kept where the table stood. */
        {
          MdBlockList taken;
          parser_take_pending(p, &taken);
          for (size_t k = 0; k < taken.len; k++) {
            keeper_keep(&keeper, content_part,
                        parts.items[content_part].lines.len, taken.items[k]);
          }
          free(taken.items);
        }
        i = table.end - 1;
        md_table_free(&table);
        continue;
      }
      char *label = NULL;
      char *value = NULL;
      if (match_field_label(line, &label, &value)) {
        /* find field across form slots, wrapping from current_form_idx */
        int found_idx = -1;
        const SomFormFieldMeta *found_field = NULL;
        char *lower = lower_dup(label);
        for (size_t k = 0; k < forms.len; k++) {
          size_t idx = ((size_t)p->current_form_idx + k) % forms.len;
          const SomMetaNode *fn = forms.items[idx].node;
          if (fn->form == NULL) {
            continue;
          }
          for (size_t fi = 0; fi < fn->form->fields_len; fi++) {
            char *fl = lower_dup(fn->form->fields[fi].name);
            int hit = strcmp(fl, lower) == 0;
            free(fl);
            if (hit) {
              found_idx = (int)idx;
              found_field = &fn->form->fields[fi];
              break;
            }
          }
          if (found_idx >= 0) {
            break;
          }
        }
        free(lower);
        if (found_idx >= 0) {
          SLOTS_FLUSH();
          p->current_form_idx = found_idx;
          have_field = 1;
          current_field = found_field->name;
          current_code = found_field->code;
          free(current_form_path);
          current_form_path =
              spec_path_join(frame->path, forms.items[found_idx].rel);
          discard = given_twice(p, current_form_path, current_field,
                                frame->line + 1 + i);
          if (discard) {
            discarded =
                p->pending.len > 0 ? p->pending.items[--p->pending.len] : NULL;
            discard_start = i;
          }
          lv_push(&current, value);
          value = NULL;
          spec_markdown_fence_feed(&fence, line);
          free(label);
          continue;
        }
        free(label);
        free(value);
      }
    }
    /* In a region with forms every label-shaped text line carries the one
     * escape space the emitter adds (SOM §11.4 rule 3); strip it. */
    const char *text = line;
    if (!spec_markdown_fence_in_fence(&fence) && forms.len > 0 &&
        match_continuation_label(line)) {
      text = line + 1;
    }
    if (have_field) {
      lv_push(&current, som_strdup(text));
    } else {
      lv_push(&parts.items[content_part].lines, som_strdup(text));
    }
    spec_markdown_fence_feed(&fence, line);
  }
  at = frame->body.len;
  SLOTS_FLUSH();
#undef SLOTS_FLUSH
  keeper_drain(&keeper, at, content_part, parts.items[content_part].lines.len);

  /* one value per target path, in the order the targets were first opened */
  for (size_t i = 0; i < parts.len; i++) {
    int seen = 0;
    for (size_t k = 0; k < i && !seen; k++) {
      seen = strcmp(parts.items[k].path, parts.items[i].path) == 0;
    }
    if (seen) {
      continue;
    }
    SomBuf b;
    som_buf_init(&b);
    for (size_t k = i; k < parts.len; k++) {
      if (strcmp(parts.items[k].path, parts.items[i].path) != 0) {
        continue;
      }
      char *v =
          restore_value(parts.items[k].lines.items, parts.items[k].lines.len);
      if (v[0] != '\0') {
        if (b.len > 0) {
          som_buf_puts(&b, "\n\n");
        }
        som_buf_puts(&b, v);
      }
      free(v);
    }
    char *value = som_buf_take(&b);
    if (value[0] != '\0') {
      staged_set_content(p, parts.items[i].path, value);
    }
    free(value);
    /* The same target's value with the kept divs written in (RN-11). */
    int any_kept = 0;
    for (size_t k = i; k < parts.len; k++) {
      if (strcmp(parts.items[k].path, parts.items[i].path) == 0 &&
          keeper_has(&keeper, k)) {
        any_kept = 1;
      }
    }
    if (any_kept) {
      SomBuf kb;
      som_buf_init(&kb);
      for (size_t k = i; k < parts.len; k++) {
        if (strcmp(parts.items[k].path, parts.items[i].path) != 0)
          continue;
        char *kv = keeper_part_value(&keeper, k, parts.items[k].lines.items,
                                     parts.items[k].lines.len);
        if (kv[0] != '\0') {
          if (kb.len > 0)
            som_buf_puts(&kb, "\n\n");
          som_buf_puts(&kb, kv);
        }
        free(kv);
      }
      char *kept = som_buf_take(&kb);
      if (kept[0] != '\0')
        som_map_set(&p->kept_content, parts.items[i].path, kept);
      free(kept);
    }
  }
  keeper_free(&keeper);
  lv_free(&current);
  text_parts_free(&parts);
  free(current_form_path);
  nrv_free(&forms);
}

/* ---- finalize frame ----------------------------------------------------- */

/* Whether a frame of `node` passes its rejected blocks to its parent: a list
 * container, which holds no text, and a scalar or enum value, whose text is a
 * typed value (RN-11). */
static int kept_in_parent(const SomMetaNode *node) {
  return node != NULL && (strcmp(node->kind, SOM_META_KIND_LIST) == 0 ||
                          strcmp(node->kind, SOM_META_KIND_SCALAR) == 0 ||
                          strcmp(node->kind, SOM_META_KIND_ENUM_VALUE) == 0);
}

/* An ignored frame's heading and body, with its ignored children's blocks
 * after it, go to the text of the nearest section above it that was read,
 * after that section's own text (RN-11); with none above nothing holds them
 * and only the report remains. The frame is already off the stack. */
static void keep_ignored(MdParser *p, MdFrame *frame) {
  const SpecMarkdownRejection *own = NULL;
  for (size_t i = p->rejections_len; i-- > 0;) {
    if (p->rejections[i].line == frame->line) {
      own = &p->rejections[i];
      break;
    }
  }
  MdBlockList blocks = {NULL, 0, 0};
  if (own != NULL) {
    MdKeptBlock *b = kept_block_new(p, own->line, own->reason, own->message);
    if (p->src != NULL && frame->line >= 1 && frame->line <= p->src->len) {
      lv_push(&b->lines, som_strdup(p->src->items[frame->line - 1]));
    }
    for (size_t k = 0; k < frame->body.len; k++) {
      lv_push(&b->lines, som_strdup(frame->body.items[k]));
    }
    block_list_push(&blocks, b);
  }
  for (size_t k = 0; k < frame->deferred.len; k++) {
    block_list_push(&blocks, frame->deferred.items[k]);
  }
  if (p->stack_len > 0 && blocks.len > 0) {
    MdFrame *parent = &p->stack[p->stack_len - 1];
    for (size_t k = 0; k < blocks.len; k++) {
      if (parent->ignored) {
        block_list_push(&parent->deferred, blocks.items[k]);
      } else {
        frame_keep(parent, parent->body.len, blocks.items[k], parent->body.len);
      }
    }
  }
  free(blocks.items);
}

/* The navigation of the root `path` lies in, for its markable places; one per
 * root parsed. NULL when the root is unknown. */
static MdNav *parser_nav_for(MdParser *p, const char *path) {
  const char *slash = strchr(path, '/');
  size_t n = slash != NULL ? (size_t)(slash - path) : strlen(path);
  const SpecModel *model = p->codec->model;
  const SpecRoot *root = NULL;
  for (size_t i = 0; i < model->roots_len && root == NULL; i++) {
    const SpecRoot *r = &model->roots[i];
    const char *id = r->section_id[0] != '\0' ? r->section_id : r->type;
    if (strlen(id) == n && strncmp(id, path, n) == 0)
      root = r;
  }
  if (root == NULL)
    return NULL;
  for (size_t i = 0; i < p->navs_len; i++) {
    if (strcmp(p->nav_roots[i]->type, root->type) == 0)
      return p->navs[i];
  }
  char *err = NULL;
  SomMetaTree *tree = codec_tree_for(p->codec, root->type, &err);
  free(err);
  if (tree == NULL)
    return NULL;
  p->navs = realloc(p->navs, (p->navs_len + 1) * sizeof(MdNav *));
  p->nav_roots = realloc(p->nav_roots, (p->navs_len + 1) * sizeof(SpecRoot *));
  p->navs[p->navs_len] = spec_mdi_nav_new(model, root, tree);
  p->nav_roots[p->navs_len] = root;
  return p->navs[p->navs_len++];
}

/* Removes the `linked` marker (SOM §11.11): the first paragraph of the body
 * of a markable heading when it is one `linked` span. Its lines are blanked,
 * not removed, so the body indices kept blocks refer to hold. */
static void strip_linked_marker(MdParser *p, MdFrame *frame) {
  MdNav *nav = parser_nav_for(p, frame->path);
  if (nav == NULL || !spec_mdi_nav_markable(nav, p->codec, frame->path))
    return;
  LineVec *body = &frame->body;
  size_t k = 0;
  while (k < body->len && trim_is_blank(body->items[k]))
    k++;
  size_t end = k;
  while (end < body->len && !trim_is_blank(body->items[end]))
    end++;
  if (end == k)
    return;
  SomBuf para;
  som_buf_init(&para);
  for (size_t i = k; i < end; i++) {
    if (i > k)
      som_buf_putc(&para, '\n');
    som_buf_puts(&para, body->items[i]);
  }
  char *text = som_buf_take(&para);
  int linked = spec_mdi_is_linked_paragraph(text);
  free(text);
  if (!linked)
    return;
  for (size_t i = k; i < end; i++)
    body->items[i][0] = '\0';
}

/* Removes a generated part (SOM §11.12): the first block of a generated
 * place's body, after its marker, when it is a `derived` block. Its lines are
 * blanked, as the marker's are. */
static void strip_generated(MdParser *p, MdFrame *frame) {
  MdNav *nav = parser_nav_for(p, frame->path);
  if (nav == NULL || !spec_mdi_is_generated_place(nav, p->codec, frame->path)) {
    return;
  }
  LineVec *body = &frame->body;
  size_t k = 0;
  while (k < body->len && trim_is_blank(body->items[k]))
    k++;
  if (k >= body->len || !spec_mdi_opens_derived(body->items[k]))
    return;
  size_t end = k + 1;
  while (end < body->len &&
         !spec_mdi_closes_derived(body->items[k], body->items[end])) {
    end++;
  }
  if (end >= body->len)
    return; /* unclosed: the value's, reported there */
  for (size_t i = k + 1; i <= end; i++)
    body->items[i][0] = '\0';
  body->items[k][0] = '\0';
  frame->generated = 1;
}

static void finalize_frame(MdParser *p, MdFrame *frame) {
  if (frame->ignored) {
    keep_ignored(p, frame);
    return;
  }
  /* A scalar list item's frame has no node; it is markable all the same. */
  strip_linked_marker(p, frame);
  strip_generated(p, frame);
  const SomMetaNode *node = frame->node;
  if (node != NULL && strcmp(node->kind, SOM_META_KIND_FORM) == 0) {
    finalize_form(p, frame, node, frame->path);
    return;
  }
  /* The reading view (SOM §11.5): a list container's refs / records div, a
   * section's section tables. */
  if (node != NULL && strcmp(node->kind, SOM_META_KIND_LIST) == 0) {
    finalize_list_body(p, frame, node);
  } else if (node != NULL && (strcmp(node->kind, SOM_META_KIND_SECTION) == 0 ||
                              strcmp(node->kind, SOM_META_KIND_COMPLEX) == 0)) {
    extract_section_tables(p, frame, node);
  }
  NodeRelVec slots;
  nrv_init(&slots);
  if (node != NULL) {
    body_slots(p->codec, node, &slots);
  }
  if (slots.len == 0) {
    char *value = restore_value(frame->body.items, frame->body.len);
    if (frame->kept_len > 0) {
      unsigned char *replaced = calloc(frame->body.len + 1, 1);
      for (size_t m = 0; m < frame->kept_len; m++) {
        for (size_t k = frame->kept[m].at;
             k < frame->kept[m].end && k < frame->body.len; k++) {
          replaced[k] = 1;
        }
      }
      MdFrame *parent = p->stack_len > 0 ? &p->stack[p->stack_len - 1] : NULL;
      if (kept_in_parent(node) && parent != NULL) {
        /* A list container (no text of its own, SOM §11.5) or a typed value
         * has no place for a block: its parent takes them, after its own text
         * (RN-11); the lines they replace leave this frame's text. */
        LineVec merged;
        kept_merge(frame->body.items, frame->body.len, NULL, 0, replaced,
                   &merged);
        char *own = restore_value(merged.items, merged.len);
        lv_free(&merged);
        if (strcmp(own, value) != 0)
          som_map_set(&p->kept_content, frame->path, own);
        free(own);
        for (size_t m = 0; m < frame->kept_len; m++) {
          frame_keep(parent, parent->body.len, frame->kept[m].block,
                     parent->body.len);
        }
      } else {
        MdInserts ins = {NULL, 0, 0};
        for (size_t m = 0; m < frame->kept_len; m++) {
          inserts_add(&ins, 0, frame->kept[m].at, frame->kept[m].block);
        }
        LineVec merged;
        kept_merge(frame->body.items, frame->body.len, &ins, 0, replaced,
                   &merged);
        char *kept = restore_value(merged.items, merged.len);
        lv_free(&merged);
        if (kept[0] != '\0')
          som_map_set(&p->kept_content, frame->path, kept);
        free(kept);
        inserts_free(&ins);
      }
      free(replaced);
    }
    if (value[0] != '\0') {
      staged_set_content(p, frame->path, value);
    } else if (!frame->generated && node != NULL && is_value_leaf(node->kind)) {
      parser_push_rejection(p, frame->line, SPEC_MARKDOWN_REJECT_MISSING_VALUE,
                            "no value text under this section heading",
                            frame->path);
    }
    free(value);
    nrv_free(&slots);
    return;
  }
  finalize_body_slots(p, frame, &slots);
  nrv_free(&slots);
}

/* ---- stack management --------------------------------------------------- */

static void frame_free(MdFrame *f) {
  free(f->path);
  lv_free(&f->body);
  free(f->kept);
  free(f->deferred.items);
  free(f->anchor_scope);
  free(f->anchor_section);
}

static void parser_push_frame(MdParser *p, int level, const SomMetaNode *node,
                              char *path, size_t line, int ignored) {
  if (p->stack_len == p->stack_cap) {
    p->stack_cap = p->stack_cap ? p->stack_cap * 2 : 8;
    p->stack = (MdFrame *)realloc(p->stack, p->stack_cap * sizeof(MdFrame));
  }
  MdFrame *f = &p->stack[p->stack_len++];
  f->level = level;
  f->node = node;
  f->path = path;
  f->line = line;
  f->ignored = ignored;
  lv_init(&f->body);
  f->kept = NULL;
  f->kept_len = 0;
  f->kept_cap = 0;
  f->deferred.items = NULL;
  f->deferred.len = 0;
  f->deferred.cap = 0;
  f->anchor_scope = NULL;
  f->anchor_section = NULL;
  f->generated = 0;
}

static void parser_finalize_top(MdParser *p) {
  MdFrame top = p->stack[--p->stack_len];
  finalize_frame(p, &top);
  frame_free(&top);
}

static void parser_close_to(MdParser *p, int level) {
  while (p->stack_len > 0 && p->stack[p->stack_len - 1].level >= level) {
    parser_finalize_top(p);
  }
}

/* ---- open item ---------------------------------------------------------- */

/* Opens item `n` (or, without `has_n`, the next free one) of the list at
 * `list_path`, staging its stored id, title and codeSpec; pushes its frame
 * when `push` (a heading's item) and returns its path (owned). */
static char *parser_open_item(MdParser *p, int level, const char *list_path,
                              const SomMetaNode *list_node, long long n,
                              const char *stored_id, int has_n,
                              const char *title, const char *code_spec,
                              size_t line, int push) {
  MdListState *state = parser_list_state(p, list_path);
  long long number = n;
  if (!has_n) {
    number = state->max_n + 1;
  }
  if (number > state->max_n) {
    state->max_n = number;
  }
  char *num = itoa_dup(number);
  char *item_path = vcat3(list_path, "-", num);
  som_strlist_push_copy(&state->items, item_path);
  /* A stored id is staged for an anonymous next item and for a numbered
     `@SectionIdPattern` id (copied — the map owns its strings); the
     `<member>-<n>` fallback passes "" and stores nothing. */
  if (!has_n || (stored_id != NULL && stored_id[0] != '\0')) {
    som_map_set(&state->ids, item_path, stored_id != NULL ? stored_id : "");
  }
  /* SOM §11.7: stage the heading title as a stored headline only when it
     differs from the effective default "<stem> <n>". */
  if (title != NULL && title[0] != '\0') {
    char *stem = md_item_stem_of(list_node);
    char *deflt = vcat3(stem, " ", num);
    if (strcmp(title, deflt) != 0) {
      som_map_set(&p->staged.headlines, item_path, title);
    }
    free(deflt);
    free(stem);
  }
  /* codespecs_mapping.md §9.2: stage the item codeSpec mapping whenever present
   * (no default). */
  if (code_spec != NULL && code_spec[0] != '\0') {
    som_map_set(&p->staged.code_specs, item_path, code_spec);
  }
  /* SOM §11.2: `units` is staged exactly like codeSpec. */
  if (p->heading_units != NULL && p->heading_units[0] != '\0') {
    som_map_set(&p->staged.units, item_path, p->heading_units);
  }
  /* SOM §11.2: `changes` is staged exactly like units. */
  if (p->heading_changes != NULL && p->heading_changes[0] != '\0') {
    som_map_set(&p->staged.changes, item_path, p->heading_changes);
  }
  free(num);
  if (push) {
    parser_push_frame(p, level, list_node->element_node, som_strdup(item_path),
                      line, 0);
  }
  return item_path;
}

/* Anonymous member id: `^<member>-([0-9]+)$`. Writes `*num` on match. */
static int anon_member_match(const char *member, const char *id,
                             long long *num) {
  size_t ml = strlen(member);
  if (strncmp(id, member, ml) != 0 || id[ml] != '-') {
    return 0;
  }
  const char *tail = id + ml + 1;
  if (!som_is_all_digits(tail)) {
    return 0;
  }
  return som_parse_i64(tail, num);
}

/* ---- open heading ------------------------------------------------------- */

static void parser_open_root(MdParser *p, int level, const char *id,
                             const char *title, const char *code_spec,
                             size_t line);

/* Opens a list-item frame under a `-LST` container frame (SOM §11.2). The
   heading `id` is matched positionally against the container's list: the
   `<member>-<n>` fallback id (positional, nothing stored), or — for any other
   id, a pattern-numbered one (`GOAL-ITEM-3`) included — the next item
   carrying the stored id (its path is its position). */
static void parser_open_item_heading(MdParser *p, int level,
                                     const char *list_path,
                                     const SomMetaNode *list_node,
                                     const char *id, const char *title,
                                     const char *code_spec, size_t line) {
  long long n = 0;
  int has_n = 0;
  const char *stored = "";
  item_identity(list_node, id, &n, &has_n, &stored);
  free(parser_open_item(p, level, list_path, list_node, n, stored, has_n, title,
                        code_spec, line, 1));
}

/* The anchor of heading `id` below a frame with anchor `scope` and section
 * `section`, and the scope its own frame carries (`_qualifyAnchor`, SOM
 * §11.2): a list container keeps the scope, a list item adds its id to it, a
 * `@SameAs` copy starts one from the section, anything else adds its id when
 * there is a scope. Both owned; `*new_scope` may be NULL. */
static char *join_scope(const char *scope, const char *id) {
  if (scope == NULL || scope[0] == '\0')
    return som_strdup(id);
  return vcat3(scope, "/", id);
}

static void qualify_anchor(const char *scope, const char *section,
                           const char *id, int container, int item, int copy,
                           char **anchor, char **new_scope) {
  if (container) {
    *anchor = join_scope(scope, id);
    *new_scope = scope != NULL ? som_strdup(scope) : NULL;
    return;
  }
  if (item) {
    *anchor = join_scope(scope, id);
    *new_scope = join_scope(scope, id);
    return;
  }
  if (copy) {
    const char *from = scope != NULL ? scope : section;
    *anchor = join_scope(from, id);
    *new_scope = join_scope(from, id);
    return;
  }
  *anchor = join_scope(scope, id);
  *new_scope = scope != NULL ? join_scope(scope, id) : NULL;
}

/* Whether `n` is a `@SameAs` copy: its member carries the annotation. */
static int is_copy_node(const MdCodec *c, const SomMetaNode *n) {
  if (n->member_name[0] == '\0' || n->parent == NULL)
    return 0;
  const SpecClass *cls =
      spec_model_class_named(c->model, n->parent->class_name);
  if (cls == NULL)
    return 0;
  const SpecField *f = spec_class_field_named(cls, n->member_name);
  return f != NULL && spec_annotations_named(&f->annotations, "SameAs") != NULL;
}

/* A heading's title read from its `rest` with the renderer's anchor removed:
 * `<a id="ID"></a>` for its section id `id` or for its qualified `anchor`
 * (DI-3, SOM §11.2), then `<br>` read as a line break. Owned. */
static char *heading_title_with(const char *rest, const char *id,
                                const char *anchor) {
  char *trimmed = trim_space(rest);
  char *hid = NULL, *region = NULL, *title = NULL;
  if (!match_headline_comment(trimmed, &hid, &region, &title)) {
    free(trimmed);
    return som_strdup("");
  }
  free(trimmed);
  free(hid);
  free(region);
  const char *t = title;
  const char *ids[2] = {id, anchor};
  for (int k = 0; k < 2; k++) {
    if (ids[k] == NULL)
      continue;
    char *a = vcat3("<a id=\"", ids[k], "\"></a>");
    size_t al = strlen(a);
    int hit = strncmp(t, a, al) == 0;
    free(a);
    if (hit) {
      t += al;
      while (*t != '\0' && is_ws(*t))
        t++;
      break;
    }
  }
  char *out = replace_all(t, "<br>", "\n");
  free(title);
  return out;
}

static void parser_open_heading(MdParser *p, int level, const char *rest,
                                size_t line) {
  char *trimmed = trim_space(rest);
  char *id = NULL;
  char *region = NULL;
  char *title = NULL;
  int matched = match_headline_comment(trimmed, &id, &region, &title);
  if (!matched) {
    parser_push_rejection(p, line, SPEC_MARKDOWN_REJECT_MALFORMED_HEADING,
                          "heading carries no <!--[SECTION-ID]--> headline "
                          "comment",
                          trimmed);
    parser_push_frame(p, level, NULL, som_strdup(""), line, 1);
    free(trimmed);
    return;
  }
  free(trimmed);
  /* Reading view (DI-3): an anchor equal to the section id after the id
   * comment is the renderer's, not part of the title. */
  {
    char *anchor = vcat3("<a id=\"", id, "\"></a>");
    size_t al = strlen(anchor);
    if (strncmp(title, anchor, al) == 0) {
      const char *rest_title = title + al;
      while (*rest_title != '\0' && is_ws(*rest_title))
        rest_title++;
      char *t = som_strdup(rest_title);
      free(title);
      title = t;
    }
    free(anchor);
  }
  /* A heading is one line: `<br>` in its title is a stored line break. */
  {
    char *t = title;
    char *w = title;
    while (*t != '\0') {
      if (strncmp(t, "<br>", 4) == 0) {
        *w++ = '\n';
        t += 4;
      } else {
        *w++ = *t++;
      }
    }
    *w = '\0';
  }
  /* codespecs_mapping.md §9.2: the optional key=value region (group 2) carries
   * the codeSpec. */
  char *code_spec = spec_markdown_code_spec_of(region);
  /* SOM §11.2: the same region may carry the section's `units`. */
  char *units = spec_markdown_units_of(region);
  /* SOM §11.2: and the heading change ids, staged with the path the heading
   * opens. */
  char *changes = spec_markdown_changes_of(region);
  free(region);
  p->heading_units = units;
  p->heading_changes = changes;

  if (p->stack_len == 0) {
    parser_open_root(p, level, id, title, code_spec, line);
    free(id);
    free(title);
    free(code_spec);
    p->heading_units = NULL;
    free(units);
    p->heading_changes = NULL;
    free(changes);
    return;
  }

  MdFrame *parent = &p->stack[p->stack_len - 1];
  if (parent->ignored) {
    parser_push_rejection(p, line, SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION,
                          "section nested under an unresolvable parent", id);
    parser_push_frame(p, level, NULL, som_strdup(""), line, 1);
    free(id);
    free(title);
    free(code_spec);
    p->heading_units = NULL;
    free(units);
    p->heading_changes = NULL;
    free(changes);
    return;
  }
  const SomMetaNode *p_node = parent->node;
  if (p_node == NULL || is_value_leaf(p_node->kind)) {
    parser_push_rejection(p, line, SPEC_MARKDOWN_REJECT_KIND_MISMATCH,
                          "child heading under a value-leaf or form section",
                          id);
    parser_push_frame(p, level, NULL, som_strdup(""), line, 1);
    free(id);
    free(title);
    free(code_spec);
    p->heading_units = NULL;
    free(units);
    p->heading_changes = NULL;
    free(changes);
    return;
  }

  char *parent_path = som_strdup(parent->path); /* stable across pushes */

  /* 1. Under a `-LST` container frame (SOM §11.2), every child heading is one
     of that list's items — resolved positionally, not by the schema tree. */
  if (strcmp(p_node->kind, SOM_META_KIND_LIST) == 0) {
    char *anchor = NULL, *scope = NULL;
    qualify_anchor(parent->anchor_scope, parent->anchor_section, id, 0, 1, 0,
                   &anchor, &scope);
    char *item_title = heading_title_with(rest, id, anchor);
    parser_open_item_heading(p, level, parent_path, p_node, id, item_title,
                             code_spec, line);
    MdFrame *last = &p->stack[p->stack_len - 1];
    last->anchor_scope = scope;
    last->anchor_section = som_strdup(id);
    free(item_title);
    free(anchor);
    free(parent_path);
    free(id);
    free(title);
    free(code_spec);
    p->heading_units = NULL;
    free(units);
    p->heading_changes = NULL;
    free(changes);
    return;
  }

  /* 2. A regular (non-list) or list-**container** effective child whose heading
     id matches. A list heads its `-LST` container here; its items are resolved
     above once the container frame is open. */
  NodeRelVec eff;
  effective_children(p->codec, p_node, &eff);
  int handled = 0;
  for (size_t i = 0; i < eff.len; i++) {
    const SomMetaNode *en = eff.items[i].node;
    char *hid = heading_id_of(p->codec, en);
    int hit = strcmp(hid, id) == 0;
    free(hid);
    if (hit) {
      char *path = spec_path_join(parent_path, eff.items[i].rel);
      int container = strcmp(en->kind, SOM_META_KIND_LIST) == 0;
      char *anchor = NULL, *scope = NULL;
      qualify_anchor(parent->anchor_scope, parent->anchor_section, id,
                     container, 0, !container && is_copy_node(p->codec, en),
                     &anchor, &scope);
      char *child_title = heading_title_with(rest, id, anchor);
      char *section = container ? (parent->anchor_section != NULL
                                       ? som_strdup(parent->anchor_section)
                                       : NULL)
                                : som_strdup(id);
      /* SOM §11.7: stage the heading title as a stored headline only when it
         differs from the derived default title of this node. */
      if (child_title[0] != '\0') {
        char *deflt = md_title_of(en);
        if (strcmp(child_title, deflt) != 0) {
          som_map_set(&p->staged.headlines, path, child_title);
        }
        free(deflt);
      }
      free(child_title);
      free(anchor);
      /* codespecs_mapping.md §9.2: stage the codeSpec mapping whenever present
       * (no default). */
      if (code_spec[0] != '\0') {
        som_map_set(&p->staged.code_specs, path, code_spec);
      }
      /* SOM §11.2: `units` is staged exactly like codeSpec. */
      if (p->heading_units != NULL && p->heading_units[0] != '\0') {
        som_map_set(&p->staged.units, path, p->heading_units);
      }
      /* SOM §11.2: `changes` is staged exactly like units. */
      if (p->heading_changes != NULL && p->heading_changes[0] != '\0') {
        som_map_set(&p->staged.changes, path, p->heading_changes);
      }
      parser_push_frame(p, level, en, path, line, 0);
      p->stack[p->stack_len - 1].anchor_scope = scope;
      p->stack[p->stack_len - 1].anchor_section = section;
      handled = 1;
      break;
    }
  }
  if (handled) {
    nrv_free(&eff);
    free(parent_path);
    free(id);
    free(title);
    free(code_spec);
    p->heading_units = NULL;
    free(units);
    p->heading_changes = NULL;
    free(changes);
    return;
  }

  if (!handled) {
    char *msg = vcat3("section id does not resolve against the schema tree at "
                      "this position (under \"",
                      parent_path, "\")");
    parser_push_rejection(p, line, SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION, msg,
                          id);
    free(msg);
    parser_push_frame(p, level, NULL, som_strdup(""), line, 1);
  }
  nrv_free(&eff);
  free(parent_path);
  free(id);
  free(title);
  free(code_spec);
  p->heading_units = NULL;
  free(units);
    p->heading_changes = NULL;
    free(changes);
}

static void parser_open_root(MdParser *p, int level, const char *id,
                             const char *title, const char *code_spec,
                             size_t line) {
  const SpecModel *model = p->codec->model;
  for (size_t i = 0; i < model->roots_len; i++) {
    const SpecRoot *root = &model->roots[i];
    const char *seg =
        root->section_id[0] != '\0' ? root->section_id : root->type;
    if (strcmp(seg, id) == 0) {
      char *err = NULL;
      SomMetaTree *tree = codec_tree_for(p->codec, root->type, &err);
      if (tree == NULL) {
        free(err);
        break;
      }
      root_prefix_insert(p, seg);
      /* SOM §11.7: stage the root heading title as a stored headline only
         when it differs from the effective default (YRD4: `@Headline`
         default, else the root's declared title). */
      const char *root_default =
          tree->root->headline[0] != '\0' ? tree->root->headline : root->title;
      if (title != NULL && title[0] != '\0' &&
          strcmp(title, root_default) != 0) {
        som_map_set(&p->staged.headlines, seg, title);
      }
      /* codespecs_mapping.md §9.2: stage the root codeSpec mapping whenever
       * present. */
      if (code_spec != NULL && code_spec[0] != '\0') {
        som_map_set(&p->staged.code_specs, seg, code_spec);
      }
      /* SOM §11.2: `units` is staged exactly like codeSpec. */
      if (p->heading_units != NULL && p->heading_units[0] != '\0') {
        som_map_set(&p->staged.units, seg, p->heading_units);
      }
      /* SOM §11.2: `changes` is staged exactly like units. */
      if (p->heading_changes != NULL && p->heading_changes[0] != '\0') {
        som_map_set(&p->staged.changes, seg, p->heading_changes);
      }
      parser_push_frame(p, level, tree->root, som_strdup(seg), line, 0);
      p->stack[p->stack_len - 1].anchor_section = som_strdup(seg);
      /* Text before the root heading is kept at the start of its text. */
      for (size_t k = 0; k < p->orphans.len; k++) {
        frame_keep(&p->stack[p->stack_len - 1], 0, p->orphans.items[k], 0);
      }
      p->orphans.len = 0;
      return;
    }
  }
  /* unknown root */
  SomBuf known;
  som_buf_init(&known);
  for (size_t i = 0; i < model->roots_len; i++) {
    const SpecRoot *r = &model->roots[i];
    const char *seg = r->section_id[0] != '\0' ? r->section_id : r->type;
    if (i > 0) {
      som_buf_puts(&known, ", ");
    }
    som_buf_puts(&known, seg);
  }
  char *known_str = som_buf_take(&known);
  char *msg =
      vcat3("no document root with this section id (known: ", known_str, ")");
  parser_push_rejection(p, line, SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION, msg, id);
  free(msg);
  free(known_str);
  parser_push_frame(p, level, NULL, som_strdup(""), line, 1);
}

/* ---- lists → DocumentJson ----------------------------------------------- */

static void parser_emit_lists(MdParser *p) {
  for (size_t i = 0; i < p->lists_len; i++) {
    MdListState *s = &p->lists[i];
    DocListEntry *e = document_json_list_entry(&p->staged, s->list_path);
    e->seq = s->max_n;
    som_strlist_copy(&e->items, &s->items);
    if (s->ids.len > 0) {
      for (size_t j = 0; j < s->ids.len; j++) {
        som_map_set(&e->ids, s->ids.entries[j].key, s->ids.entries[j].val);
      }
    }
  }
}

/* ---- run ---------------------------------------------------------------- */

void spec_markdown_parse(const SpecModel *model, const char *text,
                         SpecMarkdownResult *out) {
  document_json_init(&out->staged);
  out->rejections = NULL;
  out->rejections_len = 0;
  out->rejections_cap = 0;
  som_strlist_init(&out->root_prefixes);
  som_map_init(&out->kept_content);

  MdCodec codec;
  codec_init(&codec, model, NULL);

  MdParser p;
  p.codec = &codec;
  document_json_init(&p.staged);
  p.rejections = NULL;
  p.rejections_len = 0;
  p.rejections_cap = 0;
  som_strlist_init(&p.root_prefixes);
  p.lists = NULL;
  p.lists_len = 0;
  p.lists_cap = 0;
  p.stack = NULL;
  p.stack_len = 0;
  p.stack_cap = 0;
  spec_markdown_fence_init(&p.fence);
  p.current_form_idx = 0;
  p.heading_units = NULL;
  p.heading_changes = NULL;
  som_map_init(&p.given);
  p.src = NULL;
  p.all_blocks = NULL;
  p.all_blocks_len = 0;
  p.all_blocks_cap = 0;
  p.pending.items = NULL;
  p.pending.len = 0;
  p.pending.cap = 0;
  p.orphans.items = NULL;
  p.orphans.len = 0;
  p.orphans.cap = 0;
  som_map_init(&p.kept_content);
  p.navs = NULL;
  p.nav_roots = NULL;
  p.navs_len = 0;

  LineVec lines;
  split_lines(text, &lines);
  p.src = &lines;
  char *readable_header = NULL;

  for (size_t i = 0; i < lines.len; i++) {
    const char *raw = lines.items[i];
    size_t line_no = i + 1;
    char *trimmed = strip_trailing_ws(raw);

    if (!spec_markdown_fence_in_fence(&p.fence)) {
      if (p.stack_len == 0 && is_docspec_comment(trimmed)) {
        free(trimmed);
        continue; /* SOM §11.1 header */
      }
      if (p.stack_len == 0 && readable_header == NULL &&
          spec_markdown_is_readable_comment(trimmed)) {
        readable_header = trimmed; /* SOM §11.1 readable header — skipped. */
        continue;
      }
      if (p.stack_len == 0 && spec_markdown_is_lint_comment(trimmed)) {
        free(trimmed);
        continue; /* SOM §11.1 lint scope — skipped. */
      }
      if (readable_header != NULL &&
          strcmp(trimmed, SPEC_MARKDOWN_APPENDIX_MARKER) == 0) {
        free(trimmed);
        break; /* A stripped rendition's appendix is not the document. */
      }
      int level = 0;
      char *rest = NULL;
      if (match_heading_line(trimmed, &level, &rest)) {
        parser_close_to(&p, level);
        parser_open_heading(&p, level, rest, line_no);
        free(rest);
        free(trimmed);
        continue;
      }
      if (spec_markdown_heading_div(trimmed, &level, &rest)) {
        parser_close_to(&p, level);
        parser_open_heading(&p, level, rest, line_no);
        free(rest);
        free(trimmed);
        continue;
      }
    }
    if (p.stack_len > 0) {
      MdFrame *top = &p.stack[p.stack_len - 1];
      lv_push(&top->body, som_strdup(raw));
    } else if (trimmed[0] != '\0') {
      parser_push_rejection(&p, line_no, SPEC_MARKDOWN_REJECT_ORPHAN_CONTENT,
                            "text before the document root heading", "");
      MdKeptBlock *ob =
          kept_block_new(&p, line_no, SPEC_MARKDOWN_REJECT_ORPHAN_CONTENT,
                         "text before the document root heading");
      lv_push(&ob->lines, som_strdup(raw));
      block_list_push(&p.orphans, ob);
    }
    spec_markdown_fence_feed(&p.fence, raw);
    free(trimmed);
  }
  parser_close_to(&p, 1);
  if (p.stack_len > 0) {
    parser_finalize_top(&p);
  }

  lv_free(&lines);

  parser_emit_lists(&p);

  /* Every Markdown value is staged in its canonical form, a resolved
   * reference `[ID](#…/ID)` read back as `[ID]` (SOM §11.3, *Markdown inside
   * a value*). */
  {
    SpecReflection refl = spec_reflection_make(model);
    for (size_t i = 0; i < p.staged.content.len; i++) {
      SomMapEntry *e = &p.staged.content.entries[i];
      /* An embedded member stores the inner text of its one fenced `yaml`
       * block; text that is not one such block is kept as written (SOM §11.3
       * rule 7), for the validators to report. */
      if (md_is_embedded_path(e->key)) {
        char *v = spec_embedded_text_of_rendition(e->val);
        free(e->val);
        e->val = v;
      } else if (spec_value_is_markdown(&refl, e->key, NULL)) {
        char *v = spec_normalize_value_markdown(e->val);
        free(e->val);
        e->val = v;
      }
    }
    for (size_t i = 0; i < p.staged.forms_len; i++) {
      DocFormEntry *f = &p.staged.forms[i];
      for (size_t j = 0; j < f->fields.len; j++) {
        SomMapEntry *e = &f->fields.entries[j];
        if (spec_value_is_markdown(&refl, f->key, e->key)) {
          char *v = spec_normalize_value_markdown(e->val);
          free(e->val);
          e->val = v;
        }
      }
    }
  }

  /* move accumulated state into `out` */
  out->staged = p.staged;
  out->rejections = p.rejections;
  out->rejections_len = p.rejections_len;
  out->rejections_cap = p.rejections_cap;
  out->root_prefixes = p.root_prefixes;
  out->kept_content = p.kept_content;
  out->readable_header = readable_header;
  for (size_t i = 0; i < p.all_blocks_len; i++)
    kept_block_free(p.all_blocks[i]);
  free(p.all_blocks);
  free(p.pending.items);
  free(p.orphans.items);

  /* free per-list scratch */
  for (size_t i = 0; i < p.lists_len; i++) {
    free(p.lists[i].list_path);
    som_strlist_free(&p.lists[i].items);
    som_map_free(&p.lists[i].ids);
  }
  free(p.lists);
  free(p.stack);
  som_map_free(&p.given);
  for (size_t i = 0; i < p.navs_len; i++)
    spec_mdi_nav_free(p.navs[i]);
  free(p.navs);
  free(p.nav_roots);
  codec_free(&codec);
}

/* ======================================================================== */
/* SpecDocument.ToMarkdown (one-line export, SOM §21)                        */
/* ======================================================================== */

static const SpecRoot *single_populated_root(const SpecModel *model,
                                             const SpecDocument *document,
                                             char **err) {
  const SpecRoot *found = NULL;
  size_t count = 0;
  for (size_t i = 0; i < model->roots_len; i++) {
    const SpecRoot *r = &model->roots[i];
    const char *seg = (r->section_id != NULL && r->section_id[0] != '\0')
                          ? r->section_id
                          : r->type;
    if (spec_document_has_values_under(document, seg)) {
      count++;
      if (found == NULL) {
        found = r;
      }
    }
  }
  if (count == 1) {
    return found;
  }
  if (err != NULL) {
    SomBuf b;
    som_buf_init(&b);
    if (count == 0) {
      som_buf_puts(&b,
                   "document has no populated root to export; pass root_type "
                   "to choose one");
    } else {
      som_buf_puts(&b, "document has ");
      som_buf_puti(&b, (long long)count);
      som_buf_puts(&b, " populated roots (");
      int first = 1;
      for (size_t i = 0; i < model->roots_len; i++) {
        const SpecRoot *r = &model->roots[i];
        const char *seg = (r->section_id != NULL && r->section_id[0] != '\0')
                              ? r->section_id
                              : r->type;
        if (spec_document_has_values_under(document, seg)) {
          if (!first) {
            som_buf_puts(&b, ", ");
          }
          som_buf_puts(&b, r->type);
          first = 0;
        }
      }
      som_buf_puts(&b, "); pass root_type to choose one");
    }
    *err = som_buf_take(&b);
  }
  return NULL;
}

const SpecRoot *spec_document_root_to_export(const SpecModel *model,
                                             const SpecDocument *document,
                                             const char *root_type,
                                             char **err) {
  if (root_type != NULL && root_type[0] != '\0') {
    return spec_model_root_by_type(model, root_type, err);
  }
  return single_populated_root(model, document, err);
}

char *spec_markdown_wrapped_paragraph_joined(const char *value) {
  return md_wrapped_paragraph_joined(value);
}

char *spec_markdown_heading_title(const char *line) {
  char *rest = NULL;
  int level = 0;
  if (!spec_markdown_heading_div(line, &level, &rest) &&
      !match_heading_line(line, &level, &rest)) {
    rest = som_strdup(line);
  }
  char *trimmed = trim_space(rest);
  free(rest);
  char *id = NULL, *title = NULL;
  char *out;
  if (match_headline_comment(trimmed, &id, NULL, &title)) {
    out = docspecs_strip_own_anchor(title, id);
    free(id);
    free(title);
  } else {
    out = docspecs_strip_own_anchor(trimmed, "");
  }
  free(trimmed);
  return out;
}

char *spec_document_to_markdown(const SpecDocument *document,
                                const SpecModel *model, const char *root_type,
                                char **err) {
  const SpecRoot *root;
  if (root_type != NULL && root_type[0] != '\0') {
    root = spec_model_root_by_type(model, root_type, err);
  } else {
    root = single_populated_root(model, document, err);
  }
  if (root == NULL) {
    return NULL;
  }
  return spec_markdown_export_root(model, document, root, err);
}

int spec_document_to_markdown_with_map(const SpecDocument *document,
                                       const SpecModel *model,
                                       const char *root_type,
                                       SpecMarkdownRendition *out, char **err) {
  out->markdown = NULL;
  out->headings = NULL;
  out->headings_len = 0;
  const SpecRoot *root;
  if (root_type != NULL && root_type[0] != '\0') {
    root = spec_model_root_by_type(model, root_type, err);
  } else {
    root = single_populated_root(model, document, err);
  }
  if (root == NULL) {
    return 0;
  }
  return spec_markdown_export_root_with_map(model, document, root, out, err);
}

/* ---- apply / one-call import (SOM §11.7) --------------------------------- */

/* Copies every entry of `src` into `dst`, overwriting same-key values. */
static void map_merge(SomMap *dst, const SomMap *src) {
  for (size_t i = 0; i < src->len; i++) {
    som_map_set(dst, src->entries[i].key, src->entries[i].val);
  }
}

int spec_document_apply_markdown_result(SpecDocument *doc,
                                        const SpecMarkdownResult *result,
                                        int allow_rejections,
                                        char **error_out) {
  if (!allow_rejections && result->rejections_len > 0) {
    const SpecMarkdownRejection *first = &result->rejections[0];
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "markdown import has ");
    som_buf_puti(&b, (long long)result->rejections_len);
    som_buf_puts(&b, " rejected block(s); first at line ");
    som_buf_puti(&b, (long long)first->line);
    som_buf_puts(&b, ": ");
    som_buf_puts(&b, first->message);
    set_err(error_out, som_buf_take(&b));
    return 1;
  }
  if (result->root_prefixes.len == 0) {
    return 0;
  }
  for (size_t i = 0; i < result->root_prefixes.len; i++) {
    spec_document_remove_values_under(doc, result->root_prefixes.items[i]);
  }

  /* Carry the surviving stores over, overlay the staged values (a staged
   * form or list replaces the held entry wholesale), then reload. */
  DocumentJson held;
  spec_document_to_json(doc, &held);
  const DocumentJson *staged = &result->staged;
  map_merge(&held.content, &staged->content);
  /* With allow_rejections each rejected block is kept rather than dropped:
   * the kept content is written over the parsed content, so the block stands
   * as a `rejected` div in the text of the section it stood in (else its
   * parent), at its place (SOM §11.7, DocSpecs RN-11). An empty value
   * removes the path's text. */
  if (allow_rejections) {
    for (size_t i = 0; i < result->kept_content.len; i++) {
      const SomMapEntry *e = &result->kept_content.entries[i];
      if (e->val[0] == '\0') {
        som_map_remove(&held.content, e->key);
      } else {
        som_map_set(&held.content, e->key, e->val);
      }
    }
  }
  for (size_t i = 0; i < staged->forms_len; i++) {
    SomMap *fields = document_json_form_fields(&held, staged->forms[i].key);
    som_map_clear(fields);
    map_merge(fields, &staged->forms[i].fields);
  }
  for (size_t i = 0; i < staged->lists_len; i++) {
    const DocListEntry *src = &staged->lists[i];
    DocListEntry *dst = document_json_list_entry(&held, src->key);
    dst->seq = src->seq;
    som_strlist_free(&dst->items);
    som_strlist_copy(&dst->items, &src->items);
    som_map_clear(&dst->ids);
    map_merge(&dst->ids, &src->ids);
  }
  map_merge(&held.headlines, &staged->headlines);
  map_merge(&held.code_specs, &staged->code_specs);
  map_merge(&held.units, &staged->units);
  map_merge(&held.changes, &staged->changes);
  spec_document_load_json(doc, &held);
  document_json_free(&held);
  return 0;
}

void spec_markdown_import_free(SpecMarkdownImport *imp) {
  if (imp->document != NULL) {
    spec_document_free(imp->document);
    free(imp->document);
    imp->document = NULL;
  }
  spec_markdown_result_free(&imp->result);
}

void spec_document_from_markdown(const char *text, const SpecModel *model,
                                 SpecMarkdownImport *out) {
  out->document = (SpecDocument *)malloc(sizeof(SpecDocument));
  spec_document_init(out->document);
  spec_markdown_parse(model, text, &out->result);
  (void)spec_document_apply_markdown_result(out->document, &out->result, 1,
                                            NULL);
}

/* ======================================================================== */
/* The helpers the navigation and the generated parts read                   */
/* (spec_document_markdown_internal.h)                                       */
/* ======================================================================== */

SomMetaTree *spec_mdi_tree_for(MdCodec *c, const char *root_type, char **err) {
  return codec_tree_for(c, root_type, err);
}

char *spec_mdi_heading_id_of(MdCodec *c, const SomMetaNode *node) {
  return heading_id_of(c, node);
}

int spec_mdi_is_transparent_section(MdCodec *c, const SomMetaNode *n) {
  return is_transparent_section(c, n);
}

int spec_mdi_is_transparent_value(const SomMetaNode *n) {
  return is_transparent_value(n);
}

int spec_mdi_is_copy_node(const MdCodec *c, const SomMetaNode *n) {
  return is_copy_node(c, n);
}

void spec_mdi_qualify_anchor(const char *scope, const char *section,
                             const char *id, int container, int item, int copy,
                             char **anchor, char **new_scope) {
  qualify_anchor(scope, section, id, container, item, copy, anchor, new_scope);
}

void spec_mdi_body_slots(MdCodec *c, const SomMetaNode *node, NodeRelVec *out) {
  body_slots(c, node, out);
}

void spec_mdi_effective_children(MdCodec *c, const SomMetaNode *node,
                                 NodeRelVec *out) {
  effective_children(c, node, out);
}

void spec_mdi_nrv_free(NodeRelVec *v) { nrv_free(v); }

char *spec_mdi_linked_cell_text(MdCodec *c, const SomFormFieldMeta *f,
                                const char *value) {
  return md_linked_cell_text(c, f, value);
}

char *spec_mdi_file_of_root(MdCodec *c, const SpecRoot *root) {
  return md_file_of_root(c, root);
}

const SpecDocumentSet *spec_mdi_sync(MdCodec *c) {
  if (!c->sync_loaded) {
    c->sync_loaded = 1;
    SpecDocumentSetError err;
    spec_document_set_error_init(&err);
    c->sync_ok = spec_document_set_new(c->model, NULL, 0, &c->sync_set, &err);
    spec_document_set_error_free(&err);
  }
  return c->sync_ok ? &c->sync_set : NULL;
}

const SpecDocument *spec_mdi_document(MdCodec *c) {
  if (c->document != NULL)
    return c->document;
  if (c->empty_document == NULL) {
    c->empty_document = malloc(sizeof(SpecDocument));
    spec_document_init(c->empty_document);
  }
  return c->empty_document;
}
