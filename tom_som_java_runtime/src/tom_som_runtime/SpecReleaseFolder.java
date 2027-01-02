package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.regex.Pattern;

/**
 * What a new release folder holds, as {@link #createReleaseFolder} answers it
 * ({@code tom_specs_release_cycles.md} §RCY-FLD-CRE, §RCY-FLD-INI), with the version helpers
 * {@link #compareReleaseVersions} and {@link #releaseVersionBump}.
 *
 * <p>{@link #createReleaseFolder} is pure: it takes the base folder's documents and its {@code
 * PRM} as data and answers what the new folder holds — every base document with its heading
 * change ids stripped, and a new {@code PRM} with its release part filled in and the base's open
 * state carried over. Reading and writing the files is the caller's ({@code tomspecs
 * :spec-release-create}).
 */
public final class SpecReleaseFolder {
  /**
   * The dependency change statuses of a finished change: it is not carried over.
   */
  public static final List<String> FINISHED_DEPENDENCY_CHANGE_STATUSES =
      List.of("completed", "cancelled");

  /** The synchronization point states of a point not yet reached: it is carried over. */
  public static final List<String> OPEN_SYNC_POINT_STATES = List.of("open", "differences");

  /** The author a new {@code PRM}'s first revision entry names when the caller names none. */
  public static final String RELEASE_FOLDER_AUTHOR = "tomspecs :spec-release-create";

  /** The status a new release folder's {@code PRM} is written with. */
  public static final String NEW_RELEASE_STATUS = "planned";

  /** The file name of the new release document. */
  public final String prmName;
  /** The new release document. */
  public final SpecDocument prm;
  /** The documents, by the base's file names in the base's order, heading change ids stripped. */
  public final Map<String, SpecDocument> documents;
  /** Per document, the paths whose heading change ids were stripped, sorted. */
  public final Map<String, List<String>> stripped;
  /** The release part written: product, version, kind, line, status and base. */
  public final Map<String, String> release;
  /** The base's dependency changes carried over, by id, in entry order. */
  public final List<String> carriedDependencyChanges;
  /** The base's dependency changes left behind, by id, in entry order. */
  public final List<String> leftDependencyChanges;
  /** The base's synchronization points carried over, by id, in list order. */
  public final List<String> carriedSyncPoints;
  /** The base's synchronization points left behind, by id, in list order. */
  public final List<String> leftSyncPoints;
  /** The base's providers carried over, by id, in list order. */
  public final List<String> carriedProviders;

  /** A view of the given values. */
  public SpecReleaseFolder(
      String prmName,
      SpecDocument prm,
      Map<String, SpecDocument> documents,
      Map<String, List<String>> stripped,
      Map<String, String> release,
      List<String> carriedDependencyChanges,
      List<String> leftDependencyChanges,
      List<String> carriedSyncPoints,
      List<String> leftSyncPoints,
      List<String> carriedProviders) {
    this.prmName = prmName;
    this.prm = prm;
    this.documents = Collections.unmodifiableMap(documents);
    this.stripped = Collections.unmodifiableMap(stripped);
    this.release = Collections.unmodifiableMap(release);
    this.carriedDependencyChanges = List.copyOf(carriedDependencyChanges);
    this.leftDependencyChanges = List.copyOf(leftDependencyChanges);
    this.carriedSyncPoints = List.copyOf(carriedSyncPoints);
    this.leftSyncPoints = List.copyOf(leftSyncPoints);
    this.carriedProviders = List.copyOf(carriedProviders);
  }

