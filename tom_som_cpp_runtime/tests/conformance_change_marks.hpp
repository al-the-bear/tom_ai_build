/* The release-change-marks tier of the conformance corpus (SOM §11.9.3
 * *Release change marks*, SOM §11.9.5, SOM §11.9.6, SOM §11.2 `changes`),
 * included by tests/conformance.cpp: the two case files the Dart reference
 * (`change_mark_case_runner.dart`) builds, replayed as it replays them:
 *
 *  - `release_mark_cases.json` — the notation read: the change-item token
 *    parsed, listed, validated, never decided in a review; log
 *    `golden/release_marks/cpp.log`;
 *  - `change_write_cases.json` — the write path (SpecChangeWriter,
 *    changeMarkText, specChangeMode) and the writers on it; log
 *    `golden/change_write/cpp.log`.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included), and each log against the committed `cpp.log` and byte for byte
 * against `dart.log`. `UPDATE_CHANGE_MARKS=1` rewrites both `cpp.log` files.
 */

namespace cm {

const char* const kSbpFile = "change_marks/change_marks.sbp.tomspecs.yaml";
const char* const kPrmFile = "release/release.prm.tomspecs.yaml";

struct Ctx {
  std::unique_ptr<som::SpecModel> model;
  som::SpecSchemaResolver schemas;
  std::map<std::string, std::unique_ptr<som::SomMetaTree>> trees;

  const som::SomMetaTree& tree(const std::string& rootType) {
    auto& t = trees[rootType];
    if (!t) {
      std::string err;
      t = som::somBuildMetaTree(*model, rootType, &err);
      if (!t)
        throw std::runtime_error("meta tree " + rootType + ": " + err);
    }
    return *t;
  }

  std::string rootOf(const std::string& text) {
    for (const som::SpecRoot& r : model->roots) {
      const std::string key = r.sectionId + " " + r.type + ":";
      for (std::size_t at = text.find(key); at != std::string::npos;
           at = text.find(key, at + 1)) {
        std::size_t s = at;
        while (s > 0 && (text[s - 1] == ' ' || text[s - 1] == '\t'))
          s--;
        if (s == 0 || text[s - 1] == '\n')
          return r.type;
      }
    }
    throw std::runtime_error("no root of the model");
  }

  /* The document of the corpus file `file` with `edits` applied. */
  som::SpecDocument load(const std::string& file, const som::JsonRef& edits) {
    const std::string text = read_corpus(file);
    std::string err;
    std::optional<som::SpecDocument> d =
        som::SpecDocument::fromYaml(text, tree(rootOf(text)), &err);
    if (!d)
      throw std::runtime_error(file + ": " + err);
    som::SpecDocument doc = std::move(*d);
    doc.setEmbeddedBinding(nullptr);
    for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
      som::JsonRef e = som::jsonArrayAt(edits, i);
      const std::string p = som::jsonStrOr(e, "path");
      const std::string op = som::jsonStrOr(e, "op");
      if (op == "content") {
        doc.setContent(p, som::jsonStrOr(e, "value"));
      } else if (op == "formField") {
        doc.setFormField(p, som::jsonStrOr(e, "field"),
                         som::jsonStrOr(e, "value"));
      } else if (op == "headline") {
        doc.setHeadline(p, som::jsonStrOr(e, "value"));
      } else if (op == "changes") {
        doc.setChanges(p, cj::strList(som::jsonGet(e, "value")));
      } else if (op == "embedded") {
        doc.setEmbedded(p, som::jsonGet(e, "value"), *model, &schemas);
      } else if (op == "removeItem") {
        doc.removeListItem(p);
      } else {
        throw std::runtime_error("unknown edit " + op);
      }
    }
    return doc;
  }
};

