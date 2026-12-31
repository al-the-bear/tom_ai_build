/* The document-set part of the conformance suite (`tom_specs_model_rules.md`
 * §9.7), included by tests/conformance.cpp after conformance_links.hpp: the
 * set, its report and the global rename (`document_set_cases.json`),
 * deriveFields (`derive_cases.json`), prefill and backfill
 * (`prefill_cases.json`, `backfill_cases.json`). A port of the C runner's
 * conformance_document_set.h (the Rust runner's
 * conformance_document_set/mod.rs, the Go runner's
 * conformance_document_set_test.go).
 *
 * Uses the helpers of conformance.cpp and conformance_links.hpp (Checker,
 * read_json, json_canon, json_text, doc_from_state, lk_finding_pairs). */

/* ---- reading the tables ---------------------------------------------------
 */

/* The real model (11 MB), loaded once across the tables. */
static const som::SpecModel& ds_real_model() {
  static std::unique_ptr<som::SpecModel> model = som::SpecModel::fromJson(
      read_json("../../tom_som_dart_v0/meta/spec_model.meta.json"));
  return *model;
}

/* The fixture model a table names (`links.meta.json` by default). */
static std::unique_ptr<som::SpecModel>
ds_table_model(const som::JsonRef& table) {
  std::string name = som::jsonStrOr(table, "model");
  if (name.empty())
    name = "links.meta.json";
  return som::SpecModel::fromJson(read_json(name));
}

/* A model given inline as JSON, or null. */
static std::unique_ptr<som::SpecModel> ds_model_from(const som::JsonRef& v) {
  if (v == nullptr || v->type != som::JsonType::Object)
    return nullptr;
  return som::SpecModel::fromJson(v);
}

/* The model a case runs against: an inline one, the real one for a case
 * marked `som`, or the fixture. */
static const som::SpecModel& ds_model_of(const som::SpecModel& fixture,
                                         const som::SpecModel* inlineModel,
                                         const som::JsonRef& cc) {
  if (inlineModel != nullptr)
    return *inlineModel;
  if (som::jsonStrOr(cc, "model") == "som")
    return ds_real_model();
  return fixture;
}

/* The document a generic state decodes to. */
static som::SpecDocument ds_state_document(const som::JsonRef& state) {
  return doc_from_state(som::documentJsonFromJson(state));
}

/* The documents of a case, `[[name, state], ...]`. */
static std::vector<som::SpecNamedDocument>
ds_documents(const som::JsonRef& entries) {
  std::vector<som::SpecNamedDocument> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(entries); i++) {
    const som::JsonRef pair = som::jsonArrayAt(entries, i);
    const std::string* name = som::jsonAsStr(som::jsonArrayAt(pair, 0));
    if (name == nullptr)
      continue;
    out.emplace_back(*name, ds_state_document(som::jsonArrayAt(pair, 1)));
  }
  return out;
}

/* The case's `pairs` list, unset when it has none. */
static std::optional<std::vector<std::string>>
ds_case_pairs(const som::JsonRef& cc) {
  const som::JsonRef p = som::jsonGet(cc, "pairs");
  if (p == nullptr || p->type != som::JsonType::Array)
    return std::nullopt;
  std::vector<std::string> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(p); i++) {
    const som::JsonRef x = som::jsonArrayAt(p, i);
    const std::string* s = som::jsonAsStr(x);
    out.push_back(s != nullptr ? *s : json_text(x));
  }
  return out;
}

static std::vector<std::string> ds_intent(const som::JsonRef& cc) {
  std::vector<std::string> out;
  const som::JsonRef v = som::jsonGet(cc, "intent");
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++) {
    if (const std::string* s = som::jsonAsStr(som::jsonArrayAt(v, i)))
      out.push_back(*s);
  }
  return out;
}

static std::size_t ds_len(const som::JsonRef& v) {
  return v != nullptr && v->type == som::JsonType::Array ? v->array.size() : 0;
}

static bool ds_json_eq(const som::JsonRef& a, const som::JsonRef& b) {
  return json_canon(a) == json_canon(b);
}

static bool ds_is_true(const som::JsonRef& v) {
  return v != nullptr && v->type == som::JsonType::Bool && v->boolean;
}

static std::string ds_strs(const std::vector<std::string>& v) {
  std::string b = "[";
  for (std::size_t i = 0; i < v.size(); i++) {
    if (i > 0)
      b += ",";
    b += som::jsonEncodeStr(v[i]);
  }
  return b + "]";
}

