package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Pattern;

/**
 * The cross-product check over shared sections ({@code tom_specs_model_rules.md} §9.7.1, {@code
 * tom_specs_release_cycles.md} §RCY-SYN-CHK): two products that share an interface each hold it
 * in their own specification, declared one interface by an entry of each side's shared sections
 * register ({@code SHSEC}).
 *
 * <p>{@link #syncCheck} is pure: it takes both sides' document sets and the agreed versions as
 * data and answers one verdict per shared section. Reading the release folders and the agreed
 * extracts, and writing the agreed versions, are the caller's ({@code tomspecs :spec-sync-check},
 * {@code :spec-sync-agree}).
 */
public final class SpecSyncCheck {
  private SpecSyncCheck() {}

  /** The verdicts that are no difference: a result is clean when every section has one. */
  public static final List<SpecSyncVerdict> SYNC_CLEAN_VERDICTS =
      List.of(SpecSyncVerdict.EQUAL, SpecSyncVerdict.NOT_COMPARABLE);

  /** The section id of the Solution Blueprint's root, which holds the register. */
  public static final String BLUEPRINT_SECTION_ID = "SBP";

  /** The section id of the shared sections register's list. */
  public static final String SHARED_SECTIONS_LIST_ID = "SHSEC-SHAR-LST";

  private static String[] segments(String path) {
    return path.split("/", -1);
  }

  private static String last(String path) {
    String[] s = segments(path);
    return s[s.length - 1];
  }

  /**
   * The shared sections register of {@code set}: every entry of every {@code SHSEC-SHAR-LST} list
   * of its documents (the Blueprint first), each id once, in list order.
   */
  public static List<SpecSharedSection> sharedSectionsOf(SpecDocumentSet set) {
    List<SpecSharedSection> out = new ArrayList<>();
    Set<String> seen = new HashSet<>();
    String blueprint = set.nameOf(BLUEPRINT_SECTION_ID);
    List<String> names = new ArrayList<>();
    if (blueprint != null) {
      names.add(blueprint);
    }
    for (String n : set.names()) {
      if (!n.equals(blueprint)) {
        names.add(n);
      }
    }
    for (String name : names) {
      SpecDocument doc = set.get(name);
      List<String> lists = new ArrayList<>();
      for (String l : doc.listPaths()) {
        if (last(l).equals(SHARED_SECTIONS_LIST_ID)) {
          lists.add(l);
        }
      }
      Collections.sort(lists);
      for (String list : lists) {
        List<String> items = doc.listItems(list);
        for (int i = 0; i < items.size(); i++) {
          String item = items.get(i);
          String id =
              SpecSectionId.effectiveListItemSectionId(
                  doc.itemSectionId(item), "SHSEC-SHAR-xxx", i + 1, "sharedSections");
          if (!seen.add(id)) {
            continue;
          }
          String relation = f(doc, item, "relation");
          out.add(
              new SpecSharedSection(
                  item,
                  id,
                  doc.headline(item),
                  f(doc, item, "localSection"),
                  f(doc, item, "partnerProduct"),
                  f(doc, item, "partnerSection"),
                  f(doc, item, "role"),
                  relation == null ? "equal" : relation,
                  f(doc, item, "agreedVersion")));
        }
      }
    }
    return out;
  }

  private static String f(SpecDocument doc, String item, String field) {
    String v = doc.formField(item + "/content", field);
    if (v == null) {
      return null;
    }
    v = v.strip();
    return v.isEmpty() ? null : v;
  }

  /** {@link #syncCheck(SpecSyncSide, SpecSyncSide, String, Map, List)} without agreed versions, every section. */
  public static SpecSyncResult syncCheck(
      SpecSyncSide ours, SpecSyncSide partner, String partnerProduct) {
    return syncCheck(ours, partner, partnerProduct, Map.of(), null);
  }

