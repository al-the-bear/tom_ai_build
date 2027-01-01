/* spec_embedded — embedded YAML sections (SOM §11.3 rule 7; DocSpecs
 * specification, *Embedded YAML*): a section whose type says `format: yaml`
 * and carries a `content:` block holds one fenced `yaml` block, read into the
 * JSON data model and checked against a JSON Schema. A faithful port of the
 * checking half of the Dart `spec_embedded.dart` (SpecEmbeddedContent,
 * findEmbeddedYamlBlock, parseEmbeddedYaml, checkEmbeddedYaml,
 * checkEmbeddedValue); the SOM document API on embedded members (writing,
 * setEmbedded, bindings) is not ported.
 *
 * The YAML is read as DocSpecs reads it: YAML 1.2 with the core schema,
 * aliases expanded, a date kept as the string written, a map key that is not
 * a string a parse finding at the key's line. The reader is hand-written (no
 * dependency); it reads block and flow collections, plain, quoted and block
 * scalars (`|`, `>`, with chomping and indentation indicators), anchors,
 * aliases, the core tags (`!!str`, `!!int`, ...) and comments. A parse error
 * names the line the reader stopped at; its message is the reader's own (the
 * other runtimes word theirs differently; the line is the contract).
 *
 * Findings carry the DocSpecs rule names: `embeddedMissing`, `embeddedParse`,
 * `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
 * `embeddedSchemaUnsupported` and the warning `embeddedComments`.
 *
 * Ownership: every struct owns its strings and lists; free each with its
 * `*_free`.
 */
#ifndef SPEC_EMBEDDED_H
#define SPEC_EMBEDDED_H

#include <stddef.h>

#include "som_json.h"
#include "spec_json_schema.h"
#include "yaml.h"

/* The finding codes (the DocSpecs rule names). */
#define SPEC_EMBEDDED_MISSING "embeddedMissing"
#define SPEC_EMBEDDED_PARSE "embeddedParse"
#define SPEC_EMBEDDED_SCHEMA "embeddedSchema"
#define SPEC_EMBEDDED_DUPLICATE_KEY "embeddedDuplicateKey"
#define SPEC_EMBEDDED_SCHEMA_NOT_FOUND "embeddedSchemaNotFound"
#define SPEC_EMBEDDED_SCHEMA_UNSUPPORTED "embeddedSchemaUnsupported"
#define SPEC_EMBEDDED_COMMENTS "embeddedComments"

/* The message prefix of an `embeddedParse` the YAML reader words. */
#define SPEC_EMBEDDED_PARSER_PREFIX "the YAML does not parse: "

/* What the YAML of an embedded section must be: the `content:` block of a
 * DocSpecs section type. "" stands for an absent string. */
typedef struct {
  char *media_type; /* owned; e.g. application/vnd.tom.tomspecs.…+yaml */
  char *schema;     /* owned; a `$id` or a path relative to the DocSpecs
                     * schema file; "" when none */
  char *shape;      /* owned; `list`, `map` or `value` (the default) */
  char *item_key;   /* owned; with `shape: list` the key identifying an entry,
                     * "" when none */
} SpecEmbeddedContent;

/* A content definition from its parts (NULL / "" for an absent string, NULL
 * shape for `value`); every string copied. */
void spec_embedded_content_init(SpecEmbeddedContent *c, const char *media_type,
                                const char *schema, const char *shape,
                                const char *item_key);

/* Reads the DocSpecs `content:` block (`yaml`, a mapping) of section type
 * `type_name` (DocSpecs specification, *The `content:` block*). Refuses
 * (returns 0, an owned message naming the type to `*err` when non-NULL) an
 * unknown key, a missing `media-type` or `schema`, a `shape` other than
 * `list`, `map` or `value`, and an `item-key` without `shape: list`. On
 * success fills `*out` and returns 1. */
int spec_embedded_content_from_docspecs(const char *type_name,
                                        const YamlValue *yaml,
                                        SpecEmbeddedContent *out, char **err);

void spec_embedded_content_free(SpecEmbeddedContent *c);

/* The address of the list entry whose item key value is `key_value` in the
 * section `section_id`: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`). Owned. */
char *spec_embedded_entry_address(const char *section_id,
                                  const char *key_value);

/* The one fenced `yaml` block of an embedded section's text, or why there is
 * none. */
typedef struct {
  char *content;    /* owned; the YAML between the fences ("" with a problem) */
  int content_line; /* the line of the content's first line (0 with a
                     * problem) */
  char *problem;    /* owned; why there is no single block, NULL when there
                     * is one */
} SpecEmbeddedBlock;

/* Finds the one fenced `yaml` block of `lines` (exactly one block whose
 * language is `yaml`, nothing beside it but blank lines); `first_line` is the
 * line number of `lines[0]`. Free `*out` with spec_embedded_block_free. */
void spec_find_embedded_yaml_block(const char *const *lines, size_t len,
                                   int first_line, SpecEmbeddedBlock *out);

void spec_embedded_block_free(SpecEmbeddedBlock *b);

/* The line of one node of a read value, by its JSON Pointer. */
typedef struct {
  char *pointer; /* owned; `""` the root, `/0/provider` */
  int line;      /* 1-based, in the text */
} SpecEmbeddedLine;

