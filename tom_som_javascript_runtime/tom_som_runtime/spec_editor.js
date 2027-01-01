'use strict';

/**
 * The generic, meta-model-driven modification API (YRD7) — a faithful port of
 * `tom_som_dart_runtime/lib/src/spec_editor.dart` (and `spec_editor.py`).
 *
 * {@link SpecEditor} lets a consumer walk any document's meta tree and
 * create/modify/delete sections, list items, headlines, ids, content and
 * **typed** form fields *without a generated facade*: every operation resolves
 * its path against the {@link SpecModel} first ({@link SpecReflection#resolve})
 * and converts values at the store boundary through the same
 * `spec_typed_values.js` helpers the generated accessors call — so a typed
 * facade is provably a thin layer over exactly this API.
 *
 * Typed contract (mirrored by all nine runtimes):
 *
 *   * `int` / `double` / `num` / `bool` values are native on both sides;
 *   * enum values travel as validated **constant-name strings** at this generic
 *     layer (`'high'`), because the generic API has no generated enum types —
 *     only the facade layer converts to native constants;
 *   * `null` (or `''`) clears a value (D4);
 *   * writes are strict (an {@link Error} for a wrong type, an out-of-domain
 *     enum name, or a string the declared type cannot read); typed reads throw
 *     on stored text the declared type cannot read (`lots` in an `int`) rather
 *     than reading it as unset.
 *
 * JavaScript has a single `number` type, so the `int`/`double`/`num` split the
 * reference runtimes get from the language is made here from the **declared
 * field type**: a `double` field stores `2` as `2.0`, and a fractional value
 * written to an `int` field is rejected.
 *
 * In a release in work the editor writes through a `SpecChangeWriter`
 * (`changes`): every value as release change marks naming its change items,
 * every structural change recorded in the heading change ids (SOM §11.9.3,
 * *Release change marks*; SOM §11.2 `changes`).
 */

const { SpecNodeKind, SpecReflection } = require('./spec_reflection');
const {
  specCanonicalValue,
  specNormalizeValueMarkdown,
  specValueIsMarkdown,
} = require('./spec_value_markdown');
const {
  SpecEmbeddedContent,
  SpecEmbeddedException,
  SpecEmbeddedFinding,
  SpecEmbeddedFindingCode,
  parseEmbeddedYaml,
  setEmbedded,
} = require('./spec_embedded');
const { generateListItemSectionId } = require('./spec_section_id');
const {
  somFormatBool,
  somFormatDouble,
  somFormatEnumName,
  somFormatInt,
  somFormatNum,
  somParseBool,
  somParseDouble,
  somParseEnumName,
  somParseInt,
  somParseNum,
  somScalarBase,
  somTypedTextReadable,
} = require('./spec_typed_values');

/**
 * Strips a trailing `?` from a declared type name.
 *
 * @param {?string} typeName
 * @returns {?string}
 */
function _scalarBase(typeName) {
  if (typeName === null || typeName === undefined) {
    return null;
  }
  return typeName.endsWith('?') ? typeName.slice(0, -1) : typeName;
}

/**
 * `text` for the store when a `base`-typed field can read it, else an
 * {@link Error} naming `where`.
 *
 * @param {string} base
 * @param {string} text
 * @param {string} where
 * @returns {string}
 */
function _readableText(base, text, where) {
  if (somTypedTextReadable(base, text)) {
    return text;
  }
  throw new Error(`'${text}' at ${where}: cannot be read as ${base}`);
}

/**
 * Throws when `raw` is text a `typeName` field cannot read — the typed read
 * would otherwise answer `null`, indistinguishable from an unset field.
 *
 * @param {?string} typeName
 * @param {string} raw
 * @param {string} path
 * @param {string} what
 */
function _requireReadable(typeName, raw, path, what) {
  if (somTypedTextReadable(typeName, raw)) {
    return;
  }
  throw new Error(
    `${path}: ${what} holds "${raw}", which is not readable as ` +
      `${somScalarBase(typeName)}`,
  );
}

/**
 * Parses stored text per the declared scalar base type.
 *
 * @param {string} raw
 * @param {?string} base
 * @returns {string|number|boolean|null}
 */
function _parseScalar(raw, base) {
  switch (base) {
    case 'int':
      return somParseInt(raw);
    case 'double':
      return somParseDouble(raw);
    case 'num':
      return somParseNum(raw);
    case 'bool':
      return somParseBool(raw);
    default:
      return raw;
  }
}

