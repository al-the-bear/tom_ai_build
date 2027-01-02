/* spec_sync_check — the cross-product check over shared sections
 * (`tom_specs_model_rules.md` §9.7.1, `tom_specs_release_cycles.md`
 * §RCY-SYN-CHK): two products that share an interface each hold it in their
 * own specification, declared one interface by an entry of each side's
 * shared sections register (`SHSEC`).
 *
 * spec_sync_check is pure: it takes both sides' document sets and the agreed
 * versions as data and answers one verdict per shared section. Reading the
 * release folders and the agreed extracts, and writing the agreed versions,
 * are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`).
 *
 * A port of the Dart reference `release/spec_sync_check.dart`. */
#ifndef SPEC_SYNC_CHECK_H
#define SPEC_SYNC_CHECK_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_model.h"

/* The verdict on one shared section. */
typedef enum {
  /* Both copies agree with the agreed version (under `subset`: our copy is
   * contained in the partner's). */
  SPEC_SYNC_EQUAL,
  /* Only our copy differs from the agreed version: the partner follows. */
  SPEC_SYNC_CHANGED_HERE,
  /* Only the partner's copy differs from the agreed version: we follow. */
  SPEC_SYNC_CHANGED_THERE,
  /* Both copies differ from the agreed version, and differently; without an
   * agreed version, the two copies differ. */
  SPEC_SYNC_CONFLICT,
  /* Declared on one side only, not paired, or a path that holds nothing. */
  SPEC_SYNC_ONE_SIDED,
  /* The comparable values agree, but a place exists in one side's model
   * version only. */
  SPEC_SYNC_NOT_COMPARABLE,
  /* The partner's document set was not given or not readable. */
  SPEC_SYNC_PARTNER_UNAVAILABLE
} SpecSyncVerdict;
#define SPEC_SYNC_VERDICT_COUNT 7

/* The verdict's name (`equal`, `changedHere`, …); static. */
const char *spec_sync_verdict_name(SpecSyncVerdict v);
/* Whether `v` is no difference (`equal`, `notComparable`). */
int spec_sync_verdict_is_clean(SpecSyncVerdict v);

/* The section id of the shared sections register's list. */
#define SPEC_SHARED_SECTIONS_LIST_ID "SHSEC-SHAR-LST"

/* One entry of a shared sections register (`SHSEC`). Strings owned; the
 * optional ones NULL when empty. `relation` is never NULL (`equal` unless
 * written). */
typedef struct {
  char *path, *id, *name;
  char *local_section, *partner_product, *partner_section, *role;
  char *relation;
  char *agreed_version;
} SpecSharedSection;

typedef struct {
  SpecSharedSection *items;
  size_t len;
} SpecSharedSections;

/* The shared sections register of `set`: every entry of every
 * `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id once,
 * in list order (`*out` initialised by the callee). */
void spec_shared_sections_of(const SpecDocumentSet *set,
                             SpecSharedSections *out);
void spec_shared_sections_free(SpecSharedSections *l);
/* The canonical JSON form of an entry. Owned. */
char *spec_shared_section_to_json(const SpecSharedSection *s);

/* One side of a check: a product and its document set (borrowed), read with
 * its own model. `model_version` may be NULL. */
typedef struct {
  const char *product;
  const SpecDocumentSet *set;
  const char *model_version;
} SpecSyncSide;

/* The agreed version of the shared section `id` (our register entry's id): a
 * fragment holding the section at `path`, read with `model` (NULL: our
 * side's). Borrowed. */
typedef struct {
  const char *id;
  const SpecDocument *document;
  const char *path;
  const SpecModel *model;
} SpecSyncAgreed;

/* One difference: a value at `path` (relative to the section), `old` and
 * `new_value` (NULL: absent on that side). Owned. */
typedef struct {
  char *path, *old, *new_value;
} SpecSyncDiffEntry;

/* The verdict on one shared section. Strings owned; `side` static (`ours` /
 * `partner`). */
typedef struct {
  char *section;
  const char *side;
  char *our_path, *partner_path, *relation, *role;
  SpecSyncVerdict verdict;
  char *reason;
  SpecSyncDiffEntry *entries;
  size_t entries_len;
  SomStrList not_comparable, our_change_items, partner_change_items;
  int agreed;
} SpecSyncSectionResult;

