/* The dependency-update tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
 * :spec-dep-update`), included by tests/conformance.cpp:
 * planDependencyUpdate and applyDependencyUpdate over
 * `dep_update_cases.json` (model `dep_update.meta.json`; documents the
 * release tier's Blueprint, `dep_update/dep_update.prm.tomspecs.yaml` and the
 * dependency-check tier's integration specification), replayed as the Dart
 * reference (`dep_update_case_runner.dart`) replays it: every case's outcome
 * against its `expect` (compact JSON, key order included), every provider
 * kind filed and every proposal kind proposed, and the log —
 * `golden/dep_update/cpp.log` — against the committed file and byte for byte
 * against `golden/dep_update/dart.log`.
 *
 * A case: `name`; `documents` and `edits`; `todos`; `options` (`ownerQuest`,
 * `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates`,
 * `integrationAt`, `gate`, `applied`, `rawDepch`); `expect` `{refused}` or
 * `{plan, depch}`.
 *
 * `UPDATE_DEP_UPDATE=1` rewrites `cpp.log` from the outcomes. Uses rel::Ctx
 * (conformance_release.hpp). */

namespace depup {

const char* const kIis = "dep_check.iis.tomspecs.yaml";
const char* const kPrm = "dep_update.prm.tomspecs.yaml";
const char* const kDepch = "PRM/dependencyChanges/content";

inline std::map<std::string, std::string> strings(const som::JsonRef& v) {
  std::map<std::string, std::string> out;
  if (v != nullptr && v->type == som::JsonType::Object) {
    for (const auto& kv : v->object)
      out[kv.first] = cj::dart(kv.second);
  }
  return out;
}

/* The outcome of case `c`, as its `expect`. */
inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  auto docs = ctx.documents(cj::strList(som::jsonGet(c, "documents")),
                            som::jsonGet(c, "edits"), std::nullopt);
  auto prmOf = [&docs]() -> som::SpecDocument& {
    for (auto& d : docs) {
      if (d.first == kPrm)
        return d.second;
    }
    throw std::runtime_error("a case without its PRM");
  };
  som::JsonRef o = som::jsonGet(c, "options");
  // A block a person edited that no longer reads: stored as written, past
  // the checks setContent makes (the Markdown reader keeps such a block).
  if (const std::string* raw = som::jsonAsStr(som::jsonGet(o, "rawDepch"))) {
    som::SpecDocument& prm = prmOf();
    som::DocumentJson json = prm.toJson();
    json.content[kDepch] = *raw;
    prm.loadJson(json);
  }
  std::optional<som::SpecRelease> release =
      som::SpecRelease::read(som::SpecDocumentSet(*ctx.model, docs));
  if (!release)
    throw std::runtime_error("a set without a PRM");
  som::SpecDepUpdateOptions options;
  som::JsonRef at = som::jsonGet(o, "integrationAt");
  if (at != nullptr && at->type == som::JsonType::Object) {
    for (const auto& kv : at->object) {
      auto side =
          ctx.documents(cj::strList(som::jsonGet(kv.second, "documents")),
                        som::jsonGet(kv.second, "edits"), std::nullopt);
      for (auto& d : side) {
        if (d.first == kIis)
          options.integrationAt.emplace(kv.first, std::move(d.second));
      }
    }
  }
  som::JsonRef ts = som::jsonGet(c, "todos");
  for (std::size_t i = 0; i < som::jsonArrayLen(ts); i++)
    options.todos.push_back(
        som::SpecDepTodo::fromJson(som::jsonArrayAt(ts, i)));
  options.ownerQuest = som::jsonStrOr(o, "ownerQuest");
  options.prmSource = som::jsonStrOr(o, "prmSource");
  options.interfaceBodies = strings(som::jsonGet(o, "interfaceBodies"));
  options.providerReleases = strings(som::jsonGet(o, "providerReleases"));
  options.phaseDates = strings(som::jsonGet(o, "phaseDates"));
  options.gate = cj::optStrAt(o, "gate");
  som::SpecDepUpdateResult result;
  try {
    som::JsonRef applied = som::jsonGet(o, "applied");
    result = applied != nullptr && applied->type == som::JsonType::Object
                 ? som::applyDependencyUpdate(*release, applied, options)
                 : som::planDependencyUpdate(*release, options);
  } catch (const som::SpecDepUpdateRefusal& e) {
    return cj::obj({{"refused", cj::obj({{"code", cj::str(e.code)}})}});
  }
  som::SpecDocument& prm = prmOf();
  result.writeTo(prm, *ctx.model);
  return cj::obj(
      {{"plan", result.plan.toJson()},
       {"depch", cj::optStr(prm.contentOpt(release->dependencyChangesPath))}});
}

/* `s` with `\`, line feed and tab escaped, as the Dart runner's `_esc`. */
inline std::string esc(const std::string& s) {
  std::string out;
  for (char c : s) {
    if (c == '\\')
      out += "\\\\";
    else if (c == '\n')
      out += "\\n";
    else if (c == '\t')
      out += "\\t";
    else
      out += c;
  }
  return out;
}

inline std::string dash(const som::JsonRef& v) {
  return cj::isNull(v) ? std::string("-") : cj::dart(v);
}

