/* spec_change_marks — the write path of a release in work (SOM §11.9.3
 * *Release change marks*, SOM §11.2 `changes`; `tom_specs_release_cycles.md`
 * §RCY-MRK): the mode a release's documents are written in, the release view
 * (the documents as the release has them so far), and SpecChangeWriter, the
 * writer every runtime writer of a release in work goes through — each value
 * written as release change marks (spec_change_mark_text) naming the change
 * items the write serves, and those items added to the heading change ids of
 * the section that changed, never a parent's. A port of the Dart reference
 * `release/spec_change_marks.dart` (by way of the C++ runtime).
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_CHANGE_MARKS_H
#define SPEC_CHANGE_MARKS_H

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"
#include "spec_review_annotations.h"

/* What a write of a release in work serves: its change items (`CHI-ITEM-<n>`
 * or `<version>:CHI-ITEM-<n>`), the member it is attributed to (NULL: none)
 * and its change time (NULL: now). Borrowed strings. */
typedef struct SpecChangeContext {
  const SomStrList *change_items;
  const char *author;
  const char *at;
} SpecChangeContext;

/* `{changeItems, author, at}`. Owned. */
char *spec_change_context_to_json(const SpecChangeContext *c);

/* How a release's documents are written. */
typedef enum {
  /* As they are: no release in work marks its changes. */
  SPEC_CHANGE_MODE_PLAIN,
  /* As release change marks (SpecChangeWriter). */
  SPEC_CHANGE_MODE_MARKED
} SpecChangeMode;

/* `plain` / `marked`; static. */
const char *spec_change_mode_name(SpecChangeMode mode);

/* The refusal codes of the write path. */
#define SPEC_CHANGE_REFUSAL_RELEASED_FOLDER "releasedFolder"
#define SPEC_CHANGE_REFUSAL_NO_ACTIVE_CHANGE_ITEMS "noActiveChangeItems"
#define SPEC_CHANGE_REFUSAL_CHANGE_ITEM_INVALID "changeItemInvalid"
#define SPEC_CHANGE_REFUSAL_REVIEW_MARK_IN_THE_WAY "reviewMarkInTheWay"

/* A write the write path refused (`code` one of the SPEC_CHANGE_REFUSAL_*
 * codes, static), or another failure of a write (`code` NULL, `message`
 * set: a refused embedded value — `<code>: <message>` —, a list move, an id
 * collision). Nothing was written unless said otherwise. Initialise with
 * spec_change_refusal_init, release with spec_change_refusal_free. */
typedef struct {
  const char *code;
  char *message;
  char *path;  /* NULL when none */
  char *field; /* NULL when none */
} SpecChangeRefusal;

void spec_change_refusal_init(SpecChangeRefusal *r);
void spec_change_refusal_free(SpecChangeRefusal *r);
/* Whether `r` holds a refusal or a failure. */
int spec_change_refusal_is_set(const SpecChangeRefusal *r);
/* `{code, path, field, message}` (a refusal). Owned. */
char *spec_change_refusal_to_json(const SpecChangeRefusal *r);

/* The mode of a release's documents: marked for a release in work (status
 * `inWork`, not the initial development) with a change set, plain else (and
 * without a release, NULL). A released or withdrawn release is refused
 * (`releasedFolder`) unless `allow_released` (then plain). Returns 0 with
 * `*err` on a refusal. */
int spec_change_mode(const SpecRelease *release, int allow_released,
                     SpecChangeMode *out, SpecChangeRefusal *err);

/* The release the `PRM` document `prm` describes, read from a set of its own
 * (a copy of `prm`); NULL when the document holds none. Free with
 * spec_release_free and free(). */
SpecRelease *spec_release_of_prm(const SpecModel *model,
                                 const SpecDocument *prm);

/* The section a value path belongs to: the path without a trailing
 * `/content`. Owned. */
char *spec_change_section_of(const char *value_path);

/* A copy of `document` as the release has it so far: every release change
 * mark accepted (its token removed with it), review marks left as written;
 * an embedded member written canonically again when `model` is given
 * (`schemas` NULL: the bundled copies). Unbound. Free with
 * spec_document_free and free(). */
SpecDocument *spec_release_view(const SpecDocument *document,
                                const SpecModel *model,
                                SpecSchemaResolver *schemas);

/* ---- the writer ------------------------------------------------------------ */

/* The write path of a release in work (see the file comment). It borrows the
 * document, the model (may be NULL: no embedded member, every value plain
 * text) and the resolver (NULL: the bundled copies when needed); the context
 * is copied. */
typedef struct SpecChangeWriter SpecChangeWriter;

/* A writer of `document` for `context`: refused (NULL, `*err`) when the
 * context names no change item (`noActiveChangeItems`), names something that
 * is no change item (`changeItemInvalid`) or an author that is no member id
 * (a failure). `clock` (may be NULL) gives the change time when the context
 * has none (else the system clock). */
SpecChangeWriter *spec_change_writer_new(SpecDocument *document,
                                         const SpecChangeContext *context,
                                         const SpecModel *model,
                                         SpecSchemaResolver *schemas,
                                         SpecReviewClock clock,
                                         void *clock_context,
                                         SpecChangeRefusal *err);

