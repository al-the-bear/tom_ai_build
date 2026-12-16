/* The section-link part of the conformance suite (`tom_specs_model_rules.md`
 * §9.7), included by tests/conformance.cpp: the typed readers of the link
 * annotations and the place / filter grammar (`link_reader_cases.json` over
 * `links.meta.json`, with the LR and CO cases), and the link checks of one
 * document (`link_validation_cases.json`). The typed values and headlines
 * under review (the `typedCases` of `inline_mark_cases.json` /
 * `change_mark_cases.json`) run through run_annotation_cases with the
 * `validate` / `typedRead` ops below. A port of the C runner's
 * conformance_links.h (the Go conformance_links_test.go, the Rust
 * conformance_links/mod.rs).
 *
 * Uses the helpers of conformance.cpp (Checker, read_json, json_canon,
 * json_text_canon, byte_diff, doc_from_state, g_corpus_dir). */

/* ---- typed reads (the `typedRead` op) -------------------------------------
 */

/* The typed reading of the value at `path` / `field`: an enum by its name,
 * `int`, `double`, `num` and `bool` as numbers and booleans, null when the
 * text reads as nothing — with any inline mark rejected (its old value). JSON
 * text. */
static std::string lk_typed_read(const som::SpecModel& model,
                                 const som::SpecDocument& doc,
                                 const som::JsonRef& op) {
  const std::string path = som::jsonStrOr(op, "path");
  const std::string* field = som::jsonAsStr(som::jsonGet(op, "field"));
  const som::SpecReflection refl(model);
  const std::optional<som::SpecResolution> res = refl.resolve(path);
  const som::FormFieldSpec* spec = nullptr;
  if (field != nullptr && res && res->field != nullptr) {
    for (const som::FormFieldSpec& ff : res->field->formFields) {
      if (ff.name == *field)
        spec = &ff;
    }
  }
  const std::string* raw =
      field != nullptr ? doc.formFieldOpt(path, *field) : doc.contentOpt(path);
  std::string type;
  std::vector<std::string> values;
  if (spec != nullptr) {
    type = spec->type;
    values = spec->enumValues;
  } else if (res && res->field != nullptr) {
    type = res->field->type;
    values = res->field->enumValues;
  }
  const std::string text = raw != nullptr ? *raw : std::string();
  if (!values.empty()) {
    const std::optional<std::string> name = som::somParseEnumName(text, values);
    return name ? som::jsonEncodeStr(*name) : "null";
  }
  const std::string base = som::somScalarBase(type);
  if (base == "int") {
    const std::optional<long long> v = som::somParseInt(text);
    return v ? std::to_string(*v) : "null";
  }
  if (base == "double") {
    const std::optional<double> v = som::somParseDouble(text);
    return v ? som::somFormatDouble(*v) : "null";
  }
  if (base == "num") {
    const som::SomValue v = som::somParseNum(text);
    return v.isNull() ? "null" : som::somFormatNum(v);
  }
  if (base == "bool") {
    const std::optional<bool> v = som::somParseBool(text);
    return v ? (*v ? "true" : "false") : "null";
  }
  if (raw == nullptr)
    return "null";
  return som::jsonEncodeStr(som::somTypedReading(*raw));
}

/* The findings as `[{path, code}]`. JSON text. */
static std::string
lk_finding_pairs(const std::vector<som::SpecValidationError>& errs) {
  std::string b = "[";
  for (std::size_t i = 0; i < errs.size(); i++) {
    if (i > 0)
      b += ",";
    b += "{\"path\":" + som::jsonEncodeStr(errs[i].path) +
         ",\"code\":" + som::jsonEncodeStr(errs[i].code) + "}";
  }
  return b + "]";
}

/* The instance tier's findings as `[{path, code}]` (the `validate` op). */
static std::string lk_validate_pairs(const som::SpecModel& model,
                                     const som::SpecDocument& doc) {
  return lk_finding_pairs(som::validateDocument(model, doc));
}

