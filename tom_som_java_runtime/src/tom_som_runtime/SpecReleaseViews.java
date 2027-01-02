package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.function.BooleanSupplier;
import java.util.regex.Pattern;

/**
 * Release views and traces — a port of {@code spec_release_views.dart}: what a release's documents
 * say for that release, its notes, and the trace from a change item to its sections (the heading
 * change ids, {@code tom_specs_release_cycles.md} §RCY-MRK-HDG), CodeSpecs areas, code and tests.
 *
 * <ul>
 *   <li>{@link #releaseViewFeatures} and {@link #releaseView}: the documents filtered by the
 *       features ({@code FPE}) the release delivers — the items of other features marked as later
 *       (or deferred) or left out.
 *   <li>{@link #releaseNotes}: the change set, what was delivered, and the summary of the
 *       base-to-release diff ({@link SpecDiff}).
 *   <li>{@link #specTrace}: from a change item (or a section) to the sections whose heading change
 *       ids name it, the areas and IR documents they route to, the code citing them and the tests
 *       mapped to them, with the trace strip.
 * </ul>
 *
 * All are pure: reading the folders, routing the sections and writing the files are the caller's
 * ({@code tomspecs :spec-release-view}, {@code :spec-release-notes}, {@code :spec-trace}). The IR
 * document of an area is {@link SpecImpactSet#codeSpecsIrDocument}.
 */
public final class SpecReleaseViews {
  private SpecReleaseViews() {}

  /** The change item statuses whose features a release does not deliver. */
  public static final List<String> RELEASE_VIEW_EXCLUDED_STATUSES = List.of("dropped", "moved");

  /** The columns of the trace strip, in order. */
  public static final List<String> TRACE_STRIP_COLUMNS =
      List.of("specified", "codeSpecs", "test", "implemented", "verified");

  private static final Pattern DIGITS_THEN_END = Pattern.compile("^[0-9]+(/|$)");
  private static final Pattern ITEM_END = Pattern.compile("-\\d+$");

  /** Whether {@code path} is {@code at} or below it; below a list are its items and what they hold. */
  private static boolean atOrBelow(String path, String at) {
    if (path.equals(at) || path.startsWith(at + "/")) {
      return true;
    }
    if (!path.startsWith(at + "-")) {
      return false;
    }
    return DIGITS_THEN_END.matcher(path.substring(at.length() + 1)).find();
  }

  private static List<String> split(String v) {
    List<String> out = new ArrayList<>();
    for (String s : (v == null ? "" : v).split(",", -1)) {
      if (!s.trim().isEmpty()) {
        out.add(s.trim());
      }
    }
    return out;
  }

  private static String last(String path) {
    return path.substring(path.lastIndexOf('/') + 1);
  }

  /** Every list item of {@code doc} with its id, in path order: {@code [path, id]}. */
  private static List<String[]> items(SpecDocument doc) {
    List<String[]> out = new ArrayList<>();
    List<String> lists = new ArrayList<>(doc.listPaths());
    lists.sort(SpecMajorBaseline::byDocumentOrder);
    for (String list : lists) {
      for (String item : doc.listItems(list)) {
        out.add(new String[] {item, SpecMajorBaseline.specItemIdOf(doc, item)});
      }
    }
    out.sort((a, b) -> SpecMajorBaseline.byDocumentOrder(a[0], b[0]));
    return out;
  }

  // --- the release view ----------------------------------------------------------

  /**
   * The features {@code release} delivers: those its change items link (an item {@code dropped} or
   * {@code moved} delivers none), and for an initial development also the features the stages it
   * targets include (a stage's {@code includedFeatures} in the release's Blueprint copy).
   */
  public static List<String> releaseViewFeatures(SpecRelease release) {
    Set<String> out = new LinkedHashSet<>();
    Set<String> stages = new LinkedHashSet<>();
    for (SpecChangeItem i : release.changeItems) {
      if (RELEASE_VIEW_EXCLUDED_STATUSES.contains(i.status)) {
        continue;
      }
      out.addAll(i.features);
      stages.addAll(i.stages);
    }
    SpecDocument blueprint = release.blueprint();
    if ("initial".equals(release.release.kind) && blueprint != null) {
      for (String[] e : items(blueprint)) {
        if (!stages.contains(e[1])) {
          continue;
        }
        for (String form : blueprint.formPaths()) {
          if (!atOrBelow(form, e[0])) {
            continue;
          }
          out.addAll(split(blueprint.formField(form, "includedFeatures")));
        }
      }
    }
    List<String> sorted = new ArrayList<>(out);
    sorted.sort(null);
    return sorted;
  }

