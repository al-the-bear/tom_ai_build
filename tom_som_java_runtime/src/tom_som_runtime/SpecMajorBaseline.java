package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.function.Predicate;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The history reset at a major ({@code tom_specs_release_cycles.md} §RCY-MAJ) and the
 * clarification merge that follows it (§RCY-DEF-MRG) — a port of {@code spec_major_baseline.dart};
 * the file's functions are this class's static members, an instance is what {@link
 * #majorBaseline} answers.
 *
 * <ul>
 *   <li>{@link #majorBaseline} writes the <b>baseline entry</b> into each document's revision
 *       history ({@code RVENT}) and <b>drops the previous major's revision entries</b>, each only
 *       after its revision is confirmed reachable at the previous major's tag. It never writes
 *       change marks.
 *   <li>{@link #clarificationWorklist} lists, per item that holds clarifications, the item's main
 *       text, each clarification with its mapped tests, and the clarifications that overlap;
 *       {@link #checkClarifications} checks the documents after the merge against it.
 * </ul>
 *
 * All three are pure: the git check is the caller's ({@code reachable}), and so are reading and
 * writing the files ({@code tomspecs :spec-major-baseline}).
 */
public final class SpecMajorBaseline {
  /** The stem of a baseline entry's section id: {@code RVENT-REVS-BASELINE-<major>}. */
  public static final String BASELINE_ENTRY_STEM = "RVENT-REVS-BASELINE-";

  /** The {@code format} of a clarification worklist's data. */
  public static final String CLARIFICATION_WORKLIST_FORMAT = "clarification-worklist";

  /** Its {@code formatVersion}. */
  public static final int CLARIFICATION_WORKLIST_FORMAT_VERSION = 1;

  /** The new major. */
  public final int major;

  /** The new release's version. */
  public final String release;

  /** The previous major's last release's version. */
  public final String previous;

  /** The previous major's tag. */
  public final String tag;

  /** The reference to the previous major's delivery record. */
  public final String deliveryRecord;

  /** The baseline entry's section id. */
  public final String entryId;

  /** The baseline entry's version. */
  public final String version;

  /** The baseline entry's date. */
  public final String date;

  /** The baseline entry's summary. */
  public final String summary;

  /** The baseline entry's change (the tag). */
  public final String changeId;

  /** Per document, in name order. */
  public final List<SpecBaselineDocument> documents;

  /** The documents written, by name (only those with status {@code written}). */
  public final Map<String, SpecDocument> written;

  /** A result. */
  public SpecMajorBaseline(
      int major,
      String release,
      String previous,
      String tag,
      String deliveryRecord,
      String entryId,
      String version,
      String date,
      String summary,
      String changeId,
      List<SpecBaselineDocument> documents,
      Map<String, SpecDocument> written) {
    this.major = major;
    this.release = release;
    this.previous = previous;
    this.tag = tag;
    this.deliveryRecord = deliveryRecord;
    this.entryId = entryId;
    this.version = version;
    this.date = date;
    this.summary = summary;
    this.changeId = changeId;
    this.documents = List.copyOf(documents);
    this.written = written;
  }

  /** The entries dropped, over every document. */
  public int droppedCount() {
    int n = 0;
    for (SpecBaselineDocument d : documents) {
      n += d.dropped.size();
    }
    return n;
  }

  /** The canonical JSON form (the documents' values are not part of it). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("major", major);
    out.put("release", release);
    out.put("previous", previous);
    out.put("tag", tag);
    out.put("deliveryRecord", deliveryRecord);
    Map<String, Object> entry = new LinkedHashMap<>();
    entry.put("id", entryId);
    entry.put("version", version);
    entry.put("date", date);
    entry.put("summary", summary);
    entry.put("changeId", changeId);
    out.put("entry", entry);
    List<Object> ds = new ArrayList<>();
    for (SpecBaselineDocument d : documents) {
      ds.add(d.toJson());
    }
    out.put("documents", ds);
    return out;
  }

  /** The section id of the baseline entry of {@code major}. */
  public static String baselineEntryId(int major) {
    return BASELINE_ENTRY_STEM + major;
  }

  private static final Pattern LEADING_NUMBER = Pattern.compile("^\\s*(\\d+)");
  private static final Pattern NUMBERED = Pattern.compile("^(.*)-(\\d+)$");
  private static final Pattern ITEM_END = Pattern.compile("-\\d+$");
  private static final Pattern LIST_ITEM_END = Pattern.compile("-LST-\\d+$");

  /** The major of {@code version} (its first number), null when it has none. */
  public static Integer releaseMajorOf(String version) {
    Matcher m = LEADING_NUMBER.matcher(version == null ? "" : version);
    return m.find() ? Integer.valueOf(m.group(1)) : null;
  }

  /**
   * The path of the revision list ({@code RVENT} entries) of {@code doc}'s root, null when the
   * root has none.
   */
  public static String revisionListPath(SpecModel model, SpecDocument doc) {
    SpecRoot root = rootOf(model, doc);
    if (root == null) {
      return null;
    }
    SpecReflection refl = new SpecReflection(model);
    for (SpecSectionPosition p : SpecPlace.sectionPositions(refl, root.type)) {
      if (!p.isMember || p.member == null || p.member.kind != SpecFieldKind.LIST) {
        continue;
      }
      if (p.path.contains("-*")) {
        continue;
      }
      SpecClass c = refl.classNamed(p.member.elementType);
      if (c == null || !"RVENT".equals(c.sectionId)) {
        continue;
      }
      return p.path;
    }
    return null;
  }

  /** The path of the document header ({@code DOCHD}) of {@code root}, null without. */
  private static String headerPath(SpecModel model, SpecRoot root) {
    SpecReflection refl = new SpecReflection(model);
    for (SpecSectionPosition p : SpecPlace.sectionPositions(refl, root.type)) {
      if (p.isMember || p.path.contains("-*")) {
        continue;
      }
      SpecClass c = refl.classNamed(p.className);
      if (c != null && "DOCHD".equals(c.sectionId)) {
        return p.path;
      }
    }
    return null;
  }

  private static SpecRoot rootOf(SpecModel model, SpecDocument doc) {
    try {
      return doc.rootToExport(model, null);
    } catch (IllegalStateException e) {
      return null;
    }
  }

  /**
   * The id a list item is identified by: its stored id, else the positional id its list's
   * pattern gives ({@code <stem>-LST-<n>} → {@code <stem>-<n>}).
   */
  public static String specItemIdOf(SpecDocument doc, String itemPath) {
    String stored = doc.itemSectionId(itemPath);
    if (stored != null) {
      return stored;
    }
    String last = itemPath.substring(itemPath.lastIndexOf('/') + 1);
    Matcher m = NUMBERED.matcher(last);
    if (!m.matches()) {
      return last;
    }
    String list = m.group(1);
    return SpecSectionId.effectiveListItemSectionId(
        null,
        list.endsWith("-LST") ? list.substring(0, list.length() - 3) + "xxx" : null,
        Integer.parseInt(m.group(2)),
        list);
  }

  private static String nonEmpty(String v) {
    return v == null || v.isEmpty() ? null : v;
  }

  private static boolean blank(String v) {
    return v == null || v.trim().isEmpty();
  }

  private static final class Plan {
    final String list;
    final List<SpecDroppedRevision> dropped;
    final boolean done;

    Plan(String list, List<SpecDroppedRevision> dropped, boolean done) {
      this.list = list;
      this.dropped = dropped;
      this.done = done;
    }
  }

  /**
   * The baseline the major {@code release} starts with (§RCY-MAJ) over {@code documents} (by name,
   * the release document included), {@code previous} being the last release of the previous
   * major:
   *
   * <ol>
   *   <li>refused (nothing written) when {@code release} is released or not of kind {@code major},
   *       or {@code previous} is not released or has no tag;
   *   <li>each document whose revision list holds the baseline entry of this major already is left
   *       as it is ({@code unchanged}); one whose root has no revision list is {@code
   *       noRevisionHistory};
   *   <li>every other document's revision entries are dropped — each only when its {@code
   *       changeId} names a revision {@code reachable} confirms at the tag; one that does not
   *       refuses the whole baseline ({@code unreachableRevision});
   *   <li>the baseline entry is written as the list's only entry; the lists are numbered
   *       positionally and the header's derived values follow the new entry. No change mark is
   *       written.
   * </ol>
   *
   * {@code author} may be null (the newest dropped entry's, else {@code release_master}).
   *
   * @throws SpecMajorBaselineRefusal as above
   */
  public static SpecMajorBaseline majorBaseline(
      SpecModel model,
      Map<String, SpecDocument> documents,
      SpecReleasePart release,
      SpecReleasePart previous,
      Predicate<String> reachable,
      String deliveryRecord,
      String date,
      String author) {
    String version = release.version == null ? "" : release.version;
    if ("released".equals(release.status)) {
      throw new SpecMajorBaselineRefusal(
          SpecMajorBaselineRefusalCode.RELEASE_RELEASED,
          "the release " + version + " is released; its history is final",
          version,
          List.of());
    }
    Integer major = releaseMajorOf(version);
    if (!"major".equals(release.kind) || major == null) {
      throw new SpecMajorBaselineRefusal(
          SpecMajorBaselineRefusalCode.NOT_MAJOR,
          "the release " + version + " is of kind "
              + (release.kind == null ? "(none)" : release.kind)
              + ", not major: only a major starts clean",
          version,
          List.of());
    }
    String prev = previous.version == null ? "" : previous.version;
    if (!"released".equals(previous.status)) {
      throw new SpecMajorBaselineRefusal(
          SpecMajorBaselineRefusalCode.PREVIOUS_NOT_RELEASED,
          "the previous release " + prev + " is "
              + (previous.status == null ? "without a status" : previous.status)
              + ", not released",
          prev,
          List.of());
    }
    String tag = (previous.tag == null ? "" : previous.tag).trim();
    if (tag.isEmpty()) {
      throw new SpecMajorBaselineRefusal(
          SpecMajorBaselineRefusalCode.PREVIOUS_NO_TAG,
          "the previous release " + prev + " has no tag: the dropped entries are confirmed at it",
          prev,
          List.of());
    }

    String entryId = baselineEntryId(major);
    Integer previousMajor = releaseMajorOf(prev);
    String pm = previousMajor == null ? "?" : String.valueOf(previousMajor);
    String summary =
        "Baseline of major " + major + ": it starts from " + prev + " (tag " + tag + "). The "
            + "delivery record of major " + pm + ": " + deliveryRecord + ". The revision entries"
            + " of major " + pm + " are kept in git at " + tag + ".";

    // What each document holds, and what would be dropped.
    Map<String, Plan> plans = new HashMap<>();
    List<String> names = new ArrayList<>(documents.keySet());
    names.sort(null);
    List<SpecDroppedRevision> unreachable = new ArrayList<>();
    Map<String, Boolean> reached = new HashMap<>();
    for (String name : names) {
      SpecDocument doc = documents.get(name);
      String list = revisionListPath(model, doc);
      if (list == null) {
        plans.put(name, new Plan(null, List.of(), false));
        continue;
      }
      List<String> items = doc.listItems(list);
      boolean has = false;
      for (String i : items) {
        if (specItemIdOf(doc, i).equals(entryId)) {
          has = true;
          break;
        }
      }
      if (has) {
        plans.put(name, new Plan(list, List.of(), true));
        continue;
      }
      List<SpecDroppedRevision> dropped = new ArrayList<>();
      for (String item : items) {
        String raw = nonEmpty(doc.formField(item + "/content", "changeId"));
        String change = raw == null ? null : raw.trim();
        boolean ok =
            change != null
                && !change.isEmpty()
                && reached.computeIfAbsent(change, reachable::test);
        SpecDroppedRevision d =
            new SpecDroppedRevision(
                name,
                item,
                specItemIdOf(doc, item),
                nonEmpty(doc.formField(item + "/content", "version")),
                nonEmpty(doc.formField(item + "/content", "date")),
                change,
                ok);
        dropped.add(d);
        if (!ok) {
          unreachable.add(d);
        }
      }
      plans.put(name, new Plan(list, dropped, false));
    }
    if (!unreachable.isEmpty()) {
      List<String> parts = new ArrayList<>();
      for (SpecDroppedRevision u : unreachable) {
        parts.add(
            u.document + " " + u.id + " (" + (u.changeId == null ? "no revision" : u.changeId)
                + ")");
      }
      throw new SpecMajorBaselineRefusal(
          SpecMajorBaselineRefusalCode.UNREACHABLE_REVISION,
          unreachable.size() + " revision entr" + (unreachable.size() == 1 ? "y is" : "ies are")
              + " not reachable at " + tag + ": " + String.join(", ", parts),
          tag,
          unreachable);
    }

    // The write, on copies.
    List<SpecBaselineDocument> results = new ArrayList<>();
    Map<String, SpecDocument> written = new LinkedHashMap<>();
    for (String name : names) {
      Plan plan = plans.get(name);
      SpecDocument doc = documents.get(name);
      if (plan.list == null) {
        results.add(
            new SpecBaselineDocument(
                name, SpecBaselineStatus.NO_REVISION_HISTORY, null, null, null, List.of()));
        continue;
      }
      if (plan.done) {
        String entry = null;
        for (String i : doc.listItems(plan.list)) {
          if (specItemIdOf(doc, i).equals(entryId)) {
            entry = i;
            break;
          }
        }
        results.add(
            new SpecBaselineDocument(
                name,
                SpecBaselineStatus.UNCHANGED,
                plan.list,
                entry,
                doc.formField(entry + "/content", "author"),
                List.of()));
        continue;
      }
      SpecDocument copy = new SpecDocument();
      copy.loadJson(doc.toJson());
      String newest =
          plan.dropped.isEmpty()
              ? null
              : copy.formField(plan.dropped.get(plan.dropped.size() - 1).path + "/content", "author");
      String by =
          !blank(author) ? author.trim() : !blank(newest) ? newest.trim() : "release_master";
      for (SpecDroppedRevision d : plan.dropped) {
        copy.removeListItem(d.path);
      }
      String entry = copy.addListItem(plan.list, entryId);
      String[][] fields = {
        {"version", version}, {"date", date}, {"author", by}, {"summary", summary}, {"changeId", tag}
      };
      for (String[] f : fields) {
        copy.setFormField(entry + "/content", f[0], f[1]);
      }
      entry = SpecListOrder.renamedPath(SpecListOrder.renumberLists(model, copy, null), entry);
      SpecRoot root = rootOf(model, copy);
      String header = root == null ? null : headerPath(model, root);
      if (header != null) {
        SpecDeriveOptions o = SpecDeriveOptions.plain();
        o.scope = List.of(header);
        SpecDeriveFields.deriveFields(model, copy, o);
      }
      written.put(name, copy);
      results.add(
          new SpecBaselineDocument(
              name, SpecBaselineStatus.WRITTEN, plan.list, entry, by, plan.dropped));
    }
    return new SpecMajorBaseline(
        major, version, prev, tag, deliveryRecord, entryId, version, date, summary, tag, results,
        written);
  }

  // --- the clarification merge -------------------------------------------------

  /**
   * The test mapping a back-link index ({@code codespecs-backlinks}) gives: one mapping per
   * declaration citing section ids, named {@code <package>/<file>#<name>}, its sections its {@code
   * @DocSpec} tokens and the tokens it cites.
   */
  public static List<SpecImpactTestMapping> testMappingsOfBacklinks(Map<String, Object> backlinks) {
    List<SpecImpactTestMapping> out = new ArrayList<>();
    Object decls = backlinks.get("declarations");
    if (!(decls instanceof List)) {
      return out;
    }
    for (Object d : (List<?>) decls) {
      if (!(d instanceof Map)) {
        continue;
      }
      Map<?, ?> dm = (Map<?, ?>) d;
      List<String> sections = new ArrayList<>();
      if (dm.get("docSpec") instanceof List) {
        for (Object r : (List<?>) dm.get("docSpec")) {
          if (r instanceof Map && ((Map<?, ?>) r).get("token") instanceof String) {
            sections.add((String) ((Map<?, ?>) r).get("token"));
          }
        }
      }
      if (dm.get("tokens") instanceof List) {
        for (Object t : (List<?>) dm.get("tokens")) {
          if (t instanceof String && !sections.contains(t)) {
            sections.add((String) t);
          }
        }
      }
      if (sections.isEmpty()) {
        continue;
      }
      out.add(
          new SpecImpactTestMapping(
              orEmpty(dm.get("package")) + "/" + orEmpty(dm.get("file")) + "#"
                  + orEmpty(dm.get("name")),
              sections));
    }
    return out;
  }

  private static String orEmpty(Object v) {
    return v == null ? "" : String.valueOf(v);
  }

  private static boolean maps(SpecImpactTestMapping t, String path, String sectionId) {
    for (String s : t.sections) {
      if (s.equals(sectionId) || s.equals(path) || s.startsWith(path + "/")) {
        return true;
      }
    }
    return false;
  }

  /** The item a clarification at {@code itemPath} belongs to: the nearest list item above its list, else the root. */
  private static String ownerOf(String itemPath) {
    String[] segments = itemPath.split("/", -1);
    for (int i = segments.length - 2; i > 0; i--) {
      if (LIST_ITEM_END.matcher(segments[i]).find()) {
        return String.join("/", java.util.Arrays.copyOfRange(segments, 0, i + 1));
      }
    }
    return segments[0];
  }

  private static Map<String, String> formOf(SpecDocument doc, String formPath) {
    List<String> names = new ArrayList<>(doc.formFieldNames(formPath));
    names.sort(null);
    Map<String, String> out = new LinkedHashMap<>();
    for (String f : names) {
      String v = doc.formField(formPath, f);
      if (v != null && !v.isEmpty()) {
        out.put(f, v);
      }
    }
    return out;
  }

  private static Map<String, String> mainTextOf(SpecDocument doc, String item) {
    Map<String, String> form = formOf(doc, item + "/content");
    if (!form.isEmpty()) {
      return form;
    }
    String text = doc.content(item + "/content");
    Map<String, String> out = new LinkedHashMap<>();
    if (text != null && !text.isEmpty()) {
      out.put("content", text);
    }
    return out;
  }

  private static String kindOf(String clarificationPath) {
    String last = clarificationPath.substring(clarificationPath.lastIndexOf('/') + 1);
    String list = LIST_ITEM_END.matcher(last).replaceFirst("");
    String stem = list.split("-", -1)[0];
    switch (stem) {
      case "FACRIT":
      case "ACCRI":
        return "criterion";
      case "FAEXM":
      case "RULEX":
        return "example";
      default:
        return stem;
    }
  }

  private static Map<String, List<SpecClarification>> clarificationsOf(
      SpecDocument doc, List<SpecImpactTestMapping> tests) {
    Map<String, List<SpecClarification>> out = new LinkedHashMap<>();
    List<String> forms = new ArrayList<>(doc.formPaths());
    forms.sort(SpecMajorBaseline::byDocumentOrder);
    for (String form : forms) {
      if (!form.endsWith("/content")) {
        continue;
      }
      String raw = doc.formField(form, "origin");
      String origin = raw == null ? "" : raw.trim();
      if (origin.isEmpty()) {
        continue;
      }
      String item = form.substring(0, form.length() - "/content".length());
      if (!ITEM_END.matcher(item).find()) {
        continue;
      }
      String id = specItemIdOf(doc, item);
      List<String> ts = new ArrayList<>();
      for (SpecImpactTestMapping t : tests) {
        if (maps(t, item, id)) {
          ts.add(t.test);
        }
      }
      out.computeIfAbsent(ownerOf(item), k -> new ArrayList<>())
          .add(new SpecClarification(item, id, kindOf(item), origin, formOf(doc, form), ts));
    }
    return out;
  }

  /**
   * Paths compared segment by segment, a list item's number numerically, so {@code X-LST-10}
   * follows {@code X-LST-9}.
   */
  static int byDocumentOrder(String a, String b) {
    String[] x = a.split("/", -1);
    String[] y = b.split("/", -1);
    for (int i = 0; i < x.length && i < y.length; i++) {
      if (x[i].equals(y[i])) {
        continue;
      }
      Matcher mx = NUMBERED.matcher(x[i]);
      Matcher my = NUMBERED.matcher(y[i]);
      if (mx.matches() && my.matches() && mx.group(1).equals(my.group(1))) {
        return new java.math.BigInteger(mx.group(2)).compareTo(new java.math.BigInteger(my.group(2)));
      }
      return x[i].compareTo(y[i]);
    }
    return Integer.compare(x.length, y.length);
  }

  /**
   * The worklist of the clarification merge over {@code documents} (by name): per item that holds
   * clarifications, its path, section id, headline and main text, each clarification with its
   * section id, kind, {@code origin}, values and the tests {@code tests} maps to it, and the
   * clarifications that overlap: same item, same non-empty {@code when}. {@code changeItem} (may
   * be null) names the change item of the major the merge is written under.
   */
  public static SpecClarificationWorklist clarificationWorklist(
      Map<String, SpecDocument> documents, List<SpecImpactTestMapping> tests, String changeItem) {
    List<SpecImpactTestMapping> ts = tests == null ? List.of() : tests;
    List<SpecClarificationItem> items = new ArrayList<>();
    List<String> names = new ArrayList<>(documents.keySet());
    names.sort(null);
    for (String name : names) {
      SpecDocument doc = documents.get(name);
      Map<String, List<SpecClarification>> byItem = clarificationsOf(doc, ts);
      List<String> owners = new ArrayList<>(byItem.keySet());
      owners.sort(SpecMajorBaseline::byDocumentOrder);
      for (String owner : owners) {
        List<SpecClarification> cs = byItem.get(owner);
        Map<String, List<String>> byWhen = new LinkedHashMap<>();
        for (SpecClarification c : cs) {
          String w = c.fields.get("when");
          String when = w == null ? "" : w.trim();
          if (when.isEmpty()) {
            continue;
          }
          byWhen.computeIfAbsent(when, k -> new ArrayList<>()).add(c.sectionId);
        }
        boolean isRoot = !owner.contains("/");
        List<List<String>> overlaps = new ArrayList<>();
        for (List<String> g : byWhen.values()) {
          if (g.size() > 1) {
            overlaps.add(g);
          }
        }
        items.add(
            new SpecClarificationItem(
                name,
                owner,
                isRoot ? owner : specItemIdOf(doc, owner),
                doc.headline(owner),
                isRoot ? new LinkedHashMap<>() : mainTextOf(doc, owner),
                cs,
                overlaps));
      }
    }
    return new SpecClarificationWorklist(items, changeItem);
  }

  /** Every list item of {@code doc} by its section id (the first, in path order). */
  private static Map<String, String> itemsById(SpecDocument doc) {
    Map<String, String> out = new LinkedHashMap<>();
    List<String> lists = new ArrayList<>(doc.listPaths());
    lists.sort(SpecMajorBaseline::byDocumentOrder);
    for (String list : lists) {
      for (String item : doc.listItems(list)) {
        out.putIfAbsent(specItemIdOf(doc, item), item);
      }
    }
    return out;
  }

  private static String str(Object v, String fallback) {
    return v == null ? fallback : String.valueOf(v);
  }

  /**
   * The documents after the clarification merge against {@code worklist} (the worklist's data, as
   * {@link SpecClarificationWorklist#toJson} wrote it and the author edited it), with {@code
   * tests} the test mapping as it is now: every test the worklist maps to a clarification must
   * still be mapped to a section id (or path) the documents hold ({@code
   * clarificationTestUnmapped}); every clarification must be <b>folded</b>, <b>combined</b> or
   * <b>kept</b> ({@code clarificationNotFolded} otherwise).
   */
  public static SpecClarificationCheck checkClarifications(
      Map<String, SpecDocument> documents,
      Map<String, Object> worklist,
      List<SpecImpactTestMapping> tests) {
    List<SpecImpactTestMapping> ts = tests == null ? List.of() : tests;
    List<SpecClarificationCheck.Entry> outcomes = new ArrayList<>();
    List<SpecClarificationFinding> findings = new ArrayList<>();
    Map<String, Map<String, String>> index = new LinkedHashMap<>();
    for (Map.Entry<String, SpecDocument> e : documents.entrySet()) {
      index.put(e.getKey(), itemsById(e.getValue()));
    }
    Set<String> allIds = new LinkedHashSet<>();
    Set<String> allPaths = new LinkedHashSet<>();
    for (Map<String, String> m : index.values()) {
      allIds.addAll(m.keySet());
      allPaths.addAll(m.values());
    }
    Predicate<String> resolves =
        s -> {
          if (allIds.contains(s)) {
            return true;
          }
          for (String p : allPaths) {
            if (p.equals(s) || s.startsWith(p + "/")) {
              return true;
            }
          }
          for (SpecDocument d : documents.values()) {
            if (d.hasValuesUnder(s)) {
              return true;
            }
          }
          return false;
        };

    Object itemsRaw = worklist.get("items");
    for (Object it : itemsRaw instanceof List ? (List<?>) itemsRaw : List.of()) {
      if (!(it instanceof Map)) {
        continue;
      }
      Map<?, ?> im = (Map<?, ?>) it;
      String name = str(im.get("document"), "");
      SpecDocument doc = documents.get(name);
      Map<String, String> ids = index.getOrDefault(name, Map.of());
      String itemId = str(im.get("sectionId"), "");
      String itemPath = itemId.contains("-") ? ids.get(itemId) : itemId;
      Map<String, String> before = new LinkedHashMap<>();
      if (im.get("mainText") instanceof Map) {
        for (Map.Entry<?, ?> e : ((Map<?, ?>) im.get("mainText")).entrySet()) {
          before.put(String.valueOf(e.getKey()), String.valueOf(e.getValue()));
        }
      }
      Map<String, String> after =
          doc == null || itemPath == null
              ? null
              : itemPath.contains("/") ? mainTextOf(doc, itemPath) : Map.of();
      boolean rewritten = false;
      if (after != null) {
        if (after.size() != before.size()) {
          rewritten = true;
        } else {
          for (Map.Entry<String, String> e : after.entrySet()) {
            if (!Objects.equals(before.get(e.getKey()), e.getValue())) {
              rewritten = true;
              break;
            }
          }
        }
      }
      List<List<String>> groups = new ArrayList<>();
      if (im.get("overlaps") instanceof List) {
        for (Object g : (List<?>) im.get("overlaps")) {
          if (g instanceof List) {
            List<String> gs = new ArrayList<>();
            for (Object x : (List<?>) g) {
              gs.add(String.valueOf(x));
            }
            groups.add(gs);
          }
        }
      }
      Predicate<String> present =
          id -> {
            String p = ids.get(id);
            if (doc == null || p == null) {
              return false;
            }
            String o = doc.formField(p + "/content", "origin");
            return o != null && !o.trim().isEmpty();
          };

      Object clar = im.get("clarifications");
      for (Object c : clar instanceof List ? (List<?>) clar : List.of()) {
        if (!(c instanceof Map)) {
          continue;
        }
        Map<?, ?> cm = (Map<?, ?>) c;
        String id = str(cm.get("sectionId"), "");
        String origin = str(cm.get("origin"), "").trim();
        String decision = str(cm.get("decision"), "fold").trim();
        String reason = str(cm.get("reason"), "").trim();

        // The tests mapped to it.
        Object testsRaw = cm.get("tests");
        for (Object t : testsRaw instanceof List ? (List<?>) testsRaw : List.of()) {
          String tn = String.valueOf(t);
          SpecImpactTestMapping mapping = null;
          for (SpecImpactTestMapping m : ts) {
            if (m.test.equals(tn)) {
              mapping = m;
              break;
            }
          }
          boolean any = false;
          if (mapping != null) {
            for (String s : mapping.sections) {
              if (resolves.test(s)) {
                any = true;
                break;
              }
            }
          }
          if (mapping == null || !any) {
            findings.add(
                new SpecClarificationFinding(
                    SpecClarificationFindingCode.CLARIFICATION_TEST_UNMAPPED,
                    name,
                    id,
                    mapping == null
                        ? "the test " + tn + " of " + id + " is mapped to nothing any more"
                        : "the test " + tn + " of " + id + " is mapped to "
                            + String.join(", ", mapping.sections)
                            + ", none of which the documents hold",
                    tn));
          }
        }

        // Its outcome.
        SpecClarificationOutcome outcome;
        String why = null;
        if (decision.equals("kept")) {
          if (reason.isEmpty()) {
            outcome = SpecClarificationOutcome.NOT_FOLDED;
            why = id + " is listed as kept without a reason";
          } else {
            outcome = SpecClarificationOutcome.KEPT;
          }
        } else if (doc != null && ids.get(id) != null) {
          String nowRaw = doc.formField(ids.get(id) + "/content", "origin");
          String now = nowRaw == null ? "" : nowRaw.trim();
          if (!now.equals(origin)) {
            outcome = SpecClarificationOutcome.NOT_FOLDED;
            why = id + " lost its origin " + origin + " (now " + (now.isEmpty() ? "none" : now) + ")";
          } else if (!rewritten) {
            outcome = SpecClarificationOutcome.NOT_FOLDED;
            why =
                "the main text of " + itemId + " is not rewritten around " + id
                    + "; fold it, or list it as kept with a reason";
          } else {
            outcome = SpecClarificationOutcome.FOLDED;
          }
        } else if (anyGroup(groups, id, present)) {
          outcome = SpecClarificationOutcome.COMBINED;
        } else {
          outcome = SpecClarificationOutcome.NOT_FOLDED;
          why = id + " is gone, and no overlapping clarification it was combined into is kept";
        }
        outcomes.add(new SpecClarificationCheck.Entry(name, id, outcome));
        if (why != null) {
          findings.add(
              new SpecClarificationFinding(
                  SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED, name, id, why, null));
        }
      }
    }
    return new SpecClarificationCheck(outcomes, findings);
  }

  private static boolean anyGroup(
      List<List<String>> groups, String id, Predicate<String> present) {
    for (List<String> g : groups) {
      if (!g.contains(id)) {
        continue;
      }
      for (String x : g) {
        if (present.test(x)) {
          return true;
        }
      }
    }
    return false;
  }
}
