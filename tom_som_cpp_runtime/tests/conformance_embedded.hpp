/* The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7, SOM
 * §12.3 rule 8; the DocSpecs specification, *Embedded YAML*), included by
 * tests/conformance.cpp: `embedded_cases.json`, its model
 * `embedded.meta.json`, its schemas (`embedded_schemas/`, the override
 * folder of every case, and `embedded_override/`, one case's), replayed as
 * the Dart reference (`tom_som_dart_runtime/test/embedded_case_runner.dart`)
 * replays them: every case's outcome against its `expect` (key order aside),
 * and the log of the outcomes — `golden/embedded/cpp.log` — against the
 * committed file and byte for byte against `golden/embedded/dart.log`.
 *
 * `UPDATE_EMBEDDED=1` rewrites `cpp.log` from the outcomes.
 *
 * Uses the helpers of conformance.cpp (Checker, read_json, g_corpus_dir) and
 * conformance_json.hpp. */

#include <unistd.h>

namespace emb {

/* The context every case of the file shares. */
struct Ctx {
  std::string corpusDir; // absolute
  std::unique_ptr<som::SpecModel> model;
  std::vector<std::string> overrideDirs;
  std::string docSpecsSchema;
};

inline std::string absolute(const std::string& path) {
  if (!path.empty() && path[0] == '/')
    return path;
  char buf[4096];
  if (getcwd(buf, sizeof buf) == nullptr)
    return path;
  return std::string(buf) + "/" + path;
}

/* `path` with `.` and `..` segments folded. */
inline std::string normalize(const std::string& path) {
  std::vector<std::string> parts;
  std::size_t from = 0;
  for (;;) {
    std::size_t slash = path.find('/', from);
    std::string seg = path.substr(
        from, slash == std::string::npos ? std::string::npos : slash - from);
    if (seg == "..") {
      if (!parts.empty())
        parts.pop_back();
    } else if (!seg.empty() && seg != ".") {
      parts.push_back(seg);
    }
    if (slash == std::string::npos)
      break;
    from = slash + 1;
  }
  std::string out;
  for (const std::string& p : parts)
    out += "/" + p;
  return out.empty() ? "/" : out;
}

inline som::SpecSchemaResolver resolver(const som::JsonRef& c,
                                        const Ctx& ctx) {
  std::vector<std::string> dirs = ctx.overrideDirs;
  som::JsonRef own = som::jsonGet(c, "overrideDirs");
  if (own != nullptr && own->type == som::JsonType::Array)
    dirs = cj::strList(own);
  for (std::string& d : dirs)
    d = ctx.corpusDir + "/" + d;
  return som::SpecSchemaResolver(dirs, ctx.corpusDir);
}

inline std::optional<som::SpecEmbeddedContent>
content(const som::JsonRef& j) {
  if (cj::isNull(j))
    return std::nullopt;
  som::SpecEmbeddedContent c;
  c.mediaType = som::jsonStrOr(j, "mediaType");
  c.schema = som::jsonStrOr(j, "schema");
  const std::string shape = som::jsonStrOr(j, "shape");
  c.shape = shape.empty() ? "value" : shape;
  c.itemKey = som::jsonStrOr(j, "itemKey");
  return c;
}

inline std::string message(const std::string& m) {
  return m.rfind(som::kSpecEmbeddedParserPrefix, 0) == 0 ? "null"
                                                         : cj::str(m);
}

inline std::string finding(const som::SpecEmbeddedFinding& f) {
  return cj::obj({{"code", cj::str(f.code)},
                  {"line", cj::optInt(f.line)},
                  {"message", message(f.message)}});
}

inline std::string findings(const std::vector<som::SpecEmbeddedFinding>& v) {
  std::vector<std::string> out;
  for (const auto& f : v)
    out.push_back(finding(f));
  return cj::arr(out);
}

/* The content store of `doc`, sorted by path. */
inline std::string contentOf(const som::SpecDocument& doc) {
  cj::Obj o;
  for (const std::string& p : doc.contentPaths())
    o.emplace_back(p, cj::str(doc.content(p)));
  return cj::obj(o);
}

inline std::string relative(const std::string& file, const std::string& dir) {
  const std::string abs = normalize(absolute(file));
  const std::string base = normalize(absolute(dir));
  return abs.rfind(base + "/", 0) == 0 ? abs.substr(base.size() + 1) : file;
}

inline som::SpecDocument withContent(const som::JsonRef& c) {
  som::SpecDocument doc;
  som::JsonRef m = som::jsonGet(c, "content");
  if (m != nullptr && m->type == som::JsonType::Object) {
    for (const auto& kv : m->object)
      doc.setContent(kv.first, cj::dart(kv.second));
  }
  return doc;
}

inline som::SpecDocument stored(const som::JsonRef& c) {
  som::SpecDocument doc;
  if (const std::string* text = cj::strAt(c, "stored"))
    doc.setContent(som::jsonStrOr(c, "path"), *text);
  return doc;
}

inline const som::SomMetaTree& rootTree(const Ctx& ctx) {
  static std::map<const som::SpecModel*, std::unique_ptr<som::SomMetaTree>>
      trees;
  auto& t = trees[ctx.model.get()];
  if (!t) {
    std::string err;
    t = som::somBuildMetaTree(*ctx.model, "", &err);
    if (!t)
      throw std::runtime_error("meta tree: " + err);
  }
  return *t;
}

/* The outcome of case `c`, as the JSON text of its `expect`'s shape. */
inline std::string runCase(const som::JsonRef& c, const Ctx& ctx) {
  som::SpecSchemaResolver res = resolver(c, ctx);
  const std::string path = som::jsonStrOr(c, "path");
  const std::string kind = som::jsonStrOr(c, "kind");
  cj::Obj out;
  if (kind == "parse") {
    som::SpecEmbeddedParse p =
        som::parseEmbeddedYaml(som::jsonStrOr(c, "text"));
    out.emplace_back("ok", cj::boolean(p.ok()));
    if (p.ok()) {
      out.emplace_back("value", cj::text(p.value));
    } else {
      std::vector<std::string> lines;
      for (const auto& e : p.errors)
        lines.push_back(cj::optInt(e.second));
      out.emplace_back("errors", cj::arr(lines));
    }
    out.emplace_back("commentLine", cj::optInt(p.commentLine));
    if (som::jsonBoolOr(c, "lines") && p.ok()) {
      cj::Obj lines;
      for (const auto& l : p.lines)
        cj::put(lines, l.first, cj::integer(l.second));
      out.emplace_back("lines", cj::obj(lines));
    }
    return cj::obj(out);
  }
  if (kind == "write" || kind == "rewrite") {
    std::optional<som::SpecEmbeddedContent> def =
        content(som::jsonGet(c, "content"));
    if (kind == "write") {
      som::JsonRef value = som::jsonGet(c, "value");
      const std::string text =
          som::writeEmbeddedYaml(value, som::embeddedSchemaView(def, res));
      som::SpecEmbeddedParse back = som::parseEmbeddedYaml(text);
      if (!back.ok() || !cj::same(back.value, value))
        throw std::runtime_error(som::jsonStrOr(c, "name") +
                                 ": the written text does not read back");
      out.emplace_back("text", cj::str(text));
      return cj::obj(out);
    }
    const std::string text = som::jsonStrOr(c, "text");
    const std::string written = som::writeEmbeddedYaml(
        som::parseEmbeddedYaml(text).value, som::embeddedSchemaView(def, res));
    out.emplace_back("text", cj::str(written));
    out.emplace_back("unchanged", cj::boolean(written == text));
    return cj::obj(out);
  }
  if (kind == "check") {
    som::JsonRef first = som::jsonGet(c, "firstLine");
    out.emplace_back(
        "findings",
        findings(som::checkEmbeddedYaml(
            som::jsonStrOr(c, "text"), *content(som::jsonGet(c, "content")),
            res, som::jsonStrOr(c, "sectionId"),
            first != nullptr ? static_cast<int>(*som::jsonAsI64(first)) : 1)));
    return cj::obj(out);
  }
  if (kind == "setEmbedded") {
    som::SpecDocument doc = stored(c);
    try {
      som::specSetEmbedded(doc, path, som::jsonGet(c, "value"), *ctx.model,
                           &res);
      out.emplace_back("text", cj::optStr(doc.contentOpt(path)));
    } catch (const som::SpecEmbeddedException& e) {
      out.emplace_back("refused", cj::str(e.code));
      out.emplace_back("findings", findings(e.findings));
      out.emplace_back("stored", cj::optStr(doc.contentOpt(path)));
    }
    return cj::obj(out);
  }
  if (kind == "embedded") {
    try {
      out.emplace_back("value", cj::text(som::specEmbedded(stored(c), path)));
    } catch (const som::SpecEmbeddedException& e) {
      out.emplace_back("error", cj::str(e.code));
    }
    return cj::obj(out);
  }
  if (kind == "entry") {
    out.emplace_back("entry",
                     cj::text(som::specEmbeddedEntry(
                         stored(c), path, som::jsonStrOr(c, "key"), *ctx.model)));
    return cj::obj(out);
  }
  if (kind == "validate") {
    som::SpecDocument doc = withContent(c);
    std::vector<std::string> errors;
    for (const som::SpecValidationError& e :
         som::validateDocument(*ctx.model, doc, &res)) {
      errors.push_back(cj::obj({{"path", cj::str(e.path)},
                                {"code", cj::str(e.code)},
                                {"line", cj::optInt(e.line)},
                                {"message", message(e.message)},
                                {"warning", cj::boolean(e.isWarning())}}));
    }
    out.emplace_back("errors", cj::arr(errors));
    return cj::obj(out);
  }
  if (kind == "yaml" || kind == "yamlMarkdown") {
    const som::SomMetaTree& tree = rootTree(ctx);
    const std::string yaml = som::jsonStrOr(c, "yaml");
    som::SpecYamlContents decoded;
    std::string err;
    if (!som::decodeYaml(yaml, tree, &decoded, &err, &res))
      throw std::runtime_error("decode: " + err);
    if (kind == "yaml") {
      std::optional<std::string> encoded =
          som::encodeYaml(decoded.document, tree, "", &err, nullptr, &res);
      if (!encoded)
        throw std::runtime_error("encode: " + err);
      out.emplace_back("content", contentOf(decoded.document));
      out.emplace_back("encoded", cj::str(*encoded));
      return cj::obj(out);
    }
    const std::string markdown = som::markdownExportRoot(
        *ctx.model, decoded.document, ctx.model->roots.front());
    som::SpecDocument back;
    back.applyMarkdownResult(som::markdownParse(*ctx.model, markdown));
    std::optional<std::string> again = som::encodeYaml(
        back, tree, decoded.modelVersion, &err, nullptr, &res);
    if (!again)
      throw std::runtime_error("encode: " + err);
    out.emplace_back("markdown", cj::str(markdown));
    out.emplace_back("yaml", cj::str(*again));
    out.emplace_back("unchanged", cj::boolean(*again == yaml));
    return cj::obj(out);
  }
  if (kind == "markdown") {
    som::SpecDocument doc;
    doc.applyMarkdownResult(
        som::markdownParse(*ctx.model, som::jsonStrOr(c, "markdown")), true);
    out.emplace_back("content", contentOf(doc));
    out.emplace_back("exported",
                     cj::str(som::markdownExportRoot(*ctx.model, doc,
                                                     ctx.model->roots.front())));
    return cj::obj(out);
  }
  if (kind == "docspecs") {
    std::string err;
    std::optional<som::DocSpecsSchema> schema =
        som::docspecsSchemaFromYamlText(ctx.docSpecsSchema, &err);
    if (!schema)
      throw std::runtime_error("docspecs schema: " + err);
    som::DocSpecsValidator validator(*schema, false, &res);
    std::vector<som::DocSpecsViolation> violations;
    validator.validateMarkdown(som::jsonStrOr(c, "markdown"), violations);
    std::vector<std::string> vs;
    for (const som::DocSpecsViolation& v : violations) {
      if (v.rule.rfind("embedded", 0) != 0)
        continue;
      vs.push_back(cj::obj(
          {{"rule", cj::str(v.rule)},
           {"sectionId", v.sectionId.empty() ? "null" : cj::str(v.sectionId)},
           {"line", cj::integer(static_cast<long long>(v.line))},
           {"message", message(v.message)},
           {"warning", cj::boolean(v.isWarning())}}));
    }
    out.emplace_back("violations", cj::arr(vs));
    return cj::obj(out);
  }
  if (kind == "docspecsSchema") {
    std::string err;
    std::optional<som::DocSpecsSchema> s =
        som::docspecsSchemaFromYamlText(som::jsonStrOr(c, "schema"), &err);
    out.emplace_back("error", s ? "null" : cj::str(err));
    return cj::obj(out);
  }
  if (kind == "boundWrite") {
    som::SpecDocument doc = withContent(c);
    doc.setEmbeddedBinding(
        std::make_shared<som::SpecEmbeddedBinding>(*ctx.model, &res));
    std::vector<std::string> results;
    som::JsonRef writes = som::jsonGet(c, "writes");
    for (std::size_t i = 0; i < som::jsonArrayLen(writes); i++) {
      som::JsonRef w = som::jsonArrayAt(writes, i);
      const std::string p = som::jsonStrOr(w, "path");
      try {
        doc.setContent(p, som::jsonStrOr(w, "text"));
        results.push_back(cj::obj({{"text", cj::optStr(doc.contentOpt(p))}}));
      } catch (const som::SpecEmbeddedException& e) {
        results.push_back(cj::obj(
            {{"refused", cj::str(e.code)}, {"message", message(e.what())}}));
      }
    }
    out.emplace_back("results", cj::arr(results));
    return cj::obj(out);
  }
  if (kind == "review") {
    som::SpecDocument doc = withContent(c);
    doc.setEmbeddedBinding(
        std::make_shared<som::SpecEmbeddedBinding>(*ctx.model, &res));
    som::SpecReviewAnnotations review(doc);
    const std::string op = som::jsonStrOr(c, "op");
    som::SpecMarkReport report = op == "acceptAll"   ? review.acceptAllMarks()
                                 : op == "rejectAll" ? review.rejectAllMarks()
                                                     : review.removeAllAnnotations();
    std::vector<std::string> applied, refused;
    for (const som::SpecMarkOutcome& a : report.applied)
      applied.push_back(cj::str(a.path));
    for (const som::SpecMarkRefusal& r : report.refused)
      refused.push_back(r.toJson());
    out.emplace_back("applied", cj::arr(applied));
    out.emplace_back("refused", cj::arr(refused));
    out.emplace_back("content", contentOf(doc));
    return cj::obj(out);
  }
  if (kind == "resolve") {
    som::SpecResolvedSchemaRef found = res.resolve(som::jsonStrOr(c, "schema"));
    if (found == nullptr) {
      out.emplace_back("found", "false");
      return cj::obj(out);
    }
    out.emplace_back("found", "true");
    out.emplace_back("source", cj::str(found->source));
    if (found->uri.rfind("file:", 0) == 0)
      out.emplace_back("file", cj::str(relative(found->file, ctx.corpusDir)));
    else
      out.emplace_back("uri", cj::str(found->uri));
    if (found->source == "override")
      cj::put(out, "file", cj::str(relative(found->file, ctx.corpusDir)));
    return cj::obj(out);
  }
  throw std::runtime_error("unknown case kind " + kind);
}

inline void findingLines(std::string& b, const char* tag,
                         const som::JsonRef& list) {
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef f = som::jsonArrayAt(list, i);
    som::JsonRef code = som::jsonGet(f, "code");
    if (code == nullptr)
      code = som::jsonGet(f, "rule");
    b += std::string(tag) + "\t" + cj::dart(code) + "\t" +
         cj::opt(som::jsonGet(f, "line")) + "\t" +
         cj::opt(som::jsonGet(f, "message")) + "\n";
  }
}

