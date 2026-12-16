#include "spec_place.hpp"

#include <map>
#include <set>
#include <utility>

#include "som_json.hpp"
#include "spec_paths.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

bool isAlnum(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9');
}

bool isAlpha(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

/* `^[A-Za-z0-9][A-Za-z0-9-]*$` — a section id segment. */
bool isPlaceSegment(const std::string& s) {
  if (s.empty() || !isAlnum(s[0]))
    return false;
  for (char c : s) {
    if (!isAlnum(c) && c != '-')
      return false;
  }
  return true;
}

/* `^[A-Za-z_][A-Za-z0-9_]*$` — a form field name. */
bool isPlaceField(const std::string& s) {
  if (s.empty() || !(isAlpha(s[0]) || s[0] == '_'))
    return false;
  for (char c : s) {
    if (!isAlnum(c) && c != '_')
      return false;
  }
  return true;
}

/* `^@?[A-Za-z_][A-Za-z0-9_]*$` — a slot. */
bool isPlaceSlot(const std::string& s) {
  return isPlaceField(!s.empty() && s[0] == '@' ? s.substr(1) : s);
}

bool isSpace(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' ||
         c == '\f';
}

std::string trimmed(const std::string& s) {
  std::size_t b = 0, e = s.size();
  while (b < e && isSpace(s[b]))
    b++;
  while (e > b && isSpace(s[e - 1]))
    e--;
  return s.substr(b, e - b);
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t start = 0;
  while (true) {
    std::size_t at = s.find(sep, start);
    if (at == std::string::npos) {
      out.push_back(s.substr(start));
      return out;
    }
    out.push_back(s.substr(start, at - start));
    start = at + 1;
  }
}

std::string joinWith(const std::vector<std::string>& v, const std::string& sep,
                     std::size_t n) {
  std::string out;
  for (std::size_t i = 0; i < n && i < v.size(); i++) {
    if (i > 0)
      out += sep;
    out += v[i];
  }
  return out;
}

std::string jsonStrList(const std::vector<std::string>& items) {
  std::string out = "[";
  for (std::size_t i = 0; i < items.size(); i++) {
    if (i > 0)
      out += ",";
    out += jsonEncodeStr(items[i]);
  }
  return out + "]";
}

bool endsWith(const std::string& s, const std::string& tail) {
  return s.size() >= tail.size() &&
         s.compare(s.size() - tail.size(), tail.size(), tail) == 0;
}

/* ---- the positions of a subtree ----------------------------------------- */

struct PlaceScope {
  std::string path;
  const SpecClass* cls = nullptr;
  bool isListElement = false;
};

enum class Shape { Section, List, Form, Content };

struct PlaceNode {
  std::string id;
  std::string path;
  std::string className;
  Shape shape = Shape::Section;
  bool ownNode = false;
  const std::vector<FormFieldSpec>* formFields = nullptr;
  std::string formPath;
  std::string contentPath;
  bool isListElement = false;
};

struct PlacePosition {
  PlaceNode node;
  std::vector<std::string> ids;
  const SpecField* member = nullptr;
};

/* Every addressable position beneath (and including) `scope`, in model order.
 * A class reached again on its own path is not descended into, and a
 * `@Reference` member is a place whose target is not walked. */
class PositionWalker {
public:
  explicit PositionWalker(const SpecReflection& refl) : refl_(refl) {}

  std::vector<PlacePosition> out;

  void walk(const SpecClass& cls, const std::string& path,
            const std::vector<std::string>& ids, bool isItem,
            const SpecField* via) {
    if (onPath_.count(cls.name) != 0)
      return;
    onPath_.insert(cls.name);
    const SpecField* content = cls.fieldNamed("content");
    std::vector<std::string> here = ids;
    if (!cls.sectionId.empty()) {
      here.push_back(cls.sectionId);
      PlaceNode node;
      node.id = cls.sectionId;
      node.path = path;
      node.className = cls.name;
      node.shape = Shape::Section;
      node.ownNode = true;
      node.isListElement = isItem;
      if (content != nullptr) {
        const std::string seg =
            path + "/" + SpecReflection::fieldSegment(*content);
        if (content->kind == kSpecFieldKindForm) {
          node.formFields = &content->formFields;
          node.formPath = seg;
        } else if (content->kind == kSpecFieldKindContent) {
          node.contentPath = seg;
        }
      }
      out.push_back(PlacePosition{std::move(node), here, via});
    }
    for (const SpecField& f : cls.fields) {
      const std::string memberPath =
          path + "/" + SpecReflection::fieldSegment(f);
      std::vector<std::string> below = here;
      if (f.name != "content" && !f.sectionId.empty()) {
        below.push_back(f.sectionId);
        Shape shape = Shape::Content;
        if (f.kind == kSpecFieldKindList) {
          shape = Shape::List;
        } else if (f.kind == kSpecFieldKindForm) {
          shape = Shape::Form;
        } else if (f.kind == kSpecFieldKindComplex ||
                   f.kind == kSpecFieldKindSection) {
          shape = Shape::Section;
        }
        PlaceNode node;
        node.id = f.sectionId;
        node.path = memberPath;
        node.className = cls.name;
        node.shape = shape;
        node.ownNode = false;
        if (f.kind == kSpecFieldKindForm) {
          node.formFields = &f.formFields;
          node.formPath = memberPath;
        }
        if (shape == Shape::Content)
          node.contentPath = memberPath;
        out.push_back(PlacePosition{std::move(node), below, &f});
      }
      if (specHasAnnotation(f.annotations, "Reference"))
        continue;
      if (f.kind == kSpecFieldKindList && f.elementIsComplex) {
        if (const SpecClass* el = refl_.classNamed(f.elementType)) {
          walk(*el, memberPath + "-*", below, true, &f);
        }
      } else if (f.kind == kSpecFieldKindComplex ||
                 f.kind == kSpecFieldKindSection) {
        if (const SpecClass* child = specPlaceClassOf(refl_, f)) {
          walk(*child, memberPath, below, false, &f);
        }
      }
    }
    onPath_.erase(cls.name);
  }

private:
  const SpecReflection& refl_;
  std::set<std::string> onPath_;
};

std::vector<PlacePosition> placePositions(const SpecReflection& refl,
                                          const PlaceScope& scope) {
  PositionWalker w(refl);
  w.walk(*scope.cls, scope.path, {}, scope.isListElement, nullptr);
  return std::move(w.out);
}

/* The scope a place is looked for in under `anchor`; unset with `*err` set
 * when there is none. */
std::optional<PlaceScope> placeScopeOf(const SpecReflection& refl,
                                       const std::string& anchor, bool scoped,
                                       const std::string& text,
                                       std::optional<SpecPlaceError>* err) {
  const std::vector<std::string> segs = specPathSegments(anchor);
  for (std::size_t n = segs.size(); n >= 1; n--) {
    const std::string path = joinWith(segs, "/", n);
    const std::optional<SpecResolution> r = refl.resolve(path);
    const SpecClass* cls = nullptr;
    if (r && r->targetClass != nullptr)
      cls = refl.classNamed(r->targetClass->name);
    if (n == segs.size() && cls == nullptr) {
      err->emplace(kSpecPlaceProblemAnchorUnresolved, text,
                   "has the anchor " + anchor +
                       ", which resolves to no section");
      return std::nullopt;
    }
    const bool isItem = r && r->kind == kSpecNodeKindListItemComplex;
    if (!scoped || isItem) {
      // As in Dart (`r!.targetClass!`): an ancestor that resolves to no class
      // cannot be a scope.
      if (cls == nullptr) {
        err->emplace("", text, "no class at " + path);
        return std::nullopt;
      }
      return PlaceScope{path, cls, isItem};
    }
  }
  err->emplace(kSpecPlaceProblemNotScoped, text,
               "is `./`-scoped, but no list element lies at or above " +
                   anchor);
  return std::nullopt;
}

/* Whether the `/` segments lead to a position whose ancestors are `path`: they
 * name every section on the way, leaving out only `-LST` containers and the
 * scope's own id. No segments: any position. */
bool placePathMatches(const std::vector<std::string>& path, std::size_t pathLen,
                      const std::vector<std::string>& segments) {
  if (segments.empty())
    return true;
  auto from = [&](std::size_t start) {
    std::size_t j = 0;
    for (std::size_t i = start < pathLen ? start : pathLen; i < pathLen; i++) {
      const std::string& p = path[i];
      if (j < segments.size() && p == segments[j]) {
        j++;
      } else if (!endsWith(p, "-LST")) {
        return false;
      }
    }
    return j == segments.size();
  };
  return from(0) || (pathLen > 0 && from(1));
}

/* Whether `path` ends with exactly the ids of `tail`, as the static
 * validator's `SAME-AS` reads a holder. */
bool placeEndsWith(const std::vector<std::string>& path,
                   const std::vector<std::string>& tail) {
  if (path.size() < tail.size())
    return false;
  const std::size_t off = path.size() - tail.size();
  for (std::size_t i = 0; i < tail.size(); i++) {
    if (path[off + i] != tail[i])
      return false;
  }
  return true;
}

/* The scope of the whole document root `rootType`, unset when the model has no
 * such root or class. */
std::optional<PlaceScope> rootScope(const SpecReflection& refl,
                                    const std::string& rootType) {
  for (const SpecRoot& root : refl.roots()) {
    if (root.type != rootType)
      continue;
    const SpecClass* cls = refl.classNamed(rootType);
    if (cls == nullptr)
      return std::nullopt;
    return PlaceScope{SpecReflection::rootSegment(root), cls, false};
  }
  return std::nullopt;
}

std::optional<SpecPlaceResolution>
placeWithSlot(const SpecPlace& place, const PlacePosition& pos,
              std::optional<SpecPlaceError>* err) {
  const PlaceNode& n = pos.node;
  auto result = [&](const char* kind, const std::string& path,
                    const FormFieldSpec* ff) {
    SpecPlaceResolution r;
    r.place = place;
    r.kind = kind;
    r.path = path;
    r.className = n.className;
    r.sectionIds = pos.ids;
    if (ff != nullptr)
      r.formField = *ff;
    return r;
  };
  const std::string& slot = place.slot;
  if (slot.empty()) {
    const char* kind = kSpecPlaceKindSection;
    if (n.shape == Shape::List)
      kind = kSpecPlaceKindList;
    if (n.shape == Shape::Form)
      kind = kSpecPlaceKindForm;
    if (n.shape == Shape::Content)
      kind = kSpecPlaceKindContent;
    return result(kind, n.path, nullptr);
  }
  if (slot == "@headline")
    return result(kSpecPlaceKindHeadline, n.path, nullptr);
  if (slot == "@content") {
    if (n.contentPath.empty()) {
      err->emplace(kSpecPlaceProblemNoContent, place.text,
                   "names @content of " + place.sectionId +
                       ", which holds no content value");
      return std::nullopt;
    }
    return result(kSpecPlaceKindContent, n.contentPath, nullptr);
  }
  if (slot == kSectionIdSlot) {
    if (!n.isListElement) {
      err->emplace(kSpecPlaceProblemNotListElement, place.text,
                   "names @sectionId of " + place.sectionId +
                       ", which is no list element");
      return std::nullopt;
    }
    return result(kSpecPlaceKindSectionId, n.path, nullptr);
  }
  if (slot[0] == '@') {
    err->emplace(kSpecPlaceProblemReservedSlot, place.text,
                 "names the slot " + slot +
                     " — \"@\" is reserved for @headline, @content and "
                     "@sectionId");
    return std::nullopt;
  }
  if (n.formFields != nullptr && !n.formPath.empty()) {
    for (const FormFieldSpec& ff : *n.formFields) {
      if (ff.name == slot)
        return result(kSpecPlaceKindFormField, n.formPath, &ff);
    }
  }
  err->emplace(kSpecPlaceProblemNoSuchField, place.text,
               "names " + place.sectionId + "." + slot +
                   ", which is no form field");
  return std::nullopt;
}

std::optional<SpecPlaceResolution>
resolvePlace(const SpecPlace& place, const SpecReflection& refl,
             const std::string& anchor, std::optional<SpecPlaceError>* err) {
  const std::optional<PlaceScope> scope =
      placeScopeOf(refl, anchor, place.scoped, place.text, err);
  if (!scope)
    return std::nullopt;
  std::map<std::string, PlacePosition> byPath;
  for (PlacePosition& pos : placePositions(refl, *scope)) {
    if (pos.node.id == place.sectionId &&
        placePathMatches(pos.ids, pos.ids.size() - 1, place.prefix)) {
      std::string key = pos.node.path;
      byPath.insert_or_assign(std::move(key), std::move(pos));
    }
  }
  if (byPath.empty()) {
    err->emplace(kSpecPlaceProblemUnresolved, place.text,
                 "resolves to no section beneath " + scope->path);
    return std::nullopt;
  }
  if (byPath.size() > 1) {
    std::string paths;
    for (const auto& [p, unused] : byPath) {
      (void)unused;
      if (!paths.empty())
        paths += ", ";
      paths += p;
    }
    err->emplace(kSpecPlaceProblemAmbiguous, place.text,
                 "is ambiguous: " + place.sectionId + " is reached at " +
                     paths + " — write it as a `/` path");
    return std::nullopt;
  }
  return placeWithSlot(place, byPath.begin()->second, err);
}

std::optional<SpecPlaceResolution>
resolveFilter(const SpecPlaceFilter& filter, const SpecReflection& refl,
              const std::string& anchor, std::optional<SpecPlaceError>* err) {
  std::optional<SpecPlaceResolution> r =
      resolvePlace(filter.place(), refl, anchor, err);
  if (!r) {
    if ((*err)->isPlaceProblem()) {
      const SpecPlaceError e = **err;
      err->emplace(e.problem(), filter.text, e.message());
    }
    return std::nullopt;
  }
  if (!filter.field.empty()) {
    bool found = false;
    if (r->kind == kSpecPlaceKindSection) {
      if (const SpecClass* cls = refl.classNamed(r->className)) {
        for (const SpecField& f : cls->fields) {
          if (f.kind != kSpecFieldKindForm)
            continue;
          for (const FormFieldSpec& ff : f.formFields) {
            if (ff.name == filter.field)
              found = true;
          }
        }
      }
    }
    if (!found) {
      err->emplace(kSpecPlaceProblemNoSuchField, filter.text,
                   "names " + filter.sectionId + "." + filter.field +
                       ", which no form of " + filter.sectionId + " holds");
      return std::nullopt;
    }
  }
  return r;
}

} // namespace

