/* spec_change_items — see include/spec_change_items.h. The patterns of the
 * reference are read by hand (the runtime has no regular expression engine
 * of its own for them). */
#include "spec_change_items.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

const char *const SPEC_RELEASE_VERSION_SOURCE =
    "(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)"
    "(?:-[0-9A-Za-z.-]+)?(?:\\+[0-9A-Za-z.-]+)?";

static int is_digit(char c) { return c >= '0' && c <= '9'; }

static int is_ident(char c) {
  return is_digit(c) || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         c == '.' || c == '-';
}

/* `0|[1-9][0-9]*` at `s[*i]`. */
static int numeric(const char *s, size_t n, size_t *i) {
  if (*i >= n || !is_digit(s[*i]))
    return 0;
  if (s[*i] == '0') {
    (*i)++;
    return 1;
  }
  while (*i < n && is_digit(s[*i]))
    (*i)++;
  return 1;
}

/* Whether the first `n` bytes of `s` are a release version. The regex's
 * pre-release part `[0-9A-Za-z.-]+` runs up to a `+` or the end. */
static int version_n(const char *s, size_t n) {
  size_t i = 0;
  for (int k = 0; k < 3; k++) {
    if (k > 0) {
      if (i >= n || s[i] != '.')
        return 0;
      i++;
    }
    if (!numeric(s, n, &i))
      return 0;
  }
  if (i < n && s[i] == '-') {
    i++;
    size_t start = i;
    while (i < n && is_ident(s[i]))
      i++;
    if (i == start)
      return 0;
  }
  if (i < n && s[i] == '+') {
    i++;
    size_t start = i;
    while (i < n && is_ident(s[i]))
      i++;
    if (i == start)
      return 0;
  }
  return i == n;
}

int spec_is_release_version(const char *version) {
  return version_n(version, strlen(version));
}

int spec_is_change_item_id(const char *id) {
  if (strncmp(id, "CHI-ITEM-", 9) != 0)
    return 0;
  const char *n = id + 9;
  if (*n < '1' || *n > '9')
    return 0;
  for (n++; *n != '\0'; n++) {
    if (!is_digit(*n))
      return 0;
  }
  return 1;
}

int spec_parse_change_item(const char *text, SpecChangeItemName *out) {
  const char *colon = strchr(text, ':');
  if (colon == NULL) {
    if (!spec_is_change_item_id(text))
      return 0;
    out->version = som_strdup("");
    out->id = som_strdup(text);
    return 1;
  }
  if (!version_n(text, (size_t)(colon - text)) ||
      !spec_is_change_item_id(colon + 1))
    return 0;
  out->version = som_strdup_n(text, (size_t)(colon - text));
  out->id = som_strdup(colon + 1);
  return 1;
}

void spec_change_item_name_free(SpecChangeItemName *n) {
  free(n->version);
  free(n->id);
  n->version = NULL;
  n->id = NULL;
}

int spec_is_change_item(const char *text) {
  SpecChangeItemName n;
  if (!spec_parse_change_item(text, &n))
    return 0;
  spec_change_item_name_free(&n);
  return 1;
}

char *spec_changes_problem(const SomStrList *items) {
  for (size_t i = 0; i < items->len; i++) {
    const char *item = items->items[i];
    char n[32];
    snprintf(n, sizeof n, "%zu", i + 1);
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "item ");
    som_buf_puts(&b, n);
    if (item[0] == '\0') {
      som_buf_puts(&b, " is empty");
      return som_buf_take(&b);
    }
    som_buf_puts(&b, " (\"");
    som_buf_puts(&b, item);
    som_buf_puts(&b, "\")");
    if (strchr(item, ' ') != NULL || strchr(item, '\t') != NULL) {
      som_buf_puts(&b, " holds a space");
      return som_buf_take(&b);
    }
    if (!spec_is_change_item(item)) {
      som_buf_puts(&b, " is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>");
      return som_buf_take(&b);
    }
    for (size_t k = 0; k < i; k++) {
      if (strcmp(items->items[k], item) == 0) {
        som_buf_puts(&b, " is named twice");
        return som_buf_take(&b);
      }
    }
    som_buf_free(&b);
  }
  return NULL;
}
