import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.TreeSet;
import tom_som_runtime.DocSpecsSchema;
import tom_som_runtime.DocSpecsValidator;
import tom_som_runtime.DocSpecsViolation;
import tom_som_runtime.Json;
import tom_som_runtime.SomMetaBridge;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentMarkdown;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecEmbeddedBinding;
import tom_som_runtime.SpecEmbeddedCheck;
import tom_som_runtime.SpecEmbeddedContent;
import tom_som_runtime.SpecEmbeddedException;
import tom_som_runtime.SpecEmbeddedFinding;
import tom_som_runtime.SpecEmbeddedParse;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecMarkOutcome;
import tom_som_runtime.SpecMarkRefusal;
import tom_som_runtime.SpecMarkReport;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecResolvedSchema;
import tom_som_runtime.SpecReviewAnnotations;
import tom_som_runtime.SpecSchemaResolver;
import tom_som_runtime.SpecValidationError;
import tom_som_runtime.SpecValidator;
import tom_som_runtime.SpecYamlContents;

/**
 * The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7, SOM
 * §12.3 rule 8): {@code tom_som_conformance/corpus/embedded_cases.json}, its
 * model {@code embedded.meta.json}, its schemas ({@code embedded_schemas/}, the
 * override folder of every case, and {@code embedded_override/}, one case's),
 * replayed as the Dart reference ({@code
 * tom_som_dart_runtime/test/embedded_case_runner.dart}) replays them: every
 * case's outcome against its {@code expect} (key order aside), and the log of
 * the outcomes — {@code golden/embedded/java.log} — against the committed file
 * and byte for byte against {@code golden/embedded/dart.log}.
 *
 * <p>{@code UPDATE_EMBEDDED=1} rewrites {@code java.log} from the outcomes.
 *
 * <p>The case file is read with every JSON object in its written order ({@link
 * Json} keeps it): a value's key order is part of what the canonical writing is
 * checked against.
 *
 * <p>Run alone with {@code java -cp build EmbeddedCaseRunner
 * ../tom_som_conformance/corpus}; the conformance runner runs it as one of its
 * tiers ({@link #run}).
 */
public final class EmbeddedCaseRunner {
  private EmbeddedCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  /** The log format version. */
  private static final int LOG_FORMAT = 1;

  private static final String PARSER_PREFIX = SpecEmbeddedParse.PARSER_PREFIX;