/* The store entries of `doc`, flattened (`content|<path>`, ...). */
inline std::map<std::string, std::string> stores(const som::SpecDocument& doc) {
  std::map<std::string, std::string> out;
  for (const std::string& p : doc.contentPaths())
    out["content|" + p] = doc.content(p);
  for (const std::string& p : doc.formPaths()) {
    for (const std::string& f : doc.formFieldNames(p))
      out["forms|" + p + "|" + f] = doc.formField(p, f);
  }
  for (const std::string& p : doc.headlinePaths())
    out["headlines|" + p] = doc.headline(p);
  for (const std::string& p : doc.listPaths()) {
    std::string parts;
    bool first = true;
    for (const std::string& i : doc.listItems(p)) {
      const std::string* id = doc.itemSectionIdOpt(i);
      parts += (first ? "" : ",") + (id == nullptr ? i : i + "=" + *id);
      first = false;
    }
    out["lists|" + p] = parts;
  }
  for (const std::string& p : doc.codeSpecPaths())
    out["codeSpecs|" + p] = doc.codeSpec(p);
  for (const std::string& p : doc.unitsPaths())
    out["units|" + p] = doc.units(p);
  for (const std::string& p : doc.changesPaths())
    out["changes|" + p] =
        som::joinChanges(doc.changes(p).value_or(std::vector<std::string>()));
  return out;
}

/* The entries `after` changed against `before`, `[key, before, after]`. */
inline std::string diff(const std::map<std::string, std::string>& before,
                        const som::SpecDocument& after) {
  const std::map<std::string, std::string> now = stores(after);
  std::set<std::string> keys;
  for (const auto& kv : before)
    keys.insert(kv.first);
  for (const auto& kv : now)
    keys.insert(kv.first);
  std::vector<std::string> rows;
  for (const std::string& k : keys) {
    auto b = before.find(k);
    auto a = now.find(k);
    const bool hb = b != before.end(), ha = a != now.end();
    if (hb == ha && (!hb || b->second == a->second))
      continue;
    rows.push_back(cj::arr({cj::str(k), hb ? cj::str(b->second) : "null",
                            ha ? cj::str(a->second) : "null"}));
  }
  return cj::arr(rows);
}

/* The outcome of an operation that threw `e`. */
inline cj::Obj refusal(const std::exception& e) {
  if (auto* r = dynamic_cast<const som::SpecChangeRefusal*>(&e))
    return {{"refused", r->toJson()}};
  if (auto* r = dynamic_cast<const som::SpecReviewAnnotationError*>(&e))
    return {{"error", cj::str(r->message())}};
  if (auto* r = dynamic_cast<const som::SpecEmbeddedException*>(&e))
    return {{"error", cj::str(r->code + ": " + r->what())}};
  return {{"error", cj::str(e.what())}};
}

inline som::SpecChangeContext context(const som::JsonRef& co) {
  som::SpecChangeContext c;
  c.changeItems = cj::strList(som::jsonGet(co, "changeItems"));
  c.author = cj::optStrAt(co, "author");
  c.at = cj::optStrAt(co, "at");
  return c;
}

inline long long intOf(const som::JsonRef& v) { return *som::jsonAsI64(v); }

inline som::SomValue valueOf(const som::JsonRef& v) {
  if (cj::isNull(v))
    return som::SomValue::null();
  switch (v->type) {
  case som::JsonType::Int:
    return som::SomValue::ofInt(v->integer);
  case som::JsonType::Float:
    return som::SomValue::ofDouble(v->real);
  case som::JsonType::Bool:
    return som::SomValue::ofBool(v->boolean);
  case som::JsonType::Str:
    return som::SomValue::ofString(v->str);
  default:
    return som::SomValue::ofString(cj::text(v));
  }
}

inline std::string marksJson(const som::SpecReviewAnnotations& api) {
  std::vector<std::string> marks;
  for (const som::SpecMarkEntry& m : api.listMarks())
    marks.push_back(m.toJson(true));
  return cj::arr(marks);
}

