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
import tom_som_runtime.CodeSpecsAreaCatalog;
import tom_som_runtime.CodeSpecsExtract;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecImpactFindingCode;
import tom_som_runtime.SpecImpactRootWalk;
import tom_som_runtime.SpecImpactSet;
import tom_som_runtime.SpecImpactSetRefusal;
import tom_som_runtime.SpecImpactSetRefusalCode;
import tom_som_runtime.SpecImpactTestMapping;
import tom_som_runtime.SpecImpactVerdicts;
import tom_som_runtime.SpecImpactWalk;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;

/**
 * The impact-set tier of the conformance corpus (RC-T4, {@code tom_specs_release_cycles.md}):
 * {@code tom_som_conformance/corpus/impact_set_cases.json}, built by the Dart reference ({@code
 * tom_som_dart_runtime/test/impact_set_case_runner.dart}) and replayed here as it replays it — the
 * walk of the corpus model's demo state, the verdicts, the catalogue and extracts of {@code
 * codespecs_extract_cases.json}; every case's outcome against its {@code expect} (compact JSON, key
 * order included), every finding and refusal code covered, and the log against {@code
 * golden/impact_set/java.log} and byte for byte against {@code dart.log}. {@code
 * UPDATE_IMPACT_SET=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ImpactSetCaseRunner ../tom_som_conformance/corpus}.
 */
public final class ImpactSetCaseRunner {
  private ImpactSetCaseRunner() {}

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
    return o instanceof List ? (List<Object>) o : List.of();
  }

  private static String optStr(Map<String, Object> m, String key) {
    Object v = m == null ? null : m.get(key);
    return v instanceof String ? (String) v : null;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** What every case runs over. */
  static final class Ctx {
    final List<SpecImpactRootWalk> walk;
    final CodeSpecsAreaCatalog catalog;
    final List<CodeSpecsExtract> extracts;

    Ctx(Path corpus) throws IOException {
      Map<String, Object> codespecs = map(Json.parse(read(corpus.resolve("codespecs_extract_cases.json"))));
      SpecDocument demo = new SpecDocument();
      demo.loadJson(map(Json.parse(read(corpus.resolve("state.json")))));
      Map<String, SpecDocument> docs = new LinkedHashMap<>();
      docs.put("Demo", demo);
      walk =
          SpecImpactWalk.specImpactWalk(
              SpecModel.fromJson(map(Json.parse(read(corpus.resolve("model.meta.json"))))), docs);
      catalog = CodeSpecsAreaCatalog.fromJson(map(codespecs.get("catalog")));
      extracts = new ArrayList<>();
      for (Object x : list(codespecs.get("extracts"))) {
        extracts.add(CodeSpecsExtract.fromYaml((String) map(x).get("yaml")));
      }
    }
  }

  private static Map<String, Object> o(Object... kv) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      out.put((String) kv[i], kv[i + 1]);
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, Ctx ctx) {
    try {
      SpecImpactVerdicts verdicts = SpecImpactVerdicts.read((String) c.get("verdicts"));
      String testsText = optStr(c, "tests");
      List<SpecImpactTestMapping> tests =
          testsText == null ? null : SpecImpactSet.readImpactTestsMap(testsText);
      Object backlinks = c.get("backlinks");
      SpecImpactSet set =
          SpecImpactSet.impactSet(
              ctx.walk,
              verdicts,
              ctx.catalog,
              Boolean.TRUE.equals(c.get("extracts")) ? ctx.extracts : null,
              backlinks instanceof Map ? map(backlinks) : null,
              tests,
              optStr(c, "product"),
              optStr(c, "version"));
      return o(
          "refused", null,
          "result", set.toJson(),
          "evaluation",
              SpecImpactSet.impactEvaluationMarkdown(
                  verdicts, set, optStr(c, "product"), optStr(c, "version")));
    } catch (SpecImpactSetRefusal e) {
      return o("refused", e.toJson(), "result", null, "evaluation", null);
    }
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /** The log of every case, as {@code impactSetLog} of the Dart runner writes it. */
  static String impactSetLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM impact set — corpus/impact_set_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Map<String, Object> e = map(expects.get(i));
      w.accept("CASE\t" + i + "\t" + map(cases.get(i)).get("name"));
      Object r = e.get("refused");
      if (r instanceof Map) {
        w.accept("REFUSED\t" + map(r).get("code") + "\t" + esc(String.valueOf(map(r).get("message"))));
        continue;
      }
      Map<String, Object> result = map(e.get("result"));
      for (Object f : list(result == null ? null : result.get("findings"))) {
        w.accept("FINDING\t" + esc(jsonText(f)));
      }
      Object set = result == null ? null : result.get("set");
      w.accept("SET\t" + (set == null ? "-" : esc(SpecEmbedded.writeEmbeddedYaml(set))));
      w.accept("EVALUATION\t" + esc(String.valueOf(e.get("evaluation"))));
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

  private static Set<String> values(Object[] constants) {
    Set<String> out = new LinkedHashSet<>();
    for (Object k : constants) {
      if (k instanceof SpecImpactFindingCode) {
        out.add(((SpecImpactFindingCode) k).value);
      } else {
        out.add(((SpecImpactSetRefusalCode) k).value);
      }
    }
    return out;
  }

  /**
   * Replays {@code impact_set_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the coverage of the finding and refusal codes, and the log against {@code java.log}
   * and {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("impact_set_cases.json"))));
    Ctx ctx = new Ctx(corpusDir);
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "impactSet." + c.get("name");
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

    Set<String> findings = new LinkedHashSet<>();
    Set<String> refusals = new LinkedHashSet<>();
    for (Object co : cases) {
      Map<String, Object> e = map(map(co).get("expect"));
      Object r = e.get("refused");
      if (r instanceof Map) {
        refusals.add((String) map(r).get("code"));
      }
      Object result = e.get("result");
      for (Object f : list(result instanceof Map ? map(result).get("findings") : null)) {
        findings.add((String) map(f).get("code"));
      }
    }
    check.check(
        "impactSet.coverage.findingCodes",
        findings.equals(values(SpecImpactFindingCode.values())),
        String.join(",", findings));
    check.check(
        "impactSet.coverage.refusalCodes",
        refusals.equals(values(SpecImpactSetRefusalCode.values())),
        String.join(",", refusals));

    String log = impactSetLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("impact_set");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_IMPACT_SET")) || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "impactSet.log == golden/impact_set/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_IMPACT_SET=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("impactSet.log == golden/impact_set/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " impact-set checks passed");
  }
}
