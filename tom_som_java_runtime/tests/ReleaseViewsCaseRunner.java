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
import tom_som_runtime.SomMetaBridge;
import tom_som_runtime.SpecChangeItem;
import tom_som_runtime.SpecDefectDetail;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecEvidenceRun;
import tom_som_runtime.SpecImpactTestMapping;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecMajorBaseline;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecReleaseView;
import tom_som_runtime.SpecReleaseViewLater;
import tom_som_runtime.SpecReleaseViewState;
import tom_som_runtime.SpecReleaseViews;
import tom_som_runtime.SpecTraceExtractEntry;
import tom_som_runtime.SpecTraceRoute;
import tom_som_runtime.SpecTraceRun;
import tom_som_runtime.SpecTraceState;

/**
 * The release views and traces tier of the conformance corpus ({@code
 * tom_specs_release_cycles.md} §RCY-MRK-HDG): {@code releaseView} and {@code specTrace}. The case
 * file {@code tom_som_conformance/corpus/release_views_cases.json} is built by the Dart reference
 * ({@code tom_som_dart_runtime/test/release_views_case_runner.dart}) and replayed here as it
 * replays it: every case's outcome against its {@code expect}, every view and trace state covered,
 * the log against {@code golden/release_views/java.log} and byte for byte against {@code
 * dart.log}. {@code UPDATE_RELEASE_VIEWS=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ReleaseViewsCaseRunner ../tom_som_conformance/corpus}.
 */
