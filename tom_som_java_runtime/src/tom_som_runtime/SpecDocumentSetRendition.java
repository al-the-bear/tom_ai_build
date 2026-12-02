package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Renditions of a document set (SOM §11.11): every document rendered with the
 * file names of the others and, where a link would point into another
 * document, only when that document holds the target.
 */
public final class SpecDocumentSetRendition {
  private SpecDocumentSetRendition() {}

  private static final Pattern ANCHOR = Pattern.compile("<a id=\"([^\"]+)\"></a>");

  /** Every {@code <a id="…"></a>} anchor of a rendition. */
  public static Set<String> specRenditionAnchors(String markdown) {
    Set<String> out = new LinkedHashSet<>();
    Matcher m = ANCHOR.matcher(markdown);
    while (m.find()) {
      out.add(m.group(1));
    }
    return out;
  }

  /**
   * {@link #renderSpecDocumentSet(SpecModel, List, Set, boolean, boolean,
   * boolean)} of every member, with markers and generated parts and without
   * heading divs.
   */
  public static Map<String, String> renderSpecDocumentSet(
      SpecModel model, List<SpecSetRenditionMember> members) {
    return renderSpecDocumentSet(model, members, null, true, true, false);
  }

  /**
   * The renditions of {@code members}, keyed by their file names, in member
   * order.
   *
   * <p>Each document is rendered with the others' file names ({@link
   * SpecDocumentMarkdown#documentFiles}) and with every document's anchors
   * ({@link SpecDocumentMarkdown#linkTargets}), so a link into another
   * document is written only when the set holds that document and its
   * rendition has the anchor: a document alone links to nothing outside
   * itself. Two passes: the first collects the anchors each rendition writes,
   * the second writes the links against them. {@code render} (file names;
   * {@code null}: all) limits the second pass, and the answer, to those
   * documents; the others are rendered once, for their anchors. The other
   * arguments are the renderer's.
   */
  public static Map<String, String> renderSpecDocumentSet(
      SpecModel model,
      List<SpecSetRenditionMember> members,
      Set<String> render,
      boolean linkedMarkers,
      boolean generatedParts,
      boolean headingDivs) {
    Map<String, String> files = new LinkedHashMap<>();
    for (SpecSetRenditionMember m : members) {
      files.put(key(m.root), m.file);
    }
    Map<String, Set<String>> targets = new LinkedHashMap<>();
    for (SpecSetRenditionMember m : members) {
      String first =
          new SpecDocumentMarkdown(
                  model, m.document, null, files, headingDivs, null, linkedMarkers,
                  generatedParts)
              .exportRoot(m.root);
      targets.put(key(m.root), specRenditionAnchors(first));
    }
    Map<String, String> out = new LinkedHashMap<>();
    for (SpecSetRenditionMember m : members) {
      if (render != null && !render.contains(m.file)) {
        continue;
      }
      out.put(
          m.file,
          new SpecDocumentMarkdown(
                  model, m.document, null, files, headingDivs, null, linkedMarkers,
                  generatedParts, targets)
              .exportRoot(m.root));
    }
    return out;
  }

  private static String key(SpecRoot r) {
    return r.sectionId != null ? r.sectionId : r.type;
  }
}
