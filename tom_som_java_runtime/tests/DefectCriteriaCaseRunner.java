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
import tom_som_runtime.SpecCriterion;
import tom_som_runtime.SpecDefectTools;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;

/**
 * The defect tools' document side in the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-DEF-CLA): {@code specCriteria}. The case file {@code
 * tom_som_conformance/corpus/defect_criteria_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/defect_criteria_case_runner.dart}) and replayed here as it replays it:
 * every case's outcome against its {@code expect}, every criterion list kind covered, the log
 * against {@code golden/defect_criteria/java.log} and byte for byte against {@code dart.log}.
 * {@code UPDATE_DEFECT_CRITERIA=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build DefectCriteriaCaseRunner ../tom_som_conformance/corpus}.
 */
public final class DefectCriteriaCaseRunner {
  private DefectCriteriaCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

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

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, SpecModel model, Path file)
      throws IOException {
    SpecDocument d =
        SpecDocument.fromYaml(
            read(file), SomMetaBridge.buildSomMetaTree(model, "D00SolutionBlueprint"));
    for (Object e : list(c.get("edits"))) {
      String p = str(e, "path");
      switch (str(e, "op")) {
        case "formField":
          d.setFormField(p, str(e, "field"), str(e, "value"));
          break;
        case "clear":
          d.removeValuesUnder(p);
          break;
        default:
          throw new IllegalStateException("unknown edit " + str(e, "op"));
      }
    }
    Map<String, SpecDocument> docs = new LinkedHashMap<>();
    docs.put("defect_criteria.sbp.tomspecs.yaml", d);
    List<SpecCriterion> criteria = SpecDefectTools.specCriteria(docs);
    List<Object> cj = new ArrayList<>();
    List<Object> cl = new ArrayList<>();
    for (SpecCriterion x : criteria) {
      cj.add(x.toJson());
      if (x.isClarification()) {
        cl.add(x.sectionId);
      }
    }
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("criteria", cj);
    out.put("clarifications", cl);
    return out;
  }

  private static String opt(Object v) {
    return v == null ? "-" : String.valueOf(v);
  }

  /** The log of every case, as {@code defectCriteriaLog} of the Dart runner writes it. */
  static String defectCriteriaLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM defect tools, the document side — corpus/defect_criteria_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t1");
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      for (Object x : list(get(e, "criteria"))) {
        w.accept(
            "CRITERION\t" + str(x, "document") + "\t" + str(x, "sectionId") + "\t"
                + str(x, "kind") + "\t" + str(x, "itemId") + "\t" + opt(get(x, "origin")));
      }
      List<String> cl = new ArrayList<>();
      for (Object x : list(get(e, "clarifications"))) {
        cl.add(String.valueOf(x));
      }
      w.accept("CLARIFICATIONS\t" + (cl.isEmpty() ? "-" : String.join(",", cl)));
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

  /** Replays {@code defect_criteria_cases.json} below {@code corpus}; {@code check} records each verdict. */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("defect_criteria_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    Path file = corpusDir.resolve(str(data, "document"));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    Set<String> kinds = new LinkedHashSet<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "defect_criteria." + c.get("name");
      String got;
      try {
        got = jsonText(runCase(c, model, file));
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
      for (Object x : list(get(c.get("expect"), "criteria"))) {
        kinds.add(str(x, "kind"));
      }
    }
    List<String> missing = new ArrayList<>();
    for (String k : new LinkedHashSet<>(SpecDefectTools.CRITERION_LISTS.values())) {
      if (!kinds.contains(k)) {
        missing.add(k);
      }
    }
    check.check(
        "defect_criteria.every criterion list kind has a case",
        missing.isEmpty(),
        "missing " + String.join(", ", missing));
    String log = defectCriteriaLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("defect_criteria");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_DEFECT_CRITERIA"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "defect_criteria.log == golden/defect_criteria/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_DEFECT_CRITERIA=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "defect_criteria.log == golden/defect_criteria/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " defect criteria checks passed");
  }
}
