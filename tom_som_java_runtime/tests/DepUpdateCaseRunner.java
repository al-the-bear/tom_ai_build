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
import tom_som_runtime.SpecDepProposalKind;
import tom_som_runtime.SpecDepTodo;
import tom_som_runtime.SpecDepUpdate;
import tom_som_runtime.SpecDepUpdateOptions;
import tom_som_runtime.SpecDepUpdateRefusal;
import tom_som_runtime.SpecDepUpdateResult;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRelease;

/**
 * The dependency-update tier of the conformance corpus ({@code tom_specs_release_cycles.md}
 * §RCY-DEP-BAC, §RCY-DEP-UPD; {@code tomspecs :spec-dep-update}): {@code planDependencyUpdate}
 * and {@code applyDependencyUpdate}. The case file {@code
 * tom_som_conformance/corpus/dep_update_cases.json} (model {@code dep_update.meta.json}; documents
 * the release tier's Blueprint, {@code dep_update/dep_update.prm.tomspecs.yaml} and the
 * dependency-check tier's integration specification) is built by the Dart reference ({@code
 * tom_som_dart_runtime/test/dep_update_case_runner.dart}) and replayed here as it replays it.
 *
 * <p>A case: {@code name}; {@code documents} and {@code edits}; {@code todos}; {@code options}
 * ({@code ownerQuest}, {@code prmSource}, {@code interfaceBodies}, {@code providerReleases}, {@code
 * phaseDates}, {@code integrationAt}, {@code gate}, {@code applied}, {@code rawDepch}); {@code
 * expect} {@code {refused}} or {@code {plan, depch}}.
 *
 * <p>Every case's outcome is compared with its {@code expect}; every provider kind is filed and
 * every proposal kind proposed; the log is compared with the committed {@code
 * golden/dep_update/java.log} and byte for byte with {@code dart.log}. {@code UPDATE_DEP_UPDATE=1}
 * (or {@code UPDATE_CORPUS=1}) rewrites {@code java.log}.
 *
 * <p>Run alone with {@code java -cp build DepUpdateCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class DepUpdateCaseRunner {
  private DepUpdateCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final String IIS = "dep_check.iis.tomspecs.yaml";
  private static final String PRM = "dep_update.prm.tomspecs.yaml";
  private static final String DEPCH = "PRM/dependencyChanges/content";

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

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }

  private static Map<String, String> strings(Object v) {
    Map<String, String> out = new LinkedHashMap<>();
    if (v instanceof Map) {
      for (Map.Entry<?, ?> e : ((Map<?, ?>) v).entrySet()) {
        out.put(String.valueOf(e.getKey()), String.valueOf(e.getValue()));
      }
    }
    return out;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** The outcome of case {@code c}, as its {@code expect}. */
  @SuppressWarnings("unchecked")
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    Map<String, SpecDocument> docs =
        ctx.documents(strs(c.get("documents")), list(c.get("edits")), null);
    Object o = c.get("options");
    // A block a person edited that no longer reads: stored as written, past the checks setContent
    // makes (the Markdown reader keeps such a block).
    Object raw = get(o, "rawDepch");
    if (raw instanceof String) {
      SpecDocument prm = docs.get(PRM);
      Map<String, Object> json = prm.toJson();
      Map<String, Object> content = new LinkedHashMap<>();
      if (json.get("content") instanceof Map) {
        content.putAll((Map<String, Object>) json.get("content"));
      }
      content.put(DEPCH, raw);
      json.put("content", content);
      prm.loadJson(json);
    }
    List<Map.Entry<String, SpecDocument>> entries = new ArrayList<>();
    for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
      entries.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
    }
    SpecRelease release = SpecRelease.read(new SpecDocumentSet(ctx.model, entries));
    if (release == null) {
      throw new IllegalStateException("a set without a PRM");
    }
    Map<String, SpecDocument> at = new LinkedHashMap<>();
    Map<String, Object> integrationAt = map(get(o, "integrationAt"));
    if (integrationAt != null) {
      for (Map.Entry<String, Object> e : integrationAt.entrySet()) {
        Map<String, SpecDocument> side =
            ctx.documents(
                strs(get(e.getValue(), "documents")), list(get(e.getValue(), "edits")), null);
        at.put(e.getKey(), side.get(IIS));
      }
    }
    List<SpecDepTodo> todos = new ArrayList<>();
    for (Object t : list(c.get("todos"))) {
      todos.add(SpecDepTodo.fromJson(map(t)));
    }
    Object gate = get(o, "gate");
    SpecDepUpdateOptions options =
        new SpecDepUpdateOptions(
            todos,
            str(o, "ownerQuest"),
            str(o, "prmSource"),
            strings(get(o, "interfaceBodies")),
            strings(get(o, "providerReleases")),
            strings(get(o, "phaseDates")),
            null,
            null,
            null,
            gate instanceof String ? (String) gate : null,
            at);
    SpecDepUpdateResult result;
    try {
      Map<String, Object> applied = map(get(o, "applied"));
      result =
          applied != null
              ? SpecDepUpdate.applyDependencyUpdate(release, applied, options)
              : SpecDepUpdate.planDependencyUpdate(release, options);
    } catch (SpecDepUpdateRefusal e) {
      Map<String, Object> refused = new LinkedHashMap<>();
      refused.put("code", e.code);
      Map<String, Object> out = new LinkedHashMap<>();
      out.put("refused", refused);
      return out;
    }
    SpecDocument prm = docs.get(PRM);
    result.writeTo(prm, ctx.model);
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("plan", result.plan.toJson());
    out.put("depch", prm.content(release.dependencyChangesPath));
    return out;
  }

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t");
  }

  private static String dash(Object v) {
    return v == null ? "-" : String.valueOf(v);
  }

  /** A plan entry as the log writes it: a body by its length. */
  private static Object shortened(Object v) {
    if (v instanceof Map) {
      Map<String, Object> out = new LinkedHashMap<>();
      for (Map.Entry<?, ?> e : ((Map<?, ?>) v).entrySet()) {
        String k = String.valueOf(e.getKey());
        Object x = e.getValue();
        boolean body = k.equals("body") || k.equals("ours") || k.equals("theirs");
        Object length = x instanceof String ? "<" + ((String) x).length() + " chars>" : x;
        out.put(k, body ? length : shortened(x));
      }
      return out;
    }
    if (v instanceof List) {
      List<Object> out = new ArrayList<>();
      for (Object x : (List<?>) v) {
        out.add(shortened(x));
      }
      return out;
    }
    return v;
  }

  /** The log of every case, as {@code depUpdateLog} of the Dart runner writes it. */
  static String depUpdateLog(List<Object> cases, List<Object> expects) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM dependency update — corpus/dep_update_cases.json.");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t1");
    String[][] tags = {
      {"C", "create"}, {"U", "update"}, {"P", "place"}, {"PR", "proposals"}, {"M", "messages"},
      {"W", "prmWrites"}
    };
    for (int i = 0; i < cases.size(); i++) {
      w.accept("CASE\t" + i + "\t" + str(cases.get(i), "name"));
      Object e = expects.get(i);
      Object refused = get(e, "refused");
      if (refused != null) {
        w.accept("REFUSED\t" + str(refused, "code"));
        continue;
      }
      Object plan = get(e, "plan");
      for (String[] tag : tags) {
        for (Object x : list(get(plan, tag[1]))) {
          w.accept(tag[0] + "\t" + jsonText(shortened(x)));
        }
      }
      for (Object f : list(get(get(plan, "check"), "findings"))) {
        w.accept(
            "F\t"
                + str(f, "code")
                + "\t"
                + dash(get(f, "entry"))
                + "\t"
                + dash(get(f, "todo"))
                + "\t"
                + dash(get(f, "side")));
      }
      w.accept("D\t" + jsonText(get(plan, "derived")));
      Object depch = get(e, "depch");
      w.accept("T\t" + esc(depch == null ? "" : String.valueOf(depch)));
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
        return "first diff at line "
            + (i + 1)
            + ": got "
            + Json.write(x)
            + " want "
            + Json.write(y);
      }
    }
    return "";
  }

  /**
   * Replays {@code dep_update_cases.json} below {@code corpus}: every case to its {@code expect},
   * every provider kind filed and every proposal kind proposed, and the log against {@code
   * java.log} (rewritten with {@code UPDATE_DEP_UPDATE=1} or {@code UPDATE_CORPUS=1}) and {@code
   * dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve("dep_update_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    ReleaseCaseRunner.Ctx ctx = new ReleaseCaseRunner.Ctx(corpusDir, model);
    List<Object> cases = list(data.get("cases"));
    List<Object> expects = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = "dep_update." + str(c, "name");
      String got;
      try {
        got = jsonText(runCase(c, ctx));
      } catch (RuntimeException | IOException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        expects.add(new LinkedHashMap<String, Object>());
        continue;
      }
      String want = jsonText(c.get("expect"));
      check.check(
          name,
          got.equals(want),
          firstDiff(got.replace(",\"", ",\n\""), want.replace(",\"", ",\n\"")));
      expects.add(Json.parse(got));
    }

    Set<String> roles = new LinkedHashSet<>();
    Set<String> kinds = new LinkedHashSet<>();
    for (Object c : cases) {
      Object plan = get(get(c, "expect"), "plan");
      for (Object x : list(get(plan, "create"))) {
        roles.add(String.valueOf(get(x, "role")));
      }
      for (Object x : list(get(plan, "proposals"))) {
        kinds.add(String.valueOf(get(x, "kind")));
      }
    }
    List<String> missingRoles = new ArrayList<>();
    for (String r :
        List.of(
            "candidate",
            "group",
            "change",
            "pullRequest",
            "recheck",
            "negotiation",
            "watch",
            "request")) {
      if (!roles.contains(r)) {
        missingRoles.add(r);
      }
    }
    check.check(
        "dep_update.every provider kind is filed",
        missingRoles.isEmpty(),
        "missing " + String.join(", ", missingRoles));
    List<String> missingKinds = new ArrayList<>();
    for (SpecDepProposalKind k : SpecDepProposalKind.values()) {
      if (!kinds.contains(k.value)) {
        missingKinds.add(k.value);
      }
    }
    check.check(
        "dep_update.every proposal kind is proposed",
        missingKinds.isEmpty(),
        "missing " + String.join(", ", missingKinds));

    String log = depUpdateLog(cases, expects);
    Path dir = corpusDir.getParent().resolve("golden").resolve("dep_update");
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_DEP_UPDATE"))
        || "1".equals(System.getenv("UPDATE_CORPUS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        "dep_update.log == golden/dep_update/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_DEP_UPDATE=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        "dep_update.log == golden/dep_update/dart.log", log.equals(dart), firstDiff(log, dart));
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
    System.out.println("OK: " + passed[0] + " dep_update checks passed");
  }
}
