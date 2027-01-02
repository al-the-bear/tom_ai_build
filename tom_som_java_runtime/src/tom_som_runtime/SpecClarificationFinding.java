package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One finding of {@link SpecMajorBaseline#checkClarifications}. */
public final class SpecClarificationFinding {
  /** What. */
  public final SpecClarificationFindingCode code;

  /** The document. */
  public final String document;

  /** The clarification's section id. */
  public final String sectionId;

  /** The test, for {@code clarificationTestUnmapped}; null otherwise. */
  public final String test;

  /** In words. */
  public final String message;

  /** A finding; {@code test} may be null. */
  public SpecClarificationFinding(
      SpecClarificationFindingCode code,
      String document,
      String sectionId,
      String message,
      String test) {
    this.code = code;
    this.document = document;
    this.sectionId = sectionId;
    this.message = message;
    this.test = test;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("document", document);
    out.put("sectionId", sectionId);
    out.put("test", test);
    out.put("message", message);
    return out;
  }
}