  /**
   * Checks the shared sections {@code ours} declares with {@code partnerProduct} against the
   * partner's copies ({@code partner}; null: not given or not readable) and the agreed versions
   * ({@code agreed}, by our register entry's id): each of our entries paired with the partner's
   * entry naming our product with the two paths crossed (one provider, one consumer); the two
   * copies compared value by value under each section (list items by stored section id, derived
   * places left out, texts as the release has them; under {@code subset} our copy contained in
   * the partner's); with an agreed version each copy compared with it. {@code only} (or null)
   * keeps only those of our entries, and leaves out the partner's unpaired ones.
   */
  public static SpecSyncResult syncCheck(
      SpecSyncSide ours,
      SpecSyncSide partner,
      String partnerProduct,
      Map<String, SpecSyncAgreed> agreed,
      List<String> only) {
    if (agreed == null) {
      agreed = Map.of();
    }
    List<SpecSharedSection> mine = new ArrayList<>();
    for (SpecSharedSection e : sharedSectionsOf(ours.set)) {
      if (Objects.equals(e.partnerProduct, partnerProduct)
          && (only == null || only.contains(e.id))) {
        mine.add(e);
      }
    }
    List<SpecSyncSectionResult> sections = new ArrayList<>();
    if (partner == null) {
      for (SpecSharedSection e : mine) {
        sections.add(
            new SpecSyncSectionResult(
                e.id,
                "ours",
                e.localSection,
                e.partnerSection,
                e.relation,
                e.role,
                SpecSyncVerdict.PARTNER_UNAVAILABLE,
                "the documents of " + partnerProduct + " were not given or are not readable",
                null,
                null,
                null,
                null,
                agreed.containsKey(e.id)));
      }
      return new SpecSyncResult(ours.product, partnerProduct, false, sections);
    }
    List<SpecSharedSection> theirs = new ArrayList<>();
    for (SpecSharedSection e : sharedSectionsOf(partner.set)) {
      if (Objects.equals(e.partnerProduct, ours.product)) {
        theirs.add(e);
      }
    }
    Set<String> paired = new HashSet<>();
    for (SpecSharedSection e : mine) {
      SpecSharedSection match = null;
      for (SpecSharedSection t : theirs) {
        if (!paired.contains(t.id)
            && samePlace(partner.set, t.localSection, e.partnerSection)
            && samePlace(ours.set, t.partnerSection, e.localSection)) {
          match = t;
          break;
        }
      }
      if (match != null) {
        paired.add(match.id);
      }
      sections.add(check(ours, partner, e, match, agreed.get(e.id)));
    }
    if (only == null) {
      for (SpecSharedSection t : theirs) {
        if (paired.contains(t.id)) {
          continue;
        }
        sections.add(
            new SpecSyncSectionResult(
                t.id,
                "partner",
                t.partnerSection,
                t.localSection,
                t.relation,
                otherRole(t.role),
                SpecSyncVerdict.ONE_SIDED,
                partnerProduct
                    + " declares "
                    + t.id
                    + "; "
                    + ours.product
                    + " declares no share of "
                    + (t.partnerSection == null ? "(no path)" : t.partnerSection)
                    + " with it",
                null,
                null,
                null,
                null,
                false));
      }
    }
    return new SpecSyncResult(ours.product, partnerProduct, true, sections);
  }

  private static String otherRole(String role) {
    if ("provider".equals(role)) {
      return "consumer";
    }
    if ("consumer".equals(role)) {
      return "provider";
    }
    return null;
  }

  private static SpecSyncSectionResult result(
      SpecSharedSection e,
      SpecSyncAgreed agreed,
      SpecSyncVerdict verdict,
      String reason,
      List<SpecSyncDiffEntry> entries,
      List<String> notComparable,
      List<String> ourItems,
      List<String> partnerItems) {
    return new SpecSyncSectionResult(
        e.id,
        "ours",
        e.localSection,
        e.partnerSection,
        e.relation,
        e.role,
        verdict,
        reason,
        entries,
        notComparable,
        ourItems,
        partnerItems,
        agreed != null);
  }

