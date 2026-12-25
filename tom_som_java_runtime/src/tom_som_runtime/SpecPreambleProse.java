package tom_som_runtime;

/**
 * One form whose preamble (the content stored at the form's own path) holds
 * prose, as {@link SpecValidator#preambleProseFindings} reports it.
 */
public final class SpecPreambleProse {
  /** The form's document path. */
  public final String path;
  /** The preamble's prose, its review annotations stripped and trimmed. */
  public final String text;

  /** Both parts are required: a warning names the place and the prose it holds. */
  public SpecPreambleProse(String path, String text) {
    this.path = path;
    this.text = text;
  }

  @Override
  public String toString() {
    return "[preambleProse] " + path + ": " + text;
  }
}
