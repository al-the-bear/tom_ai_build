import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDepCheck;
import tom_som_runtime.SpecDepCheckCode;
import tom_som_runtime.SpecDepCheckFinding;
import tom_som_runtime.SpecDepCheckOptions;
import tom_som_runtime.SpecDepCheckResult;
import tom_som_runtime.SpecDepTodo;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;

/**
 * The dependency double-check tier of the conformance corpus ({@code tom_specs_release_cycles.md},
 * the dependency changes; {@code tomspecs :spec-dep-check}): {@code checkDependencies}. The case
 * file {@code tom_som_conformance/corpus/dep_check_cases.json} (model {@code dep_check.meta.json};
 * documents the release tier's Blueprint and {@code PRM} and {@code
 * dep_check/dep_check.iis.tomspecs.yaml}) is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/dep_check_case_runner.dart}) and replayed here as it replays it.
 *
 * <p>A case: {@code name}; {@code documents} and {@code edits} (as the release tier applies them);
 * {@code todos} (the todo snapshot); {@code options} ({@code unreadable}, {@code excused}, {@code
 * gate}, {@code prmFile}, {@code otherReleases} [{documents, edits}], {@code integrationAt}
 * {commit: {documents, edits}}); {@code expect} {@code {findings}}.
 *
 * <p>Every case's outcome is compared with its {@code expect}; every finding code has a case; the
 * log is compared with the committed {@code golden/dep_check/java.log} and byte for byte with
 * {@code dart.log}. {@code UPDATE_DEP_CHECK=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code
 * java.log}.
 *
 * <p>Run alone with {@code java -cp build DepCheckCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class DepCheckCaseRunner {
  private DepCheckCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final String IIS = "dep_check.iis.tomspecs.yaml";

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return o instanceof Map ? (Map<String, Object>) o : null;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : new ArrayList<>();
  }

  private static Object get(Object m, String key) {
    return m instanceof Map ? ((Map<?, ?>) m).get(key) : null;
  }

  private static String str(Object m, String key) {
    return (String) get(m, key);
  }

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  private static SpecRelease read(ReleaseCaseRunner.Ctx ctx, Object side) throws IOException {
    SpecRelease r =
        SpecRelease.read(ctx.set(strs(get(side, "documents")), list(get(side, "edits")), null));
    if (r == null) {
      throw new IllegalStateException("a set without a PRM");
    }
    return r;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    SpecRelease release = read(ctx, c);
    Object o = c.get("options");
    Map<String, SpecDocument> at = new LinkedHashMap<>();
    Map<String, Object> integrationAt = map(get(o, "integrationAt"));
    if (integrationAt != null) {
      for (Map.Entry<String, Object> e : integrationAt.entrySet()) {
        Map<String, SpecDocument> docs =
            ctx.documents(
                strs(get(e.getValue(), "documents")), list(get(e.getValue(), "edits")), null);
        at.put(e.getKey(), docs.get(IIS));
      }
    }
    List<SpecDepTodo> todos = new ArrayList<>();
    for (Object t : list(c.get("todos"))) {
      todos.add(SpecDepTodo.fromJson(map(t)));
    }
    List<SpecRelease> others = new ArrayList<>();
    for (Object side : list(get(o, "otherReleases"))) {
      others.add(read(ctx, side));
    }
    Object gate = get(o, "gate");
    Object prmFile = get(o, "prmFile");
    SpecDepCheckResult result =
        SpecDepCheck.checkDependencies(
            release,
            new SpecDepCheckOptions(
                todos,
                strs(get(o, "unreadable")),
                others,
                new LinkedHashSet<>(strs(get(o, "excused"))),
                gate instanceof String ? (String) gate : null,
                prmFile instanceof String ? (String) prmFile : null,
                at));
    List<Object> findings = new ArrayList<>();
    for (SpecDepCheckFinding f : result.findings) {
      findings.add(f.toJson());
    }
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("findings", findings);
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t");
  }

  private static String dash(Object v) {
    return v == null ? "-" : String.valueOf(v);
  }

  /** The log of every case, as {@code depCheckLog} of the Dart runner writes it. */
  static String depCheckLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t1");
    for (int i = 0; i < cases.size(); i++) {
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      List<Object> findings = list(get(expects.get(i), "findings"));
      for (Object f : findings) {
        w.accept(
            "F\t"
                + str(f, "code")
                + "\t"
                + dash(get(f, "entry"))
                + "\t"
                + dash(get(f, "item"))
                + "\t"
                + dash(get(f, "todo"))
                + "\t"
                + dash(get(f, "side"))
                + "\t"
                + esc(String.valueOf(get(f, "detail"))));
      }
      w.accept("COUNT\t" + findings.size());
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
        return "first diff at line "
            + (i + 1)
            + ": got "
            + Json.write(x)
            + " want "
            + Json.write(y);
      }
    }
    return "";
  }

  /**
   * Replays {@code dep_check_cases.json} below {@code corpus}: every case to its {@code expect},
   * every finding code covered, and the log against {@code java.log} (rewritten with {@code
   * UPDATE_DEP_CHECK=1} or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("dep_check_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    ReleaseCaseRunner.Ctx ctx = new ReleaseCaseRunner.Ctx(corpusDir, model);
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "dep_check." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
      } catch (RuntimeException | IOException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        expects.add(new LinkedHashMap<String, Object>());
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
    Set<String> all = new LinkedHashSet<>();
    for (SpecDepCheckCode x : SpecDepCheckCode.values()) {
      all.add(x.value);
    }
    List<String> missing = new ArrayList<>();
    for (String x : all) {
      if (!codes.contains(x)) {
        missing.add(x);
      }
    }
    List<String> unknown = new ArrayList<>();
    for (String x : codes) {
      if (!all.contains(x)) {
        unknown.add(x);
      }
    }
    check.check(
        "dep_check.every finding code has a case",
        missing.isEmpty() && unknown.isEmpty(),
        "missing " + String.join(", ", missing) + "; unknown " + String.join(", ", unknown));

    String log = depCheckLog(cases, expects);
    Path dir = corpusDir.getParent().resolve("golden").resolve("dep_check");
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_DEP_CHECK"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "dep_check.log == golden/dep_check/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_DEP_CHECK=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        "dep_check.log == golden/dep_check/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " dep_check checks passed");
  }
}
