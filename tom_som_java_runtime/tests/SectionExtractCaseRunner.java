import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecExtractFragment;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecSectionExtract;
import tom_som_runtime.SpecSyncCheck;

/**
 * The section-extract tier of the conformance corpus (SOM §12.9; {@code
 * tom_specs_model_rules.md} §9.7.1; tom_specs rcyfin2): {@code
 * tom_som_conformance/corpus/section_extract_cases.json}, built by the Dart reference ({@code
 * tom_som_dart_runtime/test/section_extract_case_runner.dart}) and replayed here as it replays
 * it: the documents loaded as a set, {@link SpecSyncCheck#sectionExtract} of the section at
 * {@code path} of {@code document} (with the set when {@code set} is true), each outcome
 * against its {@code expect}.
 *
 * <p>Run alone with {@code java -cp build SectionExtractCaseRunner ../tom_som_conformance/corpus}.
 */
public final class SectionExtractCaseRunner {
  private SectionExtractCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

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

  /** The outcome of case {@code c}, as its {@code expect}. */
  static Map<String, Object> runCase(Map<String, Object> c, ReleaseCaseRunner.Ctx ctx)
      throws IOException {
    SpecDocumentSet set = ctx.set(strs(c.get("documents")), List.of(), null);
    String file = str(c, "document");
    String name = file.substring(file.lastIndexOf('/') + 1);
    SpecDocument doc = set.get(name);
    SpecSectionExtract x =
        SpecSyncCheck.sectionExtract(
            ctx.model, doc, str(c, "path"), Boolean.TRUE.equals(c.get("set")) ? set : null);
    List<Object> fragments = new ArrayList<>();
    Map<String, Object> fragmentMarkdown = new LinkedHashMap<>();
    for (SpecExtractFragment f : x.fragments) {
      Map<String, Object> fj = new LinkedHashMap<>();
      fj.put("name", f.name);
      fj.put("rootType", f.rootType);
      fj.put("referenced", new ArrayList<Object>(f.referenced));
      fragments.add(fj);
      fragmentMarkdown.put(f.name, f.document.toMarkdown(ctx.model, f.rootType));
    }
    Map<String, Object> markdown = new LinkedHashMap<>();
    markdown.put("document", x.document.toMarkdown(ctx.model, set.rootOf(name)));
    markdown.put("fragments", fragmentMarkdown);
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("referenced", new ArrayList<Object>(x.referenced));
    out.put("external", new ArrayList<Object>(x.external));
    out.put("fragments", fragments);
    out.put("markdown", markdown);
    return out;
  }

  /** Replays {@code section_extract_cases.json} below {@code corpus}; {@code check} records each verdict. */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    Map<String, Object> data =
        map(Json.parse(read(corpusDir.resolve("section_extract_cases.json"))));
    SpecModel model =
        SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model"))))));
    ReleaseCaseRunner.Ctx ctx = new ReleaseCaseRunner.Ctx(corpusDir, model);
    boolean anyFragment = false;
    for (Object co : list(data.get("cases"))) {
      Map<String, Object> c = map(co);
      String name = "section_extract." + str(c, "name");
      String got;
      try {
        got = SpecJsonSchemaChecker.jsonText(runCase(c, ctx));
      } catch (RuntimeException | IOException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        continue;
      }
      String want = SpecJsonSchemaChecker.jsonText(c.get("expect"));
      check.check(name, got.equals(want), "got " + got + " want " + want);
      if (!list(get(c.get("expect"), "fragments")).isEmpty()) {
        anyFragment = true;
      }
    }
    check.check(
        "section_extract.a case takes an entry from another document", anyFragment, "no case has a fragment");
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
    System.out.println("OK: " + passed[0] + " section_extract checks passed");
  }
}
