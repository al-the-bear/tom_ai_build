package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The view of a JSON Schema the canonical writing of an embedded value reads
 * (SOM §11.3 rule 7) — a port of the Dart {@code SpecSchemaView}: the order a
 * schema declares its {@code properties} in, and the schema of a key or a list
 * item.
 *
 * <p>A view holds every schema that applies at a place — the one there, the
 * targets of its {@code $ref}s and the members of its {@code allOf} — so the
 * properties a {@code $ref}'d schema declares come first, then those of the
 * {@code allOf} members, then the schema's own. Under draft-07 a {@code $ref}
 * replaces its siblings, as the checker reads it.
 */
public final class SpecSchemaView {
  /**
   * The {@code contentMediaType} of a prose string: a string field whose
   * schema declares it takes release change marks inside an embedded value
   * (SOM §11.9.3).
   */
  public static final String K_SPEC_PROSE_MEDIA_TYPE = "text/markdown";

  private final SpecJsonSchemaChecker checker;
  private final List<SpecJsonSchemaChecker.Loc> locs;

  private SpecSchemaView(SpecJsonSchemaChecker checker, List<SpecJsonSchemaChecker.Loc> locs) {
    this.checker = checker;
    this.locs = locs;
  }

  /** The view of the whole of {@code root} (found by the {@code schema} value {@code name}). */
  public static SpecSchemaView of(SpecSchemaResolver resolver, SpecResolvedSchema root, String name) {
    SpecJsonSchemaChecker checker = new SpecJsonSchemaChecker(resolver);
    SpecJsonSchemaChecker.Resource res = checker.resource(root, name);
    List<SpecJsonSchemaChecker.Loc> locs = new ArrayList<>();
    locs.add(new SpecJsonSchemaChecker.Loc(res, res.root, ""));
    return new SpecSchemaView(checker, locs);
  }

  /**
   * Every schema applying at this view: each location, after its {@code $ref}
   * target (unfolded the same way) and its {@code allOf} members.
   */
  private List<SpecJsonSchemaChecker.Loc> expanded() {
    List<SpecJsonSchemaChecker.Loc> out = new ArrayList<>();
    Set<String> seen = new HashSet<>();
    for (SpecJsonSchemaChecker.Loc loc : locs) {
      add(loc, 0, out, seen);
    }
    return out;
  }

  private void add(
      SpecJsonSchemaChecker.Loc loc, int depth, List<SpecJsonSchemaChecker.Loc> out, Set<String> seen) {
    if (depth > 32 || !(loc.node instanceof Map)) {
      return;
    }
    Map<?, ?> node = (Map<?, ?>) loc.node;
    if (!seen.add(loc.res.uri + "#" + loc.pointer)) {
      return;
    }
    Object ref = node.get("$ref");
    if (ref instanceof String) {
      SpecJsonSchemaChecker.Loc target = checker.resolveRef(loc.res, (String) ref);
      if (target != null) {
        add(target, depth + 1, out, seen);
      }
      if (loc.res.draft07) {
        return;
      }
    }
    Object allOf = node.get("allOf");
    if (allOf instanceof List) {
      List<?> members = (List<?>) allOf;
      for (int i = 0; i < members.size(); i++) {
        add(loc.at("allOf", members).at(Integer.toString(i), members.get(i)), depth + 1, out, seen);
      }
    }
    out.add(loc);
  }

  /**
   * The property names the schemas declare, in declaration order: a {@code
   * $ref}'d schema's first, then the {@code allOf} members', then the schema's
   * own; each once.
   */
  public List<String> propertyOrder() {
    Set<String> out = new LinkedHashSet<>();
    for (SpecJsonSchemaChecker.Loc loc : expanded()) {
      Object properties = ((Map<?, ?>) loc.node).get("properties");
      if (properties instanceof Map) {
        for (Object key : ((Map<?, ?>) properties).keySet()) {
          out.add(String.valueOf(key));
        }
      }
    }
    return Collections.unmodifiableList(new ArrayList<>(out));
  }

  /** The view of the value under {@code key}; {@code null} when no schema declares it. */
  public SpecSchemaView child(String key) {
    List<SpecJsonSchemaChecker.Loc> found = new ArrayList<>();
    for (SpecJsonSchemaChecker.Loc loc : expanded()) {
      Object properties = ((Map<?, ?>) loc.node).get("properties");
      if (properties instanceof Map && ((Map<?, ?>) properties).containsKey(key)) {
        found.add(loc.at("properties", properties).at(key, ((Map<?, ?>) properties).get(key)));
      }
    }
    return found.isEmpty() ? null : new SpecSchemaView(checker, found);
  }

  /**
   * The {@code contentMediaType} the schemas declare here (the first one, in
   * the order of {@link #propertyOrder}); {@code null} when none does.
   */
  public String contentMediaType() {
    for (SpecJsonSchemaChecker.Loc loc : expanded()) {
      Object v = ((Map<?, ?>) loc.node).get("contentMediaType");
      if (v instanceof String) {
        return (String) v;
      }
    }
    return null;
  }

  /** Whether the schemas declare this place prose ({@link #contentMediaType} {@code text/markdown}). */
  public boolean isProse() {
    return K_SPEC_PROSE_MEDIA_TYPE.equals(contentMediaType());
  }

  /** The view of a list item; {@code null} when no schema declares {@code items}. */
  public SpecSchemaView items() {
    List<SpecJsonSchemaChecker.Loc> found = new ArrayList<>();
    for (SpecJsonSchemaChecker.Loc loc : expanded()) {
      Object items = ((Map<?, ?>) loc.node).get("items");
      if (items instanceof Map) {
        found.add(loc.at("items", items));
      }
    }
    return found.isEmpty() ? null : new SpecSchemaView(checker, found);
  }
}
