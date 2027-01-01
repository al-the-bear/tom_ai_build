/* The release-checks tier of the conformance corpus (`tom_specs_model_rules.md`
 * §2.7, the release document `PRM` and its checks; SOM §11.2 and SOM §12.3,
 * the heading change ids `changes`), included by tests/conformance.cpp:
 * `release_check_cases.json`, its model `release.meta.json`, its documents
 * `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
 * replayed as the Dart reference (`release_case_runner.dart`) replays them:
 * every case's outcome against its `expect` (compact JSON, key order
 * included), and the log of the outcomes — `golden/release/cpp.log` —
 * against the committed file and byte for byte against
 * `golden/release/dart.log`.
 *
 * `UPDATE_RELEASE=1` rewrites `cpp.log` from the outcomes. */

namespace rel {

struct Ctx {
  std::unique_ptr<som::SpecModel> model;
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

  /* The root type of the YAML `text`: the root whose `<id> <type>:` key it
   * holds. */
  std::string rootOf(const std::string& text) {
    for (const som::SpecRoot& r : model->roots) {
      const std::string key = r.sectionId + " " + r.type + ":";
      std::size_t at = text.find(key);
      while (at != std::string::npos) {
        std::size_t s = at;
        while (s > 0 && (text[s - 1] == ' ' || text[s - 1] == '\t'))
          s--;
        if (s == 0 || text[s - 1] == '\n')
          return r.type;
        at = text.find(key, at + 1);
      }
    }
    throw std::runtime_error("no root of the model");
  }

  /* The document of the corpus file `file`, read from YAML. */
  som::SpecDocument load(const std::string& file) {
    const std::string text = read_corpus(file);
    std::string err;
    std::optional<som::SpecDocument> d =
        som::SpecDocument::fromYaml(text, tree(rootOf(text)), &err);
    if (!d)
      throw std::runtime_error(file + ": " + err);
    return std::move(*d);
  }

  /* The documents of `files`, each named by its file name, with `edits`
   * applied; `name`, given for one file, renames its document. */
  std::vector<std::pair<std::string, som::SpecDocument>>
  documents(const std::vector<std::string>& files, const som::JsonRef& edits,
            const std::optional<std::string>& name) {
    std::vector<std::pair<std::string, som::SpecDocument>> docs;
    for (const std::string& f : files)
      docs.emplace_back(f.substr(f.rfind('/') == std::string::npos
                                     ? 0
                                     : f.rfind('/') + 1),
                        load(f));
    for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
      som::JsonRef e = som::jsonArrayAt(edits, i);
      som::SpecDocument* d = nullptr;
      for (auto& kv : docs) {
        if (kv.first == som::jsonStrOr(e, "document"))
          d = &kv.second;
      }
      if (d == nullptr)
        throw std::runtime_error("edit of an unknown document " +
                                 som::jsonStrOr(e, "document"));
      const std::string p = som::jsonStrOr(e, "path");
      const std::string op = som::jsonStrOr(e, "op");
      if (op == "formField") {
        d->setFormField(p, som::jsonStrOr(e, "field"),
                        som::jsonStrOr(e, "value"));
      } else if (op == "content") {
        d->setContent(p, som::jsonStrOr(e, "value"));
      } else if (op == "embedded") {
        som::specSetEmbedded(*d, p, som::jsonGet(e, "value"), *model, nullptr);
      } else if (op == "changes") {
        d->setChanges(p, cj::strList(som::jsonGet(e, "value")));
      } else if (op == "clear") {
        d->removeValuesUnder(p);
      } else if (op == "removeItem") {
        d->removeListItem(p);
      } else {
        throw std::runtime_error("unknown edit " + op);
      }
    }
    if (name) {
      if (docs.size() != 1)
        throw std::runtime_error("a renamed release holds one document");
      docs.front().first = *name;
    }
    return docs;
  }

  som::SpecDocumentSet set(const std::vector<std::string>& files,
                           const som::JsonRef& edits,
                           const std::optional<std::string>& name) {
    return som::SpecDocumentSet::fromFragments(*model,
                                               documents(files, edits, name));
  }
};

inline std::string findingsJson(const std::vector<som::SpecReleaseFinding>& f) {
  std::vector<std::string> out;
  for (const auto& x : f)
    out.push_back(x.toJson());
  return cj::arr(out);
}

inline std::string changesOf(const som::SpecDocument& doc) {
  cj::Obj o;
  for (const std::string& p : doc.changesPaths())
    o.emplace_back(p, cj::strs(doc.changes(p).value_or(
                          std::vector<std::string>())));
  return cj::obj(o);
}

