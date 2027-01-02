/* The release-folder tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI), included by
 * tests/conformance.cpp after conformance_release.hpp:
 * `release_folder_cases.json` — createReleaseFolder, compareReleaseVersions
 * and releaseVersionBump — replayed as the Dart reference
 * (`release_folder_case_runner.dart`) replays it: every case's outcome
 * against its `expect` (compact JSON, key order included), and the log —
 * `golden/release_folder/cpp.log` — against the committed file and byte for
 * byte against `golden/release_folder/dart.log`.
 *
 * `UPDATE_RELEASE_FOLDER=1` rewrites `cpp.log` from the outcomes. */

namespace rfold {

/* The corpus file `file` read, `edits` applied in order. */
inline som::SpecDocument loadFile(rel::Ctx& ctx, const std::string& file,
                                  const som::JsonRef& edits) {
  som::SpecDocument doc = ctx.load(file);
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string path = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    if (op == "formField") {
      doc.setFormField(path, som::jsonStrOr(e, "field"),
                       som::jsonStrOr(e, "value"));
    } else if (op == "embedded") {
      doc.setEmbedded(path, som::jsonGet(e, "value"), *ctx.model);
    } else if (op == "raw") {
      std::shared_ptr<som::SpecEmbeddedBinding> binding = doc.embeddedBinding();
      doc.setEmbeddedBinding(nullptr);
      doc.setContent(path, som::jsonStrOr(e, "value"));
      doc.setEmbeddedBinding(binding);
    } else if (op == "changes") {
      doc.setChanges(path, cj::strList(som::jsonGet(e, "value")));
    } else if (op == "clear") {
      doc.removeValuesUnder(path);
    } else if (op == "addItem") {
      doc.addListItemWithSectionId(path, som::jsonStrOr(e, "sectionId"));
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

inline som::SpecDocument load(rel::Ctx& ctx, const som::JsonRef& d) {
  return loadFile(ctx, som::jsonStrOr(d, "file"), som::jsonGet(d, "edits"));
}

/* The YAML of `doc` with the tree of the first root holding a value. */
inline std::string yaml(rel::Ctx& ctx, const som::SpecDocument& doc) {
  for (const som::SpecRoot& r : ctx.model->roots) {
    if (doc.hasValuesUnder(r.sectionId))
      return rel::encode(doc, ctx.tree(r.type));
  }
  throw std::runtime_error("no root holds a value");
}

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "versions") {
    std::vector<std::string> rows;
    som::JsonRef pairs = som::jsonGet(c, "pairs");
    for (std::size_t i = 0; i < som::jsonArrayLen(pairs); i++) {
      std::vector<std::string> p = cj::strList(som::jsonArrayAt(pairs, i));
      const int order = som::compareReleaseVersions(p[1], p[0]);
      rows.push_back(cj::arr(
          {cj::str(p[0]), cj::str(p[1]),
           cj::str(order < 0 ? "below" : (order == 0 ? "equal" : "above")),
           cj::optStr(som::releaseVersionBump(p[0], p[1]))}));
    }
    return cj::obj({{"rows", cj::arr(rows)}});
  }
  if (kind != "create")
    throw std::runtime_error("unknown case kind " + kind);
  som::JsonRef request = som::jsonGet(c, "request");
  som::JsonRef b = som::jsonGet(c, "base");
  std::optional<som::SpecReleaseFolderBase> base;
  if (!cj::isNull(b)) {
    base.emplace();
    som::JsonRef docs = som::jsonGet(b, "documents");
    for (std::size_t i = 0; i < som::jsonArrayLen(docs); i++) {
      som::JsonRef d = som::jsonArrayAt(docs, i);
      base->documents.emplace_back(som::jsonStrOr(d, "name"), load(ctx, d));
    }
    base->prmName = som::jsonStrOr(som::jsonGet(b, "prm"), "name");
    base->prm = load(ctx, som::jsonGet(b, "prm"));
  }
  std::vector<som::SpecRelease> releases;
  som::JsonRef rs = som::jsonGet(c, "releases");
  for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
    som::JsonRef r = som::jsonArrayAt(rs, i);
    std::vector<som::SpecNamedDocument> one;
    one.emplace_back(som::jsonStrOr(r, "name"), load(ctx, r));
    std::optional<som::SpecRelease> release =
        som::SpecRelease::read(som::SpecDocumentSet(*ctx.model, one));
    if (!release)
      throw std::runtime_error("a release without a PRM");
    releases.push_back(std::move(*release));
  }
  try {
    som::SpecReleaseFolder folder = som::createReleaseFolder(
        *ctx.model, som::jsonStrOr(request, "product"),
        som::jsonStrOr(request, "version"), som::jsonStrOr(request, "kind"),
        cj::optStrAt(request, "line"), base ? &*base : nullptr, releases,
        cj::optStrAt(request, "prmName"), nullptr,
        cj::optStrAt(request, "date"), cj::optStrAt(request, "author"));
    cj::Obj docs;
    for (const auto& kv : folder.documents)
      docs.emplace_back(kv.first, cj::str(yaml(ctx, kv.second)));
    return cj::obj({{"refused", "null"},
                    {"folder", folder.toJson()},
                    {"documents", cj::obj(docs)},
                    {"prm", cj::str(yaml(ctx, folder.prm))}});
  } catch (const som::SpecReleaseFolderRefusal& e) {
    return cj::obj({{"refused", e.toJson()},
                    {"folder", "null"},
                    {"documents", "null"},
                    {"prm", "null"}});
  }
}

