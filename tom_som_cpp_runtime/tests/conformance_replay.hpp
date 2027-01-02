/* The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-REP), included by tests/conformance.cpp after
 * conformance_release.hpp: `replay_cases.json` — replay, oweReplay and
 * owedReplayStates over the release tier's model and documents — replayed as
 * the Dart reference (`replay_case_runner.dart`) replays it: every case's
 * outcome against its `expect`, and the log — `golden/replay/cpp.log` —
 * against the committed file and byte for byte against
 * `golden/replay/dart.log`.
 *
 * `UPDATE_REPLAY=1` rewrites `cpp.log` from the outcomes. */

namespace rpl {

/* The document `d` (`{name, file, edits}`) of a case, read and edited; a
 * missing file is an empty document. */
inline som::SpecDocument load(rel::Ctx& ctx, const som::JsonRef& d) {
  const std::optional<std::string> file = cj::optStrAt(d, "file");
  som::SpecDocument doc = file ? ctx.load(*file) : som::SpecDocument();
  const som::JsonRef edits = som::jsonGet(d, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    const som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string p = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    if (op == "formField") {
      doc.setFormField(p, som::jsonStrOr(e, "field"),
                       som::jsonStrOr(e, "value"));
    } else if (op == "embedded") {
      som::specSetEmbedded(doc, p, som::jsonGet(e, "value"), *ctx.model,
                           nullptr);
    } else if (op == "raw") {
      auto binding = doc.embeddedBinding();
      doc.setEmbeddedBinding(nullptr);
      doc.setContent(p, som::jsonStrOr(e, "value"));
      doc.setEmbeddedBinding(binding);
    } else if (op == "changes") {
      doc.setChanges(p, cj::strList(som::jsonGet(e, "value")));
    } else if (op == "clear") {
      doc.removeValuesUnder(p);
    } else if (op == "addItem") {
      doc.addListItemWithSectionId(p, som::jsonStrOr(e, "sectionId"));
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

inline std::string yaml(rel::Ctx& ctx, const som::SpecDocument& doc) {
  for (const som::SpecRoot& r : ctx.model->roots) {
    if (doc.hasValuesUnder(r.sectionId))
      return rel::encode(doc, ctx.tree(r.type));
  }
  throw std::runtime_error("no root holds a value");
}

inline som::SpecRelease read(rel::Ctx& ctx, const som::JsonRef& d) {
  std::vector<som::SpecNamedDocument> docs;
  docs.emplace_back(som::jsonStrOr(d, "name"), load(ctx, d));
  std::optional<som::SpecRelease> r =
      som::SpecRelease::read(som::SpecDocumentSet(*ctx.model, docs));
  if (!r)
    throw std::runtime_error("no release");
  return std::move(*r);
}

inline std::string refused(const som::JsonRef& r, const std::string& source) {
  cj::Obj rr;
  rr.emplace_back("source", cj::str(source));
  rr.emplace_back("code", cj::text(som::jsonGet(r, "code")));
  rr.emplace_back("concerns", cj::text(som::jsonGet(r, "concerns")));
  rr.emplace_back("message", cj::text(som::jsonGet(r, "message")));
  return cj::obj(
      {{"refused", cj::obj(rr)}, {"result", "null"}, {"prm", "null"}});
}

/* The outcome of case `c` of `replay_cases.json`. */
inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "replay") {
    const som::JsonRef request = som::jsonGet(c, "request");
    const som::JsonRef o = som::jsonGet(c, "onto");
    try {
      som::SpecReleaseFolderBase onto;
      const som::JsonRef docs = som::jsonGet(o, "documents");
      for (std::size_t i = 0; i < som::jsonArrayLen(docs); i++) {
        const som::JsonRef d = som::jsonArrayAt(docs, i);
        onto.documents.emplace_back(som::jsonStrOr(d, "name"), load(ctx, d));
      }
      onto.prmName = som::jsonStrOr(som::jsonGet(o, "prm"), "name");
      onto.prm = load(ctx, som::jsonGet(o, "prm"));
      som::SpecReplayOptions options;
      options.version = som::jsonStrOr(request, "version");
      options.line = cj::optStrAt(request, "line");
      const som::JsonRef select = som::jsonGet(request, "select");
      if (!cj::isNull(select))
        options.select = cj::strList(select);
      const som::JsonRef releases = som::jsonGet(c, "releases");
      for (std::size_t i = 0; i < som::jsonArrayLen(releases); i++)
        options.releases.push_back(read(ctx, som::jsonArrayAt(releases, i)));
      const som::SpecReplayResult r = som::replay(
          *ctx.model, load(ctx, som::jsonGet(c, "items")), onto, options);
      return cj::obj({{"refused", "null"},
                      {"result", r.toJson()},
                      {"prm", cj::str(yaml(ctx, r.folder.prm))}});
    } catch (const som::SpecReplayRefusal& e) {
      return refused(cj::parse(e.toJson()), "replay");
    } catch (const som::SpecReleaseFolderRefusal& e) {
      return refused(cj::parse(e.toJson()), "folder");
    }
  }
  if (kind == "owe") {
    try {
      const som::SpecOweReplayResult r = som::oweReplay(
          *ctx.model, load(ctx, som::jsonGet(c, "release")),
          load(ctx, som::jsonGet(c, "items")), cj::optStrAt(c, "date"));
      return cj::obj({{"refused", "null"},
                      {"result", r.toJson()},
                      {"prm", cj::str(yaml(ctx, r.prm))}});
    } catch (const som::SpecReplayRefusal& e) {
      return refused(cj::parse(e.toJson()), "replay");
    }
  }
  if (kind == "states") {
    std::vector<som::SpecRelease> product;
    const som::JsonRef ps = som::jsonGet(c, "product");
    for (std::size_t i = 0; i < som::jsonArrayLen(ps); i++)
      product.push_back(read(ctx, som::jsonArrayAt(ps, i)));
    std::vector<std::string> states;
    for (const som::SpecOwedReplayState& s :
         som::owedReplayStates(read(ctx, som::jsonGet(c, "release")), product))
      states.push_back(s.toJson());
    return cj::obj({{"states", cj::arr(states)}});
  }
  throw std::runtime_error("unknown case kind " + kind);
}

/* The log of every case, as `replayLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM replays \xE2\x80\x94 corpus/replay_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    const std::string kind = som::jsonStrOr(c, "kind");
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (kind == "states") {
      const som::JsonRef states = som::jsonGet(e, "states");
      for (std::size_t k = 0; k < som::jsonArrayLen(states); k++) {
        const som::JsonRef s = som::jsonArrayAt(states, k);
        const std::vector<std::string> by =
            cj::strList(som::jsonGet(s, "settledBy"));
        std::string joined;
        for (std::size_t j = 0; j < by.size(); j++)
          joined += (j == 0 ? "" : ",") + by[j];
        w("STATE\t" +
          cj::opt(som::jsonGet(som::jsonGet(s, "owed"), "version")) + "\t" +
          cj::dart(som::jsonGet(s, "settled")) + "\t" +
          (by.empty() ? std::string("-") : cj::esc(joined)));
      }
      continue;
    }
    const som::JsonRef r = som::jsonGet(e, "refused");
    if (!cj::isNull(r)) {
      w("REFUSED\t" + cj::dart(som::jsonGet(r, "source")) + "\t" +
        cj::dart(som::jsonGet(r, "code")) + "\t" +
        cj::opt(som::jsonGet(r, "concerns")) + "\t" +
        cj::opt(som::jsonGet(r, "message")));
      continue;
    }
    w("RESULT\t" + cj::esc(cj::text(som::jsonGet(e, "result"))));
    w("PRM\t" + cj::esc(som::jsonStrOr(e, "prm")));
  }
  return b;
}

} // namespace rpl

/* The replay tier: replay_cases.json. */
static void test_replay(Checker& c) {
  som::JsonPtr data = read_json("replay_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(data, "model"));
  som::JsonRef cases = som::jsonGet(data, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "replay." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(rpl::runCase(cc, ctx));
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
  cj::checkLog(c, "replay", "replay", rpl::log(cases, outcomes),
               "UPDATE_REPLAY");
}