public final class ReleaseViewsCaseRunner {
  private ReleaseViewsCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final int LOG_FORMAT = 1;

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return o instanceof Map ? (Map<String, Object>) o : null;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : List.of();
  }

  private static Object get(Object m, String key) {
    Map<String, Object> mm = map(m);
    return mm == null ? null : mm.get(key);
  }

  private static String str(Object m, String key) {
    return (String) get(m, key);
  }

  private static String nstr(Object m, String key) {
    Object v = get(m, key);
    return v == null ? null : String.valueOf(v);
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

  /** The items {@code doc} keeps, in path order, with their headlines. */
  static List<Object> releaseViewKept(SpecDocument doc) {
    List<Object> out = new ArrayList<>();
    List<String> lists = new ArrayList<>(doc.listPaths());
    lists.sort(null);
    for (String l : lists) {
      for (String item : doc.listItems(l)) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("path", item);
        m.put("id", SpecMajorBaseline.specItemIdOf(doc, item));
        m.put("headline", doc.headline(item));
        out.add(m);
      }
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, SpecModel model, Path docFile)
      throws IOException {
    SpecDocument doc =
        SpecDocument.fromYaml(
            read(docFile), SomMetaBridge.buildSomMetaTree(model, "D00SolutionBlueprint"));
    Map<String, SpecDocument> docs = new LinkedHashMap<>();
    docs.put("release_views.sbp.tomspecs.yaml", doc);
    if ("view".equals(str(c, "kind"))) {
      SpecReleaseView v =
          SpecReleaseViews.releaseView(
              docs,
              strs(c.get("features")),
              SpecReleaseViewLater.fromValue(str(c, "later")),
              nstr(c, "path"));
      Map<String, Object> documents = new LinkedHashMap<>();
      for (Map.Entry<String, SpecDocument> e : v.documents.entrySet()) {
        documents.put(e.getKey(), releaseViewKept(e.getValue()));
      }
      Map<String, Object> out = new LinkedHashMap<>(v.toJson());
      out.put("documents", documents);
      return out;
    }
    List<SpecTraceRoute> routes = null;
    if (c.get("routes") != null) {
      routes = new ArrayList<>();
      for (Object r : list(c.get("routes"))) {
        routes.add(new SpecTraceRoute(str(r, "path"), str(r, "area"), str(r, "irDocument")));
      }
    }
    List<SpecTraceExtractEntry> extracts = null;
    if (c.get("extracts") != null) {
      extracts = new ArrayList<>();
      for (Object e : list(c.get("extracts"))) {
        extracts.add(new SpecTraceExtractEntry(str(e, "area"), str(e, "path"), str(e, "sectionId")));
      }
    }
    List<SpecImpactTestMapping> tests = null;
    if (c.get("tests") != null) {
      tests = new ArrayList<>();
      for (Object t : list(c.get("tests"))) {
        tests.add(new SpecImpactTestMapping(str(t, "test"), strs(get(t, "sections"))));
      }
    }
    List<SpecTraceRun> runs = null;
    if (c.get("runs") != null) {
      runs = new ArrayList<>();
      for (Object r : list(c.get("runs"))) {
        runs.add(new SpecTraceRun(str(r, "test"), str(r, "result")));
      }
    }
    Object backlinks = c.get("backlinks");
    Object phase = c.get("phase");
    List<SpecChangeItem> changeItems = new ArrayList<>();
    for (Object i : list(c.get("changeItems"))) {
      List<SpecEvidenceRun> evidence = new ArrayList<>();
      for (Object e : list(get(i, "evidence"))) {
        evidence.add(
            new SpecEvidenceRun("", "", nstr(e, "side"), null, null, nstr(e, "result"), null));
      }
      changeItems.add(
          new SpecChangeItem(
              "", str(i, "id"), null, nstr(i, "category"), null, null, null, null, null,
              List.of(), List.of(), List.of(), null, null, null,
              new SpecDefectDetail("", null, null, List.of(), List.of(), evidence, List.of())));
    }
    return SpecReleaseViews.specTrace(
            docs,
            nstr(c, "item"),
            nstr(c, "section"),
            changeItems,
            routes,
            extracts,
            backlinks instanceof Map ? map(backlinks) : null,
            tests,
            runs,
            phase == null ? null : ((Number) phase).intValue())
        .toJson();
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String ids(Object v) {
    if (!(v instanceof List)) {
      return String.valueOf(v);
    }
    List<String> l = strs(v);
    return l.isEmpty() ? "-" : String.join(",", l);
  }

  /** The log of every case, as {@code releaseViewsLog} of the Dart runner writes it. */
  static String releaseViewsLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM release views and traces — corpus/release_views_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object c = cases.get(i);
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(c, "kind") + "\t" + str(c, "name"));
      if ("view".equals(str(c, "kind"))) {
        w.accept("FEATURES\t" + ids(get(e, "features")));
        w.accept("DEFERRED\t" + ids(get(e, "deferred")));
        for (Object x : list(get(e, "items"))) {
          w.accept(
              "ITEM\t" + str(x, "document") + "\t" + str(x, "id") + "\t" + str(x, "state") + "\t"
                  + ids(get(x, "features")));
        }
        Map<String, Object> docs = map(get(e, "documents"));
        if (docs != null) {
          for (Map.Entry<String, Object> d : docs.entrySet()) {
            for (Object x : list(d.getValue())) {
              w.accept("KEPT\t" + d.getKey() + "\t" + str(x, "id") + "\t" + opt(get(x, "headline")));
            }
          }
        }
        continue;
      }
      for (Object s : list(get(e, "sections"))) {
        w.accept(
            "SECTION\t" + str(s, "document") + "\t" + str(s, "path") + "\t" + str(s, "sectionId")
                + "\t" + ids(get(s, "changeItems")));
      }
      Object areas = get(e, "areas");
      w.accept("ITEMS\t" + ids(get(e, "items")));
      String areasText;
      if (areas instanceof List) {
        List<String> parts = new ArrayList<>();
        for (Object a : list(areas)) {
          parts.add(str(a, "area") + ":" + str(a, "irDocument"));
        }
        areasText = parts.isEmpty() ? "-" : String.join(",", parts);
      } else {
        areasText = String.valueOf(areas);
      }
      w.accept("AREAS\t" + areasText);
      w.accept("EXTRACTS\t" + ids(get(e, "extractAreas")));
      w.accept("CODE\t" + ids(get(e, "code")));
      w.accept("TESTS\t" + ids(get(e, "tests")));
      Object strip = get(e, "strip");
      List<String> cols = new ArrayList<>();
      for (String k : SpecReleaseViews.TRACE_STRIP_COLUMNS) {
        cols.add(k + "=" + get(strip, k));
      }
      w.accept("STRIP\t" + String.join(",", cols));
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

  /** Replays {@code release_views_cases.json} below {@code corpus}; {@code check} records each verdict. */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("release_views_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    Path docFile = corpusDir.resolve(str(data, "document"));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "release_views." + c.get("name");
      String got;
      try {
        got = jsonText(runCase(c, model, docFile));
      } catch (RuntimeException e) {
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

    Set<String> views = new LinkedHashSet<>();
    Set<String> traces = new LinkedHashSet<>();
    for (Object c : cases) {
      Object e = get(c, "expect");
      if ("view".equals(str(c, "kind"))) {
        for (Object x : list(get(e, "items"))) {
          views.add(str(x, "state"));
        }
      } else {
        Map<String, Object> strip = map(get(e, "strip"));
        if (strip != null) {
          for (Object v : strip.values()) {
            traces.add(String.valueOf(v));
          }
        }
      }
    }
    List<String> missingViews = new ArrayList<>();
    for (SpecReleaseViewState s : SpecReleaseViewState.values()) {
      if (!views.contains(s.value)) {
        missingViews.add(s.value);
      }
    }
    check.check(
        "release_views.every view state has a case",
        missingViews.isEmpty(),
        "missing " + String.join(", ", missingViews));
    List<String> missingTraces = new ArrayList<>();
    for (SpecTraceState s : SpecTraceState.values()) {
      if (!traces.contains(s.value)) {
        missingTraces.add(s.value);
      }
    }
    check.check(
        "release_views.every trace state has a case",
        missingTraces.isEmpty(),
        "missing " + String.join(", ", missingTraces));

    String log = releaseViewsLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("release_views");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_RELEASE_VIEWS"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "release_views.log == golden/release_views/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_RELEASE_VIEWS=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "release_views.log == golden/release_views/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " release views checks passed");
  }
}