  private static SpecSyncSectionResult check(
      SpecSyncSide ours,
      SpecSyncSide partner,
      SpecSharedSection e,
      SpecSharedSection match,
      SpecSyncAgreed agreed) {
    if (match == null) {
      return result(
          e,
          agreed,
          SpecSyncVerdict.ONE_SIDED,
          partner.product
              + " declares no share of "
              + (e.partnerSection == null ? "(no path)" : e.partnerSection)
              + " with "
              + ours.product,
          null,
          null,
          null,
          null);
    }
    Set<String> roles = new HashSet<>();
    roles.add(e.role);
    roles.add(match.role);
    if (roles.size() != 2 || !roles.contains("provider") || !roles.contains("consumer")) {
      return result(
          e,
          agreed,
          SpecSyncVerdict.ONE_SIDED,
          "the two declarations do not pair a provider with a consumer ("
              + (e.role == null ? "-" : e.role)
              + ", "
              + (match.role == null ? "-" : match.role)
              + "): each consumer is checked against the provider only",
          null,
          null,
          null,
          null);
    }
    SpecResolvedSection ourAt = resolveSharedSection(ours.set, e.localSection);
    SpecResolvedSection theirAt = resolveSharedSection(partner.set, e.partnerSection);
    if (ourAt == null) {
      return result(
          e,
          agreed,
          SpecSyncVerdict.ONE_SIDED,
          (e.localSection == null ? "(no path)" : e.localSection)
              + " holds nothing in "
              + ours.product,
          null,
          null,
          null,
          null);
    }
    if (theirAt == null) {
      return result(
          e,
          agreed,
          SpecSyncVerdict.ONE_SIDED,
          (e.partnerSection == null ? "(no path)" : e.partnerSection)
              + " holds nothing in "
              + partner.product,
          null,
          null,
          null,
          null);
    }
    SpecDocument ourDoc = ours.set.get(ourAt.document);
    SpecDocument theirDoc = partner.set.get(theirAt.document);
    Map<String, String> o = sharedSectionValues(ours.model(), ourDoc, ourAt.path);
    Map<String, String> t = sharedSectionValues(partner.model(), theirDoc, theirAt.path);
    List<String> ourItems = changeItems(ourDoc, ourAt.path);
    List<String> partnerItems = changeItems(theirDoc, theirAt.path);
    boolean subset = "subset".equals(e.relation);

    Set<String> notComparable = new HashSet<>();
    comparableOnly(o, partner.model(), theirAt.path, notComparable);
    comparableOnly(t, ours.model(), ourAt.path, notComparable);
    Map<String, String> a = null;
    if (agreed != null) {
      a =
          sharedSectionValues(
              agreed.model != null ? agreed.model : ours.model(), agreed.document, agreed.path);
      for (String key : new ArrayList<>(a.keySet())) {
        if (!placeExists(ours.model(), ourAt.path, key)
            || !placeExists(partner.model(), theirAt.path, key)) {
          notComparable.add(key);
          a.remove(key);
        }
      }
    }
    List<String> nc = new ArrayList<>(new TreeSet<>(notComparable));

    List<SpecSyncDiffEntry> entries;
    SpecSyncVerdict verdict;
    if (a == null) {
      entries = diff(o, t, subset);
      verdict =
          entries.isEmpty()
              ? (nc.isEmpty() ? SpecSyncVerdict.EQUAL : SpecSyncVerdict.NOT_COMPARABLE)
              : SpecSyncVerdict.CONFLICT;
    } else {
      List<SpecSyncDiffEntry> here = diff(a, o, false);
      List<SpecSyncDiffEntry> there = diff(a, t, subset);
      if (here.isEmpty() && there.isEmpty()) {
        entries = List.of();
        verdict = nc.isEmpty() ? SpecSyncVerdict.EQUAL : SpecSyncVerdict.NOT_COMPARABLE;
      } else if (there.isEmpty()) {
        entries = here;
        verdict = SpecSyncVerdict.CHANGED_HERE;
      } else if (here.isEmpty()) {
        entries = there;
        verdict = SpecSyncVerdict.CHANGED_THERE;
      } else {
        List<SpecSyncDiffEntry> between = diff(o, t, subset);
        entries = between;
        verdict =
            between.isEmpty()
                ? (nc.isEmpty() ? SpecSyncVerdict.EQUAL : SpecSyncVerdict.NOT_COMPARABLE)
                : SpecSyncVerdict.CONFLICT;
      }
    }
    return result(
        e,
        agreed,
        verdict,
        verdict == SpecSyncVerdict.NOT_COMPARABLE
            ? "places one model version has only: " + String.join(", ", nc)
            : null,
        entries,
        nc,
        ourItems,
        partnerItems);
  }

