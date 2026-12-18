/* spec_document_markdown_generated — generated parts of a rendition (SOM
 * §11.12): tables the rendition derives completely from the links of a
 * document, written at the start of the section they belong to as a
 * `derived` block and read back as nothing. A port of the C runtime's
 * `spec_document_markdown_generated.c` (the Rust runtime's
 * `spec_document_markdown_generated.rs`, itself a port of the Go, Python,
 * JavaScript, TypeScript and Dart runtimes'
 * `spec_document_markdown_generated`).
 * Internal to the Markdown codec (spec_document_markdown_internal.hpp). */
#include <algorithm>
#include <string>
#include <vector>

#include "spec_document_markdown_internal.hpp"
#include "spec_links_validator.hpp"
#include "spec_markdown_table.hpp"

namespace som {
namespace mdi {

/* A column of a generated table: its header, the place its cells read ("":
 * the row's id), whether it says only `yes` / `no`. */
struct GenColumn {
  const char* header;
  const char* place;
  bool covered;
};

/* A generated table: the section ids it opens, its label, the classes of its
 * rows, the classes the row's id is taken from (empty: the row's own), its
 * columns. */
struct MdGen::Table {
  std::vector<std::string> at;
  const char* label;
  std::vector<std::string> rows;
  std::vector<std::string> owner;
  std::vector<GenColumn> columns;
};

namespace {

/* The requirement classes whose elements are the rows of the requirement
 * views: every element `INTR.relatedRequirements` may name. */
const std::vector<std::string>& requirementClasses() {
  static const std::vector<std::string> classes{"FRE", "TERQ", "SECRQ", "ORRQ"};
  return classes;
}

/* The generated tables (SOM §11.12): the requirement views of
 * DP-part-model-links-5 / -11 (D1-D4) where the links hold a table. */
const std::vector<MdGen::Table>& generatedTables() {
  static const std::vector<MdGen::Table> tables{
      {{"RSP-TRAC", "RO-TRAC"},
       "Generated from each requirement's traceability; edit it there",
       requirementClasses(),
       {},
       {{"Requirement", "", false},
        {"Use cases", "RT-TRAC.relatedUseCases", false},
        {"Screens", "RETRAR.relatedScreens", false},
        {"Data entities", "RETRAR.relatedDataEntities", false},
        {"Tests", "RETRAR.relatedTestCases", false}}},
      {{"REQCOV"},
       "Generated from each requirement's test cases; edit them there",
       requirementClasses(),
       {},
       {{"Requirement", "", false},
        {"Covered", "RETRAR.relatedTestCases", true},
        {"By", "RETRAR.relatedTestCases", false}}},
      {{"RERE-REQU-LST"},
       "Generated from each requirement's dependencies; edit them there",
       {"RQDEP"},
       requirementClasses(),
       {{"Requirement", "", false},
        {"Dependency", "RQDEP.dependencyType", false},
        {"Related requirement", "RQDEP-RELA-REF.ref", false}}},
      {{"USCATR"},
       "Generated from each use case's traceability; edit it there",
       {"INEN"},
       {},
       {{"Use case", "", false},
        {"Process", "INTR.relatedProcess", false},
        {"Requirements", "INTR.relatedRequirements", false},
        {"Tests", "INTR.relatedTestCases", false}}},
  };
  return tables;
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

/* The generated table opening a heading with section id `id`, or null. */
const MdGen::Table* tableAt(const std::string& id) {
  for (const MdGen::Table& t : generatedTables()) {
    if (contains(t.at, id))
      return &t;
  }
  return nullptr;
}

std::string trimmed(const std::string& s) {
  auto ws = [](char ch) {
    return ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' || ch == '\f' ||
           ch == '\v';
  };
  std::size_t a = 0, b = s.size();
  while (a < b && ws(s[a]))
    a++;
  while (b > a && ws(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

std::string escapePipes(const std::string& s) {
  std::string out;
  for (char ch : s) {
    if (ch == '|')
      out += '\\';
    out += ch;
  }
  return out;
}

/* The length of the `:::` run opening a `derived` block on `line`
 * (`^ {0,3}:{3,}[ \t]*\{\.derived[\s}]`), 0 when it opens none. */
std::size_t derivedFence(const std::string& line) {
  std::size_t indent = 0;
  while (indent < line.size() && line[indent] == ' ')
    indent++;
  if (indent > 3)
    return 0;
  std::size_t p = indent;
  while (p < line.size() && line[p] == ':')
    p++;
  const std::size_t colons = p - indent;
  if (colons < 3)
    return 0;
  while (p < line.size() && (line[p] == ' ' || line[p] == '\t'))
    p++;
  static const std::string kOpen = "{.derived";
  if (line.compare(p, kOpen.size(), kOpen) != 0)
    return 0;
  p += kOpen.size();
  if (p >= line.size())
    return 0;
  const char ch = line[p];
  return ch == '}' || ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' ||
                 ch == '\f' || ch == '\v'
             ? colons
             : 0;
}

bool isBlank(const std::string& s) { return trimmed(s).empty(); }

} // namespace

bool isGeneratedPlace(MdNav& nav, MdCodec& c, const std::string& path) {
  const SomMetaNode* node = nav.tree().byPath(path);
  if (node == nullptr)
    return false;
  if (nav.walk(c, path)->headingPath != path)
    return false;
  return tableAt(mdHeadingIdOf(c, *node)) != nullptr;
}

/* The blocks of this document, by heading path: only the places whose table
 * has rows. */
const std::map<std::string, std::string>& MdGen::blocks(MdCodec& c) {
  if (blocks_.has_value())
    return *blocks_;
  std::map<std::string, std::string> out;
  for (const SomMetaNode* n : nav_->tree().allNodes()) {
    const std::string path = n->hasPath ? n->path : std::string();
    if (path.empty() || mdIsTransparentSection(c, *n) ||
        mdIsTransparentValue(*n)) {
      continue;
    }
    const Table* table = tableAt(mdHeadingIdOf(c, *n));
    if (table == nullptr)
      continue;
    if (std::optional<std::string> block = tableBlock(c, *table)) {
      out[path] = std::move(*block);
    }
  }
  blocks_ = std::move(out);
  return *blocks_;
}

const std::string* MdGen::block(MdCodec& c, const std::string& path) {
  const auto& all = blocks(c);
  auto it = all.find(path);
  return it == all.end() ? nullptr : &it->second;
}

bool MdGen::forces(MdCodec& c, const std::string& path) {
  for (const auto& kv : blocks(c)) {
    const std::string& p = kv.first;
    if (p == path ||
        (p.size() > path.size() && p.compare(0, path.size(), path) == 0 &&
         p[path.size()] == '/')) {
      return true;
    }
  }
  return false;
}

/* Every element of the document, in rendition order. */
const std::vector<std::string>& MdGen::items(MdCodec& c) {
  if (!items_.has_value()) {
    std::vector<std::string> out;
    collectItems(c, *nav_->tree().root(), nav_->rootSeg(), out);
    items_ = std::move(out);
  }
  return *items_;
}

void MdGen::collectItems(MdCodec& c, const SomMetaNode& node,
                         const std::string& path,
                         std::vector<std::string>& out) {
  const SpecDocument& doc = c.doc();
  for (const NodeRel& child : mdEffectiveChildren(c, node)) {
    const std::string p = path + "/" + child.rel;
    if (!doc.hasValuesUnder(p))
      continue;
    const std::string kind = child.node->kind;
    if (kind == kSomMetaKindList) {
      for (const std::string& item : doc.listItems(p)) {
        out.push_back(item);
        const SomMetaNode* element = child.node->elementNode.get();
        if (element != nullptr && !element->recursive) {
          collectItems(c, *element, item, out);
        }
      }
    } else if (kind == kSomMetaKindSection || kind == kSomMetaKindComplex) {
      collectItems(c, *child.node, p, out);
    }
  }
}

/* The section id of the class of the element at `item`, "" when it does not
 * resolve. */
std::string MdGen::classId(const std::string& item) const {
  const std::optional<SpecResolution> r = nav_->refl().resolve(item);
  if (!r.has_value() || r->targetClass == nullptr)
    return "";
  return r->targetClass->sectionId;
}

/* The block lines of `table` joined by '\n', unset when it has no row. */
std::optional<std::string> MdGen::tableBlock(MdCodec& c, const Table& table) {
  const SpecDocument& doc = c.doc();
  const SpecReflection refl = nav_->refl();
  std::vector<std::vector<std::string>> rows;
  for (const std::string& item : items(c)) {
    const std::string cls = classId(item);
    if (cls.empty() || !contains(table.rows, cls))
      continue;
    std::vector<std::string> cells;
    for (const GenColumn& col : table.columns) {
      if (col.place[0] == '\0') {
        cells.push_back(idCell(c, rowOwner(item, table)));
        continue;
      }
      const std::optional<SpecPlaceResolution> r =
          specResolvePlaceAt(refl, col.place, item);
      const std::string fld = r.has_value() ? r->field() : std::string();
      std::string value;
      if (r.has_value() && !fld.empty()) {
        if (const std::string* v = doc.formFieldOpt(r->path, fld))
          value = trimmed(*v);
      }
      if (col.covered) {
        cells.push_back(value.empty() ? "no" : "yes");
        continue;
      }
      if (value.empty()) {
        cells.push_back("");
        continue;
      }
      const SomMetaNode* formNode =
          r.has_value() ? nav_->tree().byPath(r->path) : nullptr;
      const SomFormFieldMeta* meta =
          formNode != nullptr && formNode->form.has_value()
              ? formNode->form->fieldNamed(fld)
              : nullptr;
      cells.push_back(meta != nullptr ? mdLinkedCellText(c, *meta, value)
                                      : escapePipes(value));
    }
    rows.push_back(std::move(cells));
  }
  if (rows.empty())
    return std::nullopt;
  std::vector<std::string> headers;
  for (const GenColumn& col : table.columns)
    headers.push_back(col.header);
  // The fences stand apart from the table, as a records div's do.
  std::string out =
      std::string("::: {.derived label=\"") + table.label + "\"}\n\n";
  out += specMarkdownTableRow(headers) + "\n";
  out += specMarkdownTableRow(std::vector<std::string>(headers.size(), "---")) +
         "\n";
  for (const auto& r : rows)
    out += specMarkdownTableRow(r) + "\n";
  out += "\n:::";
  return out;
}

/* The element a row names: itself, or its nearest owner of the table's owner
 * classes ("": none). */
std::string MdGen::rowOwner(const std::string& item, const Table& table) const {
  if (table.owner.empty())
    return item;
  std::string p = item;
  for (std::size_t slash = p.rfind('/'); slash != std::string::npos;
       slash = p.rfind('/')) {
    p = p.substr(0, slash);
    if (nav_->itemListPath(p).has_value()) {
      const std::string id = classId(p);
      if (!id.empty() && contains(table.owner, id))
        return p;
    }
  }
  return "";
}

/* A link to the element at `item` by its id and anchor. */
std::string MdGen::idCell(MdCodec& c, const std::string& item) {
  if (item.empty())
    return "";
  const std::shared_ptr<const MdWalk> w = nav_->walk(c, item);
  return referencePlaceholder(w->headingId, w->anchor);
}

bool opensDerived(const std::string& line) { return derivedFence(line) > 0; }

bool closesDerived(const std::string& open, const std::string& line) {
  const std::size_t n = derivedFence(open);
  if (n == 0)
    return false;
  std::size_t indent = 0;
  while (indent < line.size() && line[indent] == ' ')
    indent++;
  if (indent > 3)
    return false;
  std::size_t p = indent;
  while (p < line.size() && line[p] == ':')
    p++;
  if (p - indent < n)
    return false;
  for (; p < line.size(); p++) {
    if (line[p] != ' ' && line[p] != '\t')
      return false;
  }
  return true;
}

std::string resolveDerivedPlaceholders(const std::string& markdown) {
  if (markdown.find(kDerivedPlaceholder) == std::string::npos)
    return markdown;
  std::vector<std::string> lines;
  std::size_t from = 0;
  for (;;) {
    const std::size_t nl = markdown.find('\n', from);
    lines.push_back(markdown.substr(
        from, nl == std::string::npos ? std::string::npos : nl - from));
    if (nl == std::string::npos)
      break;
    from = nl + 1;
  }
  std::string out;
  bool first = true;
  auto put = [&out, &first](const std::string& l) {
    if (!first)
      out += '\n';
    out += l;
    first = false;
  };
  std::size_t i = 0;
  while (i < lines.size()) {
    if (lines[i] != kDerivedPlaceholder) {
      put(lines[i]);
      i++;
      continue;
    }
    std::size_t k = i + 1;
    while (k < lines.size() && isBlank(lines[k]))
      k++;
    if (k < lines.size() && opensDerived(lines[k])) {
      put("::: {.derived}");
      put(":::");
      i++;
    } else {
      i += 2; // the blank line after the placeholder goes with it
    }
  }
  return out;
}

} // namespace mdi
} // namespace som
