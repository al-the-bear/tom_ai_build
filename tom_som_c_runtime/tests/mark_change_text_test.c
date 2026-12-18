/* `spec_mark_change_text_in_line` for a stretch inside a line (SOM §11.9.3) —
 * a port of the stretch group of the Dart runtime's
 * `mark_change_text_test.dart`. The line's text around the stretch is given:
 * its marks are checked in the line, and it is never marked with whole-line
 * marks (track changes mark the reviewer's stretch after another author's
 * mark). Exit status 0 when every check passes. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tom_som_c_runtime.h"

#define ALICE "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}"

static int g_checks = 0;
static int g_failures = 0;

static void check(const char *name, int cond, const char *detail) {
  ++g_checks;
  if (cond)
    return;
  ++g_failures;
  if (detail != NULL && detail[0] != '\0')
    fprintf(stderr, "FAIL %s: %s\n", name, detail);
  else
    fprintf(stderr, "FAIL %s\n", name);
}

static char *cat3(const char *a, const char *b, const char *c) {
  size_t la = strlen(a), lb = strlen(b), lc = strlen(c);
  char *out = malloc(la + lb + lc + 1);
  memcpy(out, a, la);
  memcpy(out + la, b, lb);
  memcpy(out + la + lb, c, lc + 1);
  return out;
}

static int str_eq_free(char *got, const char *want) {
  int ok = strcmp(got, want) == 0;
  free(got);
  return ok;
}

static void words_after_another_authors_mark(void) {
  SpecMarkedChange r =
      spec_mark_change_text_in_line("…", " only…", "Shown " ALICE, "");
  check("ellipsis.exact", r.exact, r.text);
  check("ellipsis.oneLine", strchr(r.text, '\n') == NULL, r.text);
  char *line = cat3("Shown " ALICE, r.text, "");
  check("ellipsis.accept",
        str_eq_free(spec_apply_inline_marks_text(line, 1),
                    "Shown on kiosks only…"),
        line);
  check("ellipsis.reject",
        str_eq_free(spec_apply_inline_marks_text(line, 0), "Shown …"), line);
  free(line);
  spec_marked_change_free(&r);
}

static void whole_value_keeps_whole_line_marks(void) {
  SpecMarkedChange r = spec_mark_change_text_in_line("…", " only…", "", NULL);
  check("wholeValue", strcmp(r.text, "{-- … --}\n {++ only… ++}") == 0, r.text);
  spec_marked_change_free(&r);
}

static int is_letter_or_quote(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '"';
}

/* Whether `word` stands at `l + i` glued to a letter or quote on `side`
 * (after it: 1, before it: 0). */
static int glued_at(const char *l, size_t i, const char *word, int after) {
  size_t n = strlen(word);
  if (strncmp(l + i, word, n) != 0)
    return 0;
  if (after)
    return is_letter_or_quote(l[i + n]);
  return i > 0 && is_letter_or_quote(l[i - 1]);
}

/* Lines as an edit leaves them: single spaces, none at a line's ends or
 * before closing punctuation, words not glued together
 * (`(only|more)[A-Za-z"]|[A-Za-z"](only|and)`). */
static int odd(const char *l) {
  size_t n = strlen(l);
  if (strstr(l, "  ") != NULL)
    return 1;
  if (n > 0 && (l[0] == ' ' || l[0] == '\t' || l[0] == '\n' ||
                l[n - 1] == ' ' || l[n - 1] == '\t' || l[n - 1] == '\n'))
    return 1;
  for (size_t i = 0; i + 1 < n; i++) {
    if (l[i] == ' ' && strchr(".,;:!?)]", l[i + 1]) != NULL)
      return 1;
  }
  for (size_t i = 0; i < n; i++) {
    if (glued_at(l, i, "only", 1) || glued_at(l, i, "more", 1) ||
        glued_at(l, i, "only", 0) || glued_at(l, i, "and", 0))
      return 1;
  }
  return 0;
}

/* Every embedded stretch round-trips in its line and adds no line. A stretch
 * at the start of a line (nothing before it) that gains white space in front
 * is left out: no mark inside a line can hold white space a line starts
 * with. */
static void every_embedded_stretch_round_trips(void) {
  const char *befores[] = {"X ", "X", ("Shown " ALICE), "A {-- gone --} b ",
                           ""};
  const char *afters[] = {"", " next.", ".", " {++ more ++} end"};
  const char *olds[] = {"…",      "foo bar", "— so", "\"quoted\"",
                        ". Next", "x",       ""};
  int count = 0;
  for (size_t bi = 0; bi < sizeof(befores) / sizeof(*befores); bi++) {
    const char *before = befores[bi];
    for (size_t ai = 0; ai < sizeof(afters) / sizeof(*afters); ai++) {
      const char *after = afters[ai];
      if (before[0] == '\0' && after[0] == '\0')
        continue; /* a whole line */
      for (size_t oi = 0; oi < sizeof(olds) / sizeof(*olds); oi++) {
        const char *old_value = olds[oi];
        char *news[6] = {
            cat3(" only", old_value, ""), cat3("only ", old_value, ""),
            cat3(old_value, " only", ""), cat3(old_value, " and more", ""),
            cat3("only", "", ""),         cat3(" and more", old_value, "")};
        for (size_t ni = 0; ni < 6; ni++) {
          const char *new_value = news[ni];
          int seen = 0;
          for (size_t pi = 0; pi < ni; pi++)
            seen |= strcmp(news[pi], new_value) == 0;
          if (seen || strcmp(new_value, old_value) == 0)
            continue;
          if (before[0] == '\0' && new_value[0] == ' ')
            continue;
          char *old_line = cat3(before, old_value, after);
          char *new_line = cat3(before, new_value, after);
          char *plain_old = spec_apply_inline_marks_text(old_line, 0);
          char *plain_new = spec_apply_inline_marks_text(new_line, 1);
          if (!(odd(old_line) || odd(new_line) || odd(plain_old) ||
                odd(plain_new))) {
            SpecMarkedChange r = spec_mark_change_text_in_line(
                old_value, new_value, before, after);
            char what[1024];
            snprintf(what, sizeof(what), "'%s' + '%s' -> '%s' + '%s': '%s'",
                     before, old_value, new_value, after, r.text);
            check("stretch.exact", r.exact, what);
            check("stretch.oneLine", strchr(r.text, '\n') == NULL, what);
            char *line = cat3(before, r.text, after);
            check("stretch.accept",
                  str_eq_free(spec_apply_inline_marks_text(line, 1), plain_new),
                  what);
            check("stretch.reject",
                  str_eq_free(spec_apply_inline_marks_text(line, 0), plain_old),
                  what);
            free(line);
            spec_marked_change_free(&r);
            count++;
          }
          free(old_line);
          free(new_line);
          free(plain_old);
          free(plain_new);
        }
        for (size_t ni = 0; ni < 6; ni++)
          free(news[ni]);
      }
    }
  }
  char detail[64];
  snprintf(detail, sizeof(detail), "%d stretch cases, want 438", count);
  check("stretch.count", count == 438, detail);
}

int main(void) {
  words_after_another_authors_mark();
  whole_value_keeps_whole_line_marks();
  every_embedded_stretch_round_trips();
  if (g_failures == 0) {
    printf("mark_change_text_test: all %d checks passed.\n", g_checks);
    return 0;
  }
  fprintf(stderr, "mark_change_text_test: %d of %d checks FAILED\n", g_failures,
          g_checks);
  return 1;
}
