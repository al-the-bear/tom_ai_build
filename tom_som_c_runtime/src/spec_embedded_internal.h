/* spec_embedded_internal — the node tree of the full YAML reader of
 * spec_embedded_yaml.c, shared with the `*.tomspecs.yaml` codec: an embedded
 * member's node is any YAML (flow collections, anchors, quoted and folded
 * scalars), which the codec's own reader does not cover, so a document whose
 * tree has one is also read by this reader, walked beside the first. Not part
 * of the public API. */
#ifndef SPEC_EMBEDDED_INTERNAL_H
#define SPEC_EMBEDDED_INTERNAL_H

#include <stddef.h>

#include "som_json.h"

typedef struct SpecYamlFull SpecYamlFull;
/* A node of the full reader (borrowed from its SpecYamlFull). */
typedef struct Yn SpecYamlNode;

/* `text` read by the full reader; NULL (an owned message `<reason> (line
 * <n>)` to `*err`) when it does not read. */
SpecYamlFull *spec_yaml_full_read(const char *text, char **err);
void spec_yaml_full_free(SpecYamlFull *f);
const SpecYamlNode *spec_yaml_full_root(const SpecYamlFull *f);
int spec_yaml_full_is_map(const SpecYamlNode *n);
int spec_yaml_full_is_scalar(const SpecYamlNode *n);
size_t spec_yaml_full_map_len(const SpecYamlNode *n);
const SpecYamlNode *spec_yaml_full_map_key(const SpecYamlNode *n, size_t i);
const SpecYamlNode *spec_yaml_full_map_value(const SpecYamlNode *n, size_t i);
/* The text of a key scalar (owned); NULL for a key that is no scalar. */
char *spec_yaml_full_key_text(const SpecYamlNode *k);
/* The node under `key` of the mapping `map`; NULL when none. */
const SpecYamlNode *spec_yaml_full_child(const SpecYamlNode *map,
                                         const char *key);
/* The data-model value of a node (an alias is its anchored node), owned; NULL
 * (`a map key is not a string` to `*err`) for a map key that is not a
 * string. */
SomJson *spec_yaml_full_value(const SpecYamlNode *node, char **err);

#endif /* SPEC_EMBEDDED_INTERNAL_H */
