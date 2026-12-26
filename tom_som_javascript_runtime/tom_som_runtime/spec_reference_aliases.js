'use strict';
/**
 * The other names a reference may give an entry (`tom_specs_model_rules.md`
 * §6.2, rule 8): a reference to a `<X>.@sectionId` registry resolves to an
 * entry named by its section id, by the number its headline starts with
 * (`UC-01` for the entry headed `UC-01 — Create a tenant`), or by its whole
 * headline (`Platform administrator`), when exactly one entry of the
 * field's registries carries that name.
 *
 * Internal: not exported from the package's index.
 */

const _HEADLINE_NUMBER = /^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)/;

/**
 * The number an entry's headline starts with — letters, a hyphen and digits,
 * then a space or the end (`FR-74 — Item sharing` → `FR-74`) — or null.
 * @param {string} headline
 * @returns {string|null}
 */
function specHeadlineNumber(headline) {
  const m = _HEADLINE_NUMBER.exec(headline);
  return m ? m[1] : null;
}

/**
 * The aliases of the entries `headlines` (entry id → its headline): each
 * headline number and each whole headline (trimmed) that exactly one entry
 * carries, mapped to that entry's id. A name that is itself an entry's id,
 * or that two entries carry, names no entry by alias.
 * @param {Map<string, string>} headlines
 * @returns {Map<string, string>}
 */
function specReferenceAliases(headlines) {
  const owners = new Map();
  const own = (name, id) => {
    let set = owners.get(name);
    if (set === undefined) {
      set = new Set();
      owners.set(name, set);
    }
    set.add(id);
  };
  for (const [id, headline] of headlines) {
    const text = headline.trim();
    if (text === '') {
      continue;
    }
    own(text, id);
    const num = specHeadlineNumber(text);
    if (num !== null && num !== text) {
      own(num, id);
    }
  }
  const aliases = new Map();
  for (const [name, ids] of owners) {
    if (ids.size === 1 && !headlines.has(name)) {
      aliases.set(name, ids.values().next().value);
    }
  }
  return aliases;
}

module.exports = { specHeadlineNumber, specReferenceAliases };