  private static void comparableOnly(
      Map<String, String> side, SpecModel other, String otherSection, Set<String> notComparable) {
    for (String key : new ArrayList<>(side.keySet())) {
      if (!placeExists(other, otherSection, key)) {
        notComparable.add(key);
        side.remove(key);
      }
    }
  }

  /** The differences of {@code to} from {@code from}, sorted by place. */
  private static List<SpecSyncDiffEntry> diff(
      Map<String, String> from, Map<String, String> to, boolean subset) {
    Set<String> keys = new TreeSet<>(from.keySet());
    if (!subset) {
      keys.addAll(to.keySet());
    }
    List<SpecSyncDiffEntry> out = new ArrayList<>();
    for (String k : keys) {
      String x = from.get(k);
      String y = to.get(k);
      if (!Objects.equals(x, y)) {
        out.add(new SpecSyncDiffEntry(k, x, y));
      }
    }
    return out;
  }

  private static boolean samePlace(SpecDocumentSet set, String a, String b) {
    if (a == null || b == null) {
      return false;
    }
    if (a.equals(b)) {
      return true;
    }
    SpecResolvedSection x = resolveSharedSection(set, a);
    SpecResolvedSection y = resolveSharedSection(set, b);
    return x != null && y != null && x.document.equals(y.document) && x.path.equals(y.path);
  }

  /**
   * The section {@code path} names in {@code set}, or null when no document holds values under it.
   * A segment may name a list item by its position ({@code EXTINT-ITEM-LST-1}) or by its section id
   * ({@code EXTINT-ITEM-1}, stored or positional).
   */
  public static SpecResolvedSection resolveSharedSection(SpecDocumentSet set, String path) {
    if (path == null || path.isEmpty()) {
      return null;
    }
    SpecReflection refl = new SpecReflection(set.model);
    for (String n : set.names()) {
      SpecDocument doc = set.get(n);
      String[] segs = segments(path);
      String cur = segs[0];
      if (!doc.hasValuesUnder(cur)) {
        continue;
      }
      boolean ok = true;
      for (int s = 1; s < segs.length; s++) {
        String seg = segs[s];
        String cand = cur + "/" + seg;
        if (refl.resolve(cand) != null && doc.hasValuesUnder(cand)) {
          cur = cand;
          continue;
        }
        String found = null;
        for (String l : doc.listPaths()) {
          if (!l.startsWith(cur + "/") || l.substring(cur.length() + 1).contains("/")) {
            continue;
          }
          List<String> items = doc.listItems(l);
          SpecResolution res = refl.resolve(l);
          String pattern = res == null || res.field == null ? null : res.field.sectionIdPattern;
          for (int i = 0; i < items.size() && found == null; i++) {
            String id =
                SpecSectionId.effectiveListItemSectionId(
                    doc.itemSectionId(items.get(i)), pattern, i + 1, last(l));
            if (id.equals(seg)) {
              found = items.get(i);
            }
          }
          if (found != null) {
            break;
          }
        }
        if (found == null) {
          ok = false;
          break;
        }
        cur = found;
      }
      if (ok && doc.hasValuesUnder(cur)) {
        return new SpecResolvedSection(n, cur);
      }
    }
    return null;
  }

