/* spec_embedded_yaml — the YAML reader of embedded values
 * (spec_embedded_parse_yaml; see spec_embedded.h), the counterpart of the
 * Dart `parseEmbeddedYaml` over `package:yaml`.
 *
 * A hand-written recursive-descent reader of YAML 1.2 as embedded values use
 * it: block mappings and sequences (a sequence may stand at its key's
 * column), flow sequences and mappings, plain scalars (folded over lines),
 * single- and double-quoted scalars (escapes, folding), literal and folded
 * block scalars (chomping and indentation indicators), anchors and aliases,
 * tags, comments, a `---` / `...` document. It reads in two steps, as the
 * Dart reference does: a node tree with each node's line and source span,
 * then the value in the JSON data model — scalars typed by the core schema
 * (`package:yaml`'s rules: `null` / `~` / empty, `true` / `false` in three
 * spellings, decimal, `0x` and `0o` integers, floats with `.inf` / `.nan`),
 * aliases expanded to their anchored node, a key that is not a string an
 * error at its line.
 *
 * Node lines follow `package:yaml`'s spans: a block collection's line is its
 * first entry's, a scalar's its first character's (a block scalar's its
 * indicator's), an empty value's the line of the `:` or `-` before it, a
 * node with an anchor or a tag the line of that property; an alias takes its
 * anchored node's lines. A syntax error stops the read at the line it is
 * met on. */
#include "spec_embedded.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "som_util.h"
#include "spec_embedded_internal.h"

/* ---- the node tree ------------------------------------------------------- */

typedef enum { YN_SCALAR, YN_SEQ, YN_MAP, YN_ALIAS } YnKind;

typedef struct Yn Yn;
struct Yn {
  YnKind kind;
  int line;
  size_t start, end; /* the source span */
  char *text;        /* a scalar's value */
  int plain;         /* a plain scalar (typed by the core schema) */
  char *tag;         /* the resolved tag, NULL when none */
  Yn **kids;         /* a sequence's items; a mapping's key, value, ... */
  size_t len, cap;
  Yn *target; /* an alias's anchored node (borrowed) */
};

typedef struct {
  char *name;
  Yn *node; /* borrowed */
} YAnchor;

typedef struct {
  char *s; /* the text, CR LF read as LF */
  size_t n;
  size_t pos;
  size_t *ls; /* line starts */
  size_t nl;
  int failed;
  char *err;
  size_t err_pos;
  YAnchor *anchors;
  size_t na, ca;
  size_t *spans; /* scalar spans, start / end pairs */
  size_t nspans, cspans;
  int depth;
} Yp;

enum { CTX_ROOT, CTX_MAPVAL, CTX_SEQENTRY, CTX_BLOCK };

static void yn_free(Yn *n) {
  if (n == NULL)
    return;
  free(n->text);
  free(n->tag);
  for (size_t i = 0; i < n->len; i++)
    yn_free(n->kids[i]);
  free(n->kids);
  free(n);
}

static Yn *yn_new(YnKind kind, int line, size_t start) {
  Yn *n = calloc(1, sizeof(Yn));
  n->kind = kind;
  n->line = line;
  n->start = start;
  n->end = start;
  return n;
}

static void yn_push(Yn *parent, Yn *kid) {
  if (parent->len == parent->cap) {
    parent->cap = parent->cap ? parent->cap * 2 : 4;
    parent->kids = realloc(parent->kids, parent->cap * sizeof(Yn *));
  }
  parent->kids[parent->len++] = kid;
}

/* ---- the reader's state -------------------------------------------------- */

static int yp_line(const Yp *p, size_t pos) {
  size_t lo = 0, hi = p->nl;
  while (hi - lo > 1) {
    size_t mid = (lo + hi) / 2;
    if (p->ls[mid] <= pos)
      lo = mid;
    else
      hi = mid;
  }
  return (int)lo + 1;
}

static size_t yp_line_start(const Yp *p, size_t pos) {
  return p->ls[yp_line(p, pos) - 1];
}

static int yp_col(const Yp *p, size_t pos) {
  return (int)(pos - yp_line_start(p, pos));
}

static void yp_fail(Yp *p, size_t pos, const char *message) {
  if (p->failed)
    return;
  p->failed = 1;
  p->err = som_strdup(message);
  p->err_pos = pos;
}

static char yp_at(const Yp *p, size_t i) { return i < p->n ? p->s[i] : '\0'; }

static char yp_ch(const Yp *p) { return yp_at(p, p->pos); }

static int yp_ws(char c) { return c == ' ' || c == '\t'; }

/* Whether position `i` is a blank, a line break or the end. */
static int yp_blank_end(const Yp *p, size_t i) {
  return i >= p->n || p->s[i] == ' ' || p->s[i] == '\t' || p->s[i] == '\n';
}

static int yp_eol(const Yp *p, size_t i) {
  return i >= p->n || p->s[i] == '\n';
}

static int yp_flow_ind(char c) {
  return c == ',' || c == '[' || c == ']' || c == '{' || c == '}';
}

static void yp_span(Yp *p, size_t start, size_t end) {
  if (p->nspans + 2 > p->cspans) {
    p->cspans = p->cspans ? p->cspans * 2 : 32;
    p->spans = realloc(p->spans, p->cspans * sizeof(size_t));
  }
  p->spans[p->nspans++] = start;
  p->spans[p->nspans++] = end;
}

static void yp_skip_inline(Yp *p) {
  while (p->pos < p->n && yp_ws(p->s[p->pos]))
    p->pos++;
}

/* Whether a `#` at `i` starts a comment: at a line start or after a blank. */
static int yp_comment_at(const Yp *p, size_t i) {
  return yp_at(p, i) == '#' && (i == 0 || p->s[i - 1] == ' ' ||
                                p->s[i - 1] == '\t' || p->s[i - 1] == '\n');
}

/* Skips blanks, comments and line breaks up to the next content. */
static void yp_skip_to_content(Yp *p) {
  for (;;) {
    yp_skip_inline(p);
    if (yp_comment_at(p, p->pos)) {
      while (p->pos < p->n && p->s[p->pos] != '\n')
        p->pos++;
    }
    if (p->pos < p->n && p->s[p->pos] == '\n') {
      p->pos++;
      continue;
    }
    break;
  }
}

/* Whether `i` starts a `---` or `...` line. */
static int yp_doc_marker(const Yp *p, size_t i) {
  if (i >= p->n || yp_line_start(p, i) != i || i + 3 > p->n)
    return 0;
  if (strncmp(p->s + i, "---", 3) != 0 && strncmp(p->s + i, "...", 3) != 0)
    return 0;
  return yp_blank_end(p, i + 3);
}

/* Whether `i` holds a block sequence entry indicator (`-` and a blank). */
static int yp_dash_at(const Yp *p, size_t i) {
  return yp_at(p, i) == '-' && yp_blank_end(p, i + 1) && !yp_doc_marker(p, i);
}

/* Fails when the indentation of the line of `pos` holds a tab. */
static void yp_check_indent(Yp *p, size_t pos) {
  for (size_t i = yp_line_start(p, pos); i < pos; i++) {
    if (p->s[i] == '\t') {
      yp_fail(p, i, "a tab character is not allowed in indentation");
      return;
    }
  }
}

/* ---- scalars ------------------------------------------------------------- */

static void yp_put_utf8(SomBuf *b, unsigned long cp) {
  if (cp < 0x80) {
    som_buf_putc(b, (char)cp);
  } else if (cp < 0x800) {
    som_buf_putc(b, (char)(0xC0 | (cp >> 6)));
    som_buf_putc(b, (char)(0x80 | (cp & 0x3F)));
  } else if (cp < 0x10000) {
    som_buf_putc(b, (char)(0xE0 | (cp >> 12)));
    som_buf_putc(b, (char)(0x80 | ((cp >> 6) & 0x3F)));
    som_buf_putc(b, (char)(0x80 | (cp & 0x3F)));
  } else {
    som_buf_putc(b, (char)(0xF0 | (cp >> 18)));
    som_buf_putc(b, (char)(0x80 | ((cp >> 12) & 0x3F)));
    som_buf_putc(b, (char)(0x80 | ((cp >> 6) & 0x3F)));
    som_buf_putc(b, (char)(0x80 | (cp & 0x3F)));
  }
}

static int yp_hex(char c) {
  if (c >= '0' && c <= '9')
    return c - '0';
  if (c >= 'a' && c <= 'f')
    return c - 'a' + 10;
  if (c >= 'A' && c <= 'F')
    return c - 'A' + 10;
  return -1;
}