/* Where `got` first differs from `want`, for a failure's detail. */
static std::string ds_first_difference(const som::JsonRef& got,
                                       const som::JsonRef& want,
                                       const std::string& at) {
  const bool gObj = got != nullptr && got->type == som::JsonType::Object;
  const bool wObj = want != nullptr && want->type == som::JsonType::Object;
  if (gObj && wObj) {
    for (const auto& kv : want->object) {
      const som::JsonRef g = som::jsonGet(got, kv.first);
      bool present = false;
      for (const auto& gk : got->object) {
        if (gk.first == kv.first)
          present = true;
      }
      if (!present)
        return at + "." + kv.first + " missing";
      if (!ds_json_eq(g, kv.second)) {
        return ds_first_difference(g, kv.second, at + "." + kv.first);
      }
    }
    for (const auto& gk : got->object) {
      bool present = false;
      for (const auto& kv : want->object) {
        if (gk.first == kv.first)
          present = true;
      }
      if (!present)
        return at + "." + gk.first + " unexpected";
    }
    return at + " differs";
  }
  const bool gArr = got != nullptr && got->type == som::JsonType::Array;
  const bool wArr = want != nullptr && want->type == som::JsonType::Array;
  if (gArr && wArr && got->array.size() == want->array.size()) {
    for (std::size_t i = 0; i < got->array.size(); i++) {
      if (!ds_json_eq(got->array[i], want->array[i])) {
        return ds_first_difference(got->array[i], want->array[i],
                                   at + "[" + std::to_string(i) + "]");
      }
    }
    return at + " differs";
  }
  return at + ": got " + json_text(got).substr(0, 600) + " want " +
         json_text(want).substr(0, 600);
}

/* Compares one case's output (JSON text) with its expectation; an exception is
 * a failure (the reference runtimes raise). */
template <typename Fn>
static void ds_check_case(Checker& c, const std::string& name, Fn run,
                          const som::JsonRef& expect) {
  std::string text;
  try {
    text = run();
  } catch (const std::exception& e) {
    c.check(name, false, std::string("threw ") + e.what());
    return;
  }
  std::string err;
  const som::JsonPtr got = som::jsonParse(text, &err);
  if (got == nullptr) {
    c.check(name, false, "unparsable output: " + err);
    return;
  }
  const som::JsonRef want =
      expect != nullptr ? expect : som::jsonParse("null", &err);
  if (ds_json_eq(got, want)) {
    c.check(name, true, "");
  } else {
    c.check(name, false, ds_first_difference(got, want, "$"));
  }
}

/* ---- the set --------------------------------------------------------------
 */

static std::string ds_construction_case(const som::SpecModel& model,
                                        const som::JsonRef& cc) {
  std::vector<som::SpecNamedDocument> docs =
      ds_documents(som::jsonGet(cc, "documents"));
  try {
    const som::SpecDocumentSet s =
        som::jsonBoolOr(cc, "fragments")
            ? som::SpecDocumentSet::fromFragments(model, std::move(docs))
            : som::SpecDocumentSet(model, std::move(docs));
    std::string b =
        "{\"blueprintRoot\":" + (s.blueprintRoot().empty()
                                     ? std::string("null")
                                     : som::jsonEncodeStr(s.blueprintRoot()));
    b += ",\"names\":" + ds_strs(s.names()) +
         ",\"roots\":" + ds_strs(s.roots()) +
         ",\"missingRoots\":" + ds_strs(s.missingRoots()) + ",\"pairs\":[";
    for (std::size_t i = 0; i < s.pairs().size(); i++) {
      if (i > 0)
        b += ",";
      b += s.pairs()[i].toJson();
    }
    return b + "]}";
  } catch (const som::SpecDocumentSetError& e) {
    return "{\"refused\":" + e.toJson() + "}";
  }
}

static std::string ds_report_case(const som::SpecModel& model,
                                  const som::JsonRef& cc) {
  const som::SpecDocumentSet s(model,
                               ds_documents(som::jsonGet(cc, "documents")));
  return som::syncReport(s, ds_case_pairs(cc)).toJson();
}

static std::string ds_rename_case(const som::SpecModel& model,
                                  const som::JsonRef& cc) {
  som::SpecDocumentSet s(model, ds_documents(som::jsonGet(cc, "documents")));
  std::vector<som::SpecRenameChange> changes;
  try {
    changes =
        som::renameId(s, som::jsonStrOr(cc, "from"), som::jsonStrOr(cc, "to"));
  } catch (const som::SpecRenameError& e) {
    return "{\"refused\":" + ds_strs(e.documents) + "}";
  }
  const som::SpecSyncReport after = som::syncReport(s);
  std::size_t n = 0;
  for (const som::SpecSyncFinding& f : after.findings) {
    if (!f.isInfo())
      n++;
  }
  std::string b = "{\"changes\":[";
  for (std::size_t i = 0; i < changes.size(); i++) {
    if (i > 0)
      b += ",";
    b += changes[i].toJson();
  }
  return b + "],\"cleanAfter\":" + (after.clean() ? "true" : "false") +
         ",\"findingsAfter\":" + std::to_string(n) + "}";
}

/* Every token a document-set expectation shows (the Dart test's
 * `_setTokens`). */
