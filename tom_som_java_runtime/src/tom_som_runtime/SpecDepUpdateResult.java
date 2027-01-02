package tom_som_runtime;

import java.util.List;
import java.util.Map;

/**
 * What {@link SpecDepUpdate#planDependencyUpdate} and {@link SpecDepUpdate#applyDependencyUpdate}
 * answer: the plan and the dependency changes as they are to be written.
 */
public final class SpecDepUpdateResult {
  /** The plan. */
  public final SpecDepUpdatePlan plan;

  /** The {@code DEPCH} value to write: every entry, the planning state brought in. */
  public final List<Map<String, Object>> entries;

  /** The path of the dependency changes' embedded member. */
  public final String path;

  /** Every part. */
  public SpecDepUpdateResult(
      SpecDepUpdatePlan plan, List<Map<String, Object>> entries, String path) {
    this.plan = plan;
    this.entries = entries;
    this.path = path;
  }

  /** Whether the run changes the {@code PRM}. */
  public boolean changesPrm() {
    return !plan.prmWrites.isEmpty();
  }

  /**
   * Writes {@link #entries} into {@code prm} (the release's {@code PRM}) with {@code setEmbedded}:
   * canonical YAML, no change marks. Nothing is written when nothing changed. {@code schemas}
   * {@code null}: the bundled copies.
   */
  public void writeTo(SpecDocument prm, SpecModel model, SpecSchemaResolver schemas) {
    if (!changesPrm()) {
      return;
    }
    prm.setEmbedded(path, entries, model, schemas);
  }

  /** {@link #writeTo(SpecDocument, SpecModel, SpecSchemaResolver)} with the bundled schemas. */
  public void writeTo(SpecDocument prm, SpecModel model) {
    writeTo(prm, model, null);
  }
}
