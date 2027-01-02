import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import tom_som_runtime.Json;
import tom_som_runtime.SpecBackfill;
import tom_som_runtime.SpecBackfillError;
import tom_som_runtime.SpecBackfillOptions;
import tom_som_runtime.SpecBackfillResult;
import tom_som_runtime.SpecChangeContext;
import tom_som_runtime.SpecChangeMarks;
import tom_som_runtime.SpecDeriveFields;
import tom_som_runtime.SpecDeriveOptions;
import tom_som_runtime.SpecDeriveResult;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecDocumentStrip;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecLinkValidator;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecPrefill;
import tom_som_runtime.SpecPrefillError;
import tom_som_runtime.SpecPrefillOptions;
import tom_som_runtime.SpecPrefillResult;
import tom_som_runtime.SpecReviewAnnotation;
import tom_som_runtime.SpecReviewAnnotations;
import tom_som_runtime.SpecSchemaResolver;
import tom_som_runtime.SpecSchemaView;
import tom_som_runtime.SpecStripMerge;
import tom_som_runtime.SpecStripMergeOptions;
import tom_som_runtime.SpecStripMergeResult;
import tom_som_runtime.SpecStripOptions;

/**
 * The write path of a release in work (SOM §11.9.3, <i>Release change marks</i>): every writer
 * that goes through it writes release change marks naming the context's items, with the heading
 * change ids on the section a value belongs to and no parent. A port of {@code
 * tom_som_typescript_runtime/tests/spec_change_marks_test.ts} (itself of the Dart test).
 *
 * <p>The writers the corpus does not replay ({@code backfill}, {@code prefill}, {@code
 * deriveFields} over the link fixture, the strip merge) are checked against their plain runs: the
 * release's text of every value they write is the plain run's value, every value they change holds
 * a release change mark (or lies under an item they added), and every section they change carries
 * the items. {@link ChangeMarkCaseRunner} pins the rest byte for byte. A plain {@code main()} that
 * exits 0 on success and 1 on failure; run from the package folder.
 */
