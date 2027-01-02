import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.regex.Pattern;
import tom_som_runtime.Json;
import tom_som_runtime.SomMetaBridge;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecDocumentSetError;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;
import tom_som_runtime.SpecReleaseChecks;
import tom_som_runtime.SpecReleaseFinding;
import tom_som_runtime.SpecRoot;
import tom_som_runtime.SpecValidationCode;
import tom_som_runtime.SpecValidationError;
import tom_som_runtime.SpecValidator;

/**
 * The release-checks tier of the conformance corpus ({@code
 * tom_specs_model_rules.md} §2.7, the release document {@code PRM} and its
 * checks; SOM §11.2 and SOM §12.3, the heading change ids {@code changes}):
 * {@code tom_som_conformance/corpus/release_check_cases.json}, its model {@code
 * release.meta.json}, its documents {@code release/release.sbp.tomspecs.yaml}
 * and {@code release/release.prm.tomspecs.yaml}, replayed as the Dart reference
 * ({@code tom_som_dart_runtime/test/release_case_runner.dart}) replays them:
 * every case's outcome against its {@code expect} (compared as compact JSON, key
 * order included), and the log of the outcomes — {@code golden/release/java.log}
 * — against the committed file and byte for byte against {@code
 * golden/release/dart.log}.
 *
 * <p>{@code UPDATE_RELEASE=1} rewrites {@code java.log} from the outcomes.
 *
 * <p>A case's documents are corpus files, each named in the set by its file
 * name; its {@code edits} ({@code formField}, {@code content}, {@code
 * embedded}, {@code changes}, {@code clear}, {@code removeItem}) are applied in
 * order before the operation. The case file is read with every JSON object in
 * its written order ({@link Json} keeps it), so an embedded value keeps its key
 * order.
 *
 * <p>Run alone with {@code java -cp build ReleaseCaseRunner
 * ../tom_som_conformance/corpus}; the conformance runner runs it as one of its
 * tiers ({@link #run}).
 */