  private static List<String> changeItems(SpecDocument doc, String path) {
    Set<String> out = new TreeSet<>();
    for (String p : doc.changesPaths()) {
      if (p.equals(path) || p.startsWith(path + "/") || itemOf(p, path)) {
        List<String> c = doc.changes(p);
        if (c != null) {
          for (String s : c) {
            if (!s.isEmpty()) {
              out.add(s);
            }
          }
        }
      }
    }
    return new ArrayList<>(out);
  }

  private static boolean itemOf(String p, String path) {
    return Pattern.compile("^" + Pattern.quote(path) + "-[0-9]+(/|$)").matcher(p).find();
  }

  private static boolean placeExists(SpecModel model, String section, String key) {
    SpecReflection refl = new SpecReflection(model);
    SpecResolution res = refl.resolve(placePath(section, key));
    if (res == null) {
      return false;
    }
    int hash = key.indexOf('#');
    if (hash < 0) {
      return true;
    }
    String name = key.substring(hash + 1);
    if (res.field == null || res.field.formFields == null) {
      return false;
    }
    for (FormFieldSpec f : res.field.formFields) {
      if (f.name.equals(name)) {
        return true;
      }
    }
    return false;
  }

  private static final Pattern BRACKETED = Pattern.compile("\\[[^\\]]*\\]$");

  private static String placePath(String section, String key) {
    String k = key;
    int hash = k.indexOf('#');
    if (hash >= 0) {
      k = k.substring(0, hash);
    }
    if (k.endsWith("@headline")) {
      k = k.substring(0, k.length() - 9);
    }
    if (k.endsWith("/")) {
      k = k.substring(0, k.length() - 1);
    }
    List<String> raw = new ArrayList<>();
    for (String s : k.split("/", -1)) {
      if (!s.isEmpty()) {
        raw.add(s);
      }
    }
    List<String> segs = new ArrayList<>();
    for (String s : raw) {
      segs.add(BRACKETED.matcher(s).replaceFirst("-1"));
    }
    String[] own = segments(section);
    List<String> out = new ArrayList<>();
    if (!raw.isEmpty() && raw.get(0).startsWith(own[own.length - 1] + "[")) {
      for (int i = 0; i < own.length - 1; i++) {
        out.add(own[i]);
      }
      out.addAll(segs);
      return String.join("/", out);
    }
    out.add(section);
    out.addAll(segs);
    return String.join("/", out);
  }

  /**
   * Every value of the section at {@code path} of {@code doc}, keyed relative to it: a content leaf
   * by its relative path, a form field {@code <form path>#<field>}, a headline {@code
   * <path>@headline}; a list item's segment written {@code <list>[<section id>]}. Derived places
   * are left out; empty values are absent; texts are read as the release has them.
   */
  public static Map<String, String> sharedSectionValues(
      SpecModel model, SpecDocument doc, String path) {
    SpecReflection refl = new SpecReflection(model);
    Map<String, String> out = new LinkedHashMap<>();
    Map<String, String> keyCache = new HashMap<>();
    java.util.function.Function<String, String> key =
        p -> keyCache.computeIfAbsent(p, x -> relativeKey(doc, model, path, x));
    for (String p : doc.contentPaths()) {
      if (!under(p, path)) {
        continue;
      }
      SpecField f = fieldOf(refl, p);
      if (f != null && (f.derivedFrom() != null || f.summaryOf() != null)) {
        continue;
      }
      String v = text(doc.content(p));
      if (!v.isEmpty()) {
        out.put(key.apply(p), v);
      }
    }
    for (String p : doc.formPaths()) {
      if (!under(p, path)) {
        continue;
      }
      SpecField f = fieldOf(refl, p);
      if (f != null && (f.derivedFrom() != null || f.summaryOf() != null)) {
        continue;
      }
      for (String name : doc.formFieldNames(p)) {
        FormFieldSpec spec = null;
        if (f != null && f.formFields != null) {
          for (FormFieldSpec x : f.formFields) {
            if (x.name.equals(name)) {
              spec = x;
              break;
            }
          }
        }
        if (spec != null
            && (spec.derivedFrom != null || spec.inverseOf != null || spec.summaryOf != null)) {
          continue;
        }
        String v = text(doc.formField(p, name));
        if (!v.isEmpty()) {
          out.put(key.apply(p) + "#" + name, v);
        }
      }
    }
    for (String p : doc.headlinePaths()) {
      if (!under(p, path)) {
        continue;
      }
      String h = doc.headline(p);
      String v = h == null ? "" : h.strip();
      if (v.isEmpty()) {
        continue;
      }
      String k = key.apply(p);
      out.put(k.isEmpty() ? "@headline" : k + "@headline", v);
    }
    return out;
  }

