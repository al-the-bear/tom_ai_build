package tom_som_runtime;

/** What an extracted answer entry is (SOM §11.9.7). */
public enum SpecAnswerKind {
  /** A question with an answer. */
  ANSWERED("answered"),
  /** A question without an answer. */
  OPEN("open"),
  /** A comment block. */
  COMMENT("comment"),
  /** An inline mark. */
  MARK("mark"),
  /**
   * An inline comment thread (SOM §11.9.3): a commented highlight, a change comment or a comment
   * mark, with the comment marks that answer it.
   */
  THREAD("thread");

  /** The wire name. */
  public final String value;

  SpecAnswerKind(String value) {
    this.value = value;
  }
}
