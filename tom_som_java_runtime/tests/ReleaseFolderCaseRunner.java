import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecEmbeddedBinding;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;
import tom_som_runtime.SpecReleaseFolder;
import tom_som_runtime.SpecReleaseFolderBase;
import tom_som_runtime.SpecReleaseFolderRefusal;
import tom_som_runtime.SpecRoot;

/**
 * The release-folder tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-FLD-CRE, §RCY-FLD-INI): {@code tom_som_conformance/corpus/release_folder_cases.json},
 * built by the Dart reference ({@code tom_som_dart_runtime/test/release_folder_case_runner.dart})
 * and replayed here as it replays it — {@code versions} cases ({@link
 * SpecReleaseFolder#compareReleaseVersions}, {@link SpecReleaseFolder#releaseVersionBump}) and
 * {@code create} cases ({@link SpecReleaseFolder#createReleaseFolder}): every outcome against its
 * {@code expect} (compact JSON, key order included), and the log against {@code
 * golden/release_folder/java.log} and byte for byte against {@code
 * golden/release_folder/dart.log}. {@code UPDATE_RELEASE_FOLDER=1} (or {@code UPDATE_CORPUS=1})
 * rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build ReleaseFolderCaseRunner ../tom_som_conformance/corpus};
 * the conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ReleaseFolderCaseRunner {
  private ReleaseFolderCaseRunner() {}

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

  private static String str(Map<String, Object> m, String key) {
    return (String) m.get(key);
  }

  private static String optStr(Map<String, Object> m, String key) {
    Object v = m.get(key);
    return v instanceof String ? (String) v : null;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** The document {@code d} ({@code {name, file, edits}}) of a case, read and edited. */
  private static SpecDocument load(ReleaseCaseRunner.Ctx ctx, Object dObj) throws IOException {
    Map<String, Object> d = map(dObj);
    SpecDocument doc = ctx.load(str(d, "file"));
    for (Object eo : list(d.get("edits"))) {
      Map<String, Object> e = map(eo);
      String p = str(e, "path");
      switch (str(e, "op")) {
        case "formField":
          doc.setFormField(p, str(e, "field"), str(e, "value"));
          break;
        case "embedded":
          SpecEmbedded.setEmbedded(doc, p, e.get("value"), ctx.model, null);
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
            for (Object x : list(e.get("value"))) {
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

  /** The outcome of case {@code c}, in the shape of its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    Map<String, Object> out = new LinkedHashMap<>();
    switch (str(c, "kind")) {
      case "versions":
        {
          List<Object> rows = new ArrayList<>();
          for (Object po : list(c.get("pairs"))) {
            List<Object> p = list(po);
            String base = (String) p.get(0);
            String version = (String) p.get(1);
            int order = SpecReleaseFolder.compareReleaseVersions(version, base);
            List<Object> row = new ArrayList<>();
            row.add(base);
            row.add(version);
            row.add(order < 0 ? "below" : order == 0 ? "equal" : "above");
            row.add(SpecReleaseFolder.releaseVersionBump(base, version));
            rows.add(row);
          }
          out.put("rows", rows);
          return out;
        }
      case "create":
        {
          Map<String, Object> request = map(c.get("request"));
          Object bo = c.get("base");
          SpecReleaseFolderBase base = null;
          if (bo instanceof Map) {
            Map<String, Object> b = map(bo);
            Map<String, SpecDocument> docs = new LinkedHashMap<>();
            for (Object d : list(b.get("documents"))) {
              docs.put(str(map(d), "name"), load(ctx, d));
            }
            base =
                new SpecReleaseFolderBase(
                    docs, str(map(b.get("prm")), "name"), load(ctx, b.get("prm")));
          }
          List<SpecRelease> releases = new ArrayList<>();
          for (Object r : list(c.get("releases"))) {
            SpecRelease release =
                SpecRelease.read(
                    new SpecDocumentSet(
                        ctx.model,
                        List.of(
                            new AbstractMap.SimpleImmutableEntry<>(
                                str(map(r), "name"), load(ctx, r)))));
            if (release == null) {
              throw new IllegalStateException("a release without a PRM");
            }
            releases.add(release);
          }
          try {
            SpecReleaseFolder folder =
                SpecReleaseFolder.createReleaseFolder(
                    ctx.model,
                    str(request, "product"),
                    str(request, "version"),
                    str(request, "kind"),
                    optStr(request, "line"),
                    base,
                    releases,
                    optStr(request, "prmName"),
                    null,
                    optStr(request, "date"),
                    optStr(request, "author"));
            Map<String, Object> documents = new LinkedHashMap<>();
            for (Map.Entry<String, SpecDocument> e : folder.documents.entrySet()) {
              documents.put(e.getKey(), yaml(ctx, e.getValue()));
            }
            out.put("refused", null);
            out.put("folder", folder.toJson());
            out.put("documents", documents);
            out.put("prm", yaml(ctx, folder.prm));
          } catch (SpecReleaseFolderRefusal e) {
            out.put("refused", e.toJson());
            out.put("folder", null);
            out.put("documents", null);
            out.put("prm", null);
          }
          return out;
        }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  // --- the log ------------------------------------------------------------------

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String ids(Object v) {
    List<Object> l = list(v);
    if (l.isEmpty()) {
      return "-";
    }
    List<String> s = new ArrayList<>();
    for (Object x : l) {
      s.add(String.valueOf(x));
    }
    return String.join(",", s);
  }

  /** The log of every case, as {@code releaseFolderLog} of the Dart runner writes it. */
  static String releaseFolderLog(List<Object> cases, List<Map<String, Object>> outcomes) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM release folders — corpus/release_folder_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Map<String, Object> c = map(cases.get(i));
      Map<String, Object> e = outcomes.get(i);
      String kind = str(c, "kind");
      w.accept("CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      switch (kind) {
        case "versions":
          {
            List<Object> rows = list(e.get("rows"));
            for (Object ro : rows) {
              List<Object> r = list(ro);
              w.accept("VERSION\t" + r.get(0) + "\t" + r.get(1) + "\t" + r.get(2) + "\t" + opt(r.get(3)));
            }
            w.accept("COUNT\t" + rows.size());
            break;
          }
        case "create":
          {
            Object ro = e.get("refused");
            if (ro != null) {
              Map<String, Object> r = map(ro);
              w.accept("REFUSED\t" + r.get("code") + "\t" + opt(r.get("concerns")) + "\t" + opt(r.get("message")));
              if (r.get("set") != null) {
                w.accept("SET\t" + jsonText(r.get("set")));
              }
              break;
            }
            w.accept("REFUSED\t-");
            Map<String, Object> f = map(e.get("folder"));
            for (Map.Entry<String, Object> x : map(f.get("release")).entrySet()) {
              w.accept("RELEASE\t" + x.getKey() + "\t" + opt(x.getValue()));
            }
            for (String k : List.of("carried", "left")) {
              for (Map.Entry<String, Object> x : map(f.get(k)).entrySet()) {
                w.accept(k.toUpperCase() + "\t" + x.getKey() + "\t" + ids(x.getValue()));
              }
            }
            for (Map.Entry<String, Object> x : map(f.get("stripped")).entrySet()) {
              w.accept("STRIPPED\t" + x.getKey() + "\t" + ids(x.getValue()));
            }
            Map<String, Object> docs = map(e.get("documents"));
            for (Map.Entry<String, Object> x : docs.entrySet()) {
              w.accept("DOCUMENT\t" + x.getKey() + "\t" + esc((String) x.getValue()));
            }
            w.accept("COUNT\t" + docs.size());
            w.accept("PRM\t" + f.get("prm") + "\t" + esc((String) e.get("prm")));
            break;
          }
        default:
          break;
      }
    }
    return b.toString();
  }

  // --- the tier -----------------------------------------------------------------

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
   * Replays {@code release_folder_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the log against {@code golden/release_folder/java.log} (rewritten with {@code
   * UPDATE_RELEASE_FOLDER=1} or {@code UPDATE_CORPUS=1}) and against {@code
   * golden/release_folder/dart.log}. {@code check} records each verdict.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> file =
        map(Json.parse(read(corpusDir.resolve("release_folder_cases.json"))));
    ReleaseCaseRunner.Ctx ctx =
        new ReleaseCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(file, "model")))))));
    List<Object> cases = list(file.get("cases"));
    List<Map<String, Object>> outcomes = new ArrayList<>();
    for (Object cObj : cases) {
      Map<String, Object> c = map(cObj);
      String name = "releaseFolder." + str(c, "name");
      Map<String, Object> outcome;
      try {
        outcome = runCase(c, ctx);
      } catch (RuntimeException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        outcome = new LinkedHashMap<>();
      }
      outcomes.add(outcome);
      if (!outcome.isEmpty()) {
        String got = jsonText(outcome);
        String want = jsonText(c.get("expect"));
        check.check(name, got.equals(want), "got " + got + " want " + want);
      }
    }
    String log = releaseFolderLog(cases, outcomes);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("release_folder");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_RELEASE_FOLDER"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "releaseFolder.log == golden/release_folder/java.log",
        log.equals(own),
        own == null
            ? "java.log is missing (UPDATE_RELEASE_FOLDER=1 writes it)"
            : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check(
        "releaseFolder.log == golden/release_folder/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " release folder checks passed");
  }
}