  /** The context every case of the file shares. */
  private static final class Ctx {
    Path corpusDir;
    SpecModel model;
    List<Object> overrideDirs;
    String docSpecsSchema;
  }

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return (Map<String, Object>) o;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return (List<Object>) o;
  }

  private static String str(Map<String, Object> m, String key) {
    return (String) m.get(key);
  }

  private static SpecSchemaResolver resolver(Map<String, Object> c, Ctx ctx) {
    Object own = c.get("overrideDirs");
    List<Object> dirs = own instanceof List ? list(own) : ctx.overrideDirs;
    List<String> overrides = new ArrayList<>();
    for (Object d : dirs) {
      overrides.add(ctx.corpusDir + "/" + d);
    }
    return new SpecSchemaResolver(overrides, ctx.corpusDir.toString(), null);
  }

  private static SpecEmbeddedContent content(Map<String, Object> json) {
    return new SpecEmbeddedContent(
        str(json, "mediaType"), str(json, "schema"), str(json, "shape"), str(json, "itemKey"));
  }

  private static Map<String, Object> finding(SpecEmbeddedFinding f) {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", f.code);
    out.put("line", f.line);
    out.put("message", f.message.startsWith(PARSER_PREFIX) ? null : f.message);
    return out;
  }

  private static Map<String, Object> contentOf(SpecDocument doc) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (String p : new TreeSet<>(doc.contentPaths())) {
      out.put(p, doc.content(p));
    }
    return out;
  }

  private static String relative(String file, Path dir) {
    Path abs = Paths.get(file).toAbsolutePath().normalize();
    Path base = dir.toAbsolutePath().normalize();
    return abs.startsWith(base) ? base.relativize(abs).toString().replace('\\', '/') : file;
  }

  private static SpecDocument withContent(Map<String, Object> c) {
    SpecDocument doc = new SpecDocument();
    for (Map.Entry<String, Object> e : map(c.get("content")).entrySet()) {
      doc.setContent(e.getKey(), String.valueOf(e.getValue()));
    }
    return doc;
  }

  /** The outcome of case {@code c}, in the shape of its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, Ctx ctx) {
    SpecSchemaResolver resolver = resolver(c, ctx);
    Map<String, Object> out = new LinkedHashMap<>();
    String path = str(c, "path");
    switch (str(c, "kind")) {
      case "parse": {
        SpecEmbeddedParse p = SpecEmbeddedParse.parse(str(c, "text"));
        out.put("ok", p.ok());
        if (p.ok()) {
          out.put("value", p.value);
        } else {
          List<Object> lines = new ArrayList<>();
          for (SpecEmbeddedParse.Problem e : p.errors) {
            lines.add(e.line);
          }
          out.put("errors", lines);
        }
        out.put("commentLine", p.commentLine);
        if (Boolean.TRUE.equals(c.get("lines")) && p.ok()) {
          out.put("lines", new LinkedHashMap<String, Object>(p.lines));
        }
        return out;
      }
      case "write": {
        Object contentJson = c.get("content");
        SpecEmbeddedContent def = contentJson == null ? null : content(map(contentJson));
        Object value = c.get("value");
        String text =
            SpecEmbedded.writeEmbeddedYaml(value, SpecEmbedded.embeddedSchemaView(def, resolver));
        SpecEmbeddedParse back = SpecEmbeddedParse.parse(text);
        if (!back.ok() || !sameJson(back.value, value)) {
          throw new IllegalStateException(str(c, "name") + ": the written text does not read back");
        }
        out.put("text", text);
        return out;
      }
      case "rewrite": {
        Object contentJson = c.get("content");
        SpecEmbeddedContent def = contentJson == null ? null : content(map(contentJson));
        String text = str(c, "text");
        String written =
            SpecEmbedded.writeEmbeddedYaml(
                SpecEmbeddedParse.parse(text).value, SpecEmbedded.embeddedSchemaView(def, resolver));
        out.put("text", written);
        out.put("unchanged", written.equals(text));
        return out;
      }
      case "check": {
        Object firstLine = c.get("firstLine");
        List<Object> findings = new ArrayList<>();
        for (SpecEmbeddedFinding f :
            SpecEmbeddedCheck.checkYaml(
                str(c, "text"),
                content(map(c.get("content"))),
                resolver,
                str(c, "sectionId"),
                firstLine instanceof Number ? ((Number) firstLine).intValue() : 1)) {
          findings.add(finding(f));
        }
        out.put("findings", findings);
        return out;
      }
      case "setEmbedded": {
        SpecDocument doc = stored(c);
        try {
          SpecEmbedded.setEmbedded(doc, path, c.get("value"), ctx.model, resolver);
          out.put("text", doc.content(path));
        } catch (SpecEmbeddedException e) {
          out.put("refused", e.code);
          List<Object> findings = new ArrayList<>();
          for (SpecEmbeddedFinding f : e.findings) {
            findings.add(finding(f));
          }
          out.put("findings", findings);
          out.put("stored", doc.content(path));
        }
        return out;
      }
      case "embedded":
        try {
          out.put("value", SpecEmbedded.embedded(stored(c), path));
        } catch (SpecEmbeddedException e) {
          out.put("error", e.code);
        }
        return out;
      case "entry":
        out.put("entry", SpecEmbedded.embeddedEntry(stored(c), path, str(c, "key"), ctx.model));
        return out;
      case "validate": {
        SpecDocument doc = withContent(c);
        List<Object> errors = new ArrayList<>();
        for (SpecValidationError e : SpecValidator.validateDocument(ctx.model, doc, resolver)) {
          Map<String, Object> m = new LinkedHashMap<>();
          m.put("path", e.path);
          m.put("code", e.code.value);
          m.put("line", e.line);
          m.put("message", e.message.startsWith(PARSER_PREFIX) ? null : e.message);
          m.put("warning", e.isWarning());
          errors.add(m);
        }
        out.put("errors", errors);
        return out;
      }
      case "yaml": {
        SomMetaTree tree = SomMetaBridge.buildSomMetaTree(ctx.model, null);
        SpecYamlContents decoded = SpecDocumentYaml.decode(str(c, "yaml"), tree, resolver);
        String encoded = SpecDocumentYaml.encode(decoded.document, tree, null, null, resolver);
        out.put("content", contentOf(decoded.document));
        out.put("encoded", encoded);
        return out;
      }
      case "markdown": {
        SpecDocument doc = new SpecDocument();
        doc.applyMarkdownResult(
            new SpecDocumentMarkdown(ctx.model, doc).parse(str(c, "markdown")), true);
        out.put("content", contentOf(doc));
        out.put(
            "exported", new SpecDocumentMarkdown(ctx.model, doc).exportRoot(ctx.model.roots.get(0)));
        return out;
      }
      case "yamlMarkdown": {
        SomMetaTree tree = SomMetaBridge.buildSomMetaTree(ctx.model, null);
        String yaml = str(c, "yaml");
        SpecYamlContents first = SpecDocumentYaml.decode(yaml, tree, resolver);
        String markdown =
            new SpecDocumentMarkdown(ctx.model, first.document).exportRoot(ctx.model.roots.get(0));
        SpecDocument back = new SpecDocument();
        back.applyMarkdownResult(new SpecDocumentMarkdown(ctx.model, back).parse(markdown));
        String again = SpecDocumentYaml.encode(back, tree, first.modelVersion, null, resolver);
        out.put("markdown", markdown);
        out.put("yaml", again);
        out.put("unchanged", again.equals(yaml));
        return out;
      }
      case "docspecs": {
        DocSpecsSchema schema = DocSpecsSchema.fromYamlText(ctx.docSpecsSchema);
        List<Object> violations = new ArrayList<>();
        for (DocSpecsViolation v :
            new DocSpecsValidator(schema, resolver).validateMarkdown(str(c, "markdown"))) {
          if (!v.rule.startsWith("embedded")) {
            continue;
          }
          Map<String, Object> m = new LinkedHashMap<>();
          m.put("rule", v.rule);
          m.put("sectionId", v.sectionId);
          m.put("line", v.line);
          m.put("message", v.message.startsWith(PARSER_PREFIX) ? null : v.message);
          m.put("warning", v.isWarning());
          violations.add(m);
        }
        out.put("violations", violations);
        return out;
      }
      case "docspecsSchema":
        try {
          DocSpecsSchema.fromYamlText(str(c, "schema"));
          out.put("error", null);
        } catch (RuntimeException e) {
          out.put("error", e.getMessage());
        }
        return out;
      case "boundWrite": {
        SpecDocument doc = withContent(c);
        doc.setEmbeddedBinding(new SpecEmbeddedBinding(ctx.model, resolver));
        List<Object> results = new ArrayList<>();
        for (Object wObj : list(c.get("writes"))) {
          Map<String, Object> w = map(wObj);
          String p = str(w, "path");
          Map<String, Object> r = new LinkedHashMap<>();
          try {
            doc.setContent(p, str(w, "text"));
            r.put("text", doc.content(p));
          } catch (SpecEmbeddedException e) {
            r.put("refused", e.code);
            r.put("message", e.getMessage().startsWith(PARSER_PREFIX) ? null : e.getMessage());
          }
          results.add(r);
        }
        out.put("results", results);
        return out;
      }
      case "review": {
        SpecDocument doc = withContent(c);
        doc.setEmbeddedBinding(new SpecEmbeddedBinding(ctx.model, resolver));
        SpecReviewAnnotations review = new SpecReviewAnnotations(doc);
        String op = str(c, "op");
        SpecMarkReport report =
            op.equals("acceptAll")
                ? review.acceptAllMarks()
                : op.equals("rejectAll") ? review.rejectAllMarks() : review.removeAllAnnotations();
        List<Object> applied = new ArrayList<>();
        for (SpecMarkOutcome a : report.applied) {
          applied.add(a.path);
        }
        List<Object> refused = new ArrayList<>();
        for (SpecMarkRefusal r : report.refused) {
          refused.add(r.toJson());
        }
        out.put("applied", applied);
        out.put("refused", refused);
        out.put("content", contentOf(doc));
        return out;
      }
      case "resolve": {
        SpecResolvedSchema found = resolver.resolve(str(c, "schema"));
        if (found == null) {
          out.put("found", false);
          return out;
        }
        out.put("found", true);
        out.put("source", found.source);
        if (found.uri.startsWith("file:")) {
          out.put("file", relative(found.file, ctx.corpusDir));
        } else {
          out.put("uri", found.uri);
        }
        if ("override".equals(found.source)) {
          out.put("file", relative(found.file, ctx.corpusDir));
        }
        return out;
      }
      default:
        throw new IllegalArgumentException("unknown case kind " + c.get("kind"));
    }
  }

  private static SpecDocument stored(Map<String, Object> c) {
    SpecDocument doc = new SpecDocument();
    Object text = c.get("stored");
    if (text instanceof String) {
      doc.setContent(str(c, "path"), (String) text);
    }
    return doc;
  }

  /** JSON equality, key order aside; numbers by value. */
  static boolean sameJson(Object a, Object b) {
    if (a instanceof Number || b instanceof Number) {
      return a instanceof Number
          && b instanceof Number
          && ((Number) a).doubleValue() == ((Number) b).doubleValue();
    }
    if (a instanceof List && b instanceof List) {
      List<Object> x = list(a);
      List<Object> y = list(b);
      if (x.size() != y.size()) {
        return false;
      }
      for (int i = 0; i < x.size(); i++) {
        if (!sameJson(x.get(i), y.get(i))) {
          return false;
        }
      }
      return true;
    }
    if (a instanceof Map && b instanceof Map) {
      Map<String, Object> x = map(a);
      Map<String, Object> y = map(b);
      if (x.size() != y.size()) {
        return false;
      }
      for (Map.Entry<String, Object> e : x.entrySet()) {
        if (!y.containsKey(e.getKey()) || !sameJson(e.getValue(), y.get(e.getKey()))) {
          return false;
        }
      }
      return true;
    }
    return Objects.equals(a, b);
  }

  // --- the log -----------------------------------------------------------------

  /** {@code s} with {@code \}, line feed, carriage return and tab escaped. */
  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /** A value as Dart's string interpolation prints it. */
  private static String dart(Object v) {
    if (v instanceof String) {
      return (String) v;
    }
    if (v instanceof Number) {
      return SpecJsonSchemaChecker.jsonText(v);
    }
    return String.valueOf(v);
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(dart(v));
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /**
   * The log of every case (its kind and name from {@code cases}, its outcome
   * from {@code outcomes}), as {@code embeddedLog} of the Dart runner writes
   * it.
   */
  static String embeddedLog(List<Object> cases, List<Map<String, Object>> outcomes) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM embedded sections — corpus/embedded_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Map<String, Object> c = map(cases.get(i));
      Map<String, Object> e = outcomes.get(i);
      String kind = str(c, "kind");
      w.accept("CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      switch (kind) {
        case "parse":
          w.accept("OK\t" + e.get("ok"));
          if (Boolean.TRUE.equals(e.get("ok"))) {
            w.accept("VALUE\t" + jsonText(e.get("value")));
          }
          if (e.get("errors") != null) {
            for (Object l : list(e.get("errors"))) {
              w.accept("ERROR\t" + opt(l));
            }
          }
          w.accept("COMMENT\t" + opt(e.get("commentLine")));
          if (e.get("lines") instanceof Map) {
            for (Map.Entry<String, Object> l : map(e.get("lines")).entrySet()) {
              w.accept("LINE\t" + (l.getKey().isEmpty() ? "/" : l.getKey()) + "\t" + dart(l.getValue()));
            }
          }
          break;
        case "write":
          w.accept("TEXT\t" + esc((String) e.get("text")));
          break;
        case "rewrite":
          w.accept("TEXT\t" + esc((String) e.get("text")));
          w.accept("UNCHANGED\t" + e.get("unchanged"));
          break;
        case "check":
          findings(w, "F", e.get("findings"));
          break;
        case "setEmbedded":
          if (e.containsKey("refused")) {
            w.accept("REFUSED\t" + e.get("refused"));
            findings(w, "F", e.get("findings"));
            w.accept("STORED\t" + opt(e.get("stored")));
          } else {
            w.accept("TEXT\t" + opt(e.get("text")));
          }
          break;
        case "embedded":
          if (e.containsKey("error")) {
            w.accept("ERROR\t" + e.get("error"));
          } else {
            w.accept("VALUE\t" + jsonText(e.get("value")));
          }
          break;
        case "entry":
          w.accept("ENTRY\t" + jsonText(e.get("entry")));
          break;
        case "validate":
          for (Object fObj : list(e.get("errors"))) {
            Map<String, Object> f = map(fObj);
            w.accept(
                "E\t" + f.get("path") + "\t" + f.get("code") + "\t" + opt(f.get("line")) + "\t"
                    + f.get("warning") + "\t" + opt(f.get("message")));
          }
          break;
        case "yaml":
          for (Map.Entry<String, Object> x : map(e.get("content")).entrySet()) {
            w.accept("C\t" + x.getKey() + "\t" + esc(dart(x.getValue())));
          }
          w.accept("ENCODED\t" + esc((String) e.get("encoded")));
          break;
        case "markdown":
          for (Map.Entry<String, Object> x : map(e.get("content")).entrySet()) {
            w.accept("C\t" + x.getKey() + "\t" + esc(dart(x.getValue())));
          }
          w.accept("EXPORTED\t" + esc((String) e.get("exported")));
          break;
        case "yamlMarkdown":
          w.accept("MARKDOWN\t" + esc((String) e.get("markdown")));
          w.accept("YAML\t" + esc((String) e.get("yaml")));
          w.accept("UNCHANGED\t" + e.get("unchanged"));
          break;
        case "docspecs":
          for (Object fObj : list(e.get("violations"))) {
            Map<String, Object> f = map(fObj);
            w.accept(
                "V\t" + f.get("rule") + "\t" + opt(f.get("sectionId")) + "\t" + f.get("line") + "\t"
                    + f.get("warning") + "\t" + opt(f.get("message")));
          }
          break;
        case "docspecsSchema":
          w.accept("ERROR\t" + opt(e.get("error")));
          break;
        case "boundWrite": {
          List<Object> results = list(e.get("results"));
          for (int k = 0; k < results.size(); k++) {
            Map<String, Object> r = map(results.get(k));
            if (r.containsKey("refused")) {
              w.accept("W\t" + k + "\tREFUSED\t" + r.get("refused") + "\t" + opt(r.get("message")));
            } else {
              w.accept("W\t" + k + "\tTEXT\t" + opt(r.get("text")));
            }
          }
          break;
        }
        case "review":
          for (Object p : list(e.get("applied"))) {
            w.accept("APPLIED\t" + p);
          }
          for (Object rObj : list(e.get("refused"))) {
            Map<String, Object> r = map(rObj);
            w.accept("REFUSED\t" + r.get("path") + "\t" + r.get("code") + "\t" + opt(r.get("message")));
          }
          for (Map.Entry<String, Object> x : map(e.get("content")).entrySet()) {
            w.accept("C\t" + x.getKey() + "\t" + esc(dart(x.getValue())));
          }
          break;
        case "resolve":
          w.accept(
              "FOUND\t" + e.get("found") + "\t" + opt(e.get("source")) + "\t" + opt(e.get("uri"))
                  + "\t" + opt(e.get("file")));
          break;
        default:
          break;
      }
    }
    return b.toString();
  }

  private static void findings(java.util.function.Consumer<String> w, String tag, Object list) {
    if (list == null) {
      return;
    }
    for (Object fObj : list(list)) {
      Map<String, Object> f = map(fObj);
      Object code = f.containsKey("code") ? f.get("code") : f.get("rule");
      w.accept(tag + "\t" + dart(code) + "\t" + opt(f.get("line")) + "\t" + opt(f.get("message")));
    }
  }

  // --- the tier ----------------------------------------------------------------

  private static String firstDiff(String actual, String expected) {
    String[] a = actual.split("\n", -1);
    String[] e = expected.split("\n", -1);
    for (int i = 0; i < Math.max(a.length, e.length); i++) {
      String x = i < a.length ? a[i] : "<EOF>";
      String y = i < e.length ? e[i] : "<EOF>";
      if (!x.equals(y)) {
        return "first diff at line " + (i + 1) + ": got " + Json.write(x) + " want " + Json.write(y);
      }
    }
    return "";
  }

  /**
   * Replays {@code embedded_cases.json} below {@code corpus}: each case against
   * its {@code expect}, the log against {@code golden/embedded/java.log}
   * (rewritten with {@code UPDATE_EMBEDDED=1}) and against {@code
   * golden/embedded/dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> file =
        map(Json.parse(read(corpusDir.resolve("embedded_cases.json"))));
    Ctx ctx = new Ctx();
    ctx.corpusDir = corpusDir;
    ctx.model = SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(file, "model"))))));
    ctx.overrideDirs = list(file.get("overrideDirs"));
    ctx.docSpecsSchema = str(file, "docspecsSchema");
    List<Object> cases = list(file.get("cases"));
    List<Map<String, Object>> outcomes = new ArrayList<>();
    for (Object cObj : cases) {
      Map<String, Object> c = map(cObj);
      String name = "embedded." + str(c, "name");
      Map<String, Object> outcome;
      try {
        outcome = runCase(c, ctx);
      } catch (RuntimeException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        outcome = new LinkedHashMap<>();
      }
      outcomes.add(outcome);
      Object expect = c.get("expect");
      if (!outcome.isEmpty()) {
        check.check(
            name,
            sameJson(outcome, expect),
            "got " + jsonText(outcome) + " want " + jsonText(expect));
      }
    }
    String log = embeddedLog(cases, outcomes);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("embedded");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_EMBEDDED"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "embedded.log == golden/embedded/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_EMBEDDED=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("embedded.log == golden/embedded/dart.log", log.equals(dart), firstDiff(log, dart));
  }

  private static String read(Path p) throws IOException {
    return new String(Files.readAllBytes(p), StandardCharsets.UTF_8);
  }

  public static void main(String[] args) throws IOException {
    Path corpus = Paths.get(args.length > 0 ? args[0] : "../tom_som_conformance/corpus");
    int[] passed = {0};
    List<String> failed = new ArrayList<>();
    run(
        corpus,
        (name, ok, detail) -> {
          if (ok) {
            passed[0]++;
          } else {
            failed.add(detail == null || detail.isEmpty() ? name : name + ": " + detail);
          }
        });
    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + (passed[0] + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed[0] + " embedded checks passed");
  }
}
