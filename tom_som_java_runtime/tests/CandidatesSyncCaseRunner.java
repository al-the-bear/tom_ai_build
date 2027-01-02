import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tom_som_runtime.Json;
import tom_som_runtime.SpecCandidatesSync;
import tom_som_runtime.SpecCandidatesSyncOptions;
import tom_som_runtime.SpecCandidatesSyncPlan;
import tom_som_runtime.SpecDepTodo;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;

/**
 * The candidates-sync tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-CAN-PRO; {@code tomspecs :spec-candidates-sync}): {@code planCandidatesSync}. The case file
 * {@code tom_som_conformance/corpus/candidates_sync_cases.json} (model {@code
 * candidates_sync.meta.json}; documents under {@code candidates_sync/}: the Blueprint, the
 * released {@code PRM} 1.0.0 and the {@code PRM} 1.1.0 still in work) is built by the Dart
 * reference ({@code tom_som_dart_runtime/test/candidates_sync_case_runner.dart}) and replayed here
 * as it replays it.
 *
 * <p>A case: {@code name}; {@code documents} and {@code edits} (the Blueprint); {@code releases}
 * [{documents, edits}]; {@code todos}; {@code options} ({@code quest}, {@code product}, {@code
 * blueprintSource}); {@code expect} {@code {plan}}.
 *
 * <p>Every case's outcome is compared with its {@code expect}; the log is compared with the
 * committed {@code golden/candidates_sync/java.log} and byte for byte with {@code dart.log}.
 * {@code UPDATE_CANDIDATES_SYNC=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build CandidatesSyncCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class CandidatesSyncCaseRunner {
  private CandidatesSyncCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final String SBP = "candidates_sync.sbp.tomspecs.yaml";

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

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    Map<String, SpecDocument> docs =
        ctx.documents(strs(c.get("documents")), list(c.get("edits")), null);
    List<SpecRelease> releases = new ArrayList<>();
    for (Object r : list(c.get("releases"))) {
      SpecRelease release =
          SpecRelease.read(ctx.set(strs(get(r, "documents")), list(get(r, "edits")), null));
      if (release == null) {
        throw new IllegalStateException("a release without a PRM");
      }
      releases.add(release);
    }
    List<SpecDepTodo> todos = new ArrayList<>();
    for (Object t : list(c.get("todos"))) {
      todos.add(SpecDepTodo.fromJson(map(t)));
    }
    Object o = c.get("options");
    SpecCandidatesSyncPlan plan =
        SpecCandidatesSync.planCandidatesSync(
            docs.get(SBP),
            ctx.model,
            new SpecCandidatesSyncOptions(
                str(o, "quest"), str(o, "product"), str(o, "blueprintSource"), releases, todos));
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("plan", plan.toJson());
    return out;
  }

  /** The log of every case, as {@code candidatesSyncLog} of the Dart runner writes it. */
  static String candidatesSyncLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t1");
    String[][] tags = {
      {"G", "ensureGroups"}, {"C", "create"}, {"U", "update"}, {"MV", "move"}, {"X", "cancel"},
      {"F", "findings"}
    };
    for (int i = 0; i < cases.size(); i++) {
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Object plan = get(expects.get(i), "plan");
      Object group = get(plan, "candidatesGroup");
      w.accept(
          "R\t"
              + String.join(",", strs(get(plan, "releases")))
              + "\t"
              + (group == null ? "-" : String.valueOf(group)));
      for (String[] tag : tags) {
        for (Object x : list(get(plan, tag[1]))) {
          w.accept(tag[0] + "\t" + jsonText(x));
        }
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
   * Replays {@code candidates_sync_cases.json} below {@code corpus}: every case to its {@code
   * expect}, and the log against {@code java.log} (rewritten with {@code UPDATE_CANDIDATES_SYNC=1}
   * or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data =
        map(Json.parse(read(corpusDir.resolve("candidates_sync_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    ReleaseCaseRunner.Ctx ctx = new ReleaseCaseRunner.Ctx(corpusDir, model);
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "candidates_sync." + str(c, "name");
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
      check.check(
          name,
          got.equals(want),
          firstDiff(got.replace(",\"", ",\n\""), want.replace(",\"", ",\n\"")));
      expects.add(Json.parse(got));
    }

    String log = candidatesSyncLog(cases, expects);
    Path dir = corpusDir.getParent().resolve("golden").resolve("candidates_sync");
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_CANDIDATES_SYNC"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "candidates_sync.log == golden/candidates_sync/java.log",
        log.equals(own),
        own == null
            ? "java.log is missing (UPDATE_CANDIDATES_SYNC=1 writes it)"
            : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        "candidates_sync.log == golden/candidates_sync/dart.log",
        log.equals(dart),
        firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " candidates_sync checks passed");
  }
}