  /**
   * The features an item belongs to: its own id when it is an entry of the feature register, else
   * the features its form names in {@code featureId}.
   */
  private static List<String> featuresOf(SpecDocument doc, String item, String id) {
    if (last(item).startsWith("FPE-")) {
      return List.of(id);
    }
    return split(doc.formField(item + "/content", "featureId"));
  }

  /** The deferred features of {@code documents}. */
  private static Set<String> deferredFeatures(Map<String, SpecDocument> documents) {
    Set<String> out = new LinkedHashSet<>();
    for (SpecDocument doc : documents.values()) {
      for (String[] e : items(doc)) {
        if (!last(e[0]).startsWith("FPE-")) {
          continue;
        }
        for (String form : doc.formPaths()) {
          String v = doc.formField(form, "prioritizationStatus");
          if (atOrBelow(form, e[0]) && (v == null ? "" : v).trim().equals("Deferred")) {
            out.add(e[1]);
          }
        }
      }
    }
    return out;
  }

  /** {@code doc} cut to the values at or below {@code path} (and the lists on the way). */
  @SuppressWarnings("unchecked")
  private static SpecDocument restrict(SpecDocument doc, String path) {
    Map<String, Object> json = doc.toJson();
    Map<String, Object> out = new LinkedHashMap<>();
    for (Map.Entry<String, Object> e : json.entrySet()) {
      if (e.getKey().equals("lists")) {
        Map<String, Object> lists = new LinkedHashMap<>();
        Map<?, ?> src = e.getValue() instanceof Map ? (Map<?, ?>) e.getValue() : Map.of();
        for (Map.Entry<?, ?> l : src.entrySet()) {
          String key = String.valueOf(l.getKey());
          Map<String, Object> spec = (Map<String, Object>) l.getValue();
          if (atOrBelow(key, path)) {
            lists.put(key, spec);
          } else if (path.startsWith(key + "-")) {
            List<Object> keptItems = new ArrayList<>();
            for (Object i : (List<Object>) spec.get("items")) {
              if (atOrBelow(path, String.valueOf(i))) {
                keptItems.add(i);
              }
            }
            if (keptItems.isEmpty()) {
              continue;
            }
            Map<String, Object> copy = new LinkedHashMap<>(spec);
            copy.put("items", keptItems);
            if (spec.get("ids") instanceof Map) {
              Map<String, Object> ids = new LinkedHashMap<>();
              for (Map.Entry<?, ?> x : ((Map<?, ?>) spec.get("ids")).entrySet()) {
                if (keptItems.contains(x.getKey())) {
                  ids.put(String.valueOf(x.getKey()), x.getValue());
                }
              }
              copy.put("ids", ids);
            }
            lists.put(key, copy);
          }
        }
        out.put("lists", lists);
      } else if (e.getValue() instanceof Map) {
        Map<String, Object> filtered = new LinkedHashMap<>();
        for (Map.Entry<?, ?> x : ((Map<?, ?>) e.getValue()).entrySet()) {
          if (atOrBelow(String.valueOf(x.getKey()), path)) {
            filtered.put(String.valueOf(x.getKey()), x.getValue());
          }
        }
        out.put(e.getKey(), filtered);
      } else {
        out.put(e.getKey(), e.getValue());
      }
    }
    SpecDocument r = new SpecDocument();
    r.loadJson(out);
    return r;
  }

