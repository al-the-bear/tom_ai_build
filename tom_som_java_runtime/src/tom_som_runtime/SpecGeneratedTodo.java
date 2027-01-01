package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A todo a dependency update filed for a dependency change ({@code spec.generated}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecGeneratedTodo {
  /** The todo's id. */
  public final String todo;
  /** The flow it runs by. */
  public final String flow;
  /** Its flow status. */
  public final String flowStatus;
  /** Its todo status ({@code completed}, ...). */
  public final String status;

  /** A view of the given values. */
  public SpecGeneratedTodo(String todo, String flow, String flowStatus, String status) {
    this.todo = todo;
    this.flow = flow;
    this.flowStatus = flowStatus;
    this.status = status;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("todo", todo);
    out.put("flow", flow);
    out.put("flowStatus", flowStatus);
    out.put("status", status);
    return out;
  }
}
