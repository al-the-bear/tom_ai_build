package tom_som_runtime;

/**
 * One field of a {@code @Form} section (SOM §7.1 FormMeta.fields) — a faithful
 * port of {@code spec_meta.dart} / {@code spec_meta.ts}.
 */
public final class SomFormFieldMeta {
  /** The exact model field name ({@code "approvedBy"}). */
  public final String name;

  /** The Dart type name of the field ({@code "String"}, {@code "int"}, …). */
  public final String typeName;

  /** The display label / description, {@code null} when the form declares none. */
  public final String description;

  /** Whether the form marks the field as required. */
  public final boolean required;

  /** The authoring hint (e.g. {@code "e.g. 1.0"}), {@code null} when absent. */
  public final String hint;

  /** The declaration order within the form. */
  public final int order;

  /**
   * Enum constant names when {@link #typeName} is a model enum (YRD7); empty
   * for non-enum field types. The complete value domain of an enum-typed form
   * field, so editors and the generic modification API can validate and
   * convert without generated code.
   */
  public final java.util.List<String> enumValues;

  /**
   * The registry key(s) this field's value is an <em>id drawn from</em>, each
   * written {@code <SECTIONID>.<formFieldName>} (csrb3); empty for a field that
   * is not a reference. A value is valid when it resolves in <em>any</em>
   * listed registry; a reference naming several ids writes them
   * comma-separated.
   */
  public final java.util.List<String> refersTo;

  /**
   * Whether the value is code rather than prose ({@code Field.code}): the
   * markdown codec writes it as an inline code span and unwraps it on import
   * (SOM §11.4 rule 8).
   */
  public final boolean code;

  /**
   * Whether the value is a URL ({@code Field.url}): stored bare and never
   * normalized as Markdown; the markdown codec writes a value that is one URL
   * as an autolink and reads the autolink back bare (SOM §11.3, §11.4).
   */
  public final boolean url;

  /**
   * Whether the field's values hold paragraphs or blocks
   * ({@code Field.multiParagraph}): the markdown renderer writes them as a
   * {@code Field:} paragraph, never as a row of the form table (SOM §11.4).
   */
  public final boolean multiParagraph;

  /**
   * Why the field is deprecated and where its value belongs now
   * ({@code Field.deprecated}); {@code null} for a live field.
   */
  public final String deprecated;

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order) {
    this(name, typeName, description, required, hint, order, java.util.List.of());
  }

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues) {
    this(name, typeName, description, required, hint, order, enumValues,
        java.util.List.of());
  }

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues,
      java.util.List<String> refersTo) {
    this(name, typeName, description, required, hint, order, enumValues,
        refersTo, false);
  }

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues,
      java.util.List<String> refersTo,
      boolean code) {
    this(name, typeName, description, required, hint, order, enumValues, refersTo, code, false);
  }

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues,
      java.util.List<String> refersTo,
      boolean code,
      boolean multiParagraph) {
    this(name, typeName, description, required, hint, order, enumValues, refersTo, code,
        multiParagraph, null);
  }

  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues,
      java.util.List<String> refersTo,
      boolean code,
      boolean multiParagraph,
      String deprecated) {
    this(name, typeName, description, required, hint, order, enumValues, refersTo, code,
        multiParagraph, deprecated, false);
  }

  /**
   * The full form: every member positionally, the {@code url} flag
   * ({@code Field.url}) last, so the shorter overloads stay as they are.
   */
  public SomFormFieldMeta(
      String name,
      String typeName,
      String description,
      boolean required,
      String hint,
      int order,
      java.util.List<String> enumValues,
      java.util.List<String> refersTo,
      boolean code,
      boolean multiParagraph,
      String deprecated,
      boolean url) {
    this.url = url;
    this.deprecated = deprecated;
    this.name = name;
    this.typeName = typeName;
    this.description = description;
    this.required = required;
    this.hint = hint;
    this.order = order;
    this.enumValues = enumValues;
    this.refersTo = refersTo;
    this.code = code;
    this.multiParagraph = multiParagraph;
  }
}
