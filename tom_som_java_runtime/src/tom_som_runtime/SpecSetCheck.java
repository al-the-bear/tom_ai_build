package tom_som_runtime;

import java.math.BigInteger;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.IdentityHashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Pattern;

/**
 * The comparison behind {@link SpecDocumentSet#syncReport} (and
 * {@link SpecBackfill#backfill}, {@link SpecPrefill#prefill} and
 * {@link SpecDocumentSet#renameId}): one per run, with its caches
 * ({@code tom_specs_model_rules.md} §9.7).
 */
public final class SpecSetCheck {
  public final SpecDocumentSet set;
  public final SpecReflection refl;
  /** The findings collected so far. */
  public final List<SpecSetFound> out = new ArrayList<>();
  /** The pairs whose Phase 3 document exists but holds nothing beneath the pair's anchor. */
  public final List<String> notStartedPairs = new ArrayList<>();

  private final Map<SpecDocument, Map<String, String>> itemIds = new IdentityHashMap<>();
  private final Map<String, Boolean> items = new HashMap<>();
  private final Map<SpecDocument, Map<String, List<String>>> forms = new IdentityHashMap<>();
  private final Map<String, String> registryDocs = new HashMap<>();
  private final Map<String, Set<String>> reach = new HashMap<>();
  private final Map<SpecDocument, Map<String, Map<String, String>>> entries = new IdentityHashMap<>();
  private final Map<String, List<SpecSameAsBinding>> sameAs = new HashMap<>();

  private static final Pattern FLOAT_TEXT =
      Pattern.compile("(?i)^[+-]?(\\d+\\.?\\d*|\\.\\d+)(e[+-]?\\d+)?$");
  private static final Pattern HEX_TEXT = Pattern.compile("(?i)^[+-]?0x[0-9a-f]+$");
  private static final Pattern SPECIAL_TEXT = Pattern.compile("^[+-]?(Infinity|NaN)$");
  private static final Pattern ITEM_BRACKETS = Pattern.compile("\\[[^\\]]*\\]");

  public SpecSetCheck(SpecDocumentSet set) {
    this.set = set;
    this.refl = set.refl;
  }

  void add(int order, String key, SpecSyncFinding finding, SpecSetSide b, SpecSetSide d) {
    out.add(new SpecSetFound(order, key, finding, b, d));
  }

  /** Sorts {@link #out} as the report lists it. */
  public void sortOut() {
    out.sort(
        (a, b) -> {
          if (a.order != b.order) {
            return Integer.compare(a.order, b.order);
          }
          int c = a.key.compareTo(b.key);
          if (c != 0) {
            return c;
          }
          c = Integer.compare(a.finding.code.ordinal(), b.finding.code.ordinal());
          if (c != 0) {
            return c;
          }
          return sortValue(a.finding).compareTo(sortValue(b.finding));
        });
  }

  private static String sortValue(SpecSyncFinding f) {
    return f.blueprint.value != null ? f.blueprint.value : f.detail.valueOr();
  }

  String rootSeg(String typeName) {
    for (SpecRoot r : refl.model.roots) {
      if (r.type.equals(typeName)) {
        return refl.rootSegment(r);
      }
    }
    throw new IllegalStateException("no root " + typeName);
  }

  // --- values -------------------------------------------------------------------

  /** {@code s}, {@code ""} for {@code null}. */
  static String or(String s) {
    return s == null ? "" : s;
  }

  /** The value at {@code path} / {@code field} ({@code null} content, {@code @headline} a headline), {@code ""} when unset. */
  static String getValue(SpecDocument doc, String path, String field) {
    if (field == null) {
      return or(doc.content(path));
    }
    if (field.equals(SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD)) {
      return or(doc.headline(path));
    }
    return or(doc.formField(path, field));
  }

  /** Writes {@code value} at {@code path} / {@code field} ({@code ""} clears it). */
  static void setValue(SpecDocument doc, String path, String field, String value) {
    if (field == null) {
      doc.setContent(path, value);
    } else if (field.equals(SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD)) {
      doc.setHeadline(path, value);
    } else {
      doc.setFormField(path, field, value);
    }
  }

  /** {@code raw} with every pending mark rejected, trimmed. */
  public static String reviewed(String raw) {
    return SpecReviewAnnotations.applyInlineMarksText(raw, false).strip();
  }

  /** Whether {@code raw} holds pending change marks. */
  public static boolean isPending(String raw) {
    return !SpecReviewAnnotations.applyInlineMarksText(raw, true)
        .equals(SpecReviewAnnotations.applyInlineMarksText(raw, false));
  }

  /** Dart's {@code num.tryParse}: decimal, hex, {@code Infinity} and {@code NaN}; {@code null} when it reads as none. */
  static Double numTryParse(String text) {
    String t = text.strip();
    if (FLOAT_TEXT.matcher(t).matches()) {
      return Double.parseDouble(t);
    }
    if (HEX_TEXT.matcher(t).matches()) {
      boolean neg = t.startsWith("-");
      String digits = t.replaceFirst("^[+-]", "").substring(2);
      double v = new BigInteger(digits, 16).doubleValue();
      return neg ? -v : v;
    }
    if (SPECIAL_TEXT.matcher(t).matches()) {
      if (t.endsWith("NaN")) {
        return Double.NaN;
      }
      return t.startsWith("-") ? Double.NEGATIVE_INFINITY : Double.POSITIVE_INFINITY;
    }
    return null;
  }

  /** Whether {@code a} and {@code b} are the same value of the field's type. */
  /**
   * Whether a value of {@code spec} is text: a content value or headline (no
   * spec), or a form field that is neither a number, a boolean nor an enum.
   */
  static boolean isText(FormFieldSpec spec) {
    if (spec == null) {
      return true;
    }
    String t = spec.type;
    return isEmpty(spec.enumValues)
        && !"int".equals(t)
        && !"double".equals(t)
        && !"num".equals(t)
        && !"bool".equals(t);
  }

  public static boolean sameTyped(String a, String b, FormFieldSpec spec) {
    String t = spec == null || spec.type == null ? "" : spec.type;
    switch (t) {
      case "int":
      case "double":
      case "num":
        {
          Double x = numTryParse(a);
          Double y = numTryParse(b);
          if (x != null && y != null) {
            return x.doubleValue() == y.doubleValue();
          }
          break;
        }
      case "bool":
        return a.toLowerCase(java.util.Locale.ROOT).equals(b.toLowerCase(java.util.Locale.ROOT));
      default:
        break;
    }
    return a.equals(b);
  }

  /** A value key ({@code c:} / {@code f:} / {@code h:} / {@code i:}) without its kind and field. */
  public static String stripKind(String key) {
    String k = key.length() > 2 && key.charAt(1) == ':' ? key.substring(2) : key;
    int hash = k.indexOf('#');
    return hash >= 0 ? k.substring(0, hash) : k;
  }

  private static boolean underAny(String path, Collection<String> prefixes) {
    for (String p : prefixes) {
      if (path.equals(p) || path.startsWith(p + "/")) {
        return true;
      }
    }
    return false;
  }

  private static List<String> sorted(Collection<String> c) {
    return new ArrayList<>(new TreeSet<>(c));
  }

  @SafeVarargs
  private static List<String> sortedKeysOf(Map<String, ?>... maps) {
    TreeSet<String> keys = new TreeSet<>();
    for (Map<String, ?> m : maps) {
      keys.addAll(m.keySet());
    }
    return new ArrayList<>(keys);
  }

  // --- items and keys -----------------------------------------------------------

  /** The effective section id of the list item at {@code itemPath} in {@code doc}. */
  public String itemId(SpecDocument doc, String itemPath) {
    Map<String, String> byDoc = itemIds.computeIfAbsent(doc, k -> new HashMap<>());
    String hit = byDoc.get(itemPath);
    if (hit == null) {
      hit = effectiveItemId(refl, doc, itemPath);
      byDoc.put(itemPath, hit);
    }
    return hit;
  }

  /** The stored section id of the item at {@code itemPath}, else the one its position and the list's pattern give it. */
  static String effectiveItemId(SpecReflection refl, SpecDocument doc, String itemPath) {
    String stored = doc.itemSectionId(itemPath);
    if (stored != null) {
      return stored;
    }
    int dash = itemPath.lastIndexOf('-');
    String lst = dash >= 0 ? itemPath.substring(0, dash) : itemPath;
    String pattern = null;
    String stem = lst.substring(lst.lastIndexOf('/') + 1);
    SpecResolution res = refl.resolve(lst);
    if (res != null && res.field != null) {
      pattern = res.field.sectionIdPattern;
      stem = res.field.name;
    }
    if (pattern != null && pattern.isEmpty()) {
      pattern = null;
    }
    int position = doc.listItems(lst).indexOf(itemPath) + 1;
    return SpecSectionId.effectiveListItemSectionId(null, pattern, position, stem);
  }

  /** Whether {@code path} is a list item (complex or scalar). */
  public boolean isItem(String path) {
    Boolean hit = items.get(path);
    if (hit != null) {
      return hit;
    }
    // A scalar list's items are elements too, keyed by their effective id like
    // a complex list's (`LIST[ID]`).
    SpecResolution r = refl.resolve(path);
    boolean is =
        r != null
            && (r.kind == SpecNodeKind.LIST_ITEM_COMPLEX || r.kind == SpecNodeKind.LIST_ITEM_SCALAR);
    items.put(path, is);
    return is;
  }

  /** The concrete paths a pattern (list items {@code <list>-*}) stands for in {@code doc}. */
  public List<String> expand(SpecDocument doc, String pattern) {
    return SpecLinkValidator.expandPattern(doc, pattern);
  }

  /** The key of {@code path} below {@code anchor}: item segments as {@code LIST[id]}. */
  public String key(SpecDocument doc, String anchor, String path) {
    if (path.equals(anchor)) {
      return "";
    }
    List<String> parts = new ArrayList<>();
    String at = anchor;
    for (String seg : path.substring(anchor.length() + 1).split("/", -1)) {
      at = at + "/" + seg;
      if (isItem(at)) {
        parts.add(seg.substring(0, seg.lastIndexOf('-')) + "[" + itemId(doc, at) + "]");
      } else {
        parts.add(seg);
      }
    }
    return String.join("/", parts);
  }

  /** The key of an anchor itself among its siblings: the ids of the list items on its path. */
  public String anchorKey(SpecDocument doc, String path) {
    List<String> parts = new ArrayList<>();
    String at = "";
    for (String seg : path.split("/", -1)) {
      at = at.isEmpty() ? seg : at + "/" + seg;
      if (isItem(at)) {
        parts.add(itemId(doc, at));
      }
    }
    return String.join("/", parts);
  }

