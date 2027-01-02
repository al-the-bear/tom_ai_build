/* The history reset at a major and the clarification merge
 * (`tom_specs_release_cycles.md` §RCY-MAJ, §RCY-DEF-MRG), and the document
 * side of the defect tools, included by tests/conformance.cpp:
 * `major_baseline_cases.json`, `clarification_cases.json` (model
 * `major_baseline.meta.json`, documents `major_baseline/`) and
 * `defect_criteria_cases.json` (model `defect_criteria.meta.json`), replayed
 * as the Dart reference (`major_baseline_case_runner.dart`,
 * `clarification_case_runner.dart`, `defect_criteria_case_runner.dart`)
 * replays them: every case's outcome against its `expect` (compact JSON, key
 * order included), and each table's log — `golden/<table>/cpp.log` — against
 * the committed file and byte for byte against `golden/<table>/dart.log`.
 *
 * `UPDATE_MAJOR_BASELINE=1`, `UPDATE_CLARIFICATION=1` and
 * `UPDATE_DEFECT_CRITERIA=1` rewrite the `cpp.log` files from the outcomes. */

namespace major_baseline {

inline const char* kSbp = "major_baseline.sbp.tomspecs.yaml";
inline const char* kPrm = "major_baseline.prm.tomspecs.yaml";

/* The two documents of the corpus with `edits` applied. */
inline std::map<std::string, som::SpecDocument>
documents(rel::Ctx& ctx, const som::JsonRef& edits) {
  std::map<std::string, som::SpecDocument> docs;
  docs.emplace(kSbp, ctx.load(std::string("major_baseline/") + kSbp));
  docs.emplace(kPrm, ctx.load(std::string("major_baseline/") + kPrm));
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    auto it = docs.find(som::jsonStrOr(e, "document"));
    if (it == docs.end())
      throw std::runtime_error("edit of an unknown document");
    som::SpecDocument& d = it->second;
    const std::string path = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    if (op == "formField")
      d.setFormField(path, som::jsonStrOr(e, "field"),
                     som::jsonStrOr(e, "value"));
    else if (op == "clear")
      d.removeValuesUnder(path);
    else if (op == "addItem")
      d.addListItemWithSectionId(path, som::jsonStrOr(e, "sectionId"));
    else if (op == "removeItem")
      d.removeListItem(path);
    else
      throw std::runtime_error("unknown edit " + op);
  }
  return docs;
}

inline som::SpecReleasePart part(const som::JsonRef& r) {
  som::SpecReleasePart p;
  p.path = "PRM/release/content";
  p.version = cj::optStrAt(r, "version");
  p.kind = cj::optStrAt(r, "kind");
  p.status = cj::optStrAt(r, "status");
  p.tag = cj::optStrAt(r, "tag");
  return p;
}

/* The values of every entry of `list` in `doc`: its id and form. */
inline std::string revisionEntriesOf(const som::SpecDocument& doc,
                                     const std::string& list) {
  std::vector<std::string> out;
  for (const std::string& item : doc.listItems(list)) {
    std::vector<std::string> names = doc.formFieldNames(item + "/content");
    std::sort(names.begin(), names.end());
    cj::Obj fields;
    for (const std::string& f : names)
      fields.emplace_back(f,
                          cj::optStr(doc.formFieldOpt(item + "/content", f)));
    out.push_back(cj::obj({{"path", cj::str(item)},
                           {"id", cj::str(som::specItemIdOf(doc, item))},
                           {"fields", cj::obj(fields)}}));
  }
  return cj::arr(out);
}

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  std::map<std::string, som::SpecDocument> docs =
      documents(ctx, som::jsonGet(c, "edits"));
  std::set<std::string> reachable;
  for (const std::string& r : cj::strList(som::jsonGet(c, "reachable")))
    reachable.insert(r);
  try {
    const som::SpecMajorBaseline r = som::majorBaseline(
        *ctx.model, docs, part(som::jsonGet(c, "release")),
        part(som::jsonGet(c, "previous")),
        [&reachable](const std::string& rev) {
          return reachable.count(rev) != 0;
        },
        som::jsonStrOr(c, "deliveryRecord"), som::jsonStrOr(c, "date"),
        cj::optStrAt(c, "author"));
    som::JsonRef base = cj::parse(r.toJson());
    cj::Obj out;
    for (const auto& kv : base->object)
      out.emplace_back(kv.first, cj::text(kv.second));
    cj::Obj written;
    for (const som::SpecBaselineDocument& d : r.documents) {
      auto it = r.written.find(d.name);
      if (it != r.written.end())
        written.emplace_back(d.name, revisionEntriesOf(it->second, *d.list));
    }
    out.emplace_back("written", cj::obj(written));
    return cj::obj(out);
  } catch (const som::SpecMajorBaselineRefusal& x) {
    return cj::obj({{"refused", x.toJson()}});
  }
}

