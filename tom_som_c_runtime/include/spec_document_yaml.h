/* spec_document_yaml — generic YAML codec for the native `*.tomspecs.yaml`
 * document format — **hierarchical format v2** (SOM §12); a faithful port of
 * the Go `spec_document_yaml.go` (which itself ports `spec_document_yaml.dart`
 * / `spec_document_yaml.ts`).
 *
 * One nested YAML tree whose indentation mirrors the document structure: every
 * model node becomes a mapping key (`<section-id> <member-name>`, SOM §12.2),
 * sections nest their children, list items appear under their container keyed
 * by their stored section id (or an anonymous positional `<member>-<n>` key),
 * a node's own body text uses the literal key `content`, and form fields use
 * their bare field names. The former flat two-level path-map format
 * (`document: {content: {"A/b": …}}`) is **retired**; readers reject
 * `version: 1` files with a clear error (no compatibility path).
 *
 * Text values are written as literal block scalars (`|2-`), with the SOM §12.4
 * escaping rules: the emitter is **self-verifying** (it re-parses each scalar
 * it produces via the hand-rolled yaml reader and falls back to a
 * double-quoted JSON-escaped flow scalar when the parse differs). Text is
 * written as stored: runs of empty lines are kept, so a value round-trips
 * exactly. Non-text values (`int` /
 * `double` / `bool`, enum member names) are plain scalars when
 * `spec_yaml_is_plain_scalar` allows them (SOM §12.5) — the rule itself, not a
 * re-parse with this port's reader. The JSON quoting is byte-for-byte identical
 * to JavaScript's JSON.stringify (`som_json_encode_str`) so output is stable
 * across every language port.
 *
 * Both `encode_yaml` and `decode_yaml` walk the SomMetaTree of the document
 * root: the file carries **no paths** — the runtime reconstructs them by
 * matching keys against the metadata tree, and a key that matches nothing at
 * its position is a structured load error (no silent skips). Symmetrically,
 * `encode_yaml` errors when the document holds values the tree cannot place
 * (nothing is silently dropped).
 *
 * The optional `review:` pass is carried by the runtime uninterpreted, read and
 * written back (`decode_yaml` returns it as a raw mapping for the editor to
 * interpret).
 *
 * Divergences shared with the hand-rolled parser (documented in the JS/TS
 * ports too): a bare `key:` parses as an empty mapping (which counts as an
 * empty scalar at scalar positions), and the parser never yields booleans.
 */
#ifndef SPEC_DOCUMENT_YAML_H
#define SPEC_DOCUMENT_YAML_H

#include "som_util.h"
#include "spec_document.h"
#include "spec_json_schema.h"
#include "spec_meta.h"
#include "spec_model.h"
#include "yaml.h"

/* The on-disk format version (independent of the model-version stamp).
 * Version 2 is the hierarchical tree format; version-1 flat files are
 * rejected on read. */
#define SPEC_YAML_FORMAT_VERSION 2

/* SpecYamlContents is the decoded passes of a `*.tomspecs.yaml` file: the
 * `document:` pass as a populated SpecDocument (its model_version already set
 * from the file stamp), the `review:` pass as a raw mapping (the runtime
 * carries it uninterpreted and writes it back; an owned deep clone, NULL when
 * the file has no `review:` key), and the optional authoring model-version
 * stamp. */
typedef struct {
  SpecDocument document;
  /* owned; NULL when the file has no `review:` key, otherwise a YAML_MAP —
   * empty for an explicit `review: {}` or a bare `review:` — so passing it
   * straight back to `encode_yaml_with_review` reproduces the file either way
   * (SOM §12.1); NULL is the absent value, and `spec_yaml_stale_review_paths`
   * / `spec_yaml_rekey_review` treat it as an empty map. Its plain scalars are
   * typed by the YAML 1.2 core schema (SOM §12.5): `~` / `null` / `Null` /
   * `NULL` and an empty value → YAML_NULL; `true|True|TRUE|false|False|FALSE`
   * → YAML_BOOL; `[-+]?[0-9]+`, `0o[0-7]+`, `0x[0-9a-fA-F]+` → YAML_INT, a
   * decimal integer outside the signed 64-bit range → YAML_FLOAT (never
   * saturated); `[-+]?(.[0-9]+|[0-9]+(.[0-9]*)?)([eE][-+]?[0-9]+)?`,
   * `[-+]?.inf` and `.nan` (each in its three case forms) → YAML_FLOAT; a JSON
   * flow list → YAML_SEQ; anything else a string. Quoted and block scalars
   * are always strings. Passing it back to `encode_yaml_with_review` writes
   * every value in its canonical form, so a canonical file round-trips byte
   * for byte. */
  YamlValue *review;
  char *model_version; /* owned; "" when absent */
} SpecYamlContents;

