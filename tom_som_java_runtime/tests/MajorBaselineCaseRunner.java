import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import tom_som_runtime.Json;
import tom_som_runtime.SpecBaselineDocument;
import tom_som_runtime.SpecBaselineStatus;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecMajorBaseline;
import tom_som_runtime.SpecMajorBaselineRefusal;
import tom_som_runtime.SpecMajorBaselineRefusalCode;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecReleasePart;

/**
 * The history-reset tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-MAJ): {@code majorBaseline}. The case file {@code
 * tom_som_conformance/corpus/major_baseline_cases.json} (over its own model and documents) is
 * built by the Dart reference ({@code tom_som_dart_runtime/test/major_baseline_case_runner.dart})
 * and replayed here as it replays it: every case's outcome against its {@code expect} (compact
 * JSON, key order included), every refusal code and document status covered, the log against
 * {@code golden/major_baseline/java.log} and byte for byte against {@code dart.log}. {@code
 * UPDATE_MAJOR_BASELINE=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build MajorBaselineCaseRunner ../tom_som_conformance/corpus}.
 */
public final class MajorBaselineCaseRunner {
  private MajorBaselineCaseRunner() {}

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

  private static SpecReleasePart part(Object r) {
    return new SpecReleasePart(
        "PRM/release/content", null, nstr(r, "version"), nstr(r, "kind"), null, null,
        nstr(r, "status"), null, null, null, null, null, nstr(r, "tag"), null, List.of(),
        List.of(), List.of());
  }

