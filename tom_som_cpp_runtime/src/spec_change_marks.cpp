/* spec_change_marks — see include/spec_change_marks.hpp. */
#include "spec_change_marks.hpp"

#include <algorithm>
#include <regex>

#include "spec_change_items.hpp"
#include "spec_embedded.hpp"
#include "spec_reflection.hpp"
#include "spec_value_markdown.hpp"

namespace som {

namespace {

std::string jsOpt(const std::optional<std::string>& v) {
  return v ? jsonEncodeStr(*v) : std::string("null");
}

bool isUnder(const std::string& path, const std::string& prefix) {
  return path == prefix || path.compare(0, prefix.size() + 1, prefix + "/") == 0;
}

/* The list an item path `<list>-<n>` belongs to, or nullopt. */
std::optional<std::string> listOf(const std::string& itemPath) {
  static const std::regex itemPathRe("^(.*)-([0-9]+)$");
  std::smatch m;
  if (!std::regex_match(itemPath, m, itemPathRe))
    return std::nullopt;
  return m[1].str();
}

std::vector<std::string> sorted(std::vector<std::string> v) {
  std::sort(v.begin(), v.end());
  v.erase(std::unique(v.begin(), v.end()), v.end());
  return v;
}

std::size_t slashes(const std::string& s) {
  return static_cast<std::size_t>(std::count(s.begin(), s.end(), '/'));
}

/* A copy of `doc`'s stores (unbound). */
SpecDocument copyOf(const SpecDocument& doc) {
  SpecDocument out;
  out.loadJson(doc.toJson());
  return out;
}

/* `path` after `renamed` (old item path → new item path): the longest old
 * item path it equals or lies beneath is replaced. */
std::string
renamedPath(const std::vector<std::pair<std::string, std::string>>& renamed,
            const std::string& path) {
  const std::pair<std::string, std::string>* best = nullptr;
  for (const auto& kv : renamed) {
    if (isUnder(path, kv.first) &&
        (best == nullptr || kv.first.size() > best->first.size()))
      best = &kv;
  }
  return best == nullptr ? path : best->second + path.substr(best->first.size());
}

/* Sets `key` to `value` in the ordered pairs `m` (replacing in place). */
void put(std::vector<std::pair<std::string, std::string>>& m,
         const std::string& key, const std::string& value) {
  for (auto& kv : m) {
    if (kv.first == key) {
      kv.second = value;
      return;
    }
  }
  m.emplace_back(key, value);
}

/* A value of an embedded data model as Dart's string interpolation writes it. */
std::string interp(const JsonRef& v) { return embeddedKeyString(v); }

std::optional<JsonRef> objField(const JsonRef& o, const std::string& key) {
  if (o == nullptr || o->type != JsonType::Object)
    return std::nullopt;
  for (const auto& kv : o->object) {
    if (kv.first == key)
      return JsonRef(kv.second);
  }
  return std::nullopt;
}

JsonPtr mutableCopy(const JsonRef& v) {
  return v == nullptr ? std::make_shared<Json>(JsonType::Null)
                      : std::make_shared<Json>(*v);
}

} // namespace

/* ---- small forms ----------------------------------------------------------- */

std::string SpecChangeContext::toJson() const {
  std::string items = "[";
  for (std::size_t i = 0; i < changeItems.size(); i++)
    items += (i == 0 ? "" : ",") + jsonEncodeStr(changeItems[i]);
  return "{\"changeItems\":" + items + "],\"author\":" + jsOpt(author) +
         ",\"at\":" + jsOpt(at) + "}";
}

const char* specChangeModeName(SpecChangeMode mode) {
  return mode == SpecChangeMode::Marked ? "marked" : "plain";
}

const char* specChangeRefusalCodeName(SpecChangeRefusalCode code) {
  switch (code) {
  case SpecChangeRefusalCode::ReleasedFolder:
    return "releasedFolder";
  case SpecChangeRefusalCode::NoActiveChangeItems:
    return "noActiveChangeItems";
  case SpecChangeRefusalCode::ChangeItemInvalid:
    return "changeItemInvalid";
  case SpecChangeRefusalCode::ReviewMarkInTheWay:
    return "reviewMarkInTheWay";
  }
  return "";
}

std::string SpecChangeRefusal::toJson() const {
  return std::string("{\"code\":\"") + specChangeRefusalCodeName(code) +
         "\",\"path\":" + jsOpt(path) + ",\"field\":" + jsOpt(field) +
         ",\"message\":" + jsonEncodeStr(what()) + "}";
}

/* ---- the mode and the release --------------------------------------------- */

SpecChangeMode specChangeMode(const SpecRelease* release, bool allowReleased) {
  if (release == nullptr)
    return SpecChangeMode::Plain;
  const std::optional<std::string>& status = release->release.status;
  if (status && (*status == "released" || *status == "withdrawn")) {
    if (allowReleased)
      return SpecChangeMode::Plain;
    throw SpecChangeRefusal(
        SpecChangeRefusalCode::ReleasedFolder,
        "the release " + release->label() + " is " + *status +
            ": its documents are not written (pass allowReleased to write "
            "them anyway)");
  }
  if (status && *status == "inWork" &&
      release->release.kind != std::optional<std::string>("initial") &&
      !release->changeItems.empty())
    return SpecChangeMode::Marked;
  return SpecChangeMode::Plain;
}

std::optional<SpecRelease> specReleaseOfPrm(const SpecModel& model,
                                            const SpecDocument& prm) {
  SpecDocument copy = copyOf(prm);
  SpecDocumentSet set(model, {{"prm.tomspecs.yaml", std::move(copy)}});
  return SpecRelease::read(set);
}

std::string specChangeSectionOf(const std::string& valuePath) {
  const std::size_t slash = valuePath.rfind('/');
  if (slash != std::string::npos && slash > 0 &&
      valuePath.substr(slash + 1) == "content")
    return valuePath.substr(0, slash);
  return valuePath;
}

SpecDocument specReleaseView(const SpecDocument& document,
                             const SpecModel* model,
                             const SpecSchemaResolver* schemas) {
  SpecDocument view = copyOf(document);
  for (const std::string& p : view.contentPaths()) {
    const std::string v = view.content(p);
    if (!hasReleaseChangeMarks(v))
      continue;
    std::string t = acceptReleaseChangesText(v);
    if (model != nullptr) {
      if (std::optional<std::string> c =
              embeddedCanonicalText(*model, p, t, schemas))
        t = *c;
    }
    view.setContent(p, t);
  }
  for (const std::string& p : view.formPaths()) {
    for (const std::string& f : view.formFieldNames(p)) {
      const std::string v = view.formField(p, f);
      if (hasReleaseChangeMarks(v))
        view.setFormField(p, f, acceptReleaseChangesText(v));
    }
  }
  for (const std::string& p : view.headlinePaths()) {
    const std::string v = view.headline(p);
    if (hasReleaseChangeMarks(v))
      view.setHeadline(p, acceptReleaseChangesText(v));
  }
  return view;
}

SpecReleaseViews specReleaseViews(const SpecDocumentSet& set) {
  std::vector<std::pair<std::string, SpecDocument>> befores;
  std::vector<SpecNamedDocument> copies;
  for (const std::string& n : set.names()) {
    befores.emplace_back(n, specReleaseView(*set.get(n), &set.model(), nullptr));
  }
  for (const auto& e : befores)
    copies.emplace_back(e.first, copyOf(e.second));
  return SpecReleaseViews{std::move(befores),
                          SpecDocumentSet(set.model(), std::move(copies))};
}

/* ---- the writer ------------------------------------------------------------ */

SpecChangeWriter::SpecChangeWriter(SpecDocument& document,
                                   SpecChangeContext context,
                                   const SpecModel* model,
                                   const SpecSchemaResolver* schemas,
                                   Clock clock)
    : document_(&document), context_(std::move(context)), model_(model),
      schemas_(schemas) {
  changedAt_ = context_.at ? normalizeReviewTime(*context_.at)
               : clock     ? clock()
                           : systemReviewTime();
  if (context_.changeItems.empty())
    throw SpecChangeRefusal(
        SpecChangeRefusalCode::NoActiveChangeItems,
        "the release marks its changes, and the write names no change item");
  if (std::optional<std::string> problem = changesProblem(context_.changeItems))
    throw SpecChangeRefusal(
        SpecChangeRefusalCode::ChangeItemInvalid,
        "the change items of the write are not a list of change items: " +
            *problem);
  if (context_.author && !isReviewMemberId(*context_.author))
    throw std::invalid_argument("is not a member id");
}

std::optional<SpecChangeWriter> SpecChangeWriter::forRelease(
    SpecDocument& document, const SpecRelease* release,
    const std::optional<SpecChangeContext>& context, bool allowReleased,
    const SpecModel* model, const SpecSchemaResolver* schemas) {
  if (specChangeMode(release, allowReleased) == SpecChangeMode::Plain)
    return std::nullopt;
  if (!context)
    throw SpecChangeRefusal(SpecChangeRefusalCode::NoActiveChangeItems,
                            "the release " + release->label() +
                                " is in work and marks its changes; name the "
                                "change items the write serves");
  return SpecChangeWriter(document, *context, model, schemas);
}

void SpecChangeWriter::recordChange(const std::string& sectionPath) {
  std::vector<std::string> ids =
      document_->changes(sectionPath).value_or(std::vector<std::string>());
  bool grew = false;
  for (const std::string& item : context_.changeItems) {
    if (std::find(ids.begin(), ids.end(), item) == ids.end()) {
      ids.push_back(item);
      grew = true;
    }
  }
  if (grew)
    document_->setChanges(sectionPath, ids);
}

bool SpecChangeWriter::isNew(const std::string& path) const {
  for (const std::string& a : added_) {
    if (isUnder(path, a))
      return true;
  }
  return false;
}

bool SpecChangeWriter::isEmbedded(const std::string& path,
                                  const std::optional<std::string>& field) const {
  return !field && model_ != nullptr &&
         specEmbeddedContentAt(*model_, path).has_value();
}

bool SpecChangeWriter::isMarkdown(const std::string& path,
                                  const std::optional<std::string>& field) const {
  return model_ != nullptr &&
         specValueIsMarkdown(SpecReflection(*model_), path, field);
}

std::string SpecChangeWriter::get(const std::string& path,
                                  const std::optional<std::string>& field) const {
  if (field && *field == kSpecHeadlineField)
    return document_->headline(path);
  return field ? document_->formField(path, *field) : document_->content(path);
}

void SpecChangeWriter::set(const std::string& path,
                           const std::optional<std::string>& field,
                           const std::string& value) {
  if (field && *field == kSpecHeadlineField) {
    document_->setHeadline(path, value);
  } else if (!field) {
    document_->setContent(path, value);
  } else {
    document_->setFormField(path, *field, value);
  }
}

std::string SpecChangeWriter::sectionOf(const std::string& path,
                                        const std::optional<std::string>& field) {
  return field && *field == kSpecHeadlineField ? path
                                               : specChangeSectionOf(path);
}

SpecChangeMarkedText
SpecChangeWriter::mark(const std::string& path,
                       const std::optional<std::string>& field,
                       const std::string& current, const std::string& text) {
  SpecChangeMarkedText r =
      changeMarkText(current, text, context_.changeItems, context_.author,
                     changedAt_, isMarkdown(path, field));
  if (r.refused()) {
    throw SpecChangeRefusal(SpecChangeRefusalCode::ReviewMarkInTheWay,
                            "the change at " + path +
                                (field ? " / " + *field : "") +
                                " touches the proposal " + *r.refusedMark +
                                "; decide it first, or change the text beside "
                                "it",
                            path, field);
  }
  return r;
}

SpecChangeMarkedText
SpecChangeWriter::setValue(const std::string& path,
                           const std::optional<std::string>& field,
                           const std::string& text) {
  const std::string current = get(path, field);
  if (isNew(path)) {
    set(path, field, text);
    return SpecChangeMarkedText{get(path, field), true, current != text,
                                std::nullopt};
  }
  if (isEmbedded(path, field) && !text.empty()) {
    SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
    if (parsed.ok()) {
      setEmbedded(path, parsed.value);
      const std::string now = get(path, field);
      return SpecChangeMarkedText{now, true, now != current, std::nullopt};
    }
  }
  SpecChangeMarkedText r = mark(path, field, current, text);
  if (r.changed) {
    set(path, field, r.text);
    recordChange(sectionOf(path, field));
  }
  return r;
}

SpecChangeMarkedText
SpecChangeWriter::markAgainst(const std::string& path,
                              const std::optional<std::string>& field,
                              const std::string& earlier) {
  const std::string current = get(path, field);
  const std::string clean = releaseCleanText(current);
  const SpecChangeMarkedText r = mark(path, field, earlier, clean);
  // No change: the value is its clean text — the earlier text itself, or, for
  // a Markdown value that only differs from it in form, the text as written.
  const std::string text = r.changed ? r.text : clean;
  if (text != current) {
    set(path, field, text);
    recordChange(sectionOf(path, field));
  }
  return SpecChangeMarkedText{text, r.exact, text != current, std::nullopt};
}

/* ---- embedded members -------------------------------------------------------- */

void SpecChangeWriter::setEmbedded(const std::string& path,
                                   const JsonRef& value) {
  if (model_ == nullptr)
    throw std::logic_error("the change writer needs the model for " + path);
  const std::optional<SpecEmbeddedContent> def =
      specEmbeddedContentAt(*model_, path);
  const std::string current = document_->content(path);
  if (isNew(path) || !def) {
    document_->setEmbedded(path, value, *model_, schemas_);
    return;
  }
  JsonRef old;
  bool hasOld = false;
  if (!current.empty() && !isEmbeddedRenditionText(current)) {
    SpecEmbeddedParse parsed = parseEmbeddedYaml(current);
    if (parsed.ok()) {
      old = parsed.value;
      hasOld = true;
    }
  }
  SpecSchemaResolver made;
  const SpecSchemaResolver& resolver = schemas_ != nullptr ? *schemas_ : made;
  const SpecSchemaViewRef view = embeddedSchemaView(def, resolver);
  JsonRef merged = hasOld && old != nullptr && old->type != JsonType::Null
                       ? JsonRef(mergeEmbedded(path, old, value, view,
                                               def->itemKey))
                       : value;
  document_->setEmbedded(path, merged, *model_, schemas_);
  if (document_->content(path) != current)
    recordChange(specChangeSectionOf(path));
}

JsonPtr SpecChangeWriter::mergeEmbedded(const std::string& path,
                                        const JsonRef& old, const JsonRef& neu,
                                        const SpecSchemaViewRef& view,
                                        const std::string& itemKey) {
  if (neu != nullptr && neu->type == JsonType::Str) {
    const bool oldString =
        old == nullptr || old->type == JsonType::Null || old->type == JsonType::Str;
    if (view != nullptr && view->isProse() && oldString) {
      const std::string o =
          old != nullptr && old->type == JsonType::Str ? old->str : "";
      auto out = std::make_shared<Json>(JsonType::Str);
      out->str = mark(path, std::nullopt, o, neu->str).text;
      return out;
    }
    return mutableCopy(neu);
  }
  if (neu != nullptr && neu->type == JsonType::Object) {
    if (old == nullptr || old->type != JsonType::Object)
      return mutableCopy(neu);
    auto out = std::make_shared<Json>(JsonType::Object);
    for (const auto& kv : neu->object) {
      const std::optional<JsonRef> o = objField(old, kv.first);
      out->object.emplace_back(
          kv.first, mergeEmbedded(path, o ? *o : nullptr, kv.second,
                                  view == nullptr ? nullptr
                                                  : view->child(kv.first),
                                  ""));
    }
    return out;
  }
  if (neu != nullptr && neu->type == JsonType::Array) {
    if (old == nullptr || old->type != JsonType::Array)
      return mutableCopy(neu);
    const SpecSchemaViewRef items = view == nullptr ? nullptr : view->items();
    auto out = std::make_shared<Json>(JsonType::Array);
    for (std::size_t i = 0; i < neu->array.size(); i++) {
      const JsonPtr& item = neu->array[i];
      JsonRef match;
      const std::optional<JsonRef> key =
          itemKey.empty() ? std::nullopt : objField(item, itemKey);
      if (key) {
        for (const JsonPtr& x : old->array) {
          const std::optional<JsonRef> xk = objField(x, itemKey);
          if (x != nullptr && x->type == JsonType::Object &&
              interp(xk ? *xk : nullptr) == interp(*key)) {
            match = x;
            break;
          }
        }
      } else if (itemKey.empty() && i < old->array.size()) {
        match = old->array[i];
      }
      out->array.push_back(match == nullptr
                               ? mutableCopy(item)
                               : mergeEmbedded(path, match, item, items, ""));
    }
    return out;
  }
  return mutableCopy(neu);
}

/* ---- structure ---------------------------------------------------------------- */

std::string
SpecChangeWriter::addListItem(const std::string& listPath,
                              const std::optional<std::string>& sectionId) {
  const std::string item = sectionId
                               ? document_->addListItemWithSectionId(listPath,
                                                                     *sectionId)
                               : document_->addListItem(listPath);
  added_.push_back(item);
  recordChange(item);
  return item;
}

bool SpecChangeWriter::removeListItem(const std::string& itemPath) {
  const std::optional<std::string> list = listOf(itemPath);
  if (!document_->removeListItem(itemPath))
    return false;
  added_.erase(std::remove_if(added_.begin(), added_.end(),
                              [&](const std::string& a) {
                                return isUnder(a, itemPath);
                              }),
               added_.end());
  if (list && !isNew(*list))
    recordChange(*list);
  return true;
}

SpecListItemMove
SpecChangeWriter::moveListItem(const SpecModel& model,
                               const std::string& itemPath, long long toIndex,
                               const std::optional<std::string>& toList) {
  SpecListItemMove move =
      document_->moveListItem(model, itemPath, toIndex, toList);
  std::vector<std::string> before = added_;
  added_.clear();
  for (const std::string& a : before) {
    const std::string r = renamedPath(move.renamed, a);
    if (std::find(added_.begin(), added_.end(), r) == added_.end())
      added_.push_back(r);
  }
  if (!isNew(move.path))
    recordChange(move.path);
  return move;
}

void SpecChangeWriter::setItemSectionId(const std::string& itemPath,
                                        const std::string& sectionId) {
  const std::string* held = document_->itemSectionIdOpt(itemPath);
  const std::optional<std::string> before =
      held ? std::optional<std::string>(*held) : std::nullopt;
  document_->setItemSectionId(itemPath, sectionId);
  if (before != std::optional<std::string>(sectionId) && !isNew(itemPath))
    recordChange(itemPath);
}

void SpecChangeWriter::clearSection(const std::string& path) {
  const DocumentJson before = document_->toJson();
  const std::vector<std::string> was = added_;
  try {
    doClearSection(path);
  } catch (const SpecChangeRefusal&) {
    std::shared_ptr<SpecEmbeddedBinding> binding = document_->embeddedBinding();
    document_->setEmbeddedBinding(nullptr);
    document_->loadJson(before);
    document_->setEmbeddedBinding(binding);
    added_ = was;
    throw;
  }
}

void SpecChangeWriter::doClearSection(const std::string& path) {
  SpecDocument& d = *document_;
  std::vector<std::string> lists;
  for (const std::string& l : d.listPaths()) {
    if (isUnder(l, path))
      lists.push_back(l);
  }
  std::stable_sort(lists.begin(), lists.end(),
                   [](const std::string& a, const std::string& b) {
                     return a.size() < b.size();
                   });
  for (const std::string& list : lists) {
    for (const std::string& item : d.listItems(list))
      removeListItem(item);
  }
  for (const std::string& p : sorted(d.contentPaths())) {
    if (isUnder(p, path))
      setValue(p, std::nullopt, "");
  }
  for (const std::string& p : sorted(d.formPaths())) {
    if (!isUnder(p, path))
      continue;
    for (const std::string& f : sorted(d.formFieldNames(p)))
      setValue(p, f, "");
  }
  for (const std::string& p : sorted(d.headlinePaths())) {
    if (isUnder(p, path))
      setValue(p, std::string(kSpecHeadlineField), "");
  }
  for (const std::string& p : sorted(d.codeSpecPaths())) {
    if (!isUnder(p, path))
      continue;
    d.setCodeSpec(p, "");
    if (!isNew(p))
      recordChange(p);
  }
  for (const std::string& p : sorted(d.unitsPaths())) {
    if (!isUnder(p, path))
      continue;
    d.setUnits(p, "");
    if (!isNew(p))
      recordChange(p);
  }
}

/* ---- whole documents ----------------------------------------------------------- */

namespace {

bool isNewHere(const std::string& p, bool fresh,
               const std::vector<std::string>& addedItems) {
  if (fresh)
    return true;
  for (const std::string& a : addedItems) {
    if (isUnder(p, a))
      return true;
  }
  return false;
}

/* Whether every item an old path lies under survives. */
bool liveOld(const std::string& old, const SpecDocument& view,
             const std::set<std::string>& kept) {
  std::string prefix;
  std::size_t from = 0;
  for (;;) {
    const std::size_t slash = old.find('/', from);
    const std::string s = old.substr(
        from, slash == std::string::npos ? std::string::npos : slash - from);
    prefix = prefix.empty() ? s : prefix + "/" + s;
    if (std::optional<std::string> list = listOf(prefix)) {
      const std::vector<std::string> items = view.listItems(*list);
      if (std::find(items.begin(), items.end(), prefix) != items.end() &&
          kept.count(prefix) == 0)
        return false;
    }
    if (slash == std::string::npos)
      return true;
    from = slash + 1;
  }
}

std::string nz(const std::string* s) { return s == nullptr ? "" : *s; }

} // namespace

void SpecChangeWriter::adoptValue(const std::string& p,
                                  const std::optional<std::string>& field,
                                  const std::string& a, const std::string& v,
                                  const std::string& o, bool newHere,
                                  std::vector<std::string>& changedSections) {
  if (newHere)
    return;
  if (a == v) {
    set(p, field, o);
    return;
  }
  if (!field && isEmbedded(p, field) && !a.empty()) {
    std::optional<SpecEmbeddedParse> oldParsed;
    if (!o.empty())
      oldParsed = parseEmbeddedYaml(o);
    SpecEmbeddedParse newParsed = parseEmbeddedYaml(a);
    const std::optional<SpecEmbeddedContent> def =
        specEmbeddedContentAt(*model_, p);
    if (newParsed.ok() && (!oldParsed || oldParsed->ok())) {
      SpecSchemaResolver made;
      const SpecSchemaResolver& resolver = schemas_ != nullptr ? *schemas_ : made;
      const SpecSchemaViewRef schema = embeddedSchemaView(def, resolver);
      JsonRef merged =
          !oldParsed ? newParsed.value
                     : JsonRef(mergeEmbedded(p, oldParsed->value,
                                             newParsed.value, schema,
                                             def ? def->itemKey : ""));
      set(p, std::nullopt, writeEmbeddedYaml(merged, schema));
      changedSections.push_back(specChangeSectionOf(p));
      return;
    }
  }
  const SpecChangeMarkedText r = mark(p, field, o, a);
  set(p, field, r.text);
  if (r.changed)
    changedSections.push_back(sectionOf(p, field));
}

void SpecChangeWriter::adopt(
    const SpecDocument& after, const SpecDocument& view,
    const std::vector<std::pair<std::string, std::string>>& renamed) {
  const SpecDocument original = copyOf(*document_);
  std::vector<std::pair<std::string, std::string>> inverse;
  for (const auto& kv : renamed)
    put(inverse, kv.second, kv.first);
  std::vector<std::pair<std::string, std::string>> forward = renamed;
  const bool fresh = view.isEmpty();

  std::set<std::string> kept;
  std::vector<std::string> addedItems;
  std::vector<std::string> renamedIds;
  std::vector<std::string> lists = after.listPaths();
  std::sort(lists.begin(), lists.end(),
            [](const std::string& a, const std::string& b) {
              const std::size_t sa = slashes(a), sb = slashes(b);
              if (sa != sb)
                return sa < sb;
              return a < b;
            });
  for (const std::string& list : lists) {
    const std::vector<std::string> oldItems =
        view.listItems(renamedPath(inverse, list));
    std::map<std::string, std::string> byId;
    for (const std::string& o : oldItems) {
      if (const std::string* id = view.itemSectionIdOpt(o))
        byId.emplace(*id, o);
    }
    const std::vector<std::string> items = after.listItems(list);
    std::map<std::string, std::string> match;
    std::set<std::string> claimed;
    for (const std::string& item : items) {
      const std::string* id = after.itemSectionIdOpt(item);
      if (id == nullptr)
        continue;
      auto it = byId.find(*id);
      if (it != byId.end() && claimed.count(it->second) == 0) {
        claimed.insert(it->second);
        match[item] = it->second;
      }
    }
    for (const std::string& item : items) {
      if (match.count(item) != 0)
        continue;
      const std::string o = renamedPath(inverse, item);
      if (std::find(oldItems.begin(), oldItems.end(), o) != oldItems.end() &&
          claimed.count(o) == 0) {
        claimed.insert(o);
        match[item] = o;
      }
    }
    for (const std::string& item : items) {
      auto it = match.find(item);
      if (it == match.end()) {
        addedItems.push_back(item);
        continue;
      }
      const std::string& o = it->second;
      kept.insert(o);
      if (o != renamedPath(inverse, item)) {
        put(inverse, item, o);
        put(forward, o, item);
      }
      const std::string* a = after.itemSectionIdOpt(item);
      const std::string* b = view.itemSectionIdOpt(o);
      if ((a == nullptr) != (b == nullptr) ||
          (a != nullptr && b != nullptr && *a != *b))
        renamedIds.push_back(item);
    }
  }

  std::shared_ptr<SpecEmbeddedBinding> binding = document_->embeddedBinding();
  document_->setEmbeddedBinding(nullptr);
  document_->loadJson(after.toJson());
  std::vector<std::string> changedSections;
  try {
    for (const std::string& p : sorted(after.contentPaths())) {
      const std::string old = renamedPath(inverse, p);
      adoptValue(p, std::nullopt, nz(after.contentOpt(p)),
                 nz(view.contentOpt(old)), nz(original.contentOpt(old)),
                 isNewHere(p, fresh, addedItems), changedSections);
    }
    for (const std::string& p : sorted(after.formPaths())) {
      const std::string old = renamedPath(inverse, p);
      for (const std::string& f : sorted(after.formFieldNames(p))) {
        adoptValue(p, f, nz(after.formFieldOpt(p, f)),
                   nz(view.formFieldOpt(old, f)),
                   nz(original.formFieldOpt(old, f)),
                   isNewHere(p, fresh, addedItems), changedSections);
      }
    }
    for (const std::string& p : sorted(after.headlinePaths())) {
      const std::string old = renamedPath(inverse, p);
      adoptValue(p, std::string(kSpecHeadlineField), nz(after.headlineOpt(p)),
                 nz(view.headlineOpt(old)), nz(original.headlineOpt(old)),
                 isNewHere(p, fresh, addedItems), changedSections);
    }
    for (const std::string& old : sorted(view.contentPaths())) {
      const std::string p = renamedPath(forward, old);
      if (!liveOld(old, view, kept) || after.contentOpt(p) != nullptr)
        continue;
      adoptValue(p, std::nullopt, "", nz(view.contentOpt(old)),
                 nz(original.contentOpt(old)), isNewHere(p, fresh, addedItems),
                 changedSections);
    }
    for (const std::string& old : sorted(view.formPaths())) {
      const std::string p = renamedPath(forward, old);
      if (!liveOld(old, view, kept))
        continue;
      for (const std::string& f : sorted(view.formFieldNames(old))) {
        if (after.formFieldOpt(p, f) != nullptr)
          continue;
        adoptValue(p, f, "", nz(view.formFieldOpt(old, f)),
                   nz(original.formFieldOpt(old, f)),
                   isNewHere(p, fresh, addedItems), changedSections);
      }
    }
    for (const std::string& old : sorted(view.headlinePaths())) {
      const std::string p = renamedPath(forward, old);
      if (!liveOld(old, view, kept) || after.headlineOpt(p) != nullptr)
        continue;
      adoptValue(p, std::string(kSpecHeadlineField), "",
                 nz(view.headlineOpt(old)), nz(original.headlineOpt(old)),
                 isNewHere(p, fresh, addedItems), changedSections);
    }
  } catch (const SpecChangeRefusal&) {
    document_->loadJson(original.toJson());
    document_->setEmbeddedBinding(binding);
    throw;
  }
  document_->setEmbeddedBinding(binding);

  if (fresh) {
    std::set<std::string> roots;
    std::vector<std::string> all = after.contentPaths();
    for (const auto& v : {after.formPaths(), after.listPaths(),
                          after.headlinePaths()})
      all.insert(all.end(), v.begin(), v.end());
    for (const std::string& p : all)
      roots.insert(p.substr(0, p.find('/')));
    for (const std::string& r : roots)
      recordChange(r);
    return;
  }
  for (const std::string& s : changedSections)
    recordChange(s);
  for (const std::string& item : addedItems) {
    const std::optional<std::string> list = listOf(item);
    if (list && isNewHere(*list, fresh, addedItems))
      continue;
    recordChange(item);
  }
  for (const std::string& list : sorted(view.listPaths())) {
    if (!liveOld(list, view, kept))
      continue;
    bool removed = false;
    for (const std::string& i : view.listItems(list))
      removed = removed || kept.count(i) == 0;
    if (removed)
      recordChange(renamedPath(forward, list));
  }
  for (const std::string& item : renamedIds)
    recordChange(item);
  std::vector<std::string> places = after.codeSpecPaths();
  {
    const std::vector<std::string> u = after.unitsPaths();
    places.insert(places.end(), u.begin(), u.end());
  }
  for (const std::string& old : view.codeSpecPaths()) {
    if (liveOld(old, view, kept))
      places.push_back(renamedPath(forward, old));
  }
  for (const std::string& old : view.unitsPaths()) {
    if (liveOld(old, view, kept))
      places.push_back(renamedPath(forward, old));
  }
  for (const std::string& p : sorted(places)) {
    if (isNewHere(p, fresh, addedItems))
      continue;
    const std::string old = renamedPath(inverse, p);
    if (nz(after.codeSpecOpt(p)) != nz(view.codeSpecOpt(old)) ||
        (after.codeSpecOpt(p) == nullptr) != (view.codeSpecOpt(old) == nullptr) ||
        nz(after.unitsOpt(p)) != nz(view.unitsOpt(old)) ||
        (after.unitsOpt(p) == nullptr) != (view.unitsOpt(old) == nullptr))
      recordChange(p);
  }
}

std::vector<SpecRenameChange> renameId(SpecDocumentSet& set,
                                       const std::string& from,
                                       const std::string& to,
                                       const SpecChangeContext* context) {
  if (context == nullptr)
    return renameId(set, from, to);
  SpecReleaseViews views = specReleaseViews(set);
  std::vector<SpecRenameChange> result = renameId(views.views, from, to);
  std::vector<std::string> names;
  for (const SpecRenameChange& x : result) {
    if (std::find(names.begin(), names.end(), x.document) == names.end())
      names.push_back(x.document);
  }
  for (const std::string& name : names) {
    const SpecDocument* before = nullptr;
    for (const auto& b : views.befores) {
      if (b.first == name)
        before = &b.second;
    }
    SpecChangeWriter(*set.getMut(name), *context, &set.model(), nullptr)
        .adopt(*views.views.get(name), *before);
  }
  return result;
}

} // namespace som
