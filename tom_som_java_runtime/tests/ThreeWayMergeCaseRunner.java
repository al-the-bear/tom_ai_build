import java.io.IOException;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tom_som_runtime.Json;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecThreeWayMerge;
import tom_som_runtime.SpecThreeWayOptions;
import tom_som_runtime.SpecThreeWayResult;

/**
 * The three-way merge tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-PAR-TAK): {@link SpecThreeWayMerge#mergeThreeWay} — two versions of a document merged
 * against their base, per section and per value, conflicts as {@code X-<n>} blocks — and {@link
 * SpecThreeWayMerge#splitIntoFragments}. The case file {@code
 * tom_som_conformance/corpus/three_way_merge_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/three_way_merge_case_runner.dart}) and replayed here as it replays it:
 * every case's outcome against its {@code expect} (compact JSON, key order included), every merged
 * document through YAML, and the log — {@code golden/three_way_merge/java.log} — against the
 * committed file and byte for byte against {@code dart.log}.
 *
 * <p>{@code UPDATE_THREE_WAY_MERGE=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log} from
 * the outcomes.
 *
 * <p>Run alone with {@code java -cp build ThreeWayMergeCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ThreeWayMergeCaseRunner {
  private ThreeWayMergeCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  /** The log format version. */
  private static final int LOG_FORMAT = 1;

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return o instanceof Map ? (Map<String, Object>) o : null;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : new ArrayList<>();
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

  private static String yaml(ChangeMarkCaseRunner.Ctx ctx, SpecDocument doc) {
    return SpecDocumentYaml.encode(doc, ctx.tree("D00SolutionBlueprint"), null);
  }

  private static Object result(SpecThreeWayResult r) {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("clean", r.clean());
    out.putAll(r.report.toJson());
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ChangeMarkCaseRunner.Ctx ctx) {
    SpecDocument base = CaseDocuments.loadCaseDocument(ctx, c.get("base"));
    SpecDocument theirs = CaseDocuments.loadCaseDocument(ctx, c.get("theirs"));
    Object p = c.get("path");
    SpecThreeWayOptions options =
        new SpecThreeWayOptions(ctx.model, p instanceof String ? (String) p : null);
    Map<String, Object> out = new LinkedHashMap<>();
    if ("split".equals(c.get("kind"))) {
      Map<String, SpecDocument> fragments = new LinkedHashMap<>();
      for (Object f : list(c.get("ours"))) {
        fragments.put(str(f, "name"), CaseDocuments.loadCaseDocument(ctx, f));
      }
      SpecDocument ours = SpecDocument.assemble(fragments).document;
      SpecThreeWayResult r = SpecThreeWayMerge.mergeThreeWay(base, ours, theirs, options);
      Map<String, SpecDocument> back =
          SpecThreeWayMerge.splitIntoFragments(ctx.model, r.merged, fragments);
      Map<String, Object> f = new LinkedHashMap<>();
      for (Map.Entry<String, SpecDocument> e : back.entrySet()) {
        f.put(e.getKey(), yaml(ctx, e.getValue()));
      }
      out.put("result", result(r));
      out.put("fragments", f);
      return out;
    }
    SpecDocument ours = CaseDocuments.loadCaseDocument(ctx, c.get("ours"));
    SpecThreeWayResult r = SpecThreeWayMerge.mergeThreeWay(base, ours, theirs, options);
    out.put("result", result(r));
    out.put("yaml", yaml(ctx, r.merged));
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /**
   * The log of every case, as {@code threeWayMergeLog} of the Dart runner writes it ({@code
   * expects}, one per case, each read as the corpus holds it).
   */
  static String threeWayMergeLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      w.accept("RESULT\t" + esc(jsonText(get(e, "result"))));
      Map<String, Object> f = map(get(e, "fragments"));
      if (f != null) {
        for (Map.Entry<String, Object> en : f.entrySet()) {
          w.accept("FRAGMENT\t" + en.getKey() + "\t" + esc(String.valueOf(en.getValue())));
        }
      } else {
        w.accept("YAML\t" + esc(String.valueOf(get(e, "yaml"))));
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
    StringWriter t = new StringWriter();
    e.printStackTrace(new PrintWriter(t));
    return t.toString();
  }

  /**
   * Replays {@code three_way_merge_cases.json} below {@code corpus}: each case against its {@code
   * expect}, every merged document through YAML, and the log against {@code java.log} (rewritten
   * with {@code UPDATE_THREE_WAY_MERGE=1} or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data =
        map(Json.parse(read(corpusDir.resolve("three_way_merge_cases.json"))));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "threeWayMerge." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
      } catch (RuntimeException e) {
        check.check(name, false, "threw " + trace(e));
        expects.add(new LinkedHashMap<String, Object>());
        continue;
      }
      String want = jsonText(c.get("expect"));
      check.check(name, got.equals(want), "got " + got + " want " + want);
      expects.add(Json.parse(got));
    }

    // Every merged document reads back from its YAML.
    SomMetaTree tree = ctx.tree("D00SolutionBlueprint");
    for (Object co : cases) {
      Object e = get(co, "expect");
      List<String> yamls = new ArrayList<>();
      Object y = get(e, "yaml");
      if (y instanceof String) {
        yamls.add((String) y);
      }
      Map<String, Object> f = map(get(e, "fragments"));
      if (f != null) {
        for (Object v : f.values()) {
          yamls.add(String.valueOf(v));
        }
      }
      for (int k = 0; k < yamls.size(); k++) {
        String yaml = yamls.get(k);
        String name =
            "threeWayMerge." + str(co, "name") + ".yaml" + (yamls.size() > 1 ? "." + k : "");
        try {
          String again = SpecDocumentYaml.encode(SpecDocument.fromYaml(yaml, tree), tree, null);
          check.check(name, again.equals(yaml), firstDiff(again, yaml));
        } catch (RuntimeException err) {
          check.check(name, false, "threw " + trace(err));
        }
      }
    }

    Path dir = corpusDir.getParent().resolve("golden").resolve("three_way_merge");
    String log = threeWayMergeLog(cases, expects);
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_THREE_WAY_MERGE"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "threeWayMerge.log == golden/three_way_merge/java.log",
        log.equals(own),
        own == null
            ? "java.log is missing (UPDATE_THREE_WAY_MERGE=1 writes it)"
            : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        "threeWayMerge.log == golden/three_way_merge/dart.log",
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
      System.out.println("FAIL: " + failed.size() + "/" + (passed[0] + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed[0] + " three-way merge checks passed");
  }
}