public final class ReleaseCaseRunner {
  private ReleaseCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  /** The log format version. */
  private static final int LOG_FORMAT = 1;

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

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }

  private static List<Object> edits(Object v) {
    return v instanceof List ? list(v) : List.of();
  }

  /** What every case of the corpus is replayed with. */
  private static final class Ctx {
    final Path corpusDir;
    final SpecModel model;
    private final Map<String, SomMetaTree> trees = new HashMap<>();

    Ctx(Path corpusDir, SpecModel model) {
      this.corpusDir = corpusDir;
      this.model = model;
    }

    SomMetaTree tree(String rootType) {
      return trees.computeIfAbsent(rootType, t -> SomMetaBridge.buildSomMetaTree(model, t));
    }

    /** The document of the corpus file {@code file}, read from YAML. */
    SpecDocument load(String file) throws IOException {
      String text = read(corpusDir.resolve(file));
      for (SpecRoot r : model.roots) {
        Pattern p =
            Pattern.compile(
                "(?m)^\\s*"
                    + Pattern.quote(r.sectionId == null ? "" : r.sectionId)
                    + " "
                    + Pattern.quote(r.type)
                    + ":");
        if (p.matcher(text).find()) {
          return SpecDocument.fromYaml(text, tree(r.type));
        }
      }
      throw new IllegalStateException(file + ": no root of the model");
    }

    /**
     * The documents of {@code files}, each named by its file name, with {@code
     * edits} applied; {@code name}, given for one file, renames its document
     * after the edits.
     */
    Map<String, SpecDocument> documents(List<String> files, List<Object> edits, String name)
        throws IOException {
      Map<String, SpecDocument> docs = new LinkedHashMap<>();
      for (String f : files) {
        docs.put(f.substring(f.lastIndexOf('/') + 1), load(f));
      }
      for (Object eo : edits) {
        Map<String, Object> e = map(eo);
        SpecDocument d = docs.get(str(e, "document"));
        if (d == null) {
          throw new IllegalStateException("edit of an unknown document " + str(e, "document"));
        }
        String p = str(e, "path");
        switch (str(e, "op")) {
          case "formField":
            d.setFormField(p, str(e, "field"), str(e, "value"));
            break;
          case "content":
            d.setContent(p, str(e, "value"));
            break;
          case "embedded":
            SpecEmbedded.setEmbedded(d, p, e.get("value"), model, null);
            break;
          case "changes":
            d.setChanges(p, strs(e.get("value")));
            break;
          case "clear":
            d.removeValuesUnder(p);
            break;
          case "removeItem":
            d.removeListItem(p);
            break;
          default:
            throw new IllegalStateException("unknown edit " + str(e, "op"));
        }
      }
      if (name != null) {
        if (docs.size() != 1) {
          throw new IllegalStateException("a renamed release holds one document");
        }
        Map<String, SpecDocument> out = new LinkedHashMap<>();
        out.put(name, docs.values().iterator().next());
        return out;
      }
      return docs;
    }

    /** The set of {@code files} with {@code edits} applied ({@code name}: see {@link #documents}). */
    SpecDocumentSet set(List<String> files, List<Object> edits, String name) throws IOException {
      return SpecDocumentSet.fromFragments(model, entries(documents(files, edits, name)));
    }
  }

  private static List<Map.Entry<String, SpecDocument>> entries(Map<String, SpecDocument> docs) {
    List<Map.Entry<String, SpecDocument>> out = new ArrayList<>();
    for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
      out.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
    }
    return out;
  }

  private static Map<String, Object> changesOf(SpecDocument doc) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (String p : new TreeSet<>(doc.changesPaths())) {
      out.put(p, doc.changes(p));
    }
    return out;
  }

  private static List<Object> findingsJson(List<SpecReleaseFinding> findings) {
    List<Object> out = new ArrayList<>();
    for (SpecReleaseFinding f : findings) {
      out.add(f.toJson());
    }
    return out;
  }

  /** The outcome of case {@code c}, in the shape of its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, Ctx ctx) throws IOException {
    Map<String, Object> out = new LinkedHashMap<>();
    switch (str(c, "kind")) {
      case "categoryTable": {
        List<Object> cells = new ArrayList<>();
        for (String k : SpecReleaseChecks.RELEASE_KINDS) {
          for (String g : SpecReleaseChecks.CHANGE_CATEGORIES) {
            List<Object> cell = new ArrayList<>();
            cell.add(k);
            cell.add(g);
            cell.add(SpecReleaseChecks.releaseCategoryCondition(k, g));
            cells.add(cell);
          }
        }
        out.put("kinds", SpecReleaseChecks.RELEASE_KINDS);
        out.put("categories", SpecReleaseChecks.CHANGE_CATEGORIES);
        out.put("cells", cells);
        return out;
      }
      case "read": {
        SpecDocumentSet set = ctx.set(strs(c.get("documents")), edits(c.get("edits")), null);
        SpecRelease release = SpecRelease.read(set);
        out.put("release", release == null ? null : release.toJson());
        return out;
      }
      case "checks": {
        SpecDocumentSet set = ctx.set(strs(c.get("documents")), edits(c.get("edits")), null);
        out.put(
            "findings",
            findingsJson(SpecReleaseChecks.releaseChecks(set, Boolean.TRUE.equals(c.get("atGate")))));
        return out;
      }
      case "line": {
        List<SpecRelease> releases = new ArrayList<>();
        for (Object ro : list(c.get("releases"))) {
          Map<String, Object> r = map(ro);
          Object name = r.get("name");
          SpecRelease release =
              SpecRelease.read(
                  ctx.set(
                      strs(r.get("documents")),
                      edits(r.get("edits")),
                      name instanceof String ? (String) name : null));
          if (release == null) {
            throw new IllegalStateException("a line release without a PRM");
          }
          releases.add(release);
        }
        out.put("findings", findingsJson(SpecReleaseChecks.releaseLineFindings(releases)));
        return out;
      }
      case "set": {
        Map<String, SpecDocument> docs = new LinkedHashMap<>();
        for (Object dobj : list(c.get("documents"))) {
          Map<String, Object> d = map(dobj);
          docs.put(str(d, "name"), ctx.load(str(d, "file")));
        }
        try {
          if (Boolean.TRUE.equals(c.get("assemble"))) {
            SpecDocumentSet.fromFragments(ctx.model, entries(docs));
          } else {
            new SpecDocumentSet(ctx.model, entries(docs));
          }
          out.put("refused", null);
        } catch (SpecDocumentSetError e) {
          out.put("refused", e.toJson());
        }
        return out;
      }
      case "changes": {
        String file = str(c, "document");
        SpecDocument doc =
            ctx.documents(List.of(file), edits(c.get("edits")), null).values().iterator().next();
        SpecRoot root = null;
        for (SpecRoot r : ctx.model.roots) {
          if (doc.hasValuesUnder(r.sectionId)) {
            root = r;
            break;
          }
        }
        if (root == null) {
          throw new IllegalStateException(file + ": no root holds a value");
        }
        String yaml = SpecDocumentYaml.encode(doc, ctx.tree(root.type), null);
        String markdown = doc.toMarkdown(ctx.model, root.type);
        SpecDocument fromMd = SpecDocument.fromMarkdown(markdown, ctx.model).document;
        String again = SpecDocumentYaml.encode(fromMd, ctx.tree(root.type), null);
        out.put("yaml", yaml);
        out.put("markdown", markdown);
        out.put("changes", changesOf(doc));
        out.put("again", again.equals(yaml));
        return out;
      }
      case "parseChanges": {
        SpecDocument doc = SpecDocument.fromMarkdown(str(c, "markdown"), ctx.model).document;
        out.put("changes", changesOf(doc));
        out.put("yaml", SpecDocumentYaml.encode(doc, ctx.tree("D00SolutionBlueprint"), null));
        return out;
      }
      case "validate": {
        SpecDocument doc =
            ctx.documents(List.of(str(c, "document")), edits(c.get("edits")), null)
                .values()
                .iterator()
                .next();
        List<Object> errors = new ArrayList<>();
        for (SpecValidationError e : SpecValidator.validateDocument(ctx.model, doc)) {
          if (e.code != SpecValidationCode.CHANGES_MALFORMED) {
            continue;
          }
          Map<String, Object> m = new LinkedHashMap<>();
          m.put("path", e.path);
          m.put("code", e.code.value);
          m.put("message", e.message);
          errors.add(m);
        }
        out.put("errors", errors);
        return out;
      }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  // --- the log -------------------------------------------------------------------

  /** {@code s} with {@code \}, line feed, carriage return and tab escaped. */
  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /**
   * The log of every case (its kind and name from {@code cases}, its outcome
   * from {@code outcomes}), as {@code releaseLog} of the Dart runner writes it:
   * a header, then per case a {@code CASE} line and the lines of its outcome;
   * every line ends with a line feed, fields are tab-separated, text is escaped,
   * a missing value is {@code -}, a JSON value is compact JSON with its keys in
   * their order.
   */
  @SuppressWarnings("unchecked")
  static String releaseLog(List<Object> cases, List<Map<String, Object>> outcomes) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM release checks — corpus/release_check_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Map<String, Object> c = map(cases.get(i));
      Map<String, Object> e = outcomes.get(i);
      String kind = str(c, "kind");
      w.accept("CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      switch (kind) {
        case "categoryTable":
          for (Object cell : list(e.get("cells"))) {
            List<Object> l = list(cell);
            w.accept("CELL\t" + l.get(0) + "\t" + l.get(1) + "\t" + opt(l.get(2)));
          }
          break;
        case "read":
          w.accept("RELEASE\t" + jsonText(e.get("release")));
          break;
        case "checks":
        case "line": {
          List<Object> findings = list(e.get("findings"));
          for (Object fo : findings) {
            Map<String, Object> f = map(fo);
            w.accept(
                "F\t" + f.get("code") + "\t" + f.get("severity") + "\t" + opt(f.get("document"))
                    + "\t" + opt(f.get("path")) + "\t" + opt(f.get("field")) + "\t"
                    + opt(f.get("concerns")) + "\t" + opt(f.get("message")));
          }
          w.accept("COUNT\t" + findings.size());
          break;
        }
        case "set": {
          Map<String, Object> r = (Map<String, Object>) e.get("refused");
          w.accept(
              r == null
                  ? "REFUSED\t-"
                  : "REFUSED\t" + r.get("refusal") + "\t"
                      + String.join(",", strs(r.get("documents"))));
          break;
        }
        case "changes":
        case "parseChanges":
          for (Map.Entry<String, Object> en : map(e.get("changes")).entrySet()) {
            w.accept(
                "CHANGES\t" + en.getKey() + "\t" + esc(String.join(",", strs(en.getValue()))));
          }
          w.accept("YAML\t" + esc((String) e.get("yaml")));
          if (kind.equals("changes")) {
            w.accept("MARKDOWN\t" + esc((String) e.get("markdown")));
            w.accept("AGAIN\t" + e.get("again"));
          }
          break;
        case "validate":
          for (Object fo : list(e.get("errors"))) {
            Map<String, Object> f = map(fo);
            w.accept("E\t" + f.get("path") + "\t" + f.get("code") + "\t" + opt(f.get("message")));
          }
          break;
        default:
          break;
      }
    }
    return b.toString();
  }

  // --- the tier -------------------------------------------------------------------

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
   * Replays {@code release_check_cases.json} below {@code corpus}: the file's
   * category table against {@link SpecReleaseChecks#RELEASE_CATEGORY_TABLE},
   * each case against its {@code expect}, the log against {@code
   * golden/release/java.log} (rewritten with {@code UPDATE_RELEASE=1}) and
   * against {@code golden/release/dart.log}. {@code check} records each
   * verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> file = map(Json.parse(read(corpusDir.resolve("release_check_cases.json"))));
    Ctx ctx =
        new Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(file, "model")))))));

    String table = jsonText(SpecReleaseChecks.RELEASE_CATEGORY_TABLE);
    String fileTable = jsonText(file.get("categoryTable"));
    check.check(
        "release.categoryTable == RELEASE_CATEGORY_TABLE",
        table.equals(fileTable),
        "got " + table + " want " + fileTable);

    List<Object> cases = list(file.get("cases"));
    List<Map<String, Object>> outcomes = new ArrayList<>();
    for (Object cObj : cases) {
      Map<String, Object> c = map(cObj);
      String name = "release." + str(c, "name");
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
      if (!outcome.isEmpty()) {
        String got = jsonText(outcome);
        String want = jsonText(c.get("expect"));
        check.check(name, got.equals(want), "got " + got + " want " + want);
      }
    }
    String log = releaseLog(cases, outcomes);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("release");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_RELEASE"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "release.log == golden/release/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_RELEASE=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("release.log == golden/release/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " release checks passed");
  }
}
