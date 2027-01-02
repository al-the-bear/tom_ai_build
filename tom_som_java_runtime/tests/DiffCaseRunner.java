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
import tom_som_runtime.SpecDiff;
import tom_som_runtime.SpecDiffChangeKind;
import tom_som_runtime.SpecDiffMarks;
import tom_som_runtime.SpecDiffRefusal;
import tom_som_runtime.SpecDiffRefusalCode;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;

/**
 * The semantic-diff tier of the conformance corpus (RC-T1, {@code tom_specs_release_cycles.md}):
 * {@code specDiff} — two document sets compared document by document, every change {@code added},
 * {@code removed}, {@code moved} or {@code changed} with its old and new value, its text diff and
 * its section's heading change ids, embedded values by entry, the marks modes, a subtree — and
 * {@code specDiffMarkdown}, the report. The case file {@code
 * tom_som_conformance/corpus/diff_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/diff_case_runner.dart}) and replayed here as it replays it.
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included);
 * every change kind, marks mode and refusal code must have a case; and the log is compared with the
 * committed {@code golden/diff/java.log} and byte for byte with {@code dart.log}. {@code
 * UPDATE_DIFF=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log} from the outcomes.
 *
 * <p>Run alone with {@code java -cp build DiffCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class DiffCaseRunner {
  private DiffCaseRunner() {}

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
    return m instanceof Map ? ((Map<?, ?>) m).get(key) : null;
  }

  private static String str(Object m, String key) {
    return (String) get(m, key);
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  private static Map<String, Object> o(Object... kv) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      out.put((String) kv[i], kv[i + 1]);
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ChangeMarkCaseRunner.Ctx ctx) {
    try {
      SpecDiff diff =
          SpecDiff.specDiff(
              ctx.model,
              docs(c.get("from"), ctx),
              docs(c.get("to"), ctx),
              "from",
              "to",
              SpecDiffMarks.byValue(str(c, "marks")),
              (String) c.get("path"),
              ctx.schemas);
      return o("refused", null, "result", diff.toJson(), "markdown", SpecDiff.specDiffMarkdown(diff));
    } catch (SpecDiffRefusal e) {
      return o("refused", e.toJson(), "result", null, "markdown", null);
    }
  }

  private static Map<String, SpecDocument> docs(Object l, ChangeMarkCaseRunner.Ctx ctx) {
    Map<String, SpecDocument> out = new LinkedHashMap<>();
    for (Object d : list(l)) {
      out.put(str(d, "name"), CaseDocuments.loadCaseDocument(ctx, d));
    }
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /** The log of every case, as {@code diffLog} of the Dart runner writes it. */
  static String diffLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM semantic diff — corpus/diff_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Object r = get(e, "refused");
      if (r instanceof Map) {
        w.accept("REFUSED\t" + get(r, "code") + "\t" + esc(String.valueOf(get(r, "message"))));
        continue;
      }
      Object result = get(e, "result");
      for (Object d : list(get(result, "documents"))) {
        w.accept("DOCUMENT\t" + get(d, "document") + "\t" + get(d, "root"));
        for (Object ch : list(get(d, "changes"))) {
          w.accept("CHANGE\t" + esc(jsonText(ch)));
        }
      }
      w.accept("COUNTS\t" + jsonText(get(result, "counts")));
      w.accept("MARKDOWN\t" + esc(str(e, "markdown")));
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

  private static Set<String> valuesOf(Enum<?>[] values) {
    Set<String> out = new LinkedHashSet<>();
    for (Enum<?> v : values) {
      try {
        out.add((String) v.getClass().getField("value").get(v));
      } catch (ReflectiveOperationException e) {
        throw new IllegalStateException(e);
      }
    }
    return out;
  }

  /**
   * Replays {@code diff_cases.json} below {@code corpus}: each case against its {@code expect},
   * the coverage of the change kinds, marks modes and refusal codes, and the log against {@code
   * java.log} (rewritten with {@code UPDATE_DIFF=1} or {@code UPDATE_CORPUS=1}) and {@code
   * dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("diff_cases.json"))));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "diff." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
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

    Set<String> kinds = new LinkedHashSet<>();
    Set<String> codes = new LinkedHashSet<>();
    Set<String> marks = new LinkedHashSet<>();
    for (Object co : cases) {
      marks.add(str(co, "marks"));
      Object e = get(co, "expect");
      Object r = get(e, "refused");
      if (r instanceof Map) {
        codes.add(str(r, "code"));
      }
      for (Object d : list(get(get(e, "result"), "documents"))) {
        for (Object ch : list(get(d, "changes"))) {
          kinds.add(str(ch, "kind"));
        }
      }
    }
    check.check(
        "diff.coverage.changeKinds",
        kinds.equals(valuesOf(SpecDiffChangeKind.values())),
        String.join(",", kinds));
    check.check(
        "diff.coverage.refusalCodes",
        codes.equals(valuesOf(SpecDiffRefusalCode.values())),
        String.join(",", codes));
    check.check(
        "diff.coverage.marks",
        marks.equals(valuesOf(SpecDiffMarks.values())),
        String.join(",", marks));

    String log = diffLog(cases, expects);
    Path dir = corpusDir.getParent().resolve("golden").resolve("diff");
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_DIFF")) || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "diff.log == golden/diff/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_DIFF=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check("diff.log == golden/diff/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " diff checks passed");
  }
}