/* ---- the section-link readers -------------------------------------------- */

/* What the readers return for `model`, as JSON text: every class sync, every
 * member link, every form-field qualifier, and the `@SameAs` bindings per
 * root. Classes by name, fields and form fields in declaration order (the Dart
 * test's `linkReadBack`). */
static std::string lk_read_back(const som::SpecModel& model) {
  std::vector<const som::SpecClass*> classes = model.classesInOrder();
  std::stable_sort(classes.begin(), classes.end(),
                   [](const som::SpecClass* a, const som::SpecClass* b) {
                     return a->name < b->name;
                   });
  std::string b = "{\"classes\":[";
  bool first = true;
  for (const som::SpecClass* cls : classes) {
    const std::optional<som::SpecSync> sync = cls->syncedWith();
    if (!sync)
      continue;
    if (!first)
      b += ",";
    first = false;
    b += "{\"class\":" + som::jsonEncodeStr(cls->name) +
         ",\"syncedWith\":" + sync->toJson() + "}";
  }
  b += "],\"fields\":[";
  first = true;
  for (const som::SpecClass* cls : classes) {
    for (const som::SpecField& f : cls->fields) {
      const auto sync = f.syncedWith();
      const auto summary = f.summaryOf();
      const auto derived = f.derivedFrom();
      const auto extracts = f.extractsLinks();
      const auto sameAs = f.sameAs();
      if (!sync && !summary && !derived && extracts.empty() && !sameAs)
        continue;
      if (!first)
        b += ",";
      first = false;
      b += "{\"class\":" + som::jsonEncodeStr(cls->name) +
           ",\"field\":" + som::jsonEncodeStr(f.name);
      if (sync)
        b += ",\"syncedWith\":" + sync->toJson();
      if (summary)
        b += ",\"summaryOf\":" + summary->toJson();
      if (derived)
        b += ",\"derivedFrom\":" + derived->toJson();
      if (!extracts.empty()) {
        b += ",\"extractsLinks\":[";
        for (std::size_t e = 0; e < extracts.size(); e++) {
          if (e > 0)
            b += ",";
          b += extracts[e].toJson();
        }
        b += "]";
      }
      if (sameAs)
        b += ",\"sameAs\":" + sameAs->toJson();
      b += "}";
    }
  }
  b += "],\"formFields\":[";
  first = true;
  for (const som::SpecClass* cls : classes) {
    for (const som::SpecField& f : cls->fields) {
      for (const som::FormFieldSpec& ff : f.formFields) {
        if (!ff.derivedFrom && !ff.inverseOf && !ff.summaryOf)
          continue;
        if (!first)
          b += ",";
        first = false;
        b += "{\"class\":" + som::jsonEncodeStr(cls->name) +
             ",\"field\":" + som::jsonEncodeStr(f.name) +
             ",\"formField\":" + som::jsonEncodeStr(ff.name);
        if (ff.derivedFrom)
          b += ",\"derivedFrom\":" + ff.derivedFrom->toJson();
        if (ff.inverseOf)
          b += ",\"inverseOf\":" + ff.inverseOf->toJson();
        if (ff.summaryOf)
          b += ",\"summaryOf\":" + ff.summaryOf->toJson();
        b += "}";
      }
    }
  }
  b += "],\"sameAsBindings\":[";
  first = true;
  const som::SpecReflection refl(model);
  for (const som::SpecRoot& root : model.roots) {
    for (const som::SpecSameAsBinding& bind :
         som::specSameAsBindings(refl, root.type)) {
      if (!first)
        b += ",";
      first = false;
      b += bind.toJson();
    }
  }
  b += "],\"classCount\":" + std::to_string(model.classesSize()) + "}";
  return b;
}

static std::size_t lk_len(const som::JsonRef& e, const std::string& key) {
  return som::jsonArrayLen(som::jsonGet(e, key));
}

