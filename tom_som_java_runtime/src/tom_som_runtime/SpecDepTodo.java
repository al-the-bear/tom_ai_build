package tom_som_runtime;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * One todo as the dependency double check reads it: a neutral snapshot the caller reads from the
 * todo files, so the check itself reads no file. Every value as written, {@code null} when absent.
 */
public final class SpecDepTodo {
  /** Its reference, {@code <quest>/<id>}. */
  public final String ref;
  /** Its todo status. */
  public final String status;
  /** Its {@code source} ({@code tomspecs:<prm file>#DEP-<n>} for a filed dependency change). */
  public final String source;
  /** Its {@code change_item}, {@code <product>@<version>#CHI-ITEM-<n>}. */
  public final String changeItem;
  /** Its body (an interface extract for a dependency change). */
  public final String body;
  /** The body's media type. */
  public final String bodyType;
  /** Its {@code due} date, as written (the provider's expected availability). */
  public final String due;
  /** The todo file that holds it. */
  public final String file;
  /** Whether it is a deleted (or archived) record. */
  public final boolean deleted;
  /** Its {@code processes} entries. */
  public final List<SpecDepTodoProcess> processes;
  /** Its members ({@code comprised_of}), for a group. */
  public final List<String> members;
  /** Its title, as written (the candidates sync compares it). */
  public final String title;
  /** Its description, as written. */
  public final String description;
  /** Its group kind ({@code candidates}), as written. */
  public final String groupKind;
  /** The product it belongs to, as written. */
  public final String product;
  /** The todos blocking it ({@code blocked_by}), as written. */
  public final List<String> blockedBy;
  /** The todos it depends on inside its group ({@code dependencies}), as written. */
  public final List<String> dependencies;
  /** The todo whose work filed it ({@code filed_by.todo}), as written. */
  public final String filedByTodo;

  /** A todo of the given values; a null list is empty. */
  public SpecDepTodo(
      String ref,
      String status,
      String source,
      String changeItem,
      String body,
      String bodyType,
      String due,
      String file,
      boolean deleted,
      List<SpecDepTodoProcess> processes,
      List<String> members,
      String title,
      String description,
      String groupKind,
      String product,
      List<String> blockedBy,
      List<String> dependencies,
      String filedByTodo) {
    this.ref = ref;
    this.status = status;
    this.source = source;
    this.changeItem = changeItem;
    this.body = body;
    this.bodyType = bodyType;
    this.due = due;
    this.file = file;
    this.deleted = deleted;
    this.processes = processes == null ? List.of() : List.copyOf(processes);
    this.members = members == null ? List.of() : List.copyOf(members);
    this.title = title;
    this.description = description;
    this.groupKind = groupKind;
    this.product = product;
    this.blockedBy = blockedBy == null ? List.of() : List.copyOf(blockedBy);
    this.dependencies = dependencies == null ? List.of() : List.copyOf(dependencies);
    this.filedByTodo = filedByTodo;
  }

  /** The quest part of {@link #ref} ({@code ""} without one). */
  public String quest() {
    int slash = ref.indexOf('/');
    return slash < 0 ? "" : ref.substring(0, slash);
  }

  /** Reads the snapshot form the conformance cases use (the todo file's keys). */
  public static SpecDepTodo fromJson(Map<?, ?> json) {
    List<SpecDepTodoProcess> processes = new ArrayList<>();
    for (Object p : list(json.get("processes"))) {
      processes.add(SpecDepTodoProcess.fromJson((Map<?, ?>) p));
    }
    Object filedBy = json.get("filed_by");
    Object filedByTodo = filedBy instanceof Map ? ((Map<?, ?>) filedBy).get("todo") : null;
    return new SpecDepTodo(
        String.valueOf(json.get("ref")),
        str(json.get("status")),
        str(json.get("source")),
        str(json.get("change_item")),
        str(json.get("body")),
        str(json.get("body_type")),
        str(json.get("due")),
        str(json.get("file")),
        Boolean.TRUE.equals(json.get("deleted")),
        processes,
        strs(json.get("members")),
        str(json.get("title")),
        str(json.get("description")),
        str(json.get("group_kind")),
        str(json.get("product")),
        strs(json.get("blocked_by")),
        strs(json.get("dependencies")),
        str(filedByTodo));
  }

  private static String str(Object v) {
    return v == null ? null : String.valueOf(v);
  }

  private static List<?> list(Object v) {
    return v instanceof List ? (List<?>) v : List.of();
  }

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }
}