/* A quoted scalar at `pos` (`"` or `'`), folded over lines. */
static Yn *yp_quoted(Yp *p) {
  char q = p->s[p->pos];
  size_t start = p->pos;
  Yn *node = yn_new(YN_SCALAR, yp_line(p, start), start);
  SomBuf b;
  som_buf_init(&b);
  p->pos++;
  for (;;) {
    if (p->pos >= p->n) {
      yp_fail(p, p->n, "the quoted scalar is never closed");
      break;
    }
    char c = p->s[p->pos];
    if (q == '\'' && c == '\'') {
      if (yp_at(p, p->pos + 1) == '\'') {
        som_buf_putc(&b, '\'');
        p->pos += 2;
        continue;
      }
      p->pos++;
      break;
    }
    if (q == '"' && c == '"') {
      p->pos++;
      break;
    }
    if (q == '"' && c == '\\') {
      char e = yp_at(p, p->pos + 1);
      size_t digits = 0;
      p->pos += 2;
      switch (e) {
      case '0':
        som_buf_putc(&b, '\0');
        break;
      case 'a':
        som_buf_putc(&b, '\a');
        break;
      case 'b':
        som_buf_putc(&b, '\b');
        break;
      case 't':
      case '\t':
        som_buf_putc(&b, '\t');
        break;
      case 'n':
        som_buf_putc(&b, '\n');
        break;
      case 'v':
        som_buf_putc(&b, '\v');
        break;
      case 'f':
        som_buf_putc(&b, '\f');
        break;
      case 'r':
        som_buf_putc(&b, '\r');
        break;
      case 'e':
        som_buf_putc(&b, 0x1B);
        break;
      case ' ':
        som_buf_putc(&b, ' ');
        break;
      case '"':
        som_buf_putc(&b, '"');
        break;
      case '/':
        som_buf_putc(&b, '/');
        break;
      case '\\':
        som_buf_putc(&b, '\\');
        break;
      case 'N':
        yp_put_utf8(&b, 0x85);
        break;
      case '_':
        yp_put_utf8(&b, 0xA0);
        break;
      case 'L':
        yp_put_utf8(&b, 0x2028);
        break;
      case 'P':
        yp_put_utf8(&b, 0x2029);
        break;
      case 'x':
        digits = 2;
        break;
      case 'u':
        digits = 4;
        break;
      case 'U':
        digits = 8;
        break;
      case '\n':
        /* an escaped line break: joined without a space */
        while (p->pos < p->n && (yp_ws(p->s[p->pos]) || p->s[p->pos] == '\n'))
          p->pos++;
        break;
      default:
        yp_fail(p, p->pos - 2, "an unknown escape in a double-quoted scalar");
        break;
      }
      if (digits > 0) {
        unsigned long cp = 0;
        for (size_t i = 0; i < digits; i++) {
          int h = yp_hex(yp_at(p, p->pos + i));
          if (h < 0) {
            yp_fail(p, p->pos, "an invalid hexadecimal escape");
            break;
          }
          cp = cp * 16 + (unsigned long)h;
        }
        p->pos += digits;
        yp_put_utf8(&b, cp);
      }
      if (p->failed)
        break;
      continue;
    }
    if (yp_ws(c) || c == '\n') {
      size_t ws_start = p->pos;
      while (p->pos < p->n && yp_ws(p->s[p->pos]))
        p->pos++;
      if (p->pos < p->n && p->s[p->pos] == '\n') {
        /* folding: trailing blanks dropped, one break a space, n blank lines
         * n breaks */
        size_t breaks = 0;
        while (p->pos < p->n && (p->s[p->pos] == '\n' || yp_ws(p->s[p->pos]))) {
          if (p->s[p->pos] == '\n')
            breaks++;
          p->pos++;
        }
        if (breaks <= 1) {
          som_buf_putc(&b, ' ');
        } else {
          for (size_t i = 1; i < breaks; i++)
            som_buf_putc(&b, '\n');
        }
      } else {
        som_buf_putn(&b, p->s + ws_start, p->pos - ws_start);
      }
      continue;
    }
    som_buf_putc(&b, c);
    p->pos++;
  }
  node->text = som_buf_take(&b);
  node->end = p->pos;
  yp_span(p, start, p->pos);
  return node;
}

/* Whether a plain scalar may not start at `i` (an indicator). */
static int yp_plain_refused(const Yp *p, size_t i, int flow) {
  char c = yp_at(p, i);
  if (c == '\0' || c == '\n')
    return 1;
  if (strchr(",[]{}#&*!|>'\"%@`", c) != NULL)
    return 1;
  if (c == '-' || c == '?' || c == ':') {
    char next = yp_at(p, i + 1);
    if (yp_blank_end(p, i + 1))
      return 1;
    if (flow && yp_flow_ind(next))
      return 1;
  }
  return 0;
}

/* The end of the plain-scalar text of one line from `i`: it stops at a
 * comment, at `: ` (an error in block context, the end in flow), and in flow
 * at a flow indicator. Sets `*colon` when it stopped at a `: `. */
static size_t yp_plain_line(const Yp *p, size_t i, int flow, int *colon,
                            size_t *content_end) {
  size_t end = i;
  *colon = 0;
  while (i < p->n && p->s[i] != '\n') {
    char c = p->s[i];
    if (c == ':' &&
        (yp_blank_end(p, i + 1) || (flow && yp_flow_ind(yp_at(p, i + 1))))) {
      *colon = 1;
      break;
    }
    if (c == '#' && i > 0 && yp_ws(p->s[i - 1]))
      break;
    if (flow && yp_flow_ind(c))
      break;
    i++;
    if (!yp_ws(c))
      end = i;
  }
  *content_end = end;
  return i;
}

/* A plain scalar at `pos`. Lines below it continue it when indented more than
 * `parent_indent` (block) or until a flow indicator (flow). */
static Yn *yp_plain(Yp *p, int parent_indent, int flow) {
  size_t start = p->pos;
  if (yp_plain_refused(p, start, flow)) {
    yp_fail(p, start, "unexpected character");
    return NULL;
  }
  Yn *node = yn_new(YN_SCALAR, yp_line(p, start), start);
  node->plain = 1;
  SomBuf b;
  som_buf_init(&b);
  int colon;
  size_t end;
  size_t stop = yp_plain_line(p, start, flow, &colon, &end);
  som_buf_putn(&b, p->s + start, end - start);
  p->pos = end;
  if (colon && !flow) {
    yp_fail(p, stop, "a mapping value is not allowed here");
  }
  while (!p->failed && !colon) {
    /* the rest of the line must be blank (a comment ends the scalar) */
    size_t i = end;
    while (i < p->n && yp_ws(p->s[i]))
      i++;
    if (i >= p->n || p->s[i] != '\n')
      break;
    size_t breaks = 0, k = i;
    size_t first = 0;
    int found = 0;
    while (k < p->n && p->s[k] == '\n') {
      k++;
      size_t m = k;
      while (m < p->n && yp_ws(p->s[m]))
        m++;
      if (m < p->n && p->s[m] != '\n') {
        first = m;
        found = 1;
        break;
      }
      k = m;
      if (m < p->n)
        breaks++;
    }
    if (!found)
      break;
    if (yp_doc_marker(p, yp_line_start(p, first)) && yp_col(p, first) == 0)
      break;
    if (p->s[first] == '#')
      break;
    if (flow) {
      if (yp_flow_ind(p->s[first]) ||
          (p->s[first] == ':' &&
           (yp_blank_end(p, first + 1) || yp_flow_ind(yp_at(p, first + 1)))))
        break;
    } else {
      size_t indent = 0;
      for (size_t m = yp_line_start(p, first); m < first && p->s[m] == ' '; m++)
        indent++;
      if ((int)indent <= parent_indent)
        break;
    }
    size_t cend;
    stop = yp_plain_line(p, first, flow, &colon, &cend);
    if (breaks == 0) {
      som_buf_putc(&b, ' ');
    } else {
      for (size_t r = 0; r < breaks; r++)
        som_buf_putc(&b, '\n');
    }
    som_buf_putn(&b, p->s + first, cend - first);
    end = cend;
    p->pos = end;
    if (colon && !flow)
      yp_fail(p, stop, "a mapping value is not allowed here");
  }
  node->text = som_buf_take(&b);
  node->end = end;
  yp_span(p, start, end);
  return node;
}

/* A literal (`|`) or folded (`>`) block scalar at `pos`; its content is
 * indented more than `parent_indent`. */