/* The outcome of case `c` of `release_mark_cases.json`. */
inline std::string runReleaseMarkCase(const som::JsonRef& c, Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "text") {
    const std::string v = som::jsonStrOr(c, "value");
    const std::string op = som::jsonStrOr(c, "op");
    std::string text;
    if (op == "acceptAll")
      text = som::decideAllMarksText(v, true);
    else if (op == "rejectAll")
      text = som::decideAllMarksText(v, false);
    else if (op == "applyAccept")
      text = som::applyInlineMarksText(v, true);
    else if (op == "applyReject")
      text = som::applyInlineMarksText(v, false);
    else if (op == "applyAcceptSkip")
      text = som::applyInlineMarksText(v, true, true);
    else if (op == "strip")
      text = som::stripAnnotationsText(v);
    else if (op == "acceptRelease")
      text = som::acceptReleaseChangesText(v);
    else if (op == "rejectRelease")
      text = som::rejectReleaseChangesText(v);
    else if (op == "releaseClean")
      text = som::releaseCleanText(v);
    else if (op == "removeBlocks")
      text = som::removeAnnotationBlocksText(v);
    else
      throw std::runtime_error("unknown op " + op);
    return cj::obj(
        {{"text", cj::str(text)},
         {"hasReleaseChanges", cj::boolean(som::hasReleaseChangeMarks(v))}});
  }
  if (kind == "list") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    som::SpecReviewAnnotations api(d, std::string("SBP"));
    std::vector<std::string> annotations;
    for (const som::SpecReviewAnnotation& a : api.list()) {
      if (a.kind == som::SpecReviewAnnotationKind::Mark)
        annotations.push_back(a.toJson(true));
    }
    return cj::obj({{"marks", marksJson(api)},
                    {"annotations", cj::arr(annotations)},
                    {"counts", api.counts().toJson()}});
  }
  if (kind == "roundTrip") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const som::SomMetaTree& tree = ctx.tree("D00SolutionBlueprint");
    std::string err;
    std::optional<std::string> yaml = som::encodeYaml(d, tree, "", &err);
    if (!yaml)
      throw std::runtime_error("encode: " + err);
    const std::string markdown =
        d.toMarkdown(*ctx.model, "D00SolutionBlueprint");
    som::SpecDocument back =
        som::SpecDocument::fromMarkdown(markdown, *ctx.model).document;
    std::optional<std::string> again = som::encodeYaml(back, tree, "", &err);
    if (!again)
      throw std::runtime_error("encode: " + err);
    return cj::obj({{"yaml", cj::str(*yaml)},
                    {"markdown", cj::str(markdown)},
                    {"again", cj::boolean(*again == *yaml)}});
  }
  if (kind == "validate") {
    static const std::set<std::string> codes = {
        "annotationMalformed", "changeTokenWithoutMark", "changeTokenMalformed",
        "changeItemInvalid",   "changesMalformed",       "embeddedSchema",
        "embeddedParse"};
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    d.setEmbeddedBinding(
        std::make_shared<som::SpecEmbeddedBinding>(*ctx.model));
    std::vector<std::string> errors;
    for (const som::SpecValidationError& e :
         som::validateDocument(*ctx.model, d, &ctx.schemas)) {
      if (codes.count(e.code) != 0)
        errors.push_back(cj::obj({{"path", cj::str(e.path)},
                                  {"code", cj::str(e.code)},
                                  {"message", cj::str(e.message)}}));
    }
    return cj::obj({{"errors", cj::arr(errors)}});
  }
  if (kind == "decide") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    som::JsonRef co = som::jsonGet(c, "context");
    som::SpecReviewAnnotations api(d);
    std::optional<som::SpecChangeWriter> writer;
    if (!cj::isNull(co)) {
      writer.emplace(d, context(co), ctx.model.get(), &ctx.schemas);
      api.setChangeWriter(&*writer);
    }
    cj::Obj outcome;
    try {
      const std::string op = som::jsonStrOr(c, "op");
      som::SpecMarkReport report;
      if (op == "acceptAll") {
        report = api.acceptAllMarks(cj::optStrAt(c, "path"));
      } else if (op == "rejectAll") {
        report = api.rejectAllMarks(cj::optStrAt(c, "path"));
      } else if (op == "removeAll") {
        report = api.removeAllAnnotations();
      } else if (op == "decideMarks") {
        std::map<std::string, som::SpecMarkDecision> decisions;
        som::JsonRef ds = som::jsonGet(c, "decisions");
        for (const auto& kv : ds->object)
          decisions[kv.first] = *som::specMarkDecisionFromName(kv.second->str);
        report = api.decideMarks(decisions, api.revision());
      } else if (op == "applyMark") {
        api.applyMark(som::jsonStrOr(c, "path"), cj::optStrAt(c, "field"),
                      intOf(som::jsonGet(c, "index")),
                      som::jsonBoolOr(c, "accept"));
      } else {
        throw std::logic_error("unknown op " + op);
      }
      outcome = {{"report", report.toJson(true)}};
    } catch (const std::logic_error& e) {
      if (std::string(e.what()).rfind("unknown op ", 0) == 0)
        throw;
      outcome = refusal(e);
    } catch (const std::exception& e) {
      outcome = refusal(e);
    }
    outcome.emplace_back("diff", diff(before, d));
    return cj::obj(outcome);
  }
  if (kind == "propose") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    som::SpecReviewAnnotations api(d);
    cj::Obj outcome;
    try {
      outcome = {
          {"result",
           api.setMarked(som::jsonStrOr(c, "path"), cj::optStrAt(c, "field"),
                         som::jsonStrOr(c, "text"), cj::optStrAt(c, "author"),
                         cj::optStrAt(c, "at"))
               .toJson()}};
    } catch (const std::exception& e) {
      outcome = refusal(e);
    }
    outcome.emplace_back("marks", marksJson(api));
    return cj::obj(outcome);
  }
  throw std::runtime_error("unknown case kind " + kind);
}

