package tom_som_runtime;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * The document side of the defect tools ({@code tom_specs_release_cycles.md} §RCY-DEF-CLA,
 * §RCY-DEF-RED) — a port of {@code spec_defect_tools.dart}: every criterion and example of a
 * document set, with its section id, the item it belongs to and its {@code origin} — a criterion
 * or example with an origin is a <b>clarification</b>.
 *
 * <p>The places counted are the examples-and-criteria facet ({@code FACRIT}, {@code FAEXM}) and
 * the places that count as it: a requirement's acceptance criteria ({@code ACE}) and test cases
 * ({@code RQTSC}), a business rule's examples ({@code RULEXM}), an interface's test scenarios
 * ({@code INTESC}). Joining them with the tests is the caller's.
 */
public final class SpecDefectTools {
  private SpecDefectTools() {}

  /** The lists whose items are criteria or examples, by list section id, with the kind each item is. */
  public static final Map<String, String> CRITERION_LISTS = criterionLists();

  private static Map<String, String> criterionLists() {
    Map<String, String> m = new LinkedHashMap<>();
    m.put("FACRIT-CRIT-LST", "criterion");
    m.put("FAEXM-EXAM-LST", "example");
    m.put("ACE-CRIT-LST", "criterion");
    m.put("RQTSC-TEST-LST", "testCase");
    m.put("RULEXM-EXAM-LST", "example");
    m.put("INTESC-TEST-LST", "scenario");
    return java.util.Collections.unmodifiableMap(m);
  }

  private static final Pattern ITEM_END = Pattern.compile("-\\d+$");

  private static String last(String path) {
    return path.substring(path.lastIndexOf('/') + 1);
  }

  /**
   * Every criterion and example of {@code documents} (by name), by document name then document
   * order: each item of a list {@link #CRITERION_LISTS} names, with the nearest list item above it
   * as its item and the {@code origin} its form holds.
   */
  public static List<SpecCriterion> specCriteria(Map<String, SpecDocument> documents) {
    List<SpecCriterion> out = new ArrayList<>();
    List<String> names = new ArrayList<>(documents.keySet());
    names.sort(null);
    for (String name : names) {
      SpecDocument doc = documents.get(name);
      List<String> lists = new ArrayList<>();
      for (String l : doc.listPaths()) {
        if (CRITERION_LISTS.containsKey(last(l))) {
          lists.add(l);
        }
      }
      lists.sort(SpecMajorBaseline::byDocumentOrder);
      for (String list : lists) {
        String kind = CRITERION_LISTS.get(last(list));
        String[] segments = list.split("/", -1);
        String item = segments[0];
        for (int i = segments.length - 2; i > 0; i--) {
          if (ITEM_END.matcher(segments[i]).find()) {
            item = String.join("/", Arrays.copyOfRange(segments, 0, i + 1));
            break;
          }
        }
        for (String entry : doc.listItems(list)) {
          String raw = doc.formField(entry + "/content", "origin");
          String origin = raw == null ? "" : raw.trim();
          out.add(
              new SpecCriterion(
                  name,
                  entry,
                  SpecMajorBaseline.specItemIdOf(doc, entry),
                  kind,
                  item,
                  item.contains("/") ? SpecMajorBaseline.specItemIdOf(doc, item) : item,
                  origin.isEmpty() ? null : origin));
        }
      }
    }
    return out;
  }
}