  /** The places a set of place texts stands for under an anchor. */
  private static final class Places {
    final List<String> prefixes = new ArrayList<>();
    final Set<String> fields = new HashSet<>();
    final Set<String> headlines = new HashSet<>();
  }

  /** The paths {@code places} resolved under {@code anchor} stand for in {@code doc}. */
  private Places places(SpecDocument doc, Collection<String> places, String anchor) {
    Places o = new Places();
    for (String text : places) {
      SpecPlaceResolution r = SpecLinkValidator.resolvePlaceAt(refl, text, anchor);
      if (r == null) {
        continue;
      }
      for (String p : expand(doc, r.path)) {
        switch (r.kind) {
          case FORM_FIELD:
            o.fields.add(p + "#" + r.field());
            break;
          case HEADLINE:
            o.headlines.add(p);
            break;
          case SECTION_ID:
            break;
          default:
            o.prefixes.add(p);
            break;
        }
      }
    }
    return o;
  }

  private static boolean under(String p, String anchor) {
    return p.equals(anchor) || p.startsWith(anchor + "/");
  }

  /**
   * The values beneath {@code anchor} in {@code doc}, with what the pair does
   * not compare left out: {@code detailOnly} places, nested pairs,
   * {@code @SameAs} copies and derived places.
   */
  public SpecSetSide collect(
      String name, SpecDocument doc, String root, String anchor, SpecSyncPair pair, List<String> nested) {
    return collect(name, doc, root, anchor, pair, nested, false);
  }

  /**
   * {@link #collect(String, SpecDocument, String, String, SpecSyncPair, List)};
   * {@code withLinkRows}: the lists carrying {@code @ExtractsLinks} are
   * collected like any list (where a pair is written whole: prefill).
   */
  public SpecSetSide collect(
      String name,
      SpecDocument doc,
      String root,
      String anchor,
      SpecSyncPair pair,
      List<String> nested,
      boolean withLinkRows) {
    SpecSetSide side = new SpecSetSide(name, root, anchor);
    List<String> detailOnly = pair.sync != null ? pair.sync.detailOnly : List.of();
    Places skip = places(doc, detailOnly, anchor);
    List<SpecSameAsBinding> bindings =
        sameAs.computeIfAbsent(root, r -> SpecPlace.sameAsBindings(refl, r));
    List<String> excluded = new ArrayList<>(skip.prefixes);
    excluded.addAll(nested);
    for (SpecSameAsBinding b : bindings) {
      excluded.addAll(expand(doc, b.copyPath));
    }

    List<String> lists = sorted(doc.listPaths());
    // The values a summary row repeats are derived from its detail element
    // (`@SummaryOf` repeats): never shared, like every derived place.
    for (String lst : lists) {
      if (!under(lst, anchor)) {
        continue;
      }
      SpecResolution res = refl.resolve(lst);
      if (res == null || res.field == null) {
        continue;
      }
      SpecSummaryOf s = res.field.summaryOf();
      if (s == null || s.repeats.isEmpty()) {
        continue;
      }
      List<String> repeats = new ArrayList<>(s.repeats.keySet());
      for (String item : doc.listItems(lst)) {
        Places r = places(doc, repeats, item);
        excluded.addAll(r.prefixes);
        skip.fields.addAll(r.fields);
        skip.headlines.addAll(r.headlines);
      }
    }

    side.putItem("", anchor);
    for (String lst : lists) {
      if (!under(lst, anchor) || outside(lst, anchor, excluded)) {
        continue;
      }
      SpecResolution res = refl.resolve(lst);
      SpecField f = res == null ? null : res.field;
      // Derived lists are never shared; link rows are compared by the element
      // they name, across the pairs (`compareLinkRows`), and copied like any
      // list only where a pair is written whole (`withLinkRows`).
      if (f != null
          && (f.derivedFrom() != null || (!withLinkRows && !f.extractsLinks().isEmpty()))) {
        // A list's items are its siblings in the path (`<list>-<n>`), not
        // beneath it: each is left out with everything beneath it.
        excluded.add(lst);
        excluded.addAll(doc.listItems(lst));
        continue;
      }
      for (String item : doc.listItems(lst)) {
        side.putItem(key(doc, anchor, item), item);
      }
    }
    for (String p : sorted(doc.contentPaths())) {
      if (!under(p, anchor) || outside(p, anchor, excluded)) {
        continue;
      }
      SpecResolution res = refl.resolve(p);
      if (res != null && res.field != null && res.field.derivedFrom() != null) {
        continue;
      }
      String raw = or(doc.content(p));
      side.values.put(
          "c:" + key(doc, anchor, p), new SpecSetValue(p, null, reviewed(raw), isPending(raw), null));
    }
    for (String p : sorted(doc.formPaths())) {
      if (!under(p, anchor) || outside(p, anchor, excluded)) {
        continue;
      }
      SpecResolution res = refl.resolve(p);
      List<FormFieldSpec> specs = res != null && res.field != null ? res.field.formFields : List.of();
      for (String fname : sorted(doc.formFieldNames(p))) {
        if (skip.fields.contains(p + "#" + fname)) {
          continue;
        }
        FormFieldSpec spec = null;
        for (FormFieldSpec f : specs) {
          if (f.name.equals(fname)) {
            spec = f;
            break;
          }
        }
        if (spec != null
            && (spec.derivedFrom != null
                || !isEmpty(spec.countOf)
                || !isEmpty(spec.productOf)
                || (spec.rankOf != null && !spec.rankOf.isEmpty()))) {
          continue;
        }
        String raw = or(doc.formField(p, fname));
        side.values.put(
            "f:" + key(doc, anchor, p) + "#" + fname,
            new SpecSetValue(p, fname, reviewed(raw), isPending(raw), spec));
      }
    }
    for (String p : sorted(doc.headlinePaths())) {
      if (!under(p, anchor) || outside(p, anchor, excluded) || skip.headlines.contains(p)) {
        continue;
      }
      String raw = or(doc.headline(p));
      side.values.put(
          "h:" + key(doc, anchor, p),
          new SpecSetValue(
              p, SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD, reviewed(raw), isPending(raw), null));
    }
    return side;
  }

  private static boolean outside(String p, String anchor, List<String> excluded) {
    return !p.equals(anchor) && underAny(p, excluded);
  }

  /**
   * The path {@code key} stands for on {@code side}: the item paths it names as
   * far as the side holds them; where it stops, the list an element would go in.
   */
  String pathOn(SpecSetSide side, String key) {
    if (key.isEmpty()) {
      return side.anchor;
    }
    String path = side.anchor;
    String prefix = "";
    for (String s : key.split("/", -1)) {
      prefix = prefix.isEmpty() ? s : prefix + "/" + s;
      int bracket = s.indexOf('[');
      if (bracket > 0) {
        String item = side.items.get(prefix);
        if (item == null) {
          return path + "/" + s.substring(0, bracket);
        }
        path = item;
      } else {
        path = path + "/" + s;
      }
    }
    return path;
  }

  // --- link rows ----------------------------------------------------------------

  /** One link row of a document, for one id it names. */
  private static final class LinkRow {
    final String document;
    final String root;
    final String pair;
    /** The element the row belongs to: its id and path. */
    final String owner;
    final String ownerPath;
    /** The list's path below the element. */
    final String listRel;
    /** The row's path. */
    final String path;
    /** The id it names. */
    final String ref;
    /** The values of the {@code @ExtractsLinks} {@code set} places, {@code " | "}-joined, and the first of them. */
    final String type;
    final String typePath;
    final String typeField;
    /**
     * Its other values, by their place below the row ({@code /sub#field}), with
     * pending marks rejected ({@code text}, what the document says now) and
     * accepted ({@code proposed}, what it says once the review accepts them: the
     * text a Blueprint row is held to before it may go).
     */
    final Map<String, String> text;
    final Map<String, String> proposed;

    LinkRow(
        String document,
        String root,
        String pair,
        String owner,
        String ownerPath,
        String listRel,
        String path,
        String ref,
        String type,
        String typePath,
        String typeField,
        Map<String, String> text,
        Map<String, String> proposed) {
      this.document = document;
      this.root = root;
      this.pair = pair;
      this.owner = owner;
      this.ownerPath = ownerPath;
      this.listRel = listRel;
      this.path = path;
      this.ref = ref;
      this.type = type;
      this.typePath = typePath;
      this.typeField = typeField;
      this.text = text;
      this.proposed = proposed;
    }

    /** {@code proposed}'s values, joined. */
    String proposedText() {
      return String.join("\n", proposed.values());
    }

    /** {@code text}'s values, joined. */
    String textJoined() {
      return String.join("\n", text.values());
    }
  }

