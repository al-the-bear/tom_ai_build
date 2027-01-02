package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** One change of the round: a {@link SpecVersionChange} of a document with its attribution. */
public final class SpecRoundChange {
  /** The document (its set name: its first fragment's file name). */
  public final String document;

  /** The change. */
  public final SpecVersionChange change;

  /** The section-id chain of the change's section ({@code SBP > REQS > FRE-REQU-1}). */
  public final String chain;

  /**
   * The change items it serves: the tokens of the release change marks in the value as it
   * stands, else the heading change ids of the section that records it.
   */
  public final List<String> changeItems;

  /** Whether it was made without a mark (DP-part-prm-2). */
  public final boolean unattributed;

  /** The section-id address of the embedded member, for its entries; null for any other value. */
  public final String embeddedSection;

  /** The dependency update's planning writes among the embedded changes, by index. */
  public final Set<Integer> planning;

  /** A change. */
  public SpecRoundChange(
      String document,
      SpecVersionChange change,
      String chain,
      List<String> changeItems,
      boolean unattributed,
      String embeddedSection,
      Set<Integer> planning) {
    this.document = document;
    this.change = change;
    this.chain = chain;
    this.changeItems = List.copyOf(changeItems);
    this.unattributed = unattributed;
    this.embeddedSection = embeddedSection;
    this.planning = planning == null ? Set.of() : new LinkedHashSet<>(planning);
  }

  /** The entry of the report's embedded section ({@code $defs/change}): every key. */
  public Map<String, Object> toReportEntry() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", change.path);
    out.put("fromPath", change.fromPath);
    out.put("section", change.section);
    out.put("chain", chain);
    out.put("kind", change.kind.value);
    out.put("what", change.what.value);
    out.put("field", change.field);
    out.put("sectionId", change.sectionId);
    out.put("changeItems", new ArrayList<Object>(changeItems));
    out.put("unattributed", unattributed);
    out.put("old", change.oldValue);
    out.put("new", change.newValue);
    List<SpecEmbeddedChange> e = change.embedded;
    if (e != null) {
      List<Object> list = new ArrayList<>();
      for (int i = 0; i < e.size(); i++) {
        SpecEmbeddedChange x = e.get(i);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("kind", x.kind.value);
        m.put("key", x.key);
        m.put(
            "address",
            x.key == null || embeddedSection == null
                ? null
                : SpecEmbeddedContent.entryAddress(embeddedSection, x.key));
        m.put("pointer", x.pointer);
        m.put("old", x.oldValue);
        m.put("new", x.newValue);
        if (planning.contains(i)) {
          m.put("planning", true);
        }
        list.add(m);
      }
      out.put("embedded", list);
    }
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    return toReportEntry();
  }
}