/* Applies the writer `op` with `w` (null: the document plainly) to `d`. */
inline std::string writerOp(const som::JsonRef& op, som::SpecDocument& d,
                            som::SpecChangeWriter* w, Ctx& ctx) {
  const std::string p = som::jsonStrOr(op, "path");
  const std::string name = som::jsonStrOr(op, "op");
  try {
    if (name == "setContent") {
      if (w == nullptr) {
        d.setContent(p, som::jsonStrOr(op, "text"));
        return cj::obj({{"plain", cj::str(d.content(p))}});
      }
      return cj::obj(
          {{"result", w->setContent(p, som::jsonStrOr(op, "text")).toJson()}});
    }
    if (name == "setFormField") {
      const std::string field = som::jsonStrOr(op, "field");
      if (w == nullptr) {
        d.setFormField(p, field, som::jsonStrOr(op, "text"));
        return cj::obj({{"plain", cj::str(d.formField(p, field))}});
      }
      return cj::obj(
          {{"result",
            w->setFormField(p, field, som::jsonStrOr(op, "text")).toJson()}});
    }
    if (name == "setHeadline") {
      if (w == nullptr) {
        d.setHeadline(p, som::jsonStrOr(op, "text"));
        return cj::obj({{"plain", cj::str(d.headline(p))}});
      }
      return cj::obj(
          {{"result", w->setHeadline(p, som::jsonStrOr(op, "text")).toJson()}});
    }
    if (name == "markAgainst") {
      return cj::obj({{"result", w->markAgainst(p, cj::optStrAt(op, "field"),
                                                som::jsonStrOr(op, "earlier"))
                                     .toJson()}});
    }
    if (name == "addListItem") {
      const std::optional<std::string> id = cj::optStrAt(op, "sectionId");
      std::string item;
      if (w != nullptr)
        item = w->addListItem(p, id);
      else
        item = id ? d.addListItemWithSectionId(p, *id) : d.addListItem(p);
      return cj::obj({{"path", cj::str(item)}});
    }
    if (name == "removeListItem") {
      return cj::obj(
          {{"ok", cj::boolean(w == nullptr ? d.removeListItem(p)
                                           : w->removeListItem(p))}});
    }
    if (name == "moveListItem") {
      const long long toIndex = intOf(som::jsonGet(op, "toIndex"));
      const std::optional<std::string> toList = cj::optStrAt(op, "toList");
      som::SpecListItemMove move =
          w == nullptr ? d.moveListItem(*ctx.model, p, toIndex, toList)
                       : w->moveListItem(*ctx.model, p, toIndex, toList);
      return cj::obj({{"path", cj::str(move.path)}});
    }
    if (name == "setItemSectionId") {
      if (w == nullptr)
        d.setItemSectionId(p, som::jsonStrOr(op, "sectionId"));
      else
        w->setItemSectionId(p, som::jsonStrOr(op, "sectionId"));
      return cj::obj({{"ok", "true"}});
    }
    if (name == "clearSection") {
      if (w == nullptr)
        d.removeValuesUnder(p);
      else
        w->clearSection(p);
      return cj::obj({{"ok", "true"}});
    }
    if (name == "setEmbedded") {
      if (w == nullptr)
        d.setEmbedded(p, som::jsonGet(op, "value"), *ctx.model, &ctx.schemas);
      else
        w->setEmbedded(p, som::jsonGet(op, "value"));
      return cj::obj({{"text", cj::str(d.content(p))}});
    }
  } catch (const std::exception& e) {
    return cj::obj(refusal(e));
  }
  throw std::runtime_error("unknown op " + name);
}