  /**
   * The view of {@code documents} (by name) for a release delivering {@code features}: every item
   * that belongs to features is judged — {@code release} when one of its features is delivered,
   * else {@code deferred} when all of them are deferred, else {@code later}. With {@link
   * SpecReleaseViewLater#MARKED} a later or deferred item keeps its place and its headline gets
   * {@code  (later)} / {@code  (deferred)}; with {@code OMITTED} it is removed. {@code path} (may be
   * null) restricts the view to that subtree (a document whose values hold none of it is left
   * out). The documents given are not changed.
   */
  public static SpecReleaseView releaseView(
      Map<String, SpecDocument> documents,
      List<String> features,
      SpecReleaseViewLater later,
      String path) {
    SpecReleaseViewLater how = later == null ? SpecReleaseViewLater.MARKED : later;
    Set<String> delivered = new LinkedHashSet<>(features);
    Set<String> deferred = deferredFeatures(documents);
    List<SpecReleaseViewItem> items = new ArrayList<>();
    Map<String, SpecDocument> out = new LinkedHashMap<>();
    List<String> names = new ArrayList<>(documents.keySet());
    names.sort(null);
    for (String name : names) {
      SpecDocument doc = new SpecDocument();
      doc.loadJson(documents.get(name).toJson());
      if (path != null) {
        if (!doc.hasValuesUnder(path)) {
          continue;
        }
        doc = restrict(doc, path);
      }
      List<String> judgedPaths = new ArrayList<>();
      List<SpecReleaseViewState> judgedStates = new ArrayList<>();
      for (String[] e : items(doc)) {
        List<String> fs = featuresOf(doc, e[0], e[1]);
        if (fs.isEmpty()) {
          continue;
        }
        boolean any = false;
        boolean all = true;
        for (String f : fs) {
          any |= delivered.contains(f);
          all &= deferred.contains(f);
        }
        SpecReleaseViewState state =
            any
                ? SpecReleaseViewState.RELEASE
                : all ? SpecReleaseViewState.DEFERRED : SpecReleaseViewState.LATER;
        items.add(new SpecReleaseViewItem(name, e[0], e[1], fs, state));
        judgedPaths.add(e[0]);
        judgedStates.add(state);
      }
      // Deepest first, so a removed outer item does not take an inner one's path with it
      // before it is judged.
      for (int k = judgedPaths.size() - 1; k >= 0; k--) {
        String item = judgedPaths.get(k);
        SpecReleaseViewState state = judgedStates.get(k);
        if (state == SpecReleaseViewState.RELEASE) {
          continue;
        }
        if (how == SpecReleaseViewLater.OMITTED) {
          if (doc.listItems(listOf(item)).contains(item)) {
            doc.removeListItem(item);
          }
        } else {
          String h = doc.headline(item);
          doc.setHeadline(
              item,
              (h == null || h.isEmpty() ? SpecMajorBaseline.specItemIdOf(doc, item) : h)
                  + " (" + state.value + ")");
        }
      }
      out.put(name, doc);
    }
    List<String> f = new ArrayList<>(delivered);
    f.sort(null);
    List<String> d = new ArrayList<>(deferred);
    d.sort(null);
    return new SpecReleaseView(f, d, how, path, items, out);
  }

  private static String listOf(String item) {
    return ITEM_END.matcher(item).replaceFirst("");
  }

  // --- the release notes ------------------------------------------------------------

  /**
   * The notes of {@code release}: its change set (title, category, status); once it is released,
   * what its delivery record says was delivered and what not; and, given {@code diff} (the
   * base-to-release {@link SpecDiff}; may be null), per document the changes counted by kind and
   * the sections changed. An initial development has no base: the notes list the change set only.
   */
  public static SpecReleaseNotes releaseNotes(SpecRelease release, SpecDiff diff) {
    SpecReleasePart part = release.release;
    boolean released = "released".equals(part.status);
    Map<String, Boolean> record = new HashMap<>();
    for (SpecDeliveredItem d : release.deliveryRecord.items) {
      if (d.changeItem != null) {
        record.put(d.changeItem, d.delivered);
      }
    }
    List<SpecReleaseNoteItem> items = new ArrayList<>();
    for (SpecChangeItem i : release.changeItems) {
      Boolean v = record.get(i.id);
      items.add(
          new SpecReleaseNoteItem(
              i.id, i.title, i.category, i.status, released ? (v == null ? Boolean.FALSE : v) : null));
    }
    List<SpecReleaseNoteDocument> docs = null;
    if (diff != null && !"initial".equals(part.kind)) {
      docs = new ArrayList<>();
      for (SpecDiffDocument d : diff.documents) {
        Map<String, Integer> counts = new LinkedHashMap<>();
        for (SpecDiffChangeKind k : SpecDiffChangeKind.values()) {
          int n = 0;
          for (SpecDiffChange c : d.changes) {
            if (c.kind == k) {
              n++;
            }
          }
          counts.put(k.value, n);
        }
        Set<String> sections = new LinkedHashSet<>();
        for (SpecDiffChange c : d.changes) {
          sections.add(c.section);
        }
        docs.add(new SpecReleaseNoteDocument(d.document, d.root, counts, new ArrayList<>(sections)));
      }
    }
    return new SpecReleaseNotes(
        part.product, part.version, part.kind, part.status, part.base, items, released, docs);
  }