static std::set<std::string> ds_set_tokens(const som::JsonRef& e) {
  std::set<std::string> out;
  if (e == nullptr)
    return out;
  const som::JsonRef refused = som::jsonGet(e, "refused");
  if (refused != nullptr && refused->type == som::JsonType::Object) {
    out.insert(som::jsonStrOr(refused, "refusal"));
  }
  if (refused != nullptr && refused->type == som::JsonType::Array)
    out.insert("refused");
  const som::JsonRef pairs = som::jsonGet(e, "pairs");
  if (pairs != nullptr && pairs->type != som::JsonType::Null &&
      refused == nullptr) {
    out.insert("built");
    if (ds_len(som::jsonGet(e, "missingRoots")) > 0)
      out.insert("missingRoots");
  }
  const som::JsonRef findings = som::jsonGet(e, "findings");
  if (findings != nullptr && findings->type == som::JsonType::Array) {
    if (ds_is_true(som::jsonGet(e, "clean")))
      out.insert("clean");
    if (ds_len(som::jsonGet(e, "notStarted")) > 0)
      out.insert("notStarted");
    if (ds_len(som::jsonGet(e, "notStartedPairs")) > 0)
      out.insert("notStartedPairs");
    for (const som::JsonPtr& f : findings->array) {
      out.insert(som::jsonStrOr(f, "code"));
      out.insert(som::jsonStrOr(f, "resolution"));
    }
    const som::JsonRef docs = som::jsonGet(e, "documentFindings");
    for (std::size_t i = 0; i < ds_len(docs); i++) {
      const som::JsonRef errors =
          som::jsonArrayAt(som::jsonArrayAt(docs, i), 1);
      for (std::size_t k = 0; k < ds_len(errors); k++) {
        out.insert(som::jsonStrOr(som::jsonArrayAt(errors, k), "code"));
      }
    }
  }
  if (ds_len(som::jsonGet(e, "changes")) > 0)
    out.insert("renamed");
  return out;
}

static void test_document_set(Checker& c) {
  const som::JsonPtr table = read_json("document_set_cases.json");
  const std::unique_ptr<som::SpecModel> fixture = ds_table_model(table);
  const char* const groups[3] = {"construction", "reports", "renames"};
  for (int g = 0; g < 3; g++) {
    const std::string group = groups[g];
    const som::JsonRef cases = som::jsonGet(table, group);
    for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
      const som::JsonRef cc = som::jsonArrayAt(cases, i);
      const std::string caseName = som::jsonStrOr(cc, "name");
      const std::string name = "set." + group + "[" + caseName + "]";
      std::unique_ptr<som::SpecModel> inlineModel;
      if (g == 0) {
        inlineModel = ds_model_from(som::jsonGet(cc, "meta"));
      } else if (g == 1) {
        inlineModel = ds_model_from(som::jsonGet(cc, "inline"));
      }
      const som::SpecModel& model =
          g == 2 ? *fixture
                 : (g == 0 ? (inlineModel ? *inlineModel : *fixture)
                           : ds_model_of(*fixture, inlineModel.get(), cc));
      ds_check_case(
          c, name,
          [&]() {
            if (g == 0)
              return ds_construction_case(model, cc);
            if (g == 1)
              return ds_report_case(model, cc);
            return ds_rename_case(model, cc);
          },
          som::jsonGet(cc, "expect"));
      const std::set<std::string> shown =
          ds_set_tokens(som::jsonGet(cc, "expect"));
      for (const std::string& token : ds_intent(cc)) {
        c.check("set." + group + ".intent[" + caseName + ": " + token + "]",
                shown.count(token) != 0, "");
      }
    }
  }

  // DSC4: the real model pairs every synced class.
  try {
    const som::SpecDocumentSet real(ds_real_model());
    c.check("set.DSC4.blueprintRoot",
            real.blueprintRoot() == "D00SolutionBlueprint",
            real.blueprintRoot());
    c.check("set.DSC4.pairs", real.pairs().size() == 133,
            std::to_string(real.pairs().size()));
  } catch (const som::SpecDocumentSetError& e) {
    c.check("set.DSC4.blueprintRoot", false, e.what());
    c.check("set.DSC4.pairs", false, e.what());
  }
}

/* ---- deriveFields ---------------------------------------------------------
 */