/* The outcome of case `c` of `change_write_cases.json`. */
inline std::string runChangeWriteCase(const som::JsonRef& c, Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "text") {
    return som::changeMarkText(som::jsonStrOr(c, "current"),
                               som::jsonStrOr(c, "text"),
                               cj::strList(som::jsonGet(c, "changeItems")),
                               cj::optStrAt(c, "author"), cj::optStrAt(c, "at"))
        .toJson();
  }
  if (kind == "mode") {
    som::SpecDocument prm = ctx.load(kPrmFile, som::jsonGet(c, "prmEdits"));
    try {
      std::optional<som::SpecRelease> r =
          som::specReleaseOfPrm(*ctx.model, prm);
      return cj::obj(
          {{"mode",
            cj::str(som::specChangeModeName(som::specChangeMode(
                r ? &*r : nullptr, som::jsonBoolOr(c, "allowReleased"))))}});
    } catch (const som::SpecChangeRefusal& e) {
      return cj::obj({{"refused", e.toJson()}});
    }
  }
  if (kind == "writer") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    std::optional<som::SpecChangeWriter> w;
    std::string state;
    try {
      som::JsonRef prm = som::jsonGet(c, "prm");
      som::JsonRef co = som::jsonGet(c, "context");
      if (cj::isNull(prm)) {
        w.emplace(d, context(co), ctx.model.get(), &ctx.schemas);
      } else {
        std::optional<som::SpecRelease> release = som::specReleaseOfPrm(
            *ctx.model, ctx.load(kPrmFile, som::jsonGet(prm, "edits")));
        w = som::SpecChangeWriter::forRelease(
            d, release ? &*release : nullptr,
            cj::isNull(co) ? std::nullopt
                           : std::optional<som::SpecChangeContext>(context(co)),
            som::jsonBoolOr(prm, "allowReleased"), ctx.model.get(),
            &ctx.schemas);
      }
      state = w ? "marked" : "plain";
    } catch (const som::SpecChangeRefusal& e) {
      return cj::obj({{"writer", cj::str("refused")},
                      {"refused", e.toJson()},
                      {"outcomes", "[]"},
                      {"diff", "[]"}});
    }
    std::vector<std::string> outcomes;
    som::JsonRef ops = som::jsonGet(c, "ops");
    for (std::size_t i = 0; i < som::jsonArrayLen(ops); i++)
      outcomes.push_back(
          writerOp(som::jsonArrayAt(ops, i), d, w ? &*w : nullptr, ctx));
    return cj::obj({{"writer", cj::str(state)},
                    {"outcomes", cj::arr(outcomes)},
                    {"diff", diff(before, d)}});
  }
  if (kind == "editor") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    som::SpecChangeWriter writer(d, context(som::jsonGet(c, "context")),
                                 ctx.model.get(), &ctx.schemas);
    som::SpecEditor editor(d, *ctx.model);
    editor.setSchemas(&ctx.schemas);
    editor.setChanges(&writer);
    std::vector<std::string> outcomes;
    som::JsonRef ops = som::jsonGet(c, "ops");
    for (std::size_t i = 0; i < som::jsonArrayLen(ops); i++) {
      som::JsonRef op = som::jsonArrayAt(ops, i);
      const std::string p = som::jsonStrOr(op, "path");
      const std::string name = som::jsonStrOr(op, "op");
      try {
        if (name == "setValue") {
          editor.setValue(p, valueOf(som::jsonGet(op, "value")));
          outcomes.push_back(cj::obj({{"ok", "true"}}));
        } else if (name == "setFormValue") {
          editor.setFormValue(p, som::jsonStrOr(op, "field"),
                              valueOf(som::jsonGet(op, "value")));
          outcomes.push_back(cj::obj({{"ok", "true"}}));
        } else if (name == "setHeadline") {
          editor.setHeadline(p, cj::optStrAt(op, "value").value_or(""));
          outcomes.push_back(cj::obj({{"ok", "true"}}));
        } else if (name == "addListItem") {
          outcomes.push_back(cj::obj(
              {{"path", cj::str(editor.addListItem(
                            p, cj::optStrAt(op, "sectionId").value_or("")))}}));
        } else if (name == "removeListItem") {
          outcomes.push_back(
              cj::obj({{"ok", cj::boolean(editor.removeListItem(p))}}));
        } else if (name == "moveListItem") {
          outcomes.push_back(cj::obj(
              {{"path",
                cj::str(editor
                            .moveListItem(p, intOf(som::jsonGet(op, "toIndex")),
                                          cj::optStrAt(op, "toList"))
                            .path)}}));
        } else if (name == "clearSection") {
          editor.clearSection(p);
          outcomes.push_back(cj::obj({{"ok", "true"}}));
        } else {
          throw std::runtime_error("unknown op " + name);
        }
      } catch (const som::SpecChangeRefusal& e) {
        outcomes.push_back(cj::obj({{"refused", e.toJson()}}));
      }
    }
    return cj::obj(
        {{"outcomes", cj::arr(outcomes)}, {"diff", diff(before, d)}});
  }
  if (kind == "annotations") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    som::SpecChangeWriter writer(d, context(som::jsonGet(c, "context")),
                                 ctx.model.get(), &ctx.schemas);
    som::SpecReviewAnnotations api(d);
    api.setChangeWriter(&writer);
    std::vector<std::string> outcomes;
    som::JsonRef ops = som::jsonGet(c, "ops");
    for (std::size_t i = 0; i < som::jsonArrayLen(ops); i++) {
      som::JsonRef op = som::jsonArrayAt(ops, i);
      try {
        const std::string r =
            som::jsonStrOr(op, "op") == "setMarked"
                ? api.setMarked(som::jsonStrOr(op, "path"),
                                cj::optStrAt(op, "field"),
                                som::jsonStrOr(op, "text"))
                      .toJson()
                : api.markAgainst(som::jsonStrOr(op, "path"),
                                  cj::optStrAt(op, "field"),
                                  som::jsonStrOr(op, "earlier"))
                      .toJson();
        outcomes.push_back(cj::obj({{"result", r}}));
      } catch (const som::SpecChangeRefusal& e) {
        outcomes.push_back(cj::obj({{"refused", e.toJson()}}));
      }
    }
    return cj::obj(
        {{"outcomes", cj::arr(outcomes)}, {"diff", diff(before, d)}});
  }
  if (kind == "adopt") {
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    som::SpecDocument view = som::specReleaseView(d, ctx.model.get(), nullptr);
    som::SpecDocument after;
    after.loadJson(view.toJson());
    som::JsonRef viewOps = som::jsonGet(c, "viewOps");
    for (std::size_t i = 0; i < som::jsonArrayLen(viewOps); i++)
      writerOp(som::jsonArrayAt(viewOps, i), after, nullptr, ctx);
    std::vector<std::pair<std::string, std::string>> renamed;
    som::JsonRef r = som::jsonGet(c, "renamed");
    if (r != nullptr && r->type == som::JsonType::Object) {
      for (const auto& kv : r->object)
        renamed.emplace_back(kv.first, cj::dart(kv.second));
    }
    cj::Obj outcome;
    try {
      som::SpecChangeWriter(d, context(som::jsonGet(c, "context")),
                            ctx.model.get(), &ctx.schemas)
          .adopt(after, view, renamed);
    } catch (const som::SpecChangeRefusal& e) {
      outcome.emplace_back("refused", e.toJson());
    }
    outcome.emplace_back("diff", diff(before, d));
    return cj::obj(outcome);
  }
  if (kind == "stripMerge") {
    // A readable rendition of the document (the switches of the case),
    // edited with `readableEdits` and merged back: with `context` as a
    // release in work (release change marks), without one plainly.
    som::SpecDocument d =
        ctx.load(som::jsonStrOr(c, "document"), som::jsonGet(c, "edits"));
    const std::map<std::string, std::string> before = stores(d);
    som::SpecDocumentStripOptions sx;
    sx.model = ctx.model.get();
    const std::string readable =
        som::SpecDocumentStrip::strip(d, strip_case_options(c), sx)
            .readable.value();
    som::JsonRef co = som::jsonGet(c, "context");
    std::optional<som::SpecChangeContext> changes;
    if (!cj::isNull(co))
      changes = context(co);
    som::SpecStripMergeOptions mx;
    mx.model = ctx.model.get();
    mx.changes = changes ? &*changes : nullptr;
    const som::SpecStripMergeResult r = som::SpecStripMerge::merge(
        d, strip_merge_apply_edits(readable, som::jsonGet(c, "readableEdits")),
        mx);
    std::vector<std::string> report;
    for (const std::string& line : r.report())
      report.push_back(cj::str(line));
    return cj::obj({{"exitCode", std::to_string(r.exitCode())},
                    {"report", cj::arr(report)},
                    {"diff", diff(before, r.document ? *r.document : d)}});
  }
  if (kind == "renameId") {
    som::JsonRef edits = som::jsonGet(c, "edits");
    std::vector<som::SpecNamedDocument> docs;
    for (const char* f : {kSbpFile, kPrmFile}) {
      const std::string file = f;
      const std::string name = file.substr(file.rfind('/') + 1);
      docs.emplace_back(name, ctx.load(file, som::jsonGet(edits, name)));
    }
    std::vector<std::pair<std::string, std::map<std::string, std::string>>>
        before;
    for (const auto& e : docs)
      before.emplace_back(e.first, stores(e.second));
    som::SpecDocumentSet set(*ctx.model, docs);
    const som::SpecChangeContext co = context(som::jsonGet(c, "context"));
    std::vector<som::SpecRenameChange> changes = som::renameId(
        set, som::jsonStrOr(c, "from"), som::jsonStrOr(c, "to"), &co);
    cj::Obj diffs;
    for (const auto& b : before)
      diffs.emplace_back(b.first, diff(b.second, *set.get(b.first)));
    std::vector<std::string> cjs;
    for (const som::SpecRenameChange& x : changes)
      cjs.push_back(x.toJson());
    return cj::obj({{"changes", cj::arr(cjs)}, {"diffs", cj::obj(diffs)}});
  }
  throw std::runtime_error("unknown case kind " + kind);
}