  private static boolean under(String p, String path) {
    return p.equals(path) || p.startsWith(path + "/") || itemOf(p, path);
  }

  private static String text(String v) {
    return SpecVersionCompare.specCompareViewText(v == null ? "" : v, SpecCompareView.RELEASE)
        .strip();
  }

  private static SpecField fieldOf(SpecReflection refl, String p) {
    SpecResolution r = refl.resolve(p);
    return r == null ? null : r.field;
  }

  private static String relativeKey(SpecDocument doc, SpecModel model, String section, String p) {
    String[] full = segments(p);
    String[] own = segments(section);
    int anchor = own.length;
    if (full.length >= anchor && !full[anchor - 1].equals(own[own.length - 1])) {
      anchor--;
    }
    List<String> out = new ArrayList<>();
    List<String> head = new ArrayList<>();
    for (int i = 0; i < anchor && i < full.length; i++) {
      head.add(full[i]);
    }
    String prefix = String.join("/", head);
    for (int i = anchor; i < full.length; i++) {
      String seg = full[i];
      SpecPaths.ListItemSegment split = SpecPaths.splitListItemSegment(seg);
      String listPath = split == null ? null : prefix + "/" + split.base;
      String itemPath = prefix + "/" + seg;
      if (split != null && doc.listItems(listPath).contains(itemPath)) {
        List<String> items = doc.listItems(listPath);
        SpecResolution res = new SpecReflection(model).resolve(listPath);
        String pattern = res == null || res.field == null ? null : res.field.sectionIdPattern;
        String id =
            SpecSectionId.effectiveListItemSectionId(
                doc.itemSectionId(itemPath), pattern, items.indexOf(itemPath) + 1, split.base);
        out.add(split.base + "[" + id + "]");
      } else {
        out.add(seg);
      }
      prefix = itemPath;
    }
    return String.join("/", out);
  }

  /**
   * The extract of the section at {@code path} of {@code doc} without a set: {@link
   * #sectionExtract(SpecModel, SpecDocument, String, SpecDocumentSet)} with {@code set} {@code
   * null}, every id {@code doc} holds no entry of answered in {@link SpecSectionExtract#external}.
   */
  public static SpecSectionExtract sectionExtract(SpecModel model, SpecDocument doc, String path) {
    return sectionExtract(model, doc, path, null);
  }

