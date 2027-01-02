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
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecChangeItem;
import tom_som_runtime.SpecChangeSet;
import tom_som_runtime.SpecChangeSetError;
import tom_som_runtime.SpecChangeSetOp;
import tom_som_runtime.SpecChangeSetRefusalCode;
import tom_som_runtime.SpecChangeSetResult;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;

/**
 * The change-set tier of the conformance corpus ({@code tom_specs_release_cycles.md} §RCY-MOD):
 * {@code tom_som_conformance/corpus/change_set_cases.json}, built by the Dart reference ({@code
 * tom_som_dart_runtime/test/change_set_case_runner.dart}) and replayed here as it replays it —
 * {@link SpecChangeSet#applyChangeSetOps} on the release corpus documents: every outcome against
 * its {@code expect} (compact JSON, key order included), every refusal code covered, every new
 * {@code PRM} through YAML and back, and the log against {@code golden/change_set/java.log} and
 * byte for byte against {@code golden/change_set/dart.log}. {@code UPDATE_CHANGE_SET=1} (or
 * {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ChangeSetCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ChangeSetCaseRunner {
  private ChangeSetCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  /** The log format version. */
  private static final int LOG_FORMAT = 1;

  private static final String PRM = "release.prm.tomspecs.yaml";
  private static final String SBP = "release.sbp.tomspecs.yaml";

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

  private static List<SpecChangeSetOp> ops(Map<String, Object> c) {
    List<SpecChangeSetOp> out = new ArrayList<>();
    for (Object o : list(c.get("ops"))) {
      out.add(SpecChangeSetOp.fromJson(map(o)));
    }
    return out;
  }

  /** The change items of {@code doc} as the case's {@code changeSet} holds them. */
  private static List<Object> changeSet(ReleaseCaseRunner.Ctx ctx, SpecDocument doc, List<String> drop) {
    SpecRelease r =
        SpecRelease.read(
            new SpecDocumentSet(
                ctx.model, List.of(new AbstractMap.SimpleImmutableEntry<>(PRM, doc))));
    List<Object> out = new ArrayList<>();
    for (SpecChangeItem i : r.changeItems) {
      Map<String, Object> j = new LinkedHashMap<>(i.toJson());
      for (String k : drop) {
        j.remove(k);
      }
      out.add(j);
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(
      Map<String, Object> c, ReleaseCaseRunner.Ctx ctx, List<String> files) throws IOException {
    Map<String, SpecDocument> docs = ctx.documents(files, list(c.get("edits")), null);
    SpecDocument prm = docs.get(PRM);
    String before = jsonText(prm.toJson());
    Map<String, Object> out = new LinkedHashMap<>();
    try {
      SpecChangeSetResult r =
          SpecChangeSet.applyChangeSetOps(
              ctx.model,
              prm,
              ops(c),
              Boolean.TRUE.equals(c.get("blueprint")) ? docs.get(SBP) : null);
      if (!jsonText(prm.toJson()).equals(before)) {
        throw new IllegalStateException("applyChangeSetOps changed its input");
      }
      out.put("refused", null);
      out.put("result", r.toJson());
      out.put("changeSet", r.prm == null ? null : changeSet(ctx, r.prm, List.of("defect", "path")));
    } catch (SpecChangeSetError e) {
      out.put("refused", e.toJson());
      out.put("result", null);
      out.put("changeSet", null);
    }
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /** The log of every case, as {@code changeSetLog} of the Dart runner writes it. */
  static String changeSetLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM change set — corpus/change_set_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Object r = get(e, "refused");
      if (r instanceof Map) {
        w.accept("REFUSED\t" + str(r, "code") + "\t" + esc(String.valueOf(get(r, "message"))));
        continue;
      }
      Object result = get(e, "result");
      w.accept("RESULT\t" + get(result, "applied") + "\t" + get(result, "featureCheck"));
      for (Object o : list(get(result, "ops"))) {
        w.accept("OP\t" + esc(jsonText(o)));
      }
      Object cs = get(e, "changeSet");
      w.accept("CHANGESET\t" + (cs == null ? "-" : esc(jsonText(cs))));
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
   * Replays {@code change_set_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the coverage of the refusal codes, every new PRM through YAML, and the log against
   * {@code golden/change_set/java.log} and {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("change_set_cases.json"))));
    ReleaseCaseRunner.Ctx ctx =
        new ReleaseCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<String> files = new ArrayList<>();
    for (Object f : list(data.get("documents"))) {
      files.add(String.valueOf(f));
    }
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "changeSet." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx, files));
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
      for (Object o : list(get(get(get(c, "expect"), "result"), "ops"))) {
        Object r = get(o, "refused");
        if (r instanceof Map) {
          codes.add(str(r, "code"));
        }
      }
    }
    Set<String> all = new LinkedHashSet<>();
    for (SpecChangeSetRefusalCode x : SpecChangeSetRefusalCode.values()) {
      all.add(x.value);
    }
    check.check("changeSet.coverage.refusalCodes", codes.equals(all), String.join(",", codes));

    SomMetaTree tree = ctx.tree("D14ProductReleaseManagement");
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "changeSet." + str(c, "name") + ".yaml";
      try {
        Map<String, SpecDocument> docs = ctx.documents(files, list(c.get("edits")), null);
        SpecChangeSetResult r =
            SpecChangeSet.applyChangeSetOps(ctx.model, docs.get(PRM), ops(c), docs.get(SBP));
        SpecDocument out = r.prm;
        if (out == null) {
          continue;
        }
        String yaml = SpecDocumentYaml.encode(out, tree, null);
        SpecDocument again = SpecDocument.fromYaml(yaml, tree);
        String yaml2 = SpecDocumentYaml.encode(again, tree, null);
        check.check(name + ".text", yaml2.equals(yaml), firstDiff(yaml2, yaml));
        String a = jsonText(changeSet(ctx, again, List.of("path")));
        String b2 = jsonText(changeSet(ctx, out, List.of("path")));
        check.check(name + ".items", a.equals(b2), "got " + a + " want " + b2);
      } catch (RuntimeException e) {
        check.check(name, false, "threw " + trace(e));
      }
    }

    String log = changeSetLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("change_set");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_CHANGE_SET"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "changeSet.log == golden/change_set/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_CHANGE_SET=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("changeSet.log == golden/change_set/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " change-set checks passed");
  }
}