static Yn *yp_block_scalar(Yp *p, int parent_indent) {
  size_t start = p->pos;
  int folded = p->s[p->pos] == '>';
  Yn *node = yn_new(YN_SCALAR, yp_line(p, start), start);
  p->pos++;
  int chomp = 0; /* -1 strip, 0 clip, 1 keep */
  int increment = 0;
  for (int k = 0; k < 2; k++) {
    char c = yp_ch(p);
    if ((c == '+' || c == '-') && chomp == 0) {
      chomp = c == '+' ? 1 : -1;
      p->pos++;
    } else if (c >= '1' && c <= '9' && increment == 0) {
      increment = c - '0';
      p->pos++;
    }
  }
  yp_skip_inline(p);
  if (yp_comment_at(p, p->pos)) {
    while (p->pos < p->n && p->s[p->pos] != '\n')
      p->pos++;
  }
  if (!yp_eol(p, p->pos)) {
    yp_fail(p, p->pos, "an invalid block scalar header");
    node->text = som_strdup("");
    return node;
  }
  size_t header_end = p->pos;
  int min_indent = parent_indent + 1 < 1 ? 1 : parent_indent + 1;
  int indent;
  if (increment > 0) {
    indent = parent_indent >= 0 ? parent_indent + increment : increment;
  } else {
    /* detect: the first non-blank line's indentation */
    int max_blank = 0;
    indent = 0;
    size_t k = header_end;
    while (k < p->n) {
      k++; /* past the line break */
      size_t m = k;
      while (m < p->n && p->s[m] == ' ')
        m++;
      if (m < p->n && p->s[m] != '\n') {
        indent = (int)(m - k);
        break;
      }
      if ((int)(m - k) > max_blank)
        max_blank = (int)(m - k);
      k = m;
    }
    if (indent == 0)
      indent = max_blank;
    if (indent < min_indent)
      indent = min_indent;
  }
  /* the lines: NULL for a blank one */
  char **lines = NULL;
  size_t nlines = 0, cap = 0;
  size_t last_end = header_end;
  size_t k = header_end;
  while (k < p->n) {
    size_t ls = k + 1;
    if (ls > p->n)
      break;
    size_t le = ls;
    while (le < p->n && p->s[le] != '\n')
      le++;
    size_t sp = 0;
    while (ls + sp < le && p->s[ls + sp] == ' ')
      sp++;
    char *line;
    if (ls + sp == le) {
      if ((int)sp > indent)
        line = som_strdup_n(p->s + ls + indent, sp - (size_t)indent);
      else
        line = NULL;
      if (le >= p->n && sp == 0 && ls == le)
        break; /* the end of the text after a final line break */
    } else if ((int)sp < indent) {
      break;
    } else {
      line = som_strdup_n(p->s + ls + indent, le - ls - (size_t)indent);
    }
    if (nlines == cap) {
      cap = cap ? cap * 2 : 8;
      lines = realloc(lines, cap * sizeof(char *));
    }
    lines[nlines++] = line;
    last_end = le;
    k = le;
  }
  /* the last line with content */
  size_t last = nlines;
  for (size_t i = nlines; i > 0; i--) {
    if (lines[i - 1] != NULL) {
      last = i - 1;
      break;
    }
  }
  SomBuf b;
  som_buf_init(&b);
  if (last < nlines) {
    size_t pending = 0;
    const char *prev = NULL;
    for (size_t i = 0; i <= last; i++) {
      const char *line = lines[i];
      if (line == NULL) {
        pending++;
        continue;
      }
      if (prev == NULL) {
        for (size_t r = 0; r < pending; r++)
          som_buf_putc(&b, '\n');
      } else if (folded) {
        int leading_blank = yp_ws(prev[0]);
        int trailing_blank = yp_ws(line[0]);
        if (!leading_blank && !trailing_blank) {
          if (pending == 0)
            som_buf_putc(&b, ' ');
          for (size_t r = 0; r < pending; r++)
            som_buf_putc(&b, '\n');
        } else {
          for (size_t r = 0; r <= pending; r++)
            som_buf_putc(&b, '\n');
        }
      } else {
        for (size_t r = 0; r <= pending; r++)
          som_buf_putc(&b, '\n');
      }
      som_buf_puts(&b, line);
      prev = line;
      pending = 0;
    }
    if (chomp >= 0)
      som_buf_putc(&b, '\n');
    if (chomp > 0) {
      for (size_t i = last + 1; i < nlines; i++)
        som_buf_putc(&b, '\n');
    }
  } else if (chomp > 0) {
    for (size_t i = 0; i < nlines; i++)
      som_buf_putc(&b, '\n');
  }
  for (size_t i = 0; i < nlines; i++)
    free(lines[i]);
  free(lines);
  node->text = som_buf_take(&b);
  node->end = last_end;
  p->pos = last_end;
  yp_span(p, start, last_end);
  return node;
}

/* ---- properties, aliases ------------------------------------------------- */

static char *yp_name(Yp *p) {
  size_t start = p->pos;
  while (p->pos < p->n && !yp_blank_end(p, p->pos) &&
         !yp_flow_ind(p->s[p->pos]))
    p->pos++;
  return som_strdup_n(p->s + start, p->pos - start);
}

/* Reads `&anchor` and `!tag` properties at `pos`. */
static void yp_props(Yp *p, char **anchor, char **tag, int *prop_line) {
  for (;;) {
    char c = yp_ch(p);
    if (c == '&' || c == '!') {
      if (*prop_line == 0)
        *prop_line = yp_line(p, p->pos);
      size_t at = p->pos;
      p->pos++;
      if (c == '&') {
        free(*anchor);
        *anchor = yp_name(p);
        if ((*anchor)[0] == '\0')
          yp_fail(p, at, "an anchor without a name");
      } else {
        char *raw;
        if (yp_ch(p) == '<') {
          size_t s = ++p->pos;
          while (p->pos < p->n && p->s[p->pos] != '>' && !yp_eol(p, p->pos))
            p->pos++;
          raw = som_strdup_n(p->s + s, p->pos - s);
          if (yp_ch(p) == '>')
            p->pos++;
          free(*tag);
          *tag = raw;
        } else {
          raw = yp_name(p);
          free(*tag);
          if (raw[0] == '!') {
            SomBuf t;
            som_buf_init(&t);
            som_buf_puts(&t, "tag:yaml.org,2002:");
            som_buf_puts(&t, raw + 1);
            *tag = som_buf_take(&t);
          } else {
            SomBuf t;
            som_buf_init(&t);
            som_buf_putc(&t, '!');
            som_buf_puts(&t, raw);
            *tag = som_buf_take(&t);
          }
          free(raw);
        }
      }
      yp_skip_inline(p);
      if (p->failed)
        return;
      continue;
    }
    return;
  }
}

static Yn *yp_alias(Yp *p) {
  size_t start = p->pos;
  p->pos++;
  char *name = yp_name(p);
  Yn *target = NULL;
  for (size_t i = p->na; i > 0; i--) {
    if (strcmp(p->anchors[i - 1].name, name) == 0) {
      target = p->anchors[i - 1].node;
      break;
    }
  }
  free(name);
  if (target == NULL) {
    yp_fail(p, start, "an undefined alias");
    return NULL;
  }
  Yn *node = yn_new(YN_ALIAS, yp_line(p, start), start);
  node->target = target;
  node->end = p->pos;
  return node;
}

/* Gives `node` its properties: the anchor registered, the tag, the line of
 * the first property. */
static void yp_apply(Yp *p, Yn *node, char *anchor, char *tag, int prop_line) {
  if (node == NULL) {
    free(anchor);
    free(tag);
    return;
  }
  if (tag != NULL) {
    free(node->tag);
    node->tag = tag;
  }
  if (prop_line != 0 && prop_line < node->line)
    node->line = prop_line;
  if (anchor != NULL) {
    if (p->na == p->ca) {
      p->ca = p->ca ? p->ca * 2 : 4;
      p->anchors = realloc(p->anchors, p->ca * sizeof(YAnchor));
    }
    p->anchors[p->na].name = anchor;
    p->anchors[p->na].node = node->kind == YN_ALIAS ? node->target : node;
    p->na++;
  }
}

/* ---- flow collections ---------------------------------------------------- */

static void yp_flow_skip(Yp *p) {
  for (;;) {
    while (p->pos < p->n && (yp_ws(p->s[p->pos]) || p->s[p->pos] == '\n'))
      p->pos++;
    if (yp_comment_at(p, p->pos)) {
      while (p->pos < p->n && p->s[p->pos] != '\n')
        p->pos++;
      continue;
    }
    break;
  }
}

static Yn *yp_flow_node(Yp *p);

static Yn *yp_empty(Yp *p, size_t at) {
  Yn *node = yn_new(YN_SCALAR, yp_line(p, at), at);
  node->text = som_strdup("");
  node->plain = 1;
  return node;
}