/* The log of every case, as `majorBaselineLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  auto g = [](const som::JsonRef& o, const std::string& k) {
    return som::jsonGet(o, k);
  };
  w("# TomSpecs SOM history reset at a major \xE2\x80\x94 "
    "corpus/major_baseline_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef refused = g(e, "refused");
    if (refused != nullptr && refused->type == som::JsonType::Object) {
      w("REFUSED\t" + cj::dart(g(refused, "code")) + "\t" +
        cj::opt(g(refused, "concerns")) + "\t" +
        cj::esc(cj::dart(g(refused, "message"))));
      som::JsonRef es = g(refused, "entries");
      for (std::size_t k = 0; k < som::jsonArrayLen(es); k++) {
        som::JsonRef x = som::jsonArrayAt(es, k);
        w("UNREACHABLE\t" + cj::dart(g(x, "document")) + "\t" +
          cj::dart(g(x, "id")) + "\t" + cj::opt(g(x, "changeId")));
      }
      continue;
    }
    som::JsonRef entry = g(e, "entry");
    w("BASELINE\t" + cj::dart(g(e, "major")) + "\t" +
      cj::dart(g(e, "release")) + "\t" + cj::dart(g(e, "previous")) + "\t" +
      cj::dart(g(e, "tag")) + "\t" + cj::dart(g(entry, "id")));
    w("ENTRY\t" + cj::dart(g(entry, "version")) + "\t" +
      cj::dart(g(entry, "date")) + "\t" + cj::dart(g(entry, "changeId")) +
      "\t" + cj::esc(cj::dart(g(entry, "summary"))));
    som::JsonRef written = g(e, "written");
    som::JsonRef ds = g(e, "documents");
    for (std::size_t k = 0; k < som::jsonArrayLen(ds); k++) {
      som::JsonRef d = som::jsonArrayAt(ds, k);
      w("DOCUMENT\t" + cj::dart(g(d, "name")) + "\t" +
        cj::dart(g(d, "status")) + "\t" + cj::opt(g(d, "entry")) + "\t" +
        cj::opt(g(d, "author")));
      som::JsonRef dropped = g(d, "dropped");
      for (std::size_t m = 0; m < som::jsonArrayLen(dropped); m++) {
        som::JsonRef x = som::jsonArrayAt(dropped, m);
        w("DROPPED\t" + cj::dart(g(x, "id")) + "\t" + cj::opt(g(x, "version")) +
          "\t" + cj::opt(g(x, "changeId")));
      }
      som::JsonRef kept = g(written, cj::dart(g(d, "name")));
      for (std::size_t m = 0; m < som::jsonArrayLen(kept); m++) {
        som::JsonRef x = som::jsonArrayAt(kept, m);
        som::JsonRef f = g(x, "fields");
        w("KEPT\t" + cj::dart(g(x, "id")) + "\t" + cj::opt(g(f, "version")) +
          "\t" + cj::opt(g(f, "author")) + "\t" + cj::opt(g(f, "changeId")));
      }
    }
  }
  return b;
}

} // namespace major_baseline

namespace clarification {

inline std::vector<som::SpecImpactTestMapping>
mappings(const som::JsonRef& list) {
  std::vector<som::SpecImpactTestMapping> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef t = som::jsonArrayAt(list, i);
    out.push_back(
        {som::jsonStrOr(t, "test"), cj::strList(som::jsonGet(t, "sections"))});
  }
  return out;
}

inline bool isMap(const som::JsonRef& v) {
  return v != nullptr && v->type == som::JsonType::Object;
}

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  som::JsonRef backlinks = som::jsonGet(c, "backlinks");
  const std::vector<som::SpecImpactTestMapping> tests =
      isMap(backlinks) ? som::testMappingsOfBacklinks(backlinks)
                       : mappings(som::jsonGet(c, "tests"));
  som::JsonRef edits = som::jsonGet(c, "edits");
  cj::Obj out;
  if (isMap(backlinks)) {
    std::vector<std::string> ts;
    for (const som::SpecImpactTestMapping& t : tests)
      ts.push_back(cj::obj(
          {{"test", cj::str(t.test)}, {"sections", cj::strs(t.sections)}}));
    out.emplace_back("tests", cj::arr(ts));
  }
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "worklist") {
    out.emplace_back("worklist", som::clarificationWorklist(
                                     major_baseline::documents(ctx, edits),
                                     tests, cj::optStrAt(c, "changeItem"))
                                     .toJson());
  } else if (kind == "check") {
    som::JsonRef wb = som::jsonGet(c, "worklistBacklinks");
    std::string err;
    som::JsonPtr worklist = som::jsonParse(
        som::clarificationWorklist(
            major_baseline::documents(ctx, cj::parse("[]")),
            isMap(wb) ? som::testMappingsOfBacklinks(wb)
                      : mappings(som::jsonGet(c, "worklistTests")))
            .toJson(),
        &err);
    som::JsonRef decisions = som::jsonGet(c, "decisions");
    for (std::size_t i = 0; i < som::jsonArrayLen(decisions); i++) {
      som::JsonRef d = som::jsonArrayAt(decisions, i);
      for (const som::JsonPtr& it :
           std::const_pointer_cast<som::Json>(som::jsonGet(worklist, "items"))
               ->array) {
        for (const som::JsonPtr& x : std::const_pointer_cast<som::Json>(
                                         som::jsonGet(it, "clarifications"))
                                         ->array) {
          if (som::jsonStrOr(x, "sectionId") != som::jsonStrOr(d, "sectionId"))
            continue;
          for (auto& kv : x->object) {
            if (kv.first == "decision")
              kv.second = std::const_pointer_cast<som::Json>(
                  som::jsonGet(d, "decision"));
            else if (kv.first == "reason")
              kv.second =
                  std::const_pointer_cast<som::Json>(som::jsonGet(d, "reason"));
          }
        }
      }
    }
    out.emplace_back(
        "check", som::checkClarifications(major_baseline::documents(ctx, edits),
                                          worklist, tests)
                     .toJson());
  } else {
    throw std::runtime_error("unknown kind " + kind);
  }
  return cj::obj(out);
}

inline std::string joined(const som::JsonRef& list) {
  std::string s;
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++)
    s += (i == 0 ? "" : ",") + cj::dart(som::jsonArrayAt(list, i));
  return s.empty() ? "-" : cj::esc(s);
}

inline std::string fields(const som::JsonRef& map) {
  if (map == nullptr || map->object.empty())
    return "-";
  std::string s;
  for (std::size_t i = 0; i < map->object.size(); i++)
    s += (i == 0 ? "" : "; ") + map->object[i].first + "=" +
         cj::dart(map->object[i].second);
  return cj::esc(s);
}

/* The log of every case, as `clarificationLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  auto g = [](const som::JsonRef& o, const std::string& k) {
    return som::jsonGet(o, k);
  };
  w("# TomSpecs SOM clarification merge \xE2\x80\x94 "
    "corpus/clarification_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "kind") + "\t" +
      cj::esc(som::jsonStrOr(c, "name")));
    som::JsonRef tests = g(e, "tests");
    for (std::size_t k = 0; k < som::jsonArrayLen(tests); k++) {
      som::JsonRef t = som::jsonArrayAt(tests, k);
      w("TEST\t" + cj::esc(cj::dart(g(t, "test"))) + "\t" +
        joined(g(t, "sections")));
    }
    som::JsonRef wl = g(e, "worklist");
    if (isMap(wl)) {
      som::JsonRef items = g(wl, "items");
      std::size_t count = 0;
      for (std::size_t k = 0; k < som::jsonArrayLen(items); k++)
        count +=
            som::jsonArrayLen(g(som::jsonArrayAt(items, k), "clarifications"));
      w("WORKLIST\t" + cj::opt(g(wl, "changeItem")) + "\t" +
        std::to_string(som::jsonArrayLen(items)) + "\t" +
        std::to_string(count));
      for (std::size_t k = 0; k < som::jsonArrayLen(items); k++) {
        som::JsonRef it = som::jsonArrayAt(items, k);
        w("ITEM\t" + cj::dart(g(it, "document")) + "\t" +
          cj::dart(g(it, "sectionId")) + "\t" + cj::dart(g(it, "path")) + "\t" +
          cj::opt(g(it, "headline")) + "\t" + fields(g(it, "mainText")));
        som::JsonRef cs = g(it, "clarifications");
        for (std::size_t m = 0; m < som::jsonArrayLen(cs); m++) {
          som::JsonRef x = som::jsonArrayAt(cs, m);
          w("CLARIFICATION\t" + cj::dart(g(x, "sectionId")) + "\t" +
            cj::dart(g(x, "kind")) + "\t" + cj::esc(cj::dart(g(x, "origin"))) +
            "\t" + joined(g(x, "tests")) + "\t" + fields(g(x, "fields")));
        }
        som::JsonRef os = g(it, "overlaps");
        for (std::size_t m = 0; m < som::jsonArrayLen(os); m++)
          w("OVERLAP\t" + joined(som::jsonArrayAt(os, m)));
      }
    }
    som::JsonRef k = g(e, "check");
    if (isMap(k)) {
      som::JsonRef os = g(k, "clarifications");
      for (std::size_t m = 0; m < som::jsonArrayLen(os); m++) {
        som::JsonRef o = som::jsonArrayAt(os, m);
        w("OUTCOME\t" + cj::dart(g(o, "document")) + "\t" +
          cj::dart(g(o, "sectionId")) + "\t" + cj::dart(g(o, "outcome")));
      }
      som::JsonRef fs = g(k, "findings");
      for (std::size_t m = 0; m < som::jsonArrayLen(fs); m++) {
        som::JsonRef f = som::jsonArrayAt(fs, m);
        w("FINDING\t" + cj::dart(g(f, "code")) + "\t" +
          cj::dart(g(f, "document")) + "\t" + cj::dart(g(f, "sectionId")) +
          "\t" + cj::opt(g(f, "test")) + "\t" +
          cj::esc(cj::dart(g(f, "message"))));
      }
    }
  }
  return b;
}

} // namespace clarification

namespace defect_criteria {

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx,
                           const std::string& file) {
  som::SpecDocument d = ctx.load(file);
  som::JsonRef edits = som::jsonGet(c, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string path = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    if (op == "formField")
      d.setFormField(path, som::jsonStrOr(e, "field"),
                     som::jsonStrOr(e, "value"));
    else if (op == "clear")
      d.removeValuesUnder(path);
    else
      throw std::runtime_error("unknown edit " + op);
  }
  std::map<std::string, som::SpecDocument> docs;
  docs.emplace("defect_criteria.sbp.tomspecs.yaml", std::move(d));
  const std::vector<som::SpecCriterion> criteria = som::specCriteria(docs);
  std::vector<std::string> cs, cl;
  for (const som::SpecCriterion& x : criteria) {
    cs.push_back(x.toJson());
    if (x.isClarification())
      cl.push_back(cj::str(x.sectionId));
  }
  return cj::obj({{"criteria", cj::arr(cs)}, {"clarifications", cj::arr(cl)}});
}

/* The log of every case, as `defectCriteriaLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  auto g = [](const som::JsonRef& o, const std::string& k) {
    return som::jsonGet(o, k);
  };
  w("# TomSpecs SOM defect tools, the document side \xE2\x80\x94 "
    "corpus/defect_criteria_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef cs = g(e, "criteria");
    for (std::size_t k = 0; k < som::jsonArrayLen(cs); k++) {
      som::JsonRef x = som::jsonArrayAt(cs, k);
      const som::JsonRef o = g(x, "origin");
      w("CRITERION\t" + cj::dart(g(x, "document")) + "\t" +
        cj::dart(g(x, "sectionId")) + "\t" + cj::dart(g(x, "kind")) + "\t" +
        cj::dart(g(x, "itemId")) + "\t" +
        (cj::isNull(o) ? std::string("-") : cj::dart(o)));
    }
    const std::vector<std::string> cl = cj::strList(g(e, "clarifications"));
    std::string joined;
    for (std::size_t k = 0; k < cl.size(); k++)
      joined += (k == 0 ? "" : ",") + cl[k];
    w("CLARIFICATIONS\t" + (cl.empty() ? std::string("-") : joined));
  }
  return b;
}

} // namespace defect_criteria

/* Replays the cases of `table` with `run` against their `expect`, then checks
 * the log `render` writes against `golden/<dir>/`. */
