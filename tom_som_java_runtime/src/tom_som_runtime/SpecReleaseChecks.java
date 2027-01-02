package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The checks of a release's {@code PRM} together with its set ({@code
 * tom_specs_model_rules.md} §2.7, <i>the seven checks</i>; {@code
 * tom_specs_release_cycles.md} §RCY-PRM-CHK).
 *
 * <p>{@link #releaseChecks} runs the checks one release can decide alone:
 * references, categories, blocked features, heading change ids, defect details
 * and delivery. {@link #releaseLineFindings} runs the one that needs a
 * product's other releases: version, base and the releases in work per line.
 *
 * <p>A port of {@code tom_som_dart_runtime/lib/src/release/spec_release_checks.dart}
 * (by way of the TypeScript runtime's {@code release/spec_release_checks.ts}).
 */
public final class SpecReleaseChecks {
  private SpecReleaseChecks() {}

  /** The release kinds, in the model's order ({@code ReleaseKind}). */
  public static final List<String> RELEASE_KINDS =
      List.of("initial", "emergency", "patch", "minor", "major");

  /** The change categories A to F, in the model's order ({@code ChangeCategory}). */
  public static final List<String> CHANGE_CATEGORIES =
      List.of("aRequest", "bInternal", "cFeature", "dFix", "eCoreIdea", "fDefect");

  /**
   * Which categories each release kind takes ({@code tom_specs_release_cycles.md}
   * §RCY-MOD-KND): kind → category → the condition it is taken on, in the
   * model's order. A category a kind does not list is not accepted. The
   * conditions:
   *
   * <ul>
   *   <li>{@code yes}: taken;
   *   <li>{@code urgent}: an emergency takes it only when urgent, and {@code
   *       fixSized}: a patch takes an A item only when it is fix-sized — both
   *       need judgement, "confirmed by a person in the planning review", so the
   *       check reports them as info;
   *   <li>{@code notBlocked}: a minor takes a C feature only when it is no
   *       longer blocked, which {@code prmBlockedFeature} checks (for every
   *       kind).
   * </ul>
   *
   * <p>The initial development has no change set: it accepts no category.
   */
  public static final Map<String, Map<String, String>> RELEASE_CATEGORY_TABLE = categoryTable();

  private static Map<String, Map<String, String>> categoryTable() {
    Map<String, Map<String, String>> t = new LinkedHashMap<>();
    t.put("initial", Collections.emptyMap());
    t.put("emergency", ordered("dFix", "urgent", "fDefect", "urgent"));
    t.put("patch", ordered("aRequest", "fixSized", "dFix", "yes", "fDefect", "yes"));
    t.put(
        "minor",
        ordered(
            "aRequest", "yes", "bInternal", "yes", "cFeature", "notBlocked", "dFix", "yes",
            "fDefect", "yes"));
    t.put(
        "major",
        ordered(
            "aRequest", "yes", "bInternal", "yes", "cFeature", "yes", "dFix", "yes",
            "eCoreIdea", "yes", "fDefect", "yes"));
    return Collections.unmodifiableMap(t);
  }

  private static Map<String, String> ordered(String... kv) {
    Map<String, String> m = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      m.put(kv[i], kv[i + 1]);
    }
    return Collections.unmodifiableMap(m);
  }

  /**
   * The condition on which a release of {@code kind} takes an item of {@code
   * category} ({@link #RELEASE_CATEGORY_TABLE}), or {@code null} when it does
   * not take it.
   */
  public static String releaseCategoryCondition(String kind, String category) {
    Map<String, String> row = RELEASE_CATEGORY_TABLE.get(kind);
    return row == null ? null : row.get(category);
  }

  /** The item statuses from {@code specified} on: the item has changed sections. */
  public static final List<String> CHANGED_ITEM_STATUSES =
      List.of("specified", "realized", "delivered");

  /** The item statuses of an item no longer taken by the release. */
  public static final List<String> LEFT_ITEM_STATUSES = List.of("dropped", "moved");

  /**
   * The root causes whose defect may change only code: a test not derived (F1)
   * or a wrong test (F2) may add only a test.
   */
  public static final List<String> CODE_ONLY_ROOT_CAUSES =
      List.of("f1TestNotDerived", "f2TestWrong");

  /** The feature registry, by the section id of its entries' class. */
  public static final List<String> FEATURE_REGISTRY = List.of("FPE");

  /** The requirement registries a change item's {@code requirements} name. */
  public static final List<String> REQUIREMENT_REGISTRIES = List.of("FRE", "TERQ", "SECRQ", "ORRQ");

  /** The stage registry. */
  public static final List<String> STAGE_REGISTRY = List.of("STAGE");

  /** The deferred scope register of the Blueprint. */
  public static final List<String> DEFERRED_REGISTRY = List.of("DFSCP");

  /** The shared sections register. */
  public static final List<String> SHARED_SECTION_REGISTRY = List.of("SHSEC");

  /**
   * The ids the list entries of {@code documents} declare, by the section id of
   * their element class ({@code FPE}, {@code FRE}, {@code STAGE}, …): each
   * entry's stored id, else its positional one, in list order (lists sorted by
   * path).
   */
  public static Map<String, Set<String>> releaseRegistryIds(
      SpecModel model, List<SpecDocument> documents) {
    SpecReflection refl = new SpecReflection(model);
    Map<String, Set<String>> ids = new LinkedHashMap<>();
    for (SpecDocument d : documents) {
      for (String listPath : new TreeSet<>(d.listPaths())) {
        SpecResolution listRes = refl.resolve(listPath);
        String pattern = listRes == null || listRes.field == null ? null : listRes.field.sectionIdPattern;
        String stem =
            listRes != null && listRes.field != null
                ? listRes.field.name
                : listPath.substring(listPath.lastIndexOf('/') + 1);
        List<String> items = d.listItems(listPath);
        for (int i = 0; i < items.size(); i++) {
          SpecResolution r = refl.resolve(items.get(i));
          String sectionId = r == null || r.targetClass == null ? null : r.targetClass.sectionId;
          if (sectionId == null || sectionId.isEmpty()) {
            continue;
          }
          ids.computeIfAbsent(sectionId, k -> new LinkedHashSet<>())
              .add(
                  SpecSectionId.effectiveListItemSectionId(
                      d.itemSectionId(items.get(i)), pattern, i + 1, stem));
        }
      }
    }
    return ids;
  }

  /**
   * The checks of the release of {@code set} ({@code tom_specs_model_rules.md}
   * §2.7, checks 1 to 5 and 7; check 6 is {@link #releaseLineFindings}). A set
   * without a {@code PRM} answers no finding. {@code atGate}: the defect details
   * are complete at a gate, so a missing part is a finding; before it, an info
   * entry.
   *
   * <p>The findings are sorted by code (in {@link SpecReleaseFindingCode}
   * order), then path, field, concerns and message, each compared by UTF-16
   * code units.
   */
  public static List<SpecReleaseFinding> releaseChecks(SpecDocumentSet set, boolean atGate) {
    SpecRelease release = SpecRelease.read(set);
    if (release == null) {
      return List.of();
    }
    return releaseFindings(release, atGate);
  }

  /** {@link #releaseChecks} of a release already read. */
  public static List<SpecReleaseFinding> releaseFindings(SpecRelease release, boolean atGate) {
    Checks c = new Checks(release, atGate);
    c.references();
    c.categories();
    c.blockedFeatures();
    c.changeIds();
    c.defects();
    c.delivery();
    return sortReleaseFindings(c.out);
  }

  /** {@code findings} in the order {@link #releaseChecks} answers them (unmodifiable). */
  public static List<SpecReleaseFinding> sortReleaseFindings(List<SpecReleaseFinding> findings) {
    List<SpecReleaseFinding> out = new ArrayList<>(findings);
    out.sort(
        Comparator.comparingInt((SpecReleaseFinding f) -> f.code.ordinal())
            .thenComparing(f -> f.path)
            .thenComparing(f -> f.field == null ? "" : f.field)
            .thenComparing(f -> f.concerns == null ? "" : f.concerns)
            .thenComparing(f -> f.message));
    return Collections.unmodifiableList(out);
  }

  /**
   * Check 6 of {@code tom_specs_model_rules.md} §2.7 over a product's releases:
   * every version is unique in its product ({@code prmVersion}, at each later
   * release naming the earlier one's document), every base is a release of the
   * product that is released ({@code prmBase}), and at most one release that is
   * not an emergency is in work per line ({@code prmLineInWork}, at each release
   * after the first, the line read from {@code line}, else {@code <major>.x} of
   * the version). The releases are taken in the order given; so are the
   * findings.
   */
  public static List<SpecReleaseFinding> releaseLineFindings(List<SpecRelease> releases) {
    List<SpecReleaseFinding> out = new ArrayList<>();
    Map<String, SpecRelease> seen = new HashMap<>();
    Map<String, SpecRelease> inWork = new HashMap<>();
    for (SpecRelease r : releases) {
      SpecReleasePart rel = r.release;
      String product = rel.product == null ? "" : rel.product;
      String version = rel.version;
      if (version != null && !version.isEmpty()) {
        String key = product + "@" + version;
        SpecRelease earlier = seen.get(key);
        if (earlier != null) {
          out.add(
              new SpecReleaseFinding(
                  SpecReleaseFindingCode.PRM_VERSION,
                  r.prmName,
                  rel.path,
                  "version " + version + " of " + product + " is the version of "
                      + earlier.prmName + " too",
                  SpecReleaseSeverity.FINDING,
                  "version",
                  earlier.prmName));
        } else {
          seen.put(key, r);
        }
      }
      String base = rel.base;
      if (base != null && !base.isEmpty() && !"initial".equals(rel.kind)) {
        SpecRelease found = null;
        for (SpecRelease o : releases) {
          if (Objects.equals(o.release.product, rel.product)
              && Objects.equals(o.release.version, base)) {
            found = o;
            break;
          }
        }
        if (found == null) {
          out.add(
              new SpecReleaseFinding(
                  SpecReleaseFindingCode.PRM_BASE,
                  r.prmName,
                  rel.path,
                  "the base " + base + " is no release of " + product,
                  SpecReleaseSeverity.FINDING,
                  "base",
                  base));
        } else if (!"released".equals(found.release.status)) {
          out.add(
              new SpecReleaseFinding(
                  SpecReleaseFindingCode.PRM_BASE,
                  r.prmName,
                  rel.path,
                  "the base " + base + " is "
                      + (found.release.status == null ? "without a status" : found.release.status)
                      + ", not released",
                  SpecReleaseSeverity.FINDING,
                  "base",
                  found.prmName));
        }
      }
      if ("inWork".equals(rel.status) && !"emergency".equals(rel.kind)) {
        String line = releaseLineOf(rel);
        String key = product + "@" + line;
        SpecRelease first = inWork.get(key);
        if (first != null) {
          out.add(
              new SpecReleaseFinding(
                  SpecReleaseFindingCode.PRM_LINE_IN_WORK,
                  r.prmName,
                  rel.path,
                  "line " + line + " of " + product + " has " + first.prmName + " in work "
                      + "already; one release that is not an emergency is in work per line",
                  SpecReleaseSeverity.FINDING,
                  "status",
                  first.prmName));
        } else {
          inWork.put(key, r);
        }
      }
    }
    return Collections.unmodifiableList(out);
  }

  /**
   * The line of a release: its {@code line}, else {@code <major>.x} of its
   * version, else the empty string.
   */
  public static String releaseLineOf(SpecReleasePart release) {
    String line = release.line;
    if (line != null && !line.isEmpty()) {
      return line;
    }
    String version = release.version == null ? "" : release.version;
    int dot = version.indexOf('.');
    return dot > 0 ? version.substring(0, dot) + ".x" : "";
  }

  /**
   * Whether the dependency change {@code d} is available for a release planned
   * for {@code plannedRelease}: every todo it filed ({@code spec.generated}, at
   * least one) is {@code completed}, or its planned availability ({@code
   * spec.plannedAvailability}, which the dependency update writes; else the
   * entry's own {@code due}) is not later than the planned release date (both
   * ISO 8601 dates). Otherwise it is still unavailable.
   */
  public static boolean dependencyChangeAvailable(SpecDependencyChange d, String plannedRelease) {
    if (!d.generated.isEmpty()) {
      boolean all = true;
      for (SpecGeneratedTodo g : d.generated) {
        if (!"completed".equals(g.status)) {
          all = false;
          break;
        }
      }
      if (all) {
        return true;
      }
    }
    String due = date(d.plannedAvailability != null ? d.plannedAvailability : d.due);
    String planned = date(plannedRelease);
    return due != null && planned != null && due.compareTo(planned) <= 0;
  }

  private static final Pattern ISO_DATE = Pattern.compile("^[0-9]{4}-[0-9]{2}-[0-9]{2}");

  /** The {@code YYYY-MM-DD} an ISO 8601 date or date-time starts with, or {@code null}. */
  private static String date(String v) {
    if (v == null) {
      return null;
    }
    Matcher m = ISO_DATE.matcher(v);
    return m.find() ? m.group() : null;
  }

  private static boolean isEmpty(String s) {
    return s == null || s.isEmpty();
  }

  /** One run of the checks of a release. */
  private static final class Checks {
    final SpecRelease r;
    final boolean atGate;
    final List<SpecReleaseFinding> out = new ArrayList<>();
    private Map<String, Set<String>> declared;

    Checks(SpecRelease r, boolean atGate) {
      this.r = r;
      this.atGate = atGate;
    }

    void add(SpecReleaseFindingCode code, String path, String message) {
      add(code, path, message, null, null, false);
    }

    void add(
        SpecReleaseFindingCode code,
        String path,
        String message,
        String field,
        String concerns,
        boolean info) {
      out.add(
          new SpecReleaseFinding(
              code,
              r.prmName,
              path,
              message,
              info ? SpecReleaseSeverity.INFO : SpecReleaseSeverity.FINDING,
              field,
              concerns));
    }

    /** The items still taken by the release. */
    List<SpecChangeItem> taken() {
      List<SpecChangeItem> out = new ArrayList<>();
      for (SpecChangeItem i : r.changeItems) {
        if (!LEFT_ITEM_STATUSES.contains(i.status)) {
          out.add(i);
        }
      }
      return out;
    }

    Set<String> itemIds() {
      Set<String> ids = new HashSet<>();
      for (SpecChangeItem i : r.changeItems) {
        ids.add(i.id);
      }
      return ids;
    }

    /** The documents of the set other than the {@code PRM}, by name, in set order. */
    List<Map.Entry<String, SpecDocument>> specDocuments() {
      List<Map.Entry<String, SpecDocument>> out = new ArrayList<>();
      for (String n : r.set.names()) {
        if (!n.equals(r.prmName)) {
          out.add(new AbstractMap.SimpleImmutableEntry<>(n, r.set.get(n)));
        }
      }
      return out;
    }

    /**
     * Element class section id → the ids its entries declare, over every
     * document of the set other than the {@code PRM}.
     */
    Map<String, Set<String>> declared() {
      if (declared == null) {
        List<SpecDocument> docs = new ArrayList<>();
        for (Map.Entry<String, SpecDocument> e : specDocuments()) {
          docs.add(e.getValue());
        }
        declared = releaseRegistryIds(r.set.model, docs);
      }
      return declared;
    }

    // --- 1. References ------------------------------------------------------------

    void registry(
        boolean blueprintChecked,
        String path,
        String field,
        List<String> ids,
        List<String> registries,
        String what) {
      if (!blueprintChecked) {
        return;
      }
      for (String id : ids) {
        boolean found = false;
        for (String g : registries) {
          Set<String> s = declared().get(g);
          if (s != null && s.contains(id)) {
            found = true;
            break;
          }
        }
        if (found) {
          continue;
        }
        add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            path,
            what + " " + id + " is declared by no entry of " + String.join(", ", registries)
                + " in the set",
            field,
            id,
            false);
      }
    }

    void item(Set<String> ids, String path, String field, String id, String what) {
      if (isEmpty(id) || ids.contains(id)) {
        return;
      }
      add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          path,
          what + " " + id + " is no item of the change set",
          field,
          id,
          false);
    }

    void provider(Set<String> providerIds, String path, String field, String id) {
      if (isEmpty(id) || providerIds.contains(id)) {
        return;
      }
      add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          path,
          "provider " + id + " is no provider of the release",
          field,
          id,
          false);
    }

    void references() {
      SpecReleasePart rel = r.release;
      if ("initial".equals(rel.kind)) {
        if (!isEmpty(rel.base)) {
          add(
              SpecReleaseFindingCode.PRM_REFERENCE,
              rel.path,
              "the initial development has no base release, but names " + rel.base,
              "base",
              rel.base,
              false);
        }
      } else if (isEmpty(rel.base)) {
        add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            rel.path,
            "a release that is not the initial development names its base release",
            "base",
            null,
            false);
      } else {
        version(rel.path, "base", rel.base, "the base release");
      }
      for (SpecTakenInRelease t : rel.takenIn) {
        version(t.path + "/content", "version", t.version, "a release taken in");
      }
      for (SpecReplayedRelease p : rel.replays) {
        version(p.path + "/content", "version", p.version, "a replayed release");
      }

      boolean blueprintChecked = r.blueprintName != null;
      if (!blueprintChecked) {
        add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            r.changeSetPath.split("/", -1)[0],
            "the set holds no Solution Blueprint: the references into it "
                + "(features, requirements, stages, shared sections) are not checked",
            null,
            null,
            true);
      }

      Set<String> ids = itemIds();
      Set<String> replayed = new HashSet<>();
      for (SpecReplayedRelease p : rel.replays) {
        if (p.version != null) {
          replayed.add(p.version);
        }
      }
      for (SpecChangeItem i : r.changeItems) {
        registry(blueprintChecked, i.formPath(), "features", i.features, FEATURE_REGISTRY, "feature");
        registry(
            blueprintChecked,
            i.formPath(),
            "requirements",
            i.requirements,
            REQUIREMENT_REGISTRIES,
            "requirement");
        registry(blueprintChecked, i.formPath(), "stages", i.stages, STAGE_REGISTRY, "stage");
        String replaces = i.replaces;
        if (!isEmpty(replaces)) {
          SpecChangeItemRef ref = SpecChangeItemRef.parse(replaces);
          if (ref == null || !ref.qualified()) {
            add(
                SpecReleaseFindingCode.PRM_REFERENCE,
                i.formPath(),
                "replaces \"" + replaces
                    + "\" is no item of a replayed release, <version>:CHI-ITEM-<n>",
                "replaces",
                replaces,
                false);
          } else if (!replayed.contains(ref.version)) {
            add(
                SpecReleaseFindingCode.PRM_REFERENCE,
                i.formPath(),
                "replaces " + replaces + ", but " + ref.version
                    + " is no release this release replays",
                "replaces",
                replaces,
                false);
          }
        }
        if (i.defect != null) {
          for (SpecGapClosure g : i.defect.sameGapElsewhere) {
            item(ids, g.path + "/content", "closedBy", g.closedBy, "the closing item");
          }
        }
      }

      Set<String> providerIds = new HashSet<>();
      for (SpecProvider p : r.providers) {
        providerIds.add(p.id);
      }

      for (SpecSyncPoint s : r.syncPoints) {
        provider(providerIds, s.path + "/content", "partnerProduct", s.partnerProduct);
        if (s.sharedSectionsPath != null) {
          registry(
              blueprintChecked,
              s.sharedSectionsPath,
              "refs",
              s.sharedSections,
              SHARED_SECTION_REGISTRY,
              "shared section");
        }
      }

      for (SpecDependencyChange d : r.dependencyChanges) {
        String at = d.address();
        provider(providerIds, at, "spec.provider", d.provider);
        interfaceRef(at, d.interfacePath);
        boolean later = d.neededByOtherRelease(rel.version);
        if (d.neededByRelease != null) {
          neededByRelease(at, d, rel.product);
        }
        // A later release's change items are that release's, not this one's.
        if (!later) {
          for (String id : d.neededByChangeItems) {
            item(ids, at, "spec.neededBy.changeItems", id, "the change item");
          }
        }
        registry(
            blueprintChecked, at, "spec.neededBy.features", d.neededByFeatures, FEATURE_REGISTRY,
            "feature");
        registry(
            blueprintChecked, at, "spec.neededBy.stages", d.neededByStages, STAGE_REGISTRY, "stage");
        registry(
            blueprintChecked, at, "spec.neededBy.deferred", d.neededByDeferred, DEFERRED_REGISTRY,
            "deferred item");
        // As Dart interpolates it: a missing product or version reads `null`.
        String own = rel.product + "@" + rel.version + "#";
        for (String q : d.changeItems) {
          if (!q.startsWith(own)) {
            continue;
          }
          item(ids, at, "spec.changeItems", q.substring(own.length()), "the change item");
        }
      }

      SpecDeliveryRecord dlr = r.deliveryRecord;
      registry(
          blueprintChecked, dlr.formPath(), "stagesDelivered", dlr.stagesDelivered, STAGE_REGISTRY,
          "stage");
      for (SpecDeliveredItem e : dlr.items) {
        item(ids, e.path + "/content", "changeItem", e.changeItem, "the change item");
      }
      for (SpecSwitchedOffFeature s : dlr.switchedOff) {
        registry(
            blueprintChecked,
            s.path + "/content",
            "feature",
            isEmpty(s.feature) ? List.of() : List.of(s.feature),
            FEATURE_REGISTRY,
            "feature");
      }
      for (SpecFeatureStatus f : dlr.featureStatus) {
        registry(
            blueprintChecked,
            f.path + "/content",
            "feature",
            isEmpty(f.feature) ? List.of() : List.of(f.feature),
            FEATURE_REGISTRY,
            "feature");
      }
    }

    void version(String path, String field, String version, String what) {
      if (isEmpty(version) || SpecChangeItems.isReleaseVersion(version)) {
        return;
      }
      add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          path,
          what + " \"" + version + "\" is no release version (major.minor.patch)",
          field,
          version,
          false);
    }

    /**
     * A dependency change's {@code spec.neededBy.release}: a release version, of
     * this product when it names one.
     */
    void neededByRelease(String at, SpecDependencyChange d, String product) {
      String field = "spec.neededBy.release";
      String named = d.neededByProduct();
      if (named != null && product != null && !named.equals(product)) {
        add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            at,
            "the release " + d.neededByRelease + " that needs the dependency change "
                + "is one of " + named + ", not of " + product,
            field,
            d.neededByRelease,
            false);
      }
      version(at, field, d.neededByVersion(), "the release that needs it");
    }

    /**
     * A dependency change's interface: a document path whose first segment is a
     * root of the model, holding a value in that root's document. A root whose
     * document the set does not hold cannot be checked: info.
     */
    void interfaceRef(String at, String path) {
      if (isEmpty(path)) {
        return;
      }
      SpecDocumentSet set = r.set;
      String root = path.split("/", -1)[0];
      boolean known = false;
      for (SpecRoot x : set.model.roots) {
        if (root.equals(x.sectionId)) {
          known = true;
          break;
        }
      }
      String name = known ? set.nameOf(root) : null;
      if (known && name == null) {
        add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            at,
            "the interface " + path + " is in a " + root
                + " document the set does not hold; it is not checked",
            "spec.interface",
            path,
            true);
        return;
      }
      if (known && set.get(name).hasValuesUnder(path)) {
        return;
      }
      add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          at,
          known
              ? "the interface " + path + " holds nothing in " + name
              : "the interface " + path + " names no document root of the model",
          "spec.interface",
          path,
          false);
    }

    // --- 2. Categories ------------------------------------------------------------

    void categories() {
      String kind = r.release.kind;
      if (kind == null || !RELEASE_CATEGORY_TABLE.containsKey(kind)) {
        add(
            SpecReleaseFindingCode.PRM_CATEGORY,
            r.release.path,
            kind == null
                ? "the release has no kind, so no category can be checked"
                : "the kind \"" + kind + "\" is no release kind ("
                    + String.join(", ", RELEASE_KINDS) + ")",
            "kind",
            kind,
            false);
        return;
      }
      for (SpecChangeItem i : taken()) {
        String category = i.category;
        if (category == null || !CHANGE_CATEGORIES.contains(category)) {
          add(
              SpecReleaseFindingCode.PRM_CATEGORY,
              i.formPath(),
              category == null
                  ? i.id + " has no category"
                  : i.id + " has the category \"" + category + "\", which is none of "
                      + String.join(", ", CHANGE_CATEGORIES),
              "category",
              category,
              false);
          continue;
        }
        String condition = releaseCategoryCondition(kind, category);
        if (condition == null) {
          add(
              SpecReleaseFindingCode.PRM_CATEGORY,
              i.formPath(),
              "initial".equals(kind)
                  ? "the initial development has no change set; " + i.id + " (" + category
                      + ") is not taken"
                  : ("emergency".equals(kind) ? "an" : "a") + " " + kind + " release takes "
                      + "no " + category + " item (" + i.id + ")",
              "category",
              category,
              false);
        } else if (condition.equals("urgent")) {
          add(
              SpecReleaseFindingCode.PRM_CATEGORY,
              i.formPath(),
              "an emergency takes " + i.id + " (" + category + ") only when it is urgent: "
                  + "confirmed by a person in the planning review",
              "category",
              category,
              true);
        } else if (condition.equals("fixSized")) {
          add(
              SpecReleaseFindingCode.PRM_CATEGORY,
              i.formPath(),
              "a patch takes " + i.id + " (" + category + ") only when it is fix-sized: "
                  + "confirmed by a person in the planning review",
              "category",
              category,
              true);
        }
      }
    }

    // --- 3. Blocked features ------------------------------------------------------

    void blockedFeatures() {
      String planned = r.release.plannedRelease;
      for (SpecChangeItem i : taken()) {
        if (!"cFeature".equals(i.category)) {
          continue;
        }
        for (String f : i.features) {
          for (SpecDependencyChange d : r.dependencyChanges) {
            if (!d.neededByFeatures.contains(f) || dependencyChangeAvailable(d, planned)) {
              continue;
            }
            add(
                SpecReleaseFindingCode.PRM_BLOCKED_FEATURE,
                i.formPath(),
                "feature " + f + " of " + i.id + " needs " + d.id
                    + ", which is still unavailable for this release",
                "features",
                d.address(),
                false);
          }
        }
      }
    }

    // --- 4. Heading change ids ----------------------------------------------------

    void changeIds() {
      Set<String> ids = itemIds();
      Set<String> takenIn = new HashSet<>();
      for (SpecTakenInRelease t : r.release.takenIn) {
        if (t.version != null) {
          takenIn.add(t.version);
        }
      }
      Set<String> named = new HashSet<>();
      for (String name : r.set.names()) {
        SpecDocument d = r.set.get(name);
        for (String path : new TreeSet<>(d.changesPaths())) {
          for (String text : d.changes(path)) {
            SpecChangeItemRef ref = SpecChangeItemRef.parse(text);
            if (ref == null) {
              continue; // changesMalformed, the instance tier's
            }
            if (!ref.qualified()) {
              named.add(ref.id);
              if (ids.contains(ref.id)) {
                continue;
              }
              add(
                  SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
                  r.changeSetPath,
                  "the heading change id " + ref.id + " names no item of the change set",
                  null,
                  path,
                  false);
            } else if (!takenIn.contains(ref.version)) {
              add(
                  SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
                  r.release.path,
                  "the heading change id " + ref + " names release " + ref.version
                      + ", which is not taken in",
                  "takenIn",
                  path,
                  false);
            }
          }
        }
      }
      for (SpecChangeItem i : r.changeItems) {
        if (!CHANGED_ITEM_STATUSES.contains(i.status) || named.contains(i.id)) {
          continue;
        }
        if ("fDefect".equals(i.category)
            && i.defect != null
            && CODE_ONLY_ROOT_CAUSES.contains(i.defect.rootCause)) {
          continue;
        }
        add(
            SpecReleaseFindingCode.PRM_UNCHANGED_ITEM,
            i.path,
            i.id + " is " + i.status + " but no heading names it among its change ids");
      }
    }

    // --- 5. Defect details --------------------------------------------------------

    void missing(SpecChangeItem i, String at, String field, String what) {
      add(
          SpecReleaseFindingCode.PRM_DEFECT_DETAIL,
          at,
          i.id + " has no " + what + (atGate ? "" : " yet (a gate requires it)"),
          field,
          null,
          !atGate);
    }

    void defects() {
      for (SpecChangeItem i : taken()) {
        if (!"fDefect".equals(i.category)) {
          continue;
        }
        SpecDefectDetail d = i.defect;
        String at = d != null ? d.path : i.path + "/defectDetail";
        if (d == null || isEmpty(d.rootCause)) {
          missing(i, at, "rootCause", "root cause");
        }
        if (d == null || d.clarifications.isEmpty()) {
          missing(i, at, "clarifications", "clarification");
        }
        if (d == null || d.regressionTests.isEmpty()) {
          missing(i, at, "regressionTests", "regression test");
        }
        List<SpecEvidenceRun> runs = d == null ? List.of() : d.evidence;
        boolean red = false;
        boolean green = false;
        for (SpecEvidenceRun e : runs) {
          red |= "base".equals(e.side) && "fail".equals(e.result);
          green |= "release".equals(e.side) && "pass".equals(e.result);
        }
        if (!red) {
          missing(i, at, "evidence", "red run on the base (a base run that fails)");
        }
        if (!green) {
          missing(i, at, "evidence", "green run on the release (a release run that passes)");
        }
        if (d == null || isEmpty(d.escapeNote)) {
          missing(i, at, "escapeNote", "escape note");
        }
      }

      String version = r.release.version;
      if (isEmpty(version)) {
        return;
      }
      for (Map.Entry<String, SpecDocument> e : specDocuments()) {
        SpecDocument d = e.getValue();
        for (String path : new TreeSet<>(d.formPaths())) {
          String raw = d.formField(path, "origin");
          String origin = raw == null ? null : raw.trim();
          if (isEmpty(origin)) {
            continue;
          }
          SpecChangeItemRef ref = SpecChangeItemRef.parse(origin);
          if (ref == null || !version.equals(ref.version)) {
            continue;
          }
          SpecChangeItem item = r.item(ref.id);
          if (item != null && "fDefect".equals(item.category)) {
            continue;
          }
          add(
              SpecReleaseFindingCode.PRM_CLARIFICATION_ORIGIN,
              r.changeSetPath,
              item == null
                  ? "the clarification origin " + origin + " names no item of the change set"
                  : "the clarification origin " + origin + " names " + ref.id
                      + ", which is no category F item",
              "origin",
              path,
              false);
        }
      }
    }

    // --- 7. Delivery --------------------------------------------------------------

    void delivery() {
      SpecDeliveryRecord dlr = r.deliveryRecord;
      for (SpecDeliveredItem e : dlr.items) {
        if (!Boolean.TRUE.equals(e.delivered)) {
          continue;
        }
        for (Map.Entry<String, Boolean> c : e.conditions().entrySet()) {
          Boolean v = c.getValue();
          if (Boolean.TRUE.equals(v)) {
            continue;
          }
          add(
              SpecReleaseFindingCode.PRM_DELIVERY,
              e.path + "/content",
              (e.changeItem == null ? e.id : e.changeItem) + " is recorded delivered, but "
                  + c.getKey() + " " + (Boolean.FALSE.equals(v) ? "is false" : "is not recorded"),
              c.getKey(),
              e.changeItem,
              false);
        }
      }
      for (SpecChangeItem i : r.changeItems) {
        if (!"delivered".equals(i.status)) {
          continue;
        }
        SpecDeliveredItem entry = null;
        for (SpecDeliveredItem e : dlr.items) {
          if (i.id.equals(e.changeItem)) {
            entry = e;
            break;
          }
        }
        if (entry == null) {
          add(
              SpecReleaseFindingCode.PRM_DELIVERY,
              i.formPath(),
              i.id + " is delivered, but the delivery record holds no entry for it",
              "status",
              null,
              false);
        } else if (!Boolean.TRUE.equals(entry.delivered)) {
          add(
              SpecReleaseFindingCode.PRM_DELIVERY,
              i.formPath(),
              i.id + " is delivered, but its delivery record entry says it is not",
              "status",
              entry.path,
              false);
        }
      }
      if ("released".equals(r.release.status)) {
        if (!dlr.present) {
          add(
              SpecReleaseFindingCode.PRM_DELIVERY,
              dlr.path,
              "the release is released, but has no delivery record");
        }
        if (isEmpty(dlr.changeReport)) {
          add(
              SpecReleaseFindingCode.PRM_DELIVERY,
              dlr.formPath(),
              "the release is released, but its delivery record names no release change report",
              "changeReport",
              null,
              false);
        }
      }
    }
  }
}