static std::string ds_derive_case(const som::SpecModel& model,
                                  const som::JsonRef& cc) {
  som::SpecDocument doc = ds_state_document(som::jsonGet(cc, "state"));
  som::SpecDeriveOptions options;
  options.marked = som::jsonAsBool(som::jsonGet(cc, "marked")).value_or(true);
  options.author = som::jsonStrOr(cc, "author");
  options.at = som::jsonStrOr(cc, "at");
  options.dryRun = som::jsonBoolOr(cc, "dryRun");
  options.proposeUnbackedRows =
      som::jsonAsBool(som::jsonGet(cc, "proposeUnbackedRows")).value_or(true);
  std::optional<som::SpecDocument> baseline;
  if (som::jsonGet(cc, "baseline") != nullptr) {
    baseline = ds_state_document(som::jsonGet(cc, "baseline"));
    options.baseline = &*baseline;
  }
  if (const som::JsonRef scope = som::jsonGet(cc, "scope"); scope != nullptr) {
    std::vector<std::string> paths;
    for (std::size_t i = 0; i < ds_len(scope); i++) {
      if (const std::string* sp = som::jsonAsStr(som::jsonArrayAt(scope, i))) {
        paths.push_back(*sp);
      }
    }
    options.scope = paths;
  }
  const som::SpecDeriveResult first = som::deriveFields(model, doc, options);
  const som::SpecDeriveResult second = som::deriveFields(model, doc, options);
  // The first run's result is read after the second, as the reference runners
  // read it (the same document unless it is a dry run).
  const std::string firstJson = first.toJson(doc);
  const som::SpecDocument& written = second.written(doc);
  const std::vector<som::SpecValidationError> after =
      som::validateDocument(model, written);
  return "{\"first\":" + firstJson + ",\"second\":" + second.toJson(doc) +
         ",\"findingsAfter\":" + lk_finding_pairs(after) +
         ",\"given\":" + som::specDocumentStoresJson(doc) + "}";
}

/* Whether the intent `token` holds for the case's expectation; unset for an
 * unknown token. */
static std::optional<bool> ds_derive_intent_holds(const std::string& token,
                                                  const som::JsonRef& cc) {
  const som::JsonRef e = som::jsonGet(cc, "expect");
  const som::JsonRef first = som::jsonGet(e, "first");
  if (e == nullptr || first == nullptr)
    return std::nullopt;
  const som::JsonRef changes = som::jsonGet(first, "changes");
  auto unresolved = [&](const std::string& code) {
    const som::JsonRef u = som::jsonGet(first, "unresolved");
    for (std::size_t i = 0; i < ds_len(u); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(u, i), "code") == code)
        return true;
    }
    return false;
  };
  if (token == "nothing")
    return ds_len(changes) == 0;
  if (token == "step1" || token == "step2" || token == "step3") {
    const long long want = token[4] - '0';
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      if (som::jsonAsI64(som::jsonGet(som::jsonArrayAt(changes, i), "step")) ==
          want) {
        return true;
      }
    }
    return false;
  }
  if (token == "rowAdded" || token == "rowRemoved") {
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(changes, i), "kind") == token)
        return true;
    }
    return false;
  }
  if (token == "marked") {
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(changes, i), "new").find('{') !=
          std::string::npos) {
        return true;
      }
    }
    return false;
  }
  if (token == "clean")
    return ds_len(som::jsonGet(e, "findingsAfter")) == 0;
  if (token == "idempotent") {
    const som::JsonRef second = som::jsonGet(e, "second");
    if (second == nullptr)
      return std::nullopt;
    return ds_len(som::jsonGet(second, "changes")) == 0 &&
           ds_json_eq(som::jsonGet(second, "document"),
                      som::jsonGet(first, "document"));
  }
  if (token == "unchanged") {
    return ds_json_eq(som::jsonGet(e, "given"), som::jsonGet(cc, "state"));
  }
  if (token == "inverseMissing") {
    const som::JsonRef after = som::jsonGet(e, "findingsAfter");
    for (std::size_t i = 0; i < ds_len(after); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(after, i), "code") ==
          "inverseMissing") {
        return true;
      }
    }
    return false;
  }
  if (token == "storedIds") {
    // Every row the run added stores an id no position can mean (not
    // `<prefix><number>`).
    const som::JsonRef lists =
        som::jsonGet(som::jsonGet(first, "document"), "lists");
    static const std::regex kPositional(R"(-[0-9]+$)");
    bool any = false;
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      const som::JsonRef x = som::jsonArrayAt(changes, i);
      if (som::jsonStrOr(x, "kind") != "rowAdded")
        continue;
      any = true;
      const std::string path = som::jsonStrOr(x, "path");
      const std::string list = path.substr(0, path.rfind('-'));
      const std::string* id = som::jsonAsStr(
          som::jsonGet(som::jsonGet(som::jsonGet(lists, list), "ids"), path));
      if (id == nullptr || std::regex_search(*id, kPositional))
        return false;
    }
    return any;
  }
  if (token == "unmarkable" || token == "derivedLookupMiss" ||
      token == "derivedValueUnbacked" || token == "missingRequiredField") {
    return unresolved(token);
  }
  if (token == "sameAsMismatch") {
    const som::JsonRef after = som::jsonGet(e, "findingsAfter");
    for (std::size_t i = 0; i < ds_len(after); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(after, i), "code") ==
          "sameAsMismatch") {
        return true;
      }
    }
    return false;
  }
  if (token == "inScope") {
    const som::JsonRef scope = som::jsonGet(cc, "scope");
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      const std::string p =
          som::jsonStrOr(som::jsonArrayAt(changes, i), "path");
      bool in = false;
      for (std::size_t k = 0; k < ds_len(scope) && !in; k++) {
        const std::string* sp = som::jsonAsStr(som::jsonArrayAt(scope, k));
        in = sp != nullptr && (p == *sp || p.rfind(*sp + "/", 0) == 0);
      }
      if (!in)
        return false;
    }
    return true;
  }
  if (token == "precise") {
    // No new value with a run of four 0s or 9s inside a decimal fraction
    // (`\d\.\d*(0000|9999)\d`).
    static const std::regex kImprecise(R"(\d\.\d*(0000|9999)\d)");
    if (ds_len(changes) == 0)
      return false;
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      if (std::regex_search(som::jsonStrOr(som::jsonArrayAt(changes, i), "new"),
                            kImprecise)) {
        return false;
      }
    }
    return true;
  }
  return std::nullopt;
}

