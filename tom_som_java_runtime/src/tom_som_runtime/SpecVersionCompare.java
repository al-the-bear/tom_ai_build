package tom_som_runtime;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.function.BiFunction;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Two versions of one TomSpecs document compared value by value ({@code
 * tom_specs_release_cycles.md} §RCY-MRK-RND; the change report format, {@code
 * tom_specs_change_report.md}).
 *
 * <p>{@link #compareSpecVersions} works per document and per section, never on the whole
 * document's text: content values, form fields by name, headlines, {@code codeSpec} and {@code
 * units}, list items matched by their section id, and embedded values (SOM §11.3 rule 7) by their
 * entries' item key. Every change is {@code added}, {@code removed} or {@code changed}. The round
 * end and the semantic diff ({@link SpecDiff}) build on its result.
 */
public final class SpecVersionCompare {
  private SpecVersionCompare() {}

  /** The item path of a list item: {@code <list>-<n>}. */
  private static final Pattern ITEM_PATH = Pattern.compile("^(.*)-([0-9]+)$");

  /** {@code value} read as {@code view} reads it ({@link SpecCompareView}). */
  public static String specCompareViewText(String value, SpecCompareView view) {
    if (view == SpecCompareView.RAW) {
      return value;
    }
    return value.contains("{") || value.contains(">")
        ? SpecReviewAnnotations.releaseCleanText(
            SpecReviewAnnotations.removeAnnotationBlocksText(value))
        : value;
  }

  /**
   * {@code value} as the round began: every inline mark rejected — the release's change marks and
   * the reviewers' proposals alike — and every comment, question and conflict block removed.
   */
  public static String specRoundOriginalText(String value) {
    return value.contains("{") || value.contains(">")
        ? SpecReviewAnnotations.applyInlineMarksText(
            SpecReviewAnnotations.removeAnnotationBlocksText(value), false)
        : value;
  }

  private static boolean isUnder(String path, String prefix) {
    return path.equals(prefix) || path.startsWith(prefix + "/");
  }

  /** {@link #compareSpecVersions(SpecDocument, SpecDocument, SpecModel, SpecCompareView)}, read as the release has it. */
  public static SpecVersionComparison compareSpecVersions(
      SpecDocument from, SpecDocument to, SpecModel model) {
    return compareSpecVersions(from, to, model, SpecCompareView.RELEASE);
  }

  /**
   * {@link #compareSpecVersions(SpecDocument, SpecDocument, SpecModel, SpecCompareView)}; {@code
   * schemas} is not needed to compare (taken for the signature the other runtimes share).
   */
  public static SpecVersionComparison compareSpecVersions(
      SpecDocument from,
      SpecDocument to,
      SpecModel model,
      SpecCompareView view,
      SpecSchemaResolver schemas) {
    return compareSpecVersions(from, to, model, view);
  }

