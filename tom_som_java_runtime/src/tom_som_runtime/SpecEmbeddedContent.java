package tom_som_runtime;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * What the YAML of an embedded member must be (SOM §11.3 rule 7; DocSpecs
 * specification, <i>Embedded YAML</i>): the {@code @ContentType('Embedded',
 * …)} arguments of a model member ({@link #ofField}, {@link #ofMeta}), or the
 * {@code content:} block of a DocSpecs section type with {@code format: yaml}
 * ({@link #fromDocSpecs}) — a port of the Dart {@code SpecEmbeddedContent}.
 */
public final class SpecEmbeddedContent {
  /** The shapes a value's top level may take. */
  public static final List<String> SHAPES =
      Collections.unmodifiableList(Arrays.asList("list", "map", "value"));

  /** The keys a DocSpecs {@code content:} block may hold, in order. */
  public static final Set<String> DOCSPECS_KEYS =
      Collections.unmodifiableSet(
          new LinkedHashSet<>(Arrays.asList("media-type", "schema", "shape", "item-key")));

  /** The content's media type, {@code null} when none. */
  public final String mediaType;

  /**
   * The JSON Schema the value satisfies: a {@code $id} or a path relative to
   * the DocSpecs schema file; {@code null} when the member names none.
   */
  public final String schema;

  /** The top level: {@code list}, {@code map} or {@code value} (any value, the default). */
  public final String shape;

  /** With {@link #shape} {@code list}: the key whose value identifies an entry. */
  public final String itemKey;

  /** A content definition; a {@code null} {@code shape} is {@code value}. */
  public SpecEmbeddedContent(String mediaType, String schema, String shape, String itemKey) {
    this.mediaType = mediaType;
    this.schema = schema;
    this.shape = shape == null ? "value" : shape;
    this.itemKey = itemKey;
  }

  /**
   * The definition of a model member annotated {@code @ContentType('Embedded',
   * …)}; {@code null} for any other member (and for {@code null}).
   */
  public static SpecEmbeddedContent ofField(SpecField field) {
    if (field == null) {
      return null;
    }
    SpecAnnotation annotation = field.annotation("ContentType");
    Object type =
        field.contentType != null
            ? field.contentType
            : (annotation == null ? null : annotation.argument("type"));
    if (!"Embedded".equals(type)) {
      return null;
    }
    String shape = argument(annotation, "shape");
    return new SpecEmbeddedContent(
        argument(annotation, "mediaType"),
        argument(annotation, "schema"),
        shape == null ? "value" : shape,
        argument(annotation, "itemKey"));
  }

  /** A non-empty string argument of {@code annotation}, else {@code null}. */
  private static String argument(SpecAnnotation annotation, String name) {
    Object v = annotation == null ? null : annotation.argument(name);
    return v instanceof String && !((String) v).isEmpty() ? (String) v : null;
  }

  /**
   * The definition carried by a metadata node's content type; {@code null}
   * unless it is embedded.
   */
  public static SpecEmbeddedContent ofMeta(SomContentTypeMeta meta) {
    if (meta == null || !meta.isEmbedded()) {
      return null;
    }
    return new SpecEmbeddedContent(meta.mediaType, meta.schema, meta.shape, meta.itemKey);
  }

  /**
   * Reads the DocSpecs {@code content:} block of section type {@code typeName}
   * (DocSpecs specification, <i>The {@code content:} block</i>).
   *
   * @throws IllegalStateException naming the type for an unknown key, a
   *     missing {@code media-type} or {@code schema}, a {@code shape} other
   *     than {@code list}, {@code map} or {@code value}, and an {@code
   *     item-key} without {@code shape: list} (the message is the Dart
   *     {@code FormatException}'s)
   */
  public static SpecEmbeddedContent fromDocSpecs(String typeName, Map<String, Object> yaml) {
    String prefix = "Section type '" + typeName + "': content: ";
    List<String> unknown = new ArrayList<>();
    for (String k : yaml.keySet()) {
      if (!DOCSPECS_KEYS.contains(k)) {
        unknown.add(k);
      }
    }
    if (!unknown.isEmpty()) {
      List<String> quoted = new ArrayList<>();
      for (String k : unknown) {
        quoted.add("'" + k + "'");
      }
      throw new IllegalStateException(
          prefix
              + "unknown key"
              + (unknown.size() == 1 ? "" : "s")
              + " "
              + String.join(", ", quoted)
              + " (known: "
              + String.join(", ", DOCSPECS_KEYS)
              + ")");
    }
    String mediaType = required(yaml, "media-type", prefix);
    String schema = required(yaml, "schema", prefix);
    Object shapeValue = yaml.get("shape");
    String shape = "value";
    if (shapeValue != null) {
      if (!(shapeValue instanceof String) || !SHAPES.contains(shapeValue)) {
        throw new IllegalStateException(
            prefix + "shape '" + shapeValue + "' is not one of list, map, value");
      }
      shape = (String) shapeValue;
    }
    Object itemKeyValue = yaml.get("item-key");
    String itemKey = null;
    if (itemKeyValue != null) {
      if (!(itemKeyValue instanceof String) || ((String) itemKeyValue).trim().isEmpty()) {
        throw new IllegalStateException(prefix + "'item-key' must be a string");
      }
      if (!shape.equals("list")) {
        throw new IllegalStateException(prefix + "'item-key' is allowed only with 'shape: list'");
      }
      itemKey = ((String) itemKeyValue).trim();
    }
    return new SpecEmbeddedContent(mediaType, schema, shape, itemKey);
  }

  private static String required(Map<String, Object> yaml, String key, String prefix) {
    Object value = yaml.get(key);
    if (!(value instanceof String) || ((String) value).trim().isEmpty()) {
      throw new IllegalStateException(prefix + "'" + key + "' is required and must be a string");
    }
    return ((String) value).trim();
  }

  /**
   * The address of the list entry whose {@link #itemKey} value is {@code
   * keyValue} in the section {@code sectionId}: {@code <SECTION-ID>#<key
   * value>} ({@code DEPCH#DEP-3}).
   */
  public static String entryAddress(String sectionId, Object keyValue) {
    return sectionId + "#" + keyValue;
  }
}
