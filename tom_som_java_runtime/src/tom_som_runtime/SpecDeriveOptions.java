package tom_som_runtime;

/** The options of {@link SpecDeriveFields#deriveFields}. */
public final class SpecDeriveOptions {
  /**
   * Writes every change as inline marks (SOM §11.9.3), for a document under
   * review, and reads values as proposed (pending marks accepted); {@code false}
   * writes plain values. Default {@code true}, as the reference runtime's.
   */
  public boolean marked = true;
  /** The review member the marks are attributed to, {@code null} for none. */
  public String author;
  /** The change time the marks record, {@code null} for now. */
  public String at;
  /** Works on a copy of the document. */
  public boolean dryRun;
  /**
   * A stored reference list naming ids no source row gives keeps its value and
   * gets the missing rows proposed (default {@code true}); {@code false}: no
   * row is proposed, the value is left as it is and the ids are listed in
   * {@link SpecDeriveResult#unresolved} ({@code derivedValueUnbacked}) — except
   * an id a row of {@link #baseline} gave: the caller removed that row, and the
   * value follows the rows.
   */
  public boolean proposeUnbackedRows = true;
  /**
   * With {@link #proposeUnbackedRows} {@code false}: the document before the
   * caller changed its rows. An unbacked id a row of it gave follows the rows;
   * any other is kept in the value and listed in
   * {@link SpecDeriveResult#unresolved} ({@code derivedValueUnbacked}).
   * {@code null}: none.
   */
  public SpecDocument baseline;
  /**
   * Only places at or below one of these paths are written, the derived
   * numbers included; a derivation outside stays as it is. {@code null}:
   * everywhere.
   */
  public java.util.List<String> scope;

  /**
   * Whether values holding pending review marks are read with the marks accepted (as proposed),
   * else with them rejected; null (the default): as {@link #marked} says.
   */
  public Boolean readProposed;

  /**
   * A release in work (SOM §11.9.3, <i>Release change marks</i>), or null: the derivation runs
   * plain on the release's view of the document ({@link SpecChangeWriter#releaseView}), reading
   * the review marks still pending as proposed, and every change is written as release change marks
   * of the context's items ({@link SpecChangeWriter#adopt}); {@link #marked} and {@link #author}
   * then do not apply ({@link #at} still dates generated ids). A place that follows the revision
   * history is written plain instead.
   */
  public SpecChangeContext changes;

  /** Options writing plain values ({@link #marked} {@code false}). */
  public static SpecDeriveOptions plain() {
    SpecDeriveOptions o = new SpecDeriveOptions();
    o.marked = false;
    return o;
  }
}
