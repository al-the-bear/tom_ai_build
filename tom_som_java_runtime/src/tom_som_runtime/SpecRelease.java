package tom_som_runtime;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * A release's document {@code PRM} ({@code D14ProductReleaseManagement}) read
 * into one model with the release's working copy of the Solution Blueprint
 * ({@code tom_specs_model_rules.md} §2.7; {@code tom_specs_release_cycles.md}
 * §RCY-PRM-CHK): the release, its change set, its providers, dependency
 * changes, synchronization points, impact set reference and delivery record.
 *
 * <p>{@link #read} finds the two in a {@link SpecDocumentSet} and answers typed
 * views of the {@code PRM}'s parts. Every value is read as written — enum
 * values as their names ({@code inWork}, {@code fDefect}), dates as their text
 * — so a view says what the document holds and the checks ({@link
 * SpecReleaseChecks#releaseChecks}) say what is wrong with it. Navigation
 * follows the model's member names, so the views read any model that declares
 * the {@code PRM}'s classes.
 *
 * <p>A port of {@code tom_som_dart_runtime/lib/src/release/spec_release.dart}
 * (by way of the TypeScript runtime's {@code release/spec_release.ts}); the
 * reader part only.
 */
public final class SpecRelease {
  /** The section id of the release document's root. */
  public static final String PRM_ROOT_SECTION_ID = "PRM";

  /** The section id of the Solution Blueprint's root. */
  public static final String BLUEPRINT_ROOT_SECTION_ID = "SBP";

  /** The set the release was read from. */
  public final SpecDocumentSet set;
  /** The name of the {@code PRM} document in the set. */
  public final String prmName;
  /** The {@code PRM} document. */
  public final SpecDocument prm;
  /** The name of the Blueprint document in the set; {@code null} when it holds none. */
  public final String blueprintName;
  /** The {@code REL} part. */
  public final SpecReleasePart release;
  /** The change set's items, in list order. */
  public final List<SpecChangeItem> changeItems;
  /** The path of the change set list. */
  public final String changeSetPath;
  /** The providers, in list order. */
  public final List<SpecProvider> providers;
  /** The dependency changes, in the embedded list's order. */
  public final List<SpecDependencyChange> dependencyChanges;
  /** The path of the embedded dependency change list's content leaf. */
  public final String dependencyChangesPath;
  /**
   * Why the embedded dependency change list did not read (a {@link
   * SpecEmbeddedException#code}, {@code embeddedParse} ...); {@code null} when
   * it read or holds nothing.
   */
  public final String dependencyChangesError;
  /** The synchronization points, in list order. */
  public final List<SpecSyncPoint> syncPoints;
  /** The path of the impact set reference's content. */
  public final String impactSetPath;
  /** The impact set reference (the form's {@code path} field). */
  public final String impactSet;
  /** The delivery record. */
  public final SpecDeliveryRecord deliveryRecord;

  private SpecRelease(
      SpecDocumentSet set,
      String prmName,
      SpecDocument prm,
      String blueprintName,
      SpecReleasePart release,
      List<SpecChangeItem> changeItems,
      String changeSetPath,
      List<SpecProvider> providers,
      List<SpecDependencyChange> dependencyChanges,
      String dependencyChangesPath,
      String dependencyChangesError,
      List<SpecSyncPoint> syncPoints,
      String impactSetPath,
      String impactSet,
      SpecDeliveryRecord deliveryRecord) {
    this.set = set;
    this.prmName = prmName;
    this.prm = prm;
    this.blueprintName = blueprintName;
    this.release = release;
    this.changeItems = List.copyOf(changeItems);
    this.changeSetPath = changeSetPath;
    this.providers = List.copyOf(providers);
    this.dependencyChanges = List.copyOf(dependencyChanges);
    this.dependencyChangesPath = dependencyChangesPath;
    this.dependencyChangesError = dependencyChangesError;
    this.syncPoints = List.copyOf(syncPoints);
    this.impactSetPath = impactSetPath;
    this.impactSet = impactSet;
    this.deliveryRecord = deliveryRecord;
  }

  /** The Blueprint document, or {@code null}. */
  public SpecDocument blueprint() {
    return blueprintName == null ? null : set.get(blueprintName);
  }

  /** The change item {@code id} ({@code CHI-ITEM-<n>}), or {@code null}. */
  public SpecChangeItem item(String id) {
    for (SpecChangeItem i : changeItems) {
      if (i.id.equals(id)) {
        return i;
      }
    }
    return null;
  }

  /** {@code <product>@<version>}, the release's name in a product's line. */
  public String label() {
    return (release.product == null ? "?" : release.product)
        + "@"
        + (release.version == null ? "?" : release.version);
  }

  /**
   * Reads the release of {@code set}: its {@code PRM} document (root section id
   * {@code PRM}) and its Blueprint ({@code SBP}, {@code null} when absent). A
   * set without a {@code PRM} answers {@code null}. A set never holds two
   * documents of one root: {@link SpecDocumentSet} refuses them
   * ({@code sameRoot}, or {@code overlap} for fragments that both write the
   * release).
   */
  public static SpecRelease read(SpecDocumentSet set) {
    String prmName = set.nameOf(PRM_ROOT_SECTION_ID);
    if (prmName == null) {
      return null;
    }
    SpecDocument prm = set.get(prmName);
    String rootType = set.rootOf(prmName);
    SomMetaTree tree = SomMetaBridge.buildSomMetaTree(set.model, rootType);
    return new Reader(set, prmName, prm, tree).read();
  }

  /** The canonical JSON form the corpus compares. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("prm", prmName);
    out.put("blueprint", blueprintName);
    out.put("release", release.toJson());
    out.put("changeSet", changeSetPath);
    List<Object> items = new ArrayList<>();
    for (SpecChangeItem i : changeItems) {
      items.add(i.toJson());
    }
    out.put("changeItems", items);
    List<Object> prv = new ArrayList<>();
    for (SpecProvider p : providers) {
      prv.add(p.toJson());
    }
    out.put("providers", prv);
    List<Object> deps = new ArrayList<>();
    for (SpecDependencyChange d : dependencyChanges) {
      deps.add(d.toJson());
    }
    out.put("dependencyChanges", deps);
    out.put("dependencyChangesError", dependencyChangesError);
    List<Object> sync = new ArrayList<>();
    for (SpecSyncPoint s : syncPoints) {
      sync.add(s.toJson());
    }
    out.put("syncPoints", sync);
    out.put("impactSet", impactSet);
    out.put("deliveryRecord", deliveryRecord.toJson());
    return out;
  }

  /** A comma-separated value as its items, trimmed, empty ones dropped. */
  public static List<String> splitReleaseList(String value) {
    List<String> out = new ArrayList<>();
    for (String s : (value == null ? "" : value).split(",", -1)) {
      String t = s.trim();
      if (!t.isEmpty()) {
        out.add(t);
      }
    }
    return out;
  }

  // --- the reader ---------------------------------------------------------------

  /** An item of a list: its path, its effective section id, its form's values. */
  private static final class Item {
    final String path;
    final String id;
    final Map<String, String> form;

    Item(String path, String id, Map<String, String> form) {
      this.path = path;
      this.id = id;
      this.form = form;
    }

    String f(String key) {
      return form.get(key);
    }
  }

  private static final class Reader {
    private final SpecDocumentSet set;
    private final String prmName;
    private final SpecDocument doc;
    private final SomMetaTree tree;

    Reader(SpecDocumentSet set, String prmName, SpecDocument doc, SomMetaTree tree) {
      this.set = set;
      this.prmName = prmName;
      this.doc = doc;
      this.tree = tree;
    }

    SpecRelease read() {
      SomMetaNode root = tree.root;
      String rootPath = root.segment();

      SomMetaNode rel = root.childByMember("release");
      String relPath = join(rootPath, rel);
      Map<String, String> relForm = form(relPath, rel);
      List<SpecTakenInRelease> takenIn = new ArrayList<>();
      for (Item i : items(relPath, rel, "takenIn")) {
        takenIn.add(new SpecTakenInRelease(i.path, i.id, i.f("version"), i.f("date")));
      }
      List<SpecReplayedRelease> replays = new ArrayList<>();
      for (Item i : items(relPath, rel, "replays")) {
        replays.add(new SpecReplayedRelease(i.path, i.id, i.f("version")));
      }
      List<SpecOwedReplay> owed = new ArrayList<>();
      for (Item i : items(relPath, rel, "owedReplays")) {
        owed.add(new SpecOwedReplay(i.path, i.id, i.f("version"), i.f("date")));
      }
      SpecReleasePart release =
          new SpecReleasePart(
              relPath + "/content",
              relForm.get("product"),
              relForm.get("version"),
              relForm.get("kind"),
              relForm.get("line"),
              relForm.get("path"),
              relForm.get("status"),
              relForm.get("base"),
              relForm.get("plannedStart"),
              relForm.get("actualStart"),
              relForm.get("plannedRelease"),
              relForm.get("actualRelease"),
              relForm.get("tag"),
              relForm.get("nextReview"),
              takenIn,
              replays,
              owed);

      SomMetaNode changeSet = root.childByMember("changeSet");
      List<SpecChangeItem> changeItems = new ArrayList<>();
      for (Item v : items(rootPath, root, "changeSet")) {
        SomMetaNode element = changeSet == null ? null : changeSet.elementNode;
        SomMetaNode defectNode = element == null ? null : element.childByMember("defectDetail");
        String defectPath = join(v.path, defectNode);
        SpecDefectDetail defect = null;
        if (defectNode != null && doc.hasValuesUnder(defectPath)) {
          Map<String, String> df = form(defectPath, defectNode);
          List<SpecEvidenceRun> evidence = new ArrayList<>();
          for (Item e : items(defectPath, defectNode, "evidence")) {
            evidence.add(
                new SpecEvidenceRun(
                    e.path, e.id, e.f("side"), e.f("commit"), e.f("date"), e.f("result"),
                    e.f("path")));
          }
          List<SpecGapClosure> gaps = new ArrayList<>();
          for (Item g : items(defectPath, defectNode, "sameGapElsewhere")) {
            gaps.add(new SpecGapClosure(g.path, g.id, g.f("place"), g.f("closedBy")));
          }
          defect =
              new SpecDefectDetail(
                  defectPath,
                  df.get("rootCause"),
                  df.get("escapeNote"),
                  splitReleaseList(df.get("clarifications")),
                  splitReleaseList(df.get("regressionTests")),
                  evidence,
                  gaps);
        }
        changeItems.add(
            new SpecChangeItem(
                v.path,
                v.id,
                doc.headline(v.path),
                v.f("category"),
                v.f("todo"),
                v.f("source"),
                v.f("status"),
                v.f("statusReason"),
                v.f("replaces"),
                splitReleaseList(v.f("features")),
                splitReleaseList(v.f("requirements")),
                splitReleaseList(v.f("stages")),
                v.f("intendedEffect"),
                v.f("exclusions"),
                v.f("userVisibleOutcome"),
                defect));
      }

      List<SpecProvider> providers = new ArrayList<>();
      for (Item v : items(rootPath, root, "providers")) {
        providers.add(
            new SpecProvider(
                v.path,
                v.id,
                doc.headline(v.path),
                v.f("kind"),
                v.f("quest"),
                v.f("repository"),
                v.f("forkOrOrganisation"),
                v.f("specRoot"),
                v.f("flow")));
      }

      SomMetaNode syncNode = root.childByMember("synchronizationPoints");
      List<SpecSyncPoint> syncPoints = new ArrayList<>();
      for (Item v : items(rootPath, root, "synchronizationPoints")) {
        SomMetaNode shared =
            syncNode == null || syncNode.elementNode == null
                ? null
                : syncNode.elementNode.childByMember("sharedSections");
        String sharedPath = shared == null ? null : join(v.path, shared);
        syncPoints.add(
            new SpecSyncPoint(
                v.path,
                v.id,
                v.f("partnerProduct"),
                v.f("partnerRelease"),
                v.f("position"),
                v.f("state"),
                v.f("agreedDate"),
                v.f("decision"),
                sharedPath == null
                    ? List.of()
                    : splitReleaseList(doc.formField(sharedPath, "refs")),
                sharedPath));
      }

      SomMetaNode depNode = root.childByMember("dependencyChanges");
      String depPath = join(rootPath, depNode) + "/content";
      List<SpecDependencyChange> deps = new ArrayList<>();
      String depError = null;
      try {
        Object value = SpecEmbedded.embedded(doc, depPath);
        if (value instanceof List) {
          for (Object e : (List<?>) value) {
            if (e instanceof Map) {
              deps.add(dependencyChange(depPath, (Map<?, ?>) e));
            }
          }
        }
      } catch (SpecEmbeddedException e) {
        depError = e.code;
      }

      SomMetaNode impactNode = root.childByMember("impactSet");
      String impactPath = join(rootPath, impactNode) + "/content";

      SomMetaNode dlrNode = root.childByMember("deliveryRecord");
      String dlrPath = join(rootPath, dlrNode);
      Map<String, String> dlrForm = form(dlrPath, dlrNode);
      List<SpecDeliveredItem> delivered = new ArrayList<>();
      for (Item v : items(dlrPath, dlrNode, "items")) {
        delivered.add(
            new SpecDeliveredItem(
                v.path,
                v.id,
                v.f("changeItem"),
                bool(v.f("delivered")),
                bool(v.f("released")),
                bool(v.f("acceptancePassed")),
                bool(v.f("dependenciesInProduction")),
                bool(v.f("enabledForUsers")),
                bool(v.f("documentationUpdated"))));
      }
      List<SpecSwitchedOffFeature> switchedOff = new ArrayList<>();
      for (Item v : items(dlrPath, dlrNode, "switchedOff")) {
        switchedOff.add(new SpecSwitchedOffFeature(v.path, v.id, v.f("feature"), v.f("dependency")));
      }
      List<SpecFeatureStatus> featureStatus = new ArrayList<>();
      for (Item v : items(dlrPath, dlrNode, "featureStatus")) {
        featureStatus.add(new SpecFeatureStatus(v.path, v.id, v.f("feature"), v.f("status")));
      }
      SpecDeliveryRecord deliveryRecord =
          new SpecDeliveryRecord(
              dlrPath,
              doc.hasValuesUnder(dlrPath),
              splitReleaseList(dlrForm.get("stagesDelivered")),
              dlrForm.get("changeReport"),
              delivered,
              switchedOff,
              featureStatus);

      return new SpecRelease(
          set,
          prmName,
          doc,
          set.nameOf(BLUEPRINT_ROOT_SECTION_ID),
          release,
          changeItems,
          join(rootPath, changeSet),
          providers,
          deps,
          depPath,
          depError,
          syncPoints,
          impactPath,
          doc.formField(impactPath, "path"),
          deliveryRecord);
    }

    /**
     * The values of the class-level form of the section {@code node} at
     * {@code path} (its {@code content} form member).
     */
    private Map<String, String> form(String path, SomMetaNode node) {
      SomMetaNode form = node == null ? null : node.childByMember("content");
      String formPath = path + "/" + (form == null ? "content" : form.segment());
      Map<String, String> out = new LinkedHashMap<>();
      for (String name : doc.formFieldNames(formPath)) {
        out.put(name, doc.formField(formPath, name));
      }
      return out;
    }

    /**
     * The items of the list member {@code member} of {@code owner} at
     * {@code ownerPath}: item path, effective id, the values of the item's form.
     */
    private List<Item> items(String ownerPath, SomMetaNode owner, String member) {
      SomMetaNode list = owner == null ? null : owner.childByMember(member);
      List<Item> out = new ArrayList<>();
      if (list == null) {
        return out;
      }
      String listPath = join(ownerPath, list);
      String pattern = list.sectionIdPattern;
      if (pattern == null && list.elementNode != null) {
        pattern = list.elementNode.sectionIdPattern;
      }
      String stem = list.memberName != null ? list.memberName : list.segment();
      List<String> listItems = doc.listItems(listPath);
      for (int i = 0; i < listItems.size(); i++) {
        String item = listItems.get(i);
        out.add(
            new Item(
                item,
                SpecSectionId.effectiveListItemSectionId(
                    doc.itemSectionId(item), pattern, i + 1, stem),
                form(item, list.elementNode)));
      }
      return out;
    }
  }

  private static String join(String path, SomMetaNode node) {
    return node == null ? path : path + "/" + node.segment();
  }

  private static Boolean bool(String v) {
    return "true".equals(v) ? Boolean.TRUE : "false".equals(v) ? Boolean.FALSE : null;
  }

  /**
   * A scalar of the parsed YAML as text: a string as it is, a whole number
   * without a fraction, {@code true} / {@code false} (Dart's {@code
   * _scalarText}).
   */
  private static String scalarText(Object v) {
    if (v instanceof Double || v instanceof Float) {
      double x = ((Number) v).doubleValue();
      if (Double.isNaN(x)) {
        return "NaN";
      }
      if (Double.isInfinite(x)) {
        return x > 0 ? "Infinity" : "-Infinity";
      }
      if (x == Math.rint(x)) {
        return new BigDecimal(x).toBigInteger().toString();
      }
      return SpecDocumentYaml.formatFloat(x);
    }
    return String.valueOf(v);
  }

  private static String str(Object v) {
    return v == null || v instanceof Map || v instanceof List ? null : scalarText(v);
  }

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    if (v instanceof List) {
      for (Object x : (List<?>) v) {
        String s = str(x);
        if (s != null) {
          out.add(s);
        }
      }
    }
    return out;
  }

  private static SpecDependencyChange dependencyChange(String path, Map<?, ?> entry) {
    Object specValue = entry.get("spec");
    Map<?, ?> spec = specValue instanceof Map ? (Map<?, ?>) specValue : Map.of();
    Object neededByValue = spec.get("neededBy");
    Map<?, ?> neededBy = neededByValue instanceof Map ? (Map<?, ?>) neededByValue : Map.of();
    Object generatedValue = spec.get("generated");
    List<SpecGeneratedTodo> generated = new ArrayList<>();
    if (generatedValue instanceof List) {
      for (Object g : (List<?>) generatedValue) {
        if (g instanceof Map) {
          Map<?, ?> m = (Map<?, ?>) g;
          generated.add(
              new SpecGeneratedTodo(
                  str(m.get("todo")), str(m.get("flow")), str(m.get("flowStatus")),
                  str(m.get("status"))));
        }
      }
    }
    Map<String, Object> copy = new LinkedHashMap<>();
    for (Map.Entry<?, ?> e : entry.entrySet()) {
      copy.put(String.valueOf(e.getKey()), e.getValue());
    }
    String id = str(entry.get("id"));
    return new SpecDependencyChange(
        path,
        id == null ? "" : id,
        str(entry.get("title")),
        str(entry.get("status")),
        str(entry.get("due")),
        str(spec.get("provider")),
        str(spec.get("form")),
        str(spec.get("interface")),
        strs(neededBy.get("changeItems")),
        strs(neededBy.get("features")),
        strs(neededBy.get("stages")),
        strs(neededBy.get("deferred")),
        str(neededBy.get("byContract")),
        str(neededBy.get("byImplementation")),
        str(neededBy.get("release")),
        str(spec.get("state")),
        str(spec.get("plannedAvailability")),
        str(spec.get("providerRelease")),
        str(spec.get("providerReleaseStatus")),
        strs(spec.get("changeItems")),
        generated,
        copy);
  }
}