inline std::string encode(const som::SpecDocument& doc,
                          const som::SomMetaTree& tree) {
  std::string err;
  std::optional<std::string> y = som::encodeYaml(doc, tree, "", &err);
  if (!y)
    throw std::runtime_error("encode: " + err);
  return *y;
}

inline std::string runCase(const som::JsonRef& c, Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  cj::Obj out;
  if (kind == "categoryTable") {
    std::vector<std::string> cells;
    for (const std::string& k : som::specReleaseKinds()) {
      for (const std::string& g : som::specChangeCategories())
        cells.push_back(cj::arr(
            {cj::str(k), cj::str(g),
             cj::optStr(som::releaseCategoryCondition(k, g))}));
    }
    out.emplace_back("kinds", cj::strs(som::specReleaseKinds()));
    out.emplace_back("categories", cj::strs(som::specChangeCategories()));
    out.emplace_back("cells", cj::arr(cells));
    return cj::obj(out);
  }
  if (kind == "read") {
    som::SpecDocumentSet set =
        ctx.set(cj::strList(som::jsonGet(c, "documents")),
                som::jsonGet(c, "edits"), std::nullopt);
    std::optional<som::SpecRelease> r = som::SpecRelease::read(set);
    out.emplace_back("release", r ? r->toJson() : "null");
    return cj::obj(out);
  }
  if (kind == "checks") {
    som::SpecDocumentSet set =
        ctx.set(cj::strList(som::jsonGet(c, "documents")),
                som::jsonGet(c, "edits"), std::nullopt);
    out.emplace_back("findings", findingsJson(som::releaseChecks(
                                     set, som::jsonBoolOr(c, "atGate"))));
    return cj::obj(out);
  }
  if (kind == "line") {
    std::vector<som::SpecRelease> releases;
    som::JsonRef rs = som::jsonGet(c, "releases");
    for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
      som::JsonRef r = som::jsonArrayAt(rs, i);
      std::optional<som::SpecRelease> release = som::SpecRelease::read(
          ctx.set(cj::strList(som::jsonGet(r, "documents")),
                  som::jsonGet(r, "edits"), cj::optStrAt(r, "name")));
      if (!release)
        throw std::runtime_error("a line release without a PRM");
      releases.push_back(std::move(*release));
    }
    out.emplace_back("findings",
                     findingsJson(som::releaseLineFindings(releases)));
    return cj::obj(out);
  }
  if (kind == "set") {
    std::vector<std::pair<std::string, som::SpecDocument>> docs;
    som::JsonRef ds = som::jsonGet(c, "documents");
    for (std::size_t i = 0; i < som::jsonArrayLen(ds); i++) {
      som::JsonRef d = som::jsonArrayAt(ds, i);
      docs.emplace_back(som::jsonStrOr(d, "name"),
                        ctx.load(som::jsonStrOr(d, "file")));
    }
    try {
      if (som::jsonBoolOr(c, "assemble"))
        som::SpecDocumentSet::fromFragments(*ctx.model, docs);
      else
        som::SpecDocumentSet(*ctx.model, docs);
      out.emplace_back("refused", "null");
    } catch (const som::SpecDocumentSetError& e) {
      out.emplace_back("refused", e.toJson());
    }
    return cj::obj(out);
  }
  if (kind == "changes") {
    const std::string file = som::jsonStrOr(c, "document");
    som::SpecDocument doc = std::move(
        ctx.documents({file}, som::jsonGet(c, "edits"), std::nullopt)
            .front()
            .second);
    const som::SpecRoot* root = nullptr;
    for (const som::SpecRoot& r : ctx.model->roots) {
      if (doc.hasValuesUnder(r.sectionId)) {
        root = &r;
        break;
      }
    }
    if (root == nullptr)
      throw std::runtime_error(file + ": no root holds a value");
    const std::string yaml = encode(doc, ctx.tree(root->type));
    const std::string markdown = doc.toMarkdown(*ctx.model, root->type);
    som::SpecDocument fromMd =
        som::SpecDocument::fromMarkdown(markdown, *ctx.model).document;
    const std::string again = encode(fromMd, ctx.tree(root->type));
    out.emplace_back("yaml", cj::str(yaml));
    out.emplace_back("markdown", cj::str(markdown));
    out.emplace_back("changes", changesOf(doc));
    out.emplace_back("again", cj::boolean(again == yaml));
    return cj::obj(out);
  }
  if (kind == "parseChanges") {
    som::SpecDocument doc =
        som::SpecDocument::fromMarkdown(som::jsonStrOr(c, "markdown"),
                                        *ctx.model)
            .document;
    out.emplace_back("changes", changesOf(doc));
    out.emplace_back("yaml",
                     cj::str(encode(doc, ctx.tree("D00SolutionBlueprint"))));
    return cj::obj(out);
  }
  if (kind == "validate") {
    som::SpecDocument doc = std::move(
        ctx.documents({som::jsonStrOr(c, "document")},
                      som::jsonGet(c, "edits"), std::nullopt)
            .front()
            .second);
    std::vector<std::string> errors;
    for (const som::SpecValidationError& e :
         som::validateDocument(*ctx.model, doc)) {
      if (e.code != som::kSpecValidationCodeChangesMalformed)
        continue;
      errors.push_back(cj::obj({{"path", cj::str(e.path)},
                                {"code", cj::str(e.code)},
                                {"message", cj::str(e.message)}}));
    }
    out.emplace_back("errors", cj::arr(errors));
    return cj::obj(out);
  }
  throw std::runtime_error("unknown case kind " + kind);
}

