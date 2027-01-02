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
import tom_som_runtime.SpecChangeReport;
import tom_som_runtime.SpecChangeReportSection;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecReleaseChangeMark;
import tom_som_runtime.SpecReviewAnnotations;
import tom_som_runtime.SpecSectionHistory;
import tom_som_runtime.SpecSectionHistoryRefusal;
import tom_som_runtime.SpecSectionHistoryRefusalCode;

/**
 * The section-history tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-MRK-RND): {@code SpecChangeReport.read} (a round report's embedded section and changed
 * sections), {@code releaseChangeMarksOf} / {@code conflictBlocksOf}, and {@code sectionHistory}
 * — one section followed through a release's round reports and the history document. The case
 * file {@code tom_som_conformance/corpus/section_history_cases.json} is built by the Dart reference
 * ({@code tom_som_dart_runtime/test/section_history_case_runner.dart}) and replayed here as it
 * replays it.
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included);
 * every refusal code must have a case; and the log is compared with the committed {@code
 * golden/section_history/java.log} and byte for byte with {@code dart.log}. {@code
 * UPDATE_SECTION_HISTORY=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build SectionHistoryCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class SectionHistoryCaseRunner {
  private SectionHistoryCaseRunner() {}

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

  private static SpecChangeReport report(List<Object> reports, int i) {
    return SpecChangeReport.read(str(reports.get(i), "text"), str(reports.get(i), "name"), null);
  }

  /** The outcome of case {@code c} over the case file's {@code reports}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, List<Object> reports) {
    switch (str(c, "kind")) {
      case "marks":
        {
          List<Object> rows = new ArrayList<>();
          for (Object t : list(c.get("texts"))) {
            String s = (String) t;
            List<Object> marks = new ArrayList<>();
            for (SpecReleaseChangeMark m : SpecReviewAnnotations.releaseChangeMarksOf(s)) {
              marks.add(m.toJson());
            }
            rows.add(List.of(s, marks, new ArrayList<Object>(SpecReviewAnnotations.conflictBlocksOf(s))));
          }
          return o("rows", rows);
        }
      case "read":
        try {
          SpecChangeReport r = report(reports, ((Number) c.get("report")).intValue());
          List<Object> sections = new ArrayList<>();
          for (SpecChangeReportSection s : r.sections) {
            sections.add(s.toJson());
          }
          return o("refused", null, "report", o("name", r.name, "data", r.data, "sections", sections));
        } catch (SpecSectionHistoryRefusal e) {
          return o("refused", e.toJson(), "report", null);
        }
      case "history":
        try {
          List<SpecChangeReport> rs = new ArrayList<>();
          for (Object i : list(c.get("reports"))) {
            rs.add(report(reports, ((Number) i).intValue()));
          }
          SpecSectionHistory h =
              SpecSectionHistory.sectionHistory(
                  rs, str(c, "section"), optStr(c, "chain"), optStr(c, "document"));
          return o("refused", null, "result", h.toJson(), "markdown", h.markdown);
        } catch (SpecSectionHistoryRefusal e) {
          return o("refused", e.toJson(), "result", null, "markdown", null);
        }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  // --- the log ---------------------------------------------------------------------------------

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static void line(StringBuilder b, String s) {
    b.append(s).append('\n');
  }

  /** The log of every case, as {@code sectionHistoryLog} of the Dart runner writes it. */
  static String sectionHistoryLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    line(b, "# TomSpecs SOM section history — corpus/section_history_cases.json.");
    line(b, "# Dart and TypeScript must emit byte-identical output.");
    line(b, "FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object c = cases.get(i);
      Object e = expects.get(i);
      String kind = str(c, "kind");
      line(b, "CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      switch (kind) {
        case "marks":
          for (Object r : list(get(e, "rows"))) {
            List<Object> row = list(r);
            line(
                b,
                "ROW\t"
                    + esc((String) row.get(0))
                    + "\t"
                    + esc(jsonText(row.get(1)))
                    + "\t"
                    + esc(jsonText(row.get(2))));
          }
          break;
        case "read":
          {
            line(b, "REFUSED\t" + esc(jsonText(get(e, "refused"))));
            Object r = get(e, "report");
            if (r != null) {
              line(b, "DATA\t" + esc(jsonText(get(r, "data"))));
              line(b, "SECTIONS\t" + esc(jsonText(get(r, "sections"))));
            }
            break;
          }
        case "history":
          {
            line(b, "REFUSED\t" + esc(jsonText(get(e, "refused"))));
            line(b, "RESULT\t" + esc(jsonText(get(e, "result"))));
            Object md = get(e, "markdown");
            line(b, "MARKDOWN\t" + (md == null ? "-" : esc((String) md)));
            break;
          }
        default:
          break;
      }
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

  /**
   * Replays {@code section_history_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the coverage of the refusal codes, and the log against {@code
   * golden/section_history/java.log} (rewritten with {@code UPDATE_SECTION_HISTORY=1} or {@code
   * UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data =
        map(Json.parse(read(corpusDir.resolve("section_history_cases.json"))));
    List<Object> reports = list(data.get("reports"));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "sectionHistory." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, reports));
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
    Set<String> all = new LinkedHashSet<>();
    for (SpecSectionHistoryRefusalCode x : SpecSectionHistoryRefusalCode.values()) {
      all.add(x.value);
    }
    check.check(
        "sectionHistory.coverage.refusalCodes", codes.equals(all), String.join(",", codes));

    String log = sectionHistoryLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("section_history");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_SECTION_HISTORY"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "sectionHistory.log == golden/section_history/java.log",
        log.equals(own),
        own == null
            ? "java.log is missing (UPDATE_SECTION_HISTORY=1 writes it)"
            : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "sectionHistory.log == golden/section_history/dart.log",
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
    System.out.println("OK: " + passed[0] + " section-history checks passed");
  }
}
