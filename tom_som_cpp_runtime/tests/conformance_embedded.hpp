/* The embedded-sections part of the conformance suite (SOM §11.3 rule 7; the
 * DocSpecs specification, *Embedded YAML*), included by tests/conformance.cpp:
 * the DocSpecs-side cases of `embedded_cases.json` — `parse`, `check`,
 * `resolve`, `docspecs` and `docspecsSchema` — replayed as the Dart runner
 * (`tom_som_dart_runtime/test/embedded_case_runner.dart`) replays them, each
 * outcome compared with the case's `expect`.
 *
 * Skipped, each with its reason printed:
 *   - the SOM embedded API's kinds (write, rewrite, setEmbedded, embedded,
 *     entry, validate, yaml, markdown, yamlMarkdown, boundWrite, review): this
 *     runtime has no SOM document API for embedded members;
 *   - the cases that need the bundled schema copies (`resolve-bundled-*`, and
 *     a case whose schema `$id` resolves only through them): this runtime ships
 *     none.
 *
 * Uses the helpers of conformance.cpp (Checker, read_json, g_corpus_dir). */

#include <unistd.h>

/* The reason a case needing the bundled schema copies is skipped. */
static const char* const kEmbSkipBundled = "bundled schema copies: 14_rcy2";
/* The reason a case of the SOM embedded API is skipped. */
static const char* const kEmbSkipApi = "SOM embedded API: 14_rcy2";

/* The file's context: the override folders and base folder (below the corpus
 * folder) and the DocSpecs schema of the `docspecs` cases. */
struct EmbContext {
  std::vector<std::string> overrideDirs;
  std::string baseDir;
  std::string docspecsSchema;
};

static std::string emb_absolute(const std::string& path) {
  if (!path.empty() && path[0] == '/')
    return path;
  char buf[4096];
  if (getcwd(buf, sizeof buf) == nullptr)
    return path;
  return std::string(buf) + "/" + path;
}

/* The resolver of case `c`: its own override folders, else the file's; the
 * base folder the corpus folder. */
static som::SpecSchemaResolver emb_resolver(const EmbContext& ctx,
                                            const som::JsonRef& c) {
  std::vector<std::string> dirs = ctx.overrideDirs;
  som::JsonRef own = som::jsonGet(c, "overrideDirs");
  if (own != nullptr && own->type == som::JsonType::Array) {
    dirs.clear();
    for (std::size_t i = 0; i < som::jsonArrayLen(own); i++)
      dirs.push_back(*som::jsonAsStr(som::jsonArrayAt(own, i)));
  }
  for (std::string& d : dirs)
    d = g_corpus_dir + "/" + d;
  std::string base = ctx.baseDir.empty() || ctx.baseDir == "."
                         ? g_corpus_dir
                         : g_corpus_dir + "/" + ctx.baseDir;
  return som::SpecSchemaResolver(dirs, base, {});
}

static som::SpecEmbeddedContent emb_content(const som::JsonRef& j) {
  som::SpecEmbeddedContent c;
  c.mediaType = som::jsonStrOr(j, "mediaType");
  c.schema = som::jsonStrOr(j, "schema");
  std::string shape = som::jsonStrOr(j, "shape");
  c.shape = shape.empty() ? "value" : shape;
  c.itemKey = som::jsonStrOr(j, "itemKey");
  return c;
}

/* A JSON scalar as compared: `null`, else its JSON text. */
static std::string emb_json(const som::JsonRef& v) {
  return v == nullptr ? "null" : som::specJsonEncode(*v);
}

static std::string emb_opt_int(const std::optional<int>& v) {
  return v.has_value() ? std::to_string(*v) : "null";
}

/* A message as compared: null when the YAML reader words it. */
static std::string emb_message(const std::string& m) {
  return m.rfind(som::kSpecEmbeddedParserPrefix, 0) == 0
             ? "null"
             : som::jsonEncodeStr(m);
}

/* `expect`'s findings (or violations) as one comparable line each. */
static std::vector<std::string> emb_expected(const som::JsonRef& list,
                                             bool docspecs) {
  std::vector<std::string> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef f = som::jsonArrayAt(list, i);
    std::string line = emb_json(som::jsonGet(f, "line"));
    std::string message = emb_json(som::jsonGet(f, "message"));
    if (docspecs) {
      out.push_back(som::jsonStrOr(f, "rule") + "|" +
                    som::jsonStrOr(f, "sectionId") + "|" + line + "|" +
                    message + "|" + emb_json(som::jsonGet(f, "warning")));
    } else {
      out.push_back(som::jsonStrOr(f, "code") + "|" + line + "|" + message);
    }
  }
  return out;
}

/* Whether `expect`'s findings name `schemaNotFound` (for `sectionId`, when
 * not ""). */
