/**
 * The positional numbering of a document's lists, shared by the operations
 * that remove, add or reorder list items (`deriveFields`, `backfill`).
 *
 * A document of record is stored positionally: in its YAML a list item is
 * keyed by its section id, and reading it back numbers the items
 * `<list>-1 … <list>-n` in their order (SOM §12). In memory an item keeps the
 * path it was created at, so after items are removed or added the document
 * holds gaps (`…-LST-7` after `-4`), fresh paths (`…-LST-12`) and a sequence
 * counter above the item count, and its YAML no longer reads back as itself.
 * An operation whose result is written ends with {@link specRenumberLists},
 * so the result is the document the file holds.
 *
 * The port of `spec_list_order.dart`. Not exported: the operations use it
 * and report its renames.
 */

import { SpecDocument } from './spec_document';
import { SpecModel } from './spec_model';
import { SpecReflection } from './spec_reflection';
import { effectiveListItemSectionId } from './spec_section_id';

/**
 * The section id of the list item at `item`: its stored id, else the id its
 * position gives it under its list's `@SectionIdPattern`.
 */
export function specItemId(refl: SpecReflection, doc: SpecDocument, item: string): string {
  const stored = doc.itemSectionId(item);
  if (stored !== null) {
    return stored;
  }
  const list = item.substring(0, item.lastIndexOf('-'));
  const res = refl.resolve(list);
  const field = res !== null ? res.field : null;
  const segs = list.split('/');
  return effectiveListItemSectionId(
    null,
    field !== null ? field.sectionIdPattern : null,
    doc.listItems(list).indexOf(item) + 1,
    field !== null ? field.name : segs[segs.length - 1],
  );
}

/**
 * `path` after `renamed` (old item path → new item path): the longest old
 * item path it equals or lies beneath is replaced.
 */
export function specRenamedPath(renamed: Map<string, string>, path: string): string {
  let best: string | null = null;
  for (const old of renamed.keys()) {
    if (path === old || path.startsWith(`${old}/`)) {
      if (best === null || old.length > best.length) {
        best = old;
      }
    }
  }
  return best === null ? path : `${renamed.get(best)}${path.substring(best.length)}`;
}

function rename(key: string, map: Map<string, string>): string {
  if (map.size === 0) {
    return key;
  }
  const hit = map.get(key);
  if (hit !== undefined) {
    return hit;
  }
  // The item a key lies beneath is one of its prefixes ending at a '/'.
  for (let at = key.indexOf('/'); at > 0; at = key.indexOf('/', at + 1)) {
    const to = map.get(key.substring(0, at));
    if (to !== undefined) {
      return `${to}${key.substring(at)}`;
    }
  }
  return key;
}

/**
 * Numbers every list of `doc` positionally — `<list>-1 … <list>-n`, its
 * sequence counter `n` — in one pass over the document's stores, every value
 * beneath an item travelling with it. A list named in `orders` (by its path
 * as `doc` holds it now) takes the order given, which must name each of its
 * items once; an anonymous item whose position changes keeps the id its old
 * position gave it, stored (as `SpecDocument.moveListItem` does). Inner
 * lists go first, so an outer rename carries their new paths.
 *
 * Answers every item path that changed, old → new, composed over the
 * nesting; {@link specRenamedPath} carries any path through it. Empty when
 * `doc` was positional already, and then `doc` is left as it is.
 */