/* A key identity for the duplicate check: equal keys, equal identities. */
static char *yp_key_identity(const Yn *k);

static void yp_map_add(Yp *p, Yn *map, Yn *key, Yn *value) {
  if (!p->failed && key != NULL) {
    char *id = yp_key_identity(key);
    for (size_t i = 0; i + 1 < map->len; i += 2) {
      char *other = yp_key_identity(map->kids[i]);
      int same = strcmp(id, other) == 0;
      free(other);
      if (same) {
        yp_fail(p, key->start, "a duplicate mapping key");
        break;
      }
    }
    free(id);
  }
  if (key == NULL)
    key = yp_empty(p, map->start);
  if (value == NULL)
    value = yp_empty(p, key->start);
  yn_push(map, key);
  yn_push(map, value);
}

/* Whether the flow `:` at `pos` is a value indicator after `prev`. */
static int yp_flow_colon(const Yp *p, const Yn *prev) {
  if (yp_ch(p) != ':')
    return 0;
  if (yp_blank_end(p, p->pos + 1) || yp_flow_ind(yp_at(p, p->pos + 1)))
    return 1;
  /* JSON-like: a quoted key or a flow collection may be followed directly */
  return prev != NULL && (!prev->plain || prev->kind != YN_SCALAR);
}

static Yn *yp_flow_seq(Yp *p) {
  size_t start = p->pos;
  Yn *seq = yn_new(YN_SEQ, yp_line(p, start), start);
  p->pos++;
  for (;;) {
    yp_flow_skip(p);
    if (p->pos >= p->n) {
      yp_fail(p, p->n, "the flow sequence is never closed");
      break;
    }
    if (yp_ch(p) == ']') {
      p->pos++;
      break;
    }
    Yn *item = yp_flow_node(p);
    if (p->failed) {
      yn_free(item);
      break;
    }
    yp_flow_skip(p);
    if (yp_flow_colon(p, item)) {
      Yn *map = yn_new(YN_MAP, item->line, item->start);
      p->pos++;
      yp_flow_skip(p);
      Yn *value = NULL;
      if (yp_ch(p) != ',' && yp_ch(p) != ']')
        value = yp_flow_node(p);
      yp_map_add(p, map, item, value);
      map->end = p->pos;
      item = map;
      yp_flow_skip(p);
    }
    yn_push(seq, item);
    if (p->failed)
      break;
    if (yp_ch(p) == ',') {
      p->pos++;
      continue;
    }
    if (yp_ch(p) == ']') {
      p->pos++;
      break;
    }
    yp_fail(p, p->pos >= p->n ? p->n : p->pos,
            p->pos >= p->n ? "the flow sequence is never closed"
                           : "expected ',' or ']'");
    break;
  }
  seq->end = p->pos;
  return seq;
}

static Yn *yp_flow_map(Yp *p) {
  size_t start = p->pos;
  Yn *map = yn_new(YN_MAP, yp_line(p, start), start);
  p->pos++;
  for (;;) {
    yp_flow_skip(p);
    if (p->pos >= p->n) {
      yp_fail(p, p->n, "the flow mapping is never closed");
      break;
    }
    if (yp_ch(p) == '}') {
      p->pos++;
      break;
    }
    Yn *key = NULL;
    if (yp_ch(p) == ':' && yp_flow_colon(p, NULL))
      key = yp_empty(p, p->pos);
    else
      key = yp_flow_node(p);
    if (p->failed) {
      yn_free(key);
      break;
    }
    yp_flow_skip(p);
    Yn *value = NULL;
    if (yp_flow_colon(p, key)) {
      p->pos++;
      yp_flow_skip(p);
      if (yp_ch(p) != ',' && yp_ch(p) != '}')
        value = yp_flow_node(p);
      yp_flow_skip(p);
    }
    yp_map_add(p, map, key, value);
    if (p->failed)
      break;
    if (yp_ch(p) == ',') {
      p->pos++;
      continue;
    }
    if (yp_ch(p) == '}') {
      p->pos++;
      break;
    }
    yp_fail(p, p->pos >= p->n ? p->n : p->pos,
            p->pos >= p->n ? "the flow mapping is never closed"
                           : "expected ',' or '}'");
    break;
  }
  map->end = p->pos;
  return map;
}

static Yn *yp_flow_node(Yp *p) {
  if (++p->depth > 512) {
    yp_fail(p, p->pos, "the YAML is nested too deeply");
    p->depth--;
    return NULL;
  }
  char *anchor = NULL, *tag = NULL;
  int prop_line = 0;
  yp_props(p, &anchor, &tag, &prop_line);
  if (prop_line != 0)
    yp_flow_skip(p);
  Yn *node = NULL;
  if (!p->failed) {
    char c = yp_ch(p);
    if (c == '[')
      node = yp_flow_seq(p);
    else if (c == '{')
      node = yp_flow_map(p);
    else if (c == '"' || c == '\'')
      node = yp_quoted(p);
    else if (c == '*')
      node = yp_alias(p);
    else if (prop_line != 0 && (c == ',' || c == ']' || c == '}' || c == ':'))
      node = yp_empty(p, p->pos);
    else
      node = yp_plain(p, -1, 1);
  }
  yp_apply(p, node, anchor, tag, prop_line);
  p->depth--;
  return node;
}

/* ---- block collections --------------------------------------------------- */

static Yn *yp_value(Yp *p, int parent_indent, int ctx, int empty_line);

/* Whether a block mapping's implicit key starts at `i`: a quoted or plain
 * scalar on one line followed by `:` and a blank. */
static int yp_key_at(const Yp *p, size_t i) {
  char c = yp_at(p, i);
  if (c == '"' || c == '\'') {
    size_t j = i + 1;
    while (j < p->n && p->s[j] != '\n') {
      if (c == '"' && p->s[j] == '\\') {
        j += 2;
        continue;
      }
      if (p->s[j] == c) {
        if (c == '\'' && yp_at(p, j + 1) == '\'') {
          j += 2;
          continue;
        }
        break;
      }
      j++;
    }
    if (j >= p->n || p->s[j] != c)
      return 0;
    j++;
    while (j < p->n && yp_ws(p->s[j]))
      j++;
    return yp_at(p, j) == ':' && yp_blank_end(p, j + 1);
  }
  if (yp_plain_refused(p, i, 0))
    return 0;
  for (size_t j = i; j < p->n && p->s[j] != '\n'; j++) {
    if (p->s[j] == ':' && yp_blank_end(p, j + 1))
      return 1;
    if (p->s[j] == '#' && j > i && yp_ws(p->s[j - 1]))
      return 0;
  }
  return 0;
}

/* An implicit key at `pos` (yp_key_at holds). */
static Yn *yp_key(Yp *p) {
  char c = yp_ch(p);
  if (c == '"' || c == '\'')
    return yp_quoted(p);
  size_t start = p->pos, end = start;
  while (!(p->s[p->pos] == ':' && yp_blank_end(p, p->pos + 1))) {
    if (!yp_ws(p->s[p->pos]))
      end = p->pos + 1;
    p->pos++;
  }
  Yn *node = yn_new(YN_SCALAR, yp_line(p, start), start);
  node->plain = 1;
  node->text = som_strdup_n(p->s + start, end - start);
  node->end = end;
  yp_span(p, start, end);
  return node;
}

/* A block mapping whose keys stand at column `c`, from `pos`. */
/* Whether an explicit key indicator (`?` and a blank) stands at `i`. */
static int yp_explicit_key_at(const Yp *p, size_t i) {
  return yp_at(p, i) == '?' && yp_blank_end(p, i + 1);
}