  // --- the trace --------------------------------------------------------------------

  /**
   * The trace of {@code item} (a change item, {@code CHI-ITEM-<n>} or a taken-in item's qualified
   * {@code <version>:CHI-ITEM-<n>}) or of {@code section} (a document path) over {@code documents}
   * (by name): the sections whose heading change ids name the item (from a section: the section
   * itself, its items being the change ids of its heading and of the headings below it), and over
   * them the areas {@code routes} routes them to, the areas of the {@code extracts} at or below
   * them, the declarations of {@code backlinks} ({@code codespecs-backlinks}) citing them, the
   * {@code tests} mapped to them, and the trace strip: {@code specified}, {@code codeSpecs}, {@code
   * test}, {@code implemented}, {@code verified} (every mapped test passed in {@code runs}; for a
   * category F item of {@code changeItems}, red-green evidence). A column whose input is null is
   * {@code notAvailable}; {@code phase} (may be null) makes the columns of later phases {@code
   * notApplicable}.
   *
   * @throws IllegalArgumentException unless exactly one of {@code item} and {@code section} is
   *     given
   */
  public static SpecTrace specTrace(
      Map<String, SpecDocument> documents,
      String item,
      String section,
      List<SpecChangeItem> changeItems,
      List<SpecTraceRoute> routes,
      List<SpecTraceExtractEntry> extracts,
      Map<String, Object> backlinks,
      List<SpecImpactTestMapping> tests,
      List<SpecTraceRun> runs,
      Integer phase) {
    if ((item == null) == (section == null)) {
      throw new IllegalArgumentException("give either item or section");
    }
    List<SpecTraceSection> sections = new ArrayList<>();
    Set<String> items = new LinkedHashSet<>();
    List<String> names = new ArrayList<>(documents.keySet());
    names.sort(null);
    for (String name : names) {
      SpecDocument doc = documents.get(name);
      List<String> paths = new ArrayList<>(doc.changesPaths());
      paths.sort(SpecMajorBaseline::byDocumentOrder);
      if (item != null) {
        for (String p : paths) {
          List<String> ids = orEmpty(doc.changes(p));
          if (!ids.contains(item)) {
            continue;
          }
          sections.add(section(doc, name, p, ids));
          items.add(item);
        }
      } else {
        boolean hit = doc.hasValuesUnder(section);
        if (!hit) {
          for (String p : paths) {
            if (atOrBelow(p, section)) {
              hit = true;
              break;
            }
          }
        }
        if (hit) {
          sections.add(section(doc, name, section, orEmpty(doc.changes(section))));
          for (String p : paths) {
            if (atOrBelow(p, section)) {
              items.addAll(orEmpty(doc.changes(p)));
            }
          }
        }
      }
    }
    List<String> at = new ArrayList<>();
    for (SpecTraceSection s : sections) {
      at.add(s.path);
    }
    java.util.function.Predicate<String> reached =
        p -> {
          for (String a : at) {
            if (atOrBelow(p, a)) {
              return true;
            }
          }
          return false;
        };

    // The ids at or below the sections: their own, their items', extracts'.
    Set<String> ids = new LinkedHashSet<>();
    for (SpecTraceSection s : sections) {
      ids.add(s.sectionId);
    }
    for (SpecTraceSection s : sections) {
      for (String[] e : items(documents.get(s.document))) {
        if (atOrBelow(e[0], s.path)) {
          ids.add(e[1]);
        }
      }
    }
    List<SpecTraceExtractEntry> entries = null;
    if (extracts != null) {
      entries = new ArrayList<>();
      for (SpecTraceExtractEntry e : extracts) {
        if (reached.test(e.path)) {
          entries.add(e);
        }
      }
      for (SpecTraceExtractEntry e : entries) {
        ids.add(e.sectionId);
      }
    }

    List<SpecTraceRoute> areas = null;
    if (routes != null) {
      List<SpecTraceRoute> hit = new ArrayList<>();
      for (SpecTraceRoute r : routes) {
        if (reached.test(r.path)) {
          hit.add(r);
        }
      }
      areas = unique(hit);
    }
    List<String> extractAreas = null;
    if (entries != null) {
      Set<String> as = new TreeSet<>();
      for (SpecTraceExtractEntry e : entries) {
        as.add(e.area);
      }
      extractAreas = new ArrayList<>(as);
    }
    List<String> code = null;
    if (backlinks != null) {
      code = new ArrayList<>();
      for (SpecImpactTestMapping m : SpecMajorBaseline.testMappingsOfBacklinks(backlinks)) {
        if (!Collections.disjoint(m.sections, ids)) {
          code.add(m.test);
        }
      }
    }
    List<String> mapped = null;
    if (tests != null) {
      mapped = new ArrayList<>();
      for (SpecImpactTestMapping t : tests) {
        for (String s : t.sections) {
          if (ids.contains(s) || reached.test(s)) {
            mapped.add(t.test);
            break;
          }
        }
      }
    }

    SpecChangeItemRef own = item == null ? null : SpecChangeItemRef.parse(item);
    SpecChangeItem changeItem = null;
    if (own != null && !own.qualified() && changeItems != null) {
      for (SpecChangeItem i : changeItems) {
        if (i.id.equals(own.id)) {
          changeItem = i;
          break;
        }
      }
    }
    boolean defect = changeItem != null && "fDefect".equals(changeItem.category);
    boolean redGreen = false;
    if (defect) {
      List<SpecEvidenceRun> evidence =
          changeItem.defect == null ? List.of() : changeItem.defect.evidence;
      boolean baseFail = false;
      boolean releasePass = false;
      for (SpecEvidenceRun e : evidence) {
        baseFail |= "base".equals(e.side) && "fail".equals(e.result);
        releasePass |= "release".equals(e.side) && "pass".equals(e.result);
      }
      redGreen = baseFail && releasePass;
    }

    Map<String, SpecTraceState> strip = new LinkedHashMap<>();
    strip.put("specified", yesNo(!sections.isEmpty()));
    final List<SpecTraceExtractEntry> fe = entries;
    final List<String> fm = mapped;
    final List<String> fc = code;
    strip.put("codeSpecs", gated(phase, 4, fe, () -> !fe.isEmpty()));
    strip.put("test", gated(phase, 5, fm, () -> !fm.isEmpty()));
    strip.put("implemented", gated(phase, 6, fc, () -> !fc.isEmpty()));
    strip.put("verified", verified(phase, redGreen, defect, runs, mapped));

    List<String> sortedItems = new ArrayList<>(items);
    sortedItems.sort(null);
    return new SpecTrace(
        item, section, sections, sortedItems, areas, extractAreas, code, mapped, strip);
  }