static const char* ds_intent_detail(bool known) {
  return known ? "does not hold" : "unknown intent token";
}

static void test_derive_fields(Checker& c) {
  const som::JsonPtr table = read_json("derive_cases.json");
  const std::unique_ptr<som::SpecModel> model = ds_table_model(table);
  const som::JsonRef cases = som::jsonGet(table, "cases");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = som::jsonStrOr(cc, "name");
    ds_check_case(
        c, "derive[" + name + "]", [&]() { return ds_derive_case(*model, cc); },
        som::jsonGet(cc, "expect"));
    for (const std::string& token : ds_intent(cc)) {
      const std::optional<bool> holds = ds_derive_intent_holds(token, cc);
      c.check("derive.intent[" + name + ": " + token + "]", holds == true,
              ds_intent_detail(holds.has_value()));
    }
  }
}

/* ---- prefill and backfill -------------------------------------------------
 */

static std::string ds_prefill_case(const som::SpecModel& model,
                                   const som::JsonRef& cc) {
  som::SpecDocumentSet s(model, ds_documents(som::jsonGet(cc, "documents")));
  som::SpecPrefillOptions options;
  options.name = som::jsonStrOr(cc, "name_");
  options.date = som::jsonStrOr(cc, "date");
  options.pairs = ds_case_pairs(cc);
  auto run = [&]() -> std::string {
    try {
      return som::prefill(s, som::jsonStrOr(cc, "root"), options).toJson();
    } catch (const som::SpecPrefillError& e) {
      return std::string("{\"refused\":") +
             som::jsonEncodeStr(som::specPrefillErrorCodeName(e.code)) + "}";
    }
  };
  const std::string first = run();
  const std::string second = run();
  const som::SpecSyncReport after = som::syncReport(s);
  return "{\"first\":" + first + ",\"second\":" + second +
         ",\"reportAfter\":{\"countsByCode\":" + after.countsByCodeJson() +
         ",\"notStartedPairs\":" + ds_strs(after.notStartedPairs) + "}}";
}

static std::optional<bool> ds_prefill_intent_holds(const std::string& token,
                                                   const som::JsonRef& cc) {
  const som::JsonRef e = som::jsonGet(cc, "expect");
  const som::JsonRef first = som::jsonGet(e, "first");
  const som::JsonRef second = som::jsonGet(e, "second");
  if (e == nullptr || first == nullptr || second == nullptr)
    return std::nullopt;
  if (token == "created")
    return ds_is_true(som::jsonGet(first, "created"));
  if (token == "filled")
    return ds_len(som::jsonGet(first, "filledPairs")) > 0;
  if (token == "skipped")
    return ds_len(som::jsonGet(first, "skippedPairs")) > 0;
  if (token == "derived") {
    return ds_len(som::jsonGet(som::jsonGet(first, "derived"), "changes")) > 0;
  }
  if (token == "idempotent") {
    return ds_len(som::jsonGet(second, "filledPairs")) == 0 &&
           ds_len(som::jsonGet(som::jsonGet(second, "derived"), "changes")) ==
               0 &&
           ds_json_eq(som::jsonGet(second, "document"),
                      som::jsonGet(first, "document"));
  }
  if (token == "agrees") {
    const som::JsonRef counts =
        som::jsonGet(som::jsonGet(e, "reportAfter"), "countsByCode");
    for (std::size_t i = 0; i < ds_len(counts); i++) {
      const std::string* k =
          som::jsonAsStr(som::jsonArrayAt(som::jsonArrayAt(counts, i), 0));
      if (k != nullptr && k->rfind("shared", 0) == 0)
        return false;
    }
    return true;
  }
  if (token == "noBlueprint" || token == "unknownRoot") {
    const std::string* r = som::jsonAsStr(som::jsonGet(first, "refused"));
    return r != nullptr && *r == token;
  }
  return std::nullopt;
}