  /**
   * {@code from} and {@code to}, two versions of one document, compared value by value: list items
   * matched by their section id (stored, else positional), then an unmatched item by its path; the
   * values of the items both hold and of every other section one by one; embedded values ({@code
   * model} given) as data by entry. {@code view} reads each text before it is compared; the change
   * keeps both texts as written. {@code model} may be null (items match by stored id and path only,
   * embedded values compare as text).
   */
  public static SpecVersionComparison compareSpecVersions(
      SpecDocument from, SpecDocument to, SpecModel model, SpecCompareView view) {
    ItemIds ids = new ItemIds(model);
    Map<String, String> inverse = new LinkedHashMap<>();
    Map<String, String> forward = new LinkedHashMap<>();
    Set<String> kept = new HashSet<>();
    List<String> added = new ArrayList<>();
    List<SpecVersionChange> changes = new ArrayList<>();

    List<String> lists = new ArrayList<>(to.listPaths());
    lists.sort(SpecVersionCompare::byDepth);
    for (String list : lists) {
      if (underAny(list, added)) {
        continue;
      }
      String oldList = renamedPath(inverse, list);
      List<String> oldItems = from.listItems(oldList);
      List<String> newItems = to.listItems(list);
      Map<String, String> byId = new HashMap<>();
      for (int i = 0; i < oldItems.size(); i++) {
        String id = ids.of(from, oldList, oldItems.get(i), i + 1);
        if (id != null) {
          byId.putIfAbsent(id, oldItems.get(i));
        }
      }
      Map<String, String> match = new HashMap<>();
      Set<String> claimed = new HashSet<>();
      for (int i = 0; i < newItems.size(); i++) {
        String id = ids.of(to, list, newItems.get(i), i + 1);
        String o = id == null ? null : byId.get(id);
        if (o != null && claimed.add(o)) {
          match.put(newItems.get(i), o);
        }
      }
      for (String item : newItems) {
        if (match.containsKey(item)) {
          continue;
        }
        String o = renamedPath(inverse, item);
        if (oldItems.contains(o) && claimed.add(o)) {
          match.put(item, o);
        }
      }
      List<String> common = new ArrayList<>();
      for (int i = 0; i < newItems.size(); i++) {
        String item = newItems.get(i);
        String o = match.get(item);
        if (o == null) {
          added.add(item);
          changes.add(
              new SpecVersionChange(
                  SpecVersionChangeKind.ADDED,
                  SpecVersionValueKind.ITEM,
                  item,
                  null,
                  null,
                  item,
                  ids.of(to, list, item, i + 1),
                  null,
                  null,
                  null));
          continue;
        }
        kept.add(o);
        common.add(item);
        if (!o.equals(item)) {
          inverse.put(item, o);
          forward.put(o, item);
        }
        String oldId = ids.of(from, oldList, o, oldItems.indexOf(o) + 1);
        String newId = ids.of(to, list, item, i + 1);
        if (!java.util.Objects.equals(oldId, newId)) {
          changes.add(
              new SpecVersionChange(
                  SpecVersionChangeKind.CHANGED,
                  SpecVersionValueKind.ITEM_ID,
                  item,
                  o,
                  null,
                  item,
                  newId,
                  oldId,
                  newId,
                  null));
        }
      }
      List<String> oldOrder = new ArrayList<>();
      for (String o : oldItems) {
        if (claimed.contains(o)) {
          oldOrder.add(o);
        }
      }
      List<String> newOrder = new ArrayList<>();
      for (String n : common) {
        newOrder.add(match.get(n));
      }
      if (!String.join("\u0000", oldOrder).equals(String.join("\u0000", newOrder))) {
        List<String> oldIds = new ArrayList<>();
        for (String o : oldOrder) {
          String id = ids.of(from, oldList, o, oldItems.indexOf(o) + 1);
          oldIds.add(id == null ? o : id);
        }
        List<String> newIds = new ArrayList<>();
        for (String n : common) {
          String id = ids.of(to, list, n, newItems.indexOf(n) + 1);
          newIds.add(id == null ? n : id);
        }
        changes.add(
            new SpecVersionChange(
                SpecVersionChangeKind.CHANGED,
                SpecVersionValueKind.ORDER,
                list,
                oldList,
                null,
                list,
                null,
                String.join(",", oldIds),
                String.join(",", newIds),
                null));
      }
    }

    Set<String> oldItemsAll = new HashSet<>();
    for (String l : from.listPaths()) {
      oldItemsAll.addAll(from.listItems(l));
    }
    java.util.function.Predicate<String> liveOld =
        old -> {
          String prefix = "";
          for (String s : old.split("/", -1)) {
            prefix = prefix.isEmpty() ? s : prefix + "/" + s;
            if (oldItemsAll.contains(prefix) && !kept.contains(prefix)) {
              return false;
            }
          }
          return true;
        };

    List<String> removedItems = new ArrayList<>();
    List<String> oldLists = new ArrayList<>(from.listPaths());
    oldLists.sort(SpecVersionCompare::byDepth);
    for (String list : oldLists) {
      if (!liveOld.test(list)) {
        continue;
      }
      List<String> items = from.listItems(list);
      for (int i = 0; i < items.size(); i++) {
        String item = items.get(i);
        if (kept.contains(item) || underAny(item, removedItems)) {
          continue;
        }
        removedItems.add(item);
        changes.add(
            new SpecVersionChange(
                SpecVersionChangeKind.REMOVED,
                SpecVersionValueKind.ITEM,
                item,
                item,
                null,
                item,
                ids.of(from, list, item, i + 1),
                null,
                null,
                null));
      }
    }

    Values values = new Values(model, view, changes);

    store(values, SpecVersionValueKind.CONTENT, to.contentPaths(), from.contentPaths(), null,
        SpecDocument::content, from, to, added, inverse, forward, liveOld);
    Set<String> formPaths = new LinkedHashSet<>(to.formPaths());
    for (String o : from.formPaths()) {
      if (liveOld.test(o)) {
        formPaths.add(renamedPath(forward, o));
      }
    }
    List<String[]> formFields = new ArrayList<>();
    for (String p : formPaths) {
      if (underAny(p, added)) {
        continue;
      }
      Set<String> names = new LinkedHashSet<>(to.formFieldNames(p));
      names.addAll(from.formFieldNames(renamedPath(inverse, p)));
      for (String f : names) {
        formFields.add(new String[] {p, f});
      }
    }
    formFields.sort(
        (x, y) -> {
          int c = x[0].compareTo(y[0]);
          return c != 0 ? c : x[1].compareTo(y[1]);
        });
    for (String[] pf : formFields) {
      String o = renamedPath(inverse, pf[0]);
      values.value(
          SpecVersionValueKind.FORM_FIELD,
          pf[0],
          pf[1],
          to.formField(pf[0], pf[1]),
          from.formField(o, pf[1]),
          o);
    }
    store(values, SpecVersionValueKind.HEADLINE, to.headlinePaths(), from.headlinePaths(),
        SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD, SpecDocument::headline, from, to, added,
        inverse, forward, liveOld);
    store(values, SpecVersionValueKind.CODE_SPEC, to.codeSpecPaths(), from.codeSpecPaths(),
        "@codeSpec", SpecDocument::codeSpec, from, to, added, inverse, forward, liveOld);
    store(values, SpecVersionValueKind.UNITS, to.unitsPaths(), from.unitsPaths(), "@units",
        SpecDocument::units, from, to, added, inverse, forward, liveOld);

    changes.sort(
        (x, y) -> {
          int c = x.path.compareTo(y.path);
          if (c != 0) {
            return c;
          }
          c = Integer.compare(x.what.ordinal(), y.what.ordinal());
          if (c != 0) {
            return c;
          }
          return (x.field == null ? "" : x.field).compareTo(y.field == null ? "" : y.field);
        });
    Map<String, String> renamed = new LinkedHashMap<>();
    for (String k : new TreeSet<>(forward.keySet())) {
      renamed.put(k, forward.get(k));
    }
    return new SpecVersionComparison(changes, renamed);
  }