  /**
   * The link rows (elements of a list carrying {@code @ExtractsLinks})
   * {@code doc} holds beneath the anchors of {@code pairs} on its side, outside
   * their {@code detailOnly} places: one entry per id a row names.
   */
  private List<LinkRow> linkRows(
      String name, SpecDocument doc, String root, List<SpecSyncPair> pairs, boolean blueprintSide) {
    List<LinkRow> rows = new ArrayList<>();
    for (SpecSyncPair pair : pairs) {
      String pattern = blueprintSide ? pair.blueprintAnchor : pair.detailAnchor;
      for (String anchor : expand(doc, pattern)) {
        List<String> detailOnly = pair.sync != null ? pair.sync.detailOnly : List.of();
        Places skip = places(doc, detailOnly, anchor);
        for (String lst : new ArrayList<>(doc.listPaths())) {
          if (!lst.startsWith(anchor + "/")) {
            continue;
          }
          if (underAny(lst, skip.prefixes)) {
            continue;
          }
          SpecResolution res = refl.resolve(lst);
          List<SpecExtractsLinks> uses =
              res == null || res.field == null ? List.of() : res.field.extractsLinks();
          if (uses.isEmpty()) {
            continue;
          }
          // The element the rows belong to: the nearest list item above.
          String owner = lst.substring(0, lst.lastIndexOf('/'));
          while (owner.contains("/") && !isItem(owner)) {
            owner = owner.substring(0, owner.lastIndexOf('/'));
          }
          if (!isItem(owner)) {
            continue;
          }
          String ownerId = itemId(doc, owner);
          TreeSet<String> setKeySet = new TreeSet<>();
          for (SpecExtractsLinks e : uses) {
            setKeySet.addAll(e.set.keySet());
          }
          List<String> setKeys = new ArrayList<>(setKeySet);
          for (String row : doc.listItems(lst)) {
            List<String> refs = new ArrayList<>();
            Set<String> skipFields = new HashSet<>();
            for (SpecExtractsLinks e : uses) {
              SpecPlaceResolution r = SpecLinkValidator.resolvePlaceAt(refl, e.ref, row);
              if (r == null) {
                continue;
              }
              for (String p : expand(doc, r.path)) {
                skipFields.add(p + "#" + r.field());
                refs.addAll(SpecLinkValidator.linkIds(reviewed(or(doc.formField(p, r.field())))));
              }
            }
            String typePath = null;
            String typeField = null;
            List<String> types = new ArrayList<>();
            for (String k : setKeys) {
              SpecPlaceResolution r = SpecLinkValidator.resolvePlaceAt(refl, k, row);
              if (r == null) {
                continue;
              }
              if (typePath == null) {
                typePath = r.path;
              }
              if (typeField == null) {
                typeField = r.field();
              }
              skipFields.add(r.path + "#" + r.field());
              types.add(reviewed(or(doc.formField(r.path, r.field()))));
            }
            Map<String, String> text = new LinkedHashMap<>();
            Map<String, String> proposed = new LinkedHashMap<>();
            for (String p : doc.formPaths()) {
              if (!p.equals(row) && !p.startsWith(row + "/")) {
                continue;
              }
              for (String f : doc.formFieldNames(p)) {
                if (skipFields.contains(p + "#" + f)) {
                  continue;
                }
                keepRowValue(
                    text, proposed, p.substring(row.length()) + "#" + f, or(doc.formField(p, f)));
              }
            }
            for (String p : doc.contentPaths()) {
              if (!p.equals(row) && !p.startsWith(row + "/")) {
                continue;
              }
              keepRowValue(text, proposed, p.substring(row.length()), or(doc.content(p)));
            }
            for (String ref : new java.util.LinkedHashSet<>(refs)) {
              rows.add(
                  new LinkRow(
                      name,
                      root,
                      pair.sectionId,
                      ownerId,
                      owner,
                      lst.substring(owner.length() + 1),
                      row,
                      ref,
                      String.join(" | ", types),
                      typePath,
                      typeField,
                      text,
                      proposed));
            }
          }
        }
      }
    }
    return rows;
  }

  private static void keepRowValue(
      Map<String, String> text, Map<String, String> proposed, String key, String raw) {
    String v = reviewed(raw);
    if (!v.isEmpty()) {
      text.put(key, v);
    }
    String w = SpecReviewAnnotations.applyInlineMarksText(raw, true).strip();
    if (!w.isEmpty()) {
      proposed.put(key, w);
    }
  }

  private static final Pattern JS_SPACE_RUN =
      Pattern.compile(
          "[\\t\\n\\x0B\\f\\r \\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000\\uFEFF]+");

  /**
   * Whether the Blueprint's text {@code b} may give way to the Phase 3 text
   * {@code d} without losing detail: it is empty, {@code d} contains it, or it
   * is no longer than {@code d}. A leading label up to the first
   * {@code " — "} (a row type written out in prose, {@code Depends on — …},
   * which the Phase 3 row states as its type) is not detail: the text after it
   * is held to the same test.
   */
  static boolean coveredBy(String b, String d) {
    String x = JS_SPACE_RUN.matcher(b).replaceAll(" ").strip();
    String y = JS_SPACE_RUN.matcher(d).replaceAll(" ").strip();
    if (covers(x, y)) {
      return true;
    }
    int dash = x.indexOf(" — ");
    return dash >= 0 && covers(x.substring(dash + 3).strip(), y);
  }

  private static boolean covers(String t, String y) {
    return t.isEmpty() || y.contains(t) || t.length() <= y.length();
  }

  /**
   * The link rows the Blueprint and each Phase 3 document hold, compared
   * across the pairs of that document: a row is the element it belongs to and
   * the element it names, and it may be held at the other end (its converse: on
   * the element it names, naming this one). {@code pairs} (non-null) keeps the
   * findings of those pairs; {@code order} places them after the pairs'.
   */
  public void compareLinkRows(Set<String> pairs, int order) {
    String bpRoot = set.blueprintRoot;
    if (bpRoot == null) {
      return;
    }
    String bpName = set.nameOf(bpRoot);
    if (bpName == null) {
      return;
    }
    SpecDocument bp = set.get(bpName);
    Map<String, List<SpecSyncPair>> byDetail = new LinkedHashMap<>();
    for (SpecSyncPair p : set.pairs()) {
      byDetail.computeIfAbsent(p.detailRoot, k -> new ArrayList<>()).add(p);
    }
    for (Map.Entry<String, List<SpecSyncPair>> e : byDetail.entrySet()) {
      String dtName = set.nameOf(e.getKey());
      if (dtName == null) {
        continue;
      }
      SpecDocument dt = set.get(dtName);
      // A pair the Phase 3 document has not written is not compared.
      List<SpecSyncPair> started = new ArrayList<>();
      for (SpecSyncPair p : e.getValue()) {
        for (String a : expand(dt, p.detailAnchor)) {
          if (dt.hasValuesUnder(a)) {
            started.add(p);
            break;
          }
        }
      }
      List<LinkRow> b = linkRows(bpName, bp, bpRoot, started, true);
      List<LinkRow> d = linkRows(dtName, dt, e.getKey(), started, false);
      if (b.isEmpty() && d.isEmpty()) {
        continue;
      }
      compareRows(b, d, pairs, order, bp, dtName, e.getKey());
    }
  }

  private SpecSyncPlace placeOf(LinkRow r, String path, String field, String value) {
    return new SpecSyncPlace(
        r.document, rootSeg(r.root), path != null ? path : r.path, field, value, false);
  }

  private void emitRow(
      Set<String> pairs,
      int order,
      SpecSyncCode code,
      String pair,
      String key,
      SpecSyncPlace blueprint,
      SpecSyncPlace detail,
      SpecSyncResolution resolution,
      String message) {
    if (pairs != null && !pairs.contains(pair)) {
      return;
    }
    add(
        order,
        key,
        new SpecSyncFinding(
            code, pair, blueprint, detail, SpecSyncHolder.DETAIL, resolution, message),
        null,
        null);
  }

  private static String end(LinkRow r) {
    return r.owner + "\u0000" + r.ref;
  }

  private static String converse(LinkRow r) {
    return r.ref + "\u0000" + r.owner;
  }

  private void compareRows(
      List<LinkRow> b,
      List<LinkRow> d,
      Set<String> pairs,
      int order,
      SpecDocument bp,
      String dtName,
      String dtRoot) {
    Map<String, List<LinkRow>> bAt = new LinkedHashMap<>();
    Map<String, List<LinkRow>> dAt = new LinkedHashMap<>();
    for (LinkRow r : b) {
      bAt.computeIfAbsent(end(r), k -> new ArrayList<>()).add(r);
    }
    for (LinkRow r : d) {
      dAt.computeIfAbsent(end(r), k -> new ArrayList<>()).add(r);
    }
    // Owner id → its element path in the Blueprint, for a row to be added.
    Map<String, String> bOwners = new HashMap<>();
    for (LinkRow r : b) {
      bOwners.put(r.owner, r.ownerPath);
    }

    List<LinkRow> unmatchedB = new ArrayList<>();
    List<LinkRow> unmatchedD = new ArrayList<>();
    for (String k : sortedKeysOf(bAt, dAt)) {
      List<LinkRow> bl = new ArrayList<>(bAt.getOrDefault(k, List.of()));
      List<LinkRow> dl = new ArrayList<>(dAt.getOrDefault(k, List.of()));
      List<LinkRow[]> matched = new ArrayList<>();
      // The same type first, then the rest in order.
      for (LinkRow x : new ArrayList<>(bl)) {
        LinkRow y = null;
        for (LinkRow r : dl) {
          if (r.type.equals(x.type)) {
            y = r;
            break;
          }
        }
        if (y == null) {
          continue;
        }
        matched.add(new LinkRow[] {x, y});
        bl.remove(x);
        dl.remove(y);
      }
      // A row the Phase 3 document holds at the other end with its own type is
      // that converse, not a row of another type here.
      for (LinkRow x : new ArrayList<>(bl)) {
        List<LinkRow> conv = dAt.get(converse(x));
        if (conv != null && conv.stream().anyMatch(r -> r.type.equals(x.type))) {
          bl.remove(x);
          unmatchedB.add(x);
        }
      }
      while (!bl.isEmpty() && !dl.isEmpty()) {
        matched.add(new LinkRow[] {bl.remove(0), dl.remove(0)});
      }
      unmatchedB.addAll(bl);
      unmatchedD.addAll(dl);
      for (LinkRow[] m : matched) {
        LinkRow x = m[0];
        LinkRow y = m[1];
        String who = x.owner + " → " + x.ref;
        if (!x.type.equals(y.type) && x.typePath != null) {
          emitRow(
              pairs,
              order,
              SpecSyncCode.SHARED_LINK_ROW_DIFFERS,
              x.pair,
              "r:" + x.owner + "/" + x.ref + "/" + x.type + "#type",
              placeOf(x, x.typePath, x.typeField, x.type),
              placeOf(y, y.typePath, y.typeField, y.type),
              SpecSyncResolution.BACKFILL,
              "the row " + who + " is typed \"" + x.type + "\" in " + x.document + " and \""
                  + y.type + "\" in " + y.document);
        }
        for (String t : sortedKeysOf(x.text, y.text)) {
          String xv = or(x.text.get(t));
          String yv = or(y.text.get(t));
          if (xv.equals(yv)) {
            continue;
          }
          int hash = t.indexOf('#');
          String rel = hash < 0 ? t : t.substring(0, hash);
          String field = hash < 0 ? null : t.substring(hash + 1);
          String yp = y.proposed.get(t);
          boolean covered = coveredBy(xv, yp != null ? yp : yv);
          emitRow(
              pairs,
              order,
              SpecSyncCode.SHARED_LINK_ROW_DIFFERS,
              x.pair,
              "r:" + x.owner + "/" + x.ref + "/" + x.type + t,
              placeOf(x, x.path + rel, field, xv),
              placeOf(y, y.path + rel, field, yv),
              covered ? SpecSyncResolution.BACKFILL : SpecSyncResolution.AGENT,
              covered
                  ? "the row " + who + " says \"" + yv + "\" in " + y.document + " and \"" + xv
                      + "\" in " + x.document
                  : "the row " + who + " says more in " + x.document + " (\"" + xv
                      + "\") than in " + y.document + " (\"" + yv
                      + "\"): carry it over by hand");
        }
      }
    }
    for (LinkRow x : unmatchedB) {
      String who = x.owner + " → " + x.ref;
      String xt = x.textJoined();
      List<LinkRow> there = dAt.getOrDefault(converse(x), List.of());
      // The row it stands for, matched by type first: the converse of its own
      // type at the other end, else a row of another type at this end (a
      // second row), else any converse; its text is judged against that row.
      List<LinkRow> sameType = new ArrayList<>();
      for (LinkRow r : there) {
        if (r.type.equals(x.type)) {
          sameType.add(r);
        }
      }
      if (!sameType.isEmpty()) {
        asConverse(pairs, order, x, who, xt, sameType);
        continue;
      }
      // A second row at an end the Phase 3 document holds once (another type,
      // or two rows it merged): it goes when that row says as much.
      List<LinkRow> same = dAt.get(end(x));
      if (same != null && !same.isEmpty()) {
        boolean covered = false;
        for (LinkRow y : same) {
          if (coveredBy(xt, y.proposedText())) {
            covered = true;
            break;
          }
        }
        LinkRow first = same.get(0);
        emitRow(
            pairs,
            order,
            SpecSyncCode.SHARED_LINK_ROW_ONLY_IN_BLUEPRINT,
            x.pair,
            "r:" + x.owner + "/" + x.ref + "/" + x.type,
            placeOf(x, null, null, x.ref),
            placeOf(first, null, null, first.ref),
            covered ? SpecSyncResolution.BACKFILL : SpecSyncResolution.AGENT,
            covered
                ? "the row " + who + " (\"" + x.type + "\") is a second row at an end "
                    + first.document + " holds once; " + x.document + " keeps it once"
                : "the row " + who + " (\"" + x.type + "\") is a second row at an end "
                    + first.document + " holds once, and says more: carry its text over by "
                    + "hand before it goes");
        continue;
      }
      if (there.isEmpty()) {
        emitRow(
            pairs,
            order,
            SpecSyncCode.SHARED_LINK_ROW_ONLY_IN_BLUEPRINT,
            x.pair,
            "r:" + x.owner + "/" + x.ref + "/" + x.type,
            placeOf(x, null, null, x.ref),
            new SpecSyncPlace(dtName, rootSeg(dtRoot), "", null, null, false),
            SpecSyncResolution.AGENT,
            "the row " + who + " (\"" + x.type + "\") is only in " + x.document
                + ", at neither end of the other document: add it there or remove it here");
        continue;
      }
      asConverse(pairs, order, x, who, xt, there);
    }
    for (LinkRow y : unmatchedD) {
      String who = y.owner + " → " + y.ref;
      List<LinkRow> conv = bAt.get(converse(y));
      boolean converseInB = conv != null && !conv.isEmpty();
      String ownerB = bOwners.get(y.owner);
      if (ownerB == null) {
        ownerB = ownerIn(bp, y.owner);
      }
      emitRow(
          pairs,
          order,
          SpecSyncCode.SHARED_LINK_ROW_MISSING,
          y.pair,
          "r:" + y.owner + "/" + y.ref + "/" + y.type,
          new SpecSyncPlace(
              set.nameOf(set.blueprintRoot),
              rootSeg(set.blueprintRoot),
              ownerB == null ? "" : ownerB + "/" + y.listRel,
              null,
              y.ref,
              false),
          placeOf(y, null, null, y.ref),
          converseInB && ownerB != null ? SpecSyncResolution.BACKFILL : SpecSyncResolution.AGENT,
          converseInB
              ? "the row " + who + " (\"" + y.type + "\") is in " + y.document
                  + " and held in the Blueprint only at the other end"
              : "the row " + who + " (\"" + y.type + "\") is only in " + y.document
                  + ", at neither end of the Blueprint: add it there or remove it here");
    }
  }

