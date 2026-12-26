package tom_som_runtime;

import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The other names a reference may give an entry ({@code tom_specs_model_rules.md}
 * §6.2, rule 8) — a port of {@code spec_reference_aliases.dart}: a reference to a
 * {@code <X>.@sectionId} registry resolves to an entry named by its section id,
 * by the number its headline starts with ({@code UC-01} for the entry headed
 * {@code UC-01 — Create a tenant}), or by its whole headline
 * ({@code Platform administrator}), when exactly one entry of the field's
 * registries carries that name.
 */
final class SpecReferenceAliases {
  private SpecReferenceAliases() {}

  private static final Pattern HEADLINE_NUMBER =
      Pattern.compile(
          "^\\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\\s|\\z)", Pattern.UNICODE_CHARACTER_CLASS);

  /**
   * The number an entry's headline starts with — letters, a hyphen and digits,
   * then a space or the end ({@code FR-74 — Item sharing} → {@code FR-74}) — or
   * {@code null}.
   */
  static String specHeadlineNumber(String headline) {
    Matcher m = HEADLINE_NUMBER.matcher(headline);
    return m.find() ? m.group(1) : null;
  }

  /**
   * The aliases of the entries {@code headlines} (entry id → its headline): each
   * headline number and each whole headline (trimmed) that exactly one entry
   * carries, mapped to that entry's id. A name that is itself an entry's id, or
   * that two entries carry, names no entry by alias.
   */
  static Map<String, String> specReferenceAliases(Map<String, String> headlines) {
    Map<String, Set<String>> owners = new LinkedHashMap<>();
    for (Map.Entry<String, String> e : headlines.entrySet()) {
      String text = e.getValue().strip();
      if (text.isEmpty()) {
        continue;
      }
      owners.computeIfAbsent(text, k -> new HashSet<>()).add(e.getKey());
      String number = specHeadlineNumber(text);
      if (number != null && !number.equals(text)) {
        owners.computeIfAbsent(number, k -> new HashSet<>()).add(e.getKey());
      }
    }
    Map<String, String> out = new LinkedHashMap<>();
    for (Map.Entry<String, Set<String>> e : owners.entrySet()) {
      if (e.getValue().size() == 1 && !headlines.containsKey(e.getKey())) {
        out.put(e.getKey(), e.getValue().iterator().next());
      }
    }
    return out;
  }
}