/* The log of every case, as `releaseFolderLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  auto ids = [](const som::JsonRef& v) {
    std::vector<std::string> l = cj::strList(v);
    if (l.empty())
      return std::string("-");
    std::string out;
    for (std::size_t i = 0; i < l.size(); i++)
      out += (i == 0 ? "" : ",") + l[i];
    return out;
  };
  w("# TomSpecs SOM release folders \xE2\x80\x94 "
    "corpus/release_folder_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    const std::string kind = som::jsonStrOr(c, "kind");
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (kind == "versions") {
      som::JsonRef rows = som::jsonGet(e, "rows");
      for (std::size_t k = 0; k < som::jsonArrayLen(rows); k++) {
        som::JsonRef r = som::jsonArrayAt(rows, k);
        w("VERSION\t" + cj::dart(som::jsonArrayAt(r, 0)) + "\t" +
          cj::dart(som::jsonArrayAt(r, 1)) + "\t" +
          cj::dart(som::jsonArrayAt(r, 2)) + "\t" +
          cj::opt(som::jsonArrayAt(r, 3)));
      }
      w("COUNT\t" + std::to_string(som::jsonArrayLen(rows)));
    } else if (kind == "create") {
      som::JsonRef r = som::jsonGet(e, "refused");
      if (!cj::isNull(r)) {
        w("REFUSED\t" + cj::dart(som::jsonGet(r, "code")) + "\t" +
          cj::opt(som::jsonGet(r, "concerns")) + "\t" +
          cj::opt(som::jsonGet(r, "message")));
        if (!cj::isNull(som::jsonGet(r, "set")))
          w("SET\t" + cj::text(som::jsonGet(r, "set")));
        continue;
      }
      w("REFUSED\t-");
      som::JsonRef f = som::jsonGet(e, "folder");
      som::JsonRef release = som::jsonGet(f, "release");
      if (release != nullptr) {
        for (const auto& kv : release->object)
          w("RELEASE\t" + kv.first + "\t" + cj::opt(kv.second));
      }
      for (const std::string k : {"carried", "left"}) {
        som::JsonRef part = som::jsonGet(f, k);
        std::string upper = k;
        for (char& ch : upper)
          ch = static_cast<char>(std::toupper(static_cast<unsigned char>(ch)));
        if (part != nullptr) {
          for (const auto& kv : part->object)
            w(upper + "\t" + kv.first + "\t" + ids(kv.second));
        }
      }
      som::JsonRef stripped = som::jsonGet(f, "stripped");
      if (stripped != nullptr) {
        for (const auto& kv : stripped->object)
          w("STRIPPED\t" + kv.first + "\t" + ids(kv.second));
      }
      som::JsonRef docs = som::jsonGet(e, "documents");
      std::size_t n = 0;
      if (docs != nullptr) {
        for (const auto& kv : docs->object) {
          w("DOCUMENT\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
          n++;
        }
      }
      w("COUNT\t" + std::to_string(n));
      w("PRM\t" + cj::dart(som::jsonGet(f, "prm")) + "\t" +
        cj::esc(som::jsonStrOr(e, "prm")));
    }
  }
  return b;
}

} // namespace rfold

/* The release-folder tier: release_folder_cases.json. */
static void test_release_folder(Checker& c) {
  som::JsonPtr file = read_json("release_folder_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "release_folder." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(rfold::runCase(cc, ctx));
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
  cj::checkLog(c, "release_folder", "release_folder",
               rfold::log(cases, outcomes), "UPDATE_RELEASE_FOLDER");
}
