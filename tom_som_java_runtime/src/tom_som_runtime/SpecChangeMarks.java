package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The write path of a release in work (SOM §11.9.3, <i>Release change marks</i>; SOM §11.2, the
 * heading change ids {@code changes}): whether a write is marked at all ({@link
 * #specChangeMode}), the release a {@code PRM} records ({@link #specReleaseOfPrm}) and the section
 * a changed value belongs to ({@link #specChangeSectionOf}). The writes themselves go through
 * {@link SpecChangeWriter}. A port of {@code tom_som_typescript_runtime/src/release/spec_change_marks.ts}.
 */
public final class SpecChangeMarks {
  private SpecChangeMarks() {}

  /** {@link #specChangeMode(SpecRelease, boolean)} without {@code allowReleased}. */
  public static SpecChangeMode specChangeMode(SpecRelease release) {
    return specChangeMode(release, false);
  }

  /**
   * Whether the writes in {@code release} are marked (SOM §11.9.3, <i>Where release change marks
   * are written</i>):
   *
   * <ul>
   *   <li>no release ({@code release} null) → {@code plain};
   *   <li>status {@code released} or {@code withdrawn} → refused ({@code releasedFolder}) unless
   *       {@code allowReleased}, then {@code plain};
   *   <li>status {@code inWork}, kind not {@code initial}, and a change set with an item → {@code
   *       marked};
   *   <li>anything else → {@code plain}.
   * </ul>
   *
   * @throws SpecChangeRefusal {@code releasedFolder}
   */
  public static SpecChangeMode specChangeMode(SpecRelease release, boolean allowReleased) {
    if (release == null) {
      return SpecChangeMode.PLAIN;
    }
    String status = release.release.status;
    if ("released".equals(status) || "withdrawn".equals(status)) {
      if (allowReleased) {
        return SpecChangeMode.PLAIN;
      }
      throw new SpecChangeRefusal(
          SpecChangeRefusalCode.RELEASED_FOLDER,
          "the release "
              + release.label()
              + " is "
              + status
              + ": its documents are not written (pass allowReleased to write them anyway)");
    }
    if ("inWork".equals(status)
        && !"initial".equals(release.release.kind)
        && !release.changeItems.isEmpty()) {
      return SpecChangeMode.MARKED;
    }
    return SpecChangeMode.PLAIN;
  }

  /**
   * The release the release document {@code prm} of {@code model} records, read on its own
   * ({@link SpecRelease#read} of a set holding only it); null when {@code prm} is no {@code PRM}.
   */
  public static SpecRelease specReleaseOfPrm(SpecModel model, SpecDocument prm) {
    List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
    docs.add(new AbstractMap.SimpleEntry<>("prm.tomspecs.yaml", prm));
    return SpecRelease.read(new SpecDocumentSet(model, docs));
  }

  /**
   * The section the value at {@code valuePath} belongs to (SOM §11.2: the heading whose change ids
   * its changes add to): a body ({@code …/content}) belongs to its parent; any other value is a
   * section of its own.
   */
  public static String specChangeSectionOf(String valuePath) {
    int slash = valuePath.lastIndexOf('/');
    if (slash > 0 && valuePath.substring(slash + 1).equals("content")) {
      return valuePath.substring(0, slash);
    }
    return valuePath;
  }

  /** The release's view of every document of a set, and a set of copies to run an operation on. */
  static final class ReleaseViews {
    /** Each document's release view ({@link SpecChangeWriter#releaseView}), by name. */
    final Map<String, SpecDocument> befores;

    /** A set of copies of the views. */
    final SpecDocumentSet views;

    ReleaseViews(Map<String, SpecDocument> befores, SpecDocumentSet views) {
      this.befores = befores;
      this.views = views;
    }
  }

  /**
   * The release's view of every document of {@code set} ({@link SpecChangeWriter#releaseView}),
   * as it is before an operation runs, and a set of copies of them the operation runs on.
   */
  static ReleaseViews specReleaseViews(SpecDocumentSet set) {
    Map<String, SpecDocument> befores = new LinkedHashMap<>();
    for (String n : set.names()) {
      befores.put(n, SpecChangeWriter.releaseView(set.get(n), set.model, null));
    }
    List<Map.Entry<String, SpecDocument>> copies = new ArrayList<>();
    for (Map.Entry<String, SpecDocument> e : befores.entrySet()) {
      copies.add(new AbstractMap.SimpleEntry<>(e.getKey(), SpecChangeWriter.copy(e.getValue())));
    }
    return new ReleaseViews(befores, new SpecDocumentSet(set.model, copies));
  }
}