/* Whether any row of the list `key` has member `member`. */
static bool lk_has(const som::JsonRef& e, const std::string& key,
                   const std::string& member) {
  som::JsonRef l = som::jsonGet(e, key);
  for (std::size_t i = 0; i < som::jsonArrayLen(l); i++) {
    if (som::jsonGet(som::jsonArrayAt(l, i), member) != nullptr)
      return true;
  }
  return false;
}

/* Whether the reader-case intent `token` holds in the expectation `e` (the
 * Dart test's `_readerIntentHolds`); unset for an unknown token. */
static std::optional<bool> lk_reader_intent(const std::string& token,
                                            const som::JsonRef& e) {
  auto anyRow = [&](const std::string& key, auto pred) {
    som::JsonRef l = som::jsonGet(e, key);
    for (std::size_t i = 0; i < som::jsonArrayLen(l); i++) {
      if (pred(som::jsonArrayAt(l, i)))
        return true;
    }
    return false;
  };
  if (token == "syncedWith")
    return lk_len(e, "classes") > 0;
  if (token == "syncRelationWhere") {
    return anyRow("classes", [](const som::JsonRef& m) {
      som::JsonRef rels =
          som::jsonGet(som::jsonGet(m, "syncedWith"), "relations");
      for (std::size_t k = 0; k < som::jsonArrayLen(rels); k++) {
        if (som::jsonGet(som::jsonArrayAt(rels, k), "where") != nullptr)
          return true;
      }
      return false;
    });
  }
  if (token == "summaryOf")
    return lk_has(e, "fields", "summaryOf");
  if (token == "summaryOfDocument") {
    return anyRow("fields", [](const som::JsonRef& m) {
      som::JsonRef s = som::jsonGet(m, "summaryOf");
      return s != nullptr && som::jsonGet(s, "document") != nullptr;
    });
  }
  if (token == "derivedFrom")
    return lk_has(e, "fields", "derivedFrom");
  if (token == "extractsLinksRepeated") {
    return anyRow("fields", [](const som::JsonRef& m) {
      return lk_len(m, "extractsLinks") > 1;
    });
  }
  if (token == "sameAs")
    return lk_has(e, "fields", "sameAs");
  if (token == "formDerivedFrom")
    return lk_has(e, "formFields", "derivedFrom");
  if (token == "formInverseOf")
    return lk_has(e, "formFields", "inverseOf");
  if (token == "formSymmetric") {
    return anyRow("formFields", [](const som::JsonRef& m) {
      som::JsonRef fs = som::jsonGet(som::jsonGet(m, "inverseOf"), "fields");
      for (std::size_t k = 0; k < som::jsonArrayLen(fs); k++) {
        const std::string* s = som::jsonAsStr(som::jsonArrayAt(fs, k));
        if (s != nullptr && *s == "@self")
          return true;
      }
      return false;
    });
  }
  if (token == "formSummaryOf")
    return lk_has(e, "formFields", "summaryOf");
  if (token == "sameAsHolder")
    return lk_has(e, "sameAsBindings", "holder");
  if (token == "loadsUnchanged") {
    const long long count =
        som::jsonAsI64(som::jsonGet(e, "classCount")).value_or(0);
    return count > 0 && lk_len(e, "classes") == 0 && lk_len(e, "fields") == 0 &&
           lk_len(e, "formFields") == 0 && lk_len(e, "sameAsBindings") == 0;
  }
  return std::nullopt;
}

/* Every string a text case's expectation shows: kinds, problems, and
 * `matches` / `noMatch` (the Dart test's `_tokens`). */