  private static boolean underAny(String p, Collection<String> prefixes) {
    for (String a : prefixes) {
      if (isUnder(p, a)) {
        return true;
      }
    }
    return false;
  }

  private static void store(
      Values values,
      SpecVersionValueKind what,
      Collection<String> newPaths,
      Collection<String> oldPaths,
      String field,
      BiFunction<SpecDocument, String, String> read,
      SpecDocument from,
      SpecDocument to,
      List<String> added,
      Map<String, String> inverse,
      Map<String, String> forward,
      java.util.function.Predicate<String> liveOld) {
    Set<String> seen = new HashSet<>();
    for (String p : new TreeSet<>(newPaths)) {
      if (underAny(p, added)) {
        continue;
      }
      String o = renamedPath(inverse, p);
      seen.add(o);
      values.value(what, p, field, read.apply(to, p), read.apply(from, o), o);
    }
    for (String o : new TreeSet<>(oldPaths)) {
      if (seen.contains(o) || !liveOld.test(o)) {
        continue;
      }
      String p = renamedPath(forward, o);
      String now = read.apply(to, p);
      if (now != null && !now.isEmpty()) {
        continue;
      }
      values.value(what, p, field, null, read.apply(from, o), o);
    }
  }

  /** The value comparison of {@link #compareSpecVersions}. */
  private static final class Values {
    final SpecModel model;
    final SpecCompareView view;
    final List<SpecVersionChange> changes;
    final SpecReflection reflection;
    final Map<String, SpecEmbeddedContent> embeddedDefs = new HashMap<>();

