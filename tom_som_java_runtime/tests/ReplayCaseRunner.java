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
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecEmbeddedBinding;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecOweReplayResult;
import tom_som_runtime.SpecOwedReplayState;
import tom_som_runtime.SpecRelease;
import tom_som_runtime.SpecReleaseFolderBase;
import tom_som_runtime.SpecReleaseFolderRefusal;
import tom_som_runtime.SpecReplay;
import tom_som_runtime.SpecReplayRefusal;
import tom_som_runtime.SpecReplayRefusalCode;
import tom_som_runtime.SpecReplayResult;
import tom_som_runtime.SpecRoot;

/**
 * The replay tier of the conformance corpus ({@code tom_specs_release_cycles.md} §RCY-PAR-REP):
 * {@code tom_som_conformance/corpus/replay_cases.json}, built by the Dart reference ({@code
 * tom_som_dart_runtime/test/replay_case_runner.dart}) and replayed here as it replays it — {@link
 * SpecReplay#replay}, {@link SpecReplay#oweReplay} and {@link SpecReplay#owedReplayStates}: every
 * outcome against its {@code expect} (compact JSON, key order included), every refusal code,
 * {@code alreadyOwed} and both settlement states covered, and the log against {@code
 * golden/replay/java.log} and byte for byte against {@code golden/replay/dart.log}. {@code
 * UPDATE_REPLAY=1} (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ReplayCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ReplayCaseRunner {
  private ReplayCaseRunner() {}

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
    return m instanceof Map ? ((Map<?, ?>) m).get(key) : null;
  }

  private static String str(Object m, String key) {
    return (String) get(m, key);
  }

  private static String optStr(Object m, String key) {
    Object v = get(m, key);
    return v instanceof String ? (String) v : null;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** The document {@code d} ({@code {name, file, edits}}) of a case; a null file is empty. */
  private static SpecDocument load(ReleaseCaseRunner.Ctx ctx, Object d) throws IOException {
    String file = optStr(d, "file");
    SpecDocument doc = file == null ? new SpecDocument() : ctx.load(file);
    for (Object e : list(get(d, "edits"))) {
      String p = str(e, "path");
      switch (str(e, "op")) {
        case "formField":
          doc.setFormField(p, str(e, "field"), str(e, "value"));
          break;
        case "embedded":
          SpecEmbedded.setEmbedded(doc, p, get(e, "value"), ctx.model, null);
          break;
        case "raw":
          {
            SpecEmbeddedBinding binding = doc.embeddedBinding();
            doc.setEmbeddedBinding(null);
            doc.setContent(p, str(e, "value"));
            doc.setEmbeddedBinding(binding);
            break;
          }
        case "changes":
          {
            List<String> ids = new ArrayList<>();
            for (Object x : list(get(e, "value"))) {
              ids.add(String.valueOf(x));
            }
            doc.setChanges(p, ids);
            break;
          }
        case "clear":
          doc.removeValuesUnder(p);
          break;
        case "addItem":
          doc.addListItem(p, str(e, "sectionId"));
          break;
        default:
          throw new IllegalStateException("unknown edit " + str(e, "op"));
      }
    }
    return doc;
  }

  private static String yaml(ReleaseCaseRunner.Ctx ctx, SpecDocument doc) {
    for (SpecRoot r : ctx.model.roots) {
      if (doc.hasValuesUnder(r.sectionId)) {
        return SpecDocumentYaml.encode(doc, ctx.tree(r.type), null);
      }
    }
    throw new IllegalStateException("a document without a root");
  }

  private static SpecRelease readRelease(ReleaseCaseRunner.Ctx ctx, Object d) throws IOException {
    SpecRelease r =
        SpecRelease.read(
            new SpecDocumentSet(
                ctx.model,
                List.of(new AbstractMap.SimpleImmutableEntry<>(str(d, "name"), load(ctx, d)))));
    if (r == null) {
      throw new IllegalStateException("a release without a PRM");
    }
    return r;
  }

  private static Map<String, Object> refused(Map<String, Object> r, String source) {
    Map<String, Object> ref = new LinkedHashMap<>();
    ref.put("source", source);
    ref.put("code", r.get("code"));
    ref.put("concerns", r.get("concerns"));
    ref.put("message", r.get("message"));
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("refused", ref);
    out.put("result", null);
    out.put("prm", null);
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    Map<String, Object> out = new LinkedHashMap<>();
    switch (str(c, "kind")) {
      case "replay":
        {
          Object request = c.get("request");
          Object o = c.get("onto");
          Object select = get(request, "select");
          try {
            Map<String, SpecDocument> docs = new LinkedHashMap<>();
            for (Object d : list(get(o, "documents"))) {
              docs.put(str(d, "name"), load(ctx, d));
            }
            List<String> sel = null;
            if (select instanceof List) {
              sel = new ArrayList<>();
              for (Object x : list(select)) {
                sel.add(String.valueOf(x));
              }
            }
            List<SpecRelease> releases = new ArrayList<>();
            for (Object d : list(c.get("releases"))) {
              releases.add(readRelease(ctx, d));
            }
            SpecReplayResult r =
                SpecReplay.replay(
                    ctx.model,
                    load(ctx, c.get("items")),
                    new SpecReleaseFolderBase(
                        docs, str(get(o, "prm"), "name"), load(ctx, get(o, "prm"))),
                    str(request, "version"),
                    optStr(request, "line"),
                    sel,
                    releases,
                    null,
                    null,
                    null,
                    null);
            out.put("refused", null);
            out.put("result", r.toJson());
            out.put("prm", yaml(ctx, r.folder.prm));
            return out;
          } catch (SpecReplayRefusal e) {
            return refused(e.toJson(), "replay");
          } catch (SpecReleaseFolderRefusal e) {
            return refused(e.toJson(), "folder");
          }
        }
      case "owe":
        try {
          SpecOweReplayResult r =
              SpecReplay.oweReplay(
                  ctx.model, load(ctx, c.get("release")), load(ctx, c.get("items")), optStr(c, "date"));
          out.put("refused", null);
          out.put("result", r.toJson());
          out.put("prm", yaml(ctx, r.prm));
          return out;
        } catch (SpecReplayRefusal e) {
          return refused(e.toJson(), "replay");
        }
      case "states":
        {
          List<SpecRelease> product = new ArrayList<>();
          for (Object d : list(c.get("product"))) {
            product.add(readRelease(ctx, d));
          }
          List<Object> states = new ArrayList<>();
          for (SpecOwedReplayState s :
              SpecReplay.owedReplayStates(readRelease(ctx, c.get("release")), product)) {
            states.add(s.toJson());
          }
          out.put("states", states);
          return out;
        }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  /** The log of every case, as {@code replayLog} of the Dart runner writes it. */
  static String replayLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM replays — corpus/replay_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object c = cases.get(i);
      Object e = expects.get(i);
      String kind = str(c, "kind");
      w.accept("CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      if (kind.equals("states")) {
        for (Object s : list(get(e, "states"))) {
          List<Object> by = list(get(s, "settledBy"));
          List<String> bs = new ArrayList<>();
          for (Object x : by) {
            bs.add(String.valueOf(x));
          }
          w.accept(
              "STATE\t" + opt(get(get(s, "owed"), "version")) + "\t" + get(s, "settled") + "\t"
                  + (by.isEmpty() ? "-" : esc(String.join(",", bs))));
        }
        continue;
      }
      Object r = get(e, "refused");
      if (r instanceof Map) {
        w.accept(
            "REFUSED\t" + get(r, "source") + "\t" + get(r, "code") + "\t" + opt(get(r, "concerns"))
                + "\t" + opt(get(r, "message")));
        continue;
      }
      w.accept("RESULT\t" + esc(jsonText(get(e, "result"))));
      w.accept("PRM\t" + esc(String.valueOf(get(e, "prm"))));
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
   * Replays {@code replay_cases.json} below {@code corpus}: each case against its {@code expect},
   * the refusal codes, {@code alreadyOwed} and both settlement states covered, and the log against
   * {@code golden/replay/java.log} and {@code dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("replay_cases.json"))));
    ReleaseCaseRunner.Ctx ctx =
        new ReleaseCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "replay." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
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
    boolean alreadyOwed = false;
    Set<String> settled = new LinkedHashSet<>();
    for (Object c : cases) {
      Object e = get(c, "expect");
      Object r = get(e, "refused");
      if (r instanceof Map && "replay".equals(get(r, "source"))) {
        codes.add(String.valueOf(get(r, "code")));
      }
      if (Boolean.TRUE.equals(get(get(e, "result"), "alreadyOwed"))) {
        alreadyOwed = true;
      }
      if ("states".equals(str(c, "kind"))) {
        for (Object s : list(get(e, "states"))) {
          settled.add(String.valueOf(get(s, "settled")));
        }
      }
    }
    List<String> missing = new ArrayList<>();
    for (SpecReplayRefusalCode x : SpecReplayRefusalCode.values()) {
      if (!codes.contains(x.value)) {
        missing.add(x.value);
      }
    }
    check.check(
        "replay.every refusal code has a case",
        missing.isEmpty(),
        "missing " + String.join(", ", missing));
    check.check("replay.an alreadyOwed case", alreadyOwed, "no case answers alreadyOwed");
    check.check(
        "replay.a settled and an open owed replay",
        settled.contains("true") && settled.contains("false") && settled.size() == 2,
        "settled values " + String.join(", ", settled));

    String log = replayLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("replay");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_REPLAY")) || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "replay.log == golden/replay/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_REPLAY=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("replay.log == golden/replay/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " replay checks passed");
  }
}
