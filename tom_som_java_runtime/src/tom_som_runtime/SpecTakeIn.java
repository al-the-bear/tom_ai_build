package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * A take-in: another line's released release merged into a release in work, as marked changes, up
 * to the end of its Phase 3 ({@code tom_specs_release_cycles.md} §RCY-PAR-TAK): {@link #takeIn},
 * and the direction rule {@link #takeInFlowsForward}. Built on the three-way merge ({@link
 * SpecThreeWayMerge}).
 */
public final class SpecTakeIn {
  private SpecTakeIn() {}

  private static final Pattern MAJOR_MINOR = Pattern.compile("^([0-9]+)\\.([0-9]+)\\.");
  private static final Pattern ITEM_SUFFIX = Pattern.compile("-[0-9]+$");
  private static final Pattern LAST_ITEM = Pattern.compile("#([^/#]+)(/.*)?$");

  /** The release a {@code PRM} records, or a {@link SpecTakeInRefusal} naming {@code what}. */
  private static SpecReleasePart releaseOfPrm(SpecModel model, SpecDocument prm, String what) {
    SpecRelease r;
    try {
      r = SpecChangeMarks.specReleaseOfPrm(model, prm);
    } catch (SpecDocumentSetError e) {
      r = null;
    }
    if (r == null) {
      throw new SpecTakeInRefusal(SpecTakeInRefusalCode.PRM_INVALID, what + " holds no release (PRM)");
    }
    return r.release;
  }

  /** {@code (major, minor)} of a release version, or null. */
  private static int[] majorMinor(String v) {
    Matcher m = MAJOR_MINOR.matcher(v == null ? "" : v);
    if (!m.find()) {
      return null;
    }
    return new int[] {Integer.parseInt(m.group(1)), Integer.parseInt(m.group(2))};
  }

  /**
   * Whether results may flow from release {@code from} into release {@code into} ({@code
   * tom_specs_release_cycles.md} §RCY-PAR-FWD): forward only — an earlier patch or emergency of the
   * same major into a minor in work, an emergency of the same line into a patch in work, an earlier
   * major's line into a major in work.
   */
  public static boolean takeInFlowsForward(SpecReleasePart from, SpecReleasePart into) {
    int[] f = majorMinor(from.version);
    int[] i = majorMinor(into.version);
    if (f == null || i == null) {
      return false;
    }
    if (SpecReleaseFolder.compareReleaseVersions(from.version, into.version) >= 0) {
      return false;
    }
    if (into.kind == null) {
      return false;
    }
    switch (into.kind) {
      case "minor":
        return f[0] == i[0] && ("patch".equals(from.kind) || "emergency".equals(from.kind));
      case "patch":
        return f[0] == i[0] && f[1] == i[1] && "emergency".equals(from.kind);
      case "major":
        return f[0] < i[0];
      default:
        return false;
    }
  }