/* ---- SpecPlaceError ------------------------------------------------------ */

SpecPlaceError::SpecPlaceError(std::string problem, std::string text,
                               std::string message)
    : problem_(std::move(problem)), text_(std::move(text)),
      message_(std::move(message)) {
  what_ = problem_.empty() ? message_
                           : "SpecPlaceException(" + problem_ + "): \"" +
                                 text_ + "\" " + message_;
}

/* ---- SpecPlace ----------------------------------------------------------- */

std::optional<SpecPlace> SpecPlace::tryParse(const std::string& text) {
  const bool scoped = text.rfind("./", 0) == 0;
  const std::string body = scoped ? text.substr(2) : text;
  if (body.empty())
    return std::nullopt;
  std::vector<std::string> segments = splitOn(body, '/');
  const std::string last = segments.back();
  segments.pop_back();
  std::string id = last;
  std::string slot;
  bool hasSlot = false;
  const std::size_t dot = last.find('.');
  if (dot != std::string::npos) {
    id = last.substr(0, dot);
    slot = last.substr(dot + 1);
    hasSlot = true;
  }
  if (!isPlaceSegment(id))
    return std::nullopt;
  for (const std::string& s : segments) {
    if (!isPlaceSegment(s))
      return std::nullopt;
  }
  if (hasSlot && !isPlaceSlot(slot))
    return std::nullopt;
  SpecPlace p;
  p.text = text;
  p.scoped = scoped;
  p.prefix = std::move(segments);
  p.sectionId = id;
  p.slot = slot;
  return p;
}

