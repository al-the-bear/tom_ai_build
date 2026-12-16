/* spec_document_set_rendition — renditions of a document set (SOM §11.11),
 * and the link targets the Markdown codec gates cross-document links by. A
 * port of `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`. */
#include "spec_document_set_rendition.h"

#include <stdlib.h>
#include <string.h>

/* ---- the link targets ---------------------------------------------------- */

void spec_link_targets_init(SpecLinkTargets *t) {
  t->entries = NULL;
  t->len = 0;
  t->cap = 0;
}

static SpecLinkTargetsEntry *targets_find(const SpecLinkTargets *t,
                                          const char *root) {
  for (size_t i = 0; i < t->len; i++) {
    if (strcmp(t->entries[i].root, root) == 0)
      return &t->entries[i];
  }
  return NULL;
}

void spec_link_targets_add(SpecLinkTargets *t, const char *root,
                           const char *anchor) {
  SpecLinkTargetsEntry *e = targets_find(t, root);
  if (e == NULL) {
    if (t->len == t->cap) {
      size_t cap = t->cap == 0 ? 4 : t->cap * 2;
      t->entries = (SpecLinkTargetsEntry *)realloc(
          t->entries, cap * sizeof(SpecLinkTargetsEntry));
      t->cap = cap;
    }
    e = &t->entries[t->len++];
    e->root = som_strdup(root);
    som_map_init(&e->anchors);
  }
  if (anchor != NULL)
    som_map_set(&e->anchors, anchor, "");
}

const SomMap *spec_link_targets_get(const SpecLinkTargets *t,
                                    const char *root) {
  if (t == NULL || root == NULL)
    return NULL;
  SpecLinkTargetsEntry *e = targets_find(t, root);
  return e != NULL ? &e->anchors : NULL;
}

int spec_link_targets_has(const SpecLinkTargets *t, const SpecRoot *root,
                          const char *anchor) {
  if (t == NULL)
    return 1;
  const char *id = root->section_id != NULL && root->section_id[0] != '\0'
                       ? root->section_id
                       : root->type;
  const SomMap *anchors = spec_link_targets_get(t, id);
  if (anchors == NULL)
    anchors = spec_link_targets_get(t, root->type);
  return anchors != NULL && som_map_get(anchors, anchor) != NULL;
}

void spec_link_targets_free(SpecLinkTargets *t) {
  for (size_t i = 0; i < t->len; i++) {
    free(t->entries[i].root);
    som_map_free(&t->entries[i].anchors);
  }
  free(t->entries);
  spec_link_targets_init(t);
}

/* ---- the set ------------------------------------------------------------- */

void spec_rendition_anchors(const char *markdown, SomStrList *out) {
  static const char open[] = "<a id=\"";
  static const char close[] = "\"></a>";
  const size_t ol = sizeof(open) - 1;
  const size_t cl = sizeof(close) - 1;
  const char *p = markdown;
  while ((p = strstr(p, open)) != NULL) {
    const char *v = p + ol;
    const char *q = v;
    while (*q != '\0' && *q != '"')
      q++;
    if (q > v && strncmp(q, close, cl) == 0) {
      char *anchor = som_strdup_n(v, (size_t)(q - v));
      if (som_strlist_contains(out, anchor)) {
        free(anchor);
      } else {
        som_strlist_push(out, anchor);
      }
    }
    p = v;
  }
}

static const char *root_key(const SpecRoot *r) {
  return r->section_id != NULL && r->section_id[0] != '\0' ? r->section_id
                                                           : r->type;
}

int spec_render_document_set(const SpecModel *model,
                             const SpecSetRenditionMember *members,
                             size_t members_len,
                             const SpecSetRenditionOptions *options,
                             SomMap *out, char **err) {
  SomMap files;
  som_map_init(&files);
  for (size_t i = 0; i < members_len; i++) {
    som_map_set(&files, root_key(members[i].root), members[i].file);
  }
  SpecMarkdownExportOptions o;
  memset(&o, 0, sizeof(o));
  o.document_files = &files;
  if (options != NULL) {
    o.heading_divs = options->heading_divs;
    o.no_linked_markers = options->no_linked_markers;
    o.no_generated_parts = options->no_generated_parts;
  }
  SpecLinkTargets targets;
  spec_link_targets_init(&targets);
  int ok = 1;
  /* The first pass: the anchors each rendition writes. */
  for (size_t i = 0; ok && i < members_len; i++) {
    SpecMarkdownRendition r;
    if (!spec_markdown_export_root_with_options(model, members[i].document,
                                                members[i].root, &o, &r, err)) {
      ok = 0;
      break;
    }
    const char *key = root_key(members[i].root);
    spec_link_targets_add(&targets, key, NULL);
    SomStrList anchors;
    som_strlist_init(&anchors);
    spec_rendition_anchors(r.markdown, &anchors);
    for (size_t j = 0; j < anchors.len; j++) {
      spec_link_targets_add(&targets, key, anchors.items[j]);
    }
    som_strlist_free(&anchors);
    spec_markdown_rendition_free(&r);
  }
  /* The second pass: the links written against them. */
  o.link_targets = &targets;
  for (size_t i = 0; ok && i < members_len; i++) {
    const SpecSetRenditionMember *m = &members[i];
    if (options != NULL && options->render != NULL &&
        !som_strlist_contains(options->render, m->file)) {
      continue;
    }
    SpecMarkdownRendition r;
    if (!spec_markdown_export_root_with_options(model, m->document, m->root, &o,
                                                &r, err)) {
      ok = 0;
      break;
    }
    som_map_set(out, m->file, r.markdown);
    spec_markdown_rendition_free(&r);
  }
  spec_link_targets_free(&targets);
  som_map_free(&files);
  return ok;
}
