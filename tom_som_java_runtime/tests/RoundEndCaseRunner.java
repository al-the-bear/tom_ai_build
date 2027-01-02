import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import tom_som_runtime.DocSpecsSchema;
import tom_som_runtime.DocSpecsValidator;
import tom_som_runtime.DocSpecsViolation;
import tom_som_runtime.Json;
import tom_som_runtime.SpecCompareView;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEmbeddedChange;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRoot;
import tom_som_runtime.SpecRoundEnd;
import tom_som_runtime.SpecRoundEndRefusal;
import tom_som_runtime.SpecRoundEndRefusalCode;
import tom_som_runtime.SpecSchemaResolver;
import tom_som_runtime.SpecVersionChangeKind;
import tom_som_runtime.SpecVersionCompare;
import tom_som_runtime.SpecVersionValueKind;

/**
 * The round-end tier of the conformance corpus ({@code tom_specs_release_cycles.md} §RCY-MRK-RND;
 * the change report format): {@code compareSpecVersions}, the views it reads values through,
 * {@code diffEmbeddedValues}, and {@code roundEnd} — the changes with their change items and
 * attribution, the changed sections as they stood and stand, the change report, the documents with
 * their release change marks removed, and the refusals. The case file {@code
 * tom_som_conformance/corpus/round_end_cases.json} is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/round_end_case_runner.dart}) and replayed here as it replays it.
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included);
 * every refusal code, change kind and value kind must have a case; every report must pass the
 * change-report version it declares with the clitool's schemas (when {@code tom_specs_clitool} lies
 * beside the corpus); and the log is compared with the committed {@code golden/round_end/java.log}
 * and byte for byte with {@code dart.log}. {@code UPDATE_ROUND_END=1} (or {@code UPDATE_CORPUS=1})
 * rewrites {@code java.log} from the outcomes.
 *
 * <p>Run alone with {@code java -cp build RoundEndCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class RoundEndCaseRunner {
  private RoundEndCaseRunner() {}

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

  private static String yaml(ChangeMarkCaseRunner.Ctx ctx, SpecDocument doc) {
    for (SpecRoot r : ctx.model.roots) {
      if (doc.hasValuesUnder(r.sectionId != null ? r.sectionId : r.type)) {
        return SpecDocumentYaml.encode(doc, ctx.tree(r.type), null);
      }
    }
    throw new IllegalStateException("no root of the model");
  }

  private static List<Object> embeddedJson(List<SpecEmbeddedChange> changes) {
    List<Object> out = new ArrayList<>();
    for (SpecEmbeddedChange e : changes) {
      out.add(e.toJson());
    }
    return out;
  }

  private static Map<String, SpecDocument> docs(ChangeMarkCaseRunner.Ctx ctx, Object l) {
    Map<String, SpecDocument> out = new LinkedHashMap<>();
    for (Object d : list(l)) {
      out.put(str(d, "name"), CaseDocuments.loadCaseDocument(ctx, d));
    }
    return out;
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ChangeMarkCaseRunner.Ctx ctx) {
    switch (str(c, "kind")) {
      case "views":
        {
          List<Object> rows = new ArrayList<>();
          for (Object t : list(c.get("texts"))) {
            String s = (String) t;
            rows.add(
                List.of(
                    s,
                    SpecVersionCompare.specCompareViewText(s, SpecCompareView.RELEASE),
                    SpecVersionCompare.specRoundOriginalText(s)));
          }
          return o("rows", rows);
        }
      case "embeddedDiff":
        return o(
            "changes",
            embeddedJson(
                SpecVersionCompare.diffEmbeddedValues(
                    c.get("from"), c.get("to"), optStr(c, "itemKey"))));
      case "compare":
        return o(
            "comparison",
            SpecVersionCompare.compareSpecVersions(
                    CaseDocuments.loadCaseDocument(ctx, c.get("from")),
                    CaseDocuments.loadCaseDocument(ctx, c.get("to")),
                    Boolean.TRUE.equals(c.get("model")) ? ctx.model : null,
                    SpecCompareView.byValue(str(c, "view")),
                    ctx.schemas)
                .toJson());
      case "roundEnd":
        try {
          SpecRoundEnd result =
              SpecRoundEnd.roundEnd(
                  ctx.model,
                  CaseDocuments.loadCaseDocument(ctx, c.get("prm")),
                  docs(ctx, c.get("from")),
                  docs(ctx, c.get("to")),
                  str(c, "round"),
                  optStr(c, "step"),
                  str(c, "fromCommit"),
                  str(c, "toCommit"),
                  Boolean.TRUE.equals(c.get("reportOnly")),
                  ctx.schemas);
          Map<String, Object> documents = new LinkedHashMap<>();
          for (Map.Entry<String, SpecDocument> e : result.cleaned.entrySet()) {
            documents.put(e.getKey(), yaml(ctx, e.getValue()));
          }
          return o(
              "refused", null,
              "result", result.toJson(),
              "report", result.report,
              "documents", documents);
        } catch (SpecRoundEndRefusal e) {
          return o("refused", e.toJson(), "result", null, "report", null, "documents", null);
        }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  // --- the log ---------------------------------------------------------------------------------

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String opt(Object v) {
    return v == null ? "-" : esc(String.valueOf(v));
  }

  private static String json(Object v) {
    return esc(jsonText(v));
  }

  private static String joined(Object v) {
    List<Object> l = list(v);
    if (v == null || l.isEmpty()) {
      return "-";
    }
    List<String> parts = new ArrayList<>();
    for (Object x : l) {
      parts.add(String.valueOf(x));
    }
    return esc(String.join(",", parts));
  }

  private static void embedded(StringBuilder b, Object l) {
    if (l == null) {
      return;
    }
    for (Object e : list(l)) {
      line(
          b,
          "EMBEDDED\t"
              + str(e, "kind")
              + "\t"
              + opt(get(e, "key"))
              + "\t"
              + opt(get(e, "address"))
              + "\t"
              + esc(str(e, "pointer"))
              + "\t"
              + json(get(e, "old"))
              + "\t"
              + json(get(e, "new"))
              + (Boolean.TRUE.equals(get(e, "planning")) ? "\tplanning" : ""));
    }
  }

  private static void line(StringBuilder b, String s) {
    b.append(s).append('\n');
  }

  /** The log of every case, as {@code roundEndLog} of the Dart runner writes it. */
  static String roundEndLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    line(b, "# TomSpecs SOM round end — corpus/round_end_cases.json.");
    line(b, "# Dart and TypeScript must emit byte-identical output.");
    line(b, "FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Object c = cases.get(i);
      Object e = expects.get(i);
      String kind = str(c, "kind");
      line(b, "CASE\t" + i + "\t" + kind + "\t" + str(c, "name"));
      switch (kind) {
        case "views":
          {
            List<Object> rows = list(get(e, "rows"));
            for (Object r : rows) {
              List<Object> row = list(r);
              line(
                  b,
                  "VIEW\t"
                      + esc((String) row.get(0))
                      + "\t"
                      + esc((String) row.get(1))
                      + "\t"
                      + esc((String) row.get(2)));
            }
            line(b, "COUNT\t" + rows.size());
            break;
          }
        case "embeddedDiff":
          {
            List<Object> l = list(get(e, "changes"));
            embedded(b, l);
            line(b, "COUNT\t" + l.size());
            break;
          }
        case "compare":
          {
            Object cmp = get(e, "comparison");
            List<Object> changes = list(get(cmp, "changes"));
            for (Object ch : changes) {
              line(
                  b,
                  "CHANGE\t"
                      + str(ch, "kind")
                      + "\t"
                      + str(ch, "what")
                      + "\t"
                      + esc(str(ch, "path"))
                      + "\t"
                      + opt(get(ch, "fromPath"))
                      + "\t"
                      + opt(get(ch, "field"))
                      + "\t"
                      + esc(str(ch, "section"))
                      + "\t"
                      + opt(get(ch, "sectionId"))
                      + "\t"
                      + opt(get(ch, "old"))
                      + "\t"
                      + opt(get(ch, "new")));
              embedded(b, get(ch, "embedded"));
            }
            for (Map.Entry<String, Object> r : map(get(cmp, "renamed")).entrySet()) {
              line(b, "RENAMED\t" + r.getKey() + "\t" + r.getValue());
            }
            line(b, "COUNT\t" + changes.size());
            break;
          }
        case "roundEnd":
          {
            Object r = get(e, "refused");
            if (r != null) {
              line(
                  b,
                  "REFUSED\t"
                      + str(r, "code")
                      + "\t"
                      + opt(get(r, "concerns"))
                      + "\t"
                      + opt(get(r, "message")));
              Object set = get(r, "set");
              if (set != null) {
                line(b, "SET\t" + jsonText(set));
              }
              break;
            }
            line(b, "REFUSED\t-");
            Object res = get(e, "result");
            for (Map.Entry<String, Object> x : map(get(res, "release")).entrySet()) {
              line(b, "RELEASE\t" + x.getKey() + "\t" + opt(x.getValue()));
            }
            line(
                b,
                "ROUND\t"
                    + str(res, "round")
                    + "\t"
                    + opt(get(res, "step"))
                    + "\t"
                    + str(res, "fromCommit")
                    + "\t"
                    + str(res, "toCommit"));
            line(b, "DOCUMENTS\t" + joined(get(res, "documents")));
            List<Object> changes = list(get(res, "changes"));
            for (Object ch : changes) {
              line(
                  b,
                  "ROUNDCHANGE\t"
                      + str(ch, "document")
                      + "\t"
                      + str(ch, "kind")
                      + "\t"
                      + str(ch, "what")
                      + "\t"
                      + esc(str(ch, "path"))
                      + "\t"
                      + opt(get(ch, "fromPath"))
                      + "\t"
                      + opt(get(ch, "field"))
                      + "\t"
                      + esc(str(ch, "section"))
                      + "\t"
                      + esc(str(ch, "chain"))
                      + "\t"
                      + opt(get(ch, "sectionId"))
                      + "\t"
                      + joined(get(ch, "changeItems"))
                      + "\t"
                      + get(ch, "unattributed")
                      + "\t"
                      + opt(get(ch, "old"))
                      + "\t"
                      + opt(get(ch, "new")));
              embedded(b, get(ch, "embedded"));
            }
            for (Object s : list(get(res, "sections"))) {
              String n = String.valueOf(get(s, "number"));
              line(
                  b,
                  "SECTION\t"
                      + n
                      + "\t"
                      + str(s, "document")
                      + "\t"
                      + esc(str(s, "path"))
                      + "\t"
                      + esc(str(s, "chain"))
                      + "\t"
                      + joined(get(s, "changes")));
              Object start = get(s, "start");
              if (start != null) {
                line(b, "START\t" + n + "\t" + esc((String) start));
              }
              Object now = get(s, "now");
              if (now != null) {
                line(b, "NOW\t" + n + "\t" + esc((String) now));
              }
            }
            for (Object pw : list(get(res, "planningWrites"))) {
              line(
                  b,
                  "PLANNING\t"
                      + str(pw, "document")
                      + "\t"
                      + esc(str(pw, "path"))
                      + "\t"
                      + opt(get(pw, "address"))
                      + "\t"
                      + esc(str(pw, "pointer"))
                      + "\t"
                      + str(pw, "kind")
                      + "\t"
                      + json(get(pw, "old"))
                      + "\t"
                      + json(get(pw, "new")));
            }
            for (Map.Entry<String, Object> x : map(get(res, "removed")).entrySet()) {
              for (Object m : list(x.getValue())) {
                line(
                    b,
                    "REMOVED\t"
                        + x.getKey()
                        + "\t"
                        + esc(str(m, "path"))
                        + "\t"
                        + opt(get(m, "field")));
              }
            }
            for (Map.Entry<String, Object> x : map(get(e, "documents")).entrySet()) {
              line(b, "DOCUMENT\t" + x.getKey() + "\t" + esc((String) x.getValue()));
            }
            line(b, "REPORT\t" + esc(str(e, "report")));
            line(b, "COUNT\t" + changes.size());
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

  private static Set<String> values(Object[] enumValues) {
    Set<String> out = new LinkedHashSet<>();
    for (Object v : enumValues) {
      if (v instanceof SpecRoundEndRefusalCode) {
        out.add(((SpecRoundEndRefusalCode) v).value);
      } else if (v instanceof SpecVersionChangeKind) {
        out.add(((SpecVersionChangeKind) v).value);
      } else if (v instanceof SpecVersionValueKind) {
        out.add(((SpecVersionValueKind) v).value);
      }
    }
    return out;
  }

  /**
   * Replays {@code round_end_cases.json} below {@code corpus}: each case against its {@code
   * expect}, the coverage of the refusal codes, change kinds and value kinds, each report against
   * the change-report version it declares, and the log against {@code golden/round_end/java.log}
   * (rewritten with {@code UPDATE_ROUND_END=1} or {@code UPDATE_CORPUS=1}) and {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("round_end_cases.json"))));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "roundEnd." + str(c, "name");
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

    Set<String> codes = new LinkedHashSet<>();
    Set<String> kinds = new LinkedHashSet<>();
    Set<String> whats = new LinkedHashSet<>();
    for (Object c : cases) {
      Object e = get(c, "expect");
      Object r = get(e, "refused");
      if (r instanceof Map) {
        codes.add(str(r, "code"));
      }
      for (Object ch : list(get(get(e, "comparison"), "changes"))) {
        kinds.add(str(ch, "kind"));
        whats.add(str(ch, "what"));
      }
    }
    check.check(
        "roundEnd.coverage.refusalCodes",
        codes.equals(values(SpecRoundEndRefusalCode.values())),
        String.join(",", codes));
    check.check(
        "roundEnd.coverage.changeKinds",
        kinds.equals(values(SpecVersionChangeKind.values())),
        String.join(",", kinds));
    check.check(
        "roundEnd.coverage.valueKinds",
        whats.equals(values(SpecVersionValueKind.values())),
        String.join(",", whats));

    // Every report passes the change-report version it declares with the clitool's schemas.
    Path clitool = corpusDir.getParent().getParent().resolve("tom_specs_clitool").resolve("schemas");
    if (Files.isDirectory(clitool)) {
      Map<String, DocSpecsValidator> validators = new HashMap<>();
      Pattern declared = Pattern.compile("^<!-- docspec: change-report/([0-9.]+) -->");
      for (int i = 0; i < cases.size(); i++) {
        Object report = get(expects.get(i), "report");
        if (!(report instanceof String)) {
          continue;
        }
        String name = "roundEnd." + str(cases.get(i), "name") + ".report";
        Matcher m = declared.matcher((String) report);
        String version = m.find() ? m.group(1) : "?";
        boolean planning = map(get(expects.get(i), "result")).containsKey("planningWrites");
        check.check(
            name + ".version", version.equals(planning ? "1.2" : "1.0"), "declares " + version);
        if (!version.equals("1.0") && !version.equals("1.2")) {
          continue;
        }
        DocSpecsValidator v = validators.get(version);
        if (v == null) {
          v = validator(clitool, version);
          validators.put(version, v);
        }
        List<String> messages = new ArrayList<>();
        for (DocSpecsViolation x : v.validateMarkdown((String) report)) {
          messages.add(x.message);
        }
        check.check(name, messages.isEmpty(), String.join("; ", messages));
      }
    }

    String log = roundEndLog(cases, expects);
    Path goldenDir = corpusDir.getParent().resolve("golden").resolve("round_end");
    Path ownPath = goldenDir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_ROUND_END")) || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(goldenDir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "roundEnd.log == golden/round_end/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_ROUND_END=1 writes it)" : firstDiff(log, own));
    String dart = read(goldenDir.resolve("dart.log"));
    check.check("roundEnd.log == golden/round_end/dart.log", log.equals(dart), firstDiff(log, dart));
  }

  /** The DocSpecs validator of {@code change-report/<version>} with the clitool's schemas. */
  static DocSpecsValidator validator(Path clitoolSchemas, String version) throws IOException {
    return new DocSpecsValidator(
        DocSpecsSchema.fromYamlText(
            read(
                clitoolSchemas
                    .resolve("change-report")
                    .resolve(version)
                    .resolve("change-report." + version + ".docspecs-schema.yaml"))),
        new SpecSchemaResolver(List.of(clitoolSchemas.toString()), null, null));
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
    System.out.println("OK: " + passed[0] + " round-end checks passed");
  }
}