export function specRenumberLists(
  model: SpecModel,
  doc: SpecDocument,
  orders: Map<string, string[]> = new Map(),
): Map<string, string> {
  const json: any = doc.toJson();
  const lists: Record<string, any> | undefined = json.lists;
  if (lists === undefined || lists === null || Object.keys(lists).length === 0) {
    return new Map();
  }

  // Lists already positional, in their order, with an exact counter: nothing.
  const positional = (list: string, spec: any): boolean => {
    const items: string[] = spec.items;
    const order = orders.get(list);
    if (order !== undefined) {
      for (let i = 0; i < order.length; i++) {
        if (order[i] !== items[i]) {
          return false;
        }
      }
    }
    for (let i = 0; i < items.length; i++) {
      if (items[i] !== `${list}-${i + 1}`) {
        return false;
      }
    }
    return spec.seq === items.length;
  };

  const keys = Object.keys(lists).filter((k) => !positional(k, lists[k]));
  if (keys.length === 0) {
    return new Map();
  }

  // The ids an anonymous item must keep when its position changes, read
  // before anything moves.
  const refl = new SpecReflection(model);
  const pins = new Map<string, string>();
  for (const [list, order] of orders) {
    const items = doc.listItems(list);
    for (let i = 0; i < order.length; i++) {
      const item = order[i];
      if (doc.itemSectionId(item) !== null) {
        continue;
      }
      if (items.indexOf(item) !== i) {
        pins.set(item, specItemId(refl, doc, item));
      }
    }
  }

  // Inner lists first (deepest path first; the key breaks ties, so the pass
  // is the same in every runtime).
  keys.sort((a, b) => {
    const d = b.split('/').length - a.split('/').length;
    return d !== 0 ? d : a < b ? -1 : a > b ? 1 : 0;
  });
  const steps: Map<string, string>[] = [];
  let current: any = json;
  for (const list of keys) {
    const spec = current.lists[list];
    const items: string[] = spec.items;
    const order = orders.get(list) ?? items;
    const map = new Map<string, string>();
    for (let i = 0; i < order.length; i++) {
      const to = `${list}-${i + 1}`;
      if (order[i] !== to) {
        map.set(order[i], to);
      }
    }
    const storedIds: Record<string, unknown> = { ...(spec.ids ?? {}) };
    for (const item of order) {
      const pin = pins.get(item);
      if (pin !== undefined && (storedIds[item] === undefined || storedIds[item] === null)) {
        storedIds[item] = pin;
      }
    }
    const next: any = { ...current };
    for (const store of ['content', 'forms', 'headlines', 'codeSpecs', 'units', 'changes']) {
      const m = current[store];
      if (m === undefined || m === null || map.size === 0) {
        continue;
      }
      const renamed: Record<string, unknown> = {};
      for (const [k, v] of Object.entries(m)) {
        renamed[rename(k, map)] = v;
      }
      next[store] = renamed;
    }
    const newLists: Record<string, unknown> = {};
    for (const [key, value] of Object.entries(current.lists as Record<string, any>)) {
      const other: any = { ...value };
      if (key === list) {
        other.seq = order.length;
        other.items = order.map((i) => rename(i, map));
        if (Object.keys(storedIds).length > 0) {
          const ids: Record<string, unknown> = {};
          for (const i of order) {
            const id = storedIds[i];
            if (id !== undefined && id !== null) {
              ids[rename(i, map)] = id;
            }
          }
          other.ids = ids;
        }
      } else if (map.size > 0) {
        other.items = (other.items as string[]).map((i) => rename(i, map));
        if (other.ids !== undefined && other.ids !== null && typeof other.ids === 'object') {
          const ids: Record<string, unknown> = {};
          for (const [k, v] of Object.entries(other.ids)) {
            ids[rename(k, map)] = v;
          }
          other.ids = ids;
        }
      }
      newLists[map.size === 0 ? key : rename(key, map)] = other;
    }
    next.lists = newLists;
    current = next;
    if (map.size > 0) {
      steps.push(map);
    }
  }
  doc.loadJson(current);

  // Every item path that moved, composed over the steps.
  const renamed = new Map<string, string>();
  for (const spec of Object.values(lists)) {
    for (const item of spec.items as string[]) {
      let now = item;
      for (const step of steps) {
        now = rename(now, step);
      }
      if (now !== item) {
        renamed.set(item, now);
      }
    }
  }
  return renamed;
}
