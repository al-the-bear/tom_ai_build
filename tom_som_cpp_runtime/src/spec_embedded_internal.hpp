/* spec_embedded_internal — the node tree of the full YAML reader of
 * spec_embedded.cpp, shared with the `*.tomspecs.yaml` codec: an embedded
 * member's node is any YAML (flow collections, anchors, quoted and folded
 * scalars), which the codec's own reader does not cover, so a document whose
 * tree has one is also read by this reader, walked beside the first. Not part
 * of the public API. */
#ifndef SPEC_EMBEDDED_INTERNAL_HPP
#define SPEC_EMBEDDED_INTERNAL_HPP

#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"

namespace som {
namespace detail {

struct YNode;
using YNodeP = std::shared_ptr<YNode>;

/* One node as read: a scalar (typed), a mapping or a sequence, with its line
 * and, for a scalar or a flow collection, its source text. */
struct YNode {
  enum class Kind { Scalar, Map, Seq } kind = Kind::Scalar;
  int line = 1;
  JsonPtr scalar;
  std::string source;
  std::vector<std::pair<YNodeP, YNodeP>> entries;
  std::vector<YNodeP> items;
};

/* `text` read by the full reader; std::runtime_error (the reader's message)
 * when it does not read. */
YNodeP readFullYaml(const std::string& text);

/* The data-model value of a node of the full reader (an alias is its anchored
 * node); std::invalid_argument for a map key that is not a string. */
JsonPtr embeddedValueOfYamlNode(const YNodeP& node);

} // namespace detail
} // namespace som

#endif // SPEC_EMBEDDED_INTERNAL_HPP