  private static List<String> orEmpty(List<String> v) {
    return v == null ? List.of() : v;
  }

  private static SpecTraceState yesNo(boolean b) {
    return b ? SpecTraceState.YES : SpecTraceState.NO;
  }

  private static SpecTraceState gated(
      Integer phase, int from, Object input, BooleanSupplier holds) {
    if (phase != null && phase < from) {
      return SpecTraceState.NOT_APPLICABLE;
    }
    if (input == null) {
      return SpecTraceState.NOT_AVAILABLE;
    }
    return yesNo(holds.getAsBoolean());
  }

  private static SpecTraceState verified(
      Integer phase,
      boolean redGreen,
      boolean defect,
      List<SpecTraceRun> runs,
      List<String> mapped) {
    if (phase != null && phase < 6) {
      return SpecTraceState.NOT_APPLICABLE;
    }
    if (redGreen) {
      return SpecTraceState.YES;
    }
    if (runs == null || mapped == null) {
      return defect ? SpecTraceState.NO : SpecTraceState.NOT_AVAILABLE;
    }
    if (mapped.isEmpty()) {
      return SpecTraceState.NO;
    }
    Map<String, String> result = new HashMap<>();
    for (SpecTraceRun r : runs) {
      result.put(r.test, r.result);
    }
    for (String t : mapped) {
      if (!"pass".equals(result.get(t))) {
        return SpecTraceState.NO;
      }
    }
    return SpecTraceState.YES;
  }

  private static SpecTraceSection section(
      SpecDocument doc, String name, String path, List<String> ids) {
    return new SpecTraceSection(
        name,
        path,
        ITEM_END.matcher(path).find() ? SpecMajorBaseline.specItemIdOf(doc, path) : last(path),
        doc.headline(path),
        ids);
  }

  private static List<SpecTraceRoute> unique(List<SpecTraceRoute> routes) {
    Set<String> seen = new LinkedHashSet<>();
    List<SpecTraceRoute> out = new ArrayList<>();
    for (SpecTraceRoute r : routes) {
      if (seen.add(r.area + " " + r.irDocument)) {
        out.add(r);
      }
    }
    out.sort((a, b) -> a.area.compareTo(b.area));
    return out;
  }
}
