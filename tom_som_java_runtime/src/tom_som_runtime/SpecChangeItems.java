package tom_som_runtime;

import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * The change items of a release as the documents name them:
 * {@code CHI-ITEM-<n>}, an item of the release's change set, or
 * {@code <version>:CHI-ITEM-<n>}, an item of a release taken in (SOM §11.2
 * {@code changes}, SOM §11.9.3 <i>Release change marks</i>;
 * {@code tom_specs_release_cycles.md} §RCY-MRK-HDG).
 *
 * <p>A port of {@code tom_som_dart_runtime/lib/src/release/spec_change_items.dart}
 * (by way of the TypeScript runtime's {@code release/spec_change_items.ts}).
 */
public final class SpecChangeItems {
  private SpecChangeItems() {}

  /**
   * A semantic version as a release is numbered: {@code major.minor.patch}, with
   * an optional pre-release and build part ({@code 1.4.1}, {@code 2.0.0-rc.1}),
   * as a regular expression source without anchors.
   */
  public static final String RELEASE_VERSION_SOURCE =
      "(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)"
          + "(?:-[0-9A-Za-z.-]+)?(?:\\+[0-9A-Za-z.-]+)?";

  /** A release version ({@link #RELEASE_VERSION_SOURCE}), whole. */
  public static final Pattern RELEASE_VERSION_PATTERN =
      Pattern.compile("^" + RELEASE_VERSION_SOURCE + "$");

  /** An item of the change set, {@code CHI-ITEM-<n>} ({@code n} from 1, no leading zero). */
  public static final Pattern CHANGE_ITEM_ID_PATTERN = Pattern.compile("^CHI-ITEM-[1-9][0-9]*$");

  /**
   * A change item as a heading's change ids or an {@code origin} name it:
   * {@code CHI-ITEM-<n>}, or the qualified {@code <version>:CHI-ITEM-<n>}
   * (group 1 the version, group 2 the id).
   */
  public static final Pattern CHANGE_ITEM_PATTERN =
      Pattern.compile("^(?:(" + RELEASE_VERSION_SOURCE + "):)?(CHI-ITEM-[1-9][0-9]*)$");

  /** Whether {@code version} is a release version, whole. */
  public static boolean isReleaseVersion(String version) {
    return version != null && RELEASE_VERSION_PATTERN.matcher(version).matches();
  }

  /** Whether {@code text} names a change item, qualified or not. */
  public static boolean isChangeItem(String text) {
    return text != null && CHANGE_ITEM_PATTERN.matcher(text).matches();
  }

  /**
   * Why {@code items} — a heading's change ids, as written — are not a list of
   * distinct change items (SOM §11.9.5 {@code changesMalformed}), or
   * {@code null} when they are. The first problem in item order is named: an
   * empty item, an item holding a space, an item of neither form, an item named
   * twice.
   */
  public static String changesProblem(List<String> items) {
    Set<String> seen = new HashSet<>();
    for (int i = 0; i < items.size(); i++) {
      String item = items.get(i);
      int n = i + 1;
      if (item.isEmpty()) {
        return "item " + n + " is empty";
      }
      if (item.contains(" ") || item.contains("\t")) {
        return "item " + n + " (\"" + item + "\") holds a space";
      }
      if (!isChangeItem(item)) {
        return "item "
            + n
            + " (\""
            + item
            + "\") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>";
      }
      if (!seen.add(item)) {
        return "item " + n + " (\"" + item + "\") is named twice";
      }
    }
    return null;
  }
}
