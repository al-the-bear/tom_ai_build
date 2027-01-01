import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import tom_som_runtime.Json;
import tom_som_runtime.SomMetaBridge;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecEditor;
import tom_som_runtime.SpecEmbedded;
import tom_som_runtime.SpecEmbeddedException;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecResolvedSchema;
import tom_som_runtime.SpecEmbeddedBlock;
import tom_som_runtime.SpecEmbeddedCheck;
import tom_som_runtime.SpecEmbeddedContent;
import tom_som_runtime.SpecEmbeddedFinding;
import tom_som_runtime.SpecEmbeddedParse;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecSchemaResolver;

/**
 * Dependency-free unit tests of the embedded YAML reading and checking
 * ({@link SpecEmbeddedParse}, {@link SpecEmbeddedBlock}, {@link
 * SpecEmbeddedCheck}, {@link SpecJsonSchemaChecker#specJsonPath}) beyond what
 * the shared {@code embedded_cases.json} replays: the YAML forms a hand-written
 * value may take, and the SOM side beyond the corpus: the bundled schema
 * copies as the resolver's default, the binding a document read from YAML
 * comes with, the editor's write of an embedded member. A plain {@code main()} that exits 0 on success and 1 on
 * failure — the same shape as the other tests here.
 */
public final class SpecEmbeddedTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static void check(String name, boolean condition, String detail) {
    if (condition) {
      passed++;
    } else {
      failed.add(name + (detail.isEmpty() ? "" : ": " + detail));
    }
  }

  private static void eq(String name, Object got, Object want) {
    check(name, want == null ? got == null : want.equals(got), got + " != " + want);
  }

  private static String value(String text) {
    SpecEmbeddedParse p = SpecEmbeddedParse.parse(text);
    return p.ok() ? Json.write(p.value) : "error at " + p.errors.get(0).line;
  }

  @SuppressWarnings("unchecked")
  private static Map<String, Object> caseNamed(List<Object> cases, String name) {
    for (Object c : cases) {
      if (name.equals(((Map<String, Object>) c).get("name"))) {
        return (Map<String, Object>) c;
      }
    }
    throw new IllegalStateException("no case " + name);
  }

  /** The SOM side over the corpus model, with the resolver's default (the bundled copies). */
  @SuppressWarnings("unchecked")
  private static void somSide() throws IOException {
    String corpus = "../tom_som_conformance/corpus/";
    Map<String, Object> file =
        Json.parseObject(
            new String(
                Files.readAllBytes(Paths.get(corpus + "embedded_cases.json")),
                StandardCharsets.UTF_8));
    SpecModel model =
        SpecModel.fromJson(
            Json.parseObject(
                new String(
                    Files.readAllBytes(Paths.get(corpus + file.get("model"))),
                    StandardCharsets.UTF_8)));
    List<Object> cases = (List<Object>) file.get("cases");
    String depch =
        "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
            + "dependency-change/1.0/dependency-change.schema.json";

    // The default resolver holds the bundled copies.
    SpecResolvedSchema found = new SpecSchemaResolver().resolve(depch);
    eq("bundled-default", found == null ? null : found.source, "bundled");
    eq("bundled-none", new SpecSchemaResolver(null, null, Collections.emptyMap()).resolve(depch), null);

    // A document read from YAML comes bound: a write is canonical or refused.
    SomMetaTree tree = SomMetaBridge.buildSomMetaTree(model, null);
    SpecDocument doc =
        SpecDocument.fromYaml("version: 2\ndocument:\n  EMB EmbeddedDemo: {}\n", tree);
    check("bound-from-yaml", doc.embeddedBinding() != null, "");
    Map<String, Object> bound = caseNamed(cases, "bound-writes");
    Map<String, Object> write = (Map<String, Object>) ((List<Object>) bound.get("writes")).get(0);
    Map<String, Object> result =
        (Map<String, Object>)
            ((List<Object>) ((Map<String, Object>) bound.get("expect")).get("results")).get(0);
    doc.setContent("EMB/deps/content", (String) write.get("text"));
    eq("bound-canonical", doc.content("EMB/deps/content"), result.get("text"));
    String refused = null;
    try {
      doc.setContent("EMB/deps/content", "- id: DEP-1");
    } catch (SpecEmbeddedException e) {
      refused = e.code;
    }
    eq("bound-refused", refused, "embeddedSchema");
    eq("bound-kept", doc.content("EMB/deps/content"), result.get("text"));

    // The editor writes an embedded member through setEmbedded.
    Map<String, Object> set = caseNamed(cases, "set-depch");
    SpecDocument edited = new SpecDocument();
    SpecEditor.forModel(edited, model).setValue("EMB/deps/content", set.get("value"));
    eq(
        "editor-embedded",
        edited.content("EMB/deps/content"),
        ((Map<String, Object>) set.get("expect")).get("text"));
    String scalarOnly = null;
    try {
      SpecEditor.forModel(edited, model).setValue("EMB/NTS", Arrays.asList("a"));
    } catch (IllegalArgumentException e) {
      scalarOnly = e.getMessage();
    }
    check("editor-scalar-only", scalarOnly != null, "a list at a text leaf was written");

    // The data model: a float keeps its fraction, a non-finite number is refused.
    eq("write-float", SpecEmbedded.writeEmbeddedYaml(1.0), "1.0");
    boolean nanRefused = false;
    try {
      SpecEmbedded.toEmbeddedJson(Double.NaN);
    } catch (IllegalArgumentException e) {
      nanRefused = true;
    }
    check("nan-refused", nanRefused, "");
  }

  public static void main(String[] args) throws IOException {
    // Scalars: folded and literal blocks with chomping, plain continuation,
    // quoted folding and escapes.
    eq("folded", value("a: >\n  folded\n  text\n\n  next\n"), "{\"a\":\"folded text\\nnext\\n\"}");
    eq("literal-keep", value("b: |+\n  keep\n\nc: 1"), "{\"b\":\"keep\\n\\n\",\"c\":1}");
    eq("literal-strip", value("b: |-\n  one\n  two\n"), "{\"b\":\"one\\ntwo\"}");
    eq("plain-continued", value("a: plain\n  continued\n"), "{\"a\":\"plain continued\"}");
    eq("quoted", value("a: \"x\\ty\\u00e4\"\nb: 'it''s'"), "{\"a\":\"x\\ty\u00e4\",\"b\":\"it's\"}");
    // Collections: flow inside block, compact nested sequences, a sequence at
    // its key's indentation, empty values.
    eq("flow", value("x: {a: [1, 2, {b: c}]}"), "{\"x\":{\"a\":[1,2,{\"b\":\"c\"}]}}");
    eq("nested-seq", value("- - a\n  - b\n-\n  k: v\n-"), "[[\"a\",\"b\"],{\"k\":\"v\"},null]");
    eq("seq-at-key-indent", value("key:\n- a\nn:\n"), "{\"key\":[\"a\"],\"n\":null}");
    eq("tag-str", value("t: !!str 12"), "{\"t\":\"12\"}");
    eq("document-markers", value("---\na: 1\n...\n"), "{\"a\":1}");
    eq("hash-in-plain", value("h: a#b"), "{\"h\":\"a#b\"}");
    // Errors at their lines.
    eq("err-mapping-in-plain", value("a: b: c"), "error at 1");
    eq("err-duplicate", value("a: 1\na: 2"), "error at 2");
    eq("err-alias", value("a: 1\nb: *nope"), "error at 2");
    eq("err-quote", value("a: 1\nb: \"open"), "error at 2");
    // Node lines and the first comment.
    SpecEmbeddedParse p = SpecEmbeddedParse.parse("a:\n  b: 1 # note\n  c: [1,\n    2]\n");
    eq("lines-a", p.lines.get("/a"), 2);
    eq("lines-c1", p.lines.get("/a/c/1"), 4);
    eq("lineOf-ancestor", p.lineOf("/a/b/x"), 2);
    eq("comment-line", p.commentLine, 2);

    // The fenced block.
    SpecEmbeddedBlock block =
        SpecEmbeddedBlock.find(Arrays.asList("", "````yaml", "a: 1", "````", ""), 10);
    eq("block-content", block.content, "a: 1");
    eq("block-line", block.contentLine, 12);
    eq("block-other-language",
        SpecEmbeddedBlock.find(Arrays.asList("```json", "{}", "```")).problem,
        "the section holds no fenced yaml block");

    // The checks without a schema file: shape, item key, no schema named.
    SpecSchemaResolver resolver = new SpecSchemaResolver(null, null, Collections.emptyMap());
    List<SpecEmbeddedFinding> findings =
        SpecEmbeddedCheck.checkYaml(
            "- id: A\n- id: A\n- x: 1\n",
            new SpecEmbeddedContent("a/b+yaml", null, "list", "id"),
            resolver,
            "SEC",
            5);
    List<String> got = new ArrayList<>();
    for (SpecEmbeddedFinding f : findings) {
      got.add(f.toString());
    }
    eq("check-findings", got, Arrays.asList(
        "[embeddedDuplicateKey] line 6: SEC#A: id A repeats (lines 5 and 6)",
        "[embeddedDuplicateKey] line 7: $[2]: the entry has no id",
        "[embeddedSchemaNotFound]: the member names no schema"));

    // The JSON path of a pointer.
    Map<String, Object> obj = new LinkedHashMap<>();
    obj.put("a key", Arrays.asList(1, 2));
    eq("json-path", SpecJsonSchemaChecker.specJsonPath("/a key/1", obj), "$['a key'][1]");
    eq("json-path-root", SpecJsonSchemaChecker.specJsonPath("", obj), "$");

    somSide();

    int total = passed + failed.size();
    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + total + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
      return;
    }
    System.out.println("OK: " + total + " checks passed");
  }

  private SpecEmbeddedTest() {}
}
