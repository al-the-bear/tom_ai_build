/* The cross-product check tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
 * §9.7.1), included by tests/conformance.cpp: `sync_check_cases.json` over the
 * release tier's model and Blueprint and a second model version
 * (`sync_partner.meta.json`), replayed as the Dart reference
 * (`sync_check_case_runner.dart`) replays it: every case's outcome against
 * its `expect` (compact JSON, key order included), and the log —
 * `golden/sync_check/cpp.log` — against the committed file and byte for byte
 * against `golden/sync_check/dart.log`.
 *
 * `UPDATE_SYNC_CHECK=1` rewrites `cpp.log` from the outcomes. Uses rel::Ctx
 * (conformance_release.hpp). */

namespace syncck {

struct Models {
  rel::Ctx ctx;
  std::unique_ptr<som::SpecModel> partner;
  const som::SpecModel& model(const std::string& name) const {
    return name == "partner" ? *partner : *ctx.model;
  }
};

inline som::SpecDocument load(Models& m, const som::JsonRef& d) {
  const std::string* file = cj::strAt(d, "file");
  som::SpecDocument doc = file ? m.ctx.load(*file) : som::SpecDocument();
  som::JsonRef edits = som::jsonGet(d, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string path = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    if (op == "formField") {
      doc.setFormField(path, som::jsonStrOr(e, "field"),
                       som::jsonStrOr(e, "value"));
    } else if (op == "clear") {
      doc.removeValuesUnder(path);
    } else if (op == "addItem") {
      doc.addListItemWithSectionId(path, som::jsonStrOr(e, "sectionId"));
    } else if (op == "itemId") {
      doc.setItemSectionId(path, som::jsonStrOr(e, "value"));
    } else if (op == "changes") {
      doc.setChanges(path, cj::strList(som::jsonGet(e, "value")));
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

inline std::unique_ptr<som::SpecDocumentSet> set(Models& m,
                                                 const som::JsonRef& s) {
  std::vector<som::SpecNamedDocument> docs;
  som::JsonRef ds = som::jsonGet(s, "documents");
  for (std::size_t i = 0; i < som::jsonArrayLen(ds); i++) {
    som::JsonRef d = som::jsonArrayAt(ds, i);
    docs.emplace_back(som::jsonStrOr(d, "name"), load(m, d));
  }
  return std::make_unique<som::SpecDocumentSet>(
      m.model(som::jsonStrOr(s, "model")), std::move(docs));
}

inline std::string runCase(const som::JsonRef& c, Models& m) {
  som::JsonRef oursJson = som::jsonGet(c, "ours");
  std::unique_ptr<som::SpecDocumentSet> ourSet = set(m, oursJson);
  som::SpecSyncSide ours(som::jsonStrOr(oursJson, "product"), *ourSet);
  som::JsonRef partnerJson = som::jsonGet(c, "partner");
  std::unique_ptr<som::SpecDocumentSet> partnerSet;
  std::optional<som::SpecSyncSide> partner;
  if (!cj::isNull(partnerJson)) {
    partnerSet = set(m, partnerJson);
    partner.emplace(som::jsonStrOr(partnerJson, "product"), *partnerSet);
  }
  std::map<std::string, som::SpecSyncAgreed> agreed;
  som::JsonRef a = som::jsonGet(c, "agreed");
  if (a != nullptr) {
    for (const auto& kv : a->object) {
      som::SpecSyncAgreed x;
      x.document = load(m, som::jsonGet(kv.second, "document"));
      x.path = som::jsonStrOr(kv.second, "path");
      agreed.emplace(kv.first, std::move(x));
    }
  }
  std::optional<std::vector<std::string>> only;
  som::JsonRef o = som::jsonGet(c, "only");
  if (!cj::isNull(o))
    only = cj::strList(o);
  return som::syncCheck(ours, partner ? &*partner : nullptr,
                        som::jsonStrOr(c, "partnerProduct"), agreed, only)
      .toJson();
}

inline std::string joinList(const som::JsonRef& v) {
  std::string out;
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++)
    out += (i == 0 ? "" : ",") + cj::dart(som::jsonArrayAt(v, i));
  return out;
}

/* The log of every case, as `syncCheckLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM cross-product check \xE2\x80\x94 "
    "corpus/sync_check_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef sections = som::jsonGet(e, "sections");
    for (std::size_t k = 0; k < som::jsonArrayLen(sections); k++) {
      som::JsonRef s = som::jsonArrayAt(sections, k);
      w("SECTION\t" + cj::dart(som::jsonGet(s, "section")) + "\t" +
        cj::dart(som::jsonGet(s, "side")) + "\t" +
        cj::dart(som::jsonGet(s, "verdict")) + "\t" +
        cj::opt(som::jsonGet(s, "reason")));
      som::JsonRef entries = som::jsonGet(s, "entries");
      for (std::size_t j = 0; j < som::jsonArrayLen(entries); j++) {
        som::JsonRef x = som::jsonArrayAt(entries, j);
        w("ENTRY\t" + cj::esc(cj::dart(som::jsonGet(x, "path"))) + "\t" +
          cj::opt(som::jsonGet(x, "old")) + "\t" +
          cj::opt(som::jsonGet(x, "new")));
      }
      som::JsonRef nc = som::jsonGet(s, "notComparable");
      if (som::jsonArrayLen(nc) > 0)
        w("NOTCOMPARABLE\t" + cj::esc(joinList(nc)));
      som::JsonRef ours = som::jsonGet(s, "ourChangeItems");
      som::JsonRef theirs = som::jsonGet(s, "partnerChangeItems");
      if (som::jsonArrayLen(ours) > 0 || som::jsonArrayLen(theirs) > 0)
        w("ITEMS\t" +
          (som::jsonArrayLen(ours) == 0 ? std::string("-") : joinList(ours)) +
          "\t" +
          (som::jsonArrayLen(theirs) == 0 ? std::string("-")
                                          : joinList(theirs)));
    }
    w("CLEAN\t" + cj::dart(som::jsonGet(e, "clean")));
  }
  return b;
}

} // namespace syncck

/* The cross-product check tier: sync_check_cases.json. */
static void test_sync_check(Checker& c) {
  som::JsonPtr file = read_json("sync_check_cases.json");
  syncck::Models m;
  m.ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  m.partner = cj::loadModel(som::jsonStrOr(file, "partnerModel"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "sync_check." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(syncck::runCase(cc, m));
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
  cj::checkLog(c, "sync_check", "sync_check", syncck::log(cases, outcomes),
               "UPDATE_SYNC_CHECK");
}