static std::string ds_backfill_case(const som::SpecModel& model,
                                    const som::JsonRef& cc) {
  som::SpecDocumentSet s(model, ds_documents(som::jsonGet(cc, "documents")));
  som::SpecBackfillOptions options;
  options.pairs = ds_case_pairs(cc);
  options.path = som::jsonStrOr(cc, "path");
  options.dryRun = som::jsonBoolOr(cc, "dryRun");
  options.author = som::jsonStrOr(cc, "author");
  options.date = som::jsonStrOr(cc, "date");
  auto run = [&]() -> std::string {
    try {
      return som::backfill(s, options).toJson();
    } catch (const som::SpecBackfillError& e) {
      return "{\"refused\":" + e.toJson() + "}";
    }
  };
  const std::string first = run();
  const std::string second = run();
  const som::SpecSyncReport after = som::syncReport(s);
  std::string given = "[";
  const std::vector<std::string> names = s.names();
  for (std::size_t i = 0; i < names.size(); i++) {
    if (i > 0)
      given += ",";
    const som::SpecDocument* d = s.get(names[i]);
    given +=
        "[" + som::jsonEncodeStr(names[i]) + "," +
        (d != nullptr ? som::specDocumentStoresJson(*d) : std::string("null")) +
        "]";
  }
  given += "]";
  return "{\"first\":" + first + ",\"second\":" + second +
         ",\"reportAfter\":{\"countsByCode\":" + after.countsByCodeJson() +
         ",\"clean\":" + (after.clean() ? "true" : "false") +
         "},\"given\":" + given + "}";
}

static const char* const kDsHolder = "BLU/acceptance/criteria/CRIT-ITEM-LST";
static const char* const kDsCopy = "BLU/criteriaSummary/criteria/CRIT-ITEM-LST";
static const char* const kDsUamSummary =
    "SBP/qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria";
static const char* const kDsUamFeatures =
    "SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/"
    "featurePriorityRegister";
static const char* const kDsUamMatrix =
    "SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/"
    "featureStageMatrix";

/* The Blueprint's state after a backfill case: the `given` entry whose name
 * holds `.sbp.`, or null. */
static som::JsonRef ds_given_blueprint(const som::JsonRef& e) {
  const som::JsonRef given = som::jsonGet(e, "given");
  for (std::size_t i = 0; i < ds_len(given); i++) {
    const som::JsonRef g = som::jsonArrayAt(given, i);
    const std::string* name = som::jsonAsStr(som::jsonArrayAt(g, 0));
    if (name != nullptr && name->find(".sbp.") != std::string::npos) {
      return som::jsonArrayAt(g, 1);
    }
  }
  return nullptr;
}

/* The Blueprint after the case (the Dart test's `_blueprintPositional`):
 * every list numbered `<list>-1 ... <list>-n` with its counter at n, and its
 * YAML reading back as itself. */
static bool ds_blueprint_positional(const som::JsonRef& e) {
  const som::JsonRef bp = ds_given_blueprint(e);
  if (bp == nullptr)
    return false;
  const som::JsonRef lists = som::jsonGet(bp, "lists");
  if (lists != nullptr && lists->type == som::JsonType::Object) {
    for (const auto& kv : lists->object) {
      const som::JsonRef items = som::jsonGet(kv.second, "items");
      const std::optional<long long> seq =
          som::jsonAsI64(som::jsonGet(kv.second, "seq"));
      if (!seq || *seq != static_cast<long long>(ds_len(items)))
        return false;
      for (std::size_t i = 0; i < ds_len(items); i++) {
        const std::string* item = som::jsonAsStr(som::jsonArrayAt(items, i));
        if (item == nullptr || *item != kv.first + "-" + std::to_string(i + 1))
          return false;
      }
    }
  }
  const som::SpecDocument doc = ds_state_document(bp);
  std::string err;
  const std::unique_ptr<som::SomMetaTree> tree =
      som::somBuildMetaTree(ds_real_model(), "D00SolutionBlueprint", &err);
  if (tree == nullptr)
    return false;
  const std::optional<std::string> yaml =
      som::encodeYaml(doc, *tree, "1.0", &err);
  if (!yaml)
    return false;
  som::SpecYamlContents again;
  if (!som::decodeYaml(*yaml, *tree, &again, &err))
    return false;
  return som::specDocumentStoresJson(again.document) ==
         som::specDocumentStoresJson(doc);
}

/* The fixture Blueprint's acceptance criteria copy holds its holder's ids, in
 * its order (the Dart test's `_copyInHolderOrder`): the given document named
 * exactly `blueprint`. */