/** Generic, typed, meta-validated editing over a {@link SpecDocument}. */
class SpecEditor {
  /**
   * @param {import('./spec_document').SpecDocument} document
   * @param {SpecReflection} reflection
   * @param {{schemas?: import('./spec_json_schema').SpecSchemaResolver|null,
   *   changes?: import('./release/spec_change_marks').SpecChangeWriter|null}} [options]
   *   `schemas`: finds the JSON Schemas of embedded members (default: the
   *   bundled copies); `changes`: the write path of a release in work — every
   *   write goes through it.
   */
  constructor(document, reflection, options = {}) {
    /** The document being edited (the sparse value stores). */
    this.document = document;
    /** The value-free meta-model queries the editor validates against. */
    this.reflection = reflection;
    /** Finds the JSON Schemas of embedded members; null: the bundled copies. */
    this.schemas = options.schemas ?? null;
    /** The write path of a release in work, or null (values written plainly). */
    this.changes = options.changes ?? null;
  }

  /**
   * Convenience: builds the editor for `document` over `model`.
   *
   * @param {import('./spec_document').SpecDocument} document
   * @param {import('./spec_model').SpecModel} model
   * @param {{schemas?: import('./spec_json_schema').SpecSchemaResolver|null,
   *   changes?: import('./release/spec_change_marks').SpecChangeWriter|null}} [options]
   * @returns {SpecEditor}
   */
  static forModel(document, model, options = {}) {
    return new SpecEditor(document, new SpecReflection(model), options);
  }

  // --- resolution -----------------------------------------------------------

  /**
   * Resolves `path` against the meta-model, throwing an {@link Error} for a
   * dangling path — the strict companion to {@link SpecReflection#resolve}.
   *
   * @param {string} path
   * @returns {import('./spec_reflection').SpecResolution}
   */
  resolve(path) {
    const r = this.reflection.resolve(path);
    if (r === null) {
      throw new Error(`path '${path}' does not resolve against the model`);
    }
    return r;
  }

  // --- value leaves (content / scalar / enum / scalar list item) ------------

  /**
   * The typed value at the value leaf `path`, or `null` when unset.
   *
   * The returned type follows the model: `int`/`double`/`num`/`bool` scalars
   * return the parsed native value, enum leaves the validated constant name,
   * everything else the raw string. Throws an {@link Error} when `path` is not
   * a value leaf.
   *
   * @param {string} path
   * @returns {string|number|boolean|null}
   */
  value(path) {
    const r = this._valueLeaf(path);
    const raw = this.document.content(path);
    if (raw === null || raw === '') {
      return null;
    }
    if (r.kind === SpecNodeKind.ENUM_VALUE) {
      return somParseEnumName(raw, r.field !== null ? r.field.enumValues : []);
    }
    _requireReadable(r.field !== null ? r.field.type : null, raw, path, path);
    return _parseScalar(raw, _scalarBase(r.field !== null ? r.field.type : null));
  }

