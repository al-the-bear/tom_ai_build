package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The change analyst's verdicts ({@code impact/verdicts.yaml}):
 *
 * <pre>
 * changeItems: [CHI-ITEM-1, CHI-ITEM-3]   # the change set judged
 * verdicts:
 *   - path: SBP                           # applies to the whole subtree
 *     verdict: unaffected
 *   - path: SBP/requirements/FRE-REQU-LST-2
 *     verdict: affected
 *     changeItems: [CHI-ITEM-3]           # default: every item above
 *     reason: The export gains an audit.
 * </pre>
 */
public final class SpecImpactVerdicts {
  /** The change items judged, in order. */
  public final List<String> changeItems;

  /** The verdicts, in the file's order. */
  public final List<SpecImpactVerdict> verdicts;

  /** The verdicts {@code verdicts} judging {@code changeItems}. */
  public SpecImpactVerdicts(List<String> changeItems, List<SpecImpactVerdict> verdicts) {
    this.changeItems = List.copyOf(changeItems);
    this.verdicts = List.copyOf(verdicts);
  }

  /**
   * The verdicts of the YAML {@code text}.
   *
   * @throws SpecImpactSetRefusal {@code verdictsInvalid}
   */
  public static SpecImpactVerdicts read(String text) {
    SpecImpactSet.Invalid invalid =
        why -> {
          throw new SpecImpactSetRefusal(
              SpecImpactSetRefusalCode.VERDICTS_INVALID, "the verdicts do not read: " + why);
        };
    Object value = SpecImpactSet.parseYaml(text, invalid);
    if (!(value instanceof Map)) {
      invalid.fail("the file is no map");
    }
    Map<?, ?> m = (Map<?, ?>) value;
    List<String> items = strings(m.get("changeItems"), "changeItems", invalid);
    Object list = m.get("verdicts");
    if (!(list instanceof List)) {
      invalid.fail("verdicts is no list");
    }
    List<SpecImpactVerdict> verdicts = new ArrayList<>();
    List<?> entries = (List<?>) list;
    for (int i = 0; i < entries.size(); i++) {
      Object e = entries.get(i);
      if (!(e instanceof Map)
          || !(((Map<?, ?>) e).get("path") instanceof String)
          || !(((Map<?, ?>) e).get("verdict") instanceof String)) {
        invalid.fail("verdict " + (i + 1) + " has no path or no verdict");
      }
      Map<?, ?> em = (Map<?, ?>) e;
      Object reason = em.get("reason");
      if (reason != null && !(reason instanceof String)) {
        invalid.fail("verdict " + (i + 1) + ": reason is no text");
      }
      verdicts.add(
          new SpecImpactVerdict(
              (String) em.get("path"),
              (String) em.get("verdict"),
              em.get("changeItems") == null
                  ? null
                  : strings(em.get("changeItems"), "verdict " + (i + 1) + ": changeItems", invalid),
              (String) reason));
    }
    return new SpecImpactVerdicts(items, verdicts);
  }

  private static List<String> strings(Object v, String where, SpecImpactSet.Invalid invalid) {
    if (v == null) {
      return new ArrayList<>();
    }
    if (!(v instanceof List)) {
      invalid.fail(where + " is no list of strings");
    }
    List<String> out = new ArrayList<>();
    for (Object e : (List<?>) v) {
      if (!(e instanceof String)) {
        invalid.fail(where + " is no list of strings");
      }
      out.add((String) e);
    }
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("changeItems", changeItems);
    List<Object> vs = new ArrayList<>();
    for (SpecImpactVerdict v : verdicts) {
      vs.add(v.toJson());
    }
    out.put("verdicts", vs);
    return out;
  }
}
