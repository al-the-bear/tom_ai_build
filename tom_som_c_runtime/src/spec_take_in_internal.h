/* spec_take_in_internal — the release part's lists the take-in and the
 * replay write (`takenIn`, `replays`, `owedReplays`) and the version helpers
 * they share, as the Dart reference shares them in the review merge's
 * library. Private to the runtime. */
#ifndef SPEC_TAKE_IN_INTERNAL_H
#define SPEC_TAKE_IN_INTERNAL_H

#include <stddef.h>

#include "spec_document.h"
#include "spec_model.h"

/* `major` and `minor` of a version `<major>.<minor>.…`; 0 when it has none. */
int spec_ti_major_minor(const char *version, long long *major,
                        long long *minor);

/* Adds an entry to the release part's list `member` of `prm`: its id the next
 * number of the list's pattern, its `headline`, its form values `keys[i]` →
 * `values[i]` (a NULL value left out). Answers the entry's path (owned). */
char *spec_ti_add_release_entry(const SpecModel *model, SpecDocument *prm,
                                const char *member, const char *headline,
                                const char *const *keys,
                                const char *const *values, size_t len);

#endif /* SPEC_TAKE_IN_INTERNAL_H */
