package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The end of a review round of a release ({@code tom_specs_release_cycles.md} §RCY-MRK-RND; the
 * change report format, {@code tom_specs_change_report.md}): the round change report, then every
 * release change mark removed; and what {@link #roundEnd} answers.
 *
 * <p>{@link #roundEnd} is pure: it takes the release document {@code PRM}, the release's documents
 * as they were at the round start and as they are now (each a map of file name to document; the
 * files of one root are fragments), and answers the round's changes with their change items and
 * attribution, the changed sections as they stood and stand, the report (a DocSpecs Markdown
 * document {@code change-report/1.0} with its embedded YAML section) and the documents with their
 * release change marks removed. Reading the documents at the round start, validating the report
 * and writing the files are the caller's ({@code tomspecs :spec-round-end}).
 */
public final class SpecRoundEnd {
  /** The DocSpecs schema of a change report ({@code <!-- docspec: … -->}). */
  public static final String CHANGE_REPORT_DOC_SPEC = "change-report/1.0";

  /**
   * The DocSpecs schema of a change report that lists the dependency update's planning writes
   * (its section {@code PLANNING}); a report without planning writes declares {@link
   * #CHANGE_REPORT_DOC_SPEC}.
   */
  public static final String CHANGE_REPORT_PLANNING_DOC_SPEC = "change-report/1.2";

  /** The {@code $id} of the JSON Schema of a change report's embedded section. */
  public static final String CHANGE_REPORT_SCHEMA_ID =
      "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
          + "change-report/1.1/change-report.schema.json";

  /** The media type of a change report's embedded section. */
  public static final String CHANGE_REPORT_MEDIA_TYPE =
      "application/vnd.tom.tomspecs.change-report+yaml";

  /** The release part the report names: {@code product}, {@code version}, {@code kind}. */
  public final Map<String, String> release;

  /** The round's name ({@code round-2}). */
  public final String round;

  /** The review's step, or null. */
  public final String step;

  /** The commit the round started at. */
  public final String fromCommit;

  /** The commit the round ends at. */
  public final String toCommit;

  /** The documents compared, by name, in the set's order (then those only the start had). */
  public final List<String> documents;

  /** Every change, document by document. */
  public final List<SpecRoundChange> changes;

  /** The changed sections, in the order of their first change. */
  public final List<SpecRoundSection> sections;

  /** The dependency update's planning writes, listed apart from {@link #changes}. */
  public final List<SpecPlanningWrite> planningWrites;

  /** The report's embedded value ({@code change-report.schema.json}). */
  public final Map<String, Object> data;

  /** The report: a DocSpecs Markdown document, ending with a line break. */
  public final String report;

  /** The files whose release change marks were removed, by file name, with their documents. */
  public final Map<String, SpecDocument> cleaned;

  /** Per file of {@link #cleaned}, the values whose marks were removed, in path order. */
  public final Map<String, List<SpecRemovedMarks>> removed;

  /** Every part; {@link #roundEnd} builds it. */
  public SpecRoundEnd(
      Map<String, String> release,
      String round,
      String step,
      String fromCommit,
      String toCommit,
      List<String> documents,
      List<SpecRoundChange> changes,
      List<SpecRoundSection> sections,
      List<SpecPlanningWrite> planningWrites,
      Map<String, Object> data,
      String report,
      Map<String, SpecDocument> cleaned,
      Map<String, List<SpecRemovedMarks>> removed) {
    this.release = Collections.unmodifiableMap(new LinkedHashMap<>(release));
    this.round = round;
    this.step = step;
    this.fromCommit = fromCommit;
    this.toCommit = toCommit;
    this.documents = List.copyOf(documents);
    this.changes = List.copyOf(changes);
    this.sections = List.copyOf(sections);
    this.planningWrites = planningWrites == null ? List.of() : List.copyOf(planningWrites);
    this.data = data;
    this.report = report;
    this.cleaned = Collections.unmodifiableMap(new LinkedHashMap<>(cleaned));
    this.removed = Collections.unmodifiableMap(new LinkedHashMap<>(removed));
  }

  /** How many changes were made without a mark. */
  public int unattributedCount() {
    int n = 0;
    for (SpecRoundChange c : changes) {
      if (c.unattributed) {
        n++;
      }
    }
    return n;
  }

  /** The canonical JSON form (without the report's text and the documents). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("release", new LinkedHashMap<String, Object>(release));
    out.put("round", round);
    out.put("step", step);
    out.put("fromCommit", fromCommit);
    out.put("toCommit", toCommit);
    out.put("documents", new ArrayList<Object>(documents));
    List<Object> cs = new ArrayList<>();
    for (SpecRoundChange c : changes) {
      cs.add(c.toJson());
    }
    out.put("changes", cs);
    List<Object> ss = new ArrayList<>();
    for (SpecRoundSection s : sections) {
      ss.add(s.toJson());
    }
    out.put("sections", ss);
    if (!planningWrites.isEmpty()) {
      List<Object> ws = new ArrayList<>();
      for (SpecPlanningWrite w : planningWrites) {
        ws.add(w.toJson());
      }
      out.put("planningWrites", ws);
    }
    out.put("unattributed", unattributedCount());
    Map<String, Object> rm = new LinkedHashMap<>();
    for (Map.Entry<String, List<SpecRemovedMarks>> e : removed.entrySet()) {
      List<Object> l = new ArrayList<>();
      for (SpecRemovedMarks r : e.getValue()) {
        l.add(r.toJson());
      }
      rm.put(e.getKey(), l);
    }
    out.put("removed", rm);
    return out;
  }

  // ---------------------------------------------------------------------------------------------
  // The release
  // ---------------------------------------------------------------------------------------------

  /**
   * The release a round of {@code prm} ends in: read and in work. Throws a {@link
   * SpecRoundEndRefusal} ({@code prmInvalid}, {@code notInWork}, in that order).
   */
  public static SpecRelease specRoundEndRelease(SpecModel model, SpecDocument prm) {
    SpecRelease release;
    try {
      release = SpecChangeMarks.specReleaseOfPrm(model, prm);
    } catch (SpecDocumentSetError e) {
      release = null;
    }
    if (release == null) {
      throw new SpecRoundEndRefusal(
          SpecRoundEndRefusalCode.PRM_INVALID,
          "the release document holds no release (PRM)",
          null,
          null);
    }
    SpecReleasePart rel = release.release;
    if (!"inWork".equals(rel.status)) {
      throw new SpecRoundEndRefusal(
          SpecRoundEndRefusalCode.NOT_IN_WORK,
          release.label()
              + " is "
              + (rel.status == null ? "without a status" : rel.status)
              + ", not in work: only a release in work ends review rounds",
          release.label(),
          null);
    }
    return release;
  }

  private static SpecDocumentSet assemble(
      SpecModel model, Map<String, SpecDocument> docs, SpecRoundEndRefusalCode code, String what) {
    List<Map.Entry<String, SpecDocument>> entries = new ArrayList<>();
    for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
      entries.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
    }
    try {
      return SpecDocumentSet.fromFragments(model, entries);
    } catch (SpecDocumentSetError e) {
      throw new SpecRoundEndRefusal(
          code, what + " do not form a document set: " + e.getMessage(), null, e.toJson());
    }
  }

  /**
   * Ends the round {@code round} of the release {@code prm} ({@code tom_specs_release_cycles.md}
   * §RCY-MRK-RND): the release checked, {@code from} and {@code to} compared per root, each change
   * with its change items and attribution, the report, and — unless {@code reportOnly} — every
   * release change mark of {@code to}'s files accepted. {@code schemas} may be null (the bundled
   * copies). Throws a {@link SpecRoundEndRefusal}.
   */
  public static SpecRoundEnd roundEnd(
      SpecModel model,
      SpecDocument prm,
      Map<String, SpecDocument> from,
      Map<String, SpecDocument> to,
      String round,
      String step,
      String fromCommit,
      String toCommit,
      boolean reportOnly,
      SpecSchemaResolver schemas) {
    SpecRelease release = specRoundEndRelease(model, prm);
    SpecDocumentSet fromSet =
        assemble(model, from, SpecRoundEndRefusalCode.FROM_DOCUMENTS, "the documents at the round start");
    SpecDocumentSet toSet = assemble(model, to, SpecRoundEndRefusalCode.TO_DOCUMENTS, "the documents now");
    SpecSchemaResolver resolver = schemas != null ? schemas : new SpecSchemaResolver();
    Compared compared =
        compareSets(
            model, resolver, fromSet, toSet, !"initial".equals(release.release.kind), false);
    List<SpecRoundChange> changes = compared.changes;
    List<SpecRoundSection> sections = compared.sections;
    List<SpecPlanningWrite> planning = compared.planningWrites;

    Map<String, SpecDocument> cleaned = new LinkedHashMap<>();
    Map<String, List<SpecRemovedMarks>> removed = new LinkedHashMap<>();
    if (!reportOnly) {
      for (Map.Entry<String, SpecDocument> e : to.entrySet()) {
        List<SpecRemovedMarks> values = markedValues(e.getValue());
        if (values.isEmpty()) {
          continue;
        }
        SpecDocument view = SpecChangeWriter.releaseView(e.getValue(), model, resolver);
        view.setEmbeddedBinding(e.getValue().embeddedBinding());
        cleaned.put(e.getKey(), view);
        removed.put(e.getKey(), values);
      }
    }

    SpecReleasePart rel = release.release;
    Map<String, String> releasePart = new LinkedHashMap<>();
    releasePart.put("product", rel.product);
    releasePart.put("version", rel.version);
    releasePart.put("kind", rel.kind);
    List<String> documents = compared.documents;
    Map<String, Object> data = new LinkedHashMap<>();
    data.put("kind", "round");
    data.put("product", rel.product == null ? "" : rel.product);
    data.put("version", rel.version == null ? "" : rel.version);
    data.put("round", round);
    data.put("step", step);
    data.put("fromCommit", fromCommit);
    data.put("toCommit", toCommit);
    putSummaryAndChanges(data, documents, changes, sections, planning);
    String report =
        report(
            releasePart,
            "round",
            null,
            round,
            step,
            fromCommit,
            toCommit,
            documents,
            changes,
            sections,
            planning,
            data);
    return new SpecRoundEnd(
        releasePart,
        round,
        step,
        fromCommit,
        toCommit,
        documents,
        changes,
        sections,
        planning,
        data,
        report,
        cleaned,
        removed);
  }

  private static void putSummaryAndChanges(
      Map<String, Object> data,
      List<String> documents,
      List<SpecRoundChange> changes,
      List<SpecRoundSection> sections,
      List<SpecPlanningWrite> planning) {
    data.put("documents", new ArrayList<Object>(documents));
    Map<String, Object> summary = new LinkedHashMap<>();
    summary.put("changes", changes.size());
    summary.put("sections", sections.size());
    int un = 0;
    for (SpecRoundChange c : changes) {
      if (c.unattributed) {
        un++;
      }
    }
    summary.put("unattributed", un);
    if (!planning.isEmpty()) {
      summary.put("planningWrites", planning.size());
    }
    data.put("summary", summary);
    List<Object> cs = new ArrayList<>();
    for (SpecRoundChange c : changes) {
      cs.add(c.toReportEntry());
    }
    data.put("changes", cs);
    if (!planning.isEmpty()) {
      List<Object> ws = new ArrayList<>();
      for (SpecPlanningWrite w : planning) {
        ws.add(w.toJson());
      }
      data.put("planningWrites", ws);
    }
  }

  /**
   * The base-to-release report of a release ({@code tom_specs_release_cycles.md} §RCY-MRK-REP;
   * {@code kind: base-to-release}): the release's documents {@code release} compared with its base
   * release's {@code base} (an initial development compares against an empty {@code base}), each
   * change with the change items its section's heading change ids name. {@code kind}, {@code
   * baseVersion} and {@code schemas} may be null. Throws a {@link SpecRoundEndRefusal} ({@code
   * fromDocuments} for the base, {@code toDocuments} for the release).
   */
  public static SpecRoundEnd baseToReleaseReport(
      SpecModel model,
      Map<String, SpecDocument> base,
      Map<String, SpecDocument> release,
      String product,
      String version,
      String kind,
      String baseVersion,
      SpecSchemaResolver schemas) {
    Compared compared =
        compareSets(
            model,
            schemas != null ? schemas : new SpecSchemaResolver(),
            assemble(
                model, base, SpecRoundEndRefusalCode.FROM_DOCUMENTS, "the documents of the base"),
            assemble(
                model,
                release,
                SpecRoundEndRefusalCode.TO_DOCUMENTS,
                "the documents of the release"),
            !"initial".equals(kind),
            true);
    Map<String, String> releasePart = new LinkedHashMap<>();
    releasePart.put("product", product);
    releasePart.put("version", version);
    releasePart.put("kind", kind);
    Map<String, Object> data = new LinkedHashMap<>();
    data.put("kind", "base-to-release");
    data.put("product", product);
    data.put("version", version);
    if (baseVersion != null) {
      data.put("base", baseVersion);
    }
    putSummaryAndChanges(
        data, compared.documents, compared.changes, compared.sections, compared.planningWrites);
    return new SpecRoundEnd(
        releasePart,
        "base-to-release",
        null,
        "",
        "",
        compared.documents,
        compared.changes,
        compared.sections,
        compared.planningWrites,
        data,
        report(
            releasePart,
            "base-to-release",
            baseVersion,
            null,
            null,
            null,
            null,
            compared.documents,
            compared.changes,
            compared.sections,
            compared.planningWrites,
            data),
        Map.of(),
        Map.of());
  }

  /** This report with its report declaring {@code docSpec} ({@code change-report/<version>}). */
  SpecRoundEnd stamped(String docSpec) {
    Matcher m = Pattern.compile("^<!-- docspec: change-report/[0-9.]+ -->").matcher(report);
    String text = m.find() ? "<!-- docspec: " + docSpec + " -->" + report.substring(m.end()) : report;
    return new SpecRoundEnd(
        release,
        round,
        step,
        fromCommit,
        toCommit,
        documents,
        changes,
        sections,
        planningWrites,
        data,
        text,
        cleaned,
        removed);
  }

  // ---------------------------------------------------------------------------------------------
  // Comparing the sets
  // ---------------------------------------------------------------------------------------------

  private static final class Compared {
    final List<String> documents = new ArrayList<>();
    final List<SpecRoundChange> changes = new ArrayList<>();
    final List<SpecRoundSection> sections = new ArrayList<>();
    final List<SpecPlanningWrite> planningWrites = new ArrayList<>();
  }

  private static final class Pair {
    final String name;
    final String root;
    final SpecDocument before;
    final SpecDocument after;

    Pair(String name, String root, SpecDocument before, SpecDocument after) {
      this.name = name;
      this.root = root;
      this.before = before;
      this.after = after;
    }
  }

  private static final class Attribution {
    final List<String> items;
    final boolean unattributed;

    Attribution(List<String> items, boolean unattributed) {
      this.items = items;
      this.unattributed = unattributed;
    }
  }

  private static Compared compareSets(
      SpecModel model,
      SpecSchemaResolver resolver,
      SpecDocumentSet fromSet,
      SpecDocumentSet toSet,
      boolean attributing,
      boolean byHeadingIds) {
    SpecReflection refl = new SpecReflection(model);
    List<Pair> pairs = new ArrayList<>();
    for (String name : toSet.names()) {
      String root = toSet.rootOf(name);
      String old = fromSet.nameOf(root);
      pairs.add(
          new Pair(name, root, old == null ? new SpecDocument() : fromSet.get(old), toSet.get(name)));
    }
    for (String name : fromSet.names()) {
      String root = fromSet.rootOf(name);
      if (toSet.nameOf(root) != null) {
        continue;
      }
      pairs.add(new Pair(name, root, fromSet.get(name), new SpecDocument()));
    }

    Compared out = new Compared();
    for (Pair pair : pairs) {
      out.documents.add(pair.name);
    }
    for (Pair pair : pairs) {
      String name = pair.name;
      SpecDocument before = pair.before;
      SpecDocument after = pair.after;
      SpecVersionComparison comparison =
          SpecVersionCompare.compareSpecVersions(
              before, after, model, SpecCompareView.RELEASE, resolver);
      if (comparison.isEmpty()) {
        continue;
      }
      SpecRoot root = model.rootByType(pair.root);
      SpecMarkdownRendition fromView =
          before.isEmpty() ? null : new SpecDocumentMarkdown(model, before).exportRootWithMap(root);
      SpecMarkdownRendition toView =
          after.isEmpty() ? null : new SpecDocumentMarkdown(model, after).exportRootWithMap(root);
      Chunks fromChunks = new Chunks(fromView, refl.rootSegment(root));
      Chunks toChunks = new Chunks(toView, refl.rootSegment(root));

      Map<String, Integer> bySection = new HashMap<>();
      for (SpecVersionChange c : comparison.changes) {
        boolean removed = c.kind == SpecVersionChangeKind.REMOVED;
        List<SpecEmbeddedChange> embedded = c.embedded;
        Set<Integer> planning =
            embedded == null
                ? Set.of()
                : SpecDepUpdate.specPlanningWrites(
                    SpecEmbedded.specEmbeddedContentAt(model, c.path), embedded);
        if (!planning.isEmpty()) {
          String section =
              SpecEmbedded.specEmbeddedSectionId(model, removed ? before : after, c.path);
          List<Integer> sorted = new ArrayList<>(planning);
          Collections.sort(sorted);
          for (int i : sorted) {
            out.planningWrites.add(new SpecPlanningWrite(name, c.path, section, embedded.get(i)));
          }
          if (planning.size() == embedded.size()) {
            continue;
          }
        }
        Attribution attribution =
            byHeadingIds && isValue(c)
                ? attributeByHeading(c, removed ? before : after)
                : attribute(model, resolver, c, after, comparison.renamed);
        Chunks chunks = removed ? fromChunks : toChunks;
        String chain = chunks.chain(c.section, c.sectionId);
        int index = out.changes.size();
        out.changes.add(
            new SpecRoundChange(
                name,
                c,
                chain,
                attribution.items,
                attributing && attribution.unattributed,
                c.embedded == null
                    ? null
                    : SpecEmbedded.specEmbeddedSectionId(model, removed ? before : after, c.path),
                planning));
        String key = c.section;
        Integer at = bySection.get(key);
        if (at != null) {
          out.sections.get(at).changes.add(index);
          continue;
        }
        bySection.put(key, out.sections.size());
        String fromSection = fromSectionOf(c);
        boolean isItem = c.what == SpecVersionValueKind.ITEM;
        String nowPath = removed ? newPath(comparison, key) : key;
        boolean existedBefore =
            !(isItem && c.kind == SpecVersionChangeKind.ADDED)
                && fromSection != null
                && before.hasValuesUnder(fromSection);
        boolean existsNow = !(isItem && removed) && after.hasValuesUnder(nowPath);
        List<Integer> idx = new ArrayList<>();
        idx.add(index);
        out.sections.add(
            new SpecRoundSection(
                out.sections.size() + 1,
                name,
                key,
                chain,
                existedBefore ? fromChunks.chunk(fromSection) : null,
                existsNow ? toChunks.chunk(nowPath) : null,
                idx));
      }
    }
    return out;
  }

  private static String longestRenamed(Map<String, String> renamed, String path) {
    String best = null;
    for (String old : renamed.keySet()) {
      if ((path.equals(old) || path.startsWith(old + "/"))
          && (best == null || old.length() > best.length())) {
        best = old;
      }
    }
    return best == null ? path : renamed.get(best) + path.substring(best.length());
  }

  private static String newPath(SpecVersionComparison comparison, String path) {
    return longestRenamed(comparison.renamed, path);
  }

  private static String fromSectionOf(SpecVersionChange c) {
    String from = c.fromPath;
    if (from == null) {
      return null;
    }
    return c.what == SpecVersionValueKind.CONTENT || c.what == SpecVersionValueKind.FORM_FIELD
        ? SpecChangeMarks.specChangeSectionOf(from)
        : from;
  }

  private static List<String> sorted(java.util.Collection<String> c) {
    List<String> l = new ArrayList<>(c);
    Collections.sort(l);
    return l;
  }

  private static List<SpecRemovedMarks> markedValues(SpecDocument doc) {
    List<SpecRemovedMarks> out = new ArrayList<>();
    for (String p : sorted(doc.contentPaths())) {
      if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.content(p))) {
        out.add(new SpecRemovedMarks(p, null));
      }
    }
    for (String p : sorted(doc.formPaths())) {
      for (String f : sorted(doc.formFieldNames(p))) {
        if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.formField(p, f))) {
          out.add(new SpecRemovedMarks(p, f));
        }
      }
    }
    for (String p : sorted(doc.headlinePaths())) {
      if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.headline(p))) {
        out.add(new SpecRemovedMarks(p, SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD));
      }
    }
    out.sort(
        (a, b) -> {
          int c = a.path.compareTo(b.path);
          return c != 0
              ? c
              : (a.field == null ? "" : a.field).compareTo(b.field == null ? "" : b.field);
        });
    return out;
  }

  /** The change items of {@code text}'s release change marks, in order, each once. */
  private static List<String> tokens(String text) {
    List<String> out = new ArrayList<>();
    if (text == null || !text.contains("{#")) {
      return out;
    }
    for (SpecReviewAnnotations.ReviewMark m : SpecReviewAnnotations.reviewMarks(text)) {
      if (!m.releaseChange) {
        continue;
      }
      for (String i : m.changeItems) {
        if (!out.contains(i)) {
          out.add(i);
        }
      }
    }
    return out;
  }

  private static boolean isValue(SpecVersionChange c) {
    return c.what == SpecVersionValueKind.CONTENT
        || c.what == SpecVersionValueKind.FORM_FIELD
        || c.what == SpecVersionValueKind.HEADLINE;
  }

  private static Attribution attributeByHeading(SpecVersionChange c, SpecDocument holder) {
    List<String> items = tokens(c.newValue);
    List<String> heading = holder.changes(c.section);
    if (heading != null) {
      for (String i : heading) {
        if (!items.contains(i)) {
          items.add(i);
        }
      }
    }
    return new Attribution(items, items.isEmpty());
  }

  private static List<String> ids(SpecDocument after, String path) {
    List<String> l = after.changes(path);
    return l == null ? new ArrayList<>() : new ArrayList<>(l);
  }

  private static List<String> merged(List<String> a, List<String> b) {
    List<String> out = new ArrayList<>(a);
    for (String x : b) {
      if (!a.contains(x)) {
        out.add(x);
      }
    }
    return out;
  }

  private static Attribution attribute(
      SpecModel model,
      SpecSchemaResolver resolver,
      SpecVersionChange c,
      SpecDocument after,
      Map<String, String> renamed) {
    switch (c.what) {
      case CONTENT:
      case FORM_FIELD:
      case HEADLINE:
        {
          List<String> tokens = tokens(c.newValue);
          SpecEmbeddedContent def =
              c.what == SpecVersionValueKind.CONTENT
                  ? SpecEmbedded.specEmbeddedContentAt(model, c.path)
                  : null;
          String origNew =
              SpecVersionCompare.specRoundOriginalText(c.newValue == null ? "" : c.newValue);
          String origOld =
              SpecVersionCompare.specRoundOriginalText(c.oldValue == null ? "" : c.oldValue);
          if (def != null && !origNew.isEmpty() && !origOld.isEmpty()) {
            SpecEmbeddedParse pn = SpecEmbeddedParse.parse(origNew);
            SpecEmbeddedParse po = SpecEmbeddedParse.parse(origOld);
            if (pn.ok() && po.ok()) {
              List<SpecEmbeddedChange> all =
                  SpecVersionCompare.diffEmbeddedValues(po.value, pn.value, def.itemKey);
              Set<Integer> planning = SpecDepUpdate.specPlanningWrites(def, all);
              List<SpecEmbeddedChange> rest = new ArrayList<>();
              for (int i = 0; i < all.size(); i++) {
                if (!planning.contains(i)) {
                  rest.add(all.get(i));
                }
              }
              List<String> heading = ids(after, c.section);
              List<String> items = merged(tokens, heading);
              if (rest.isEmpty()) {
                return new Attribution(items, false);
              }
              SpecSchemaView view = SpecEmbedded.embeddedSchemaView(def, resolver);
              boolean unmarkedProse = false;
              boolean recordedOnly = false;
              for (SpecEmbeddedChange r : rest) {
                if (r.kind == SpecVersionChangeKind.CHANGED
                    && r.oldValue instanceof String
                    && r.newValue instanceof String
                    && isProseAt(view, r.pointer, def.itemKey != null)) {
                  unmarkedProse = true;
                } else {
                  recordedOnly = true;
                }
              }
              return new Attribution(items, unmarkedProse || (recordedOnly && heading.isEmpty()));
            }
          }
          return new Attribution(tokens, !origNew.equals(origOld));
        }
      case CODE_SPEC:
      case UNITS:
      case ITEM_ID:
        {
          List<String> items = ids(after, c.section);
          return new Attribution(items, items.isEmpty());
        }
      case ITEM:
        {
          if (c.kind == SpecVersionChangeKind.ADDED) {
            List<String> items = ids(after, c.path);
            return new Attribution(items, items.isEmpty());
          }
          String list = SpecVersionCompare.specListOfItem(c.path);
          List<String> items =
              list == null ? new ArrayList<>() : ids(after, longestRenamed(renamed, list));
          return new Attribution(items, items.isEmpty());
        }
      case ORDER:
      default:
        {
          List<String> items = ids(after, c.path);
          for (String i : after.listItems(c.path)) {
            items = merged(items, ids(after, i));
          }
          return new Attribution(items, items.isEmpty());
        }
    }
  }

  private static boolean isProseAt(SpecSchemaView view, String pointer, boolean keyed) {
    SpecSchemaView v = keyed ? (view == null ? null : view.items()) : view;
    if (pointer.isEmpty()) {
      return false;
    }
    for (String raw : pointer.substring(1).split("/", -1)) {
      String key = raw.replace("~1", "/").replace("~0", "~");
      v = v == null ? null : v.child(key);
      if (v == null) {
        return false;
      }
    }
    return v != null && v.isProse();
  }

  /**
   * The section-id chain of the section {@code section} of {@code document} as a round report
   * names a changed section: the ids of the headings of the document's rendition above it and its
   * own, an item without a heading of its own adding its section id. Null when no root of {@code
   * model} has {@code section}'s first segment.
   */
  public static String specSectionChain(SpecModel model, SpecDocument document, String section) {
    SpecReflection refl = new SpecReflection(model);
    SpecRoot root = refl.rootForSegment(section.split("/", -1)[0]);
    if (root == null) {
      return null;
    }
    SpecMarkdownRendition view =
        document.isEmpty() ? null : new SpecDocumentMarkdown(model, document).exportRootWithMap(root);
    return new Chunks(view, refl.rootSegment(root))
        .chain(section, SpecVersionCompare.specListItemSectionId(model, document, section));
  }

  /** A document's rendition cut into its sections' parts. */
  private static final class Chunks {
    private static final Pattern HEADING_ID = Pattern.compile("<!--\\[([^\\]]+)\\]");
    private static final Pattern HASHES = Pattern.compile("^(#+) ");
    private static final Pattern DIV = Pattern.compile("^<div class=\"heading([0-9]+)\"");

    final SpecMarkdownRendition rendition;
    final String rootSegment;
    final String[] lines;
    private List<Integer> headingLines;

    Chunks(SpecMarkdownRendition rendition, String rootSegment) {
      this.rendition = rendition;
      this.rootSegment = rootSegment;
      this.lines = rendition == null ? new String[0] : rendition.markdown.split("\n", -1);
    }

    List<Integer> headingLines() {
      if (headingLines == null) {
        headingLines =
            rendition == null ? new ArrayList<>() : new ArrayList<>(rendition.headingPaths.keySet());
        Collections.sort(headingLines);
      }
      return headingLines;
    }

    int lineOf(String path) {
      if (rendition == null) {
        return 0;
      }
      int best = 0;
      int bestLen = -1;
      for (int l : headingLines()) {
        String hp = rendition.headingPaths.get(l);
        if (covers(hp, path) && hp.length() > bestLen) {
          best = l;
          bestLen = hp.length();
        }
      }
      return best;
    }

    static boolean covers(String heading, String path) {
      if (path.equals(heading) || path.startsWith(heading + "/")) {
        return true;
      }
      if (!path.startsWith(heading + "-")) {
        return false;
      }
      int k = heading.length() + 1;
      int start = k;
      while (k < path.length() && path.charAt(k) >= '0' && path.charAt(k) <= '9') {
        k++;
      }
      return k > start && (k == path.length() || path.charAt(k) == '/');
    }

    static int level(String line) {
      Matcher h = HASHES.matcher(line);
      if (h.find()) {
        return h.group(1).length();
      }
      Matcher d = DIV.matcher(line);
      return d.find() ? Integer.parseInt(d.group(1)) : 0;
    }

    static String headingId(String line) {
      Matcher m = HEADING_ID.matcher(line);
      return m.find() ? m.group(1) : "";
    }

    String chain(String path, String sectionId) {
      int line = lineOf(path);
      if (line == 0) {
        return sectionId != null ? sectionId : rootSegment;
      }
      List<String> ids = new ArrayList<>();
      int level = level(lines[line - 1]);
      ids.add(headingId(lines[line - 1]));
      for (int l = line - 1; l >= 1 && level > 1; l--) {
        if (!rendition.headingPaths.containsKey(l)) {
          continue;
        }
        int lv = level(lines[l - 1]);
        if (lv > 0 && lv < level) {
          ids.add(0, headingId(lines[l - 1]));
          level = lv;
        }
      }
      String own = rendition.headingPaths.get(line);
      if (!own.equals(path) && sectionId != null) {
        ids.add(sectionId);
      }
      return String.join(" > ", ids);
    }

    String chunk(String path) {
      int line = lineOf(path);
      if (line == 0) {
        return null;
      }
      int next = 0;
      for (int l : headingLines()) {
        if (l > line) {
          next = l;
          break;
        }
      }
      int end = next == 0 ? lines.length : next - 1;
      List<String> part = new ArrayList<>();
      for (int i = line - 1; i < end; i++) {
        part.add(lines[i]);
      }
      while (!part.isEmpty() && part.get(part.size() - 1).trim().isEmpty()) {
        part.remove(part.size() - 1);
      }
      return String.join("\n", part);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // The report
  // ---------------------------------------------------------------------------------------------

  private static final Pattern BACKTICKS = Pattern.compile("^`+");

  static String fenced(String language, String text) {
    int longest = 0;
    for (String line : text.split("\n", -1)) {
      Matcher m = BACKTICKS.matcher(line.stripLeading());
      if (m.find() && m.group().length() > longest) {
        longest = m.group().length();
      }
    }
    String fence = "`".repeat(longest + 1 < 3 ? 3 : longest + 1);
    return fence + language + "\n" + text + "\n" + fence;
  }

  private static String describe(SpecRoundChange rc) {
    SpecVersionChange c = rc.change;
    String what;
    switch (c.what) {
      case CONTENT:
        what = "content";
        break;
      case FORM_FIELD:
        what = "form field " + c.field;
        break;
      case HEADLINE:
        what = "headline";
        break;
      case CODE_SPEC:
        what = "codeSpec";
        break;
      case UNITS:
        what = "units";
        break;
      case ITEM:
        what = "item " + (c.sectionId != null ? c.sectionId : c.path);
        break;
      case ITEM_ID:
        what = "section id";
        break;
      default:
        what = "order";
    }
    String items =
        rc.changeItems.isEmpty() ? "" : " (" + String.join(", ", rc.changeItems) + ")";
    return c.kind.value + " " + what + items + (rc.unattributed ? ", unattributed" : "");
  }

  private static String report(
      Map<String, String> release,
      String kind,
      String base,
      String round,
      String step,
      String fromCommit,
      String toCommit,
      List<String> documents,
      List<SpecRoundChange> changes,
      List<SpecRoundSection> sections,
      List<SpecPlanningWrite> planningWrites,
      Map<String, Object> data) {
    int unattributed = 0;
    for (SpecRoundChange c : changes) {
      if (c.unattributed) {
        unattributed++;
      }
    }
    boolean isRound = "round".equals(kind);
    boolean planning = !planningWrites.isEmpty();
    String product = release.get("product") == null ? "" : release.get("product");
    String version = release.get("version") == null ? "" : release.get("version");
    StringBuilder b = new StringBuilder();
    b.append("<!-- docspec: ")
        .append(planning ? CHANGE_REPORT_PLANNING_DOC_SPEC : CHANGE_REPORT_DOC_SPEC)
        .append(" -->\n");
    b.append("# <!--[CHANGE-REPORT]--> Change Report ")
        .append(isRound ? round : kind)
        .append(": ")
        .append(product)
        .append(" ")
        .append(version)
        .append("\n\n");
    b.append("## <!--[REPORT]--> Report\n\n");
    b.append("Kind: ").append(kind).append("\n");
    b.append("Product: ").append(product).append("\n");
    b.append("Version: ").append(version).append("\n");
    if (!isRound) {
      b.append("Base: ").append(base == null ? "-" : base).append("\n");
    }
    if (round != null) {
      b.append("Round: ").append(round).append("\n");
    }
    if (step != null) {
      b.append("Step: ").append(step).append("\n");
    }
    if (fromCommit != null) {
      b.append("FromCommit: ").append(fromCommit).append("\n");
    }
    if (toCommit != null) {
      b.append("ToCommit: ").append(toCommit).append("\n");
    }
    b.append("Documents: ")
        .append(documents.isEmpty() ? "-" : String.join(", ", documents))
        .append("\n");
    b.append("Summary: ")
        .append(changes.size())
        .append(" change(s) in ")
        .append(sections.size())
        .append(" section(s), ")
        .append(unattributed)
        .append(" unattributed")
        .append(planning ? ", " + planningWrites.size() + " planning write(s)" : "")
        .append("\n\n");
    b.append("## <!--[SECTIONS]--> Changed Sections\n\n");
    b.append(
            sections.isEmpty()
                ? (isRound
                    ? "The round changed no section."
                    : "The release changed no section of its base.")
                : isRound
                    ? "Every section the round changed, as it stood at the round start "
                        + "and as it stands now, with all its markers."
                    : "Every section the release changed, as it stood in the base and "
                        + "as it stands in the release, with its heading change ids.")
        .append("\n");
    for (SpecRoundSection s : sections) {
      List<SpecRoundChange> own = new ArrayList<>();
      for (int i : s.changes) {
        own.add(changes.get(i));
      }
      List<String> items = new ArrayList<>();
      int un = 0;
      List<String> described = new ArrayList<>();
      for (SpecRoundChange c : own) {
        for (String i : c.changeItems) {
          if (!items.contains(i)) {
            items.add(i);
          }
        }
        if (c.unattributed) {
          un++;
        }
        described.add(describe(c));
      }
      b.append("\n### <!--[CS-")
          .append(s.number)
          .append("]--> ")
          .append(s.document)
          .append(": ")
          .append(s.chain)
          .append("\n\n");
      b.append("Document: ").append(s.document).append("\n");
      b.append("Path: ").append(s.path).append("\n");
      b.append("ChangeItems: ")
          .append(items.isEmpty() ? "-" : String.join(", ", items))
          .append("\n");
      b.append("Unattributed: ").append(un).append("\n");
      b.append("Changes: ").append(String.join("; ", described)).append("\n");
      if (s.start != null) {
        b.append("\n#### <!--[START-")
            .append(s.number)
            .append("]--> ")
            .append(isRound ? "At the Round Start" : "In the Base")
            .append("\n\n");
        b.append(fenced("markdown", s.start)).append("\n");
      }
      if (s.now != null) {
        b.append("\n#### <!--[NOW-")
            .append(s.number)
            .append("]--> ")
            .append(isRound ? "Now" : "In the Release")
            .append("\n\n");
        b.append(fenced("markdown", s.now)).append("\n");
      }
    }
    if (planning) {
      b.append("\n## <!--[PLANNING]--> Planning Writes\n\n");
      b.append(
          "The dependency update's planning writes, apart from the "
              + "specification's changes: never change marks, never unattributed.\n\n");
      for (SpecPlanningWrite w : planningWrites) {
        SpecEmbeddedChange c = w.change;
        String address = w.address();
        b.append("- ")
            .append(w.document)
            .append(": ")
            .append(address != null ? address : c.key)
            .append(" `")
            .append(c.pointer)
            .append("` ")
            .append(c.kind.value)
            .append(": ")
            .append(SpecJsonSchemaChecker.jsonText(c.oldValue))
            .append(" → ")
            .append(SpecJsonSchemaChecker.jsonText(c.newValue))
            .append("\n");
      }
    }
    b.append("\n## <!--[CHANGES]--> Changes\n\n");
    b.append(SpecEmbedded.embeddedYamlFence(SpecEmbedded.writeEmbeddedYaml(data))).append("\n");
    return b.toString();
  }

}