static bool ds_copy_in_holder_order(const som::JsonRef& e) {
  som::JsonRef bp = nullptr;
  const som::JsonRef given = som::jsonGet(e, "given");
  for (std::size_t i = 0; i < ds_len(given) && bp == nullptr; i++) {
    const som::JsonRef g = som::jsonArrayAt(given, i);
    const std::string* name = som::jsonAsStr(som::jsonArrayAt(g, 0));
    if (name != nullptr && *name == "blueprint")
      bp = som::jsonArrayAt(g, 1);
  }
  if (bp == nullptr)
    return false;
  const som::JsonRef lists = som::jsonGet(bp, "lists");
  auto ids = [&](const std::string& list) {
    std::vector<std::string> out;
    const som::JsonRef spec = som::jsonGet(lists, list);
    if (spec == nullptr)
      return out;
    const som::JsonRef stored = som::jsonGet(spec, "ids");
    const som::JsonRef items = som::jsonGet(spec, "items");
    for (std::size_t i = 0; i < ds_len(items); i++) {
      const std::string* item = som::jsonAsStr(som::jsonArrayAt(items, i));
      const std::string* id = item != nullptr
                                  ? som::jsonAsStr(som::jsonGet(stored, *item))
                                  : nullptr;
      out.push_back(id != nullptr ? *id : std::string("null"));
    }
    return out;
  };
  const std::vector<std::string> holder = ids(kDsHolder);
  return !holder.empty() && ids(kDsCopy) == holder;
}

/* Every feature-stage matrix entry of the real model's Blueprint carries the
 * target stage of the feature it names (the Dart test's `_stagesDerived`). */
static bool ds_stages_derived(const som::JsonRef& e) {
  const som::JsonRef bp = ds_given_blueprint(e);
  if (bp == nullptr)
    return false;
  const som::SpecDocument doc = ds_state_document(bp);
  std::map<std::string, std::string> stageOf;
  for (const std::string& f :
       doc.listItems(std::string(kDsUamFeatures) + "/FPE-ITEM-LST")) {
    stageOf[doc.itemSectionId(f)] = doc.formField(f + "/FESTAS", "targetStage");
  }
  const std::vector<std::string> rows =
      doc.listItems(std::string(kDsUamMatrix) + "/FSM-ITEM-LST");
  if (rows.empty())
    return false;
  for (const std::string& r : rows) {
    const std::string stage = doc.formField(r + "/content", "stage");
    const auto it = stageOf.find(doc.formField(r + "/content", "featureId"));
    if (stage.empty() || it == stageOf.end() || stage != it->second)
      return false;
  }
  return true;
}

/* The real model's acceptance-criteria summary keeps the texts it was given:
 * each criterion's first three words, in reversed order (the Dart test's
 * `_summaryKept`). */
static bool ds_summary_kept(const som::JsonRef& e) {
  const som::JsonRef bp = ds_given_blueprint(e);
  if (bp == nullptr)
    return false;
  const som::SpecDocument doc = ds_state_document(bp);
  std::vector<std::string> got;
  for (const std::string& i :
       doc.listItems(std::string(kDsUamSummary) + "/ACSUM-ITEM-LST")) {
    const std::string* s = doc.formFieldOpt(i + "/content", "summary");
    got.push_back(s != nullptr ? *s : std::string("\x01unset"));
  }
  const std::vector<std::string> want{"No administrator locks",
                                      "An auditor answers", "A tenant is"};
  return got == want;
}

/* The document of a backfill case's `expect.given` whose name holds `part`,
 * or null. */
static som::JsonRef ds_given_named(const som::JsonRef& e,
                                   const std::string& part) {
  const som::JsonRef given = som::jsonGet(e, "given");
  for (std::size_t i = 0; i < ds_len(given); i++) {
    const som::JsonRef g = som::jsonArrayAt(given, i);
    const std::string* name = som::jsonAsStr(som::jsonArrayAt(g, 0));
    if (name != nullptr && name->find(part) != std::string::npos) {
      return som::jsonArrayAt(g, 1);
    }
  }
  return nullptr;
}

/* A form field of a document's stores JSON, "" when unset. */
static std::string ds_store_form(const som::JsonRef& doc,
                                 const std::string& path,
                                 const std::string& field) {
  const std::string* v = som::jsonAsStr(
      som::jsonGet(som::jsonGet(som::jsonGet(doc, "forms"), path), field));
  return v != nullptr ? *v : std::string();
}

