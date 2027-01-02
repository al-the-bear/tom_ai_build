/* spec_release_report — a release's change report. A port of the Dart
 * reference `release/spec_release_report.dart`. */
#include "spec_release_report.hpp"

#include <regex>
#include <set>

#include "spec_round_end_internal.hpp"

namespace som {

namespace {

/* Whether `path` lies in the release document's own facts (`PRM/release`),
 * which the release tools write and no round covers. */
bool isReleaseFact(const std::string& path) {
  return path == "PRM/release" || rj::startsWith(path, "PRM/release/");
}

JsonPtr escapedJson(const SpecEscapedChange& e) {
  const SpecVersionChange& c = e.change.change;
  JsonPtr o = rj::obj();
  rj::put(o, "code", rj::str("escapedChange"));
  rj::put(o, "document", rj::str(e.change.document));
  rj::put(o, "path", rj::str(c.path));
  rj::put(o, "field", rj::optStr(c.field));
  rj::put(o, "kind", rj::str(specVersionChangeKindName(c.kind)));
  rj::put(o, "what", rj::str(specVersionValueKindName(c.what)));
  rj::put(o, "message", rj::str(e.message()));
  return o;
}

JsonPtr artefactJson(const SpecReleaseArtefactPart& a) {
  JsonPtr o = rj::obj();
  rj::put(o, "part", rj::str(a.part));
  rj::put(o, "given", rj::boolean(a.given));
  rj::put(o, "summary", rj::str(a.summary));
  return o;
}

/* The section-id key of a change; nullopt when the change names no chain or
 * its path is not below its section. */
std::optional<std::string> idKey(const std::string& document,
                                 const JsonRef& chain, const JsonRef& section,
                                 const JsonRef& path,
                                 const std::string& field) {
  const std::string* ch = jsonAsStr(chain);
  const std::string* s = jsonAsStr(section);
  const std::string* p = jsonAsStr(path);
  if (ch == nullptr || ch->empty() || s == nullptr || p == nullptr)
    return std::nullopt;
  if (*p != *s && !rj::startsWith(*p, *s + "/"))
    return std::nullopt;
  return document + '\x01' + *ch + '\x01' + p->substr(s->size()) + '\x01' +
         field;
}

std::string planningNote(std::size_t n) {
  return n == 0 ? "" : ", " + std::to_string(n) + " planning write(s)";
}

std::string optText(const std::optional<std::string>& s) {
  return s ? *s : "null";
}

} // namespace

std::string SpecEscapedChange::message() const {
  const SpecVersionChange& c = change.change;
  return std::string("the ") + specVersionChangeKindName(c.kind) + " " +
         specVersionValueKindName(c.what) + " at " + c.path +
         (c.field ? " (" + *c.field + ")" : "") + " in " + change.document +
         " is in no round report";
}

std::string SpecEscapedChange::toJson() const {
  return rj::encode(escapedJson(*this));
}

std::string SpecReleaseArtefactPart::toJson() const {
  return rj::encode(artefactJson(*this));
}

std::string SpecReleaseReport::toJson() const {
  JsonPtr o = rj::obj();
  JsonPtr rel = rj::obj();
  for (const auto& kv : baseToRelease.release)
    rj::put(rel, kv.first, rj::optStr(kv.second));
  rj::put(o, "release", rel);
  JsonPtr rs = rj::arr();
  for (const auto& r : rounds)
    rs->array.push_back(rj::str(r.first));
  rj::put(o, "rounds", rs);
  JsonPtr b2r = rj::obj();
  rj::put(b2r, "changes",
          rj::integer(static_cast<long long>(baseToRelease.changes.size())));
  rj::put(b2r, "sections",
          rj::integer(static_cast<long long>(baseToRelease.sections.size())));
  rj::put(b2r, "unattributed", rj::integer(baseToRelease.unattributedCount()));
  if (!baseToRelease.planningWrites.empty())
    rj::put(b2r, "planningWrites",
            rj::integer(
                static_cast<long long>(baseToRelease.planningWrites.size())));
  rj::put(o, "baseToRelease", b2r);
  JsonPtr counts = rj::obj();
  for (const auto& kv : diff.counts())
    rj::put(counts, kv.first, rj::integer(kv.second));
  rj::put(o, "diff", counts);
  JsonPtr comp = rj::obj();
  rj::put(comp, "checked", rj::boolean(checked));
  JsonPtr es = rj::arr();
  for (const SpecEscapedChange& e : escaped)
    es->array.push_back(escapedJson(e));
  rj::put(comp, "escaped", es);
  rj::put(o, "completeness", comp);
  JsonPtr as = rj::arr();
  for (const SpecReleaseArtefactPart& a : artefacts)
    as->array.push_back(artefactJson(a));
  rj::put(o, "artefacts", as);
  if (!notCovered.empty())
    rj::put(o, "notCovered", rj::strs(notCovered));
  return rj::encode(o);
}

SpecReleaseReport
releaseReport(const SpecModel& model,
              const std::vector<std::pair<std::string, std::string>>& rounds,
              const std::optional<std::vector<SpecNamedDocument>>& base,
              const std::vector<SpecNamedDocument>& release,
              const std::string& product, const std::string& version,
              const std::optional<std::string>& kind,
              const std::optional<std::string>& baseVersion,
              const std::vector<SpecReleaseArtefactPart>& artefacts,
              const SpecSchemaResolver* schemas,
              const std::vector<std::string>& notCovered) {
  // 1. The round reports.
  std::vector<SpecChangeReport> read;
  std::vector<std::pair<std::string, std::string>> files;
  for (const auto& nt : rounds) {
    SpecChangeReport r = SpecChangeReport::read(nt.second, nt.first, schemas);
    if (r.kind() != "round")
      throw SpecSectionHistoryRefusal(SpecSectionHistoryRefusalCode::NotRound,
                                      nt.first + " is a " + r.kind() +
                                          " report, not a round report",
                                      nt.first);
    read.push_back(std::move(r));
    std::string n = std::to_string(read.size());
    if (n.size() < 2)
      n = "0" + n;
    files.emplace_back("rounds/" + n + "_" + optText(read.back().round()) +
                           ".change-report.md",
                       nt.second);
  }

  // 2. Base to release.
  const bool initial = !base;
  static const std::vector<SpecNamedDocument> none;
  SpecRoundEnd b2r =
      baseToReleaseReport(model, base ? *base : none, release, product, version,
                          kind, baseVersion, schemas);
  const std::string stamp = b2r.planningWrites.empty()
                                ? kReleaseReportIndexDocSpec
                                : kChangeReportPlanningDocSpec;
  static const std::regex docspec("^<!-- docspec: change-report/[0-9.]+ -->");
  b2r.report =
      std::regex_replace(b2r.report, docspec, "<!-- docspec: " + stamp + " -->",
                         std::regex_constants::format_first_only);
  SpecDiff diff = specDiff(model, base ? *base : none, release,
                           baseVersion.value_or("(empty)"), version,
                           SpecDiffMarks::Accept, std::nullopt, schemas);

  // 3. Completeness.
  std::vector<SpecEscapedChange> escaped;
  if (!initial) {
    std::set<std::string> covered;
    for (const SpecChangeReport& r : read) {
      for (const JsonRef& c : r.changes()) {
        const std::string doc = rj::interp(jsonGet(c, "document"));
        const std::string field = rj::interp(jsonGet(c, "field"));
        for (const char* k : {"path", "fromPath"}) {
          if (const std::string* p = jsonAsStr(jsonGet(c, k)))
            covered.insert(doc + '\0' + *p + '\0' + field);
        }
        if (std::optional<std::string> byId =
                idKey(doc, jsonGet(c, "chain"), jsonGet(c, "section"),
                      jsonGet(c, "path"), field))
          covered.insert(*byId);
      }
    }
    for (const SpecRoundChange& c : b2r.changes) {
      if (isReleaseFact(c.change.path))
        continue;
      const std::string field = optText(c.change.field);
      const std::optional<std::string> byId =
          idKey(c.document, rj::str(c.chain), rj::str(c.change.section),
                rj::str(c.change.path), field);
      bool hit =
          covered.count(c.document + '\0' + c.change.path + '\0' + field) != 0;
      if (!hit && c.change.fromPath)
        hit = covered.count(c.document + '\0' + *c.change.fromPath + '\0' +
                            field) != 0;
      if (!hit && byId)
        hit = covered.count(*byId) != 0;
      if (!hit)
        escaped.push_back(SpecEscapedChange{c});
    }
  }

  // 4. The index.
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("<!-- docspec: " + stamp + " -->");
  w("# <!--[CHANGE-REPORT]--> Change Report release: " + product + " " +
    version);
  w("");
  w("## <!--[REPORT]--> Report");
  w("");
  w("Kind: release");
  w("Product: " + product);
  w("Version: " + version);
  w("Base: " + (baseVersion ? *baseVersion : initial ? "-" : "?"));
  w("Documents: " +
    (b2r.documents.empty() ? "-" : rj::join(b2r.documents, ", ")));
  w("Summary: " + std::to_string(files.size()) + " round report(s), " +
    std::to_string(b2r.changes.size()) + " change(s) from the base in " +
    std::to_string(b2r.sections.size()) + " section(s), " +
    (initial ? std::string("not checked (initial development)")
             : std::to_string(escaped.size()) + " escaped") +
    (notCovered.empty()
         ? ""
         : "; not covered, no YAML of record: " + rj::join(notCovered, ", ")));
  w("");
  w("## <!--[FILES]--> Files");
  w("");
  w("The files of the report, in order.");
  w("");
  for (std::size_t k = 0; k < read.size(); k++) {
    const SpecChangeReport& r = read[k];
    w("- [" + files[k].first + "](" + files[k].first +
      "): " + optText(r.round()) + (r.step() ? ", step " + *r.step() : "") +
      ", " + optText(r.fromCommit()) + " \xE2\x86\x92 " +
      optText(r.toCommit()) + ", " + std::to_string(r.changes().size()) +
      " change(s)" + planningNote(r.planningWrites().size()));
  }
  auto count = [&diff](const std::string& k) {
    for (const auto& kv : diff.counts()) {
      if (kv.first == k)
        return std::to_string(kv.second);
    }
    return std::string("null");
  };
  w("- [base-to-release.change-report.md](base-to-release.change-report.md): " +
    baseVersion.value_or("nothing") + " \xE2\x86\x92 " + version + ", " +
    std::to_string(b2r.changes.size()) + " change(s) (" + count("added") +
    " added, " + count("removed") + " removed, " + count("moved") + " moved, " +
    count("changed") + " changed)" + planningNote(b2r.planningWrites.size()));
  w("- [generated-artefacts.md](generated-artefacts.md): the generated "
    "artefacts");
  w("");
  w("## <!--[COMPLETENESS]--> Completeness");
  w("");
  if (initial) {
    w("Not checked: an initial development has no base, and its documents "
      "were written before its first round.");
  } else if (escaped.empty()) {
    w("Every change from the base is covered by a round report (" +
      std::to_string(b2r.changes.size()) + " change(s)).");
  } else {
    w(std::to_string(escaped.size()) + " of " +
      std::to_string(b2r.changes.size()) +
      " change(s) from the base are in no round report (escapedChange):");
    w("");
    for (const SpecEscapedChange& e : escaped)
      w("- " + e.message());
  }
  w("");
  w("## <!--[ARTEFACTS]--> Generated Artefacts");
  w("");
  if (artefacts.empty()) {
    w("No part of the generated artefacts was given.");
  } else {
    w("What `generated-artefacts.md` covers:");
    w("");
    for (const SpecReleaseArtefactPart& a : artefacts)
      w("- " + a.part + ": " +
        (a.given ? a.summary : "not given \xE2\x80\x94 " + a.summary));
  }

  SpecReleaseReport out;
  out.rounds = std::move(files);
  out.baseToRelease = std::move(b2r);
  out.diff = std::move(diff);
  out.escaped = std::move(escaped);
  out.checked = !initial;
  out.artefacts = artefacts;
  out.index = b;
  out.notCovered = notCovered;
  return out;
}

} // namespace som
