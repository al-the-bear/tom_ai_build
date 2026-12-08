package tom_som_runtime;

/**
 * The {@code @ContentType(type, description)} annotation captured on a node
 * (SOM §7.1) — a faithful port of {@code spec_meta.dart} / {@code spec_meta.ts}.
 *
 * <p>The four embedded fields ({@link #mediaType}, {@link #schema},
 * {@link #shape}, {@link #itemKey}) are set only for {@link #type}
 * {@code Embedded} (SOM §11.3); {@code null} when the annotation does not give
 * them.
 */
public final class SomContentTypeMeta {
  /** The declared content type (e.g. {@code "code"}, {@code "diagram"}). */
  public final String type;

  /** The human/AI-facing description of the expected content, {@code ""} when none. */
  public final String description;

  /** With {@link #type} {@code Embedded}: the media type of the YAML value. */
  public final String mediaType;

  /**
   * With {@link #type} {@code Embedded}: the JSON Schema the value satisfies, by
   * {@code $id} or a path relative to the DocSpecs schema file.
   */
  public final String schema;

  /**
   * With {@link #type} {@code Embedded}: the value's top-level shape,
   * {@code list}, {@code map} or {@code value}; {@code null} when the
   * annotation names none ({@code value} then applies).
   */
  public final String shape;

  /** With {@link #type} {@code Embedded} and {@link #shape} {@code list}: the key naming an entry. */
  public final String itemKey;

  /** A content type without the embedded fields. */
  public SomContentTypeMeta(String type, String description) {
    this(type, description, null, null, null, null);
  }

  /** A content type with the embedded fields, each {@code null} when absent. */
  public SomContentTypeMeta(
      String type,
      String description,
      String mediaType,
      String schema,
      String shape,
      String itemKey) {
    this.type = type;
    this.description = description;
    this.mediaType = mediaType;
    this.schema = schema;
    this.shape = shape;
    this.itemKey = itemKey;
  }

  /** Whether this is embedded content (SOM §11.3). */
  public boolean isEmbedded() {
    return "Embedded".equals(type);
  }
}