SpecPlace SpecPlace::parse(const std::string& text) {
  std::optional<SpecPlace> p = tryParse(text);
  if (!p) {
    throw SpecPlaceError(
        kSpecPlaceProblemMalformed, text,
        "is not a place (`<SECTIONID>[.<field>|.@headline|.@content|"
        ".@sectionId]`, optionally `./`-scoped or a `/` path)");
  }
  return *p;
}

std::string SpecPlace::toJson() const {
  std::string out = std::string("{\"scoped\":") + (scoped ? "true" : "false") +
                    ",\"prefix\":" + jsonStrList(prefix) +
                    ",\"sectionId\":" + jsonEncodeStr(sectionId);
  if (!slot.empty())
    out += ",\"slot\":" + jsonEncodeStr(slot);
  return out + "}";
}

std::optional<SpecPlaceResolution>
SpecPlace::tryResolve(const SpecReflection& refl, const std::string& anchor,
                      SpecPlaceError* err) const {
  std::optional<SpecPlaceError> e;
  std::optional<SpecPlaceResolution> r = resolvePlace(*this, refl, anchor, &e);
  if (!r && err != nullptr && e)
    *err = *e;
  return r;
}

SpecPlaceResolution SpecPlace::resolve(const SpecReflection& refl,
                                       const std::string& anchor) const {
  std::optional<SpecPlaceError> e;
  std::optional<SpecPlaceResolution> r = resolvePlace(*this, refl, anchor, &e);
  if (!r)
    throw *e;
  return std::move(*r);
}

