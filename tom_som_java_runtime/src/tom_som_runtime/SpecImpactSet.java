package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The impact set of a release's change set (RC-T4, {@code tom_specs_release_cycles.md}
 * §RCY-PTH-P0) and what {@link #impactSet} answers: the impact walk's rows with the change
 * analyst's verdicts, turned into the sections a release <b>writes</b> and <b>relies on</b>, the
 * CodeSpecs areas and IR documents they route to, the tests mapped to them and the code citing
 * them — per change item and in total. A port of {@code spec_impact_set.dart}; the file's
 * functions are this class's static members.
 *
 * <p>The verdicts are given <b>per subtree</b> (TD-21): a verdict on a path applies to everything
 * below it unless a deeper path overrides it, for the change items it names (all of the file's
 * when it names none). {@link #impactSet} is pure; reading and writing files is the caller's
 * ({@code tomspecs :spec-impact-set}).
 */
public final class SpecImpactSet {
  /** The format of the impact set file. */
  public static final String IMPACT_SET_FORMAT = "impact-set";

  /** The impact set file's format version. */
  public static final int IMPACT_SET_FORMAT_VERSION = 1;

  /** The findings; the set is written only without any. */
  public final List<SpecImpactFinding> findings;

  /**
   * The impact set (the file's value, ordered maps and lists); null with findings.
   */
  public final Map<String, Object> data;

  /** An answer of {@link #impactSet}. */
  public SpecImpactSet(List<SpecImpactFinding> findings, Map<String, Object> data) {
    this.findings = List.copyOf(findings);
    this.data = data;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    List<Object> fs = new ArrayList<>();
    for (SpecImpactFinding f : findings) {
      fs.add(f.toJson());
    }
    out.put("findings", fs);
    out.put("set", data);
    return out;
  }

  /** Throws the refusal of a reader; never returns. */
  interface Invalid {
    void fail(String why);
  }

  /** The value of the YAML {@code text}; the refusal's {@code why} when it does not parse. */
  static Object parseYaml(String text, Invalid invalid) {
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    if (!parsed.errors.isEmpty()) {
      // The parser's message is its own and differs between runtimes; the line is the contract.
      Integer line = parsed.errors.get(0).line;
      invalid.fail("the YAML does not parse" + (line == null ? "" : " at line " + line));
    }
    return parsed.value;
  }

  /**
   * The test mapping of the YAML (or JSON) {@code text}:
   *
   * <pre>
   * tests:
   *   - test: test/tenant_export_test.dart
   *     sections: [FRE-REQU-1, SBP/requirements/FRE-REQU-LST-1]
   * </pre>
   *
   * @throws SpecImpactSetRefusal {@code testsMapInvalid}
   */
  public static List<SpecImpactTestMapping> readImpactTestsMap(String text) {
    Invalid invalid =
        why -> {
          throw new SpecImpactSetRefusal(
              SpecImpactSetRefusalCode.TESTS_MAP_INVALID, "the test mapping does not read: " + why);
        };
    Object value = parseYaml(text, invalid);
    if (!(value instanceof Map) || !(((Map<?, ?>) value).get("tests") instanceof List)) {
      invalid.fail("it has no tests list");
    }
    List<SpecImpactTestMapping> out = new ArrayList<>();
    for (Object e : (List<?>) ((Map<?, ?>) value).get("tests")) {
      boolean ok = e instanceof Map;
      Object sections = ok ? ((Map<?, ?>) e).get("sections") : null;
      ok = ok && ((Map<?, ?>) e).get("test") instanceof String && sections instanceof List;
      List<String> ss = new ArrayList<>();
      if (ok) {
        for (Object s : (List<?>) sections) {
          if (!(s instanceof String)) {
            ok = false;
            break;
          }
          ss.add((String) s);
        }
      }
      if (!ok) {
        invalid.fail("a test has no name or no list of sections");
      }
      out.add(new SpecImpactTestMapping((String) ((Map<?, ?>) e).get("test"), ss));
    }
    return out;
  }

  /**
   * Whether the path {@code section} holds {@code path}: the path itself, a path below it, or (a
   * list) one of its items and below.
   */
  static boolean covers(String section, String path) {
    if (path.equals(section) || path.startsWith(section + "/")) {
      return true;
    }
    if (!path.startsWith(section + "-")) {
      return false;
    }
    int k = section.length() + 1;
    int start = k;
    while (k < path.length() && path.charAt(k) >= '0' && path.charAt(k) <= '9') {
      k++;
    }
    return k > start && (k == path.length() || path.charAt(k) == '/');
  }

  private static final Pattern CAMEL = Pattern.compile("([a-z0-9])([A-Z])");

  /**
   * The IR document of {@code area}: {@code <CE-CODE>_<canonical id in snake case>.ir.yaml}
   * ({@code CE-DB_data_access.ir.yaml}).
   */
  public static String codeSpecsIrDocument(CodeSpecsArea area) {
    Matcher m = CAMEL.matcher(area.canonicalId);
    String snake = m.replaceAll("$1_$2").toLowerCase(java.util.Locale.ROOT);
    return area.code + "_" + snake + ".ir.yaml";
  }

  private static final class Row {
    final SpecImpactRow row;
    final String root;
    final Map<String, SpecImpactVerdictKind> verdicts = new LinkedHashMap<>();

    Row(SpecImpactRow row, String root) {
      this.row = row;
      this.root = root;
    }

    String ownId() {
      String[] parts = row.chain.split(" > ", -1);
      return parts[parts.length - 1];
    }

    boolean identified() {
      return row.kind == SpecImpactRowKind.ITEM || row.kind == SpecImpactRowKind.ROOT;
    }

    List<String> itemsWith(SpecImpactVerdictKind kind, List<String> order) {
      List<String> out = new ArrayList<>();
      for (String i : order) {
        if (verdicts.get(i) == kind) {
          out.add(i);
        }
      }
      return out;
    }
  }

  private static final class Valid {
    final SpecImpactVerdict verdict;
    final SpecImpactVerdictKind kind;
    final List<String> items;

    Valid(SpecImpactVerdict verdict, SpecImpactVerdictKind kind, List<String> items) {
      this.verdict = verdict;
      this.kind = kind;
      this.items = items;
    }
  }

  /**
   * The impact set of {@code walk} under {@code verdicts}:
   *
   * <ol>
   *   <li>the verdicts are checked against the walk ({@code unknownPath}, {@code invalidVerdict},
   *       {@code unknownChangeItem}, {@code duplicateVerdict}, {@code noChangeItems}), and every
   *       row gets, per change item, the verdict of the deepest verdict path above it; a row
   *       without one is {@code missingVerdict} (the topmost such row); with any finding nothing
   *       else is answered;
   *   <li><b>written</b>: the rows some change item gives {@code affected}; <b>relied on</b>: the
   *       rows some gives {@code needed} and none {@code affected};
   *   <li><b>areas</b>: the CodeSpecs areas the rows route to, with their IR documents;
   *   <li><b>tests</b>: the mapped tests whose sections name a row;
   *   <li><b>code</b>: the declarations of the back-link index citing a row;
   *   <li>per change item the same;
   *   <li>the size measure ({@code measure}).
   * </ol>
   *
   * {@code extracts}, {@code backlinks} ({@code codespecs-backlinks}), {@code tests}, {@code
   * product} and {@code version} may be null; each absence is noted in {@code notes}.
   */
  public static SpecImpactSet impactSet(
      List<SpecImpactRootWalk> walk,
      SpecImpactVerdicts verdicts,
      CodeSpecsAreaCatalog catalog,
      List<CodeSpecsExtract> extracts,
      Map<String, Object> backlinks,
      List<SpecImpactTestMapping> tests,
      String product,
      String version) {
    List<SpecImpactFinding> findings = new ArrayList<>();
    List<Row> rows = new ArrayList<>();
    for (SpecImpactRootWalk w : walk) {
      for (SpecImpactRow r : w.rows) {
        rows.add(new Row(r, w.sectionId));
      }
    }
    Set<String> paths = new HashSet<>();
    for (Row r : rows) {
      paths.add(r.row.path);
    }

    // 1. The verdicts.
    List<String> items = new ArrayList<>(verdicts.changeItems);
    if (items.isEmpty()) {
      for (SpecImpactVerdict v : verdicts.verdicts) {
        if (v.changeItems == null) {
          continue;
        }
        for (String i : v.changeItems) {
          if (!items.contains(i)) {
            items.add(i);
          }
        }
      }
    }
    if (items.isEmpty()) {
      findings.add(
          new SpecImpactFinding(
              SpecImpactFindingCode.NO_CHANGE_ITEMS, null, List.of(),
              "the verdicts judge no change item"));
    }
    List<Valid> valid = new ArrayList<>();
    Map<String, Set<String>> seen = new LinkedHashMap<>();
    for (SpecImpactVerdict v : verdicts.verdicts) {
      SpecImpactVerdictKind kind = SpecImpactVerdictKind.fromValue(v.verdict);
      List<String> its = v.changeItems == null ? items : v.changeItems;
      boolean ok = true;
      if (!paths.contains(v.path)) {
        findings.add(
            new SpecImpactFinding(
                SpecImpactFindingCode.UNKNOWN_PATH, v.path, its,
                "the walk holds no section " + v.path));
        ok = false;
      }
      if (kind == null) {
        findings.add(
            new SpecImpactFinding(
                SpecImpactFindingCode.INVALID_VERDICT, v.path, its,
                "\"" + v.verdict + "\" is none of affected, needed, unaffected"));
        ok = false;
      }
      List<String> unknown = new ArrayList<>();
      for (String i : its) {
        if (!items.contains(i)) {
          unknown.add(i);
        }
      }
      if (!unknown.isEmpty()) {
        findings.add(
            new SpecImpactFinding(
                SpecImpactFindingCode.UNKNOWN_CHANGE_ITEM, v.path, unknown,
                "the verdict on " + v.path + " names " + String.join(", ", unknown)
                    + ", which the file does not judge"));
        ok = false;
      }
      Set<String> before = seen.computeIfAbsent(v.path, k -> new HashSet<>());
      List<String> twice = new ArrayList<>();
      for (String i : its) {
        if (before.contains(i)) {
          twice.add(i);
        }
      }
      before.addAll(its);
      if (!twice.isEmpty()) {
        findings.add(
            new SpecImpactFinding(
                SpecImpactFindingCode.DUPLICATE_VERDICT, v.path, twice,
                v.path + " has two verdicts for " + String.join(", ", twice)));
        ok = false;
      }
      if (ok) {
        valid.add(new Valid(v, kind, its));
      }
    }

    List<String> missing = new ArrayList<>();
    for (Row r : rows) {
      List<String> lacking = new ArrayList<>();
      for (String i : items) {
        Valid best = null;
        for (Valid e : valid) {
          if (!e.items.contains(i) || !covers(e.verdict.path, r.row.path)) {
            continue;
          }
          if (best == null || e.verdict.path.length() > best.verdict.path.length()) {
            best = e;
          }
        }
        if (best == null) {
          lacking.add(i);
        } else {
          r.verdicts.put(i, best.kind);
        }
      }
      if (lacking.isEmpty()) {
        continue;
      }
      boolean under = false;
      for (String m : missing) {
        if (covers(m, r.row.path)) {
          under = true;
          break;
        }
      }
      if (under) {
        continue;
      }
      missing.add(r.row.path);
      findings.add(
          new SpecImpactFinding(
              SpecImpactFindingCode.MISSING_VERDICT, r.row.path, lacking,
              r.row.path + " and the sections below it have no verdict for "
                  + String.join(", ", lacking)));
    }
    if (!findings.isEmpty()) {
      return new SpecImpactSet(findings, null);
    }

    // 2. Written and relied on.
    SpecImpactVerdictKind aff = SpecImpactVerdictKind.AFFECTED;
    SpecImpactVerdictKind need = SpecImpactVerdictKind.NEEDED;
    List<Row> written = new ArrayList<>();
    List<Row> relied = new ArrayList<>();
    for (Row r : rows) {
      if (!r.itemsWith(aff, items).isEmpty()) {
        written.add(r);
      } else if (!r.itemsWith(need, items).isEmpty()) {
        relied.add(r);
      }
    }
    Map<String, Row> scoped = new LinkedHashMap<>();
    for (Row r : written) {
      scoped.put(r.row.path, r);
    }
    for (Row r : relied) {
      scoped.put(r.row.path, r);
    }

    Map<String, Row> byPath = new LinkedHashMap<>();
    for (Row r : rows) {
      byPath.put(r.row.path, r);
    }

    // 3. Areas.
    Map<String, List<Row>> areaRows = new LinkedHashMap<>();
    for (Row r : scoped.values()) {
      if (!"feedsCode".equals(r.row.routing)) {
        continue;
      }
      for (String part : r.row.routingValues) {
        for (CodeSpecsArea a : catalog.areas) {
          if (a.part.equals(part)) {
            areaHit(areaRows, a.code, r);
          }
        }
      }
    }
    Map<CodeSpecsExtractEntry, Row> entryRows = new LinkedHashMap<>();
    if (extracts != null) {
      for (CodeSpecsExtract x : extracts) {
        for (CodeSpecsExtractEntry e : x.entries) {
          Row r = sectionOf(byPath, e.path);
          if (r == null) {
            continue;
          }
          entryRows.put(e, r);
          if (scoped.containsKey(r.row.path)) {
            areaHit(areaRows, x.area.code, r);
          }
        }
      }
    }

    List<Object> areas = new ArrayList<>();
    for (CodeSpecsArea a : catalog.areas) {
      List<Row> hit = areaRows.get(a.code);
      if (hit == null) {
        continue;
      }
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("area", a.code);
      m.put("part", a.part);
      m.put("ir", "irspecs/" + codeSpecsIrDocument(a));
      m.put("written", pathsOf(hit, written));
      m.put("reliedOn", pathsOf(hit, relied));
      m.put("changeItems", itemsOf(hit, items));
      areas.add(m);
    }

    // 4. Tests.
    List<Object> testList = new ArrayList<>();
    Map<String, List<Row>> testRows = new LinkedHashMap<>();
    if (tests != null) {
      for (SpecImpactTestMapping t : tests) {
        List<Row> hit = new ArrayList<>();
        for (Row r : scoped.values()) {
          for (String s : t.sections) {
            if (covers(s, r.row.path) || (r.identified() && r.ownId().equals(s))) {
              hit.add(r);
              break;
            }
          }
        }
        if (hit.isEmpty()) {
          continue;
        }
        testRows.put(t.test, hit);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("test", t.test);
        m.put("written", pathsOf(hit, written));
        m.put("reliedOn", pathsOf(hit, relied));
        m.put("changeItems", itemsOf(hit, items));
        testList.add(m);
      }
    }

    // 5. Code.
    List<Object> codeList = new ArrayList<>();
    Map<String, List<Row>> codeRows = new LinkedHashMap<>();
    Object declarations = backlinks == null ? null : backlinks.get("declarations");
    if (declarations instanceof List) {
      for (Object d : (List<?>) declarations) {
        Map<?, ?> dm = d instanceof Map ? (Map<?, ?>) d : Map.of();
        Object rawTokens = dm.get("tokens");
        List<String> tokens = new ArrayList<>();
        if (rawTokens instanceof List) {
          for (Object t : (List<?>) rawTokens) {
            tokens.add(String.valueOf(t));
          }
        }
        List<Row> hit = new ArrayList<>();
        for (Map.Entry<CodeSpecsExtractEntry, Row> en : entryRows.entrySet()) {
          CodeSpecsExtractEntry e = en.getKey();
          Row r = en.getValue();
          if (!scoped.containsKey(r.row.path) || hit.contains(r)) {
            continue;
          }
          if (tokens.contains(e.sectionId)
              || (e.instanceId != null && tokens.contains(e.instanceId))) {
            hit.add(r);
          }
        }
        for (Row r : scoped.values()) {
          if (r.identified() && tokens.contains(r.ownId()) && !hit.contains(r)) {
            hit.add(r);
          }
        }
        if (hit.isEmpty()) {
          continue;
        }
        String place = dm.get("file") + ":" + dm.get("line");
        codeRows.put(place, hit);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("locus", dm.get("locus"));
        m.put("package", dm.get("package"));
        m.put("name", dm.get("name"));
        m.put("file", dm.get("file"));
        m.put("line", dm.get("line"));
        m.put("written", pathsOf(hit, written));
        m.put("reliedOn", pathsOf(hit, relied));
        m.put("changeItems", itemsOf(hit, items));
        codeList.add(m);
      }
    }

    // 6. Per change item.
    Map<String, Object> byItem = new LinkedHashMap<>();
    for (String i : items) {
      List<Object> w = new ArrayList<>();
      List<Object> n = new ArrayList<>();
      for (Row r : rows) {
        if (r.verdicts.get(i) == aff) {
          w.add(r.row.path);
        }
        if (r.verdicts.get(i) == need) {
          n.add(r.row.path);
        }
      }
      List<Object> as = new ArrayList<>();
      for (CodeSpecsArea a : catalog.areas) {
        List<Row> hit = areaRows.get(a.code);
        if (hit != null && touches(hit, i)) {
          as.add(a.code);
        }
      }
      List<Object> ts = new ArrayList<>();
      for (Map.Entry<String, List<Row>> en : testRows.entrySet()) {
        if (touches(en.getValue(), i)) {
          ts.add(en.getKey());
        }
      }
      List<Object> cs = new ArrayList<>();
      for (Map.Entry<String, List<Row>> en : codeRows.entrySet()) {
        if (touches(en.getValue(), i)) {
          cs.add(en.getKey());
        }
      }
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("written", w);
      m.put("reliedOn", n);
      m.put("areas", as);
      m.put("tests", ts);
      m.put("code", cs);
      byItem.put(i, m);
    }

    // 7. The size measure.
    List<Object> subtrees = new ArrayList<>();
    for (Valid v : valid) {
      if (v.kind == aff && !subtrees.contains(v.verdict.path)) {
        subtrees.add(v.verdict.path);
      }
    }
    Set<String> absent = new HashSet<>();
    for (SpecImpactRootWalk w : walk) {
      if (!w.present) {
        absent.add(w.sectionId);
      }
    }
    Set<String> documentSet = new LinkedHashSet<>();
    for (Row r : written) {
      documentSet.add(r.root);
    }
    List<Object> documents = new ArrayList<>(documentSet);
    List<Object> newDocuments = new ArrayList<>();
    for (Object d : documents) {
      if (absent.contains(d)) {
        newDocuments.add(d);
      }
    }

    List<Object> notes = new ArrayList<>();
    if (extracts == null) {
      notes.add("no CodeSpecs extracts: the areas come from the walk's routing only");
    }
    if (tests == null) {
      notes.add("no test mapping: the tests are left empty");
    }
    if (backlinks == null) {
      notes.add("no back-link index: the code is left empty");
    }

    Map<String, Object> data = new LinkedHashMap<>();
    data.put("format", IMPACT_SET_FORMAT);
    data.put("formatVersion", IMPACT_SET_FORMAT_VERSION);
    data.put("product", product);
    data.put("version", version);
    data.put("changeItems", new ArrayList<Object>(items));
    data.put("written", rowsJson(written, items));
    data.put("reliedOn", rowsJson(relied, items));
    data.put("areas", areas);
    data.put("tests", testList);
    data.put("code", codeList);
    data.put("byChangeItem", byItem);
    Map<String, Object> measure = new LinkedHashMap<>();
    measure.put("subtrees", subtrees.size());
    measure.put("subtreePaths", subtrees);
    measure.put("sections", written.size());
    measure.put("documents", documents);
    measure.put("newDocuments", newDocuments);
    data.put("measure", measure);
    data.put("notes", notes);
    return new SpecImpactSet(List.of(), data);
  }

  private static boolean touches(List<Row> hit, String item) {
    for (Row r : hit) {
      SpecImpactVerdictKind k = r.verdicts.get(item);
      if (k == SpecImpactVerdictKind.AFFECTED || k == SpecImpactVerdictKind.NEEDED) {
        return true;
      }
    }
    return false;
  }

  private static void areaHit(Map<String, List<Row>> areaRows, String code, Row r) {
    List<Row> list = areaRows.computeIfAbsent(code, k -> new ArrayList<>());
    if (!list.contains(r)) {
      list.add(r);
    }
  }

  /** The deepest row at or above {@code path}. */
  private static Row sectionOf(Map<String, Row> byPath, String path) {
    String p = path;
    while (true) {
      Row r = byPath.get(p);
      if (r != null) {
        return r;
      }
      int slash = p.lastIndexOf('/');
      if (slash <= 0) {
        return null;
      }
      p = p.substring(0, slash);
    }
  }

  private static List<String> rowItems(Row r, List<String> items) {
    List<String> w = r.itemsWith(SpecImpactVerdictKind.AFFECTED, items);
    return w.isEmpty() ? r.itemsWith(SpecImpactVerdictKind.NEEDED, items) : w;
  }

  private static List<Object> rowsJson(List<Row> rows, List<String> items) {
    List<Object> out = new ArrayList<>();
    for (Row r : rows) {
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("path", r.row.path);
      m.put("root", r.root);
      m.put("chain", r.row.chain);
      m.put("kind", r.row.kind.value);
      m.put("routing", r.row.routing);
      m.put("routingValues", new ArrayList<Object>(r.row.routingValues));
      m.put("changeItems", new ArrayList<Object>(rowItems(r, items)));
      out.add(m);
    }
    return out;
  }

  private static List<Object> pathsOf(List<Row> hit, List<Row> among) {
    List<Object> out = new ArrayList<>();
    for (Row r : among) {
      if (hit.contains(r)) {
        out.add(r.row.path);
      }
    }
    return out;
  }

  private static List<Object> itemsOf(List<Row> hit, List<String> items) {
    List<Object> out = new ArrayList<>();
    for (String i : items) {
      for (Row r : hit) {
        if (rowItems(r, items).contains(i)) {
          out.add(i);
          break;
        }
      }
    }
    return out;
  }

  private static String cell(String s) {
    return s.replace("|", "\\|").replace("\n", " ");
  }

  /**
   * {@code impact/evaluation.md}, generated from the verdicts and the set {@code set} computed
   * from them: the verdicts with their reasons, then per change item what it writes and relies on
   * and the size measure, and the findings when there are any. {@code product} and {@code
   * version} may be null.
   */
  @SuppressWarnings("unchecked")
  public static String impactEvaluationMarkdown(
      SpecImpactVerdicts verdicts, SpecImpactSet set, String product, String version) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# Impact Evaluation");
    w.accept("");
    w.accept(
        "Generated from `impact/verdicts.yaml`; edit the verdicts, not this part. The evaluation"
            + " of record follows it.");
    w.accept("");
    if (product != null || version != null) {
      w.accept(
          ("Release: " + (product == null ? "" : product) + " " + (version == null ? "" : version))
              .stripTrailing());
    }
    Map<String, Object> data = set.data;
    List<String> items =
        data == null ? verdicts.changeItems : (List<String>) (List<?>) data.get("changeItems");
    w.accept("Change items: " + (items.isEmpty() ? "-" : String.join(", ", items)));
    w.accept("");
    w.accept("## Verdicts");
    w.accept("");
    w.accept("| Path | Verdict | Change items | Reason |");
    w.accept("| --- | --- | --- | --- |");
    for (SpecImpactVerdict v : verdicts.verdicts) {
      w.accept(
          SpecMarkdownTable.row(
              List.of(
                  "`" + cell(v.path) + "`",
                  cell(v.verdict),
                  String.join(", ", v.changeItems == null ? items : v.changeItems),
                  cell(v.reason == null ? "" : v.reason))));
    }
    if (data == null) {
      w.accept("");
      w.accept("## Findings");
      w.accept("");
      w.accept("The impact set is not written until these are resolved.");
      w.accept("");
      for (SpecImpactFinding f : set.findings) {
        w.accept("- `" + f.code.value + "`: " + f.message);
      }
      return b.toString();
    }
    Map<String, Object> byItem = (Map<String, Object>) data.get("byChangeItem");
    w.accept("");
    w.accept("## Per Change Item");
    for (String i : items) {
      Map<String, Object> e = (Map<String, Object>) byItem.get(i);
      w.accept("");
      w.accept("### " + i);
      w.accept("");
      w.accept("- Written: " + ((List<?>) e.get("written")).size() + " section(s)");
      w.accept("- Relied on: " + ((List<?>) e.get("reliedOn")).size() + " section(s)");
      w.accept("- CodeSpecs areas: " + joined((List<?>) e.get("areas"), "-"));
      w.accept("- Tests: " + joined((List<?>) e.get("tests"), "-"));
      w.accept("- Code: " + joined((List<?>) e.get("code"), "-"));
    }
    Map<String, Object> measure = (Map<String, Object>) data.get("measure");
    w.accept("");
    w.accept("## Size Measure");
    w.accept("");
    w.accept("- Subtrees written: " + measure.get("subtrees") + " (the `affected` verdicts)");
    w.accept("- Sections written: " + measure.get("sections"));
    w.accept("- Documents written: " + joined((List<?>) measure.get("documents"), "none"));
    w.accept("- New documents: " + joined((List<?>) measure.get("newDocuments"), "none"));
    List<?> notes = (List<?>) data.get("notes");
    if (!notes.isEmpty()) {
      w.accept("");
      w.accept("## Notes");
      w.accept("");
      for (Object note : notes) {
        w.accept("- " + note);
      }
    }
    return b.toString();
  }

  private static String joined(List<?> l, String empty) {
    if (l.isEmpty()) {
      return empty;
    }
    List<String> s = new ArrayList<>();
    for (Object o : l) {
      s.add(String.valueOf(o));
    }
    return String.join(", ", s);
  }
}
