/* spec_reference_aliases — see src/spec_reference_aliases_internal.h. A port
 * of the Dart `spec_reference_aliases.dart`. */
#include "spec_reference_aliases_internal.h"

#include <stdlib.h>
#include <string.h>

static int is_space(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

static int is_letter(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

static int is_digit(char c) { return c >= '0' && c <= '9'; }

/* `^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)`, group 1. The pattern needs no
 * backtracking: the letters and digits stop at the one hyphen, the digits at
 * the first other character. */
char *spec_headline_number(const char *headline) {
  const char *p = headline;
  while (is_space(*p))
    p++;
  const char *start = p;
  if (!is_letter(*p))
    return NULL;
  p++;
  while (is_letter(*p) || is_digit(*p))
    p++;
  if (*p != '-')
    return NULL;
  p++;
  if (!is_digit(*p))
    return NULL;
  while (is_digit(*p))
    p++;
  if (*p != '\0' && !is_space(*p))
    return NULL;
  return som_strdup_n(start, (size_t)(p - start));
}

static char *trim_dup(const char *s) {
  const char *b = s;
  while (is_space(*b))
    b++;
  const char *e = b + strlen(b);
  while (e > b && is_space(e[-1]))
    e--;
  return som_strdup_n(b, (size_t)(e - b));
}

/* Records that entry `id` carries `name`: the first owner is kept, a second
 * one marks the name shared (an empty owner). */
static void own(SomMap *owners, const char *name, const char *id) {
  const char *was = som_map_get(owners, name);
  if (was == NULL)
    som_map_set(owners, name, id);
  else if (was[0] != '\0' && strcmp(was, id) != 0)
    som_map_set(owners, name, "");
}

void spec_reference_aliases(const SomMap *headlines, SomMap *out) {
  som_map_init(out);
  SomMap owners;
  som_map_init(&owners);
  for (size_t i = 0; i < headlines->len; i++) {
    const char *id = headlines->entries[i].key;
    char *text = trim_dup(headlines->entries[i].val);
    if (text[0] != '\0') {
      own(&owners, text, id);
      char *number = spec_headline_number(text);
      if (number != NULL && strcmp(number, text) != 0)
        own(&owners, number, id);
      free(number);
    }
    free(text);
  }
  for (size_t i = 0; i < owners.len; i++) {
    const char *name = owners.entries[i].key;
    const char *id = owners.entries[i].val;
    if (id[0] != '\0' && som_map_get(headlines, name) == NULL)
      som_map_set(out, name, id);
  }
  som_map_free(&owners);
}