static void lk_tokens(const som::JsonRef& v, const std::string& key,
                      std::set<std::string>& out) {
  if (v == nullptr)
    return;
  switch (v->type) {
  case som::JsonType::Array:
    for (const som::JsonPtr& x : v->array)
      lk_tokens(x, "", out);
    break;
  case som::JsonType::Object:
    for (const auto& m : v->object)
      lk_tokens(m.second, m.first, out);
    break;
  case som::JsonType::Bool:
    if (key == "matches")
      out.insert(v->boolean ? "matches" : "noMatch");
    break;
  case som::JsonType::Str:
    if (key == "kind" || key == "problem")
      out.insert(v->str);
    break;
  default:
    break;
  }
}

/* One place case: the text parsed, then resolved under `anchor` when given.
 * JSON text; unset when it failed with no place problem (`*error` set). */
static std::optional<std::string> lk_place_case(const som::SpecReflection& refl,
                                                const som::JsonRef& cc,
                                                std::string* error) {
  const std::optional<som::SpecPlace> place =
      som::SpecPlace::tryParse(som::jsonStrOr(cc, "text"));
  if (!place) {
    return std::string("{\"problem\":") +
           som::jsonEncodeStr(som::kSpecPlaceProblemMalformed) + "}";
  }
  const std::string* anchor = som::jsonAsStr(som::jsonGet(cc, "anchor"));
  if (anchor == nullptr)
    return "{\"parsed\":" + place->toJson() + "}";
  try {
    const som::SpecPlaceResolution r = place->resolve(refl, *anchor);
    return "{\"parsed\":" + place->toJson() + ",\"resolved\":" + r.toJson() +
           "}";
  } catch (const som::SpecPlaceError& e) {
    if (!e.isPlaceProblem()) {
      *error = e.what();
      return std::nullopt;
    }
    return "{\"parsed\":" + place->toJson() +
           ",\"problem\":" + som::jsonEncodeStr(e.problem()) + "}";
  }
}

/* A stored value of a filter case as text (a non-string as its JSON). */
static std::string lk_stored_text(const som::JsonRef& v) {
  if (v != nullptr && v->type == som::JsonType::Str)
    return v->str;
  return som::specLinkJsonText(v);
}

/* One filter case: the text parsed, resolved under `anchor` when given, and
 * matched against `stored` when given. */
static std::optional<std::string>
lk_filter_case(const som::SpecReflection& refl, const som::JsonRef& cc,
               std::string* error) {
  const std::optional<som::SpecPlaceFilter> f =
      som::SpecPlaceFilter::tryParse(som::jsonStrOr(cc, "text"));
  if (!f) {
    return std::string("{\"problem\":") +
           som::jsonEncodeStr(som::kSpecPlaceProblemMalformed) + "}";
  }
  std::string out = "{\"parsed\":" + f->toJson();
  som::JsonRef stored = som::jsonGet(cc, "stored");
  if (stored != nullptr && stored->type == som::JsonType::Array) {
    std::vector<std::string> values;
    for (const som::JsonPtr& v : stored->array)
      values.push_back(lk_stored_text(v));
    out +=
        std::string(",\"matches\":") + (f->matches(values) ? "true" : "false");
  }
  if (const std::string* anchor = som::jsonAsStr(som::jsonGet(cc, "anchor"))) {
    try {
      out += ",\"resolved\":" + f->resolve(refl, *anchor).toJson();
    } catch (const som::SpecPlaceError& e) {
      if (!e.isPlaceProblem()) {
        *error = e.what();
        return std::nullopt;
      }
      out += ",\"problem\":" + som::jsonEncodeStr(e.problem());
    }
  }
  return out + "}";
}

static std::unique_ptr<som::SpecModel> lk_model_from(const som::JsonRef& meta) {
  return som::SpecModel::fromJson(meta);
}

/* The paths of the countMismatch findings of a requirements list holding the
 * statuses approved / done / draft, stating `settled` and `total`. */
