/* spec_review_merge_internal — the pieces of the team review merge's engine
 * (spec_review_merge.c) the three-way merge, the take-in and the replay
 * (spec_three_way_merge.c) build on, as the Dart reference shares them in one
 * library (`part of '../spec_review_merge.dart'`). Private to the runtime: not
 * installed with the public headers' contract.
 *
 * Every string answered is owned unless said otherwise. */
#ifndef SPEC_REVIEW_MERGE_INTERNAL_H
#define SPEC_REVIEW_MERGE_INTERNAL_H

#include "som_util.h"
#include "spec_document.h"
#include "spec_model.h"
#include "spec_reflection.h"

/* A document's paths with every list item named by its section id instead of
 * its position (`DEMO/CARD-LST#CARD-BETA/content`), so the same item has the
 * same name in the base, in every copy and in the merged document. */
typedef struct {
  const SpecDocument *doc;
  SomMap list_of;      /* item → its list */
  SomMap ids;          /* item → the section id it is matched by */
  SomMap by_canonical; /* canonical item path → item */
  SomMap memo;         /* path → canonical path */
} CanonicalPaths;

void spec_rm_canonical_init(CanonicalPaths *cp, const SpecDocument *doc,
                            const SpecReflection *refl);
void spec_rm_canonical_free(CanonicalPaths *cp);
/* The section id an item is matched by (borrowed), NULL for no item. */
const char *spec_rm_canonical_id(const CanonicalPaths *cp, const char *item);
/* The canonical form of `path`. */
char *spec_rm_canonical_of(CanonicalPaths *cp, const char *path);
/* The document's path for a canonical path, or NULL when the document lacks
 * one of its items. */
char *spec_rm_canonical_path_of(const CanonicalPaths *cp,
                                const char *canonical);

/* Whether `path` is `item` or lies under it (`item/...`). */
int spec_rm_under(const char *path, const char *item);
/* Whether the value at `path` / `field` (NULL: content) is text. */
int spec_rm_is_text(const SpecReflection *refl, const char *path,
                    const char *field);
/* Where a block about the node at `path` goes (NULL when nowhere). */
char *spec_rm_block_home(const SpecDocument *doc, const SpecReflection *refl,
                         const char *path, int own_first);
/* Copies item `from` of `src`, with everything under it, to item `to` of
 * `dst`: its text as attributed insertions of `members`, or as it stands when
 * `members` is NULL. */
void spec_rm_copy_item(const SpecDocument *src, const char *from,
                       SpecDocument *dst, const char *to,
                       const SomStrList *members, const SpecReflection *refl);
/* Everything under an item, as one comparable value. */
char *spec_rm_item_signature(const SpecDocument *doc, const char *item);
/* Flags (owned, one per id of `ids`) the ids that are not in their longest
 * common subsequence with `order`. */
unsigned char *spec_rm_moved_flags(const SomStrList *order,
                                   const SomStrList *ids);
/* The field `name` of `cls` when it is of `kind` (borrowed), else NULL. */
const SpecField *spec_rm_class_field(const SpecClass *cls, const char *name,
                                     const char *kind);
/* The root segment of a document: the first segment of its paths. */
char *spec_rm_root_of(const SpecDocument *doc, const SpecModel *model);

#endif /* SPEC_REVIEW_MERGE_INTERNAL_H */