/* The log of every case, as `releaseLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM release checks \xE2\x80\x94 corpus/release_check_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    const std::string kind = som::jsonStrOr(c, "kind");
    auto g = [&e](const std::string& k) { return som::jsonGet(e, k); };
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (kind == "categoryTable") {
      som::JsonRef cells = g("cells");
      for (std::size_t k = 0; k < som::jsonArrayLen(cells); k++) {
        som::JsonRef l = som::jsonArrayAt(cells, k);
        w("CELL\t" + cj::dart(som::jsonArrayAt(l, 0)) + "\t" +
          cj::dart(som::jsonArrayAt(l, 1)) + "\t" +
          cj::opt(som::jsonArrayAt(l, 2)));
      }
    } else if (kind == "read") {
      w("RELEASE\t" + cj::text(g("release")));
    } else if (kind == "checks" || kind == "line") {
      som::JsonRef findings = g("findings");
      for (std::size_t k = 0; k < som::jsonArrayLen(findings); k++) {
        som::JsonRef f = som::jsonArrayAt(findings, k);
        w("F\t" + cj::dart(som::jsonGet(f, "code")) + "\t" +
          cj::dart(som::jsonGet(f, "severity")) + "\t" +
          cj::opt(som::jsonGet(f, "document")) + "\t" +
          cj::opt(som::jsonGet(f, "path")) + "\t" +
          cj::opt(som::jsonGet(f, "field")) + "\t" +
          cj::opt(som::jsonGet(f, "concerns")) + "\t" +
          cj::opt(som::jsonGet(f, "message")));
      }
      w("COUNT\t" + std::to_string(som::jsonArrayLen(findings)));
    } else if (kind == "set") {
      som::JsonRef r = g("refused");
      if (cj::isNull(r)) {
        w("REFUSED\t-");
      } else {
        std::string docs;
        std::vector<std::string> ds = cj::strList(som::jsonGet(r, "documents"));
        for (std::size_t k = 0; k < ds.size(); k++)
          docs += (k == 0 ? "" : ",") + ds[k];
        w("REFUSED\t" + cj::dart(som::jsonGet(r, "refusal")) + "\t" + docs);
      }
    } else if (kind == "changes" || kind == "parseChanges") {
      som::JsonRef changes = g("changes");
      if (changes != nullptr) {
        for (const auto& kv : changes->object) {
          std::string items;
          std::vector<std::string> v = cj::strList(kv.second);
          for (std::size_t k = 0; k < v.size(); k++)
            items += (k == 0 ? "" : ",") + v[k];
          w("CHANGES\t" + kv.first + "\t" + cj::esc(items));
        }
      }
      w("YAML\t" + cj::esc(som::jsonStrOr(e, "yaml")));
      if (kind == "changes") {
        w("MARKDOWN\t" + cj::esc(som::jsonStrOr(e, "markdown")));
        w("AGAIN\t" + cj::dart(g("again")));
      }
    } else if (kind == "validate") {
      som::JsonRef errors = g("errors");
      for (std::size_t k = 0; k < som::jsonArrayLen(errors); k++) {
        som::JsonRef f = som::jsonArrayAt(errors, k);
        w("E\t" + cj::dart(som::jsonGet(f, "path")) + "\t" +
          cj::dart(som::jsonGet(f, "code")) + "\t" +
          cj::opt(som::jsonGet(f, "message")));
      }
    }
  }
  return b;
}

} // namespace rel

/* The release tier: release_check_cases.json, every case kind. */
static void test_release(Checker& c) {
  som::JsonPtr file = read_json("release_check_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  const std::string table = som::releaseCategoryTableJson();
  const std::string fileTable = cj::text(som::jsonGet(file, "categoryTable"));
  c.check("release.categoryTable == kReleaseCategoryTable", table == fileTable,
          "got " + table + " want " + fileTable);
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "release." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(rel::runCase(cc, ctx));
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
  cj::checkLog(c, "release", "release", rel::log(cases, outcomes),
               "UPDATE_RELEASE");
}
