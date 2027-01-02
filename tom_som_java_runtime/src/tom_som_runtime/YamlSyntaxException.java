package tom_som_runtime;

/**
 * Text the codec's YAML reader ({@link Yaml}) cannot read: a line of a mapping
 * without a key, or text left after the top-level node. The reader reads every
 * line of a text or refuses the text, so no tool reads a shorter document than
 * the file holds — the port of {@code YamlSyntaxError} of {@code yaml.ts}.
 *
 * <p>{@link #getMessage()} reads {@code line <n> cannot be read: <why>: <the
 * line's text>}; {@link #line} is the 1-based line.
 */
public final class YamlSyntaxException extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** The 1-based line the reader stopped at. */
  public final int line;

  public YamlSyntaxException(String message, int line) {
    super(message);
    this.line = line;
  }
}
