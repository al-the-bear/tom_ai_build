import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import tom_som_runtime.Json;
import tom_som_runtime.SpecConsolidate;
import tom_som_runtime.SpecConsolidationFindingCode;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;

/**
 * The consolidation tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-PRM-DLV, §RCY-MAJ): {@code tom_som_conformance/corpus/consolidate_cases.json}, built by
 * the Dart reference ({@code tom_som_dart_runtime/test/consolidate_case_runner.dart}) and replayed
 * here as it replays it — {@link SpecConsolidate#consolidate} over releases read from the release
 * corpus documents: every outcome against its {@code expect} (compact JSON, key order included),
 * every finding code covered, and the log against {@code golden/consolidate/java.log} and byte for
 * byte against {@code golden/consolidate/dart.log}. {@code UPDATE_CONSOLIDATE=1} (or {@code
 * UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ConsolidateCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ConsolidateCaseRunner {
  private ConsolidateCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  /** The log format version. */
  private static final int LOG_FORMAT = 1;

  private static final String SBP_FILE = "release/release.sbp.tomspecs.yaml";
  private static final String PRM_FILE = "release/release.prm.tomspecs.yaml";

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return o instanceof Map ? (Map<String, Object>) o : null;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : List.of();
  }

  private static Object get(Object m, String key) {
    return m instanceof Map ? ((Map<?, ?>) m).get(key) : null;
  }

  private static String str(Object m, String key) {
    return (String) get(m, key);
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** The corpus {@code PRM}, read and edited by {@code edits}. */
  private static SpecDocument load(ReleaseCaseRunner.Ctx ctx, String file, Object edits)
      throws IOException {
    SpecDocument doc = ctx.load(file);
    for (Object e : list(edits)) {
      String p = str(e, "path");
      switch (str(e, "op")) {
        case "formField":
          doc.setFormField(p, str(e, "field"), str(e, "value"));
          break;
        case "clear":
          doc.removeValuesUnder(p);
          break;
        case "addItem":
          doc.addListItem(p, str(e, "sectionId"));
          break;
        default:
          throw new IllegalStateException("unknown edit " + str(e, "op"));
      }
    }
    return doc;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    List<SpecRelease> releases = new ArrayList<>();
    for (Object r : list(c.get("releases"))) {
      List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
      docs.add(new AbstractMap.SimpleImmutableEntry<>(str(r, "name"), load(ctx, PRM_FILE, get(r, "edits"))));
      docs.add(new AbstractMap.SimpleImmutableEntry<>("release.sbp.tomspecs.yaml", ctx.load(SBP_FILE)));
      SpecRelease read = SpecRelease.read(new SpecDocumentSet(ctx.model, docs));
      if (read == null) {
        throw new IllegalStateException("a release without a PRM");
      }
      releases.add(read);
    }
    return SpecConsolidate.consolidate(releases).toJson();
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String ids(Object v) {
    List<Object> l = list(v);
    if (l.isEmpty()) {
      return "-";
    }
    List<String> s = new ArrayList<>();
    for (Object x : l) {
      s.add(String.valueOf(x));
    }
    return String.join(",", s);
  }

  /** The log of every case, as {@code consolidateLog} of the Dart runner writes it. */
  static String consolidateLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM consolidation — corpus/consolidate_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object c = cases.get(i);
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(c, "name"));
      w.accept("MAJOR\t" + opt(get(e, "product")) + "\t" + opt(get(e, "major")));
      w.accept("RELEASES\t" + ids(get(e, "releases")));
      w.accept("LEFTOUT\t" + ids(get(e, "leftOut")));
      String[][] groups = {{"FEATURE", "features"}, {"REQUIREMENT", "requirements"}, {"STAGE", "stages"}};
      for (String[] g : groups) {
        for (Object x : list(get(e, g[1]))) {
          w.accept(
              g[0] + "\t" + get(x, "id") + "\t" + opt(get(x, "deliveredBy")) + "\t"
                  + ids(get(x, "deliveredIn")) + "\t" + ids(get(x, "switchedOffIn")) + "\t"
                  + get(x, "planned"));
        }
      }
      for (Object x : list(get(e, "items"))) {
        w.accept(
            "ITEM\t" + get(x, "item") + "\t" + opt(get(x, "status")) + "\t" + opt(get(x, "replaces"))
                + "\t" + ids(get(x, "deliveredIn")) + "\t" + ids(get(x, "lines")) + "\t"
                + ids(get(x, "replayedBy")));
      }
      Object nd = get(e, "notDelivered");
      for (Object x : list(get(nd, "items"))) {
        w.accept("NOTITEM\t" + get(x, "item") + "\t" + opt(get(x, "status")) + "\t" + get(x, "recorded"));
      }
      for (Object x : list(get(nd, "switchedOff"))) {
        w.accept(
            "NOTFEATURE\t" + get(x, "feature") + "\t" + get(x, "release") + "\t"
                + opt(get(x, "dependency")));
      }
      for (Object s : list(get(nd, "stages"))) {
        w.accept("NOTSTAGE\t" + s);
      }
      for (Object x : list(get(e, "openDependencyChanges"))) {
        w.accept(
            "OPEN\t" + get(x, "release") + "\t" + get(x, "id") + "\t" + opt(get(x, "status")) + "\t"
                + opt(get(x, "title")));
      }
      for (Object f : list(get(e, "findings"))) {
        w.accept(
            "FINDING\t" + get(f, "code") + "\t" + get(f, "release") + "\t" + opt(get(f, "concerns"))
                + "\t" + esc(String.valueOf(get(f, "message"))));
      }
    }
    return b.toString();
  }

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

  private static String trace(Throwable e) {
    java.io.StringWriter t = new java.io.StringWriter();
    e.printStackTrace(new java.io.PrintWriter(t));
    return t.toString();
  }

  /**
   * Replays {@code consolidate_cases.json} below {@code corpus}: each case against its {@code
   * expect}, every finding code covered, and the log against {@code golden/consolidate/java.log}
   * and {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("consolidate_cases.json"))));
    ReleaseCaseRunner.Ctx ctx =
        new ReleaseCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "consolidate." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
      } catch (RuntimeException e) {
        check.check(name, false, "threw " + trace(e));
        expects.add(new LinkedHashMap<>());
        continue;
      }
      String want = jsonText(c.get("expect"));
      check.check(name, got.equals(want), "got " + got + " want " + want);
      expects.add(Json.parse(got));
    }

    Set<String> codes = new LinkedHashSet<>();
    for (Object c : cases) {
      for (Object f : list(get(get(c, "expect"), "findings"))) {
        codes.add(String.valueOf(get(f, "code")));
      }
    }
    List<String> missing = new ArrayList<>();
    Set<String> all = new LinkedHashSet<>();
    for (SpecConsolidationFindingCode x : SpecConsolidationFindingCode.values()) {
      all.add(x.value);
      if (!codes.contains(x.value)) {
        missing.add(x.value);
      }
    }
    List<String> extra = new ArrayList<>();
    for (String x : codes) {
      if (!all.contains(x)) {
        extra.add(x);
      }
    }
    check.check(
        "consolidate.every finding code has a case",
        missing.isEmpty() && extra.isEmpty(),
        "missing " + String.join(", ", missing) + "; unknown " + String.join(", ", extra));

    String log = consolidateLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("consolidate");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_CONSOLIDATE"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "consolidate.log == golden/consolidate/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_CONSOLIDATE=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "consolidate.log == golden/consolidate/dart.log", log.equals(dart), firstDiff(log, dart));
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
      System.out.println(
          "FAIL: " + failed.size() + "/" + (passed[0] + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed[0] + " consolidate checks passed");
  }
}
