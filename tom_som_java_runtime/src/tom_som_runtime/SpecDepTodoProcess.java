package tom_som_runtime;

import java.util.Map;

/** The process entry of a todo as the dependency double check reads it: a state-only process (a flow) with its status. */
public final class SpecDepTodoProcess {
  /** The process id. */
  public final String process;

  /** Its owner quest ({@code null}: the todo's own). */
  public final String owner;

  /** Its status, or {@code null}. */
  public final String status;

  /** An entry of the given values; {@code owner} and {@code status} may be null. */
  public SpecDepTodoProcess(String process, String owner, String status) {
    this.process = process;
    this.owner = owner;
    this.status = status;
  }

  /** Reads one {@code processes} entry as the todo file holds it. */
  public static SpecDepTodoProcess fromJson(Map<?, ?> json) {
    Object owner = json.get("owner");
    Object status = json.get("status");
    return new SpecDepTodoProcess(
        String.valueOf(json.get("process")),
        owner == null ? null : String.valueOf(owner),
        status == null ? null : String.valueOf(status));
  }
}