/* A log field: `-` for null, a string escaped, a boolean or integer as it is,
 * anything else as compact JSON. */
inline std::string field(const som::JsonRef& v) {
  if (cj::isNull(v))
    return "-";
  switch (v->type) {
  case som::JsonType::Str:
    return cj::esc(v->str);
  case som::JsonType::Bool:
    return v->boolean ? "true" : "false";
  case som::JsonType::Int:
    return std::to_string(v->integer);
  default:
    return cj::text(v);
  }
}

/* The log of `cases` (of the file `file`), as `changeMarksLog` of the Dart
 * runner writes it. */
inline std::string log(const std::string& file, const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM release change marks \xE2\x80\x94 corpus/" + file + ".");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "kind") + "\t" +
      cj::esc(som::jsonStrOr(c, "name")));
    const som::JsonRef& e = outcomes[i];
    for (const auto& kv : e->object) {
      const std::string& key = kv.first;
      const som::JsonRef value = kv.second;
      if (key == "diff") {
        for (std::size_t k = 0; k < som::jsonArrayLen(value); k++) {
          som::JsonRef r = som::jsonArrayAt(value, k);
          w("DIFF\t" + field(som::jsonArrayAt(r, 0)) + "\t" +
            field(som::jsonArrayAt(r, 1)) + "\t" +
            field(som::jsonArrayAt(r, 2)));
        }
        w("DIFFS\t" + std::to_string(som::jsonArrayLen(value)));
      } else if (key == "outcomes") {
        for (std::size_t k = 0; k < som::jsonArrayLen(value); k++)
          w("OUTCOME\t" + cj::text(som::jsonArrayAt(value, k)));
      } else if (key == "diffs") {
        for (const auto& de : value->object) {
          for (std::size_t k = 0; k < som::jsonArrayLen(de.second); k++) {
            som::JsonRef r = som::jsonArrayAt(de.second, k);
            w("DIFF\t" + de.first + "\t" + field(som::jsonArrayAt(r, 0)) +
              "\t" + field(som::jsonArrayAt(r, 1)) + "\t" +
              field(som::jsonArrayAt(r, 2)));
          }
        }
      } else {
        w(key + "\t" + field(value));
      }
    }
  }
  return b;
}

