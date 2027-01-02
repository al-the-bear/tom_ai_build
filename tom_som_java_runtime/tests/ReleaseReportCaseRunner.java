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
import tom_som_runtime.DocSpecsValidator;
import tom_som_runtime.DocSpecsViolation;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecReleaseArtefactPart;
import tom_som_runtime.SpecReleaseReport;
import tom_som_runtime.SpecRoundEndRefusal;
import tom_som_runtime.SpecSectionHistoryRefusal;

/**
 * The release-report tier of the conformance corpus (BP-9, {@code tom_specs_release_cycles.md}
 * §RCY-MRK-REP): {@code releaseReport} — the round reports named in order, the base-to-release
 * report, the completeness check and the index. The case file {@code
 * tom_som_conformance/corpus/release_report_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/release_report_case_runner.dart}) and replayed here as it replays it;
 * its round reports are those of {@code section_history_cases.json}.
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included);
 * every refusal code must have a case; every written report must pass its schema with the
 * clitool's schemas (when {@code tom_specs_clitool} lies beside the corpus); and the log is
 * compared with the committed {@code golden/release_report/java.log} and byte for byte with {@code
 * dart.log}. {@code UPDATE_RELEASE_REPORT=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code
 * java.log}.
 *
 * <p>Run alone with {@code java -cp build ReleaseReportCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ReleaseReportCaseRunner {
  private ReleaseReportCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final int LOG_FORMAT = 1;

  /** The refusal codes the tier must cover. */
  private static final Set<String> REFUSAL_CODES =
      Set.of("notRound", "reportInvalid", "fromDocuments", "toDocuments");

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

  private static String optStr(Object m, String key) {
    Object v = get(m, key);
    return v instanceof String ? (String) v : null;
  }

  private static Map<String, Object> o(Object... kv) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      out.put((String) kv[i], kv[i + 1]);
    }
    return out;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  private static Map<String, SpecDocument> docs(ChangeMarkCaseRunner.Ctx ctx, Object l) {
    Map<String, SpecDocument> out = new LinkedHashMap<>();
    for (Object d : list(l)) {
      out.put(str(d, "name"), CaseDocuments.loadCaseDocument(ctx, d));
    }
    return out;
  }

  private static Map<String, Object> refused(String code, String message) {
    return o(
        "refused", o("code", code, "message", message),
        "result", null,
        "files", null,
        "baseToRelease", null,
        "index", null);
  }

  /** The outcome of case {@code c} over the round {@code reports}, as its {@code expect}. */
  static Map<String, Object> runCase(
      Map<String, Object> c, ChangeMarkCaseRunner.Ctx ctx, List<Object> reports) {
    try {
      List<Map.Entry<String, String>> rounds = new ArrayList<>();
      for (Object i : list(c.get("rounds"))) {
        Object report = reports.get(((Number) i).intValue());
        rounds.add(new AbstractMap.SimpleImmutableEntry<>(str(report, "name"), str(report, "text")));
      }
      Object base = c.get("base");
      List<String> notCovered = new ArrayList<>();
      for (Object x : list(c.get("notCovered"))) {
        notCovered.add((String) x);
      }
      SpecReleaseReport r =
          SpecReleaseReport.releaseReport(
              ctx.model,
              rounds,
              base == null ? null : docs(ctx, base),
              docs(ctx, c.get("release")),
              "tom_uam",
              "1.1.0",
              optStr(c, "kind"),
              optStr(c, "baseVersion"),
              List.of(
                  new SpecReleaseArtefactPart("extracts", false, "no --extracts given"),
                  new SpecReleaseArtefactPart("ir", true, "1 file(s), +3 -1 lines")),
              ctx.schemas,
              notCovered);
      List<Object> files = new ArrayList<>();
      for (Map.Entry<String, String> f : r.rounds) {
        files.add(f.getKey());
      }
      return o(
          "refused", null,
          "result", r.toJson(),
          "files", files,
          "baseToRelease", r.baseToRelease.report,
          "index", r.index);
    } catch (SpecSectionHistoryRefusal e) {
      return refused(e.code.value, e.getMessage());
    } catch (SpecRoundEndRefusal e) {
      return refused(e.code.value, e.getMessage());
    }
  }

  // --- the log ---------------------------------------------------------------------------------

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static void line(StringBuilder b, String s) {
    b.append(s).append('\n');
  }

  /** The log of every case, as {@code releaseReportLog} of the Dart runner writes it. */
  static String releaseReportLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    line(b, "# TomSpecs SOM release report — corpus/release_report_cases.json.");
    line(b, "# Dart and TypeScript must emit byte-identical output.");
    line(b, "FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      line(b, "CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Object r = get(e, "refused");
      if (r instanceof Map) {
        line(b, "REFUSED\t" + str(r, "code") + "\t" + esc(str(r, "message")));
        continue;
      }
      line(b, "RESULT\t" + esc(jsonText(get(e, "result"))));
      List<String> files = new ArrayList<>();
      for (Object f : list(get(e, "files"))) {
        files.add(String.valueOf(f));
      }
      line(b, "FILES\t" + String.join(",", files));
      line(b, "BASE-TO-RELEASE\t" + esc(str(e, "baseToRelease")));
      line(b, "INDEX\t" + esc(str(e, "index")));
    }
    return b.toString();
  }

  // --- the tier --------------------------------------------------------------------------------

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

  private static List<String> messages(DocSpecsValidator v, String text) {
    List<String> out = new ArrayList<>();
    for (DocSpecsViolation x : v.validateMarkdown(text)) {
      out.add(x.message);
    }
    return out;
  }

  /**
   * Replays {@code release_report_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the coverage of the refusal codes, every written report against its schema, and the
   * log against {@code golden/release_report/java.log} (rewritten with {@code
   * UPDATE_RELEASE_REPORT=1} or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data =
        map(Json.parse(read(corpusDir.resolve("release_report_cases.json"))));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> reports =
        list(get(Json.parse(read(corpusDir.resolve(str(data, "reports")))), "reports"));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "releaseReport." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx, reports));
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

    Set<String> codes = new LinkedHashSet<>();
    for (Object c : cases) {
      Object r = get(get(c, "expect"), "refused");
      if (r instanceof Map) {
        codes.add(str(r, "code"));
      }
    }
    check.check(
        "releaseReport.coverage.refusalCodes",
        codes.equals(REFUSAL_CODES),
        String.join(",", codes));

    // Every written report passes its schema with the clitool's schemas.
    Path clitool = corpusDir.getParent().getParent().resolve("tom_specs_clitool").resolve("schemas");
    if (Files.isDirectory(clitool)) {
      DocSpecsValidator v10 = RoundEndCaseRunner.validator(clitool, "1.0");
      DocSpecsValidator v11 = RoundEndCaseRunner.validator(clitool, "1.1");
      DocSpecsValidator v12 = RoundEndCaseRunner.validator(clitool, "1.2");
      for (Object c : cases) {
        Object e = get(c, "expect");
        Object index = get(e, "index");
        if (!(index instanceof String)) {
          continue;
        }
        String cname = "releaseReport." + str(c, "name");
        String b2r = str(e, "baseToRelease");
        boolean planning = b2r.startsWith("<!-- docspec: change-report/1.2 -->");
        boolean counted = map(get(get(e, "result"), "baseToRelease")).containsKey("planningWrites");
        check.check(
            cname + ".planningVersion",
            planning == counted,
            b2r.substring(0, Math.min(40, b2r.length())));
        List<Object[]> checks = new ArrayList<>();
        if (!planning) {
          checks.add(new Object[] {"baseToRelease@1.0", v10, b2r});
          checks.add(new Object[] {"baseToRelease@1.1", v11, b2r});
        }
        checks.add(new Object[] {"baseToRelease@1.2", v12, b2r});
        checks.add(new Object[] {"index@1.1", v11, index});
        checks.add(new Object[] {"index@1.2", v12, index});
        for (Object[] x : checks) {
          List<String> ms = messages((DocSpecsValidator) x[1], (String) x[2]);
          check.check(cname + "." + x[0], ms.isEmpty(), String.join("; ", ms));
        }
      }
    }

    String log = releaseReportLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("release_report");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_RELEASE_REPORT"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "releaseReport.log == golden/release_report/java.log",
        log.equals(own),
        own == null
            ? "java.log is missing (UPDATE_RELEASE_REPORT=1 writes it)"
            : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "releaseReport.log == golden/release_report/dart.log",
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
    System.out.println("OK: " + passed[0] + " release-report checks passed");
  }
}
