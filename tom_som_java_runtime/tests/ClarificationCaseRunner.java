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
import tom_som_runtime.SpecClarificationFindingCode;
import tom_som_runtime.SpecClarificationOutcome;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecImpactTestMapping;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecMajorBaseline;
import tom_som_runtime.SpecModel;

/**
 * The clarification-merge tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-DEF-MRG): {@code clarificationWorklist}, {@code checkClarifications} and {@code
 * testMappingsOfBacklinks}. The case file {@code
 * tom_som_conformance/corpus/clarification_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/clarification_case_runner.dart}) and replayed here as it replays it:
 * every case's outcome against its {@code expect} (compact JSON, key order included), every
 * finding code and outcome covered, the log against {@code golden/clarification/java.log} and byte
 * for byte against {@code dart.log}. {@code UPDATE_CLARIFICATION=1} (or {@code UPDATE_CORPUS=1})
 * rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ClarificationCaseRunner ../tom_som_conformance/corpus}.
 */
public final class ClarificationCaseRunner {
  private ClarificationCaseRunner() {}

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
    return o instanceof List ? (List<Object>) o : List.of();
  }

  private static Object get(Object m, String key) {
    Map<String, Object> mm = map(m);
    return mm == null ? null : mm.get(key);
  }

  private static String nstr(Object m, String key) {
    Object v = get(m, key);
    return v == null ? null : String.valueOf(v);
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  private static List<SpecImpactTestMapping> mappings(Object v) {
    List<SpecImpactTestMapping> out = new ArrayList<>();
    for (Object t : list(v)) {
      List<String> sections = new ArrayList<>();
      for (Object x : list(get(t, "sections"))) {
        sections.add(String.valueOf(x));
      }
      out.add(new SpecImpactTestMapping(nstr(t, "test"), sections));
    }
    return out;
  }

  private static Map<String, SpecDocument> documents(
      ReleaseCaseRunner.Ctx ctx, List<String> files, List<Object> edits) throws IOException {
    Map<String, SpecDocument> docs = new LinkedHashMap<>();
    for (String f : files) {
      docs.put(f.substring(f.lastIndexOf('/') + 1), ctx.load(f));
    }
    for (Object e : edits) {
      SpecDocument d = docs.get(nstr(e, "document"));
      String p = nstr(e, "path");
      switch (nstr(e, "op")) {
        case "formField":
          d.setFormField(p, nstr(e, "field"), nstr(e, "value"));
          break;
        case "clear":
          d.removeValuesUnder(p);
          break;
        case "addItem":
          d.addListItem(p, nstr(e, "sectionId"));
          break;
        case "removeItem":
          d.removeListItem(p);
          break;
        default:
          throw new IllegalStateException("unknown edit " + nstr(e, "op"));
      }
    }
    return docs;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(
      Map<String, Object> c, ReleaseCaseRunner.Ctx ctx, List<String> files) throws IOException {
    Object backlinks = c.get("backlinks");
    List<SpecImpactTestMapping> tests =
        backlinks instanceof Map
            ? SpecMajorBaseline.testMappingsOfBacklinks(map(backlinks))
            : mappings(c.get("tests"));
    List<Object> edits = list(c.get("edits"));
    Map<String, Object> out = new LinkedHashMap<>();
    if (backlinks instanceof Map) {
      List<Object> ts = new ArrayList<>();
      for (SpecImpactTestMapping t : tests) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("test", t.test);
        m.put("sections", new ArrayList<Object>(t.sections));
        ts.add(m);
      }
      out.put("tests", ts);
    }
    switch (nstr(c, "kind")) {
      case "worklist":
        out.put(
            "worklist",
            SpecMajorBaseline.clarificationWorklist(
                    documents(ctx, files, edits), tests, nstr(c, "changeItem"))
                .toJson());
        break;
      case "check":
        {
          Object wb = c.get("worklistBacklinks");
          Map<String, Object> worklist =
              map(
                  Json.parse(
                      jsonText(
                          SpecMajorBaseline.clarificationWorklist(
                                  documents(ctx, files, List.of()),
                                  wb instanceof Map
                                      ? SpecMajorBaseline.testMappingsOfBacklinks(map(wb))
                                      : mappings(c.get("worklistTests")),
                                  null)
                              .toJson())));
          for (Object d : list(c.get("decisions"))) {
            for (Object it : list(worklist.get("items"))) {
              for (Object x : list(get(it, "clarifications"))) {
                if (String.valueOf(get(x, "sectionId")).equals(nstr(d, "sectionId"))) {
                  map(x).put("decision", get(d, "decision"));
                  map(x).put("reason", get(d, "reason"));
                }
              }
            }
          }
          out.put(
              "check",
              SpecMajorBaseline.checkClarifications(documents(ctx, files, edits), worklist, tests)
                  .toJson());
          break;
        }
      default:
        throw new IllegalStateException("unknown kind " + nstr(c, "kind"));
    }
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String s(Object v) {
    return String.valueOf(v);
  }

  private static String joined(Object v) {
    List<String> l = new ArrayList<>();
    for (Object x : list(v)) {
      l.add(String.valueOf(x));
    }
    return l.isEmpty() ? "-" : esc(String.join(",", l));
  }

  private static String fields(Object v) {
    Map<String, Object> m = map(v);
    if (m == null || m.isEmpty()) {
      return "-";
    }
    List<String> parts = new ArrayList<>();
    for (Map.Entry<String, Object> e : m.entrySet()) {
      parts.add(e.getKey() + "=" + e.getValue());
    }
    return esc(String.join("; ", parts));
  }

  /** The log of every case, as {@code clarificationLog} of the Dart runner writes it. */
  static String clarificationLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM clarification merge — corpus/clarification_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + nstr(cases.get(i), "kind") + "\t" + esc(nstr(cases.get(i), "name")));
      for (Object t : list(get(e, "tests"))) {
        w.accept("TEST\t" + esc(s(get(t, "test"))) + "\t" + joined(get(t, "sections")));
      }
      Object wl = get(e, "worklist");
      if (wl instanceof Map) {
        List<Object> items = list(get(wl, "items"));
        int count = 0;
        for (Object it : items) {
          count += list(get(it, "clarifications")).size();
        }
        w.accept("WORKLIST\t" + opt(get(wl, "changeItem")) + "\t" + items.size() + "\t" + count);
        for (Object it : items) {
          w.accept(
              "ITEM\t" + s(get(it, "document")) + "\t" + s(get(it, "sectionId")) + "\t"
                  + s(get(it, "path")) + "\t" + opt(get(it, "headline")) + "\t"
                  + fields(get(it, "mainText")));
          for (Object x : list(get(it, "clarifications"))) {
            w.accept(
                "CLARIFICATION\t" + s(get(x, "sectionId")) + "\t" + s(get(x, "kind")) + "\t"
                    + esc(s(get(x, "origin"))) + "\t" + joined(get(x, "tests")) + "\t"
                    + fields(get(x, "fields")));
          }
          for (Object g : list(get(it, "overlaps"))) {
            w.accept("OVERLAP\t" + joined(g));
          }
        }
      }
      Object k = get(e, "check");
      if (k instanceof Map) {
        for (Object o : list(get(k, "clarifications"))) {
          w.accept(
              "OUTCOME\t" + s(get(o, "document")) + "\t" + s(get(o, "sectionId")) + "\t"
                  + s(get(o, "outcome")));
        }
        for (Object f : list(get(k, "findings"))) {
          w.accept(
              "FINDING\t" + s(get(f, "code")) + "\t" + s(get(f, "document")) + "\t"
                  + s(get(f, "sectionId")) + "\t" + opt(get(f, "test")) + "\t"
                  + esc(s(get(f, "message"))));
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
        return "first diff at line " + (i + 1) + ": got " + Json.write(x) + " want " + Json.write(y);
      }
    }
    return "";
  }

  private static void coverage(Check check, String what, Set<String> all, Set<String> seen) {
    List<String> missing = new ArrayList<>();
    for (String x : all) {
      if (!seen.contains(x)) {
        missing.add(x);
      }
    }
    List<String> extra = new ArrayList<>();
    for (String x : seen) {
      if (!all.contains(x)) {
        extra.add(x);
      }
    }
    check.check(
        "clarification.every " + what + " has a case",
        missing.isEmpty() && extra.isEmpty(),
        "missing " + String.join(", ", missing) + "; unknown " + String.join(", ", extra));
  }

  /**
   * Replays {@code clarification_cases.json} below {@code corpus}: each case against its {@code
   * expect}, every finding code and outcome covered, and the log against {@code java.log} and
   * {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("clarification_cases.json"))));
    ReleaseCaseRunner.Ctx ctx =
        new ReleaseCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(nstr(data, "model")))))));
    List<String> files = new ArrayList<>();
    for (Object x : list(data.get("documents"))) {
      files.add(String.valueOf(x));
    }
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "clarification." + c.get("name");
      String got;
      try {
        got = jsonText(runCase(c, ctx, files));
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
    Set<String> outcomes = new LinkedHashSet<>();
    for (Object c : cases) {
      Object k = get(get(c, "expect"), "check");
      for (Object f : list(get(k, "findings"))) {
        codes.add(s(get(f, "code")));
      }
      for (Object o : list(get(k, "clarifications"))) {
        outcomes.add(s(get(o, "outcome")));
      }
    }
    Set<String> allCodes = new LinkedHashSet<>();
    for (SpecClarificationFindingCode x : SpecClarificationFindingCode.values()) {
      allCodes.add(x.value);
    }
    Set<String> allOutcomes = new LinkedHashSet<>();
    for (SpecClarificationOutcome x : SpecClarificationOutcome.values()) {
      allOutcomes.add(x.value);
    }
    coverage(check, "finding code", allCodes, codes);
    coverage(check, "outcome", allOutcomes, outcomes);

    String log = clarificationLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("clarification");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_CLARIFICATION"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "clarification.log == golden/clarification/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_CLARIFICATION=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "clarification.log == golden/clarification/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " clarification checks passed");
  }
}