public final class SpecChangeMarksTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static final List<String> ITEMS = List.of("CHI-ITEM-9");
  private static final String AT = "2026-12-07T08:00+01:00";
  private static final SpecChangeContext CONTEXT =
      new SpecChangeContext(ITEMS, "agent_spec_author", AT);
  private static final Path CORPUS = Paths.get("../tom_som_conformance/corpus");
  private static final String SBP_FILE = "change_marks/change_marks.sbp.tomspecs.yaml";

  private static void check(String name, boolean ok, String detail) {
    if (ok) {
      passed++;
    } else {
      failed.add(detail == null || detail.isEmpty() ? name : name + ": " + detail);
    }
  }

  private static void eq(String name, Object got, Object want) {
    String g = SpecJsonSchemaChecker.jsonText(got);
    String w = SpecJsonSchemaChecker.jsonText(want);
    check(name, g.equals(w), "got " + g + ", want " + w);
  }

  private static SpecDocument copy(SpecDocument d) {
    SpecDocument out = new SpecDocument();
    out.loadJson(d.toJson());
    return out;
  }

  /** Every value of {@code d} by {@code content|path}, {@code forms|path|field}, {@code headlines|path}. */
  private static Map<String, String> values(SpecDocument d) {
    Map<String, String> out = new LinkedHashMap<>();
    for (Map.Entry<String, String> e : ChangeMarkCaseRunner.stores(d).entrySet()) {
      String k = e.getKey();
      if (k.startsWith("content|") || k.startsWith("forms|") || k.startsWith("headlines|")) {
        out.put(k, e.getValue());
      }
    }
    return out;
  }

  private static String sectionOfKey(String key) {
    String[] parts = key.split("\\|", -1);
    return parts[0].equals("headlines") ? parts[1] : SpecChangeMarks.specChangeSectionOf(parts[1]);
  }

  private static String renamedPath(Map<String, String> renamed, String path) {
    String best = null;
    for (String old : renamed.keySet()) {
      if ((path.equals(old) || path.startsWith(old + "/"))
          && (best == null || old.length() > best.length())) {
        best = old;
      }
    }
    return best == null ? path : renamed.get(best) + path.substring(best.length());
  }

  private static String nz(String s) {
    return s == null ? "" : s;
  }

  /**
   * Checks {@code marked} (the release run) against {@code plain} (the plain run of the same
   * operation) and {@code before} (the document both started from); answers how many values the
   * run marked.
   */
  private static int checkAgainstPlain(
      SpecDocument before,
      SpecDocument plain,
      SpecDocument marked,
      String reason,
      Map<String, String> renamed,
      Set<String> plainPlaces) {
    Map<String, String> inverse = new HashMap<>();
    for (Map.Entry<String, String> e : renamed.entrySet()) {
      inverse.put(e.getValue(), e.getKey());
    }
    Map<String, String> forward = new HashMap<>(renamed);
    Set<String> beforeItems = new LinkedHashSet<>();
    for (String l : before.listPaths()) {
      beforeItems.addAll(before.listItems(l));
    }
    Set<String> kept = new HashSet<>();
    Set<String> added = new HashSet<>();
    List<String> lists = new ArrayList<>(plain.listPaths());
    lists.sort((a, b) -> Integer.compare(a.split("/", -1).length, b.split("/", -1).length));
    for (String l : lists) {
      List<String> olds = before.listItems(renamedPath(inverse, l));
      Set<String> claimed = new HashSet<>();
      Map<String, String> match = new HashMap<>();
      for (String i : plain.listItems(l)) {
        String id = plain.itemSectionId(i);
        for (String x : olds) {
          if (id != null && id.equals(before.itemSectionId(x))) {
            if (!claimed.contains(x)) {
              claimed.add(x);
              match.put(i, x);
            }
            break;
          }
        }
      }
      for (String i : plain.listItems(l)) {
        if (match.containsKey(i)) {
          continue;
        }
        String o = renamedPath(inverse, i);
        if (olds.contains(o) && !claimed.contains(o)) {
          claimed.add(o);
          match.put(i, o);
        }
      }
      for (String i : plain.listItems(l)) {
        String o = match.get(i);
        if (o == null) {
          added.add(i);
          continue;
        }
        kept.add(o);
        inverse.put(i, o);
        forward.put(o, i);
      }
    }
    Map<String, String> b = new LinkedHashMap<>();
    for (Map.Entry<String, String> e : values(before).entrySet()) {
      String[] parts = e.getKey().split("\\|", -1);
      boolean removed = false;
      for (String i : beforeItems) {
        if (!kept.contains(i) && (parts[1].equals(i) || parts[1].startsWith(i + "/"))) {
          removed = true;
        }
      }
      if (removed) {
        continue;
      }
      parts[1] = renamedPath(forward, parts[1]);
      b.put(String.join("|", parts), e.getValue());
    }
    Map<String, String> p = values(plain);
    Map<String, String> m = values(marked);
    Set<String> keys = new LinkedHashSet<>(b.keySet());
    keys.addAll(p.keySet());
    keys.addAll(m.keySet());
    int count = 0;
    for (String k : keys) {
      eq(
          reason + ": " + k + " reads as the plain run wrote it",
          SpecReviewAnnotations.releaseCleanText(nz(m.get(k))),
          nz(p.get(k)));
      if (nz(b.get(k)).equals(nz(p.get(k)))) {
        eq(reason + ": " + k + " is unchanged", m.get(k), b.get(k));
        continue;
      }
      String at = k.split("\\|", -1)[1];
      boolean underAdded = false;
      for (String a : added) {
        underAdded |= at.equals(a) || at.startsWith(a + "/");
      }
      if (underAdded) {
        continue;
      }
      String[] parts = k.split("\\|", -1);
      if (parts[0].equals("forms") && plainPlaces.contains(parts[1] + "#" + parts[2])) {
        eq(reason + ": " + k + " is written plain", m.get(k), p.get(k));
        continue;
      }
      check(
          reason + ": " + k + " is marked",
          SpecReviewAnnotations.hasReleaseChangeMarks(nz(m.get(k))) || nz(p.get(k)).contains("```"),
          "");
      List<String> ids = marked.changes(sectionOfKey(k));
      check(
          reason + ": the section of " + k + " carries the items",
          ids != null && ids.containsAll(ITEMS),
          String.valueOf(ids));
      count++;
    }
    List<String> markedLists = new ArrayList<>(marked.listPaths());
    List<String> beforeLists = new ArrayList<>(before.listPaths());
    List<String> allLists = new ArrayList<>(markedLists);
    allLists.addAll(beforeLists);
    for (String s : marked.changesPaths()) {
      boolean own = false;
      for (String k : m.keySet()) {
        own |= sectionOfKey(k).equals(s);
      }
      boolean isList = markedLists.contains(s) || beforeLists.contains(s);
      boolean isItem = false;
      for (String l : allLists) {
        isItem |= marked.listItems(l).contains(s);
      }
      check(
          reason + ": " + s + " carries change ids for a value of its own",
          own || isList || isItem || !before.hasValuesUnder(s),
          "");
    }
    return count;
  }

  @SuppressWarnings("unchecked")
  private static List<Map<String, Object>> cases(String file) throws IOException {
    Map<String, Object> t = SpecDocumentSetTest.table(file);
    List<Map<String, Object>> out = new ArrayList<>();
    for (Object o : (List<Object>) t.get("cases")) {
      out.add((Map<String, Object>) o);
    }
    return out;
  }

  private static SpecDocumentSet set(SpecModel model, Map<String, Object> c) {
    return new SpecDocumentSet(model, SpecDocumentSetTest.documents(c));
  }

  private static SpecDocument documentNamed(Map<String, Object> c, String name) {
    for (Map.Entry<String, SpecDocument> e : SpecDocumentSetTest.documents(c)) {
      if (e.getKey().equals(name)) {
        return e.getValue();
      }
    }
    return null;
  }

  @SuppressWarnings("unchecked")
  private static List<String> strings(Object v) {
    return v == null ? null : new ArrayList<>((List<String>) v);
  }

  private static SpecBackfillResult runBackfill(
      SpecDocumentSet s, Map<String, Object> c, SpecChangeContext ch) {
    SpecBackfillOptions o = new SpecBackfillOptions();
    o.pairs = strings(c.get("pairs"));
    o.path = (String) c.get("path");
    o.author = (String) c.get("author");
    o.date = (String) c.get("date");
    o.changes = ch;
    return SpecBackfill.backfill(s, o);
  }

  private static void backfill(SpecModel model) throws IOException {
    int marked = 0;
    for (Map<String, Object> c : cases("backfill_cases.json")) {
      if (c.get("model") != null || c.get("inline") != null) {
        continue;
      }
      String name = (String) c.get("name");
      SpecDocumentSet plainSet = set(model, c);
      SpecDocumentSet markedSet = set(model, c);
      SpecBackfillResult plain;
      try {
        plain = runBackfill(plainSet, c, null);
      } catch (SpecBackfillError e) {
        boolean refused = false;
        try {
          runBackfill(markedSet, c, CONTEXT);
        } catch (SpecBackfillError e2) {
          refused = true;
        }
        check("backfill " + name + ": refused in a release too", refused, "");
        continue;
      }
      String bpName = plainSet.nameOf(plainSet.blueprintRoot);
      SpecDocument before = documentNamed(c, bpName);
      SpecBackfillResult r = runBackfill(markedSet, c, CONTEXT);
      eq("backfill " + name + ": as many changes", r.changes.size(), plain.changes.size());
      marked +=
          checkAgainstPlain(
              before, plain.blueprint, r.blueprint, name, plain.renamed, Collections.emptySet());
    }
    check("backfill marked values", marked > 0, String.valueOf(marked));
  }

  private static void backfillTwice(SpecModel model) throws IOException {
    Map<String, Object> c = null;
    for (Map<String, Object> x : cases("backfill_cases.json")) {
      if (("a differing enum value: the Phase 3 value written, plainly, with a revision entry"
              + " naming the pair")
          .equals(x.get("name"))) {
        c = x;
      }
    }
    SpecDocumentSet s = set(model, c);
    SpecBackfillOptions o = new SpecBackfillOptions();
    o.date = (String) c.get("date");
    o.changes = CONTEXT;
    SpecBackfillResult first = SpecBackfill.backfill(s, o);
    check("backfill in a release: changes", !first.changes.isEmpty(), "");
    String bpName = s.nameOf(s.blueprintRoot);
    boolean onlyRelease = true;
    for (SpecReviewAnnotation a : new SpecReviewAnnotations(s.get(bpName)).list()) {
      onlyRelease &= a.releaseChange;
    }
    check("backfill in a release: only release change marks", onlyRelease, "");
    SpecDocument again = copy(s.get(bpName));
    SpecBackfillResult second = SpecBackfill.backfill(s, o);
    eq("backfill in a release: a second run writes nothing", second.changes.size(), 0);
    eq("backfill in a release: the Blueprint as it was", s.get(bpName).toJson(), again.toJson());
  }

  private static SpecPrefillResult runPrefill(
      SpecDocumentSet s, Map<String, Object> c, SpecChangeContext ch) {
    SpecPrefillOptions o = new SpecPrefillOptions();
    o.name = (String) c.get("name_");
    o.pairs = strings(c.get("pairs"));
    o.date = (String) c.get("date");
    o.changes = ch;
    return SpecPrefill.prefill(s, (String) c.get("root"), o);
  }

  private static void prefill(SpecModel model) throws IOException {
    int created = 0;
    int filled = 0;
    for (Map<String, Object> c : cases("prefill_cases.json")) {
      String name = (String) c.get("name");
      SpecDocumentSet plainSet = set(model, c);
      SpecDocumentSet markedSet = set(model, c);
      SpecPrefillResult plain;
      try {
        plain = runPrefill(plainSet, c, null);
      } catch (SpecPrefillError e) {
        continue;
      }
      SpecPrefillResult r = runPrefill(markedSet, c, CONTEXT);
      eq("prefill " + name + ": the pairs filled", r.filledPairs, plain.filledPairs);
      if (r.created) {
        created++;
        eq(
            "prefill " + name + ": a created document is plain",
            new TreeSet<>(values(r.document).entrySet().stream().map(Object::toString).toList()),
            new TreeSet<>(values(plain.document).entrySet().stream().map(Object::toString).toList()));
        String root = values(r.document).keySet().iterator().next().split("\\|", -1)[1].split("/")[0];
        eq("prefill " + name + ": its root carries the items", r.document.changes(root), ITEMS);
      } else {
        SpecDocument before = documentNamed(c, r.name);
        filled +=
            checkAgainstPlain(
                before, plain.document, r.document, name, plain.derived.renamed, Collections.emptySet());
      }
    }
    check("prefill wrote", created + filled > 0, "");
  }

  @SuppressWarnings("unchecked")
  private static void derive(SpecModel model) throws IOException {
    int marked = 0;
    for (Map<String, Object> c : cases("derive_cases.json")) {
      String name = (String) c.get("name");
      SpecDocument before = SpecDocumentSetTest.stateDocument(c.get("state"));
      if (!new SpecReviewAnnotations(before).list().isEmpty()) {
        continue;
      }
      SpecDocument a = SpecDocumentSetTest.stateDocument(c.get("state"));
      SpecDeriveOptions po = SpecDeriveOptions.plain();
      po.at = (String) c.get("at");
      SpecDeriveResult plain = SpecDeriveFields.deriveFields(model, a, po);
      SpecDocument b = SpecDocumentSetTest.stateDocument(c.get("state"));
      SpecDeriveOptions mo = new SpecDeriveOptions();
      mo.at = (String) c.get("at");
      mo.changes = CONTEXT;
      SpecDeriveResult r = SpecDeriveFields.deriveFields(model, b, mo);
      boolean onlyRelease = true;
      for (SpecReviewAnnotation x : new SpecReviewAnnotations(r.document).list()) {
        onlyRelease &= x.releaseChange;
      }
      check("deriveFields " + name + ": release change marks only", onlyRelease, "");
      Set<String> history = new SpecLinkValidator(model, plain.document, true).run().historyPlaces;
      marked += checkAgainstPlain(before, plain.document, r.document, name, plain.renamed, history);
    }
    check("deriveFields marked values", marked > 0, String.valueOf(marked));
  }

  private static void strip() throws IOException {
    SpecModel model =
        SpecModel.fromJson(
            Json.parseObject(
                new String(
                    Files.readAllBytes(CORPUS.resolve("change_marks.meta.json")),
                    StandardCharsets.UTF_8)));
    ChangeMarkCaseRunner.Ctx ctx =
        new ChangeMarkCaseRunner.Ctx(CORPUS.toAbsolutePath().normalize(), model);
    SpecDocument original = ctx.load(SBP_FILE, null);
    SpecStripOptions options = SpecStripOptions.fromNames(List.of("comments"), null, null, false, false);
    String readable = SpecDocumentStrip.strip(original, options, model, null, null).readable;
    String edited =
        readable.replace("Sessions expire after 30 minutes", "Sessions expire after 15 minutes");
    check("merge: the reading copy edited", !edited.equals(readable), "");
    SpecStripMergeResult r =
        SpecStripMerge.merge(original, edited, new SpecStripMergeOptions(model).changes(CONTEXT));
    check("merge: ok", r.ok(), String.join("\n", r.report()));
    if (r.document != null) {
      eq(
          "merge: the edit written as a release change mark",
          r.document.content("SBP/SCOPE"),
          "The release covers the export.\n\nSessions expire after "
              + "{~~ 30 ~> 15 ~~}{@agent_spec_author "
              + AT
              + "}{#CHI-ITEM-9} minutes of inactivity.");
      eq("merge: the section carries the items", r.document.changes("SBP/SCOPE"), ITEMS);
      eq("merge: no parent gets them", r.document.changes("SBP"), null);
    }

    Map<String, Object> edit = new LinkedHashMap<>();
    edit.put("op", "content");
    edit.put("path", "SBP/SCOPE");
    edit.put(
        "value", "After {~~ 30 ~> 15 ~~}{@agent_spec_author " + AT + "}{#CHI-ITEM-3} minutes.");
    SpecDocument marked = ctx.load(SBP_FILE, List.of(edit));
    eq(
        "strip: dropping comments accepts a release change mark",
        SpecDocumentStrip.strip(
                marked, SpecStripOptions.fromNames(List.of("comments"), null, null, false, false),
                model, null, null)
            .document
            .content("SBP/SCOPE"),
        "After 15 minutes.");
    eq(
        "strip: keeping comments keeps it whole",
        SpecDocumentStrip.strip(
                marked, SpecStripOptions.fromNames(List.of("editorial"), null, null, false, false),
                model, null, null)
            .document
            .content("SBP/SCOPE"),
        marked.content("SBP/SCOPE"));
  }

  private static void textLevel() throws IOException {
    String line =
        "The release covers the export{++ and the import ++}{#CHI-ITEM-1}. "
            + "Sessions expire after 30 minutes.";
    var beside =
        SpecReviewAnnotations.changeMarkText(
            line,
            "The release covers the export and the import. Sessions expire after 20 minutes.",
            List.of("CHI-ITEM-3"),
            null,
            null);
    eq(
        "an edit beside a mark on its line keeps the mark as written",
        beside.text,
        "The release covers the export{++ and the import ++}{#CHI-ITEM-1}. "
            + "Sessions expire after {~~ 30 ~> 20 ~~}{#CHI-ITEM-3} minutes.");
    check("beside: exact", beside.exact, "");
    eq(
        "beside: the round original kept",
        SpecReviewAnnotations.applyInlineMarksText(beside.text, false),
        SpecReviewAnnotations.applyInlineMarksText(line, false));
    var own =
        SpecReviewAnnotations.changeMarkText(
            line,
            "The release covers the export and the upload. Sessions expire after 30 minutes.",
            List.of("CHI-ITEM-3"),
            null,
            null);
    check("own text: exact", own.exact, "");
    check(
        "own text: marked again", !own.text.contains("{++ and the import ++}{#CHI-ITEM-1}"), "");
    check(
        "own text: both items",
        own.text.contains("CHI-ITEM-1") && own.text.contains("CHI-ITEM-3"),
        "");
    eq(
        "own text: the release text",
        SpecReviewAnnotations.releaseCleanText(own.text),
        "The release covers the export and the upload. Sessions expire after 30 minutes.");
    String v = "After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes{++ x ++}.";
    check(
        "accept all leaves it",
        SpecReviewAnnotations.decideAllMarksText(v, true).contains("{#CHI-ITEM-3}"),
        "");
    check(
        "reject all leaves it",
        SpecReviewAnnotations.decideAllMarksText(v, false).contains("{#CHI-ITEM-3}"),
        "");
    SpecDocument d = new SpecDocument();
    d.setContent("A/content", v);
    new SpecReviewAnnotations(d).removeAllAnnotations();
    eq("remove all keeps its change", d.content("A/content"), "After 15 minutes x.");

    SpecDocument e = new SpecDocument();
    e.setContent("A/content", "After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of inactivity.");
    new SpecReviewAnnotations(e)
        .setMarked("A/content", null, "After 15 minutes of user inactivity.", "bob", AT);
    eq(
        "a proposal keeps the release change marks",
        e.content("A/content"),
        "After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of {++ user ++}{@bob " + AT + "} inactivity.");

    check(
        "contentMediaType is an annotation keyword",
        SpecJsonSchemaChecker.ANNOTATION_KEYWORDS.contains("contentMediaType"),
        "");
    String id = "https://example.org/tom-som-conformance/changetodo/1.0/changetodo.schema.json";
    Map<String, String> bundled = new HashMap<>();
    bundled.put(
        id,
        new String(
            Files.readAllBytes(
                CORPUS.resolve("change_schemas/changetodo/1.0/changetodo.schema.json")),
            StandardCharsets.UTF_8));
    SpecSchemaResolver resolver = new SpecSchemaResolver(List.of(), null, bundled);
    SpecSchemaView view = SpecSchemaView.of(resolver, resolver.lookupId(id), id);
    SpecSchemaView items = view.items();
    eq("description is prose", items.child("description").isProse(), true);
    eq("title is not prose", items.child("title").isProse(), false);
    eq(
        "rationale declares text/markdown",
        items.child("details").child("rationale").contentMediaType(),
        SpecSchemaView.K_SPEC_PROSE_MEDIA_TYPE);
  }

  private interface Group {
    void run() throws IOException;
  }

  public static void main(String[] args) throws IOException {
    SpecModel links = SpecModel.fromJson(SpecDocumentSetTest.table("links.meta.json"));
    Map<String, Group> groups = new LinkedHashMap<>();
    groups.put("backfill", () -> backfill(links));
    groups.put("backfill twice", () -> backfillTwice(links));
    groups.put("prefill", () -> prefill(links));
    groups.put("deriveFields", () -> derive(links));
    groups.put("strip merge", SpecChangeMarksTest::strip);
    groups.put("text level", SpecChangeMarksTest::textLevel);
    for (Map.Entry<String, Group> g : groups.entrySet()) {
      try {
        g.getValue().run();
      } catch (RuntimeException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check(g.getKey(), false, "threw " + trace);
      }
    }
    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + (passed + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed + " change-mark checks passed");
  }
}