static std::optional<bool> ds_backfill_intent_holds(const std::string& token,
                                                    const som::JsonRef& cc) {
  const som::JsonRef e = som::jsonGet(cc, "expect");
  const som::JsonRef first = som::jsonGet(e, "first");
  const som::JsonRef second = som::jsonGet(e, "second");
  if (e == nullptr || first == nullptr || second == nullptr)
    return std::nullopt;
  const som::JsonRef changes = som::jsonGet(first, "changes");
  const som::JsonRef left = som::jsonGet(first, "left");
  auto anyIn = [](const som::JsonRef& list, const std::string& key,
                  const std::string& want) {
    for (std::size_t i = 0; i < ds_len(list); i++) {
      if (som::jsonStrOr(som::jsonArrayAt(list, i), key) == want)
        return true;
    }
    return false;
  };
  if (token == "nothing") {
    return som::jsonGet(first, "refused") == nullptr && ds_len(changes) == 0;
  }
  if (token == "value" || token == "elementAdded" ||
      token == "elementRemoved" || token == "revision" || token == "derived") {
    return anyIn(changes, "kind", token);
  }
  if (token == "heldHere" || token == "mayBeAdded" || token == "agent") {
    return anyIn(left, "reason", token);
  }
  if (token == "setHasMarks") {
    const som::JsonRef r = som::jsonGet(first, "refused");
    return r != nullptr && som::jsonStrOr(r, "code") == "setHasMarks" &&
           ds_len(som::jsonGet(r, "places")) > 0;
  }
  if (token == "idempotent")
    return ds_len(som::jsonGet(second, "changes")) == 0;
  if (token == "unchanged") {
    return ds_json_eq(som::jsonGet(e, "given"), som::jsonGet(cc, "documents"));
  }
  if (token == "cleanAfter") {
    return ds_is_true(som::jsonGet(som::jsonGet(e, "reportAfter"), "clean"));
  }
  if (token == "within") {
    const som::JsonRef within = som::jsonGet(cc, "within");
    if (ds_len(changes) == 0)
      return false;
    for (std::size_t i = 0; i < ds_len(changes); i++) {
      const std::string p =
          som::jsonStrOr(som::jsonArrayAt(changes, i), "path");
      bool in = false;
      for (std::size_t k = 0; k < ds_len(within) && !in; k++) {
        const std::string* w = som::jsonAsStr(som::jsonArrayAt(within, k));
        in = w != nullptr && p.rfind(*w, 0) == 0;
      }
      if (!in)
        return false;
    }
    return true;
  }
  if (token == "authorKept") {
    // The Blueprint's revision entries: the newest names the author of the
    // oldest (the Dart test's `_revisionAuthors`).
    const som::JsonRef bp = ds_given_named(e, "blueprint");
    const som::JsonRef items = som::jsonGet(
        som::jsonGet(som::jsonGet(bp, "lists"), "BLU/RVENT-REVS-LST"), "items");
    const std::size_t n = ds_len(items);
    if (n == 0)
      return false;
    const std::string* a = som::jsonAsStr(som::jsonArrayAt(items, 0));
    const std::string* z = som::jsonAsStr(som::jsonArrayAt(items, n - 1));
    if (a == nullptr || z == nullptr)
      return false;
    return ds_store_form(bp, *a + "/content", "author") ==
           ds_store_form(bp, *z + "/content", "author");
  }
  if (token == "unbackedKept") {
    const som::JsonRef bp = ds_given_named(e, "blueprint");
    return ds_store_form(bp, "BLU/requirements/REQ-ITEM-LST-1/REQC",
                         "conflictsWith")
               .find("REQ-IMPORT") != std::string::npos;
  }
  if (token == "positional")
    return ds_blueprint_positional(e);
  if (token == "copyInHolderOrder")
    return ds_copy_in_holder_order(e);
  if (token == "stagesDerived")
    return ds_stages_derived(e);
  if (token == "summaryKept")
    return ds_summary_kept(e);
  return std::nullopt;
}

static void test_prefill_backfill(Checker& c) {
  const char* const labels[2] = {"prefill", "backfill"};
  const char* const files[2] = {"prefill_cases.json", "backfill_cases.json"};
  for (int g = 0; g < 2; g++) {
    const std::string label = labels[g];
    const som::JsonPtr table = read_json(files[g]);
    const std::unique_ptr<som::SpecModel> fixture = ds_table_model(table);
    const som::JsonRef cases = som::jsonGet(table, "cases");
    for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
      const som::JsonRef cc = som::jsonArrayAt(cases, i);
      const std::string name = som::jsonStrOr(cc, "name");
      const std::unique_ptr<som::SpecModel> inlineModel =
          ds_model_from(som::jsonGet(cc, "inline"));
      const som::SpecModel& model =
          g == 1 ? ds_model_of(*fixture, inlineModel.get(), cc) : *fixture;
      ds_check_case(
          c, label + "[" + name + "]",
          [&]() {
            return g == 0 ? ds_prefill_case(model, cc)
                          : ds_backfill_case(model, cc);
          },
          som::jsonGet(cc, "expect"));
      for (const std::string& token : ds_intent(cc)) {
        const std::optional<bool> h = g == 0
                                          ? ds_prefill_intent_holds(token, cc)
                                          : ds_backfill_intent_holds(token, cc);
        c.check(label + ".intent[" + name + ": " + token + "]", h == true,
                ds_intent_detail(h.has_value()));
      }
    }
  }
}