  /**
   * The extract of the section at {@code path} of {@code doc} ({@code tom_specs_model_rules.md}
   * §9.7.1; SOM §12.9): a document holding the section's subtree and, one level deep, the list
   * entries its reference fields name.
   *
   * <p>An id {@code doc} holds no entry of is looked up in the other documents of {@code set} (the
   * release's documents; {@code doc} itself, when the set holds it, is passed over): the first
   * document that holds it gives the entry, the Blueprint looked in last, since a Phase 3 document
   * holds the full entry of an id the Blueprint summarises. Each document that gives an entry
   * becomes a fragment of its own ({@link SpecSectionExtract#fragments}, in the set's order): the
   * document with only those entries kept, in their own model places. The ids no document holds
   * are answered in {@link SpecSectionExtract#external}.
   */
  public static SpecSectionExtract sectionExtract(
      SpecModel model, SpecDocument doc, String path, SpecDocumentSet set) {
    SpecReflection refl = new SpecReflection(model);

    List<String> ids = new ArrayList<>();
    for (String p : doc.formPaths()) {
      if (!(p.equals(path) || p.startsWith(path + "/") || itemOf(p, path))) {
        continue;
      }
      SpecField f = fieldOf(refl, p);
      if (f == null || f.formFields == null) {
        continue;
      }
      for (FormFieldSpec spec : f.formFields) {
        if (spec.refersTo == null || spec.refersTo.isEmpty()) {
          continue;
        }
        String v = doc.formField(p, spec.name);
        for (String id : (v == null ? "" : v).split(",", -1)) {
          String t = id.strip();
          if (!t.isEmpty() && !ids.contains(t)) {
            ids.add(t);
          }
        }
      }
    }
    List<String> referenced = new ArrayList<>();
    List<String> missing = new ArrayList<>();
    for (String id : ids) {
      String at = itemWithId(doc, model, id);
      if (at == null) {
        missing.add(id);
      } else if (!(at.equals(path) || at.startsWith(path + "/") || itemOf(at, path))) {
        referenced.add(at);
      }
    }

    // The ids the section's own document does not hold, from the other documents of the set.
    String blueprint =
        set == null || set.blueprintRoot == null ? null : set.nameOf(set.blueprintRoot);
    List<String> others = new ArrayList<>();
    if (set != null) {
      for (String n : set.names()) {
        if (!n.equals(blueprint) && set.get(n) != doc) {
          others.add(n);
        }
      }
      if (blueprint != null && set.get(blueprint) != doc) {
        others.add(blueprint);
      }
    }
    Map<String, List<String>> found = new HashMap<>();
    List<String> external = new ArrayList<>();
    for (String id : missing) {
      String holder = null;
      for (String n : others) {
        String at = itemWithId(set.get(n), model, id);
        if (at == null) {
          continue;
        }
        found.computeIfAbsent(n, k -> new ArrayList<>()).add(at);
        holder = n;
        break;
      }
      if (holder == null) {
        external.add(id);
      }
    }
    List<SpecExtractFragment> fragments = new ArrayList<>();
    if (set != null) {
      for (String n : set.names()) {
        List<String> paths = found.get(n);
        if (paths != null) {
          fragments.add(
              new SpecExtractFragment(
                  n, set.rootOf(n), keepOnly(set.get(n), new LinkedHashSet<>(paths)), paths));
        }
      }
    }
    Set<String> roots = new LinkedHashSet<>();
    roots.add(path);
    roots.addAll(referenced);
    return new SpecSectionExtract(keepOnly(doc, roots), path, referenced, external, fragments);
  }

  /** A copy of {@code doc} holding only the subtrees at {@code roots} and the list structure that holds them. */
  private static SpecDocument keepOnly(SpecDocument doc, Set<String> roots) {
    SpecDocument out = new SpecDocument();
    out.setModelVersion(doc.modelVersion());
    out.loadJson(doc.toJson());
    // Keep the subtrees and the list structure that holds them; drop everything else.
    for (String p : new ArrayList<>(out.contentPaths())) {
      if (!keep(p, roots)) {
        out.setContent(p, "");
      }
    }
    for (String p : new ArrayList<>(out.formPaths())) {
      if (keep(p, roots)) {
        continue;
      }
      for (String n : new ArrayList<>(out.formFieldNames(p))) {
        out.setFormField(p, n, "");
      }
    }
    for (String p : new ArrayList<>(out.headlinePaths())) {
      if (!keep(p, roots)) {
        out.setHeadline(p, "");
      }
    }
    for (String p : new ArrayList<>(out.codeSpecPaths())) {
      if (!keep(p, roots)) {
        out.setCodeSpec(p, "");
      }
    }
    for (String p : new ArrayList<>(out.unitsPaths())) {
      if (!keep(p, roots)) {
        out.setUnits(p, "");
      }
    }
    for (String p : new ArrayList<>(out.changesPaths())) {
      if (!keep(p, roots)) {
        out.setChanges(p, List.of());
      }
    }
    for (String l : new ArrayList<>(out.listPaths())) {
      List<String> items = new ArrayList<>(out.listItems(l));
      Collections.reverse(items);
      for (String item : items) {
        if (keep(item, roots) || out.hasValuesUnder(item)) {
          break;
        }
        out.removeListItem(item);
      }
    }
    return out;
  }