  /** {@code x} as the converse of {@code rows} (the first named), its text judged against them. */
  private void asConverse(
      Set<String> pairs, int order, LinkRow x, String who, String xt, List<LinkRow> rows) {
    LinkRow y = rows.get(0);
    boolean covered = false;
    for (LinkRow r : rows) {
      if (coveredBy(xt, r.proposedText())) {
        covered = true;
        break;
      }
    }
    emitRow(
        pairs,
        order,
        SpecSyncCode.SHARED_LINK_ROW_CONVERSE,
        x.pair,
        "r:" + x.owner + "/" + x.ref + "/" + x.type,
        placeOf(x, null, null, x.ref),
        placeOf(y, null, null, y.ref),
        covered ? SpecSyncResolution.BACKFILL : SpecSyncResolution.AGENT,
        covered
            ? "the row " + who + " is held in " + y.document + " at the other end ("
                + y.owner + " → " + y.ref + "); " + x.document + " keeps it once"
            : "the row " + who + " is held in " + y.document + " at the other end ("
                + y.owner + " → " + y.ref + "), but says more here: carry its text over by "
                + "hand before it goes");
  }

  /** The path of the list item with section id {@code id} in {@code doc}, or {@code null}. */
  private String ownerIn(SpecDocument doc, String id) {
    for (String lst : doc.listPaths()) {
      for (String item : doc.listItems(lst)) {
        if (itemId(doc, item).equals(id)) {
          return item;
        }
      }
    }
    return null;
  }

  // --- one pair -----------------------------------------------------------------

  /** Compares one pair, adding its findings at {@code order}. */
  public void comparePair(SpecSyncPair pair, int order) {
    String bpName = set.nameOf(set.blueprintRoot);
    String dtName = set.nameOf(pair.detailRoot);
    if (bpName == null || dtName == null) {
      return; // not started
    }
    SpecDocument bp = set.get(bpName);
    SpecDocument dt = set.get(dtName);
    String bpRoot = set.blueprintRoot;

    Map<String, String> bpAnchors = new LinkedHashMap<>();
    for (String a : expand(bp, pair.blueprintAnchor)) {
      bpAnchors.put(anchorKey(bp, a), a);
    }
    Map<String, String> dtAnchors = new HashMap<>();
    for (String a : expand(dt, pair.detailAnchor)) {
      dtAnchors.put(anchorKey(dt, a), a);
    }
    // A pair the Phase 3 document has not written yet is not started, never
    // findings: it is what prefill fills, and backfill must not take its
    // emptiness for removals.
    boolean started = false;
    for (String a : dtAnchors.values()) {
      if (dt.hasValuesUnder(a)) {
        started = true;
        break;
      }
    }
    if (!started) {
      notStartedPairs.add(pair.sectionId);
      return;
    }
    List<String> bpNested = null;
    List<String> dtNested = null;
    for (Map.Entry<String, String> e : bpAnchors.entrySet()) {
      String ba = e.getValue();
      String da = dtAnchors.get(e.getKey());
      if (da == null) {
        continue; // the outer list reports it
      }
      if (bpNested == null) {
        bpNested = nested(pair, bp, true);
        dtNested = nested(pair, dt, false);
      }
      SpecSetSide b = collect(bpName, bp, bpRoot, ba, pair, beneath(bpNested, ba));
      SpecSetSide d = collect(dtName, dt, pair.detailRoot, da, pair, beneath(dtNested, da));
      new PairCompare(pair, order, b, d, bp, dt).run();
    }
  }

  /** The anchors of the other pairs (nested pairs are compared on their own). */
  private List<String> nested(SpecSyncPair pair, SpecDocument doc, boolean blueprintSide) {
    List<String> o = new ArrayList<>();
    for (SpecSyncPair other : set.pairs()) {
      if (other != pair && (blueprintSide || other.detailRoot.equals(pair.detailRoot))) {
        o.addAll(expand(doc, blueprintSide ? other.blueprintAnchor : other.detailAnchor));
      }
    }
    return o;
  }

  private static List<String> beneath(List<String> all, String anchor) {
    List<String> o = new ArrayList<>();
    for (String p : all) {
      if (p.startsWith(anchor + "/")) {
        o.add(p);
      }
    }
    return o;
  }

  private static String shape(String key) {
    return ITEM_BRACKETS.matcher(key).replaceAll("[]");
  }

  /** The distinct entries of {@code a} not in {@code b}, sorted. */
  private static List<String> sortedMinus(List<String> a, List<String> b) {
    TreeSet<String> o = new TreeSet<>();
    for (String x : a) {
      if (!b.contains(x)) {
        o.add(x);
      }
    }
    return new ArrayList<>(o);
  }

  /** The comparison of one anchor pair's two sides. */
  private final class PairCompare {
    final SpecSyncPair pair;
    final int order;
    final SpecSetSide b;
    final SpecSetSide d;
    final SpecDocument bp;
    final SpecDocument dt;
    final Map<String, String[]> listRel = new HashMap<>();
    final Map<String, String> fieldRelByShape = new HashMap<>();
    Places held;

    PairCompare(SpecSyncPair pair, int order, SpecSetSide b, SpecSetSide d, SpecDocument bp, SpecDocument dt) {
      this.pair = pair;
      this.order = order;
      this.b = b;
      this.d = d;
      this.bp = bp;
      this.dt = dt;
    }

    boolean isHeld(String bpPath, String fld) {
      return underAny(bpPath, held.prefixes) || (fld != null && held.fields.contains(bpPath + "#" + fld));
    }

    SpecSyncPlace place(SpecSetSide s, String key, String fld, String value) {
      SpecSetValue v = s.values.get(key);
      String path;
      String field = fld;
      String val = value;
      boolean pending = false;
      if (v != null) {
        path = v.path;
        if (fld == null) {
          field = v.field;
        }
        if (value == null) {
          val = v.value;
        }
        pending = v.pending;
      } else if (key.startsWith("i:")) {
        path = pathOn(s, key.substring(2));
      } else {
        path = pathOn(s, stripKind(key));
      }
      return new SpecSyncPlace(s.name, rootSeg(s.root), path, field, val, pending);
    }

    void emit(
        SpecSyncCode code,
        String key,
        String message,
        boolean heldHere,
        String fld,
        String bValue,
        String dValue,
        SpecSyncResolution resolution) {
      SpecSyncHolder holder = heldHere ? SpecSyncHolder.BLUEPRINT : SpecSyncHolder.DETAIL;
      if (resolution == null) {
        resolution = heldHere ? SpecSyncResolution.AGENT : SpecSyncResolution.BACKFILL;
      }
      add(
          order,
          key,
          new SpecSyncFinding(
              code,
              pair.sectionId,
              place(b, key, fld, bValue),
              place(d, key, fld, dValue),
              holder,
              resolution,
              message),
          b,
          d);
    }