static Yn *yp_block_map(Yp *p, int c) {
  Yn *map = yn_new(YN_MAP, yp_line(p, p->pos), p->pos);
  for (;;) {
    Yn *key;
    Yn *value = NULL;
    if (yp_explicit_key_at(p, p->pos)) {
      /* `? key`, then `: value` at the same column (or no value) */
      int key_line = yp_line(p, p->pos);
      p->pos++;
      key = yp_value(p, c, CTX_SEQENTRY, key_line);
      if (key == NULL)
        key = yp_empty(p, p->pos);
      if (!p->failed) {
        size_t here = p->pos;
        yp_skip_to_content(p);
        if (p->pos < p->n && yp_col(p, p->pos) == c && yp_ch(p) == ':' &&
            yp_blank_end(p, p->pos + 1)) {
          int colon_line = yp_line(p, p->pos);
          p->pos++;
          value = yp_value(p, c, CTX_MAPVAL, colon_line);
        } else {
          /* the empty value stands at the next token */
          value = yp_empty(p, here);
          value->line = yp_line(p, p->pos);
          p->pos = here;
        }
      }
    } else {
      key = yp_key(p);
      yp_skip_inline(p);
      if (yp_ch(p) != ':') {
        yp_fail(p, p->pos, "expected ':'");
        yn_free(key);
        break;
      }
      int colon_line = yp_line(p, p->pos);
      p->pos++;
      value = yp_value(p, c, CTX_MAPVAL, colon_line);
    }
    yp_map_add(p, map, key, value);
    if (p->failed)
      break;
    yp_skip_to_content(p);
    if (p->pos >= p->n || yp_doc_marker(p, p->pos))
      break;
    int cc = yp_col(p, p->pos);
    if (cc < c)
      break;
    if (cc > c) {
      yp_fail(p, p->pos, "bad indentation of a mapping entry");
      break;
    }
    yp_check_indent(p, p->pos);
    if (p->failed)
      break;
    if (!yp_key_at(p, p->pos) && !yp_explicit_key_at(p, p->pos)) {
      yp_fail(p, p->pos, "expected a mapping key");
      break;
    }
  }
  map->end = p->pos;
  return map;
}

/* A block sequence whose `-` stand at column `c`, from `pos`. */
static Yn *yp_block_seq(Yp *p, int c) {
  Yn *seq = yn_new(YN_SEQ, yp_line(p, p->pos), p->pos);
  for (;;) {
    int dash_line = yp_line(p, p->pos);
    p->pos++;
    Yn *item = yp_value(p, c, CTX_SEQENTRY, dash_line);
    if (item == NULL)
      item = yp_empty(p, p->pos);
    yn_push(seq, item);
    if (p->failed)
      break;
    yp_skip_to_content(p);
    if (p->pos >= p->n || yp_doc_marker(p, p->pos))
      break;
    int cc = yp_col(p, p->pos);
    if (cc < c)
      break;
    if (cc > c) {
      yp_fail(p, p->pos, "bad indentation of a sequence entry");
      break;
    }
    if (!yp_dash_at(p, p->pos))
      break;
    yp_check_indent(p, p->pos);
    if (p->failed)
      break;
  }
  seq->end = p->pos;
  return seq;
}

/* The content of a node starting at `pos` (on the line it shares with its
 * indicator, or on a line of its own). */
static Yn *yp_content(Yp *p, int parent_indent, int ctx) {
  int c = yp_col(p, p->pos);
  char ch = yp_ch(p);
  if (yp_dash_at(p, p->pos)) {
    if (ctx == CTX_MAPVAL) {
      yp_fail(p, p->pos, "a block sequence entry is not allowed here");
      return NULL;
    }
    return yp_block_seq(p, c);
  }
  if (ch == '|' || ch == '>')
    return yp_block_scalar(p, parent_indent);
  if (yp_explicit_key_at(p, p->pos)) {
    if (ctx == CTX_MAPVAL) {
      yp_fail(p, p->pos, "an explicit mapping key is not allowed here");
      return NULL;
    }
    return yp_block_map(p, c);
  }
  if (ctx != CTX_MAPVAL && yp_key_at(p, p->pos))
    return yp_block_map(p, c);
  Yn *node;
  if (ch == '[')
    node = yp_flow_seq(p);
  else if (ch == '{')
    node = yp_flow_map(p);
  else if (ch == '"' || ch == '\'')
    node = yp_quoted(p);
  else if (ch == '*')
    node = yp_alias(p);
  else
    node = yp_plain(p, parent_indent, 0);
  if (p->failed)
    return node;
  yp_skip_inline(p);
  if (!yp_eol(p, p->pos) && !yp_comment_at(p, p->pos)) {
    yp_fail(p, p->pos,
            yp_ch(p) == ':' ? "a mapping value is not allowed here"
                            : "unexpected text after a value");
  }
  return node;
}

/* The node after an indicator (`key:`, `-`, the document start): on the same
 * line, or on the lines below it indented more than `parent_indent` (a
 * sequence under a key also at the key's column). An empty node takes
 * `empty_line`. */
static Yn *yp_value(Yp *p, int parent_indent, int ctx, int empty_line) {
  if (++p->depth > 512) {
    yp_fail(p, p->pos, "the YAML is nested too deeply");
    p->depth--;
    return NULL;
  }
  yp_skip_inline(p);
  char *anchor = NULL, *tag = NULL;
  int prop_line = 0;
  yp_props(p, &anchor, &tag, &prop_line);
  Yn *node = NULL;
  if (!p->failed) {
    if (yp_eol(p, p->pos) || yp_comment_at(p, p->pos)) {
      size_t here = p->pos;
      yp_skip_to_content(p);
      int c = p->pos < p->n ? yp_col(p, p->pos) : -1;
      if (p->pos >= p->n || yp_doc_marker(p, p->pos) ||
          !(c > parent_indent || (ctx == CTX_MAPVAL && c == parent_indent &&
                                  yp_dash_at(p, p->pos)))) {
        node = yp_empty(p, here);
        node->line = prop_line != 0 ? prop_line : empty_line;
        p->pos = here;
      } else {
        yp_check_indent(p, p->pos);
        if (!p->failed) {
          if (yp_dash_at(p, p->pos))
            node = yp_block_seq(p, c);
          else
            node = yp_value(p, parent_indent, CTX_BLOCK, empty_line);
        }
      }
    } else {
      node = yp_content(p, parent_indent, ctx);
    }
  }
  yp_apply(p, node, anchor, tag, prop_line);
  p->depth--;
  return node;
}

/* ---- the document -------------------------------------------------------- */

static Yn *yp_document(Yp *p) {
  if (p->n >= 3 && (unsigned char)p->s[0] == 0xEF &&
      (unsigned char)p->s[1] == 0xBB && (unsigned char)p->s[2] == 0xBF)
    p->pos = 3;
  yp_skip_to_content(p);
  while (p->pos < p->n && p->s[p->pos] == '%' &&
         yp_line_start(p, p->pos) == p->pos) {
    while (p->pos < p->n && p->s[p->pos] != '\n')
      p->pos++;
    yp_skip_to_content(p);
  }
  int empty_line = yp_line(p, p->pos);
  if (yp_doc_marker(p, p->pos) && p->s[p->pos] == '-') {
    p->pos += 3;
    /* `---` and nothing: the empty node at the next token (the end) */
    size_t after = p->pos;
    yp_skip_to_content(p);
    if (p->pos >= p->n || yp_doc_marker(p, p->pos))
      return yp_empty(p, p->pos);
    p->pos = after;
  } else if (p->pos >= p->n || yp_doc_marker(p, p->pos)) {
    /* no document at all: `package:yaml`'s empty node spans the whole text
     * from its first line, so a comment in it is not reported */
    Yn *node = yp_empty(p, 0);
    node->end = p->n;
    yp_span(p, 0, p->n);
    return node;
  }
  Yn *root;
  yp_skip_inline(p);
  if (yp_eol(p, p->pos) || yp_comment_at(p, p->pos)) {
    root = yp_value(p, -1, CTX_ROOT, empty_line);
  } else {
    char *anchor = NULL, *tag = NULL;
    int prop_line = 0;
    yp_props(p, &anchor, &tag, &prop_line);
    if (!p->failed && (yp_eol(p, p->pos) || yp_comment_at(p, p->pos))) {
      Yn *inner = yp_value(p, -1, CTX_ROOT, prop_line);
      yp_apply(p, inner, anchor, tag, prop_line);
      root = inner;
    } else {
      root = p->failed ? NULL : yp_content(p, -1, CTX_ROOT);
      yp_apply(p, root, anchor, tag, prop_line);
    }
  }
  if (root == NULL && !p->failed)
    root = yp_empty(p, p->pos);
  if (p->failed)
    return root;
  yp_skip_to_content(p);
  if (p->pos < p->n && yp_doc_marker(p, p->pos) && p->s[p->pos] == '.') {
    p->pos += 3;
    yp_skip_to_content(p);
  }
  if (p->pos < p->n)
    yp_fail(p, p->pos,
            yp_doc_marker(p, p->pos) ? "only one document is expected"
                                     : "unexpected content after the document");
  return root;
}

/* ---- the core schema ----------------------------------------------------- */

/* Dart `int.tryParse(s, radix: 10)`: an optional sign and decimal digits
 * within the 64-bit range. */
