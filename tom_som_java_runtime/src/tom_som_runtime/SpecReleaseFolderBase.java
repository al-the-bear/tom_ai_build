package tom_som_runtime;

import java.util.Map;

/** The base release of a new release folder: its documents and its {@code PRM}. */
public final class SpecReleaseFolderBase {
  /**
   * The base's documents (its {@code documents/}) by file name, in the order read; the files of
   * one root are fragments of one document.
   */
  public final Map<String, SpecDocument> documents;
  /** The file name of the base's release document. */
  public final String prmName;
  /** The base's release document. */
  public final SpecDocument prm;

  /** A base of {@code documents} (in their order) and its release document. */
  public SpecReleaseFolderBase(Map<String, SpecDocument> documents, String prmName, SpecDocument prm) {
    this.documents = documents;
    this.prmName = prmName;
    this.prm = prm;
  }
}
