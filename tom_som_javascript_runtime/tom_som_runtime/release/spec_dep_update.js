'use strict';

/**
 * The part of the dependency update (`tom_specs_release_cycles.md`
 * §RCY-DEP-UPD; the Dart runtime's `spec_dep_update.dart`, by way of the
 * TypeScript runtime's `release/spec_dep_update.ts`) the round end and the
 * release report read: which changes of the release document's dependency
 * changes are planning writes the update makes on its own, never a change of
 * the specification. The update itself (its plan, its apply step) is not
 * ported to this runtime yet.
 */

/** The media type of the release document's dependency changes (`DEPCH`). */
const K_DEP_CHANGES_MEDIA_TYPE = 'application/vnd.tom.tomspecs.dependency-changes+yaml';

/**
 * The places of a dependency change entry the dependency update writes on its
 * own (planning state, dependency change 1.2), as JSON Pointers into the
 * entry. A change confined to them is a planning write, never a change of the
 * specification ({@link specPlanningWrites}).
 */
const K_DEP_PLANNING_PLACES = Object.freeze([
  '/spec/generated',
  '/spec/state',
  '/spec/plannedAvailability',
  '/spec/providerRelease',
  '/spec/providerReleaseStatus',
]);

/**
 * The planning writes among `changes`, the changes of an embedded value of the
 * content `def`: by index, the changes of every entry of the dependency
 * changes whose changes are all at or below a {@link K_DEP_PLANNING_PLACES}
 * place — the entry's other fields unchanged. Empty for any other value.
 */
function specPlanningWrites(def, changes) {
  const out = new Set();
  if (def === null || def.mediaType !== K_DEP_CHANGES_MEDIA_TYPE) return out;
  const atPlace = (pointer) => K_DEP_PLANNING_PLACES.some((p) => pointer === p || pointer.startsWith(`${p}/`));
  const byEntry = new Map();
  const mixed = new Set();
  changes.forEach((c, i) => {
    if (c.key === null) return;
    const l = byEntry.get(c.key) ?? [];
    l.push(i);
    byEntry.set(c.key, l);
    if (!atPlace(c.pointer)) mixed.add(c.key);
  });
  for (const [key, idx] of byEntry) {
    if (!mixed.has(key)) for (const i of idx) out.add(i);
  }
  return out;
}

module.exports = {
  K_DEP_CHANGES_MEDIA_TYPE,
  K_DEP_PLANNING_PLACES,
  specPlanningWrites,
};