static int yc_int10(const char *s, long long *out) {
  const char *p = s;
  if (*p == '+' || *p == '-')
    p++;
  if (*p == '\0')
    return 0;
  unsigned long long n = 0;
  /* the magnitude of the most negative value */
  unsigned long long limit =
      s[0] == '-' ? 9223372036854775808ULL : 9223372036854775807ULL;
  for (const char *q = p; *q != '\0'; q++) {
    if (*q < '0' || *q > '9')
      return 0;
    unsigned long long d = (unsigned long long)(*q - '0');
    if (n > (limit - d) / 10)
      return 0; /* out of range: Dart's int.tryParse answers null */
    n = n * 10 + d;
  }
  if (s[0] == '-')
    *out = n == 9223372036854775808ULL ? (-9223372036854775807LL - 1)
                                       : -(long long)n;
  else
    *out = (long long)n;
  return 1;
}

/* Dart `double.tryParse` for the forms a YAML number takes. */
static int yc_double(const char *s, double *out) {
  const char *p = s;
  if (*p == '+' || *p == '-')
    p++;
  int digits = 0, frac = 0;
  while (*p >= '0' && *p <= '9') {
    p++;
    digits++;
  }
  if (*p == '.') {
    p++;
    while (*p >= '0' && *p <= '9') {
      p++;
      frac++;
    }
  }
  if (digits == 0 && frac == 0)
    return 0;
  if (*p == 'e' || *p == 'E') {
    p++;
    if (*p == '+' || *p == '-')
      p++;
    if (!(*p >= '0' && *p <= '9'))
      return 0;
    while (*p >= '0' && *p <= '9')
      p++;
  }
  if (*p != '\0')
    return 0;
  *out = strtod(s, NULL);
  return 1;
}

static SomJson *yc_new(SomJsonType t) {
  SomJson *v = calloc(1, sizeof(SomJson));
  v->type = t;
  return v;
}

static SomJson *yc_int(long long n) {
  SomJson *v = yc_new(SOM_JSON_INT);
  v->as.integer = n;
  return v;
}

static SomJson *yc_float(double d) {
  SomJson *v = yc_new(SOM_JSON_FLOAT);
  v->as.real = d;
  return v;
}

static SomJson *yc_str(const char *s) {
  SomJson *v = yc_new(SOM_JSON_STR);
  v->as.str = som_strdup(s);
  return v;
}

static SomJson *yc_null(const char *s) {
  if (strcmp(s, "") == 0 || strcmp(s, "null") == 0 || strcmp(s, "Null") == 0 ||
      strcmp(s, "NULL") == 0 || strcmp(s, "~") == 0)
    return yc_new(SOM_JSON_NULL);
  return NULL;
}

static SomJson *yc_bool(const char *s) {
  int t = strcmp(s, "true") == 0 || strcmp(s, "True") == 0 ||
          strcmp(s, "TRUE") == 0;
  int f = strcmp(s, "false") == 0 || strcmp(s, "False") == 0 ||
          strcmp(s, "FALSE") == 0;
  if (!t && !f)
    return NULL;
  SomJson *v = yc_new(SOM_JSON_BOOL);
  v->as.boolean = t;
  return v;
}

/* `package:yaml`'s `_parseNumberValue`. */
static SomJson *yc_number(const char *s, int allow_int, int allow_float) {
  size_t len = strlen(s);
  if (len == 0)
    return NULL;
  char first = s[0];
  if (allow_int && len == 1)
    return first >= '0' && first <= '9' ? yc_int(first - '0') : NULL;
  char second = s[1];
  if (allow_int && first == '0') {
    if (second == 'x') {
      const char *h = s + 2;
      if (*h == '\0')
        return NULL;
      unsigned long long n = 0;
      for (; *h != '\0'; h++) {
        int d = yp_hex(*h);
        if (d < 0 || n > 0x0FFFFFFFFFFFFFFFULL)
          return NULL;
        n = n * 16 + (unsigned long long)d;
      }
      return yc_int((long long)n);
    }
    if (second == 'o') {
      const char *o = s + 2;
      int neg = 0;
      if (*o == '+' || *o == '-') {
        neg = *o == '-';
        o++;
      }
      if (*o == '\0')
        return NULL;
      long long n = 0;
      for (; *o != '\0'; o++) {
        if (*o < '0' || *o > '7' || n > (0x7FFFFFFFFFFFFFFFLL >> 3))
          return NULL;
        n = n * 8 + (*o - '0');
      }
      return yc_int(neg ? -n : n);
    }
  }
  if ((first >= '0' && first <= '9') ||
      ((first == '+' || first == '-') && second >= '0' && second <= '9')) {
    long long n;
    if (allow_int && yc_int10(s, &n))
      return yc_int(n);
    double d;
    if (allow_float && yc_double(s, &d))
      return yc_float(d);
    return NULL;
  }
  if (!allow_float)
    return NULL;
  if ((first == '.' && second >= '0' && second <= '9') ||
      ((first == '-' || first == '+') && second == '.')) {
    if (len == 5) {
      if (strcmp(s, "+.inf") == 0 || strcmp(s, "+.Inf") == 0 ||
          strcmp(s, "+.INF") == 0)
        return yc_float(INFINITY);
      if (strcmp(s, "-.inf") == 0 || strcmp(s, "-.Inf") == 0 ||
          strcmp(s, "-.INF") == 0)
        return yc_float(-INFINITY);
    }
    double d;
    return yc_double(s, &d) ? yc_float(d) : NULL;
  }
  if (len == 4 && first == '.') {
    if (strcmp(s, ".inf") == 0 || strcmp(s, ".Inf") == 0 ||
        strcmp(s, ".INF") == 0)
      return yc_float(INFINITY);
    if (strcmp(s, ".nan") == 0 || strcmp(s, ".NaN") == 0 ||
        strcmp(s, ".NAN") == 0)
      return yc_float(NAN);
  }
  return NULL;
}

/* A plain scalar typed by the core schema (`_tryParseScalar`); NULL for a
 * string. */
static SomJson *yc_try(const char *s) {
  size_t len = strlen(s);
  if (len == 0)
    return yc_new(SOM_JSON_NULL);
  char first = s[0];
  switch (first) {
  case '.':
  case '+':
  case '-':
    return yc_number(s, 1, 1);
  case 'n':
  case 'N':
    return len == 4 ? yc_null(s) : NULL;
  case 't':
  case 'T':
    return len == 4 ? yc_bool(s) : NULL;
  case 'f':
  case 'F':
    return len == 5 ? yc_bool(s) : NULL;
  case '~':
    return len == 1 ? yc_new(SOM_JSON_NULL) : NULL;
  default:
    return first >= '0' && first <= '9' ? yc_number(s, 1, 1) : NULL;
  }
}

#define YC_TAG "tag:yaml.org,2002:"

/* The loader error `package:yaml` raises without a span: a one-character
 * `!!float` scalar makes it read a second character that is not there (a
 * RangeError, reported without a line). */
static const char YC_RANGE_ERROR[] =
    "RangeError (index): Invalid value: Only valid value is 0: 1";

/* Whether a tag is a local one (`!name`): a scalar so tagged is a string, a
 * collection is accepted, as `package:yaml` reads them. */
static int yc_local_tag(const char *tag) {
  return tag[0] == '!' && tag[1] != '\0';
}

/* The value of a scalar node; NULL with `*err` set for a tag that does not
 * fit it. */
static SomJson *yc_scalar(const Yn *n, const char **err) {
  const char *tag = n->tag;
  if (tag == NULL) {
    if (n->plain) {
      SomJson *v = yc_try(n->text);
      return v != NULL ? v : yc_str(n->text);
    }
    return yc_str(n->text);
  }
  if (strcmp(tag, "!") == 0 || strcmp(tag, YC_TAG "str") == 0 ||
      yc_local_tag(tag))
    return yc_str(n->text);
  SomJson *v = NULL;
  if (strcmp(tag, YC_TAG "null") == 0) {
    v = yc_null(n->text);
    if (v == NULL)
      *err = "an invalid null scalar";
  } else if (strcmp(tag, YC_TAG "bool") == 0) {
    v = yc_bool(n->text);
    if (v == NULL)
      *err = "an invalid bool scalar";
  } else if (strcmp(tag, YC_TAG "int") == 0) {
    v = yc_number(n->text, 1, 0);
    if (v == NULL)
      *err = "an invalid int scalar";
  } else if (strcmp(tag, YC_TAG "float") == 0) {
    if (strlen(n->text) == 1) {
      *err = YC_RANGE_ERROR;
      return NULL;
    }
    v = yc_number(n->text, 0, 1);
    if (v == NULL)
      *err = "an invalid float scalar";
  } else {
    *err = "an undefined tag";
  }
  return v;
}

