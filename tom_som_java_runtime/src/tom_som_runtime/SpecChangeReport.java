package tom_som_runtime;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * A change report as {@link #read} reads it (the report format, {@code
 * tom_specs_change_report.md}): its embedded section (checked against {@code change-report/1.1})
 * and its changed sections as they stood and stand.
 */
public final class SpecChangeReport {
  /** What the report is called (its file), for messages and the history's header. */
  public final String name;

  /** The embedded section's value ({@code change-report.schema.json}). */
  public final Map<String, Object> data;

  /** The changed sections, in the report's order. */
  public final List<SpecChangeReportSection> sections;

  /** A report. */
  public SpecChangeReport(
      String name, Map<String, Object> data, List<SpecChangeReportSection> sections) {
    this.name = name;
    this.data = data;
    this.sections = List.copyOf(sections);
  }

  /** {@code round} or {@code base-to-release}. */
  public String kind() {
    return (String) data.get("kind");
  }

  /** The product of the release. */
  public String product() {
    return (String) data.get("product");
  }

  /** The release's version. */
  public String version() {
    return (String) data.get("version");
  }

  /** The round ({@code round-2}); null for a report that is no round report. */
  public String round() {
    return (String) data.get("round");
  }

  /** The review's step folder, or null. */
  public String step() {
    return (String) data.get("step");
  }

  /** The commit the round started at. */
  public String fromCommit() {
    return (String) data.get("fromCommit");
  }

  /** The commit the round ended at. */
  public String toCommit() {
    return (String) data.get("toCommit");
  }

  /** Every change entry ({@code $defs/change}), in the report's order. */
  @SuppressWarnings("unchecked")
  public List<Map<String, Object>> changes() {
    List<Map<String, Object>> out = new ArrayList<>();
    for (Object c : (List<Object>) data.get("changes")) {
      out.add((Map<String, Object>) c);
    }
    return out;
  }

  /** The dependency update's planning writes ({@code $defs/planningWrite}); empty for none. */
  @SuppressWarnings("unchecked")
  public List<Map<String, Object>> planningWrites() {
    List<Map<String, Object>> out = new ArrayList<>();
    Object l = data.get("planningWrites");
    if (l instanceof List) {
      for (Object w : (List<Object>) l) {
        out.add((Map<String, Object>) w);
      }
    }
    return out;
  }

  private static final Pattern CHANGES_HEADING = Pattern.compile("^## <!--\\[CHANGES\\]-->");
  private static final Pattern SECTION_HEADING =
      Pattern.compile("^### <!--\\[CS-([0-9]+)\\]--> (.*)$");
  private static final Pattern PART_HEADING =
      Pattern.compile("^#### <!--\\[(START|NOW)-[0-9]+\\]-->");
  private static final Pattern FENCE = Pattern.compile("^(`{3,})([A-Za-z]*)$");

  /** The reading state of {@link #read}. */
  private static final class Reading {
    final String name;
    final List<SpecChangeReportSection> sections = new ArrayList<>();
    Matcher cs;
    String document;
    String path;
    String start;
    String now;
    String part;

    Reading(String name) {
      this.name = name;
    }

    void finish() {
      if (cs == null) {
        return;
      }
      if (document == null || path == null) {
        throw invalid(name, "CS-" + cs.group(1) + " names no Document or Path");
      }
      String title = cs.group(2);
      String prefix = document + ": ";
      sections.add(
          new SpecChangeReportSection(
              Integer.parseInt(cs.group(1)),
              document,
              path,
              title.startsWith(prefix) ? title.substring(prefix.length()) : title,
              start,
              now));
      cs = null;
      document = null;
      path = null;
      start = null;
      now = null;
      part = null;
    }
  }

  private static SpecSectionHistoryRefusal invalid(String name, String why) {
    return new SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.REPORT_INVALID, name + ": " + why, name);
  }

  /**
   * Reads the change report {@code markdown} ({@code change-report/1.0} or {@code 1.2}), called
   * {@code name}. Its embedded section is checked against {@code change-report.schema.json}, found
   * by {@code schemas} (null: the bundled copies). Throws a {@link SpecSectionHistoryRefusal}
   * ({@code reportInvalid}).
   */
  @SuppressWarnings("unchecked")
  public static SpecChangeReport read(String markdown, String name, SpecSchemaResolver schemas) {
    String[] lines = markdown.split("\n", -1);
    String yaml = null;
    boolean inChanges = false;
    Reading r = new Reading(name);
    for (int k = 0; k < lines.length; k++) {
      String line = lines[k];
      Matcher open = FENCE.matcher(line);
      if (open.find()) {
        int close = -1;
        for (int j = k + 1; j < lines.length; j++) {
          if (lines[j].equals(open.group(1))) {
            close = j;
            break;
          }
        }
        if (close < 0) {
          throw invalid(name, "the fenced block at line " + (k + 1) + " is not closed");
        }
        StringBuilder t = new StringBuilder();
        for (int j = k + 1; j < close; j++) {
          if (j > k + 1) {
            t.append('\n');
          }
          t.append(lines[j]);
        }
        String text = t.toString();
        if (r.cs != null && "START".equals(r.part)) {
          r.start = text;
        } else if (r.cs != null && "NOW".equals(r.part)) {
          r.now = text;
        } else if (inChanges) {
          if (yaml == null) {
            yaml = text;
          }
        }
        r.part = null;
        k = close;
        continue;
      }
      if (CHANGES_HEADING.matcher(line).find()) {
        r.finish();
        inChanges = true;
        continue;
      }
      Matcher h = SECTION_HEADING.matcher(line);
      if (h.find()) {
        r.finish();
        r.cs = h;
        continue;
      }
      Matcher p = PART_HEADING.matcher(line);
      if (p.find()) {
        r.part = p.group(1);
        continue;
      }
      if (line.startsWith("#")) {
        r.finish();
        inChanges = false;
        continue;
      }
      if (r.cs == null) {
        continue;
      }
      if (line.startsWith("Document: ")) {
        r.document = line.substring("Document: ".length());
      } else if (line.startsWith("Path: ")) {
        r.path = line.substring("Path: ".length());
      }
    }
    r.finish();

    if (yaml == null) {
      throw invalid(name, "it has no CHANGES section with a block");
    }
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(yaml);
    if (!parsed.errors.isEmpty() || !(parsed.value instanceof Map)) {
      throw invalid(name, "its CHANGES block does not read as a YAML map");
    }
    Map<String, Object> value = (Map<String, Object>) parsed.value;
    SpecSchemaResolver resolver = schemas != null ? schemas : new SpecSchemaResolver();
    SpecResolvedSchema schema = resolver.resolve(SpecRoundEnd.CHANGE_REPORT_SCHEMA_ID);
    if (schema == null) {
      throw invalid(
          name, "the schema " + SpecRoundEnd.CHANGE_REPORT_SCHEMA_ID + " is not found");
    }
    SpecJsonSchemaResult result =
        new SpecJsonSchemaChecker(resolver)
            .check(value, schema, SpecRoundEnd.CHANGE_REPORT_SCHEMA_ID);
    if (!result.errors.isEmpty()) {
      SpecJsonSchemaError e = result.errors.get(0);
      throw invalid(
          name,
          "its CHANGES block fails change-report/1.1 at "
              + (e.path.isEmpty() ? "/" : e.path)
              + ": "
              + e.message);
    }
    return new SpecChangeReport(name, value, r.sections);
  }
}