void spec_yaml_contents_free(SpecYamlContents *c);

/* Serializes `document` to a header + `version:` (+ `modelVersion:`) +
 * hierarchical `document:` pass, walking `tree` (the metadata tree of the
 * document's root).
 *
 * Sibling order is the tree's child order (@SerializationOrder), list items
 * follow their stored sequence; emission is sparse (only populated subtrees
 * appear). A document with no values still writes its root key, as
 * `document:` + `  <root key>: {}` — never `document: {}` — because the root
 * key is the file's only record of which document root it is (SOM §12.3
 * rule 4); decode keeps accepting `document: {}`. Returns an owned string; when
 * the document holds values `tree` cannot place returns NULL and, when `err` is
 * non-NULL, writes an owned structured message — nothing is silently dropped.
 */
char *encode_yaml(const SpecDocument *document, const SomMetaTree *tree,
                  const char *model_version, char **err);

/* `encode_yaml`, followed by `review` written as the `review:` pass
 * (`spec_yaml_write_review_pass`) when non-NULL — typically the raw map
 * `decode_yaml` returned, so that a load followed by a save keeps a reviewed
 * document's review state. The runtime does not interpret it; with a NULL
 * `review` the file carries no `review:` pass (exactly `encode_yaml`). Build a
 * review in code with `yaml_value_from_json`. Borrowed `review`; owned result,
 * NULL with `*err` on the same conditions as `encode_yaml`. */
char *encode_yaml_with_review(const SpecDocument *document,
                              const SomMetaTree *tree,
                              const char *model_version,
                              const YamlValue *review, char **err);

/* `encode_yaml_with_review` with the resolver that finds an embedded member's
 * schema (NULL: the bundled copies). An embedded member (SOM §12.3 rule 8) is
 * written as the YAML list or mapping itself, canonically (keys in its
 * schema's order); stored text that does not parse as YAML cannot be written
 * as structure and fails. A section's heading change ids (SOM §11.2) are
 * written as the literal `changes` key, a block YAML list right after `units`
 * (SOM §12.3 rule 6). `schemas` is borrowed. */
char *encode_yaml_with_schemas(const SpecDocument *document,
                               const SomMetaTree *tree,
                               const char *model_version,
                               const YamlValue *review,
                               SpecSchemaResolver *schemas, char **err);

/* Writes `review` (a YAML_MAP) as the `review:` pass, passed through without
 * interpretation: entries sorted by path (byte order, JSON-quoted keys at
 * indent 2), each entry's fields sorted by name (plain keys,
 * `spec_yaml_plain_key`). Sorting, rather than keeping the map's order, makes
 * the output the same in every port and keeps decode followed by encode
 * byte-identical. Null, booleans, numbers and identifier-like strings
 * (^[A-Za-z_][A-Za-z0-9_]*$, not a YAML word such as `yes` / `null`) are
 * written plain — scalars in the canonical form of SOM §12.5: `null`,
 * `true` / `false`, ints in decimal, floats as `.nan` / `.inf` / `-.inf` or
 * the shortest round-tripping digits in JavaScript's Number toString layout
 * with `.0` appended to a whole fixed-notation value (`3.0`, `1e+300`,
 * `1e-7`); any other string as a self-verified block scalar; a nested
 * map one level deeper (`{}` when empty); a sequence as a JSON flow sequence.
 * An empty (or non-map) review writes `review: {}`. */
void spec_yaml_write_review_pass(SomBuf *out, const YamlValue *review);

/* The review paths (keys of `review`) that no longer resolve against
 * `document`: paths `model` cannot resolve, and paths running through a list
 * item the document does not hold (an item that was removed). Byte-sorted.
 * Reports only — it never edits `review`. `*out` is initialised by the
 * callee; free it with `som_strlist_free`. */
void spec_yaml_stale_review_paths(const SpecModel *model,
                                  const SpecDocument *document,
                                  const YamlValue *review, SomStrList *out);

/* `review` with every path a list-item move renamed (`renamed_from[i]` →
 * `renamed_to[i]`, as `spec_document_move_list_item` returns them) re-keyed —
 * the entry for an item and every entry under it (`spec_rekey_path`); entries
 * under no renamed path are kept as they are, in their order (a key two
 * entries re-key to keeps its first place and the later value). A new owned
 * YAML_MAP (empty for a NULL or non-map `review`), values deep-copied;
 * `review` is not changed. Free with `yaml_value_free`. */