static char *yp_key_identity(const Yn *k) {
  if (k->kind == YN_ALIAS)
    k = k->target;
  SomBuf b;
  som_buf_init(&b);
  if (k->kind != YN_SCALAR) {
    char addr[64];
    snprintf(addr, sizeof(addr), "c:%p", (const void *)k);
    som_buf_puts(&b, addr);
    return som_buf_take(&b);
  }
  const char *err = NULL;
  SomJson *v = yc_scalar(k, &err);
  if (v == NULL) {
    som_buf_puts(&b, "x:");
    som_buf_puts(&b, k->text);
    return som_buf_take(&b);
  }
  char num[64];
  switch (v->type) {
  case SOM_JSON_NULL:
    som_buf_puts(&b, "n");
    break;
  case SOM_JSON_BOOL:
    som_buf_puts(&b, v->as.boolean ? "b:1" : "b:0");
    break;
  case SOM_JSON_INT:
    snprintf(num, sizeof(num), "d:%.17g", (double)v->as.integer);
    som_buf_puts(&b, num);
    break;
  case SOM_JSON_FLOAT:
    snprintf(num, sizeof(num), "d:%.17g", v->as.real);
    som_buf_puts(&b, num);
    break;
  default:
    som_buf_puts(&b, "s:");
    som_buf_puts(&b, v->as.str);
    break;
  }
  som_json_free(v);
  return som_buf_take(&b);
}

/* ---- the value ----------------------------------------------------------- */

typedef struct {
  const Yp *p;
  SpecEmbeddedParse *out;
  size_t lines_cap, errors_cap;
  size_t nodes;
  int stop; /* a loader error: the value is not built */
} Yconv;

static void yv_error(Yconv *c, const char *message, int line) {
  SpecEmbeddedParse *o = c->out;
  if (o->errors_len == c->errors_cap) {
    c->errors_cap = c->errors_cap ? c->errors_cap * 2 : 4;
    o->errors =
        realloc(o->errors, c->errors_cap * sizeof(SpecEmbeddedParseError));
  }
  o->errors[o->errors_len].message = som_strdup(message);
  o->errors[o->errors_len].line = line;
  o->errors_len++;
}

static void yv_line(Yconv *c, const char *pointer, int line) {
  SpecEmbeddedParse *o = c->out;
  if (o->lines_len == c->lines_cap) {
    c->lines_cap = c->lines_cap ? c->lines_cap * 2 : 16;
    o->lines = realloc(o->lines, c->lines_cap * sizeof(SpecEmbeddedLine));
  }
  o->lines[o->lines_len].pointer = som_strdup(pointer);
  o->lines[o->lines_len].line = line;
  o->lines_len++;
}

/* Checks the tags in document order (a loader error stops the read, as
 * `package:yaml`'s loader throws). Returns 0 after recording the error. */
static int yv_tags(Yconv *c, const Yn *n) {
  if (n->kind == YN_ALIAS)
    return 1;
  if (n->kind == YN_SCALAR) {
    const char *err = NULL;
    SomJson *v = yc_scalar(n, &err);
    if (v == NULL) {
      yv_error(c, err, err == YC_RANGE_ERROR ? 0 : n->line);
      return 0;
    }
    som_json_free(v);
    return 1;
  }
  if (n->tag != NULL && strcmp(n->tag, "!") != 0 && !yc_local_tag(n->tag) &&
      strcmp(n->tag, n->kind == YN_SEQ ? YC_TAG "seq" : YC_TAG "map") != 0) {
    yv_error(c,
             n->kind == YN_SEQ ? "an invalid tag for a sequence"
                               : "an invalid tag for a mapping",
             n->line);
    return 0;
  }
  for (size_t i = 0; i < n->len; i++) {
    if (!yv_tags(c, n->kids[i]))
      return 0;
  }
  return 1;
}

static char *yv_child(const char *pointer, const char *key) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, pointer);
  som_buf_putc(&b, '/');
  for (const char *q = key; *q != '\0'; q++) {
    if (*q == '~')
      som_buf_puts(&b, "~0");
    else if (*q == '/')
      som_buf_puts(&b, "~1");
    else
      som_buf_putc(&b, *q);
  }
  return som_buf_take(&b);
}

static SomJson *yv_convert(Yconv *c, const Yn *n, const char *pointer) {
  if (n->kind == YN_ALIAS)
    n = n->target;
  if (++c->nodes > 1000000) {
    if (!c->stop)
      yv_error(c, "the YAML expands to too many nodes", n->line);
    c->stop = 1;
    return yc_new(SOM_JSON_NULL);
  }
  yv_line(c, pointer, n->line);
  if (n->kind == YN_MAP) {
    SomJson *obj = yc_new(SOM_JSON_OBJECT);
    obj->as.object.members = calloc(n->len / 2 + 1, sizeof(SomJsonMember));
    for (size_t i = 0; i + 1 < n->len; i += 2) {
      const Yn *key = n->kids[i];
      if (key->kind == YN_ALIAS)
        key = key->target;
      SomJson *kv = NULL;
      if (key->kind == YN_SCALAR) {
        const char *err = NULL;
        kv = yc_scalar(key, &err);
      }
      if (kv == NULL || kv->type != SOM_JSON_STR) {
        const Yn *src = n->kids[i];
        char *raw = som_strdup_n(c->p->s + src->start, src->end - src->start);
        size_t a = 0, z = strlen(raw);
        while (a < z && (yp_ws(raw[a]) || raw[a] == '\n'))
          a++;
        while (z > a && (yp_ws(raw[z - 1]) || raw[z - 1] == '\n'))
          z--;
        SomBuf m;
        som_buf_init(&m);
        som_buf_puts(&m, "map key ");
        som_buf_putn(&m, raw + a, z - a);
        som_buf_puts(&m, " is not a string");
        char *message = som_buf_take(&m);
        yv_error(c, message, src->line);
        free(message);
        free(raw);
        som_json_free(kv);
        continue;
      }
      char *child = yv_child(pointer, kv->as.str);
      SomJson *value = yv_convert(c, n->kids[i + 1], child);
      free(child);
      SomJsonMember *m = &obj->as.object.members[obj->as.object.len++];
      m->key = kv->as.str;
      kv->as.str = NULL;
      m->value = value;
      free(kv);
    }
    return obj;
  }
  if (n->kind == YN_SEQ) {
    SomJson *arr = yc_new(SOM_JSON_ARRAY);
    arr->as.array.items = calloc(n->len + 1, sizeof(SomJson *));
    for (size_t i = 0; i < n->len; i++) {
      char index[32];
      snprintf(index, sizeof(index), "%zu", i);
      char *child = yv_child(pointer, index);
      arr->as.array.items[arr->as.array.len++] =
          yv_convert(c, n->kids[i], child);
      free(child);
    }
    return arr;
  }
  const char *err = NULL;
  SomJson *v = yc_scalar(n, &err);
  return v != NULL ? v : yc_str(n->text);
}

/* The 1-based line of the first comment: a `#` at the start of a line or
 * after a blank that lies inside no scalar. */
static int yv_comment_line(const Yp *p) {
  size_t offset = 0;
  int line = 1;
  for (size_t i = 0; i <= p->n; i++) {
    if (i == p->n || p->s[i] == '\n') {
      offset = i + 1;
      line++;
      continue;
    }
    if (p->s[i] != '#')
      continue;
    if (i > offset && p->s[i - 1] != ' ' && p->s[i - 1] != '\t')
      continue;
    int inside = 0;
    for (size_t k = 0; k + 1 < p->nspans && !inside; k += 2)
      inside = i >= p->spans[k] && i < p->spans[k + 1];
    if (!inside)
      return line;
  }
  return 0;
}

