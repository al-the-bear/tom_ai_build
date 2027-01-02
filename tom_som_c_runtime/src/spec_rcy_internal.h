/* spec_rcy_internal — small helpers shared by the release-cycle tools of
 * this runtime (spec_version_compare, spec_diff, spec_round_end,
 * spec_section_history, spec_release_report): a stable merge sort, string
 * tests and formatting. Private to those files (every function static). */
#ifndef SPEC_RCY_INTERNAL_H
#define SPEC_RCY_INTERNAL_H

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "som_util.h"

#if defined(__GNUC__) || defined(__clang__)
#define RCY_UNUSED __attribute__((unused))
#else
#define RCY_UNUSED
#endif

/* A stable merge sort of `n` elements of `size` bytes at `base`, by `cmp`
 * with the context `ctx`. */
typedef int (*RcyCmp)(const void *a, const void *b, void *ctx);

RCY_UNUSED static void rcy_sort(void *base, size_t n, size_t size, RcyCmp cmp,
                                void *ctx) {
  if (n < 2)
    return;
  char *a = (char *)base;
  char *tmp = (char *)malloc(n * size);
  for (size_t width = 1; width < n; width *= 2) {
    for (size_t lo = 0; lo < n; lo += 2 * width) {
      size_t mid = lo + width < n ? lo + width : n;
      size_t hi = lo + 2 * width < n ? lo + 2 * width : n;
      size_t i = lo, j = mid, k = lo;
      while (i < mid && j < hi) {
        if (cmp(a + j * size, a + i * size, ctx) < 0) {
          memcpy(tmp + k * size, a + j * size, size);
          j++;
        } else {
          memcpy(tmp + k * size, a + i * size, size);
          i++;
        }
        k++;
      }
      while (i < mid) {
        memcpy(tmp + k * size, a + i * size, size);
        i++;
        k++;
      }
      while (j < hi) {
        memcpy(tmp + k * size, a + j * size, size);
        j++;
        k++;
      }
    }
    memcpy(a, tmp, n * size);
  }
  free(tmp);
}

static int rcy_str_cmp(const void *a, const void *b, void *ctx) {
  (void)ctx;
  return strcmp(*(char *const *)a, *(char *const *)b);
}

/* Sorts a string list by byte order. */
RCY_UNUSED static void rcy_sort_strs(SomStrList *l) {
  rcy_sort(l->items, l->len, sizeof(char *), rcy_str_cmp, NULL);
}

RCY_UNUSED static int rcy_starts(const char *s, const char *prefix) {
  return strncmp(s, prefix, strlen(prefix)) == 0;
}

/* Whether `path` is `prefix` or lies below it (`prefix/…`). */
RCY_UNUSED static int rcy_under(const char *path, const char *prefix) {
  size_t n = strlen(prefix);
  return strncmp(path, prefix, n) == 0 && (path[n] == '\0' || path[n] == '/');
}

RCY_UNUSED static int rcy_eq(const char *a, const char *b) {
  if (a == NULL || b == NULL)
    return a == b;
  return strcmp(a, b) == 0;
}

/* The index of `s` in `l`, -1 when absent. */
RCY_UNUSED static long rcy_index_of(const SomStrList *l, const char *s) {
  for (size_t i = 0; l != NULL && i < l->len; i++) {
    if (strcmp(l->items[i], s) == 0)
      return (long)i;
  }
  return -1;
}

/* Pushes a copy of `s` unless `l` holds it; 1 when pushed. */
RCY_UNUSED static int rcy_add(SomStrList *l, const char *s) {
  if (som_strlist_contains(l, s))
    return 0;
  som_strlist_push_copy(l, s);
  return 1;
}

/* A formatted owned string. */
RCY_UNUSED static char *rcy_fmt(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  int n = vsnprintf(NULL, 0, f, ap);
  va_end(ap);
  char *out = (char *)malloc((size_t)(n < 0 ? 0 : n) + 1);
  va_start(ap, f);
  vsnprintf(out, (size_t)(n < 0 ? 0 : n) + 1, f, ap);
  va_end(ap);
  return out;
}

/* A copy of `s`, NULL for NULL. */
RCY_UNUSED static char *rcy_dup(const char *s) {
  return s == NULL ? NULL : som_strdup(s);
}

/* Whether `c` is white space as Dart's `trim` and `\s` read it (ASCII). */
RCY_UNUSED static int rcy_space(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

/* Whether `s` (the first `n` bytes) is white space alone (empty included). */
RCY_UNUSED static int rcy_blank_n(const char *s, size_t n) {
  for (size_t i = 0; i < n; i++) {
    if (!rcy_space(s[i]))
      return 0;
  }
  return 1;
}

RCY_UNUSED static int rcy_blank(const char *s) {
  return rcy_blank_n(s, strlen(s));
}

/* `s` split on `sep` (every part kept), into `out` (initialised here). */
RCY_UNUSED static void rcy_split(const char *s, char sep, SomStrList *out) {
  som_strlist_init(out);
  const char *start = s;
  for (const char *p = s;; p++) {
    if (*p == sep || *p == '\0') {
      som_strlist_push(out, som_strdup_n(start, (size_t)(p - start)));
      if (*p == '\0')
        break;
      start = p + 1;
    }
  }
}

/* `l` joined by `sep`. */
RCY_UNUSED static char *rcy_join(const SomStrList *l, const char *sep) {
  return som_strlist_join(l, sep);
}

#endif /* SPEC_RCY_INTERNAL_H */
