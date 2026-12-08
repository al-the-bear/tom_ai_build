/**
 * The change items of a release as the documents name them: `CHI-ITEM-<n>`,
 * an item of the release's change set, or `<version>:CHI-ITEM-<n>`, an item
 * of a release taken in (SOM §11.2 `changes`, SOM §11.9.3 *Release change
 * marks*; `tom_specs_release_cycles.md` §RCY-MRK-HDG). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_change_items.dart`.
 */

/**
 * A semantic version as a release is numbered: `major.minor.patch`, with an
 * optional pre-release and build part (`1.4.1`, `2.0.0-rc.1`).
 */
export const K_RELEASE_VERSION_SOURCE =
  '(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)' +
  '(?:-[0-9A-Za-z.-]+)?(?:\\+[0-9A-Za-z.-]+)?';

/** A release version ({@link K_RELEASE_VERSION_SOURCE}), whole. */
export const K_RELEASE_VERSION_PATTERN = new RegExp(`^${K_RELEASE_VERSION_SOURCE}$`);

/** An item of the change set, `CHI-ITEM-<n>` (`n` from 1, no leading zero). */
export const K_CHANGE_ITEM_ID_PATTERN = /^CHI-ITEM-[1-9][0-9]*$/;

/**
 * A change item as a heading's change ids or an `origin` name it:
 * `CHI-ITEM-<n>`, or the qualified `<version>:CHI-ITEM-<n>`.
 */
export const K_CHANGE_ITEM_PATTERN = new RegExp(
  `^(?:(${K_RELEASE_VERSION_SOURCE}):)?(CHI-ITEM-[1-9][0-9]*)$`,
);

/** A change item read: its release version when qualified, and its id. */
export class SpecChangeItemRef {
  /**
   * The version of the release taken in, or `null` for an item of this
   * release's change set.
   */
  readonly version: string | null;

  /** `CHI-ITEM-<n>`. */
  readonly id: string;

  constructor(version: string | null, id: string) {
    this.version = version;
    this.id = id;
  }

  /** `text` read as a change item, or `null` when it is neither form. */
  static parse(text: string): SpecChangeItemRef | null {
    const m = K_CHANGE_ITEM_PATTERN.exec(text);
    if (m === null) return null;
    return new SpecChangeItemRef(m[1] ?? null, m[2]);
  }

  /** Whether it names an item of another release. */
  get qualified(): boolean {
    return this.version !== null;
  }

  toString(): string {
    return this.version === null ? this.id : `${this.version}:${this.id}`;
  }
}

/**
 * Why `items` — a heading's change ids, as written — are not a list of
 * distinct change items (SOM §11.9.5 `changesMalformed`), or `null` when they
 * are. The first problem in item order is named: an empty item, an item
 * holding a space, an item of neither form, an item named twice.
 */
export function changesProblem(items: readonly string[]): string | null {
  const seen = new Set<string>();
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const n = i + 1;
    if (item === '') return `item ${n} is empty`;
    if (item.includes(' ') || item.includes('\t')) {
      return `item ${n} ("${item}") holds a space`;
    }
    if (!K_CHANGE_ITEM_PATTERN.test(item)) {
      return `item ${n} ("${item}") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>`;
    }
    if (seen.has(item)) return `item ${n} ("${item}") is named twice`;
    seen.add(item);
  }
  return null;
}
