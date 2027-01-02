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
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecSyncAgreed;
import tom_som_runtime.SpecSyncCheck;
import tom_som_runtime.SpecSyncSide;
import tom_som_runtime.SpecSyncVerdict;

/**
 * The cross-product check tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-SYN-CHK, {@code tom_specs_model_rules.md} §9.7.1): {@code syncCheck}. The case file {@code
 * tom_som_conformance/corpus/sync_check_cases.json} (over the release tier's model and Blueprint
 * and a second model version, {@code sync_partner.meta.json}) is built by the Dart reference
 * ({@code tom_som_dart_runtime/test/sync_check_case_runner.dart}) and replayed here as it replays
 * it.
 *
 * <p>A case: {@code name}; {@code ours} and {@code partner} ({@code {product, model, documents}},
 * the partner null when not given); {@code partnerProduct}; {@code agreed}; {@code only}; and
 * {@code expect}, the result ({@code SpecSyncResult.toJson}).
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included);
 * every verdict has a case; the log is compared with the committed {@code
 * golden/sync_check/java.log} and byte for byte with {@code dart.log}. {@code
 * UPDATE_SYNC_CHECK=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log} from the outcomes.
 *
 * <p>Run alone with {@code java -cp build SyncCheckCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class SyncCheckCaseRunner {
  private SyncCheckCaseRunner() {}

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

  /** The models of the tier: {@code release} and {@code partner}. */
  static final class Models {
    final ReleaseCaseRunner.Ctx ctx;
    final SpecModel partner;

    Models(ReleaseCaseRunner.Ctx ctx, SpecModel partner) {
      this.ctx = ctx;
      this.partner = partner;
    }

    SpecModel model(String name) {
      return "partner".equals(name) ? partner : ctx.model;
    }
  }

  /** The document {@code d} ({@code {name, file, edits}}), read and edited; null file: empty. */
  private static SpecDocument load(ReleaseCaseRunner.Ctx ctx, Object d) throws IOException {
    String file = (String) get(d, "file");
    SpecDocument doc = file == null ? new SpecDocument() : ctx.load(file);
    for (Object e : list(get(d, "edits"))) {
      String p = str(e, "path");
      switch (str(e, "op")) {
        case "formField":
          doc.setFormField(p, str(e, "field"), str(e, "value"));
          break;
        case "clear":
          doc.removeValuesUnder(p);
          break;
        case "addItem":
          doc.addListItem(p, str(e, "sectionId"));
          break;
        case "itemId":
          doc.setItemSectionId(p, str(e, "value"));
          break;
        case "changes":
          {
            List<String> v = new ArrayList<>();
            for (Object x : list(get(e, "value"))) {
              v.add(String.valueOf(x));
            }
            doc.setChanges(p, v);
            break;
          }
        default:
          throw new IllegalStateException("unknown edit " + str(e, "op"));
      }
    }
    return doc;
  }

  private static SpecSyncSide side(Models m, Object s) throws IOException {
    SpecModel model = m.model(str(s, "model"));
    List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
    for (Object d : list(get(s, "documents"))) {
      docs.add(new AbstractMap.SimpleImmutableEntry<>(str(d, "name"), load(m.ctx, d)));
    }
    return new SpecSyncSide(str(s, "product"), new SpecDocumentSet(model, docs));
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, Models m) throws IOException {
    Object partner = c.get("partner");
    Map<String, SpecSyncAgreed> agreed = new LinkedHashMap<>();
    Object a = c.get("agreed");
    if (a instanceof Map) {
      for (Map.Entry<String, Object> e : map(a).entrySet()) {
        agreed.put(
            e.getKey(),
            new SpecSyncAgreed(
                load(m.ctx, get(e.getValue(), "document")), str(e.getValue(), "path")));
      }
    }
    Object only = c.get("only");
    List<String> onlyList = null;
    if (only instanceof List) {
      onlyList = new ArrayList<>();
      for (Object x : list(only)) {
        onlyList.add(String.valueOf(x));
      }
    }
    return SpecSyncCheck.syncCheck(
            side(m, c.get("ours")),
            partner instanceof Map ? side(m, partner) : null,
            str(c, "partnerProduct"),
            agreed,
            onlyList)
        .toJson();
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String joinAll(List<Object> l) {
    List<String> s = new ArrayList<>();
    for (Object x : l) {
      s.add(String.valueOf(x));
    }
    return String.join(",", s);
  }

  /** The log of every case, as {@code syncCheckLog} of the Dart runner writes it. */
  static String syncCheckLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      for (Object s : list(get(e, "sections"))) {
        w.accept(
            "SECTION\t" + get(s, "section") + "\t" + get(s, "side") + "\t" + get(s, "verdict")
                + "\t" + opt(get(s, "reason")));
        for (Object x : list(get(s, "entries"))) {
          w.accept(
              "ENTRY\t" + esc(String.valueOf(get(x, "path"))) + "\t" + opt(get(x, "old")) + "\t"
                  + opt(get(x, "new")));
        }
        List<Object> nc = list(get(s, "notComparable"));
        if (!nc.isEmpty()) {
          w.accept("NOTCOMPARABLE\t" + esc(joinAll(nc)));
        }
        List<Object> ours = list(get(s, "ourChangeItems"));
        List<Object> theirs = list(get(s, "partnerChangeItems"));
        if (!ours.isEmpty() || !theirs.isEmpty()) {
          w.accept(
              "ITEMS\t" + (ours.isEmpty() ? "-" : joinAll(ours)) + "\t"
                  + (theirs.isEmpty() ? "-" : joinAll(theirs)));
        }
      }
      w.accept("CLEAN\t" + get(e, "clean"));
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

  /**
   * Replays {@code sync_check_cases.json} below {@code corpus}: each case against its {@code
   * expect}, every verdict covered, and the log against {@code java.log} (rewritten with {@code
   * UPDATE_SYNC_CHECK=1} or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("sync_check_cases.json"))));
    Models m =
        new Models(
            new ReleaseCaseRunner.Ctx(corpusDir, model(corpusDir, str(data, "model"))),
            model(corpusDir, str(data, "partnerModel")));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "sync_check." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, m));
      } catch (RuntimeException | IOException e) {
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

    Set<String> verdicts = new LinkedHashSet<>();
    for (Object c : cases) {
      for (Object s : list(get(get(c, "expect"), "sections"))) {
        verdicts.add(String.valueOf(get(s, "verdict")));
      }
    }
    Set<String> all = new LinkedHashSet<>();
    for (SpecSyncVerdict v : SpecSyncVerdict.values()) {
      all.add(v.value);
    }
    List<String> missing = new ArrayList<>();
    for (String v : all) {
      if (!verdicts.contains(v)) {
        missing.add(v);
      }
    }
    List<String> unknown = new ArrayList<>();
    for (String v : verdicts) {
      if (!all.contains(v)) {
        unknown.add(v);
      }
    }
    check.check(
        "sync_check.every verdict has a case",
        missing.isEmpty() && unknown.isEmpty(),
        "missing " + String.join(", ", missing) + "; unknown " + String.join(", ", unknown));

    String log = syncCheckLog(cases, expects);
    Path dir = corpusDir.getParent().resolve("golden").resolve("sync_check");
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_SYNC_CHECK"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "sync_check.log == golden/sync_check/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_SYNC_CHECK=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        "sync_check.log == golden/sync_check/dart.log", log.equals(dart), firstDiff(log, dart));
  }

  private static SpecModel model(Path corpusDir, String file) throws IOException {
    return SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(file)))));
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
    System.out.println("OK: " + passed[0] + " sync check checks passed");
  }
}