    Values(SpecModel model, SpecCompareView view, List<SpecVersionChange> changes) {
      this.model = model;
      this.view = view;
      this.changes = changes;
      this.reflection = model == null ? null : new SpecReflection(model);
    }

    SpecEmbeddedContent embeddedAt(String p) {
      if (model == null) {
        return null;
      }
      if (!embeddedDefs.containsKey(p)) {
        embeddedDefs.put(p, SpecEmbedded.specEmbeddedContentAt(model, p));
      }
      return embeddedDefs.get(p);
    }

    void value(
        SpecVersionValueKind what, String p, String field, String a, String b, String old) {
      String na = a == null ? "" : a;
      String nb = b == null ? "" : b;
      boolean textual =
          what == SpecVersionValueKind.CONTENT
              || what == SpecVersionValueKind.FORM_FIELD
              || what == SpecVersionValueKind.HEADLINE;
      String va = textual ? specCompareViewText(na, view) : na;
      String vb = textual ? specCompareViewText(nb, view) : nb;
      SpecEmbeddedContent def = what == SpecVersionValueKind.CONTENT ? embeddedAt(p) : null;
      List<SpecEmbeddedChange> embedded = null;
      if (def != null && !va.isEmpty() && !vb.isEmpty()) {
        Object[] pa = readEmbedded(va);
        Object[] pb = readEmbedded(vb);
        if (pa != null && pb != null) {
          embedded = diffEmbeddedValues(pb[0], pa[0], def.itemKey);
          if (embedded.isEmpty()) {
            return;
          }
        }
      }
      if (embedded == null && va.equals(vb)) {
        return;
      }
      if (embedded == null
          && what != SpecVersionValueKind.HEADLINE
          && textual
          && reflection != null
          && SpecValueMarkdown.specValueIsMarkdown(reflection, p, field)
          && SpecValueMarkdown.specNormalizeValueMarkdown(va)
              .equals(SpecValueMarkdown.specNormalizeValueMarkdown(vb))) {
        return;
      }
      SpecVersionChangeKind kind =
          nb.isEmpty()
              ? SpecVersionChangeKind.ADDED
              : na.isEmpty() ? SpecVersionChangeKind.REMOVED : SpecVersionChangeKind.CHANGED;
      boolean removed = kind == SpecVersionChangeKind.REMOVED;
      String at = removed ? old : p;
      String section =
          what == SpecVersionValueKind.CONTENT || what == SpecVersionValueKind.FORM_FIELD
              ? SpecChangeMarks.specChangeSectionOf(at)
              : at;
      changes.add(
          new SpecVersionChange(
              kind,
              what,
              at,
              kind == SpecVersionChangeKind.ADDED ? null : old,
              field,
              section,
              null,
              nb.isEmpty() ? null : nb,
              na.isEmpty() ? null : na,
              embedded));
    }
  }

  /** {@link #diffEmbeddedValues(Object, Object, String)} without an item key. */
  public static List<SpecEmbeddedChange> diffEmbeddedValues(Object from, Object to) {
    return diffEmbeddedValues(from, to, null);
  }