  /**
   * Sets the value leaf at `path` to `v`, converting at the store boundary.
   *
   * `null` clears. For typed scalars `v` must be the native type (or a string,
   * taken verbatim); for enum leaves `v` must be one of the field's constant
   * names. Throws an {@link Error} for a non-leaf path, a wrong value type, or
   * an out-of-domain enum name.
   *
   * An embedded member (SOM §11.3 rule 7) is written through
   * {@link setEmbedded}: `v` is its value (the embedded data model: arrays,
   * `Map`s or plain objects, scalars), or a `string` holding its YAML text,
   * which is read first (a text that does not parse throws a
   * {@link SpecEmbeddedException} with `embeddedParse`). Either way the value
   * is checked against its schema ({@link schemas}) and written canonically.
   *
   * @param {string} path
   * @param {string|number|boolean|null|Array|Map|Object} v
   */
  setValue(path, v) {
    const r = this._valueLeaf(path);
    if (
      r.kind === SpecNodeKind.CONTENT &&
      SpecEmbeddedContent.ofField(r.field) !== null &&
      v !== null &&
      v !== undefined &&
      v !== ''
    ) {
      let value = v;
      if (typeof v === 'string') {
        const parsed = parseEmbeddedYaml(v);
        if (!parsed.ok) {
          throw new SpecEmbeddedException(
            SpecEmbeddedFindingCode.EMBEDDED_PARSE,
            path,
            parsed.errors[0][0],
            parsed.errors.map(
              ([m, l]) => new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_PARSE, m, l),
            ),
          );
        }
        value = parsed.value;
      }
      const writer = this.changes;
      if (writer !== null) {
        writer.setEmbedded(path, value);
        return;
      }
      setEmbedded(this.document, path, value, {
        model: this.reflection.model,
        schemas: this.schemas,
      });
      return;
    }
    if (typeof v === 'object' && v !== null) {
      throw new Error(`path '${path}': a ${r.kind} leaf takes a scalar value`);
    }
    const formatted = this._format(v, r.kind, r.field, path);
    // A Markdown value is stored in its canonical form (SOM §11.3, *Markdown
    // inside a value*).
    const text =
      typeof formatted === 'string' && specValueIsMarkdown(this.reflection, path)
        ? specNormalizeValueMarkdown(formatted)
        : formatted;
    const writer = this.changes;
    if (writer !== null) {
      writer.setContent(path, text);
    } else {
      this.document.setContent(path, text);
    }
  }

  /**
   * @param {string} path
   * @returns {import('./spec_reflection').SpecResolution}
   */
  _valueLeaf(path) {
    const r = this.resolve(path);
    if (!r.isValueLeaf) {
      throw new Error(`path '${path}' is a ${r.kind} node, not a value leaf`);
    }
    return r;
  }

  // --- headlines (YRD3) -----------------------------------------------------

  /**
   * The stored headline at `path`, or `null` when the section renders its
   * effective default title.
   *
   * @param {string} path
   * @returns {?string}
   */
  headline(path) {
    this.resolve(path);
    return this.document.headline(path);
  }

  /**
   * Sets the stored headline at `path`; empty/`null` returns the section to its
   * default title.
   *
   * @param {string} path
   * @param {?string} value
   */
  setHeadline(path, value) {
    this.resolve(path);
    const writer = this.changes;
    if (writer !== null) {
      writer.setHeadline(path, value ?? '');
    } else {
      this.document.setHeadline(path, value ?? '');
    }
  }

  // --- typed form fields ----------------------------------------------------

  /**
   * The typed value of form `field` at the `@Form` section `path`, or `null`
   * when unset.
   *
   * Reads the form store and parses per the declared field type (enum fields
   * return the validated constant name). Throws an {@link Error} for a non-form
   * path, an unknown field name, or stored text the declared type cannot read
   * (`lots` in an `int` field) — such a value is reported by `validateDocument`
   * as `valueTypeMismatch` and is never silently read as unset.
   *
   * @param {string} path
   * @param {string} field
   * @returns {string|number|boolean|null}
   */
  formValue(path, field) {
    const ff = this._formField(path, field);
    const raw = this.document.formField(path, field);
    if (raw === null || raw === '') {
      return null;
    }
    if (ff.enumValues.length > 0) {
      return somParseEnumName(raw, ff.enumValues);
    }
    _requireReadable(ff.type, raw, path, `form field "${field}"`);
    return _parseScalar(raw, _scalarBase(ff.type));
  }

  /**
   * Sets form `field` at the `@Form` section `path` to the typed value `v`
   * (`null` clears), converting through the shared boundary helpers.
   *
   * Throws an {@link Error} for a wrong value type, an out-of-domain enum name,
   * or a string the declared type cannot read (`'lots'` for an `int`).
   *
   * @param {string} path
   * @param {string} field
   * @param {string|number|boolean|null} v
   */
  setFormValue(path, field, v) {
    const ff = this._formField(path, field);
    // A deprecated field is closed to new values; clearing stays allowed.
    if (ff.deprecated != null && v !== null && v !== undefined && v !== '') {
      throw new Error(
        `form field "${field}" of ${path} is deprecated: ${ff.deprecated}`,
      );
    }
    let stored =
      ff.enumValues.length > 0
        ? somFormatEnumName(this._stringOrNull(v, path, field), ff.enumValues)
        : this._format(v, SpecNodeKind.SCALAR, null, path, ff.type, field);
    if (typeof stored === 'string') {
      stored = specCanonicalValue(this.reflection, path, field, stored);
    }
    const writer = this.changes;
    if (writer !== null) {
      writer.setFormField(path, field, stored);
    } else {
      this.document.setFormField(path, field, stored);
    }
  }

  /**
   * The form-field specs of the `@Form` section at `path`, in declaration
   * order — the meta a generic editor UI renders from.
   *
   * @param {string} path
   * @returns {import('./spec_model').FormFieldSpec[]}
   */
  formFields(path) {
    const r = this.resolve(path);
    if (r.kind !== SpecNodeKind.FORM) {
      throw new Error(`path '${path}' is a ${r.kind} node, not a @Form section`);
    }
    return r.field !== null ? r.field.formFields : [];
  }

  /**
   * @param {string} path
   * @param {string} field
   * @returns {import('./spec_model').FormFieldSpec}
   */
  _formField(path, field) {
    for (const ff of this.formFields(path)) {
      if (ff.name === field) {
        return ff;
      }
    }
    throw new Error(`'${field}' is not a form field of ${path}`);
  }

  // --- structural operations ------------------------------------------------

  /**
   * Appends a new item to the list at `listPath` and returns its stable item
   * path.
   *
   * When the list field carries a `@SectionIdPattern` and no explicit
   * `sectionId` is given, a fresh id is generated from the pattern
   * ({@link generateListItemSectionId}, dated `month`/`day` — defaulting to
   * today). An explicit `sectionId` is uniqueness-checked against the list's
   * other items. Throws an {@link Error} when `listPath` is not a list.
   *
   * @param {string} listPath
   * @param {{sectionId?: ?string, month?: ?number, day?: ?number}} [options]
   * @returns {string}
   */
  addListItem(listPath, { sectionId = null, month = null, day = null } = {}) {
    const r = this.resolve(listPath);
    if (r.kind !== SpecNodeKind.LIST) {
      throw new Error(`path '${listPath}' is a ${r.kind} node, not a list`);
    }
    let id = sectionId;
    const pattern = r.field !== null ? r.field.sectionIdPattern : null;
    if ((id === null || id === undefined) && pattern !== null) {
      const today = new Date();
      id = generateListItemSectionId(
        pattern,
        month === null || month === undefined ? today.getMonth() + 1 : month,
        day === null || day === undefined ? today.getDate() : day,
        this.document.listItemSectionIds(listPath),
      );
    }
    const writer = this.changes;
    if (writer !== null) return writer.addListItem(listPath, { sectionId: id });
    return this.document.addListItem(listPath, id);
  }

  /**
   * Removes the list item at `itemPath` with every value beneath it. Returns
   * `true` when an item was found and removed.
   *
   * @param {string} itemPath
   * @returns {boolean}
   */
  removeListItem(itemPath) {
    const writer = this.changes;
    if (writer !== null) return writer.removeListItem(itemPath);
    return this.document.removeListItem(itemPath);
  }

  /**
   * Moves the list item at `itemPath` to `toIndex` of its list, or of `toList`
   * (`SpecDocument#moveListItem`).
   *
   * @param {string} itemPath
   * @param {number} toIndex
   * @param {{toList?: string|null}} [options]
   * @returns {import('./spec_document').SpecListItemMove}
   */
  moveListItem(itemPath, toIndex, { toList = null } = {}) {
    const writer = this.changes;
    if (writer !== null) {
      return writer.moveListItem(this.reflection.model, itemPath, toIndex, { toList });
    }
    return this.document.moveListItem(this.reflection.model, itemPath, toIndex, toList);
  }

  /**
   * Clears every value at `path` and beneath it — content, form entries, nested
   * list items, stored headlines and ids — returning the subtree to the
   * untouched "empty = no value" state (D4). The node itself remains
   * addressable (structure lives in the model, not the document). In a release
   * ({@link changes}) its values are marked deleted and its heading change ids
   * stay (`SpecChangeWriter.clearSection`).
   *
   * @param {string} path
   */
  clearSection(path) {
    this.resolve(path);
    const writer = this.changes;
    if (writer !== null) {
      writer.clearSection(path);
    } else {
      this.document.removeValuesUnder(path);
    }
  }

  // --- conversion -----------------------------------------------------------

  /**
   * Formats `v` for the store per the leaf's declared type; a string is stored
   * verbatim (the plain-text serialization is authoritative) when the type can
   * read it, and refused when it cannot.
   *
   * @param {string|number|boolean|null} v
   * @param {string} kind
   * @param {?import('./spec_model').SpecField} field
   * @param {string} path
   * @param {?string} [typeName]
   * @param {?string} [where]
   * @returns {string}
   */
  _format(v, kind, field, path, typeName = null, where = null) {
    if (v === null || v === undefined) {
      return '';
    }
    if (kind === SpecNodeKind.ENUM_VALUE) {
      return somFormatEnumName(
        this._stringOrNull(v, path, where !== null ? where : path),
        field !== null ? field.enumValues : [],
      );
    }
    const base = _scalarBase(
      typeName !== null && typeName !== undefined
        ? typeName
        : field !== null
          ? field.type
          : null,
    );
    const isNumber = typeof v === 'number';
    switch (base) {
      case 'int':
        if (isNumber && Number.isInteger(v)) {
          return somFormatInt(v);
        }
        break;
      case 'double':
        if (isNumber) {
          return somFormatDouble(v);
        }
        break;
      case 'num':
        if (isNumber) {
          return somFormatNum(v);
        }
        break;
      case 'bool':
        if (typeof v === 'boolean') {
          return somFormatBool(v);
        }
        break;
      default:
        break;
    }
    if (typeof v === 'string') {
      if (base === 'int' || base === 'double' || base === 'num' || base === 'bool') {
        return _readableText(base, v, where !== null ? where : path);
      }
      return v;
    }
    throw new Error(
      `${JSON.stringify(v)} at ${where !== null ? where : path}: ` +
        `wrong value type for a ${base !== null ? base : 'String'} field`,
    );
  }

  /**
   * @param {string|number|boolean|null} v
   * @param {string} path
   * @param {string} field
   * @returns {?string}
   */
  _stringOrNull(v, path, field) {
    if (v === null || v === undefined) {
      return null;
    }
    if (typeof v === 'string') {
      return v;
    }
    throw new Error(`${field}: expected a string for this field of ${path}`);
  }
}

module.exports = { SpecEditor };