YamlValue *spec_yaml_rekey_review(const YamlValue *review,
                                  const SomStrList *renamed_from,
                                  const SomStrList *renamed_to);

/* Parses a `*.tomspecs.yaml` file into its passes, matching every `document:`
 * key against `tree`. On success writes `*out` (owned by the caller; release
 * with `spec_yaml_contents_free`) and returns 1.
 *
 * Returns 0 (writing an owned message to `*err` when non-NULL) for a
 * missing/unsupported `version:` (version 1 is rejected explicitly — the flat
 * format has no compatibility path), for any key the metadata tree cannot
 * place, and for malformed value shapes. A missing/empty `document:` pass
 * decodes as an empty document. */
int decode_yaml(const char *yaml_text, const SomMetaTree *tree,
                SpecYamlContents *out, char **err);

/* `decode_yaml` with the resolver that finds an embedded member's schema
 * (NULL: the bundled copies): an embedded member's node (SOM §12.3 rule 8) is
 * read as its value and stored as its canonical YAML text, keys in its
 * schema's order; a `changes` key holds a section's heading change ids.
 * `schemas` is borrowed. */
int decode_yaml_with_schemas(const char *yaml_text, const SomMetaTree *tree,
                             SpecSchemaResolver *schemas,
                             SpecYamlContents *out, char **err);

/* ---- shared scalar machinery (public for the review-pass writer) ---- */

/* Returns the mapping key a metadata node writes (SOM §12.2): its effective
 * section id, one space, then the exact member name (class name on the
 * document root); just the name when the node carries no id. Owned result. */
char *spec_yaml_node_key(const SomMetaNode *node);

/* Returns `key` as a plain key when it is YAML-safe by construction (section
 * ids, member names, `<id> <name>` pairs), else a JSON-quoted one. Owned. */
char *spec_yaml_plain_key(const char *key);

/* Whether `value` (UTF-8) may be written as a plain one-line YAML scalar (SOM
 * §12.5): a strict YAML 1.2 parser reads `_v: <value>` (and `- <value>`) back
 * as exactly `value`, and a YAML 1.1 parser does too. The rule:
 *
 * - not empty, no line break, no control character (below U+0020, U+007F to
 *   U+009F, U+FEFF, U+2028, U+2029 — tested on decoded code points), no space
 *   or tab at either end;
 * - not starting with an indicator — `?` `:` `,` `[` `]` `{` `}` `#` `&` `*`
 *   `!` `|` `>` `'` `"` `%` `@` `` ` `` — nor with `-` followed by a space or
 *   alone, nor with `---` or `...`;
 * - no `: `, no ` #`, not ending with `:`;
 * - not a YAML 1.1-only boolean word or sexagesimal number;
 * - a value the YAML 1.2 core schema reads as null, a bool or a number only in
 *   a form every runtime prints back the same: `true`, `false`, a decimal
 *   integer of up to 15 digits (not `-0`), or a decimal fraction with up to 15
 *   significant digits, no trailing zero (but `x.0`), no exponent and not
 *   below 0.000001 (`-0.0` excluded).
 *
 * Returns 1 when it may, 0 otherwise. */
int spec_yaml_is_plain_scalar(const char *value);

/* Collapses runs of two or more consecutive empty lines to a single empty
 * line. A helper for callers that want that normalisation; the codec itself
 * writes text as stored (SOM §12.4), so a value round-trips exactly. Owned
 * result. */
char *spec_yaml_dedup_empty_lines(const char *value);

/* Writes `<indent><key>: <scalar>` into `out`, where the scalar is a
 * self-verified block scalar (or a JSON-quoted fallback) and the key is
 * JSON-quoted. Block body lines are re-indented past `key_indent`. */
void spec_yaml_write_scalar(SomBuf *out, size_t key_indent, const char *key,
                            const char *value);

/* Writes a document's header into `out` (TS `writeHeader`): the header
 * comment, the `version:` line, and the `modelVersion:` stamp when
 * `model_version` is neither NULL nor empty. */
void spec_yaml_write_header(SomBuf *out, const char *model_version);

/* Returns `key` JSON-quoted (TS `yamlKey`): a valid YAML flow scalar that
 * quotes and escapes any path or field name. Owned result (free()). */
char *spec_yaml_key(const char *key);

/* A review scalar in the form that reads back as the same value and type (TS
 * `reviewScalar`, SOM §12.5): `null`, `true` / `false`, an integer in decimal,
 * a float in JavaScript's Number layout with `.0` on a whole value, and
 * `.nan` / `.inf` / `-.inf`; a string verbatim. Owned result (free()). */
char *spec_yaml_review_scalar(const YamlValue *v);

#endif /* SPEC_DOCUMENT_YAML_H */