  /**
   * The documents of an extract's text (SOM §12.9), in order: the text split at each line that is
   * {@code ---} alone (a YAML document separator), each part as written; a text without one is one
   * document. The first is the fragment of the section's own document, each later one a fragment
   * of another document of the set holding its referenced entries.
   */
  public static List<String> extractBodyDocuments(String text) {
    String[] parts = BODY_SEPARATOR.split(text, -1);
    List<String> out = new ArrayList<>();
    out.add(parts[0]);
    for (int i = 1; i < parts.length; i++) {
      if (!parts[i].strip().isEmpty()) {
        out.add(parts[i]);
      }
    }
    return out;
  }

  private static final Pattern BODY_SEPARATOR = Pattern.compile("^---$\n?", Pattern.MULTILINE);

  private static boolean keep(String p, Set<String> roots) {
    for (String r : roots) {
      if (p.equals(r)
          || p.startsWith(r + "/")
          || itemOf(p, r)
          || r.startsWith(p + "/")
          || itemOf(r, p)) {
        return true;
      }
    }
    return false;
  }

  /**
   * {@code fragment}, an extract of the section at {@code path}, with each list item along {@code
   * path} at the position {@code path} names: each such item found by the stored section id {@code
   * reference} holds at that position and moved there, empty items standing in for the ones left
   * out. Changes {@code fragment} and returns it.
   */
  public static SpecDocument alignExtract(
      SpecModel model, SpecDocument fragment, SpecDocument reference, String path) {
    String prefix = "";
    for (String seg : segments(path)) {
      String target = prefix.isEmpty() ? seg : prefix + "/" + seg;
      SpecPaths.ListItemSegment split = SpecPaths.splitListItemSegment(seg);
      if (split != null && !prefix.isEmpty()) {
        String listPath = prefix + "/" + split.base;
        String id = reference.itemSectionId(target);
        List<String> items = fragment.listItems(listPath);
        if (id != null
            && !(items.contains(target) && id.equals(fragment.itemSectionId(target)))) {
          List<String> at = new ArrayList<>();
          for (String i : items) {
            if (id.equals(fragment.itemSectionId(i))) {
              at.add(i);
            }
          }
          if (at.size() == 1 && items.indexOf(at.get(0)) < split.seq - 1) {
            String item = at.get(0);
            while (fragment.listItems(listPath).size() < split.seq) {
              fragment.addListItem(listPath);
            }
            fragment.moveListItem(model, item, split.seq - 1);
          }
        }
      }
      prefix = target;
    }
    return fragment;
  }

  private static String itemWithId(SpecDocument doc, SpecModel model, String id) {
    SpecReflection refl = new SpecReflection(model);
    for (String l : doc.listPaths()) {
      List<String> items = doc.listItems(l);
      String pattern = null;
      for (int i = 0; i < items.size(); i++) {
        String stored = doc.itemSectionId(items.get(i));
        if (id.equals(stored)) {
          return items.get(i);
        }
        if (stored != null) {
          continue;
        }
        if (pattern == null) {
          SpecResolution res = refl.resolve(l);
          pattern = res == null || res.field == null || res.field.sectionIdPattern == null
              ? ""
              : res.field.sectionIdPattern;
        }
        String eff =
            SpecSectionId.effectiveListItemSectionId(
                null, pattern.isEmpty() ? null : pattern, i + 1, last(l));
        if (eff.equals(id)) {
          return items.get(i);
        }
      }
    }
    return null;
  }
}