  /**
   * Takes the released release {@code from} into the release in work {@code release}, against their
   * common {@code base} ({@code tom_specs_release_cycles.md} §RCY-PAR-TAK): every document (per
   * root, the {@code PRM} aside) merged three-way, compared with the release's own change marks
   * accepted and keeping them; every change taken written as release change marks naming the
   * qualified items of its section's heading change ids in {@code from} ({@code 1.0.2:CHI-ITEM-1});
   * the {@code PRM}'s {@code takenIn} entry; the document-set checks over the merged set; every
   * taken-in path set against {@code impact} (its {@code written} and {@code reliedOn} rows; null:
   * none).
   *
   * <p>Refused ({@link SpecTakeInRefusal}, nothing changed): {@code noBase}, {@code pastPhase3}
   * ({@code phase} above 3), {@code notReleased}, {@code wrongDirection}, {@code baseMismatch} (the
   * base is not in both base chains, walked through {@code others}), {@code prmInvalid}. A version
   * taken in already answers {@link SpecTakeInResult#alreadyTakenIn}. {@code author} and {@code at}
   * attribute the marks; {@code others}, {@code impact}, {@code phase}, {@code author}, {@code at}
   * and {@code schemas} may be null.
   */
  public static SpecTakeInResult takeIn(
      SpecModel model,
      SpecTakeInSide release,
      SpecTakeInSide from,
      SpecTakeInSide base,
      String date,
      List<SpecDocument> others,
      Map<String, Object> impact,
      Integer phase,
      String author,
      String at,
      SpecSchemaResolver schemas) {
    SpecReleasePart rel = releaseOfPrm(model, release.prm, "the release");
    SpecReleasePart frm = releaseOfPrm(model, from.prm, "the release taken in");
    SpecReleasePart bas = releaseOfPrm(model, base.prm, "the base");
    String version = frm.version == null ? "" : frm.version;

    if ("initial".equals(rel.kind)) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.NO_BASE,
          "the initial development has no base release to take in against");
    }
    if (phase != null && phase > 3) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.PAST_PHASE3,
          "the release is in Phase "
              + phase
              + ", past Phase 3: replay "
              + version
              + " with tomspecs :spec-replay instead");
    }
    if (!"released".equals(frm.status)) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.NOT_RELEASED,
          version
              + " is "
              + (frm.status == null ? "without a status" : frm.status)
              + ", not released");
    }
    if (!takeInFlowsForward(frm, rel)) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.WRONG_DIRECTION,
          "results flow forward only: "
              + frm.kind
              + " "
              + version
              + " does not flow into the "
              + rel.kind
              + " "
              + rel.version
              + " (a patch or emergency into the minor of its major, the production line into the"
              + " major)");
    }
    Map<String, SpecReleasePart> byVersion = new LinkedHashMap<>();
    List<SpecReleasePart> parts = new ArrayList<>();
    if (others != null) {
      for (SpecDocument d : others) {
        parts.add(releaseOfPrm(model, d, "a release"));
      }
    }
    parts.add(bas);
    parts.add(frm);
    parts.add(rel);
    for (SpecReleasePart p : parts) {
      if (p.version != null) {
        byVersion.put(p.version, p);
      }
    }
    boolean relInChain = inChain(rel, bas, byVersion);
    if (!relInChain || !inChain(frm, bas, byVersion)) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.BASE_MISMATCH,
          "the base "
              + bas.version
              + " is not in the base chain of "
              + (!relInChain ? "the release " + rel.version : version));
    }
    for (SpecTakenInRelease t : rel.takenIn) {
      if (version.equals(t.version)) {
        return new SpecTakeInResult(version, true);
      }
    }

    SpecReflection refl = new SpecReflection(model);
    Map<String, Map.Entry<String, SpecDocument>> rb = byRoot(model, refl, release.documents);
    Map<String, Map.Entry<String, SpecDocument>> fb = byRoot(model, refl, from.documents);
    Map<String, Map.Entry<String, SpecDocument>> bb = byRoot(model, refl, base.documents);

    Map<String, SpecDocument> out = new LinkedHashMap<>(release.documents);
    List<String> changed = new ArrayList<>();
    Map<String, SpecThreeWayReport> merges = new LinkedHashMap<>();
    List<SpecTakeInMark> marks = new ArrayList<>();
    List<Map.Entry<String, String>> paths = new ArrayList<>();
    Set<String> rootSet = new TreeSet<>(rb.keySet());
    rootSet.addAll(fb.keySet());
    for (String root : rootSet) {
      String name = rb.containsKey(root) ? rb.get(root).getKey() : fb.get(root).getKey();
      SpecDocument ours = rb.containsKey(root) ? rb.get(root).getValue() : new SpecDocument();
      SpecDocument theirs = fb.containsKey(root) ? fb.get(root).getValue() : new SpecDocument();
      SpecThreeWayResult r =
          SpecThreeWayMerge.mergeThreeWay(
              bb.containsKey(root) ? bb.get(root).getValue() : new SpecDocument(),
              ours,
              theirs,
              new SpecThreeWayOptions(
                  model,
                  "release",
                  "take_in",
                  null,
                  SpecReviewAnnotations::releaseCleanText,
                  true,
                  false));
      new DocumentTakeIn(
              model,
              refl,
              version,
              name,
              ours,
              theirs,
              r,
              author,
              at,
              schemas,
              marks,
              paths)
          .run();
      SpecDocument merged = r.merged;
      merges.put(name, r.report);
      if (!SpecJsonSchemaChecker.jsonText(merged.toJson())
          .equals(SpecJsonSchemaChecker.jsonText(ours.toJson()))) {
        out.put(name, merged);
        changed.add(name);
      }
    }

    // The take-in recorded in the PRM.
    SpecDocument prm = new SpecDocument();
    prm.loadJson(release.prm.toJson());
    String kindName = frm.kind == null ? "release" : frm.kind;
    Map<String, String> values = new LinkedHashMap<>();
    values.put("version", version);
    values.put("date", date);
    values.put("changeItems", itemsOf(marks));
    values.put("how", "tomspecs :spec-take-in");
    addReleaseEntry(
        model,
        prm,
        "takenIn",
        kindName.substring(0, 1).toUpperCase() + kindName.substring(1) + " " + version + " taken in",
        values);

    // The document-set checks over the merged set.
    Map<String, Object> checks;
    try {
      List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
      Map<String, SpecDocument> all = new LinkedHashMap<>(out);
      all.put("prm.tomspecs.yaml", prm);
      for (Map.Entry<String, SpecDocument> e : all.entrySet()) {
        docs.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
      }
      checks = SpecDocumentSet.syncReport(new SpecDocumentSet(model, docs)).toJson();
    } catch (SpecDocumentSetError e) {
      throw new SpecTakeInRefusal(
          SpecTakeInRefusalCode.PRM_INVALID,
          "the merged documents do not form a set: " + e);
    }

    // The overlap with the impact set.
    List<SpecTakeInOverlap> overlaps = new ArrayList<>();
    if (impact != null) {
      for (String kind : new String[] {"written", "reliedOn"}) {
        Object rows = impact.get(kind);
        if (!(rows instanceof List)) {
          continue;
        }
        for (Object row : (List<?>) rows) {
          if (!(row instanceof Map) || !(((Map<?, ?>) row).get("path") instanceof String)) {
            continue;
          }
          String section = (String) ((Map<?, ?>) row).get("path");
          for (Map.Entry<String, String> dp : paths) {
            String p = dp.getValue();
            if (meets(p, section)) {
              overlaps.add(new SpecTakeInOverlap(p, p.split("/", -1)[0], kind, section));
            }
          }
        }
      }
    }
    return new SpecTakeInResult(
        version,
        false,
        out,
        prm,
        changed,
        merges,
        marks,
        checks,
        impact != null,
        paths,
        overlaps);
  }

  private static boolean inChain(
      SpecReleasePart p, SpecReleasePart bas, Map<String, SpecReleasePart> byVersion) {
    Set<String> seen = new LinkedHashSet<>();
    for (String b = p.base; b != null && !b.isEmpty() && seen.add(b); ) {
      if (b.equals(bas.version)) {
        return true;
      }
      SpecReleasePart next = byVersion.get(b);
      b = next == null ? null : next.base;
    }
    return false;
  }

  private static Map<String, Map.Entry<String, SpecDocument>> byRoot(
      SpecModel model, SpecReflection refl, Map<String, SpecDocument> m) {
    Map<String, Map.Entry<String, SpecDocument>> out = new LinkedHashMap<>();
    for (Map.Entry<String, SpecDocument> e : m.entrySet()) {
      SpecRoot root = model.roots.get(0);
      for (SpecRoot r : model.roots) {
        if (e.getValue().hasValuesUnder(refl.rootSegment(r))) {
          root = r;
          break;
        }
      }
      out.put(root.type, new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
    }
    return out;
  }

  /** The take-in's marks in one merged document. */
  private static final class DocumentTakeIn {
    final SpecModel model;
    final SpecReflection refl;
    final String version;
    final String name;
    final SpecDocument ours;
    final SpecDocument theirs;
    final SpecThreeWayResult r;
    final SpecDocument merged;
    final String author;
    final String at;
    final SpecSchemaResolver schemas;
    final List<SpecTakeInMark> marks;
    final List<Map.Entry<String, String>> paths;
    final SpecReviewMerge.CanonicalPaths theirCanon;
    final Map<String, String> theirIds;
    final SpecReviewMerge.CanonicalPaths oursCanon;
    final Map<String, String> oursIds;
    SpecReviewMerge.CanonicalPaths mergedCanon;

    DocumentTakeIn(
        SpecModel model,
        SpecReflection refl,
        String version,
        String name,
        SpecDocument ours,
        SpecDocument theirs,
        SpecThreeWayResult r,
        String author,
        String at,
        SpecSchemaResolver schemas,
        List<SpecTakeInMark> marks,
        List<Map.Entry<String, String>> paths) {
      this.model = model;
      this.refl = refl;
      this.version = version;
      this.name = name;
      this.ours = ours;
      this.theirs = theirs;
      this.r = r;
      this.merged = r.merged;
      this.author = author;
      this.at = at;
      this.schemas = schemas;
      this.marks = marks;
      this.paths = paths;
      this.theirCanon = new SpecReviewMerge.CanonicalPaths(theirs, refl);
      this.theirIds = new SpecThreeWayMerge.Side(theirs, refl).byId;
      this.oursCanon = new SpecReviewMerge.CanonicalPaths(ours, refl);
      this.oursIds = new SpecThreeWayMerge.Side(ours, refl).byId;
      this.mergedCanon = new SpecReviewMerge.CanonicalPaths(merged, refl);
    }

    String qualify(String item) {
      return item.contains(":") ? item : version + ":" + item;
    }

    /** The path in a document of the node at merged {@code path}. */
    String pathIn(String path, SpecReviewMerge.CanonicalPaths canon, Map<String, String> ids) {
      String c = mergedCanon.of(path);
      String direct = canon.pathOf(c);
      if (direct != null) {
        return direct;
      }
      Matcher m = LAST_ITEM.matcher(c);
      if (!m.find()) {
        return null;
      }
      String where = ids.get(m.group(1));
      if (where == null) {
        return null;
      }
      String item = canon.pathOf(where);
      return item == null ? null : item + (m.group(2) == null ? "" : m.group(2));
    }

    /** The qualified items of the section at their {@code section} path, or its nearest ancestor naming any. */
    List<String> itemsAt(String section) {
      for (String s = section; s != null && !s.isEmpty(); ) {
        List<String> ids = theirs.changes(s);
        if (ids != null && !ids.isEmpty()) {
          List<String> out = new ArrayList<>();
          for (String x : ids) {
            out.add(qualify(x));
          }
          return out;
        }
        // An item's parent is its list, a list's or a section's the section above.
        String parent = ITEM_SUFFIX.matcher(s).find() ? listOfItem(s) : SpecPaths.parentPath(s);
        if (parent.equals(s)) {
          break;
        }
        s = parent;
      }
      return List.of();
    }

    SpecChangeWriter writer(List<String> items) {
      return items.isEmpty()
          ? null
          : new SpecChangeWriter(
              merged, new SpecChangeContext(items, author, at), model, schemas);
    }

    void mark(String path, String field, String kind, List<String> items) {
      marks.add(new SpecTakeInMark(name, path, field, kind, items));
      paths.add(new AbstractMap.SimpleImmutableEntry<>(name, path));
    }

    void run() {
      // Items added from theirs: their heading change ids qualified.
      for (SpecThreeWayChange a : r.report.added) {
        if (!a.from.equals("theirs")) {
          continue;
        }
        for (String p : new ArrayList<>(merged.changesPaths())) {
          if (SpecReviewMerge.under(p, a.path)) {
            List<String> q = new ArrayList<>();
            for (String x : merged.changes(p)) {
              q.add(qualify(x));
            }
            merged.setChanges(p, q);
          }
        }
        List<String> items = itemsAt(pathIn(a.path, theirCanon, theirIds));
        SpecChangeWriter w = writer(items);
        if (w != null) {
          w.recordChange(a.path);
        }
        mark(a.path, null, "added", items);
      }
      // Items removed or moved by theirs: recorded on the list or the item.
      for (SpecThreeWayChange x : r.report.removed) {
        if (!x.from.equals("theirs")) {
          continue;
        }
        String list = listOfItem(x.path);
        String inTheirs = pathIn(list, theirCanon, theirIds);
        List<String> items = itemsAt(inTheirs != null ? inTheirs : list);
        String where =
            pathIn(list, mergedCanon, new SpecThreeWayMerge.Side(merged, refl).byId);
        SpecChangeWriter w = writer(items);
        if (w != null) {
          w.recordChange(where != null ? where : list);
        }
        mark(x.path, null, "removed", items);
      }
      for (SpecThreeWayChange x : r.report.moved) {
        if (!x.from.equals("theirs")) {
          continue;
        }
        List<String> items = itemsAt(pathIn(x.path, theirCanon, theirIds));
        SpecChangeWriter w = writer(items);
        if (w != null) {
          w.recordChange(x.path);
        }
        mark(x.path, null, "moved", items);
      }
      mergedCanon = new SpecReviewMerge.CanonicalPaths(merged, refl);
      // Values taken from theirs: written as marks against the release's.
      Set<String> added = new LinkedHashSet<>();
      for (SpecThreeWayChange a : r.report.added) {
        if (a.from.equals("theirs")) {
          added.add(a.path);
        }
      }
      for (SpecThreeWayChange v : r.report.merged) {
        if (!v.from.equals("theirs")) {
          continue;
        }
        if (SpecReviewMerge.underAny(v.path, added)) {
          continue;
        }
        String field =
            "headline".equals(v.field) ? SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD : v.field;
        String section = SpecChangeWriter.sectionOf(v.path, field);
        List<String> items = itemsAt(pathIn(section, theirCanon, theirIds));
        mark(v.path, v.field, v.kind, items);
        SpecChangeWriter w = writer(items);
        if (w == null) {
          continue;
        }
        if ("codeSpec".equals(field) || "units".equals(field) || "changes".equals(field)) {
          w.recordChange(section);
          continue;
        }
        boolean textual =
            SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)
                || SpecReviewMerge.isText(refl, v.path, field);
        if (!textual) {
          w.recordChange(section);
          continue;
        }
        String taken = read(merged, v.path, field);
        String earlier = read(ours, pathIn(v.path, oursCanon, oursIds), field);
        // Back to the release's value, then their value written over it.
        if (SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)) {
          merged.setHeadline(v.path, earlier);
        } else if (field == null) {
          merged.setContent(v.path, earlier);
        } else {
          merged.setFormField(v.path, field, earlier);
        }
        w.setValue(v.path, field, taken);
      }
    }

    private static String read(SpecDocument d, String p, String field) {
      if (p == null) {
        return "";
      }
      String v =
          SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)
              ? d.headline(p)
              : field == null ? d.content(p) : d.formField(p, field);
      return v == null ? "" : v;
    }
  }

  /**
   * The qualified items {@code marks} name, each once in the order they first appear,
   * comma-separated; null when they name none.
   */
  private static String itemsOf(List<SpecTakeInMark> marks) {
    Set<String> items = new LinkedHashSet<>();
    for (SpecTakeInMark m : marks) {
      items.addAll(m.items);
    }
    return items.isEmpty() ? null : String.join(", ", items);
  }

  private static SpecRoot prmRoot(SpecModel model) {
    for (SpecRoot r : model.roots) {
      if (SpecRelease.PRM_ROOT_SECTION_ID.equals(r.sectionId)) {
        return r;
      }
    }
    throw new IllegalStateException("the model has no PRM root");
  }

  /** The path of the {@code PRM}'s release part list {@code member} ({@code takenIn}, {@code replays}, {@code owedReplays}). */
  static String releaseList(SpecModel model, String member) {
    SpecReflection refl = new SpecReflection(model);
    SpecRoot root = prmRoot(model);
    SpecClass cls = refl.classNamed(root.type);
    SpecField release = cls == null ? null : cls.fieldNamed("release");
    SpecClass relClass = refl.classNamed(release == null ? null : release.type);
    SpecField list = relClass == null ? null : relClass.fieldNamed(member);
    return refl.rootSegment(root)
        + "/"
        + (release == null ? "release" : refl.fieldSegment(release))
        + "/"
        + (list == null ? member : refl.fieldSegment(list));
  }

  /** The form segment of an entry of the release part's list {@code member}. */
  static String releaseEntryForm(SpecModel model, String member) {
    SpecReflection refl = new SpecReflection(model);
    SpecClass cls = refl.classNamed(prmRoot(model).type);
    SpecField release = cls == null ? null : cls.fieldNamed("release");
    SpecClass relClass = refl.classNamed(release == null ? null : release.type);
    SpecField list = relClass == null ? null : relClass.fieldNamed(member);
    SpecClass entry = refl.classNamed(list == null ? null : list.elementType);
    SpecField form = SpecReviewMerge.classField(entry, "content", SpecFieldKind.FORM);
    return form == null ? "content" : refl.fieldSegment(form);
  }

  /**
   * Adds an entry to the release part's list {@code member} of {@code prm}: its id the next number
   * of the list's pattern, its {@code headline}, its form {@code values} (a null value left out).
   * Answers the entry's path.
   */
  static String addReleaseEntry(
      SpecModel model,
      SpecDocument prm,
      String member,
      String headline,
      Map<String, String> values) {
    String listPath = releaseList(model, member);
    SpecResolution res = new SpecReflection(model).resolve(listPath);
    String pattern = res == null || res.field == null ? null : res.field.sectionIdPattern;
    String[] segs = listPath.split("/", -1);
    String stem =
        pattern == null
            ? segs[segs.length - 1].replaceFirst("-LST$", "")
            : pattern.replaceFirst("-?x+$", "");
    int next = 1;
    Pattern idPattern = Pattern.compile("^" + Pattern.quote(stem) + "-([0-9]+)$");
    List<String> items = prm.listItems(listPath);
    for (String item : items) {
      String id = prm.itemSectionId(item);
      Matcher m = idPattern.matcher(id == null ? "" : id);
      if (m.find() && Integer.parseInt(m.group(1)) >= next) {
        next = Integer.parseInt(m.group(1)) + 1;
      }
    }
    int count = items.size() + 1;
    if (count > next) {
      next = count;
    }
    String item = prm.addListItem(listPath, stem + "-" + next);
    prm.setHeadline(item, headline);
    String form = item + "/" + releaseEntryForm(model, member);
    for (Map.Entry<String, String> e : values.entrySet()) {
      if (e.getValue() != null) {
        prm.setFormField(form, e.getKey(), e.getValue());
      }
    }
    return item;
  }

  /** The list path of the item at {@code item} ({@code <list>-<n>}). */
  static String listOfItem(String item) {
    return item.replaceFirst("-[0-9]+$", "");
  }

  private static boolean under(String x, String y) {
    return x.equals(y)
        || x.startsWith(y + "/")
        || Pattern.compile("^" + Pattern.quote(y) + "-[0-9]+(/|$)").matcher(x).find();
  }

  /** Whether {@code a} and {@code b} meet: one is the other, or lies under it (a list's items under the list). */
  private static boolean meets(String a, String b) {
    return under(a, b) || under(b, a);
  }
}