/* The length of `s` in UTF-16 code units, as Dart's `String.length`. */
inline std::size_t utf16Length(const std::string& s) {
  std::size_t n = 0;
  for (unsigned char c : s) {
    if ((c & 0xC0) != 0x80)
      n += c >= 0xF0 ? 2 : 1;
  }
  return n;
}

/* A plan entry as the log writes it: a body by its length. */
inline som::JsonPtr shortOf(const som::JsonRef& v) {
  if (v == nullptr)
    return std::make_shared<som::Json>(som::JsonType::Null);
  auto out = std::make_shared<som::Json>(*v);
  if (v->type == som::JsonType::Object) {
    for (auto& kv : out->object) {
      if (kv.first == "body" || kv.first == "ours" || kv.first == "theirs") {
        if (kv.second != nullptr && kv.second->type == som::JsonType::Str) {
          auto s = std::make_shared<som::Json>(som::JsonType::Str);
          s->str =
              "<" + std::to_string(utf16Length(kv.second->str)) + " chars>";
          kv.second = s;
        }
      } else {
        kv.second = shortOf(kv.second);
      }
    }
  } else if (v->type == som::JsonType::Array) {
    for (auto& x : out->array)
      x = shortOf(x);
  }
  return out;
}

/* The log of every case, as `depUpdateLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM dependency update \xE2\x80\x94 "
    "corpus/dep_update_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef e = outcomes[i];
    som::JsonRef refused = som::jsonGet(e, "refused");
    if (!cj::isNull(refused)) {
      w("REFUSED\t" + som::jsonStrOr(refused, "code"));
      continue;
    }
    som::JsonRef plan = som::jsonGet(e, "plan");
    const std::pair<const char*, const char*> parts[] = {
        {"C", "create"},     {"U", "update"},   {"P", "place"},
        {"PR", "proposals"}, {"M", "messages"}, {"W", "prmWrites"}};
    for (const auto& p : parts) {
      som::JsonRef xs = som::jsonGet(plan, p.second);
      for (std::size_t k = 0; k < som::jsonArrayLen(xs); k++)
        w(std::string(p.first) + "\t" +
          cj::text(shortOf(som::jsonArrayAt(xs, k))));
    }
    som::JsonRef findings =
        som::jsonGet(som::jsonGet(plan, "check"), "findings");
    for (std::size_t k = 0; k < som::jsonArrayLen(findings); k++) {
      som::JsonRef f = som::jsonArrayAt(findings, k);
      w("F\t" + som::jsonStrOr(f, "code") + "\t" +
        dash(som::jsonGet(f, "entry")) + "\t" + dash(som::jsonGet(f, "todo")) +
        "\t" + dash(som::jsonGet(f, "side")));
    }
    w("D\t" + cj::text(som::jsonGet(plan, "derived")));
    som::JsonRef depch = som::jsonGet(e, "depch");
    w("T\t" + esc(cj::isNull(depch) ? std::string() : cj::dart(depch)));
  }
  return b;
}

} // namespace depup

/* The dependency-update tier: dep_update_cases.json. */
static void test_dep_update(Checker& c) {
  som::JsonPtr file = read_json("dep_update_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "dep_update." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(depup::runCase(cc, ctx));
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
      outcomes.push_back(cj::parse("{}"));
      continue;
    }
    outcomes.push_back(outcome);
    const std::string got = cj::text(outcome);
    const std::string want = cj::text(som::jsonGet(cc, "expect"));
    c.check(name, got == want, "got " + got + " want " + want);
  }

  std::set<std::string> roles, kinds;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef plan = som::jsonGet(
        som::jsonGet(som::jsonArrayAt(cases, i), "expect"), "plan");
    som::JsonRef create = som::jsonGet(plan, "create");
    for (std::size_t k = 0; k < som::jsonArrayLen(create); k++)
      roles.insert(som::jsonStrOr(som::jsonArrayAt(create, k), "role"));
    som::JsonRef proposals = som::jsonGet(plan, "proposals");
    for (std::size_t k = 0; k < som::jsonArrayLen(proposals); k++)
      kinds.insert(som::jsonStrOr(som::jsonArrayAt(proposals, k), "kind"));
  }
  std::string missingRoles;
  for (const char* r : {"candidate", "group", "change", "pullRequest",
                        "recheck", "negotiation", "watch", "request"}) {
    if (roles.count(r) == 0)
      missingRoles += std::string(missingRoles.empty() ? "" : ", ") + r;
  }
  c.check("dep_update.every provider kind is filed", missingRoles.empty(),
          "missing " + missingRoles);
  std::string missingKinds;
  for (som::SpecDepProposalKind k : som::specDepProposalKinds()) {
    const char* n = som::specDepProposalKindName(k);
    if (kinds.count(n) == 0)
      missingKinds += std::string(missingKinds.empty() ? "" : ", ") + n;
  }
  c.check("dep_update.every proposal kind is proposed", missingKinds.empty(),
          "missing " + missingKinds);
  cj::checkLog(c, "dep_update", "dep_update", depup::log(cases, outcomes),
               "UPDATE_DEP_UPDATE");
}