static std::vector<std::string> lk_count_paths(const som::SpecModel& model,
                                               const std::string& settled,
                                               const std::string& total) {
  const std::string base = "BLU/requirements";
  som::SpecDocument d;
  for (const char* status : {"approved", "done", "draft"}) {
    const std::string item = d.addListItem(base + "/REQ-ITEM-LST");
    d.setFormField(item + "/content", "status", status);
  }
  d.setFormField(base + "/REQS-SUM", "total", total);
  d.setFormField(base + "/REQS-SUM", "settled", settled);
  std::vector<std::string> out;
  for (const som::SpecValidationError& e : som::validateDocument(model, d)) {
    if (e.code == som::kSpecValidationCodeCountMismatch)
      out.push_back(e.path);
  }
  return out;
}

static void test_link_readers(Checker& c) {
  som::JsonPtr meta = read_json("links.meta.json");
  som::JsonPtr table = read_json("link_reader_cases.json");
  som::JsonRef readerCases = som::jsonGet(table, "cases");
  c.check("links.reader.cases", som::jsonArrayLen(readerCases) > 0,
          "no cases in link_reader_cases.json");
  for (std::size_t i = 0; i < som::jsonArrayLen(readerCases); i++) {
    som::JsonRef cc = som::jsonArrayAt(readerCases, i);
    const std::string caseName = som::jsonStrOr(cc, "name");
    const std::string name = "links.reader[" + caseName + "]";
    const std::string* modelName = som::jsonAsStr(som::jsonGet(cc, "model"));
    std::unique_ptr<som::SpecModel> m =
        modelName != nullptr && *modelName == "links.meta.json"
            ? lk_model_from(meta)
            : lk_model_from(som::jsonGet(cc, "meta"));
    som::JsonRef want = som::jsonGet(cc, "expect");
    if (m == nullptr) {
      c.check(name, false, "the model does not load");
      continue;
    }
    const std::string got = json_text_canon(lk_read_back(*m));
    const std::string w = json_canon(want);
    c.check(name, got == w, byte_diff(name, got, w));
    som::JsonRef intent = som::jsonGet(cc, "intent");
    for (std::size_t k = 0; k < som::jsonArrayLen(intent); k++) {
      const std::string* t = som::jsonAsStr(som::jsonArrayAt(intent, k));
      const std::string tok = t != nullptr ? *t : "";
      const std::optional<bool> holds = lk_reader_intent(tok, want);
      c.check("links.reader.intent[" + caseName + ": " + tok + "]",
              holds.value_or(false),
              holds ? "does not hold" : "unknown intent token");
    }
  }

  std::unique_ptr<som::SpecModel> model = lk_model_from(meta);
  const som::SpecReflection refl(*model);
  som::JsonRef textCases = som::jsonGet(table, "textCases");
  for (const char* kind : {"place", "filter"}) {
    const std::string k = kind;
    som::JsonRef all =
        som::jsonGet(textCases, k == "place" ? "places" : "filters");
    c.check("links." + k + ".cases", som::jsonArrayLen(all) > 0,
            "no " + k + " cases");
    for (std::size_t i = 0; i < som::jsonArrayLen(all); i++) {
      som::JsonRef cc = som::jsonArrayAt(all, i);
      const std::string caseName = som::jsonStrOr(cc, "name");
      const std::string name = "links." + k + "[" + caseName + "]";
      som::JsonRef want = som::jsonGet(cc, "expect");
      std::string error;
      const std::optional<std::string> got =
          k == "place" ? lk_place_case(refl, cc, &error)
                       : lk_filter_case(refl, cc, &error);
      if (got) {
        const std::string g = json_text_canon(*got);
        const std::string w = json_canon(want);
        c.check(name, g == w, byte_diff(name, g, w));
      } else {
        c.check(name, false, "threw " + error);
      }
      std::set<std::string> shown;
      lk_tokens(want, "", shown);
      som::JsonRef intent = som::jsonGet(cc, "intent");
      for (std::size_t t = 0; t < som::jsonArrayLen(intent); t++) {
        const std::string* token = som::jsonAsStr(som::jsonArrayAt(intent, t));
        const std::string tok = token != nullptr ? *token : "";
        c.check("links." + k + ".intent[" + caseName + ": " + tok + "]",
                shown.count(tok) != 0, "");
      }
    }
  }

  // LR1: the class sync is read with its relations.
  const som::SpecClass* reqs = model->classNamed("Requirements");
  const std::optional<som::SpecSync> reqSync =
      reqs != nullptr ? reqs->syncedWith() : std::nullopt;
  c.check("links.LR1.sync",
          reqSync && reqSync->document == "Detail" &&
              reqSync->detailOnly == std::vector<std::string>{"REQX"} &&
              reqSync->heldHere == std::vector<std::string>{"REQ.owner"} &&
              reqSync->relations.size() == 1 &&
              reqSync->relations[0].relation == "subset",
          "");
  const som::SpecClass* crit = model->classNamed("Criteria");
  const std::optional<som::SpecSync> critSync =
      crit != nullptr ? crit->syncedWith() : std::nullopt;
  c.check("links.LR1.where",
          critSync && critSync->relations.size() == 1 &&
              critSync->relations[0].where.value_or("") ==
                  "CRITE.kind=functional|quality",
          "");
  const som::SpecClass* blueprint = model->classNamed("Blueprint");
  c.check("links.LR1.none", blueprint != nullptr && !blueprint->syncedWith(),
          "");

  // LR2: member links and the repeated @ExtractsLinks.
  const som::SpecClass* req = model->classNamed("Requirement");
  c.check("links.LR2.class", req != nullptr, "no class Requirement");
  if (req != nullptr) {
    const som::SpecField* links = req->fieldNamed("links");
    const som::SpecField* abstractField = req->fieldNamed("abstract");
    const som::SpecField* prereq = req->fieldNamed("prerequisites");
    std::vector<som::SpecExtractsLinks> extracts;
    if (links != nullptr)
      extracts = links->extractsLinks();
    std::vector<std::string> modes;
    for (const auto& e : extracts)
      modes.push_back(e.mode);
    c.check("links.LR2.modes",
            modes == std::vector<std::string>{"generate", "warn"}, join(modes));
    c.check("links.LR2.set",
            !extracts.empty() &&
                extracts[0].set ==
                    som::SpecStringPairs{{"LNK.linkType", "namedInText"}},
            "");
    const std::optional<som::SpecDerivation> copy =
        abstractField != nullptr ? abstractField->derivedFrom() : std::nullopt;
    c.check("links.LR2.copy", copy && copy->kind == "copy", "");
    const std::optional<som::SpecDerivation> map =
        prereq != nullptr ? prereq->derivedFrom() : std::nullopt;
    c.check("links.LR2.map",
            map && map->map == som::SpecStringPairs{{"PRE.ref", "LNK-REF.ref"}},
            "");
    c.check("links.LR2.noSummary", links != nullptr && !links->summaryOf(), "");
  }

  // LR3: the form-field qualifiers.
  auto ff = [&](const std::string& cls, const std::string& field,
                const std::string& name) -> const som::FormFieldSpec* {
    const som::SpecClass* k = model->classNamed(cls);
    const som::SpecField* f = k != nullptr ? k->fieldNamed(field) : nullptr;
    if (f == nullptr)
      return nullptr;
    for (const som::FormFieldSpec& x : f->formFields) {
      if (x.name == name)
        return &x;
    }
    return nullptr;
  };
  const som::FormFieldSpec* conflicts =
      ff("Requirement", "constraints", "conflictsWith");
  c.check("links.LR3.where",
          conflicts != nullptr && conflicts->derivedFrom &&
              conflicts->derivedFrom->where.value_or("") ==
                  "LNK.linkType=conflict",
          "");
  const som::FormFieldSpec* ref = ff("Link", "ref", "ref");
  c.check("links.LR3.symmetric",
          ref != nullptr && ref->inverseOf && ref->inverseOf->symmetric(), "");
  const som::FormFieldSpec* screens =
      ff("Requirement", "trace", "relatedScreens");
  c.check("links.LR3.notSymmetric",
          screens != nullptr && screens->inverseOf &&
              !screens->inverseOf->symmetric(),
          "");
  const som::FormFieldSpec* focus = ff("Blueprint", "focus", "focusScreens");
  c.check("links.LR3.summaryDocument",
          focus != nullptr && focus->summaryOf &&
              focus->summaryOf->document.value_or("") == "Screens",
          "");

  // LR4: the real model — S1 has one holder in each document.
  {
    const std::string path =
        g_corpus_dir + "/../../tom_som_dart_v0/meta/spec_model.meta.json";
    std::ifstream f(path, std::ios::binary);
    std::ostringstream ss;
    ss << f.rdbuf();
    std::string err;
    auto real = som::SpecModel::fromJsonStr(ss.str(), &err);
    c.check("links.LR4.model", real != nullptr, path + ": " + err);
    if (real != nullptr) {
      const som::SpecReflection realRefl(*real);
      for (const char* root :
           {"D00SolutionBlueprint", "D10QualityAcceptancePlan"}) {
        const auto bindings = som::specSameAsBindings(realRefl, root);
        const std::string tail = "/detailedCriteria";
        const bool ok = bindings.size() == 1 &&
                        bindings[0].className == "AcceptanceCriteriaList" &&
                        bindings[0].problem.empty() &&
                        bindings[0].copyPath.size() >= tail.size() &&
                        bindings[0].copyPath.compare(
                            bindings[0].copyPath.size() - tail.size(),
                            tail.size(), tail) == 0;
        std::string detail;
        for (const auto& b : bindings)
          detail += b.toJson();
        c.check(std::string("links.LR4[") + root + "]", ok, detail);
      }
    }
  }

  // CO1–CO2: countOf reads the filter, `|` included.
  const std::vector<std::string> sum{"BLU/requirements/REQS-SUM"};
  const std::vector<std::pair<std::string, std::pair<std::vector<std::string>,
                                                     std::vector<std::string>>>>
      counts{{"links.CO1", {lk_count_paths(*model, "2", "3"), {}}},
             {"links.CO2.settled", {lk_count_paths(*model, "3", "3"), sum}},
             {"links.CO2.total", {lk_count_paths(*model, "2", "2"), sum}}};
  for (const auto& [name, gw] : counts) {
    c.check(name, gw.first == gw.second,
            "got [" + join(gw.first) + "] want [" + join(gw.second) + "]");
  }
}