/* Why a text does not read: the message and the 1-based line (0: none). */
typedef struct {
  char *message; /* owned */
  int line;
} SpecEmbeddedParseError;

/* A read embedded YAML text. */
typedef struct {
  /* The value: objects with string keys, arrays, strings, numbers, booleans
   * and null (owned; never NULL when the text reads, NULL when it does not).
   */
  SomJson *value;
  SpecEmbeddedLine *lines; /* every node's line, in document order */
  size_t lines_len;
  SpecEmbeddedParseError *errors; /* in order; none when the text reads */
  size_t errors_len;
  int comment_line; /* the line of the first YAML comment, 0 when none */
} SpecEmbeddedParse;

/* Reads the YAML `text` of an embedded value (YAML 1.2 core schema, aliases
 * expanded, dates kept as the string written). A map key that is not a string
 * is an error at its line. Free `*out` with spec_embedded_parse_free. */
void spec_embedded_parse_yaml(const char *text, SpecEmbeddedParse *out);

void spec_embedded_parse_free(SpecEmbeddedParse *p);

/* The line of the node at `pointer`, else of its nearest ancestor that has
 * one; 0 when none. */
int spec_embedded_parse_line_of(const SpecEmbeddedParse *p,
                                const char *pointer);

/* One finding of an embedded value. */
typedef struct {
  const char *code; /* one of the SPEC_EMBEDDED_* codes (static) */
  char *message;    /* owned */
  int line;         /* the line it concerns, 0 for the section as a whole */
} SpecEmbeddedFinding;

typedef struct {
  SpecEmbeddedFinding *items;
  size_t len;
  size_t cap;
} SpecEmbeddedFindingList;

void spec_embedded_finding_list_init(SpecEmbeddedFindingList *l);
void spec_embedded_finding_list_free(SpecEmbeddedFindingList *l);

/* Whether a finding is a warning: only `embeddedComments` is. */
int spec_embedded_finding_is_warning(const SpecEmbeddedFinding *f);

/* The findings of an embedded YAML `text` (the content of its fenced block,
 * whose first line is line `first_line`) of a section of `content` with id
 * `section_id`, appended to `*out` in the DocSpecs order: the parse
 * (`embeddedParse`, and nothing else then), the comments (`embeddedComments`),
 * then spec_check_embedded_value. Lines are document lines. */
void spec_check_embedded_yaml(const char *text,
                              const SpecEmbeddedContent *content,
                              SpecSchemaResolver *resolver,
                              const char *section_id, int first_line,
                              SpecEmbeddedFindingList *out);

/* Maps a JSON Pointer of the checked value to its line (0: not known). */
typedef int (*SpecEmbeddedLineOf)(void *ctx, const char *pointer);

/* The findings of a read embedded `value`, appended to `*out` in this order:
 * the shape (an `embeddedSchema` at `$`), the item key
 * (`embeddedDuplicateKey`: an entry without the key, a key value that
 * repeats — at the repeat), then the schema — `embeddedSchemaNotFound` when
 * it or a schema it `$ref`s is not found, else each unsupported keyword met
 * (`embeddedSchemaUnsupported`) and each error (`embeddedSchema`, `<JSON
 * path>: <message>`). `line_of` (may be NULL) maps a pointer to its line. */
void spec_check_embedded_value(const SomJson *value,
                               const SpecEmbeddedContent *content,
                               SpecSchemaResolver *resolver,
                               const char *section_id,
                               SpecEmbeddedLineOf line_of, void *ctx,
                               SpecEmbeddedFindingList *out);

/* ---- the refusal of an embedded write ------------------------------------ */

/* An embedded value that was not read or not written; nothing was changed
 * (the C form of the reference's `SpecEmbeddedException`). `code` is NULL
 * while there is no refusal, else one of the SPEC_EMBEDDED_* codes (static):
 * `embeddedParse` (the stored text, or the text written, does not read),
 * `embeddedMissing` (rendition text), `embeddedSchema`,
 * `embeddedDuplicateKey` or `embeddedSchemaNotFound` (the value was not
 * written), or SPEC_EMBEDDED_NOT_MEMBER (the path is no embedded member).
 * Initialise with spec_embedded_error_init, release with
 * spec_embedded_error_free. */
typedef struct {
  const char *code;                 /* static; NULL: no refusal */
  char *path;                       /* owned; the document path */
  char *message;                    /* owned */
  SpecEmbeddedFindingList findings; /* the findings behind it, in order */
} SpecEmbeddedError;

/* The code of a write at a path that is no embedded member (the reference
 * throws an ArgumentError there). */
#define SPEC_EMBEDDED_NOT_MEMBER "notEmbedded"

void spec_embedded_error_init(SpecEmbeddedError *e);
void spec_embedded_error_free(SpecEmbeddedError *e);
/* Sets `*e` (when non-NULL, freeing what it held) to `code` at `path` with
 * `message`; `findings` (may be NULL) is moved into it. */
void spec_embedded_error_set(SpecEmbeddedError *e, const char *code,
                             const char *path, const char *message,
                             SpecEmbeddedFindingList *findings);

/* The embedded members of a document's model bound to the document
 * (spec_embedded_api.h). Reference-counted: a document holding one keeps a
 * reference. */
typedef struct SpecEmbeddedBinding SpecEmbeddedBinding;

#endif /* SPEC_EMBEDDED_H */