static bool emb_expects_not_found(const som::JsonRef& list,
                                  const std::string& sectionId) {
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef f = som::jsonArrayAt(list, i);
    std::string code = som::jsonStrOr(f, "code");
    if (code.empty())
      code = som::jsonStrOr(f, "rule");
    if (code == som::kSpecEmbeddedSchemaNotFound &&
        (sectionId.empty() || som::jsonStrOr(f, "sectionId") == sectionId))
      return true;
  }
  return false;
}

/* Why case `c` is skipped; "" when it runs. A schema that does not resolve
 * here while the case expects it found resolves only through the bundled
 * copies. */
static std::string emb_skip_reason(const som::JsonRef& c,
                                   const std::string& kind,
                                   const som::SpecSchemaResolver& resolver,
                                   const som::DocSpecsSchema& docSchema) {
  static const std::set<std::string> kinds = {"parse", "check", "resolve",
                                              "docspecs", "docspecsSchema"};
  if (kinds.count(kind) == 0)
    return kEmbSkipApi;
  const std::string name = som::jsonStrOr(c, "name");
  som::JsonRef expect = som::jsonGet(c, "expect");
  if (kind == "resolve" && name.rfind("resolve-bundled-", 0) == 0)
    return kEmbSkipBundled;
  if (kind == "check") {
    const std::string schema =
        som::jsonStrOr(som::jsonGet(c, "content"), "schema");
    if (!schema.empty() && resolver.resolve(schema) == nullptr &&
        !emb_expects_not_found(som::jsonGet(expect, "findings"), ""))
      return kEmbSkipBundled;
  }
  if (kind == "docspecs") {
    static const std::regex heading("<!--\\[([^\\]]+)\\]-->");
    const std::string markdown = som::jsonStrOr(c, "markdown");
    for (std::sregex_iterator it(markdown.begin(), markdown.end(), heading),
         end;
         it != end; ++it) {
      const std::string id = (*it)[1];
      const som::DocSpecsSectionType* type = docSchema.resolveSectionType(id);
      if (type == nullptr || !type->content.has_value())
        continue;
      if (resolver.resolve(type->content->schema) == nullptr &&
          !emb_expects_not_found(som::jsonGet(expect, "violations"), id))
        return kEmbSkipBundled;
    }
  }
  return "";
}

/* One `parse` case: ok, value / error lines, comment line, node lines. */
static void emb_parse(Checker& c, const std::string& label,
                      const som::JsonRef& cc) {
  som::JsonRef e = som::jsonGet(cc, "expect");
  som::SpecEmbeddedParse p = som::parseEmbeddedYaml(som::jsonStrOr(cc, "text"));
  bool wantOk = som::jsonBoolOr(e, "ok");
  c.check(label + ".ok", p.ok() == wantOk,
          std::string(p.ok() ? "true" : "false"));
  if (p.ok() && wantOk) {
    std::string got = emb_json(p.value);
    std::string want = emb_json(som::jsonGet(e, "value"));
    c.check(label + ".value", got == want, got + " != " + want);
  }
  if (!p.ok()) {
    std::vector<std::string> got, want;
    for (const auto& err : p.errors)
      got.push_back(emb_opt_int(err.second));
    som::JsonRef errs = som::jsonGet(e, "errors");
    for (std::size_t i = 0; i < som::jsonArrayLen(errs); i++)
      want.push_back(emb_json(som::jsonArrayAt(errs, i)));
    c.check(label + ".errors", got == want, join(got) + " != " + join(want));
  }
  std::string gotComment = emb_opt_int(p.commentLine);
  std::string wantComment = emb_json(som::jsonGet(e, "commentLine"));
  c.check(label + ".commentLine", gotComment == wantComment,
          gotComment + " != " + wantComment);
  som::JsonRef wantLines = som::jsonGet(e, "lines");
  if (som::jsonBoolOr(cc, "lines") && p.ok() && wantLines != nullptr) {
    std::vector<std::string> got, want;
    for (const auto& l : p.lines)
      got.push_back(l.first + "=" + std::to_string(l.second));
    for (const auto& kv : wantLines->object)
      want.push_back(kv.first + "=" + emb_json(kv.second));
    std::sort(got.begin(), got.end());
    std::sort(want.begin(), want.end());
    c.check(label + ".lines", got == want, join(got) + " != " + join(want));
  }
}