/* ---- the link checks of one document ------------------------------------- */

static std::vector<std::pair<std::string, std::string>>
lk_pairs(const std::vector<som::SpecValidationError>& errs) {
  std::vector<std::pair<std::string, std::string>> out;
  for (const auto& e : errs)
    out.emplace_back(e.path, e.code);
  return out;
}

static std::vector<std::pair<std::string, std::string>>
lk_want_pairs(const som::JsonRef& v) {
  std::vector<std::pair<std::string, std::string>> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++) {
    som::JsonRef e = som::jsonArrayAt(v, i);
    out.emplace_back(som::jsonStrOr(e, "path"), som::jsonStrOr(e, "code"));
  }
  return out;
}

static std::string
lk_pairs_text(const std::vector<std::pair<std::string, std::string>>& pairs) {
  std::string out = "[";
  for (std::size_t i = 0; i < pairs.size(); i++) {
    if (i > 0)
      out += ", ";
    out += pairs[i].first + " " + pairs[i].second;
  }
  return out + "]";
}

static void test_link_validation(Checker& c) {
  som::JsonPtr table = read_json("link_validation_cases.json");
  std::string metaName = som::jsonStrOr(table, "model");
  if (metaName.empty())
    metaName = "links.meta.json";
  std::unique_ptr<som::SpecModel> model = lk_model_from(read_json(metaName));
  som::JsonRef all = som::jsonGet(table, "cases");
  c.check("links.validate.cases", som::jsonArrayLen(all) > 0,
          "no cases in link_validation_cases.json");
  std::set<std::string> provoked;
  for (std::size_t i = 0; i < som::jsonArrayLen(all); i++) {
    som::JsonRef cc = som::jsonArrayAt(all, i);
    const std::string caseName = som::jsonStrOr(cc, "name");
    const std::string name = "links.validate[" + caseName + "]";
    const auto want = lk_want_pairs(som::jsonGet(cc, "errors"));
    const auto wantDocument = lk_want_pairs(som::jsonGet(cc, "documentErrors"));
    for (const auto& p : want)
      provoked.insert(p.second);
    const som::SpecDocument d =
        doc_from_state(som::documentJsonFromJson(som::jsonGet(cc, "state")));
    const auto got = lk_pairs(som::validateLinks(*model, d));
    c.check(name + ".errors", got == want,
            "got " + lk_pairs_text(got) + " want " + lk_pairs_text(want));
    const auto document = lk_pairs(som::validateDocument(*model, d));
    c.check(name + ".documentErrors", document == wantDocument,
            "got " + lk_pairs_text(document) + " want " +
                lk_pairs_text(wantDocument));
    // The tables agree: validateDocument is the instance tier's phases 1 to 8,
    // then validateLinks' findings (phases 9 and 10), then the review
    // annotations.
    const auto annotations = lk_pairs(som::validateReviewAnnotations(d));
    const std::size_t tail = want.size() + annotations.size();
    const bool fits = wantDocument.size() >= tail;
    auto agreed = wantDocument;
    agreed.resize(fits ? wantDocument.size() - tail : 0);
    agreed.insert(agreed.end(), want.begin(), want.end());
    agreed.insert(agreed.end(), annotations.begin(), annotations.end());
    c.check(name + ".agree", fits && agreed == wantDocument,
            "got " + lk_pairs_text(agreed) + " want " +
                lk_pairs_text(wantDocument));
    std::set<std::string> codes;
    for (const auto& p : want)
      codes.insert(p.second);
    for (const auto& p : wantDocument)
      codes.insert(p.second);
    som::JsonRef intent = som::jsonGet(cc, "intent");
    for (std::size_t t = 0; t < som::jsonArrayLen(intent); t++) {
      const std::string* token = som::jsonAsStr(som::jsonArrayAt(intent, t));
      const std::string tok = token != nullptr ? *token : "";
      const bool holds = tok == "clean" ? codes.empty() : codes.count(tok) != 0;
      c.check("links.validate.intent[" + caseName + ": " + tok + "]", holds,
              "");
    }
  }
  for (const char* code : {som::kSpecValidationCodeDerivedValueMismatch,
                           som::kSpecValidationCodeDerivedLookupMiss,
                           som::kSpecValidationCodeDerivedValueUnbacked,
                           som::kSpecValidationCodeDerivedItemMissing,
                           som::kSpecValidationCodeDerivedItemUnbacked,
                           som::kSpecValidationCodeDuplicateLinkRow,
                           som::kSpecValidationCodeInverseMissing,
                           som::kSpecValidationCodeExtractedLinkMissing,
                           som::kSpecValidationCodeExtractedLinkStale,
                           som::kSpecValidationCodeSummaryNotInDetail,
                           som::kSpecValidationCodeDetailNotInSummary,
                           som::kSpecValidationCodeSummaryDuplicate,
                           som::kSpecValidationCodeSameAsMismatch,
                           som::kSpecValidationCodeLinkValuePending}) {
    c.check(std::string("links.validate.provoked[") + code + "]",
            provoked.count(code) != 0, "");
  }
}
