package tom_som_runtime;

import java.util.Objects;
import java.util.regex.Matcher;

/**
 * A change item read ({@link SpecChangeItems#CHANGE_ITEM_PATTERN}): its release
 * version when qualified ({@code 1.4.1:CHI-ITEM-2}), and its id
 * ({@code CHI-ITEM-2}).
 */
public final class SpecChangeItemRef {
  /** The release version of a qualified item; {@code null} for an item of this release. */
  public final String version;
  /** The item id, {@code CHI-ITEM-<n>}. */
  public final String id;

  /** A change item of release {@code version} ({@code null}: this release). */
  public SpecChangeItemRef(String version, String id) {
    this.version = version;
    this.id = id;
  }

  /** {@code text} read as a change item, or {@code null} when it is neither form. */
  public static SpecChangeItemRef parse(String text) {
    if (text == null) {
      return null;
    }
    Matcher m = SpecChangeItems.CHANGE_ITEM_PATTERN.matcher(text);
    if (!m.matches()) {
      return null;
    }
    return new SpecChangeItemRef(m.group(1), m.group(2));
  }

  /** Whether it names an item of another release. */
  public boolean qualified() {
    return version != null;
  }

  @Override
  public boolean equals(Object o) {
    return o instanceof SpecChangeItemRef
        && Objects.equals(version, ((SpecChangeItemRef) o).version)
        && id.equals(((SpecChangeItemRef) o).id);
  }

  @Override
  public int hashCode() {
    return Objects.hash(version, id);
  }

  @Override
  public String toString() {
    return version == null ? id : version + ":" + id;
  }
}
