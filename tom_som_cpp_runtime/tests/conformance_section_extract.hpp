/* The section-extract tier of the conformance corpus (SOM §12.9;
 * `tom_specs_model_rules.md` §9.7.1), included by tests/conformance.cpp:
 * `section_extract_cases.json` (model `section_extract.meta.json`; documents
 * `section_extract/section_extract.iis.tomspecs.yaml` and the release tier's
 * Blueprint `release/release.sbp.tomspecs.yaml`), replayed as the Dart
 * reference (`section_extract_case_runner.dart`) replays it: the documents
 * read as a set, sectionExtract of the section at `path` of `document` (the
 * set passed when `set` is true), and the outcome — `referenced`, `external`,
 * `fragments` [{name, rootType, referenced}] and `markdown` {document,
 * fragments} rendered with the SOM renderer of each document's root —
 * against the case's `expect` (compact JSON, key order included).
 *
 * Uses rel::Ctx (conformance_release.hpp). */

namespace secx {

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  const som::SpecDocumentSet set =
      ctx.set(cj::strList(som::jsonGet(c, "documents")), nullptr, std::nullopt);
  std::string name = som::jsonStrOr(c, "document");
  if (name.rfind('/') != std::string::npos)
    name = name.substr(name.rfind('/') + 1);
  const som::SpecDocument* doc = set.get(name);
  if (doc == nullptr)
    throw std::runtime_error("no document " + name + " in the set");
  som::JsonRef useSet = som::jsonGet(c, "set");
  const bool withSet = useSet != nullptr &&
                       useSet->type == som::JsonType::Bool && useSet->boolean;
  const som::SpecSectionExtract x = som::sectionExtract(
      *ctx.model, *doc, som::jsonStrOr(c, "path"), withSet ? &set : nullptr);
  std::vector<std::string> fragments;
  cj::Obj markdowns;
  for (const som::SpecExtractFragment& f : x.fragments) {
    fragments.push_back(cj::obj({{"name", cj::str(f.name)},
                                 {"rootType", cj::str(f.rootType)},
                                 {"referenced", cj::strs(f.referenced)}}));
    markdowns.emplace_back(
        f.name, cj::str(f.document.toMarkdown(*ctx.model, f.rootType)));
  }
  return cj::obj(
      {{"referenced", cj::strs(x.referenced)},
       {"external", cj::strs(x.external)},
       {"fragments", cj::arr(fragments)},
       {"markdown", cj::obj({{"document", cj::str(x.document.toMarkdown(
                                              *ctx.model, set.rootOf(name)))},
                             {"fragments", cj::obj(markdowns)}})}});
}

} // namespace secx

/* The section-extract tier: section_extract_cases.json. */
static void test_section_extract(Checker& c) {
  som::JsonPtr file = read_json("section_extract_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  bool withFragment = false;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "section_extract." + som::jsonStrOr(cc, "name");
    if (som::jsonArrayLen(
            som::jsonGet(som::jsonGet(cc, "expect"), "fragments")) > 0)
      withFragment = true;
    try {
      const std::string got = cj::text(cj::parse(secx::runCase(cc, ctx)));
      const std::string want = cj::text(som::jsonGet(cc, "expect"));
      c.check(name, got == want, "got " + got + " want " + want);
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
    }
  }
  c.check("section_extract.a case takes an entry from another document",
          withFragment, "no case expects a fragment");
}