std::string SpecPlaceResolution::toJson() const {
  std::string out =
      "{\"kind\":" + jsonEncodeStr(kind) + ",\"path\":" + jsonEncodeStr(path);
  if (formField)
    out += ",\"field\":" + jsonEncodeStr(formField->name);
  return out + "}";
}

/* ---- SpecPlaceFilter ----------------------------------------------------- */

std::optional<SpecPlaceFilter>
SpecPlaceFilter::tryParse(const std::string& text) {
  const bool scoped = text.rfind("./", 0) == 0;
  const std::string body = scoped ? text.substr(2) : text;
  const std::size_t dot = body.find('.');
  const std::string id = dot == std::string::npos ? body : body.substr(0, dot);
  if (!isPlaceSegment(id))
    return std::nullopt;
  SpecPlaceFilter f;
  f.text = text;
  f.scoped = scoped;
  f.sectionId = id;
  if (dot == std::string::npos)
    return f;
  const std::size_t eq = body.find('=', dot);
  if (eq == std::string::npos)
    return std::nullopt;
  const std::string name = body.substr(dot + 1, eq - dot - 1);
  if (!isPlaceField(name))
    return std::nullopt;
  std::vector<std::string> values = splitOn(body.substr(eq + 1), '|');
  for (const std::string& v : values) {
    if (v.empty())
      return std::nullopt;
  }
  f.field = name;
  f.values = std::move(values);
  return f;
}