  /** The canonical JSON form (without the documents). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("prm", prmName);
    out.put("release", new LinkedHashMap<>(release));
    out.put("documents", new ArrayList<>(documents.keySet()));
    Map<String, Object> s = new LinkedHashMap<>();
    for (Map.Entry<String, List<String>> e : stripped.entrySet()) {
      s.put(e.getKey(), new ArrayList<>(e.getValue()));
    }
    out.put("stripped", s);
    Map<String, Object> carried = new LinkedHashMap<>();
    carried.put("dependencyChanges", new ArrayList<>(carriedDependencyChanges));
    carried.put("synchronizationPoints", new ArrayList<>(carriedSyncPoints));
    carried.put("providers", new ArrayList<>(carriedProviders));
    out.put("carried", carried);
    Map<String, Object> left = new LinkedHashMap<>();
    left.put("dependencyChanges", new ArrayList<>(leftDependencyChanges));
    left.put("synchronizationPoints", new ArrayList<>(leftSyncPoints));
    out.put("left", left);
    return out;
  }

  // --- creating ------------------------------------------------------------------

  /**
   * The release folder of a release of {@code product} at {@code version} of {@code kind}
   * created from {@code base} (null for the initial development): every base document with its
   * heading change ids stripped; a new {@code PRM} ({@code prmName}, default {@code
   * <product>.prm.tomspecs.yaml}) with its release part (product, version, kind, {@code line}
   * (default {@code <major>.x}), status {@code planned}, base), the base's providers, its
   * dependency changes not finished and its synchronization points not reached; with a {@code
   * date}, the first revision entry ({@code author} default {@link #RELEASE_FOLDER_AUTHOR}).
   * {@code releases} are the product's other releases (the version refused when one has it, a
   * release that is not an emergency when one is in work on its line). {@code line}, {@code
   * base}, {@code releases}, {@code prmName}, {@code schemas}, {@code date} and {@code author}
   * may be null.
   *
   * @throws SpecReleaseFolderRefusal the first check of {@link SpecReleaseFolderRefusalCode}'s
   *     order that fails
   */
  public static SpecReleaseFolder createReleaseFolder(
      SpecModel model,
      String product,
      String version,
      String kind,
      String line,
      SpecReleaseFolderBase base,
      List<SpecRelease> releases,
      String prmName,
      SpecSchemaResolver schemas,
      String date,
      String author) {
    if (releases == null) {
      releases = List.of();
    }
    if (!SpecReleaseChecks.RELEASE_KINDS.contains(kind)) {
      throw refuse(
          SpecReleaseFolderRefusalCode.KIND_INVALID,
          "the kind " + kind + " is none of " + String.join(", ", SpecReleaseChecks.RELEASE_KINDS),
          kind,
          null);
    }
    if (product.isEmpty()) {
      throw refuse(
          SpecReleaseFolderRefusalCode.PRODUCT_MISSING, "the release names no product", null, null);
    }
    if (!SpecChangeItems.RELEASE_VERSION_PATTERN.matcher(version).matches()) {
      throw refuse(
          SpecReleaseFolderRefusalCode.VERSION_INVALID,
          "the version " + version + " is not semantic (major.minor.patch)",
          version,
          null);
    }
    if (kind.equals("initial") && base != null) {
      throw refuse(
          SpecReleaseFolderRefusalCode.INITIAL_WITH_BASE,
          "the initial development is created without a base",
          base.prmName,
          null);
    }
    if (!kind.equals("initial") && base == null) {
      throw refuse(
          SpecReleaseFolderRefusalCode.BASE_MISSING,
          article(kind) + " " + kind + " release is created from its base release",
          null,
          null);
    }

    SpecRelease baseRelease = null;
    if (base != null) {
      try {
        baseRelease = SpecRelease.read(new SpecDocumentSet(model, List.of(entry(base.prmName, base.prm))));
      } catch (SpecDocumentSetError e) {
        baseRelease = null;
      }
      if (baseRelease == null) {
        throw refuse(
            SpecReleaseFolderRefusalCode.BASE_PRM_INVALID,
            base.prmName + " is no release document (PRM)",
            base.prmName,
            null);
      }
      SpecReleasePart rel = baseRelease.release;
      if (!product.equals(rel.product)) {
        throw refuse(
            SpecReleaseFolderRefusalCode.PRODUCT_MISMATCH,
            "the base "
                + baseRelease.label()
                + " is a release of "
                + (rel.product == null ? "no product" : rel.product)
                + ", not of "
                + product,
            base.prmName,
            null);
      }
      if (!"released".equals(rel.status)) {
        throw refuse(
            SpecReleaseFolderRefusalCode.BASE_NOT_RELEASED,
            "the base "
                + baseRelease.label()
                + " is "
                + (rel.status == null ? "without a status" : rel.status)
                + ", not released"
                + ("withdrawn".equals(rel.status) ? "; a withdrawn release is never a base" : ""),
            base.prmName,
            null);
      }
      String baseVersion = rel.version == null ? "" : rel.version;
      if (!SpecChangeItems.RELEASE_VERSION_PATTERN.matcher(baseVersion).matches()) {
        throw refuse(
            SpecReleaseFolderRefusalCode.BASE_VERSION_INVALID,
            "the base's version "
                + (baseVersion.isEmpty() ? "(none)" : baseVersion)
                + " is not semantic",
            base.prmName,
            null);
      }
      if (compareReleaseVersions(version, baseVersion) <= 0) {
        throw refuse(
            SpecReleaseFolderRefusalCode.VERSION_NOT_ABOVE,
            "the version " + version + " is not above the base " + baseVersion,
            baseVersion,
            null);
      }
      String bump = releaseVersionBump(baseVersion, version);
      String wanted = kind.equals("major") ? "major" : kind.equals("minor") ? "minor" : "patch";
      if (!wanted.equals(bump)) {
        throw refuse(
            SpecReleaseFolderRefusalCode.VERSION_BUMP,
            "from "
                + baseVersion
                + ", "
                + version
                + " is "
                + (bump == null ? "no major, minor or patch step" : "a " + bump + " step")
                + "; "
                + article(kind)
                + " "
                + kind
                + " release is a "
                + wanted
                + " step"
                + (kind.equals("emergency") ? " of the production release" : ""),
            baseVersion,
            null);
      }
    }

    String name = prmName != null ? prmName : product + ".prm.tomspecs.yaml";
    Map<String, String> release = new LinkedHashMap<>();
    release.put("product", product);
    release.put("version", version);
    release.put("kind", kind);
    release.put("line", line != null ? line : lineOf(version));
    release.put("status", NEW_RELEASE_STATUS);
    release.put("base", baseRelease == null ? null : baseRelease.release.version);
    PrmBuilder builder = new PrmBuilder(model, schemas);
    builder.release(release);

    // The line checks: the new release taken as in work, after the others.
    List<SpecRelease> mine = new ArrayList<>();
    for (SpecRelease r : releases) {
      if (product.equals(r.release.product)) {
        mine.add(r);
      }
    }
    if (!mine.isEmpty()) {
      String probeName = "\u0000new";
      SpecDocument probe = new SpecDocument();
      probe.loadJson(builder.doc.toJson());
      probe.setFormField(builder.releaseForm(), "status", "inWork");
      SpecRelease probeRelease =
          SpecRelease.read(new SpecDocumentSet(model, List.of(entry(probeName, probe))));
      List<SpecRelease> all = new ArrayList<>(mine);
      all.add(probeRelease);
      List<SpecReleaseFinding> findings = new ArrayList<>();
      for (SpecReleaseFinding f : SpecReleaseChecks.releaseLineFindings(all)) {
        if (probeName.equals(f.document)) {
          findings.add(f);
        }
      }
      for (SpecReleaseFinding f : findings) {
        if (f.code == SpecReleaseFindingCode.PRM_VERSION) {
          throw refuse(
              SpecReleaseFolderRefusalCode.VERSION_USED,
              "the version "
                  + version
                  + " of "
                  + product
                  + " is the version of "
                  + f.concerns
                  + " already",
              f.concerns,
              null);
        }
      }
      for (SpecReleaseFinding f : findings) {
        if (f.code == SpecReleaseFindingCode.PRM_LINE_IN_WORK) {
          throw refuse(
              SpecReleaseFolderRefusalCode.LINE_IN_WORK,
              "line "
                  + release.get("line")
                  + " of "
                  + product
                  + " has "
                  + f.concerns
                  + " in work already; one release that is not an emergency is in work per line",
              f.concerns,
              null);
        }
      }
    }

    Map<String, SpecDocument> documents = new LinkedHashMap<>();
    Map<String, List<String>> stripped = new LinkedHashMap<>();
    if (base != null) {
      if (!base.documents.isEmpty()) {
        try {
          SpecDocumentSet.fromFragments(model, entries(base.documents));
        } catch (SpecDocumentSetError e) {
          throw refuse(
              SpecReleaseFolderRefusalCode.BASE_DOCUMENTS,
              "the base's documents do not form a document set: " + e.getMessage(),
              null,
              e.toJson());
        }
      }
      for (Map.Entry<String, SpecDocument> e : base.documents.entrySet()) {
        SpecDocument d = e.getValue();
        SpecDocument copy = new SpecDocument();
        copy.loadJson(d.toJson());
        copy.setEmbeddedBinding(d.embeddedBinding());
        List<String> paths = new ArrayList<>(copy.changesPaths());
        Collections.sort(paths);
        for (String p : paths) {
          copy.setChanges(p, List.of());
        }
        if (!paths.isEmpty()) {
          stripped.put(e.getKey(), paths);
        }
        documents.put(e.getKey(), copy);
      }
    }

    List<String> carriedDeps = new ArrayList<>();
    List<String> leftDeps = new ArrayList<>();
    List<String> carriedSync = new ArrayList<>();
    List<String> leftSync = new ArrayList<>();
    List<String> providers = new ArrayList<>();
    if (baseRelease != null) {
      if (baseRelease.dependencyChangesError != null) {
        throw refuse(
            SpecReleaseFolderRefusalCode.BASE_DEPENDENCY_CHANGES,
            "the base's dependency changes do not read ("
                + baseRelease.dependencyChangesError
                + ")",
            baseRelease.dependencyChangesPath,
            null);
      }
      for (SpecProvider p : baseRelease.providers) {
        builder.copyItem(base.prm, p.path, "providers", p.id);
        providers.add(p.id);
      }
      for (SpecSyncPoint s : baseRelease.syncPoints) {
        if (s.state != null && OPEN_SYNC_POINT_STATES.contains(s.state)) {
          builder.copyItem(base.prm, s.path, "synchronizationPoints", s.id);
          carriedSync.add(s.id);
        } else {
          leftSync.add(s.id);
        }
      }
      List<Object> depEntries = new ArrayList<>();
      for (SpecDependencyChange d : baseRelease.dependencyChanges) {
        if (d.status != null && FINISHED_DEPENDENCY_CHANGE_STATUSES.contains(d.status)) {
          leftDeps.add(d.id);
        } else {
          depEntries.add(ownedBy(d, version));
          carriedDeps.add(d.id);
        }
      }
      if (!depEntries.isEmpty()) {
        builder.dependencyChanges(depEntries);
      }
    }

    if (date != null && !date.isEmpty()) {
      String from = release.get("base");
      builder.revision(
          version,
          date,
          author == null || author.isEmpty() ? RELEASE_FOLDER_AUTHOR : author,
          "The release document of "
              + product
              + "@"
              + version
              + " ("
              + kind
              + ") created"
              + (from == null ? "" : " from its base " + from)
              + ".");
    }

    return new SpecReleaseFolder(
        name,
        builder.doc,
        documents,
        stripped,
        release,
        carriedDeps,
        leftDeps,
        carriedSync,
        leftSync,
        providers);
  }