  /**
   * Two embedded values (the JSON data model) compared as data: with {@code itemKey}, two lists
   * whose entries are matched by that key — an entry of one version only is added or removed
   * whole, a matched entry compared place by place — else the two values compared place by place
   * from the top. Entries come in the later version's order, then the removed ones in the earlier
   * version's; an entry without the key (or repeating one) is matched by its position among those.
   */
  public static List<SpecEmbeddedChange> diffEmbeddedValues(
      Object from, Object to, String itemKey) {
    List<SpecEmbeddedChange> out = new ArrayList<>();
    if (itemKey != null && from instanceof List && to instanceof List) {
      List<?> fl = (List<?>) from;
      List<?> tl = (List<?>) to;
      Map<String, Integer> oldByKey = new HashMap<>();
      List<Integer> oldKeyless = new ArrayList<>();
      for (int i = 0; i < fl.size(); i++) {
        String k = keyOf(fl.get(i), itemKey);
        if (k == null || oldByKey.containsKey(k)) {
          oldKeyless.add(i);
        } else {
          oldByKey.put(k, i);
        }
      }
      Set<Integer> matched = new HashSet<>();
      int keyless = 0;
      Set<String> newSeen = new HashSet<>();
      for (Object e : tl) {
        String k = keyOf(e, itemKey);
        Integer o;
        if (k != null && newSeen.add(k)) {
          o = oldByKey.get(k);
        } else {
          k = null;
          o = keyless < oldKeyless.size() ? oldKeyless.get(keyless) : null;
          keyless++;
        }
        if (o == null) {
          out.add(new SpecEmbeddedChange(SpecVersionChangeKind.ADDED, k, "", null, e));
          continue;
        }
        matched.add(o);
        diffPlace(fl.get(o), e, "", k, out);
      }
      for (int i = 0; i < fl.size(); i++) {
        if (matched.contains(i)) {
          continue;
        }
        out.add(
            new SpecEmbeddedChange(
                SpecVersionChangeKind.REMOVED, keyOf(fl.get(i), itemKey), "", fl.get(i), null));
      }
      return out;
    }
    diffPlace(from, to, "", null, out);
    return out;
  }

  private static String keyOf(Object e, String itemKey) {
    if (e instanceof Map && ((Map<?, ?>) e).containsKey(itemKey)) {
      return String.valueOf(((Map<?, ?>) e).get(itemKey));
    }
    return null;
  }

  private static void diffPlace(
      Object from, Object to, String pointer, String key, List<SpecEmbeddedChange> out) {
    if (from instanceof Map && to instanceof Map) {
      Map<?, ?> f = (Map<?, ?>) from;
      Map<?, ?> t = (Map<?, ?>) to;
      for (Map.Entry<?, ?> e : t.entrySet()) {
        String p = pointer + "/" + escapePointer(String.valueOf(e.getKey()));
        if (!f.containsKey(e.getKey())) {
          out.add(new SpecEmbeddedChange(SpecVersionChangeKind.ADDED, key, p, null, e.getValue()));
        } else {
          diffPlace(f.get(e.getKey()), e.getValue(), p, key, out);
        }
      }
      for (Map.Entry<?, ?> e : f.entrySet()) {
        if (t.containsKey(e.getKey())) {
          continue;
        }
        out.add(
            new SpecEmbeddedChange(
                SpecVersionChangeKind.REMOVED,
                key,
                pointer + "/" + escapePointer(String.valueOf(e.getKey())),
                e.getValue(),
                null));
      }
      return;
    }
    if (!embeddedValuesEqual(from, to)) {
      out.add(new SpecEmbeddedChange(SpecVersionChangeKind.CHANGED, key, pointer, from, to));
    }
  }