std::optional<SpecPlaceFilter>
SpecPlaceFilter::tryParseCount(const std::string& text) {
  if (text.rfind("../", 0) != 0)
    return tryParse(text);
  std::optional<SpecPlaceFilter> f = tryParse(text.substr(3));
  if (!f || f->scoped)
    return std::nullopt;
  f->text = text;
  f->parent = true;
  return f;
}

std::optional<std::string>
SpecPlaceFilter::within(const std::string& owner) const {
  if (scoped)
    return owner;
  if (!parent)
    return std::nullopt;
  const std::size_t slash = owner.rfind('/');
  return slash == std::string::npos ? std::string() : owner.substr(0, slash);
}

SpecPlaceFilter SpecPlaceFilter::parse(const std::string& text) {
  std::optional<SpecPlaceFilter> f = tryParse(text);
  if (!f) {
    throw SpecPlaceError(kSpecPlaceProblemMalformed, text,
                         "is not a filter (`<SECTIONID>[.<field>=<value>[|"
                         "<value>…]]`, optionally `./`-scoped)");
  }
  return *f;
}

bool SpecPlaceFilter::matches(const std::vector<std::string>& stored) const {
  if (field.empty())
    return true;
  for (const std::string& v : stored) {
    const std::string t = trimmed(v);
    for (const std::string& want : values) {
      if (t == want)
        return true;
    }
  }
  return false;
}

SpecPlace SpecPlaceFilter::place() const {
  SpecPlace p;
  p.text = scoped ? "./" + sectionId : sectionId;
  p.scoped = scoped;
  p.sectionId = sectionId;
  return p;
}