template <typename Run, typename Render>
static void mbReplayTable(Checker& c, const std::string& prefix,
                          const som::JsonRef& cases, Run run, Render render,
                          const std::string& dir, const char* update) {
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = prefix + "." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(run(cc));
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
  cj::checkLog(c, prefix, dir, render(cases, outcomes), update);
}

/* major_baseline_cases.json and clarification_cases.json. */
static void test_major_baseline(Checker& c) {
  som::JsonPtr file = read_json("major_baseline_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  mbReplayTable(
      c, "majorBaseline", som::jsonGet(file, "cases"),
      [&ctx](const som::JsonRef& cc) {
        return major_baseline::runCase(cc, ctx);
      },
      major_baseline::log, "major_baseline", "UPDATE_MAJOR_BASELINE");
  som::JsonPtr clar = read_json("clarification_cases.json");
  mbReplayTable(
      c, "clarification", som::jsonGet(clar, "cases"),
      [&ctx](const som::JsonRef& cc) {
        return clarification::runCase(cc, ctx);
      },
      clarification::log, "clarification", "UPDATE_CLARIFICATION");
}

/* defect_criteria_cases.json. */
static void test_defect_criteria(Checker& c) {
  som::JsonPtr file = read_json("defect_criteria_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  const std::string document = som::jsonStrOr(file, "document");
  mbReplayTable(
      c, "defectCriteria", som::jsonGet(file, "cases"),
      [&ctx, &document](const som::JsonRef& cc) {
        return defect_criteria::runCase(cc, ctx, document);
      },
      defect_criteria::log, "defect_criteria", "UPDATE_DEFECT_CRITERIA");
}
