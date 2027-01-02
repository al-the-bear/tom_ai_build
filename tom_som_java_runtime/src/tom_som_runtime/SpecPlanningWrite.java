package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One planning write of the dependency update ({@code tom_specs_release_cycles.md}
 * §RCY-DEP-UPD): one planning place of a dependency change entry, listed apart from the
 * specification's changes and never unattributed.
 */
public final class SpecPlanningWrite {
  /** The document. */
  public final String document;

  /** The path of the embedded member. */
  public final String path;

  /** The member's section id ({@code DEPCH}), or null. */
  public final String section;

  /** The embedded change: its entry key, pointer, kind and values. */
  public final SpecEmbeddedChange change;

  /** A write. */
  public SpecPlanningWrite(
      String document, String path, String section, SpecEmbeddedChange change) {
    this.document = document;
    this.path = path;
    this.section = section;
    this.change = change;
  }

  /** The entry's address ({@code DEPCH#DEP-2}), or null without a section. */
  public String address() {
    return section == null || change.key == null
        ? null
        : SpecEmbeddedContent.entryAddress(section, change.key);
  }

  /** The entry of the report's {@code planningWrites} ({@code $defs/planningWrite}). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("section", section);
    out.put("key", change.key);
    out.put("address", address());
    out.put("pointer", change.pointer);
    out.put("kind", change.kind.value);
    out.put("old", change.oldValue);
    out.put("new", change.newValue);
    return out;
  }
}