std::optional<SpecPlaceResolution>
SpecPlaceFilter::tryResolve(const SpecReflection& refl,
                            const std::string& anchor,
                            SpecPlaceError* err) const {
  std::optional<SpecPlaceError> e;
  std::optional<SpecPlaceResolution> r = resolveFilter(*this, refl, anchor, &e);
  if (!r && err != nullptr && e)
    *err = *e;
  return r;
}

SpecPlaceResolution SpecPlaceFilter::resolve(const SpecReflection& refl,
                                             const std::string& anchor) const {
  std::optional<SpecPlaceError> e;
  std::optional<SpecPlaceResolution> r = resolveFilter(*this, refl, anchor, &e);
  if (!r)
    throw *e;
  return std::move(*r);
}

std::string SpecPlaceFilter::toJson() const {
  std::string out = std::string("{\"scoped\":") + (scoped ? "true" : "false") +
                    ",\"sectionId\":" + jsonEncodeStr(sectionId);
  if (!field.empty()) {
    out += ",\"field\":" + jsonEncodeStr(field) +
           ",\"values\":" + jsonStrList(values);
  }
  return out + "}";
}

/* ---- @SameAs bindings and section positions ----------------------------- */

std::string SpecSameAsBinding::toJson() const {
  std::string out = "{\"root\":" + jsonEncodeStr(root) +
                    ",\"className\":" + jsonEncodeStr(className) +
                    ",\"copy\":" + jsonEncodeStr(copyPath);
  if (!holderPath.empty())
    out += ",\"holder\":" + jsonEncodeStr(holderPath);
  if (!problem.empty())
    out += ",\"problem\":" + jsonEncodeStr(problem);
  return out + "}";
}

std::vector<SpecSameAsBinding> specSameAsBindings(const SpecReflection& refl,
                                                  const std::string& rootType) {
  std::vector<SpecSameAsBinding> out;
  const std::optional<PlaceScope> scope = rootScope(refl, rootType);
  if (!scope)
    return out;
  std::vector<PlacePosition> sections;
  for (PlacePosition& p : placePositions(refl, *scope)) {
    if (p.node.shape == Shape::Section && p.node.ownNode) {
      sections.push_back(std::move(p));
    }
  }
  for (const PlacePosition& copy : sections) {
    if (copy.member == nullptr)
      continue;
    const std::optional<SpecSameAs> sameAs = copy.member->sameAs();
    if (!sameAs)
      continue;
    const std::string& type = copy.node.className;
    std::optional<std::vector<std::string>> holderTail;
    if (sameAs->holder)
      holderTail = splitOn(*sameAs->holder, '/');
    std::vector<const PlacePosition*> holders;
    for (const PlacePosition& p : sections) {
      if (p.node.className != type)
        continue;
      if (p.member != nullptr &&
          specHasAnnotation(p.member->annotations, "SameAs")) {
        continue;
      }
      if (holderTail && !placeEndsWith(p.ids, *holderTail))
        continue;
      holders.push_back(&p);
    }
    SpecSameAsBinding b;
    b.root = rootType;
    b.className = type;
    b.copyPath = copy.node.path;
    b.copySectionIds = copy.ids;
    if (holders.empty()) {
      b.problem = kSpecPlaceProblemUnresolved;
    } else if (holders.size() == 1) {
      b.holderPath = holders[0]->node.path;
      b.holderSectionIds = holders[0]->ids;
    } else {
      b.problem = kSpecPlaceProblemAmbiguous;
    }
    out.push_back(std::move(b));
  }
  return out;
}

std::vector<SpecSectionPosition>
specSectionPositions(const SpecReflection& refl, const std::string& rootType) {
  std::vector<SpecSectionPosition> out;
  const std::optional<PlaceScope> scope = rootScope(refl, rootType);
  if (!scope)
    return out;
  for (PlacePosition& p : placePositions(refl, *scope)) {
    SpecSectionPosition s;
    s.path = std::move(p.node.path);
    s.className = std::move(p.node.className);
    s.sectionIds = std::move(p.ids);
    s.isMember = !p.node.ownNode;
    s.member = p.member;
    out.push_back(std::move(s));
  }
  return out;
}

const SpecClass* specPlaceClassOf(const SpecReflection& refl,
                                  const SpecField& f) {
  std::string type;
  for (char c : f.type) {
    if (c != '?')
      type.push_back(c);
  }
  return refl.classNamed(type);
}

} // namespace som