/* The writer a release's document is written with: `*out` NULL for a release
 * written plain (spec_change_mode), else a writer for `context` — refused
 * (`noActiveChangeItems`) when `context` is NULL. Returns 0 with `*err` on a
 * refusal. */
int spec_change_writer_for_release(SpecDocument *document,
                                   const SpecRelease *release,
                                   const SpecChangeContext *context,
                                   int allow_released, const SpecModel *model,
                                   SpecSchemaResolver *schemas,
                                   SpecChangeWriter **out,
                                   SpecChangeRefusal *err);

void spec_change_writer_free(SpecChangeWriter *w);

/* The document the writer writes (borrowed). */
SpecDocument *spec_change_writer_document(const SpecChangeWriter *w);
/* The change time the writer records (borrowed). */
const char *spec_change_writer_changed_at(const SpecChangeWriter *w);

/* Adds the writer's change items to the heading change ids of the section at
 * `section_path` (first-written order, each once). */
void spec_change_writer_record_change(SpecChangeWriter *w,
                                      const char *section_path);

/* The section a value at `path` / `field` changes: the headline's own path,
 * else spec_change_section_of. Owned. */
char *spec_change_writer_section_of(const char *path, const char *field);

/* Writes `text` as the value at `path` / `field` (`field` NULL: content;
 * SPEC_HEADLINE_FIELD: the headline): as release change marks against the
 * value there, the section's change ids recording the write; a value under an
 * item added by this writer is written plain; an embedded member merged
 * (spec_change_writer_set_embedded). `*out` (free with
 * spec_change_marked_text_free) says what was written. Refused
 * (`reviewMarkInTheWay`) when the change touches a reviewer's proposal. */
int spec_change_writer_set_value(SpecChangeWriter *w, const char *path,
                                 const char *field, const char *text,
                                 SpecChangeMarkedText *out,
                                 SpecChangeRefusal *err);

/* Marks the value at `path` / `field` against `earlier`, its text at the
 * round's start: the value read clean, as release change marks against
 * `earlier`. */
int spec_change_writer_mark_against(SpecChangeWriter *w, const char *path,
                                    const char *field, const char *earlier,
                                    SpecChangeMarkedText *out,
                                    SpecChangeRefusal *err);

/* Writes `value` at the embedded member `path`, merged with the value there:
 * a prose string (contentMediaType `text/markdown`) as release change marks,
 * every other value as given; the entries of a keyed list matched by key. */
int spec_change_writer_set_embedded(SpecChangeWriter *w, const char *path,
                                    const SomJson *value,
                                    SpecChangeRefusal *err);

/* Adds an item to the list at `list_path` (with `section_id` when non-NULL);
 * the item records the change. The item path (owned), NULL with `*err` on an
 * id collision. */
char *spec_change_writer_add_list_item(SpecChangeWriter *w,
                                       const char *list_path,
                                       const char *section_id,
                                       SpecChangeRefusal *err);

/* Removes the item at `item_path`; its list records the change (unless the
 * list is new). 1 when removed. */
int spec_change_writer_remove_list_item(SpecChangeWriter *w,
                                        const char *item_path);

/* Moves a list item (spec_document_move_list_item); the moved item records
 * the change. `*out` initialised by the callee. */
int spec_change_writer_move_list_item(SpecChangeWriter *w,
                                      const SpecModel *model,
                                      const char *item_path,
                                      long long to_index, const char *to_list,
                                      SpecListItemMove *out,
                                      SpecChangeRefusal *err);

/* Renames a list item's section id; the item records the change. */
int spec_change_writer_set_item_section_id(SpecChangeWriter *w,
                                           const char *item_path,
                                           const char *section_id,
                                           SpecChangeRefusal *err);

/* Clears the section at `path`: every value under it written empty through
 * the writer, every list item under it removed. All or nothing: on a refusal
 * the document is as it was. */
int spec_change_writer_clear_section(SpecChangeWriter *w, const char *path,
                                     SpecChangeRefusal *err);

/* Adopts `after` — `view` (the release view the caller edited) with the
 * caller's edits — into the writer's document: every value that differs from
 * the view written as release change marks against the document's own value,
 * the list items matched by id (else by path, `renamed_from[i]` →
 * `renamed_to[i]` for a rename), the changed sections recording the change.
 * All or nothing. `renamed_from` / `renamed_to` may be NULL. */
int spec_change_writer_adopt(SpecChangeWriter *w, const SpecDocument *after,
                             const SpecDocument *view,
                             const SomStrList *renamed_from,
                             const SomStrList *renamed_to,
                             SpecChangeRefusal *err);

/* spec_rename_id in a release in work: with a `context`, the rename is made
 * on the release views of the set's documents and adopted into each document
 * it touched through a SpecChangeWriter for `context` (release change marks,
 * heading change ids); without one, spec_rename_id. */
int spec_rename_id_in_release(SpecDocumentSet *set, const char *from,
                              const char *to, const SpecChangeContext *context,
                              SpecRenameChanges *out, SpecRenameError *err);

#endif /* SPEC_CHANGE_MARKS_H */