    void run() {
      SpecSync sync = pair.sync;
      Map<String, String> fieldRel = new HashMap<>();
      List<SpecListRelation> relations = sync != null ? sync.relations : List.of();
      List<String> heldHere = sync != null ? sync.heldHere : List.of();
      for (SpecListRelation r : relations) {
        SpecPlaceResolution res = SpecLinkValidator.resolvePlaceAt(refl, r.place, b.anchor);
        if (res == null) {
          continue;
        }
        for (String p : expand(bp, res.path)) {
          String k = key(bp, b.anchor, p);
          if (res.kind == SpecPlaceKind.LIST) {
            listRel.put(k, new String[] {r.relation, r.where});
          } else if (res.kind == SpecPlaceKind.FORM_FIELD) {
            fieldRel.put(k + "#" + res.field(), r.relation);
          }
        }
      }
      // A relation stated for a form field is the same for every element: match
      // it by its key with item ids dropped.
      for (Map.Entry<String, String> e : fieldRel.entrySet()) {
        fieldRelByShape.put(shape(e.getKey()), e.getValue());
      }
      held = places(bp, heldHere, b.anchor);
      List<String> oneSided = elements();
      values(oneSided);
    }

    /** The elements only one side holds; their keys. */
    List<String> elements() {
      List<String> oneSided = new ArrayList<>();
      for (String k : sortedKeysOf(b.items, d.items)) {
        if (k.isEmpty()) {
          continue;
        }
        boolean inB = b.items.containsKey(k);
        boolean inD = d.items.containsKey(k);
        if (inB == inD) {
          continue;
        }
        boolean beneathOther = false;
        for (String o : oneSided) {
          if (k.startsWith(o + "/")) {
            beneathOther = true;
            break;
          }
        }
        if (beneathOther) {
          continue;
        }
        oneSided.add(k);
        // `LIST[ID]` (every item key); a key without the brackets names its
        // element by its last segment.
        int bracket = k.lastIndexOf('[');
        String parentList;
        if (bracket < 0) {
          int slash = k.lastIndexOf('/');
          parentList = slash >= 0 ? k.substring(0, slash) : "";
        } else {
          parentList = k.substring(0, bracket);
        }
        String[] rel = listRel.get(parentList);
        String relation = rel != null ? rel[0] : "equal";
        String itemPath = inB ? b.items.get(k) : d.items.get(k);
        SpecDocument doc = inB ? bp : dt;
        if (rel != null && rel[1] != null && !rel[1].isEmpty()) {
          SpecPlaceFilter flt = SpecPlaceFilter.tryParse(rel[1]);
          if (flt != null && flt.field != null && !flt.field.isEmpty()
              && !flt.matches(ownValues(doc, itemPath, flt.field))) {
            relation = "equal";
          }
        }
        String id = bracket < 0 ? k.substring(k.lastIndexOf('/') + 1) : k.substring(bracket + 1, k.length() - 1);
        String heldPath = inB ? itemPath : pathOn(b, k);
        boolean heldHere = isHeld(heldPath, null);
        String key = "i:" + k;
        if (inD && relation.equals("subset")) {
          emit(SpecSyncCode.SHARED_ELEMENT_MAY_BE_ADDED, key,
              id + " is only in " + d.name + "; under subset it may be added to " + b.name,
              heldHere, null, null, id, SpecSyncResolution.INFO);
        } else if (inD) {
          emit(SpecSyncCode.SHARED_ELEMENT_MISSING, key,
              id + " is in " + d.name + " and missing in " + b.name,
              heldHere, null, null, id, null);
        } else if (!relation.equals("superset")) {
          emit(SpecSyncCode.SHARED_ELEMENT_ONLY_IN_BLUEPRINT, key,
              id + " is only in " + b.name + "; " + d.name + " does not hold it",
              heldHere, null, id, null, SpecSyncResolution.AGENT);
        }
      }
      return oneSided;
    }

    void values(List<String> oneSided) {
      for (String k : sortedKeysOf(b.values, d.values)) {
        String rel = stripKind(k);
        boolean beneathOneSided = false;
        for (String o : oneSided) {
          if (rel.equals(o) || rel.startsWith(o + "/")) {
            beneathOneSided = true;
            break;
          }
        }
        if (beneathOneSided) {
          continue;
        }
        SpecSetValue vb = b.values.get(k);
        SpecSetValue vd = d.values.get(k);
        FormFieldSpec spec = null;
        String fld = null;
        String bValue = "";
        String dValue = "";
        if (vb != null) {
          spec = vb.spec;
          fld = vb.field;
          bValue = vb.value;
        }
        if (vd != null) {
          if (spec == null) {
            spec = vd.spec;
          }
          if (fld == null) {
            fld = vd.field;
          }
          dValue = vd.value;
        }
        String heldPath = vb != null ? vb.path : pathOn(b, stripKind(k));
        boolean heldHere = isHeld(heldPath, fld);
        if (spec != null && spec.multiple && !isEmpty(spec.refersTo)) {
          String relation = fieldRelByShape.getOrDefault(shape(k.substring(2)), "equal");
          List<String> ib = SpecLinkValidator.linkIds(bValue);
          List<String> idd = SpecLinkValidator.linkIds(dValue);
          for (String x : sortedMinus(idd, ib)) {
            boolean may = relation.equals("subset");
            emit(
                may ? SpecSyncCode.SHARED_ELEMENT_MAY_BE_ADDED : SpecSyncCode.SHARED_ELEMENT_MISSING,
                k,
                x + " is named in " + d.name + " and not in " + b.name,
                heldHere, fld, nonEmpty(bValue), x, may ? SpecSyncResolution.INFO : null);
          }
          if (!relation.equals("superset")) {
            for (String x : sortedMinus(ib, idd)) {
              emit(SpecSyncCode.SHARED_ELEMENT_ONLY_IN_BLUEPRINT, k,
                  x + " is named only in " + b.name, heldHere, fld, x, nonEmpty(dValue),
                  SpecSyncResolution.AGENT);
            }
          }
          continue;
        }
        if (bValue.isEmpty() && dValue.isEmpty()) {
          continue;
        }
        if (sameTyped(bValue, dValue, spec)) {
          continue;
        }
        String what = fld != null ? "form field \"" + fld + "\"" : "the value";
        if (bValue.isEmpty()) {
          emit(SpecSyncCode.SHARED_VALUE_MISSING, k,
              what + " is filled in " + d.name + " and empty in " + b.name, heldHere, fld, null, null, null);
        } else if (dValue.isEmpty()) {
          emit(SpecSyncCode.SHARED_VALUE_ONLY_IN_BLUEPRINT, k,
              what + " is filled only in " + b.name + "; " + d.name + " leaves it empty",
              heldHere, fld, null, null, SpecSyncResolution.AGENT);
        } else {
          SpecSyncCode code = valueDifference(bValue, dValue);
          // Only where backfill would overwrite the Blueprint: a value the
          // Blueprint holds (heldHere) is the agent's already.
          if (code == SpecSyncCode.SHARED_VALUE_DIFFERS
              && !heldHere
              && isText(spec)
              && !coveredBy(bValue, dValue)) {
            code = SpecSyncCode.SHARED_VALUE_BLUEPRINT_SAYS_MORE;
          }
          String how =
              code == SpecSyncCode.SHARED_VALUE_DIFFERS_IN_WHITESPACE
                  ? " in whitespace only"
                  : code == SpecSyncCode.SHARED_VALUE_DIFFERS_IN_NOTATION
                      ? " in notation only"
                      : code == SpecSyncCode.SHARED_VALUE_BLUEPRINT_SAYS_MORE
                          ? ", and the text in " + b.name + " says more"
                          : "";
          String message =
              what + " differs" + how + ": \"" + bValue + "\" in " + b.name + ", \"" + dValue + "\" in "
                  + d.name;
          if (heldHere) {
            message += " (held in " + b.name + ")";
          }
          emit(code, k, message, heldHere, fld, null, null,
              code == SpecSyncCode.SHARED_VALUE_BLUEPRINT_SAYS_MORE ? SpecSyncResolution.AGENT : null);
        }
      }
    }
  }

  private static boolean isEmpty(List<String> list) {
    return list == null || list.isEmpty();
  }

  private static String nonEmpty(String s) {
    return s.isEmpty() ? null : s;
  }

  /** The values a row's own forms ({@code <row>/<member>}) hold in {@code fld}. */
  List<String> ownValues(SpecDocument doc, String row, String fld) {
    Map<String, List<String>> index = forms.get(doc);
    if (index == null) {
      index = new HashMap<>();
      for (String p : sorted(doc.formPaths())) {
        int slash = p.lastIndexOf('/');
        if (slash > 0) {
          index.computeIfAbsent(p.substring(0, slash), k -> new ArrayList<>()).add(p);
        }
      }
      forms.put(doc, index);
    }
    List<String> o = new ArrayList<>();
    for (String p : index.getOrDefault(row, List.of())) {
      String v = doc.formField(p, fld);
      if (v != null) {
        o.add(reviewed(v));
      }
    }
    return o;
  }

  // --- derived changes and pending marks ------------------------------------------