  private static SpecReleaseFolderRefusal refuse(
      SpecReleaseFolderRefusalCode code, String message, String concerns, Map<String, Object> set) {
    return new SpecReleaseFolderRefusal(code, message, concerns, set);
  }

  static Map.Entry<String, SpecDocument> entry(String name, SpecDocument doc) {
    return new AbstractMap.SimpleImmutableEntry<>(name, doc);
  }

  static List<Map.Entry<String, SpecDocument>> entries(Map<String, SpecDocument> docs) {
    List<Map.Entry<String, SpecDocument>> out = new ArrayList<>();
    for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
      out.add(entry(e.getKey(), e.getValue()));
    }
    return out;
  }

  /**
   * {@code d}'s entry as the release {@code version} carries it over: an entry this release
   * needs ({@code spec.neededBy.release} naming {@code version}) becomes its own, the key
   * dropped; any other unchanged.
   */
  @SuppressWarnings("unchecked")
  private static Map<String, Object> ownedBy(SpecDependencyChange d, String version) {
    if (!version.equals(d.neededByVersion())) {
      return d.entry;
    }
    Object spec = d.entry.get("spec");
    Object neededBy = spec instanceof Map ? ((Map<String, Object>) spec).get("neededBy") : null;
    if (!(spec instanceof Map) || !(neededBy instanceof Map)) {
      return d.entry;
    }
    Map<String, Object> kept = new LinkedHashMap<>();
    for (Map.Entry<String, Object> e : ((Map<String, Object>) neededBy).entrySet()) {
      if (!e.getKey().equals("release")) {
        kept.put(e.getKey(), e.getValue());
      }
    }
    Map<String, Object> newSpec = new LinkedHashMap<>();
    for (Map.Entry<String, Object> e : ((Map<String, Object>) spec).entrySet()) {
      newSpec.put(e.getKey(), e.getKey().equals("neededBy") ? kept : e.getValue());
    }
    Map<String, Object> out = new LinkedHashMap<>();
    for (Map.Entry<String, Object> e : d.entry.entrySet()) {
      out.put(e.getKey(), e.getKey().equals("spec") ? newSpec : e.getValue());
    }
    return out;
  }

  // --- versions ------------------------------------------------------------------

  private static final Pattern NUMERIC = Pattern.compile("^[0-9]+$");

  /**
   * Compares two semantic versions by precedence (Semantic Versioning, item 11): the major,
   * minor and patch numerically, then a version with a pre-release below the same version
   * without; pre-release identifiers numerically when both are numbers, else by code units, a
   * number below a word, fewer identifiers below more. The build part is ignored. Negative when
   * {@code a} is below {@code b}, 0 when equal, positive when above.
   */
  public static int compareReleaseVersions(String a, String b) {
    String[] ca = core(a);
    String[] cb = core(b);
    String pa = pre(a);
    String pb = pre(b);
    for (int i = 0; i < 3; i++) {
      int c = compareNumbers(i < ca.length ? ca[i] : "", i < cb.length ? cb[i] : "");
      if (c != 0) {
        return c;
      }
    }
    if (pa == null && pb == null) {
      return 0;
    }
    if (pa == null) {
      return 1;
    }
    if (pb == null) {
      return -1;
    }
    String[] xa = pa.split("\\.", -1);
    String[] xb = pb.split("\\.", -1);
    for (int i = 0; i < xa.length && i < xb.length; i++) {
      boolean na = NUMERIC.matcher(xa[i]).matches();
      boolean nb = NUMERIC.matcher(xb[i]).matches();
      int c;
      if (na && nb) {
        c = compareNumbers(xa[i], xb[i]);
      } else if (na) {
        c = -1;
      } else if (nb) {
        c = 1;
      } else {
        c = xa[i].compareTo(xb[i]);
      }
      if (c != 0) {
        return c < 0 ? -1 : 1;
      }
    }
    return Integer.compare(xa.length, xb.length);
  }

  /**
   * Which part of {@code base}'s {@code major.minor.patch} rises to {@code version}: {@code
   * major} (minor and patch 0), {@code minor} (same major, patch 0), {@code patch} (same major and
   * minor), or null when none does in that form.
   */
  public static String releaseVersionBump(String base, String version) {
    String[] b = core(base);
    String[] v = core(version);
    int major = compareNumbers(at(v, 0), at(b, 0));
    int minor = compareNumbers(at(v, 1), at(b, 1));
    int patch = compareNumbers(at(v, 2), at(b, 2));
    if (major > 0) {
      return "0".equals(at(v, 1)) && "0".equals(at(v, 2)) ? "major" : null;
    }
    if (major < 0) {
      return null;
    }
    if (minor > 0) {
      return "0".equals(at(v, 2)) ? "minor" : null;
    }
    if (minor < 0) {
      return null;
    }
    return patch > 0 ? "patch" : null;
  }

  private static String at(String[] parts, int i) {
    return i < parts.length ? parts[i] : "";
  }

  private static String stripBuild(String version) {
    int plus = version.indexOf('+');
    return plus >= 0 ? version.substring(0, plus) : version;
  }

  private static String[] core(String version) {
    String v = stripBuild(version);
    int dash = v.indexOf('-');
    return (dash >= 0 ? v.substring(0, dash) : v).split("\\.", -1);
  }

  private static String pre(String version) {
    String v = stripBuild(version);
    int dash = v.indexOf('-');
    return dash >= 0 ? v.substring(dash + 1) : null;
  }

  private static int compareNumbers(String a, String b) {
    if (a.length() != b.length()) {
      return a.length() < b.length() ? -1 : 1;
    }
    int c = a.compareTo(b);
    return c < 0 ? -1 : c > 0 ? 1 : 0;
  }

  /** The article before {@code word}: {@code an} before a vowel, else {@code a}. */
  private static String article(String word) {
    return "aeiou".indexOf(word.isEmpty() ? 'x' : word.charAt(0)) >= 0 ? "an" : "a";
  }

  private static String lineOf(String version) {
    int dot = version.indexOf('.');
    return version.substring(0, dot) + ".x";
  }

  /** Writes a new {@code PRM} along the model's member names. */
  private static final class PrmBuilder {
    final SpecModel model;
    final SpecSchemaResolver schemas;
    final SomMetaTree tree;
    final SpecDocument doc = new SpecDocument();

    PrmBuilder(SpecModel model, SpecSchemaResolver schemas) {
      this.model = model;
      this.schemas = schemas;
      SpecRoot root = null;
      for (SpecRoot r : model.roots) {
        if (SpecRelease.PRM_ROOT_SECTION_ID.equals(r.sectionId)) {
          root = r;
          break;
        }
      }
      if (root == null) {
        throw new IllegalStateException("the model has no release document root (PRM)");
      }
      tree = SomMetaBridge.buildSomMetaTree(model, root.type);
      doc.setEmbeddedBinding(new SpecEmbeddedBinding(model));
    }

    private String root() {
      return tree.root.segment();
    }

    private String member(String member) {
      SomMetaNode node = tree.root.childByMember(member);
      return node == null ? root() + "/" + member : root() + "/" + node.segment();
    }

    String releaseForm() {
      SomMetaNode rel = tree.root.childByMember("release");
      SomMetaNode form = rel == null ? null : rel.childByMember("content");
      return member("release") + "/" + (form == null ? "content" : form.segment());
    }

    void release(Map<String, String> fields) {
      for (Map.Entry<String, String> e : fields.entrySet()) {
        if (e.getValue() != null && !e.getValue().isEmpty()) {
          doc.setFormField(releaseForm(), e.getKey(), e.getValue());
        }
      }
    }

    /**
     * Appends a copy of the list item {@code itemPath} of {@code from} to the list member {@code
     * member} of the root, with the section id {@code id}: every value under the item but its
     * heading change ids.
     */
    @SuppressWarnings("unchecked")
    void copyItem(SpecDocument from, String itemPath, String member, String id) {
      String newPath = doc.addListItem(member(member), id);
      Map<String, Object> src = from.toJson();
      Map<String, Object> dst = doc.toJson();
      for (String store : List.of("content", "forms", "headlines", "codeSpecs", "units")) {
        Object values = src.get(store);
        if (!(values instanceof Map)) {
          continue;
        }
        for (Map.Entry<String, Object> e : ((Map<String, Object>) values).entrySet()) {
          if (!under(e.getKey(), itemPath)) {
            continue;
          }
          ((Map<String, Object>) dst.computeIfAbsent(store, k -> new TreeMap<String, Object>()))
              .put(newPath + e.getKey().substring(itemPath.length()), e.getValue());
        }
      }
      Object lists = src.get("lists");
      if (lists instanceof Map) {
        for (Map.Entry<String, Object> e : ((Map<String, Object>) lists).entrySet()) {
          if (!under(e.getKey(), itemPath) || !(e.getValue() instanceof Map)) {
            continue;
          }
          Map<String, Object> v = (Map<String, Object>) e.getValue();
          Map<String, Object> entry = new LinkedHashMap<>();
          entry.put("seq", v.get("seq"));
          List<Object> items = new ArrayList<>();
          for (Object i : (List<Object>) v.get("items")) {
            items.add(newPath + String.valueOf(i).substring(itemPath.length()));
          }
          entry.put("items", items);
          Object ids = v.get("ids");
          if (ids instanceof Map) {
            Map<String, Object> out = new TreeMap<>();
            for (Map.Entry<String, Object> x : ((Map<String, Object>) ids).entrySet()) {
              out.put(newPath + x.getKey().substring(itemPath.length()), x.getValue());
            }
            entry.put("ids", out);
          }
          ((Map<String, Object>) dst.computeIfAbsent("lists", k -> new TreeMap<String, Object>()))
              .put(newPath + e.getKey().substring(itemPath.length()), entry);
        }
      }
      doc.loadJson(dst);
    }

    private static boolean under(String k, String itemPath) {
      return k.equals(itemPath) || k.startsWith(itemPath + "/") || k.startsWith(itemPath + "-");
    }

    void revision(String version, String date, String author, String summary) {
      if (tree.root.childByMember("revisionHistory") == null) {
        return;
      }
      String item = doc.addListItem(member("revisionHistory"), "RVENT-REVS-1");
      doc.setHeadline(item, version);
      String form = item + "/content";
      doc.setFormField(form, "version", version);
      doc.setFormField(form, "date", date);
      doc.setFormField(form, "author", author);
      doc.setFormField(form, "summary", summary);
    }

    void dependencyChanges(List<Object> entries) {
      SomMetaNode node = tree.root.childByMember("dependencyChanges");
      SomMetaNode content = node == null ? null : node.childByMember("content");
      SpecEmbedded.setEmbedded(
          doc,
          member("dependencyChanges") + "/" + (content == null ? "content" : content.segment()),
          entries,
          model,
          schemas);
    }
  }
}