void spec_embedded_parse_yaml(const char *text, SpecEmbeddedParse *out) {
  memset(out, 0, sizeof(*out));
  Yp p;
  memset(&p, 0, sizeof(p));
  /* CR LF read as LF */
  SomBuf b;
  som_buf_init(&b);
  for (const char *q = text; *q != '\0'; q++) {
    if (q[0] == '\r' && q[1] == '\n')
      continue;
    som_buf_putc(&b, *q);
  }
  p.n = b.len;
  p.s = som_buf_take(&b);
  p.nl = 1;
  for (size_t i = 0; i < p.n; i++) {
    if (p.s[i] == '\n')
      p.nl++;
  }
  p.ls = malloc(p.nl * sizeof(size_t));
  p.ls[0] = 0;
  for (size_t i = 0, k = 1; i < p.n; i++) {
    if (p.s[i] == '\n')
      p.ls[k++] = i + 1;
  }

  Yn *root = yp_document(&p);
  Yconv c;
  memset(&c, 0, sizeof(c));
  c.p = &p;
  c.out = out;
  if (p.failed) {
    SomBuf m;
    som_buf_init(&m);
    som_buf_puts(&m, SPEC_EMBEDDED_PARSER_PREFIX);
    som_buf_puts(&m, p.err);
    char *message = som_buf_take(&m);
    yv_error(&c, message, yp_line(&p, p.err_pos));
    free(message);
  } else if (yv_tags(&c, root)) {
    SomJson *value = yv_convert(&c, root, "");
    if (out->errors_len > 0) {
      som_json_free(value);
    } else {
      out->value = value;
      out->comment_line = yv_comment_line(&p);
    }
  } else {
    /* the loader's message is the reader's own */
    char *loader = out->errors[0].message;
    SomBuf m;
    som_buf_init(&m);
    som_buf_puts(&m, SPEC_EMBEDDED_PARSER_PREFIX);
    som_buf_puts(&m, loader);
    out->errors[0].message = som_buf_take(&m);
    free(loader);
  }
  yn_free(root);
  for (size_t i = 0; i < p.na; i++)
    free(p.anchors[i].name);
  free(p.anchors);
  free(p.spans);
  free(p.ls);
  free(p.err);
  free(p.s);
}

void spec_embedded_parse_free(SpecEmbeddedParse *p) {
  som_json_free(p->value);
  for (size_t i = 0; i < p->lines_len; i++)
    free(p->lines[i].pointer);
  free(p->lines);
  for (size_t i = 0; i < p->errors_len; i++)
    free(p->errors[i].message);
  free(p->errors);
  memset(p, 0, sizeof(*p));
}

int spec_embedded_parse_line_of(const SpecEmbeddedParse *p,
                                const char *pointer) {
  size_t len = strlen(pointer);
  for (;;) {
    for (size_t i = 0; i < p->lines_len; i++) {
      if (strlen(p->lines[i].pointer) == len &&
          strncmp(p->lines[i].pointer, pointer, len) == 0)
        return p->lines[i].line;
    }
    if (len == 0)
      return 0;
    while (len > 0 && pointer[len - 1] != '/')
      len--;
    if (len > 0)
      len--; /* drop the `/` */
  }
}

/* ---- the full reader, for the codec --------------------------------------
 * (spec_embedded_internal.h) */

struct SpecYamlFull {
  Yp p;
  Yn *root;
};

SpecYamlFull *spec_yaml_full_read(const char *text, char **err) {
  SpecYamlFull *f = calloc(1, sizeof(SpecYamlFull));
  Yp *p = &f->p;
  SomBuf b;
  som_buf_init(&b);
  for (const char *q = text; *q != '\0'; q++) {
    if (q[0] == '\r' && q[1] == '\n')
      continue;
    som_buf_putc(&b, *q);
  }
  p->n = b.len;
  p->s = som_buf_take(&b);
  p->nl = 1;
  for (size_t i = 0; i < p->n; i++) {
    if (p->s[i] == '\n')
      p->nl++;
  }
  p->ls = malloc(p->nl * sizeof(size_t));
  p->ls[0] = 0;
  for (size_t i = 0, k = 1; i < p->n; i++) {
    if (p->s[i] == '\n')
      p->ls[k++] = i + 1;
  }
  f->root = yp_document(p);
  if (p->failed) {
    if (err != NULL) {
      char line[32];
      snprintf(line, sizeof line, "%d", yp_line(p, p->err_pos));
      SomBuf m;
      som_buf_init(&m);
      som_buf_puts(&m, p->err);
      som_buf_puts(&m, " (line ");
      som_buf_puts(&m, line);
      som_buf_puts(&m, ")");
      *err = som_buf_take(&m);
    }
    spec_yaml_full_free(f);
    return NULL;
  }
  return f;
}

void spec_yaml_full_free(SpecYamlFull *f) {
  if (f == NULL)
    return;
  Yp *p = &f->p;
  yn_free(f->root);
  for (size_t i = 0; i < p->na; i++)
    free(p->anchors[i].name);
  free(p->anchors);
  free(p->spans);
  free(p->ls);
  free(p->err);
  free(p->s);
  free(f);
}

static const Yn *yf_deref(const SpecYamlNode *n) {
  const Yn *y = (const Yn *)n;
  return y != NULL && y->kind == YN_ALIAS ? y->target : y;
}

const SpecYamlNode *spec_yaml_full_root(const SpecYamlFull *f) {
  return f == NULL ? NULL : (const SpecYamlNode *)f->root;
}

int spec_yaml_full_is_map(const SpecYamlNode *n) {
  const Yn *y = yf_deref(n);
  return y != NULL && y->kind == YN_MAP;
}

int spec_yaml_full_is_scalar(const SpecYamlNode *n) {
  const Yn *y = yf_deref(n);
  return y != NULL && y->kind == YN_SCALAR;
}

size_t spec_yaml_full_map_len(const SpecYamlNode *n) {
  const Yn *y = yf_deref(n);
  return y != NULL && y->kind == YN_MAP ? y->len / 2 : 0;
}

const SpecYamlNode *spec_yaml_full_map_key(const SpecYamlNode *n, size_t i) {
  const Yn *y = yf_deref(n);
  return (const SpecYamlNode *)y->kids[2 * i];
}

const SpecYamlNode *spec_yaml_full_map_value(const SpecYamlNode *n,
                                             size_t i) {
  const Yn *y = yf_deref(n);
  return (const SpecYamlNode *)y->kids[2 * i + 1];
}

char *spec_yaml_full_key_text(const SpecYamlNode *k) {
  const Yn *y = yf_deref(k);
  if (y == NULL || y->kind != YN_SCALAR)
    return NULL;
  const char *err = NULL;
  SomJson *v = yc_scalar(y, &err);
  char *out;
  if (v != NULL && v->type == SOM_JSON_STR)
    out = som_strdup(v->as.str);
  else
    out = som_strdup(y->text != NULL ? y->text : "");
  som_json_free(v);
  return out;
}

const SpecYamlNode *spec_yaml_full_child(const SpecYamlNode *map,
                                         const char *key) {
  if (!spec_yaml_full_is_map(map))
    return NULL;
  for (size_t i = 0; i < spec_yaml_full_map_len(map); i++) {
    const SpecYamlNode *k = spec_yaml_full_map_key(map, i);
    if (!spec_yaml_full_is_scalar(k))
      continue;
    char *text = spec_yaml_full_key_text(k);
    int hit = strcmp(text, key) == 0;
    free(text);
    if (hit)
      return spec_yaml_full_map_value(map, i);
  }
  return NULL;
}

static SomJson *yf_value(const Yn *n, char **err) {
  if (n->kind == YN_ALIAS)
    n = n->target;
  if (n->kind == YN_MAP) {
    SomJson *obj = yc_new(SOM_JSON_OBJECT);
    obj->as.object.members = calloc(n->len / 2 + 1, sizeof(SomJsonMember));
    for (size_t i = 0; i + 1 < n->len; i += 2) {
      const Yn *key = n->kids[i];
      if (key->kind == YN_ALIAS)
        key = key->target;
      SomJson *kv = NULL;
      if (key->kind == YN_SCALAR) {
        const char *e = NULL;
        kv = yc_scalar(key, &e);
      }
      if (kv == NULL || kv->type != SOM_JSON_STR) {
        som_json_free(kv);
        som_json_free(obj);
        if (err != NULL)
          *err = som_strdup("a map key is not a string");
        return NULL;
      }
      SomJson *value = yf_value(n->kids[i + 1], err);
      if (value == NULL) {
        som_json_free(kv);
        som_json_free(obj);
        return NULL;
      }
      SomJsonMember *m = &obj->as.object.members[obj->as.object.len++];
      m->key = kv->as.str;
      kv->as.str = NULL;
      m->value = value;
      free(kv);
    }
    return obj;
  }
  if (n->kind == YN_SEQ) {
    SomJson *arr = yc_new(SOM_JSON_ARRAY);
    arr->as.array.items = calloc(n->len + 1, sizeof(SomJson *));
    for (size_t i = 0; i < n->len; i++) {
      SomJson *item = yf_value(n->kids[i], err);
      if (item == NULL) {
        som_json_free(arr);
        return NULL;
      }
      arr->as.array.items[arr->as.array.len++] = item;
    }
    return arr;
  }
  const char *e = NULL;
  SomJson *v = yc_scalar(n, &e);
  return v != NULL ? v : yc_str(n->text);
}

SomJson *spec_yaml_full_value(const SpecYamlNode *node, char **err) {
  return node == NULL ? NULL : yf_value((const Yn *)node, err);
}
