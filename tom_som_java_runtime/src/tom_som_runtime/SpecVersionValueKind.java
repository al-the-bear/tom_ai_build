package tom_som_runtime;

/** What a {@link SpecVersionChange} is about. */
public enum SpecVersionValueKind {
  /** A content or scalar leaf; an embedded value too. */
  CONTENT("content"),

  /** A form field, by its name. */
  FORM_FIELD("formField"),

  /** A stored headline. */
  HEADLINE("headline"),

  /** A section's {@code codeSpec} routing marker. */
  CODE_SPEC("codeSpec"),

  /** A section's generation units. */
  UNITS("units"),

  /** A list item, added or removed with everything under it. */
  ITEM("item"),

  /** A list item kept whose section id changed (a rename). */
  ITEM_ID("itemId"),

  /** A list whose items kept in both versions stand in another order. */
  ORDER("order");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecVersionValueKind(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecVersionValueKind byValue(String value) {
    for (SpecVersionValueKind v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecVersionValueKind " + value);
  }
}
