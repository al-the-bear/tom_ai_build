package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One part of the generated artefacts (part two of a release report) as the caller rendered it:
 * {@code extracts}, {@code ir}, {@code code}, {@code tests}.
 */
public final class SpecReleaseArtefactPart {
  /** Which part. */
  public final String part;

  /** Whether its folder was given; a part not given is listed as such. */
  public final boolean given;

  /** One line on what it holds, or why it was not given. */
  public final String summary;

  /** A part. */
  public SpecReleaseArtefactPart(String part, boolean given, String summary) {
    this.part = part;
    this.given = given;
    this.summary = summary;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("part", part);
    out.put("given", given);
    out.put("summary", summary);
    return out;
  }
}