/* The log of every case, as `embeddedLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM embedded sections \xE2\x80\x94 corpus/embedded_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    const std::string kind = som::jsonStrOr(c, "kind");
    auto g = [&e](const std::string& k) { return som::jsonGet(e, k); };
    auto has = [&e](const std::string& k) {
      if (e == nullptr)
        return false;
      for (const auto& kv : e->object) {
        if (kv.first == k)
          return true;
      }
      return false;
    };
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (kind == "parse") {
      w("OK\t" + cj::dart(g("ok")));
      if (som::jsonBoolOr(e, "ok"))
        w("VALUE\t" + cj::text(g("value")));
      som::JsonRef errors = g("errors");
      for (std::size_t k = 0; k < som::jsonArrayLen(errors); k++)
        w("ERROR\t" + cj::opt(som::jsonArrayAt(errors, k)));
      w("COMMENT\t" + cj::opt(g("commentLine")));
      som::JsonRef lines = g("lines");
      if (lines != nullptr && lines->type == som::JsonType::Object) {
        for (const auto& kv : lines->object)
          w("LINE\t" + (kv.first.empty() ? std::string("/") : kv.first) + "\t" +
            cj::dart(kv.second));
      }
    } else if (kind == "write") {
      w("TEXT\t" + cj::esc(som::jsonStrOr(e, "text")));
    } else if (kind == "rewrite") {
      w("TEXT\t" + cj::esc(som::jsonStrOr(e, "text")));
      w("UNCHANGED\t" + cj::dart(g("unchanged")));
    } else if (kind == "check") {
      findingLines(b, "F", g("findings"));
    } else if (kind == "setEmbedded") {
      if (has("refused")) {
        w("REFUSED\t" + cj::dart(g("refused")));
        findingLines(b, "F", g("findings"));
        w("STORED\t" + cj::opt(g("stored")));
      } else {
        w("TEXT\t" + cj::opt(g("text")));
      }
    } else if (kind == "embedded") {
      if (has("error"))
        w("ERROR\t" + cj::dart(g("error")));
      else
        w("VALUE\t" + cj::text(g("value")));
    } else if (kind == "entry") {
      w("ENTRY\t" + cj::text(g("entry")));
    } else if (kind == "validate") {
      som::JsonRef errors = g("errors");
      for (std::size_t k = 0; k < som::jsonArrayLen(errors); k++) {
        som::JsonRef f = som::jsonArrayAt(errors, k);
        w("E\t" + cj::dart(som::jsonGet(f, "path")) + "\t" +
          cj::dart(som::jsonGet(f, "code")) + "\t" +
          cj::opt(som::jsonGet(f, "line")) + "\t" +
          cj::dart(som::jsonGet(f, "warning")) + "\t" +
          cj::opt(som::jsonGet(f, "message")));
      }
    } else if (kind == "yaml" || kind == "markdown") {
      som::JsonRef content = g("content");
      if (content != nullptr) {
        for (const auto& kv : content->object)
          w("C\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
      }
      if (kind == "yaml")
        w("ENCODED\t" + cj::esc(som::jsonStrOr(e, "encoded")));
      else
        w("EXPORTED\t" + cj::esc(som::jsonStrOr(e, "exported")));
    } else if (kind == "yamlMarkdown") {
      w("MARKDOWN\t" + cj::esc(som::jsonStrOr(e, "markdown")));
      w("YAML\t" + cj::esc(som::jsonStrOr(e, "yaml")));
      w("UNCHANGED\t" + cj::dart(g("unchanged")));
    } else if (kind == "docspecs") {
      som::JsonRef vs = g("violations");
      for (std::size_t k = 0; k < som::jsonArrayLen(vs); k++) {
        som::JsonRef f = som::jsonArrayAt(vs, k);
        w("V\t" + cj::dart(som::jsonGet(f, "rule")) + "\t" +
          cj::opt(som::jsonGet(f, "sectionId")) + "\t" +
          cj::dart(som::jsonGet(f, "line")) + "\t" +
          cj::dart(som::jsonGet(f, "warning")) + "\t" +
          cj::opt(som::jsonGet(f, "message")));
      }
    } else if (kind == "docspecsSchema") {
      w("ERROR\t" + cj::opt(g("error")));
    } else if (kind == "boundWrite") {
      som::JsonRef results = g("results");
      for (std::size_t k = 0; k < som::jsonArrayLen(results); k++) {
        som::JsonRef r = som::jsonArrayAt(results, k);
        if (som::jsonGet(r, "refused") != nullptr)
          w("W\t" + std::to_string(k) + "\tREFUSED\t" +
            cj::dart(som::jsonGet(r, "refused")) + "\t" +
            cj::opt(som::jsonGet(r, "message")));
        else
          w("W\t" + std::to_string(k) + "\tTEXT\t" +
            cj::opt(som::jsonGet(r, "text")));
      }
    } else if (kind == "review") {
      som::JsonRef applied = g("applied");
      for (std::size_t k = 0; k < som::jsonArrayLen(applied); k++)
        w("APPLIED\t" + cj::dart(som::jsonArrayAt(applied, k)));
      som::JsonRef refused = g("refused");
      for (std::size_t k = 0; k < som::jsonArrayLen(refused); k++) {
        som::JsonRef r = som::jsonArrayAt(refused, k);
        w("REFUSED\t" + cj::dart(som::jsonGet(r, "path")) + "\t" +
          cj::dart(som::jsonGet(r, "code")) + "\t" +
          cj::opt(som::jsonGet(r, "message")));
      }
      som::JsonRef content = g("content");
      if (content != nullptr) {
        for (const auto& kv : content->object)
          w("C\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
      }
    } else if (kind == "resolve") {
      w("FOUND\t" + cj::dart(g("found")) + "\t" + cj::opt(g("source")) + "\t" +
        cj::opt(g("uri")) + "\t" + cj::opt(g("file")));
    }
  }
  return b;
}

} // namespace emb

/* The embedded-sections tier: embedded_cases.json, every case kind. */
static void test_embedded(Checker& c) {
  som::JsonPtr file = read_json("embedded_cases.json");
  emb::Ctx ctx;
  ctx.corpusDir = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  ctx.overrideDirs = cj::strList(som::jsonGet(file, "overrideDirs"));
  ctx.docSpecsSchema = som::jsonStrOr(file, "docspecsSchema");
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "embedded." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(emb::runCase(cc, ctx));
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
      outcome = cj::parse("{}");
    }
    outcomes.push_back(outcome);
    if (!outcome->object.empty()) {
      som::JsonRef want = som::jsonGet(cc, "expect");
      c.check(name, cj::same(outcome, want),
              "got " + cj::text(outcome) + " want " + cj::text(want));
    }
  }
  cj::checkLog(c, "embedded", "embedded", emb::log(cases, outcomes),
               "UPDATE_EMBEDDED");
}
