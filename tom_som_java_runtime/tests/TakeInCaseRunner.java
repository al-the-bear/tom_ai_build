import java.io.IOException;
import java.io.PrintWriter;
import java.io.StringWriter;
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
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRoot;
import tom_som_runtime.SpecTakeIn;
import tom_som_runtime.SpecTakeInRefusal;
import tom_som_runtime.SpecTakeInRefusalCode;
import tom_som_runtime.SpecTakeInResult;
import tom_som_runtime.SpecTakeInSide;

/**
 * The take-in tier of the conformance corpus ({@code tom_specs_release_cycles.md} §RCY-PAR-TAK):
 * {@link SpecTakeIn#takeIn} — another line's released release merged into a release in work as
 * release change marks naming qualified items, the {@code PRM}'s {@code takenIn} entry, the
 * document-set checks and the overlap with an impact set. The case file {@code
 * tom_som_conformance/corpus/take_in_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/take_in_case_runner.dart}) and replayed here as it replays it: every
 * case's outcome against its {@code expect} (compact JSON, key order included), every refusal code
 * and {@code alreadyTakenIn} covered, every written document through YAML, and the log — {@code
 * golden/take_in/java.log} — against the committed file and byte for byte against {@code
 * dart.log}.
 *
 * <p>{@code UPDATE_TAKE_IN=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log} from the
 * outcomes.
 *
 * <p>Run alone with {@code java -cp build TakeInCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class TakeInCaseRunner {
  private TakeInCaseRunner() {}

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

  /** The change time the marks record. */
  private static final String AT = "2027-03-01T10:00+01:00";

  private static String yaml(ChangeMarkCaseRunner.Ctx ctx, SpecDocument doc) {
    for (SpecRoot r : ctx.model.roots) {
      if (doc.hasValuesUnder(r.sectionId != null ? r.sectionId : r.type)) {
        return SpecDocumentYaml.encode(doc, ctx.tree(r.type), null);
      }
    }
    throw new IllegalStateException("no root of the model");
  }

  private static SpecTakeInSide side(ChangeMarkCaseRunner.Ctx ctx, Object s) {
    Map<String, SpecDocument> docs = new LinkedHashMap<>();
    docs.put("a.sbp.tomspecs.yaml", CaseDocuments.loadCaseDocument(ctx, get(s, "sbp")));
    return new SpecTakeInSide(docs, CaseDocuments.loadCaseDocument(ctx, get(s, "prm")));
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ChangeMarkCaseRunner.Ctx ctx) {
    Object impact = c.get("impact");
    Object phase = c.get("phase");
    List<SpecDocument> others = new ArrayList<>();
    for (Object o : list(c.get("others"))) {
      others.add(CaseDocuments.loadCaseDocument(ctx, o));
    }
    Map<String, Object> out = new LinkedHashMap<>();
    try {
      SpecTakeInResult r =
          SpecTakeIn.takeIn(
              ctx.model,
              side(ctx, c.get("release")),
              side(ctx, c.get("from")),
              side(ctx, c.get("base")),
              "2027-03-01",
              others,
              map(impact),
              phase instanceof Number ? ((Number) phase).intValue() : null,
              "alice",
              AT,
              ctx.schemas);
      Map<String, Object> documents = new LinkedHashMap<>();
      for (String n : r.changed) {
        documents.put(n, yaml(ctx, r.documents.get(n)));
      }
      out.put("refused", null);
      out.put("result", r.toJson());
      out.put("documents", documents);
      out.put("prm", r.prm == null ? null : yaml(ctx, r.prm));
    } catch (SpecTakeInRefusal e) {
      out.put("refused", e.toJson());
      out.put("result", null);
      out.put("documents", null);
      out.put("prm", null);
    }
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  /**
   * The log of every case, as {@code takeInLog} of the Dart runner writes it ({@code expects}, one
   * per case, each read as the corpus holds it).
   */
  static String takeInLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM take-in — corpus/take_in_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object e = expects.get(i);
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Map<String, Object> r = map(get(e, "refused"));
      if (r != null) {
        w.accept("REFUSED\t" + r.get("code") + "\t" + esc(String.valueOf(r.get("message"))));
        continue;
      }
      w.accept("RESULT\t" + esc(jsonText(get(e, "result"))));
      Map<String, Object> docs = map(get(e, "documents"));
      if (docs != null) {
        for (Map.Entry<String, Object> en : docs.entrySet()) {
          w.accept("DOCUMENT\t" + en.getKey() + "\t" + esc(String.valueOf(en.getValue())));
        }
      }
      Object prm = get(e, "prm");
      w.accept("PRM\t" + esc(prm == null ? "-" : String.valueOf(prm)));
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
   * Replays {@code take_in_cases.json} below {@code corpus}: each case against its {@code expect},
   * the refusal codes and {@code alreadyTakenIn} covered, every written document through YAML, and
   * the log against {@code java.log} (rewritten with {@code UPDATE_TAKE_IN=1} or {@code
   * UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("take_in_cases.json"))));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "takeIn." + str(c, "name");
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

    // Every refusal code has a case, and one case answers alreadyTakenIn.
    Set<String> codes = new LinkedHashSet<>();
    boolean already = false;
    for (Object co : cases) {
      Object e = get(co, "expect");
      Map<String, Object> r = map(get(e, "refused"));
      if (r != null) {
        codes.add(String.valueOf(r.get("code")));
      }
      if (Boolean.TRUE.equals(get(get(e, "result"), "alreadyTakenIn"))) {
        already = true;
      }
    }
    List<String> missing = new ArrayList<>();
    for (SpecTakeInRefusalCode x : SpecTakeInRefusalCode.values()) {
      if (!codes.contains(x.value)) {
        missing.add(x.value);
      }
    }
    check.check(
        "takeIn.every refusal code has a case",
        missing.isEmpty(),
        "missing " + String.join(", ", missing));
    check.check("takeIn.an alreadyTakenIn case", already, "no case answers alreadyTakenIn");

    // Every written document reads back from its YAML.
    for (Object co : cases) {
      Object e = get(co, "expect");
      List<String[]> yamls = new ArrayList<>();
      Map<String, Object> docs = map(get(e, "documents"));
      if (docs != null) {
        for (Map.Entry<String, Object> en : docs.entrySet()) {
          yamls.add(new String[] {en.getKey(), String.valueOf(en.getValue())});
        }
      }
      Object prm = get(e, "prm");
      if (prm instanceof String) {
        yamls.add(new String[] {"prm", (String) prm});
      }
      for (String[] ky : yamls) {
        String name = "takeIn." + str(co, "name") + ".yaml." + ky[0];
        try {
          SomMetaTree tree = ctx.tree(ctx.rootOf(ky[1]));
          String again = SpecDocumentYaml.encode(SpecDocument.fromYaml(ky[1], tree), tree, null);
          check.check(name, again.equals(ky[1]), firstDiff(again, ky[1]));
        } catch (RuntimeException err) {
          check.check(name, false, "threw " + trace(err));
        }
      }
    }

    Path dir = corpusDir.getParent().resolve("golden").resolve("take_in");
    String log = takeInLog(cases, expects);
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_TAKE_IN")) || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "takeIn.log == golden/take_in/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_TAKE_IN=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check("takeIn.log == golden/take_in/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " take-in checks passed");
  }
}
