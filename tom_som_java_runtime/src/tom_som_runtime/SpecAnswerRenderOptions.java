package tom_som_runtime;

/** What {@code answers.md} includes besides the answered questions and comments. */
public final class SpecAnswerRenderOptions {
  /** List the questions still open. */
  public final boolean includeOpen;

  /** List the inline marks. */
  public final boolean includeMarks;

  /**
   * List the inline comment threads, each as one entry: its passage, then each comment with its
   * author and time.
   */
  public final boolean includeCommentThreads;

  /** The file's title. */
  public final String title;

  /** The defaults: no open questions, no marks, no comment threads, title {@code Answers}. */
  public SpecAnswerRenderOptions() {
    this(false, false, false, "Answers");
  }

  public SpecAnswerRenderOptions(boolean includeOpen, boolean includeMarks, String title) {
    this(includeOpen, includeMarks, false, title);
  }

  public SpecAnswerRenderOptions(
      boolean includeOpen, boolean includeMarks, boolean includeCommentThreads, String title) {
    this.includeOpen = includeOpen;
    this.includeMarks = includeMarks;
    this.includeCommentThreads = includeCommentThreads;
    this.title = title == null ? "Answers" : title;
  }
}
