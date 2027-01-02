package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecReleaseViews#specTrace} answers. */
public final class SpecTrace {
  /** The change item traced, or null. */
  public final String item;

  /** The section traced, or null. */
  public final String section;

  /** The sections reached. */
  public final List<SpecTraceSection> sections;

  /** The items the sections name (from a section: its items). */
  public final List<String> items;

  /** The areas and IR documents (null: routing not given). */
  public final List<SpecTraceRoute> areas;

  /** The extract entries' areas reached (null: extracts not given). */
  public final List<String> extractAreas;

  /** The code citing the sections (null: back-links not given). */
  public final List<String> code;

  /** The tests mapped to the sections (null: test map not given). */
  public final List<String> tests;

  /** The trace strip, by column ({@link SpecReleaseViews#TRACE_STRIP_COLUMNS}). */
  public final Map<String, SpecTraceState> strip;

  /** A trace. */
  public SpecTrace(
      String item,
      String section,
      List<SpecTraceSection> sections,
      List<String> items,
      List<SpecTraceRoute> areas,
      List<String> extractAreas,
      List<String> code,
      List<String> tests,
      Map<String, SpecTraceState> strip) {
    this.item = item;
    this.section = section;
    this.sections = List.copyOf(sections);
    this.items = List.copyOf(items);
    this.areas = areas == null ? null : List.copyOf(areas);
    this.extractAreas = extractAreas == null ? null : List.copyOf(extractAreas);
    this.code = code == null ? null : List.copyOf(code);
    this.tests = tests == null ? null : List.copyOf(tests);
    this.strip = strip;
  }

  /** The canonical JSON form; a column whose input was not given is {@code notAvailable}. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("item", item);
    out.put("section", section);
    List<Object> ss = new ArrayList<>();
    for (SpecTraceSection s : sections) {
      ss.add(s.toJson());
    }
    out.put("sections", ss);
    out.put("items", new ArrayList<Object>(items));
    if (areas == null) {
      out.put("areas", "notAvailable");
    } else {
      List<Object> as = new ArrayList<>();
      for (SpecTraceRoute a : areas) {
        as.add(a.toJson());
      }
      out.put("areas", as);
    }
    out.put("extractAreas", extractAreas == null ? "notAvailable" : new ArrayList<Object>(extractAreas));
    out.put("code", code == null ? "notAvailable" : new ArrayList<Object>(code));
    out.put("tests", tests == null ? "notAvailable" : new ArrayList<Object>(tests));
    Map<String, Object> s = new LinkedHashMap<>();
    for (Map.Entry<String, SpecTraceState> e : strip.entrySet()) {
      s.put(e.getKey(), e.getValue().value);
    }
    out.put("strip", s);
    return out;
  }
}