/* What spec_sync_check answers. */
typedef struct {
  char *product, *partner_product;
  int partner_available;
  SpecSyncSectionResult *sections;
  size_t sections_len;
} SpecSyncResult;

void spec_sync_result_free(SpecSyncResult *r);
/* Whether every section is `equal` or `notComparable`. */
int spec_sync_result_clean(const SpecSyncResult *r);
/* The canonical JSON form. Owned. */
char *spec_sync_result_to_json(const SpecSyncResult *r);

/* Checks the shared sections `ours` declares with `partner_product` against
 * the partner's copies (`partner`; NULL: not given or not readable) and the
 * agreed versions (`agreed`, by our register entry's id)
 * (`tom_specs_release_cycles.md` §RCY-SYN-CHK). `only` (NULL: every one)
 * keeps only those of our entries, and leaves out the partner's unpaired
 * ones. */
void spec_sync_check(const SpecSyncSide *ours, const SpecSyncSide *partner,
                     const char *partner_product, const SpecSyncAgreed *agreed,
                     size_t agreed_len, const SomStrList *only,
                     SpecSyncResult *out);

/* The section `path` names in `set`: 1 with the holding document's name and
 * the section's storage path (both owned), 0 when no document holds values
 * under it. A segment may name a list item by its position or by its section
 * id (stored or positional). */
int spec_resolve_shared_section(const SpecDocumentSet *set, const char *path,
                                char **document, char **section_path);

/* Every value of the section at `path` of `doc`, keyed relative to it (a
 * form field `<form>#<field>`, a headline `<path>@headline`, a list item's
 * segment `<list>[<id>]`); derived places left out, empty values absent,
 * texts as the release has them. `*out` initialised by the callee. */
void spec_shared_section_values(const SpecModel *model, const SpecDocument *doc,
                                const char *path, SomMap *out);

/* A fragment of an extract (SOM §12.9): the document `name` of the set (its
 * root `root_type`) with only the `referenced` entries kept, in their own
 * model places. Owned. */
typedef struct {
  char *name;
  char *root_type;
  SpecDocument *document;
  SomStrList referenced;
} SpecExtractFragment;

/* An extract: `document` holding the section at `path` and the `referenced`
 * entries of its own document, `fragments` the entries of the other
 * documents of the set (in the set's name order), `external` the ids named
 * but found in no document. Owned. */
typedef struct {
  SpecDocument *document;
  char *path;
  SomStrList referenced, external;
  SpecExtractFragment *fragments;
  size_t fragments_len;
} SpecSectionExtract;

/* The extract of the section at `path` of `doc` (`tom_specs_model_rules.md`
 * §9.7.1; SOM §12.9): the section's subtree and, one level deep, the list
 * entries its reference fields name; ids `doc` holds no entry of are
 * `external`. */
void spec_section_extract(const SpecModel *model, const SpecDocument *doc,
                          const char *path, SpecSectionExtract *out);
/* As spec_section_extract, with the document set `set` (NULL: none): an id
 * `doc` holds no entry of is looked up in the other documents of the set, in
 * the set's name order with the Blueprint last (`doc` itself passed over);
 * the first document holding it gives the entry. Each document giving
 * entries becomes a fragment; `external` lists the ids no document holds. */
void spec_section_extract_in_set(const SpecModel *model,
                                 const SpecDocument *doc, const char *path,
                                 const SpecDocumentSet *set,
                                 SpecSectionExtract *out);
void spec_section_extract_free(SpecSectionExtract *e);

/* The documents of an extract's text (SOM §12.9), in order: the text split at
 * each line that is `---` alone, each part as written; the first part
 * always, a later one only when not blank. The first is the fragment of the
 * section's own document. `*out` initialised by the callee. */
void spec_extract_body_documents(const char *text, SomStrList *out);

/* `fragment`, an extract of the section at `path`, with each list item along
 * `path` at the position `path` names (found by the stored section id
 * `reference` holds there). Changes `fragment` and returns it. */
SpecDocument *spec_align_extract(const SpecModel *model, SpecDocument *fragment,
                                 const SpecDocument *reference,
                                 const char *path);

#endif /* SPEC_SYNC_CHECK_H */