using RunFn = std::string (*)(const som::JsonRef&, Ctx&);

inline void runFile(Checker& c, const std::string& file,
                    const std::string& golden, const std::string& prefix,
                    RunFn run) {
  som::JsonPtr data = read_json(file);
  Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(data, "model"));
  const std::string corpus = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.schemas = som::SpecSchemaResolver({corpus + "/change_schemas"}, corpus);
  som::JsonRef cases = som::jsonGet(data, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = prefix + "." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(run(cc, ctx));
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
      outcome = cj::parse("{}");
    }
    outcomes.push_back(outcome);
    if (!outcome->object.empty()) {
      const std::string got = cj::text(outcome);
      const std::string want = cj::text(som::jsonGet(cc, "expect"));
      c.check(name, got == want, "got " + got + " want " + want);
    }
  }
  cj::checkLog(c, prefix, golden, log(file, cases, outcomes),
               "UPDATE_CHANGE_MARKS");
}

} // namespace cm

/* The release-change-marks tier: release_mark_cases.json and
 * change_write_cases.json. */
static void test_release_change_marks(Checker& c) {
  cm::runFile(c, "release_mark_cases.json", "release_marks", "releaseMarks",
              cm::runReleaseMarkCase);
  cm::runFile(c, "change_write_cases.json", "change_write", "changeWrite",
              cm::runChangeWriteCase);
}