  /**
   * JSON equality of two embedded values: numbers by value, lists item by item, mappings by key
   * set and value (key order ignored).
   */
  public static boolean embeddedValuesEqual(Object a, Object b) {
    if (a instanceof Number && b instanceof Number) {
      return numbersEqual((Number) a, (Number) b);
    }
    if (a instanceof List && b instanceof List) {
      List<?> x = (List<?>) a;
      List<?> y = (List<?>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (int i = 0; i < x.size(); i++) {
        if (!embeddedValuesEqual(x.get(i), y.get(i))) {
          return false;
        }
      }
      return true;
    }
    if (a instanceof Map && b instanceof Map) {
      Map<?, ?> x = (Map<?, ?>) a;
      Map<?, ?> y = (Map<?, ?>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (Map.Entry<?, ?> e : x.entrySet()) {
        if (!y.containsKey(e.getKey()) || !embeddedValuesEqual(e.getValue(), y.get(e.getKey()))) {
          return false;
        }
      }
      return true;
    }
    return java.util.Objects.equals(a, b);
  }

  private static boolean numbersEqual(Number a, Number b) {
    try {
      return new BigDecimal(a.toString()).compareTo(new BigDecimal(b.toString())) == 0;
    } catch (NumberFormatException e) {
      return a.doubleValue() == b.doubleValue();
    }
  }

  private static String escapePointer(String key) {
    return key.replace("~", "~0").replace("/", "~1");
  }

  /** The embedded text read, wrapped, or null when it is rendition text or does not read. */
  private static Object[] readEmbedded(String text) {
    if (SpecEmbedded.isEmbeddedRenditionText(text)) {
      return null;
    }
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    return parsed.ok() ? new Object[] {parsed.value} : null;
  }

  /** {@code path} carried through {@code renamed} by its longest renamed prefix. */
  private static String renamedPath(Map<String, String> renamed, String path) {
    if (renamed.isEmpty()) {
      return path;
    }
    String best = null;
    for (String old : renamed.keySet()) {
      if (isUnder(path, old) && (best == null || old.length() > best.length())) {
        best = old;
      }
    }
    return best == null ? path : renamed.get(best) + path.substring(best.length());
  }

  private static int count(String s) {
    int n = 0;
    for (int i = 0; i < s.length(); i++) {
      if (s.charAt(i) == '/') {
        n++;
      }
    }
    return n;
  }

  private static int byDepth(String a, String b) {
    int d = count(a) - count(b);
    return d != 0 ? d : a.compareTo(b);
  }

  /**
   * The section id of the list item {@code itemPath} of {@code doc} (a document of {@code model}):
   * its stored id, else the one its list's pattern gives its position; null when the path names no
   * list item of the model.
   */
  public static String specListItemSectionId(SpecModel model, SpecDocument doc, String itemPath) {
    Matcher m = ITEM_PATH.matcher(itemPath);
    if (!m.matches()) {
      return null;
    }
    return new ItemIds(model).of(doc, m.group(1), itemPath, Integer.parseInt(m.group(2)));
  }

  /** The list an item path {@code <list>-<n>} belongs to, or null. */
  public static String specListOfItem(String itemPath) {
    Matcher m = ITEM_PATH.matcher(itemPath);
    return m.matches() ? m.group(1) : null;
  }

  /** The section ids of list items: stored, else positional by the list's pattern. */
  private static final class ItemIds {
    final SpecModel model;
    final SpecReflection refl;
    final Map<String, SomMetaTree> trees = new HashMap<>();
    final Map<String, SomMetaNode> nodes = new HashMap<>();

    ItemIds(SpecModel model) {
      this.model = model;
      this.refl = model == null ? null : new SpecReflection(model);
    }

    String of(SpecDocument doc, String list, String item, int position) {
      String stored = doc.itemSectionId(item);
      if (stored != null) {
        return stored;
      }
      SomMetaNode node = node(list);
      if (node == null) {
        return null;
      }
      String pattern = node.sectionIdPattern;
      if (pattern == null && node.elementNode != null) {
        pattern = node.elementNode.sectionIdPattern;
      }
      return SpecSectionId.effectiveListItemSectionId(
          null, pattern, position, node.memberName != null ? node.memberName : node.segment());
    }

    SomMetaNode node(String list) {
      if (nodes.containsKey(list)) {
        return nodes.get(list);
      }
      SomMetaNode n = null;
      if (model != null) {
        SpecRoot root = refl.rootForSegment(list.split("/", -1)[0]);
        if (root != null) {
          SomMetaTree tree =
              trees.computeIfAbsent(root.type, t -> SomMetaBridge.buildSomMetaTree(model, t));
          n = tree.byPath(list);
        }
      }
      nodes.put(list, n);
      return n;
    }
  }
}