  /** The values of every entry of {@code list} in {@code doc}: its id and form. */
  static List<Object> revisionEntriesOf(SpecDocument doc, String list) {
    List<Object> out = new ArrayList<>();
    for (String item : doc.listItems(list)) {
      List<String> names = new ArrayList<>(doc.formFieldNames(item + "/content"));
      names.sort(null);
      Map<String, Object> fields = new LinkedHashMap<>();
      for (String f : names) {
        fields.put(f, doc.formField(item + "/content", f));
      }
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("path", item);
      m.put("id", SpecMajorBaseline.specItemIdOf(doc, item));
      m.put("fields", fields);
      out.add(m);
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(
      Map<String, Object> c, ReleaseCaseRunner.Ctx ctx, List<String> files) throws IOException {
    Map<String, SpecDocument> docs = new LinkedHashMap<>();
    for (String f : files) {
      docs.put(f.substring(f.lastIndexOf('/') + 1), ctx.load(f));
    }
    for (Object eo : list(c.get("edits"))) {
      SpecDocument d = docs.get(nstr(eo, "document"));
      String p = nstr(eo, "path");
      switch (nstr(eo, "op")) {
        case "formField":
          d.setFormField(p, nstr(eo, "field"), nstr(eo, "value"));
          break;
        case "clear":
          d.removeValuesUnder(p);
          break;
        case "addItem":
          d.addListItem(p, nstr(eo, "sectionId"));
          break;
        default:
          throw new IllegalStateException("unknown edit " + nstr(eo, "op"));
      }
    }
    Set<String> reachable = new HashSet<>();
    for (Object x : list(c.get("reachable"))) {
      reachable.add(String.valueOf(x));
    }
    try {
      SpecMajorBaseline r =
          SpecMajorBaseline.majorBaseline(
              ctx.model,
              docs,
              part(c.get("release")),
              part(c.get("previous")),
              reachable::contains,
              nstr(c, "deliveryRecord"),
              nstr(c, "date"),
              nstr(c, "author"));
      Map<String, Object> written = new LinkedHashMap<>();
      for (SpecBaselineDocument d : r.documents) {
        SpecDocument w = r.written.get(d.name);
        if (w != null) {
          written.put(d.name, revisionEntriesOf(w, d.list));
        }
      }
      Map<String, Object> out = new LinkedHashMap<>(r.toJson());
      out.put("written", written);
      return out;
    } catch (SpecMajorBaselineRefusal x) {
      Map<String, Object> out = new LinkedHashMap<>();
      out.put("refused", x.toJson());
      return out;
    }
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

  /** The log of every case, as {@code majorBaselineLog} of the Dart runner writes it. */
  static String majorBaselineLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM history reset at a major — corpus/major_baseline_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + get(cases.get(i), "name"));
      Object refused = get(e, "refused");
      if (refused instanceof Map) {
        w.accept(
            "REFUSED\t" + s(get(refused, "code")) + "\t" + opt(get(refused, "concerns")) + "\t"
                + esc(s(get(refused, "message"))));
        for (Object x : list(get(refused, "entries"))) {
          w.accept(
              "UNREACHABLE\t" + s(get(x, "document")) + "\t" + s(get(x, "id")) + "\t"
                  + opt(get(x, "changeId")));
        }
        continue;
      }
      Object entry = get(e, "entry");
      w.accept(
          "BASELINE\t" + s(get(e, "major")) + "\t" + s(get(e, "release")) + "\t"
              + s(get(e, "previous")) + "\t" + s(get(e, "tag")) + "\t" + s(get(entry, "id")));
      w.accept(
          "ENTRY\t" + s(get(entry, "version")) + "\t" + s(get(entry, "date")) + "\t"
              + s(get(entry, "changeId")) + "\t" + esc(s(get(entry, "summary"))));
      Object written = get(e, "written");
      for (Object d : list(get(e, "documents"))) {
        w.accept(
            "DOCUMENT\t" + s(get(d, "name")) + "\t" + s(get(d, "status")) + "\t"
                + opt(get(d, "entry")) + "\t" + opt(get(d, "author")));
        for (Object x : list(get(d, "dropped"))) {
          w.accept(
              "DROPPED\t" + s(get(x, "id")) + "\t" + opt(get(x, "version")) + "\t"
                  + opt(get(x, "changeId")));
        }
        for (Object x : list(get(written, s(get(d, "name"))))) {
          Object f = get(x, "fields");
          w.accept(
              "KEPT\t" + s(get(x, "id")) + "\t" + opt(get(f, "version")) + "\t"
                  + opt(get(f, "author")) + "\t" + opt(get(f, "changeId")));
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
        "major_baseline.every " + what + " has a case",
        missing.isEmpty() && extra.isEmpty(),
        "missing " + String.join(", ", missing) + "; unknown " + String.join(", ", extra));
  }

  /**
   * Replays {@code major_baseline_cases.json} below {@code corpus}: each case against its {@code
   * expect}, every refusal code and document status covered, and the log against {@code java.log}
   * and {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("major_baseline_cases.json"))));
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
      String name = "major_baseline." + c.get("name");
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
    Set<String> statuses = new LinkedHashSet<>();
    for (Object c : cases) {
      Object r = get(get(c, "expect"), "refused");
      if (r instanceof Map) {
        codes.add(s(get(r, "code")));
      }
      for (Object d : list(get(get(c, "expect"), "documents"))) {
        statuses.add(s(get(d, "status")));
      }
    }
    Set<String> allCodes = new LinkedHashSet<>();
    for (SpecMajorBaselineRefusalCode k : SpecMajorBaselineRefusalCode.values()) {
      allCodes.add(k.value);
    }
    Set<String> allStatuses = new LinkedHashSet<>();
    for (SpecBaselineStatus k : SpecBaselineStatus.values()) {
      allStatuses.add(k.value);
    }
    coverage(check, "refusal code", allCodes, codes);
    coverage(check, "document status", allStatuses, statuses);

    String log = majorBaselineLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("major_baseline");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_MAJOR_BASELINE"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "major_baseline.log == golden/major_baseline/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_MAJOR_BASELINE=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "major_baseline.log == golden/major_baseline/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " major_baseline checks passed");
  }
}