/* The embedded-sections tier: embedded_cases.json, its DocSpecs side. */
static void test_embedded(Checker& c) {
  som::JsonPtr file = read_json("embedded_cases.json");
  EmbContext ctx;
  som::JsonRef dirs = som::jsonGet(file, "overrideDirs");
  for (std::size_t i = 0; i < som::jsonArrayLen(dirs); i++)
    ctx.overrideDirs.push_back(*som::jsonAsStr(som::jsonArrayAt(dirs, i)));
  ctx.baseDir = som::jsonStrOr(file, "baseDir");
  ctx.docspecsSchema = som::jsonStrOr(file, "docspecsSchema");
  std::string schemaErr;
  std::optional<som::DocSpecsSchema> docSchema =
      som::docspecsSchemaFromYamlText(ctx.docspecsSchema, &schemaErr);
  c.check("embedded.docspecsSchema", docSchema.has_value(), schemaErr);
  if (!docSchema.has_value())
    return;
  c.check("embedded.docspecsSchemaWarnings", docSchema->warnings.empty(),
          join(docSchema->warnings));

  som::JsonRef cases = som::jsonGet(file, "cases");
  std::size_t run = 0, skipped = 0;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string kind = som::jsonStrOr(cc, "kind");
    const std::string name = som::jsonStrOr(cc, "name");
    const std::string label = "embedded[" + name + "]";
    som::SpecSchemaResolver resolver = emb_resolver(ctx, cc);
    std::string reason = emb_skip_reason(cc, kind, resolver, *docSchema);
    if (!reason.empty()) {
      std::printf("  skip %s (%s): %s\n", label.c_str(), kind.c_str(),
                  reason.c_str());
      skipped++;
      continue;
    }
    run++;
    som::JsonRef e = som::jsonGet(cc, "expect");
    if (kind == "parse") {
      emb_parse(c, label, cc);
    } else if (kind == "check") {
      som::JsonRef first = som::jsonGet(cc, "firstLine");
      std::vector<std::string> got;
      for (const som::SpecEmbeddedFinding& f : som::checkEmbeddedYaml(
               som::jsonStrOr(cc, "text"),
               emb_content(som::jsonGet(cc, "content")), resolver,
               som::jsonStrOr(cc, "sectionId"),
               first != nullptr ? static_cast<int>(*som::jsonAsI64(first)) : 1))
        got.push_back(f.code + "|" + emb_opt_int(f.line) + "|" +
                      emb_message(f.message));
      std::vector<std::string> want =
          emb_expected(som::jsonGet(e, "findings"), false);
      c.check(label, got == want, join(got) + " != " + join(want));
    } else if (kind == "docspecs") {
      som::DocSpecsValidator validator(*docSchema, false, &resolver);
      std::vector<som::DocSpecsViolation> violations;
      validator.validateMarkdown(som::jsonStrOr(cc, "markdown"), violations);
      std::vector<std::string> got;
      for (const som::DocSpecsViolation& v : violations) {
        if (v.rule.rfind("embedded", 0) != 0)
          continue;
        got.push_back(v.rule + "|" + v.sectionId + "|" +
                      std::to_string(v.line) + "|" + emb_message(v.message) +
                      "|" + (v.isWarning() ? "true" : "false"));
      }
      std::vector<std::string> want =
          emb_expected(som::jsonGet(e, "violations"), true);
      c.check(label, got == want, join(got) + " != " + join(want));
    } else if (kind == "docspecsSchema") {
      std::string err;
      std::optional<som::DocSpecsSchema> s =
          som::docspecsSchemaFromYamlText(som::jsonStrOr(cc, "schema"), &err);
      std::string got = s.has_value() ? "null" : som::jsonEncodeStr(err);
      std::string want = emb_json(som::jsonGet(e, "error"));
      c.check(label, got == want, got + " != " + want);
    } else if (kind == "resolve") {
      som::SpecResolvedSchemaRef found =
          resolver.resolve(som::jsonStrOr(cc, "schema"));
      const std::string corpus = emb_absolute(g_corpus_dir) + "/";
      auto relative = [&](const std::string& f) {
        return f.rfind(corpus, 0) == 0 ? f.substr(corpus.size()) : f;
      };
      std::string got = "false";
      if (found != nullptr) {
        std::string uri = "-", fileRel = "-";
        if (found->uri.rfind("file:", 0) == 0)
          fileRel = relative(found->file);
        else
          uri = found->uri;
        if (found->source == "override")
          fileRel = relative(found->file);
        got = "true|" + found->source + "|" + uri + "|" + fileRel;
      }
      std::string want = "false";
      if (som::jsonBoolOr(e, "found")) {
        std::string uri = som::jsonStrOr(e, "uri");
        std::string fileRel = som::jsonStrOr(e, "file");
        want = "true|" + som::jsonStrOr(e, "source") + "|" +
               (uri.empty() ? "-" : uri) + "|" +
               (fileRel.empty() ? "-" : fileRel);
      }
      c.check(label, got == want, got + " != " + want);
    }
  }
  std::printf("  embedded_cases.json: %zu cases replayed, %zu skipped\n", run,
              skipped);
}