  /**
   * What a marked dry run of {@code deriveFields} would do in each document:
   * every change it would write, resolved by running it
   * ({@link SpecSyncCode#DERIVED_CHANGE_PENDING}), and every change it cannot
   * mark exactly, left for the agent ({@link SpecSyncCode#UNMARKABLE}). The
   * finding names the step, the kind and the place; the marked new value
   * carries the run's time, so it is not part of the report.
   */
  void derivedScan(int order) {
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String root = rootSeg(set.rootOf(name));
      SpecDeriveOptions options = new SpecDeriveOptions();
      options.marked = true;
      options.dryRun = true;
      SpecDeriveResult derived = SpecDeriveFields.deriveFields(set.model, doc, options);
      for (SpecDeriveChange ch : derived.changes) {
        SpecSyncPlace p = new SpecSyncPlace(name, root, ch.path, ch.field, null, false);
        String what;
        if (SpecDeriveChange.ROW_ADDED.equals(ch.kind)) {
          what = "add a row";
        } else if (SpecDeriveChange.ROW_REMOVED.equals(ch.kind)) {
          what = "remove a row";
        } else if (ch.field == null) {
          what = "write the value";
        } else {
          what = "write form field \"" + ch.field + "\"";
        }
        add(
            order,
            name + " " + ch.path + " " + (ch.field == null ? "" : ch.field) + " " + ch.kind,
            new SpecSyncFinding(
                SpecSyncCode.DERIVED_CHANGE_PENDING, "", p, p, SpecSyncHolder.DETAIL,
                SpecSyncResolution.DERIVE_FIELDS,
                "deriveFields would " + what + " at " + ch.path + " in " + name
                    + " (step " + ch.step + ")"),
            null,
            null);
      }
      for (SpecValidationError u : derived.unresolved) {
        if (u.code != SpecValidationCode.UNMARKABLE) {
          continue;
        }
        SpecSyncPlace p = new SpecSyncPlace(name, root, u.path, null, null, false);
        add(
            order,
            name + " " + u.path,
            new SpecSyncFinding(
                SpecSyncCode.UNMARKABLE, "", p, p, SpecSyncHolder.DETAIL, SpecSyncResolution.AGENT,
                u.message + " (in " + name + ")"),
            null,
            null);
      }
    }
  }

  /** Lists every value of every document that holds pending change marks. */
  void pendingScan(int order) {
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String root = rootSeg(set.rootOf(name));
      for (String p : sorted(doc.contentPaths())) {
        flagPending(order, name, root, p, null, or(doc.content(p)));
      }
      for (String p : sorted(doc.formPaths())) {
        for (String f : sorted(doc.formFieldNames(p))) {
          flagPending(order, name, root, p, f, or(doc.formField(p, f)));
        }
      }
      for (String p : sorted(doc.headlinePaths())) {
        flagPending(order, name, root, p, null, or(doc.headline(p)));
      }
    }
  }

  private void flagPending(int order, String name, String root, String path, String fld, String raw) {
    if (!isPending(raw)) {
      return;
    }
    SpecSyncPlace p = new SpecSyncPlace(name, root, path, fld, reviewed(raw), true);
    String what = fld != null ? "form field \"" + fld + "\"" : "the value";
    add(
        order,
        name + " " + path + " " + or(fld),
        new SpecSyncFinding(
            SpecSyncCode.PENDING_REVIEW, "", p, p, SpecSyncHolder.DETAIL, SpecSyncResolution.INFO,
            what + " at " + path + " in " + name + " holds pending change marks"),
        null,
        null);
  }

  // --- links across two documents ------------------------------------------------

  /** Every class instance of a document of root {@code typeName}: path and class. */
  private List<Map.Entry<String, SpecClass>> instances(SpecDocument doc, String typeName) {
    List<Map.Entry<String, SpecClass>> o = new ArrayList<>();
    SpecClass cls = refl.classNamed(typeName);
    if (cls != null) {
      walk(doc, cls, rootSeg(typeName), new HashSet<>(), o);
    }
    return o;
  }

  private void walk(
      SpecDocument doc, SpecClass cls, String path, Set<String> onPath, List<Map.Entry<String, SpecClass>> o) {
    o.add(Map.entry(path, cls));
    for (SpecField f : cls.fields) {
      if (f.hasAnnotation("Reference")) {
        continue;
      }
      String member = path + "/" + refl.fieldSegment(f);
      if (f.kind == SpecFieldKind.LIST && f.elementIsComplex) {
        SpecClass el = refl.classNamed(f.elementType);
        if (el == null) {
          continue;
        }
        for (String item : doc.listItems(member)) {
          walk(doc, el, item, new HashSet<>(), o);
        }
      } else if (f.kind == SpecFieldKind.COMPLEX || f.kind == SpecFieldKind.SECTION) {
        SpecClass child = refl.classNamed(f.type == null ? "" : f.type.replace("?", ""));
        if (child == null || onPath.contains(child.name)) {
          continue;
        }
        Set<String> next = new HashSet<>(onPath);
        next.add(cls.name);
        walk(doc, child, member, next, o);
      }
    }
  }

  /**
   * The document a registry class is read in: the one whose root details it (a
   * populated root other than the Blueprint's that reaches it), else the
   * Blueprint ({@code null} for none).
   */
  private String registryDocument(String sectionId) {
    if (registryDocs.containsKey(sectionId)) {
      return registryDocs.get(sectionId);
    }
    String hit = computeRegistryDocument(sectionId);
    registryDocs.put(sectionId, hit);
    return hit;
  }

  private String computeRegistryDocument(String sectionId) {
    Set<String> classes = new HashSet<>();
    for (SpecClass cls : refl.model.classes.values()) {
      if (sectionId != null && sectionId.equals(cls.sectionId)) {
        classes.add(cls.name);
      }
    }
    String blueprint = null;
    for (String name : set.names()) {
      String root = set.rootOf(name);
      Set<String> r = reach.computeIfAbsent(root, refl::reachableClassNames);
      boolean reaches = false;
      for (String c : r) {
        if (classes.contains(c)) {
          reaches = true;
          break;
        }
      }
      if (!reaches) {
        continue;
      }
      if (root.equals(set.blueprintRoot)) {
        blueprint = name;
      } else {
        return name;
      }
    }
    return blueprint;
  }

  /** The identity of {@code item} as {@code target} ({@code SID.field}) names it, {@code null} when it has none. */
  private String identity(SpecDocument doc, String item, String target) {
    String fld = target.substring(target.indexOf('.') + 1);
    if (fld.equals(SpecSectionId.K_SECTION_ID_SLOT)) {
      return itemId(doc, item);
    }
    List<String> values = ownValues(doc, item, fld);
    return values.isEmpty() ? null : values.get(0);
  }

  /** The entry of {@code doc} that {@code refersTo} names {@code id} by, {@code null} when none. */
  private String entry(SpecDocument doc, List<String> refersTo, String id) {
    Map<String, Map<String, String>> byTarget = entries.computeIfAbsent(doc, k -> new HashMap<>());
    for (String t : refersTo) {
      Map<String, String> index = byTarget.get(t);
      if (index == null) {
        index = new HashMap<>();
        String sid = t.split("\\.", -1)[0];
        for (String lst : sorted(doc.listPaths())) {
          for (String item : doc.listItems(lst)) {
            SpecResolution r = refl.resolve(item);
            if (r == null || r.targetClass == null || !sid.equals(r.targetClass.sectionId)) {
              continue;
            }
            String name = identity(doc, item, t);
            if (name != null) {
              index.putIfAbsent(name, item);
            }
          }
        }
        byTarget.put(t, index);
      }
      String hit = index.get(id);
      if (hit != null) {
        return hit;
      }
    }
    return null;
  }

  private String nearestItem(String path) {
    String p = path;
    while (true) {
      if (isItem(p)) {
        return p;
      }
      int slash = p.lastIndexOf('/');
      if (slash < 0) {
        return null;
      }
      p = p.substring(0, slash);
    }
  }

  /**
   * Adds the findings of the links across two documents, summaries and
   * inverses, at {@code order}; {@code pairs} (non-null) keeps those of the
   * classes with those section ids.
   */
  public void crossChecks(Set<String> pairs, int order) {
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String root = set.rootOf(name);
      for (Map.Entry<String, SpecClass> in : instances(doc, root)) {
        SpecClass cls = in.getValue();
        String pairId = cls.sectionId == null || cls.sectionId.isEmpty() ? cls.name : cls.sectionId;
        if (pairs != null && !pairs.contains(pairId)) {
          continue;
        }
        for (SpecField f : cls.fields) {
          String member = in.getKey() + "/" + refl.fieldSegment(f);
          SpecSummaryOf s = f.summaryOf();
          if (s != null && present(s.document) && f.kind == SpecFieldKind.LIST) {
            crossSummaryRows(order, pairId, name, doc, member, s);
          }
          for (FormFieldSpec ff : f.formFields) {
            if (ff.summaryOf != null && present(ff.summaryOf.document)) {
              crossSummaryField(order, pairId, name, doc, member, ff);
            }
            if (ff.inverseOf != null && !ff.inverseOf.symmetric()) {
              crossInverse(order, pairId, name, doc, member, ff);
            }
          }
        }
      }
    }
    crossProse(pairs, order);
    crossReferences(pairs, order);
  }

  /**
   * The section ids a value's prose names in another document's registries
   * ({@link SpecSyncCode#CROSS_PROSE_REFERENCE_DANGLING}): a bare id whose stem
   * the document's own roots do not reach, and a link into another document,
   * resolved against every document of the set. Decidable only for an id of a
   * registry some document of the set reaches; others are left alone.
   */
  private void crossProse(Set<String> pairs, int order) {
    Map<String, SpecValidator.SectionIdNames> names = new HashMap<>();
    Set<String> allRoots = new java.util.LinkedHashSet<>();
    for (String name : set.names()) {
      names.put(name, SpecValidator.specSectionIdNames(refl, Set.of(set.rootOf(name))));
      allRoots.add(set.rootOf(name));
    }
    SpecValidator.SectionIdNames setNames = SpecValidator.specSectionIdNames(refl, allRoots);
    Set<String> known = new HashSet<>(setNames.fixed);
    for (String name : set.names()) {
      known.addAll(SpecValidator.specItemSectionIds(refl, set.get(name)));
    }
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String pair = null;
      for (SpecRoot r : refl.model.roots) {
        if (r.type.equals(set.rootOf(name))) {
          pair = r.sectionId;
          break;
        }
      }
      if (pair == null) {
        pair = name;
      }
      if (pairs != null && !pairs.contains(pair)) {
        continue;
      }
      SpecValidator.SectionIdNames own = names.get(name);
      for (SpecValidator.ProseValue v : SpecValidator.specProseValues(refl, doc)) {
        if (!v.text.contains("-")) {
          continue;
        }
        SpecValueMarkdown.ProseReferences refs = SpecValueMarkdown.specProseReferences(v.text);
        Set<String> seen = new HashSet<>();
        List<String> candidates = new ArrayList<>();
        for (String id : refs.bare) {
          if (!own.inScopeStem(id)) {
            candidates.add(id);
          }
        }
        for (String[] link : refs.links) {
          candidates.add(link[0]);
        }
        for (String id : candidates) {
          if (known.contains(id) || !setNames.inScopeStem(id)) {
            continue;
          }
          if (!seen.add(id)) {
            continue;
          }
          String where = v.field == null ? "the text" : "form field \"" + v.field + "\"";
          cross(
              order,
              SpecSyncCode.CROSS_PROSE_REFERENCE_DANGLING,
              pair,
              place(name, v.path, v.field, id),
              place(null, "", null, id),
              where + " in " + name + " names " + id + ", which no document of the set declares");
        }
      }
    }
  }

  /**
   * The reference fields a document cannot check alone
   * ({@link SpecSyncCode#CROSS_REFERENCE_DANGLING}): a {@code refersTo} field
   * whose target registries are not all in the document's scope (its instance
   * tier skips it), resolved against the declarations of every document of the
   * set, ids and headlines alike. Decidable only when every target registry is
   * in the scope of some document of the set; others are left alone, and so is
   * a place a pair gives the document alone ({@code detailOnly}).
   */
  private void crossReferences(Set<String> pairs, int order) {
    Map<String, Set<String>> scopes = new HashMap<>();
    Set<String> setScope = new HashSet<>();
    for (String name : set.names()) {
      Set<String> s = SpecValidator.specRegistryScope(refl, set.get(name));
      scopes.put(name, s);
      setScope.addAll(s);
    }
    Map<String, Set<String>> declared = new HashMap<>();
    Map<String, Map<String, String>> headlines = new HashMap<>();
    for (String name : set.names()) {
      SpecValidator.ReferenceDeclarations d =
          SpecValidator.specReferenceDeclarations(refl, set.get(name));
      d.declared.forEach((k, v) -> declared.computeIfAbsent(k, x -> new HashSet<>()).addAll(v));
      d.headlines.forEach(
          (k, v) -> headlines.computeIfAbsent(k, x -> new java.util.LinkedHashMap<>()).putAll(v));
    }
    Map<String, Map<String, String>> aliasCache = new HashMap<>();
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String pair = null;
      for (SpecRoot r : refl.model.roots) {
        if (r.type.equals(set.rootOf(name))) {
          pair = r.sectionId;
          break;
        }
      }
      if (pair == null) {
        pair = name;
      }
      if (pairs != null && !pairs.contains(pair)) {
        continue;
      }
      Set<String> own = scopes.get(name);
      // A place the model gives the document alone (`@SyncedWith` detailOnly)
      // is the document's own, not a value of the Blueprint's registries.
      List<String> local = new ArrayList<>();
      Set<String> localFields = new HashSet<>();
      for (SpecSyncPair p : set.pairs()) {
        if (!p.detailRoot.equals(set.rootOf(name))) {
          continue;
        }
        for (String anchor : expand(doc, p.detailAnchor)) {
          Places skip = places(doc, p.sync != null ? p.sync.detailOnly : List.of(), anchor);
          local.addAll(skip.prefixes);
          localFields.addAll(skip.fields);
        }
      }
      for (SpecValidator.ReferenceValue r : SpecValidator.specReferenceValues(refl, doc)) {
        if (localFields.contains(r.path + "#" + r.field.name) || underAny(r.path, local)) {
          continue;
        }
        List<String> targets = r.field.refersTo;
        boolean allOwn = true;
        boolean allSet = true;
        for (String t : targets) {
          String reg = SpecValidator.specRegistrySectionId(t);
          allOwn &= own.contains(reg);
          allSet &= setScope.contains(reg);
        }
        if (allOwn) {
          continue; // its own tier decides
        }
        if (!allSet) {
          continue; // undecidable
        }
        Map<String, String> aliases =
            aliasCache.computeIfAbsent(
                String.join(",", targets),
                k -> {
                  Map<String, String> union = new java.util.LinkedHashMap<>();
                  for (String t : targets) {
                    Map<String, String> h = headlines.get(t);
                    if (h != null) {
                      union.putAll(h);
                    }
                  }
                  return SpecReferenceAliases.specReferenceAliases(union);
                });
        Set<String> seen = new HashSet<>();
        for (String segment : r.value.split(",", -1)) {
          String id = segment.trim();
          if (id.isEmpty() || !seen.add(id)) {
            continue;
          }
          boolean resolves = aliases.containsKey(id);
          for (String t : targets) {
            Set<String> ids = declared.get(t);
            if (ids != null && ids.contains(id)) {
              resolves = true;
              break;
            }
          }
          if (resolves) {
            continue;
          }
          cross(
              order,
              SpecSyncCode.CROSS_REFERENCE_DANGLING,
              pair,
              place(name, r.path, r.field.name, id),
              place(null, "", null, id),
              "form field \"" + r.field.name + "\" in " + name + " references \"" + id
                  + "\", which no document of the set declares in "
                  + String.join(", ", targets));
        }
      }
    }
  }

  private static boolean present(String s) {
    return s != null && !s.isEmpty();
  }

  /** One detail element of a cross summary: its item and id. */
  private static final class Element {
    final String item;
    final String id;

    Element(String item, String id) {
      this.item = item;
      this.id = id;
    }
  }

  /** The detail elements of a cross summary. */
  private static final class Detail {
    final String name;
    final SpecDocument doc;
    final List<Element> elements;

    Detail(String name, SpecDocument doc, List<Element> elements) {
      this.name = name;
      this.doc = doc;
      this.elements = elements;
    }
  }

  /** The detail of a cross summary, {@code null} when the detail is not started or does not resolve. */
  private Detail crossDetail(SpecSummaryOf s) {
    String name = set.nameOf(s.document);
    if (name == null) {
      return null; // not started
    }
    SpecDocument doc = set.get(name);
    String seg = rootSeg(set.rootOf(name));
    SpecPlaceResolution r = null;
    int slash = s.detail.indexOf('/');
    if (slash < 0) {
      r = SpecLinkValidator.resolvePlaceAt(refl, s.detail, seg);
    } else {
      SpecPlaceResolution head = SpecLinkValidator.resolvePlaceAt(refl, s.detail.substring(0, slash), seg);
      if (head == null) {
        return null;
      }
      String scope = head.kind == SpecPlaceKind.LIST ? head.path + "-*" : head.path;
      List<String> concrete = expand(doc, scope);
      if (!concrete.isEmpty()) {
        SpecPlace p = SpecPlace.tryParse(s.detail.substring(slash + 1));
        if (p == null) {
          return null;
        }
        try {
          r = p.resolve(refl, concrete.get(0));
        } catch (SpecPlaceException e) {
          return null;
        }
      }
    }
    if (r == null || r.kind != SpecPlaceKind.LIST) {
      return null;
    }
    List<Element> elements = new ArrayList<>();
    Map<String, Integer> seen = new HashMap<>();
    for (String lst : expand(doc, r.path)) {
      for (String item : doc.listItems(lst)) {
        Element e = new Element(item, itemId(doc, item));
        Integer at = seen.get(item);
        if (at != null) {
          elements.set(at, e);
          continue;
        }
        seen.put(item, elements.size());
        elements.add(e);
      }
    }
    return new Detail(name, doc, elements);
  }

  private SpecSyncPlace place(String name, String path, String fld, String value) {
    String root = name != null ? rootSeg(set.rootOf(name)) : "";
    return new SpecSyncPlace(name, root, path, fld, value, false);
  }

  private void cross(int order, SpecSyncCode code, String pair, SpecSyncPlace here, SpecSyncPlace there, String message) {
    String document = here.document == null ? "None" : here.document;
    add(
        order,
        document + " " + here.path + " " + or(here.field) + " " + there.valueOr(),
        new SpecSyncFinding(code, pair, here, there, SpecSyncHolder.DETAIL, SpecSyncResolution.AGENT, message),
        null,
        null);
  }

  private static String listOf(List<Element> elements) {
    if (elements.isEmpty()) {
      return "";
    }
    String first = elements.get(0).item;
    return first.substring(0, first.lastIndexOf('-'));
  }

  private void crossSummaryRows(int order, String pair, String name, SpecDocument doc, String lst, SpecSummaryOf s) {
    Detail det = crossDetail(s);
    if (det == null) {
      return;
    }
    Map<String, String> byId = new HashMap<>();
    for (Element e : det.elements) {
      byId.put(e.id, e.item);
    }
    Map<String, String> named = new HashMap<>();
    for (String row : doc.listItems(lst)) {
      List<String> ids = present(s.match) ? matchIds(doc, s.match, row) : List.of(itemId(doc, row));
      for (String id : ids) {
        String target = byId.get(id);
        if (target == null) {
          cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
              place(name, row, null, id),
              place(det.name, listOf(det.elements), null, id),
              "the summary row names " + id + ", which is no element of " + s.detail + " in " + det.name);
          continue;
        }
        String prev = named.get(id);
        if (prev != null) {
          cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
              place(name, row, null, id),
              place(det.name, target, null, id),
              "the summary row names " + id + ", which " + prev + " names already");
          continue;
        }
        named.put(id, row);
        for (Map.Entry<String, String> rp : s.repeats.entrySet()) {
          ValueAt mine = valueAt(doc, rp.getKey(), row);
          ValueAt theirs = valueAt(det.doc, rp.getValue(), target);
          if (mine == null || theirs == null || mine.value.isEmpty()) {
            continue;
          }
          if (!mine.value.equals(theirs.value)) {
            cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
                place(name, mine.path, mine.field, mine.value),
                place(det.name, theirs.path, theirs.field, theirs.value),
                rp.getKey() + " repeats " + rp.getValue() + " of " + id + " as \"" + mine.value
                    + "\", but " + det.name + " holds \"" + theirs.value + "\"");
          }
        }
      }
    }
    if ("equal".equals(s.relation)) {
      for (Element e : det.elements) {
        if (named.containsKey(e.id)) {
          continue;
        }
        cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
            place(name, lst, null, null),
            place(det.name, e.item, null, e.id),
            "the detail element " + e.id + " of " + det.name + " is named by no row of " + lst
                + " (relation: equal)");
      }
    }
  }

  private List<String> matchIds(SpecDocument doc, String place, String row) {
    ValueAt v = valueAt(doc, place, row);
    return v == null ? List.of() : SpecLinkValidator.linkIds(v.value);
  }

  /** The value of a place under a concrete anchor. */
  private static final class ValueAt {
    final String path;
    final String value;
    final String field;

    ValueAt(String path, String value, String field) {
      this.path = path;
      this.value = value;
      this.field = field;
    }
  }

  /** The value of {@code place} under the concrete {@code anchor}, {@code null} when it does not resolve to one path. */
  private ValueAt valueAt(SpecDocument doc, String place, String anchor) {
    SpecPlaceResolution r = SpecLinkValidator.resolvePlaceAt(refl, place, anchor);
    if (r == null) {
      return null;
    }
    List<String> paths = expand(doc, r.path);
    if (paths.size() != 1) {
      return null;
    }
    String p = paths.get(0);
    String raw = "";
    switch (r.kind) {
      case FORM_FIELD:
        raw = or(doc.formField(p, r.field()));
        break;
      case CONTENT:
        raw = or(doc.content(p));
        break;
      case HEADLINE:
        raw = or(doc.headline(p));
        break;
      case SECTION_ID:
        if (isItem(p)) {
          raw = itemId(doc, p);
        }
        break;
      default:
        break;
    }
    return new ValueAt(p, reviewed(raw), r.field());
  }

  private void crossSummaryField(int order, String pair, String name, SpecDocument doc, String form, FormFieldSpec ff) {
    String raw = doc.formField(form, ff.name);
    if (raw == null) {
      return;
    }
    SpecSummaryOf s = ff.summaryOf;
    Detail det = crossDetail(s);
    if (det == null) {
      return;
    }
    Set<String> known = new HashSet<>();
    for (Element e : det.elements) {
      known.add(e.id);
    }
    Set<String> seen = new HashSet<>();
    for (String id : SpecLinkValidator.linkIds(reviewed(raw))) {
      boolean fresh = seen.add(id);
      if (!known.contains(id) || !fresh) {
        String message =
            known.contains(id)
                ? "form field \"" + ff.name + "\" names " + id + " twice"
                : "form field \"" + ff.name + "\" names " + id + ", which is no element of " + s.detail
                    + " in " + det.name;
        cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
            place(name, form, ff.name, id),
            place(det.name, listOf(det.elements), null, id),
            message);
      }
    }
    if ("equal".equals(s.relation)) {
      for (Element e : det.elements) {
        if (seen.contains(e.id)) {
          continue;
        }
        cross(order, SpecSyncCode.CROSS_SUMMARY_MISMATCH, pair,
            place(name, form, ff.name, null),
            place(det.name, e.item, null, e.id),
            "the detail element " + e.id + " of " + det.name + " is not named in \"" + ff.name
                + "\" (relation: equal)");
      }
    }
  }

  private String sidOf(String p) {
    SpecResolution res = refl.resolve(p);
    return res != null && res.targetClass != null ? res.targetClass.sectionId : null;
  }

  private static List<String> refersTo(FormFieldSpec ff) {
    return ff.refersTo == null ? List.of() : ff.refersTo;
  }

  private static String head(String target) {
    return target.split("\\.", -1)[0];
  }

  private void crossInverse(int order, String pair, String name, SpecDocument doc, String form, FormFieldSpec ff) {
    String raw = doc.formField(form, ff.name);
    if (raw == null) {
      return;
    }
    String value = reviewed(raw);
    if (value.isEmpty()) {
      return;
    }
    SpecInverseOf inv = ff.inverseOf;
    for (String b : SpecLinkValidator.linkIds(value)) {
      // The document the named entry is read in.
      List<String> registries = new ArrayList<>();
      for (String t : refersTo(ff)) {
        String r = head(t);
        if (!registries.contains(r)) {
          registries.add(r);
        }
      }
      for (String registry : registries) {
        String other = registryDocument(registry);
        if (other == null || other.equals(name)) {
          continue;
        }
        SpecDocument oDoc = set.get(other);
        List<String> targets = new ArrayList<>();
        for (String t : refersTo(ff)) {
          if (head(t).equals(registry)) {
            targets.add(t);
          }
        }
        String bPath = entry(oDoc, targets, b);
        if (bPath == null) {
          continue;
        }
        for (String end : inv.fields) {
          SpecPlaceResolution r = SpecLinkValidator.resolvePlaceAt(refl, end, bPath);
          if (r == null || r.formField == null) {
            continue;
          }
          // This field's entry, named as the other end names it, and read in
          // its own registry document only.
          Set<String> aClasses = new HashSet<>();
          for (String t : refersTo(r.formField)) {
            aClasses.add(head(t));
          }
          String a = nearestItem(form);
          while (a != null && !aClasses.contains(sidOf(a))) {
            int slash = a.lastIndexOf('/');
            a = slash < 0 ? null : nearestItem(a.substring(0, slash));
          }
          if (a == null) {
            continue;
          }
          if (!name.equals(registryDocument(sidOf(a)))) {
            continue;
          }
          String aId = null;
          for (String t : refersTo(r.formField)) {
            String v = identity(doc, a, t);
            if (v != null) {
              aId = v;
              break;
            }
          }
          if (aId == null) {
            continue;
          }
          List<String> ends = expand(oDoc, r.path);
          String fld = r.field();
          boolean namesBack = false;
          for (String p : ends) {
            if (SpecLinkValidator.linkIds(reviewed(or(oDoc.formField(p, fld)))).contains(aId)) {
              namesBack = true;
              break;
            }
          }
          if (!namesBack) {
            String endPath = ends.isEmpty() ? bPath : ends.get(0);
            cross(order, SpecSyncCode.CROSS_INVERSE_MISSING, pair,
                place(name, form, ff.name, b),
                place(other, endPath, r.field(), aId),
                "form field \"" + ff.name + "\" in " + name + " names " + b + ", but " + b + " in "
                    + other + " does not name " + aId + " back (" + String.join(", ", inv.fields) + ")");
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------------------
  // How two values differ (tom_specs_model_rules.md §9.7)
  // ---------------------------------------------------------------------------

  /**
   * The ASCII whitespace the comparison knows: space, tab, line feed, carriage
   * return, form feed, vertical tab. Every runtime reads the same six.
   */
  private static boolean isAsciiSpace(char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == 0x0B;
  }

  /** {@code s} with every run of ASCII whitespace one space and none at either end. */
  static String collapsedWhitespace(String s) {
    StringBuilder out = new StringBuilder();
    boolean pending = false;
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      if (isAsciiSpace(c)) {
        pending = out.length() > 0;
      } else {
        if (pending) {
          out.append(' ');
        }
        pending = false;
        out.append(c);
      }
    }
    return out.toString();
  }

  /**
   * The paragraphs of {@code s}: the text between blank lines, a blank line
   * being a line feed, then only spaces, tabs, carriage returns, form feeds and
   * vertical tabs, then a line feed.
   */
  private static List<String> valueParagraphs(String s) {
    List<String> out = new ArrayList<>();
    int start = 0;
    int i = 0;
    while (i < s.length()) {
      if (s.charAt(i) == '\n') {
        int j = i + 1;
        while (j < s.length() && isAsciiSpace(s.charAt(j)) && s.charAt(j) != '\n') {
          j++;
        }
        if (j < s.length() && s.charAt(j) == '\n') {
          out.add(s.substring(start, i));
          start = j + 1;
          i = j + 1;
          continue;
        }
      }
      i++;
    }
    out.add(s.substring(start));
    return out;
  }

  private static final String LEGACY_PROVENANCE_PREFIX = "_Extrapolated — see ";
  private static final String LEGACY_PROVENANCE_SUFFIX = "._";

  /** {@code s} with every Markdown link {@code [text](target)} replaced by its text. */
  private static String linkTexts(String s) {
    StringBuilder out = new StringBuilder();
    int i = 0;
    while (i < s.length()) {
      if (s.charAt(i) == '[') {
        int close = s.indexOf(']', i + 1);
        if (close >= 0 && close + 1 < s.length() && s.charAt(close + 1) == '(') {
          int k = close + 2;
          while (k < s.length() && s.charAt(k) != ')' && !isAsciiSpace(s.charAt(k))) {
            k++;
          }
          if (k < s.length() && s.charAt(k) == ')') {
            out.append(s, i + 1, close);
            i = k + 1;
            continue;
          }
        }
      }
      out.append(s.charAt(i));
      i++;
    }
    return out.toString();
  }

  /** {@code inner} split at every " > ", left to right, empty parts kept. */
  private static List<String> splitPath(String inner) {
    List<String> parts = new ArrayList<>();
    int start = 0;
    while (true) {
      int at = inner.indexOf(" > ", start);
      if (at < 0) {
        parts.add(inner.substring(start));
        return parts;
      }
      parts.add(inner.substring(start, at));
      start = at + 3;
    }
  }

  /**
   * {@code s} with every code span whose content is a section path (two or more
   * non-empty parts without whitespace joined by " > ") replaced by the path's
   * last part; any other code span keeps its content.
   */
  private static String sectionPathsToLast(String s) {
    StringBuilder out = new StringBuilder();
    int i = 0;
    while (i < s.length()) {
      if (s.charAt(i) == '`') {
        int close = s.indexOf('`', i + 1);
        if (close >= 0) {
          String inner = s.substring(i + 1, close);
          List<String> parts = splitPath(inner);
          boolean isPath = parts.size() >= 2;
          for (String p : parts) {
            if (p.isEmpty()) {
              isPath = false;
            }
            for (int q = 0; q < p.length(); q++) {
              if (isAsciiSpace(p.charAt(q))) {
                isPath = false;
              }
            }
          }
          out.append(isPath ? parts.get(parts.size() - 1) : inner);
          i = close + 1;
          continue;
        }
      }
      out.append(s.charAt(i));
      i++;
    }
    return out.toString();
  }

  /**
   * The words a value holds, in order, as the notation-only comparison reads
   * them ({@code tom_specs_model_rules.md} §9.7): the legacy provenance
   * paragraph read as its target, a link as its text, a section path as its
   * last part, and a word a maximal run of ASCII letters and digits and of
   * characters above U+007F.
   */
  static List<String> valueWords(String value) {
    List<String> paragraphs = new ArrayList<>();
    for (String p : valueParagraphs(value)) {
      String c = collapsedWhitespace(p);
      if (c.length() > LEGACY_PROVENANCE_PREFIX.length() + LEGACY_PROVENANCE_SUFFIX.length()
          && c.startsWith(LEGACY_PROVENANCE_PREFIX)
          && c.endsWith(LEGACY_PROVENANCE_SUFFIX)) {
        paragraphs.add(
            c.substring(LEGACY_PROVENANCE_PREFIX.length(), c.length() - LEGACY_PROVENANCE_SUFFIX.length()));
      } else {
        paragraphs.add(p);
      }
    }
    String text = sectionPathsToLast(linkTexts(String.join("\n\n", paragraphs)));
    List<String> words = new ArrayList<>();
    StringBuilder current = new StringBuilder();
    for (int i = 0; i < text.length(); i++) {
      char u = text.charAt(i);
      boolean isWord =
          (u >= '0' && u <= '9') || (u >= 'A' && u <= 'Z') || (u >= 'a' && u <= 'z') || u > 0x7F;
      if (isWord) {
        current.append(u);
      } else if (current.length() > 0) {
        words.add(current.toString());
        current.setLength(0);
      }
    }
    if (current.length() > 0) {
      words.add(current.toString());
    }
    return words;
  }

  /**
   * How two differing values of a shared place differ: in whitespace only, in
   * notation only (the same words in the same order), or in content.
   */
  static SpecSyncCode valueDifference(String a, String b) {
    if (collapsedWhitespace(a).equals(collapsedWhitespace(b))) {
      return SpecSyncCode.SHARED_VALUE_DIFFERS_IN_WHITESPACE;
    }
    if (valueWords(a).equals(valueWords(b))) {
      return SpecSyncCode.SHARED_VALUE_DIFFERS_IN_NOTATION;
    }
    return SpecSyncCode.SHARED_VALUE_DIFFERS;
  }
}
