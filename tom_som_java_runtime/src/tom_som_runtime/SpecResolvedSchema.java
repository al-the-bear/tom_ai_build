package tom_som_runtime;

/** A JSON Schema {@link SpecSchemaResolver} found — a port of the Dart {@code SpecResolvedSchema}. */
public final class SpecResolvedSchema {
  /** The decoded schema: a JSON object ({@code Map<String, Object>}) or a boolean schema. */
  public final Object schema;

  /**
   * The URI the schema is known by: its {@code $id} (without a fragment), else
   * the {@code file:} URI of the file it was read from. A {@code $ref} in it
   * resolves against this URI.
   */
  public final String uri;

  /**
   * Where it was found: {@code override} (an override folder), {@code bundled}
   * (the bundled copies) or {@code path} (a file named by path).
   */
  public final String source;

  /** The file it was read from; {@code null} for a bundled copy. */
  public final String file;

  public SpecResolvedSchema(Object schema, String uri, String source, String file) {
    this.schema = schema;
    this.uri = uri;
    this.source = source;
    this.file = file;
  }
}
