package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One operation on a change set, as read from its JSON or YAML form ({@code {op: add, todo:
 * …}}). {@code op} is {@code add}, {@code take}, {@code remove}, {@code drop} or {@code move};
 * the other fields are those the operation reads (null when absent).
 */
public final class SpecChangeSetOp {
  /** The operation. */
  public final String op;
  /** {@code take}, {@code remove}, {@code drop}, {@code move}: the item, {@code CHI-ITEM-<n>}. */
  public final String item;
  /** {@code add}: the todo the item is planned as, {@code <quest>/<id>}. */
  public final String todo;
  /** {@code add}: the category, {@code A} to {@code F} (or the model's name). */
  public final String category;
  /** {@code add}: the item's title (its headline). */
  public final String title;
  /** {@code add}: where the item came from ({@link SpecChangeSet#CHANGE_SOURCES}). */
  public final String source;
  /** {@code add}: the features, requirements and stages it concerns, by section id. */
  public final List<String> links;
  /** {@code add}: {@code proposed} (the default) or {@code taken}. */
  public final String status;
  /** {@code drop}, {@code move}: why. */
  public final String reason;
  /** {@code move}: the release it moves to. */
  public final String to;

  /** Every part ({@code links} null: none). */
  public SpecChangeSetOp(
      String op,
      String item,
      String todo,
      String category,
      String title,
      String source,
      List<String> links,
      String status,
      String reason,
      String to) {
    this.op = op;
    this.item = item;
    this.todo = todo;
    this.category = category;
    this.title = title;
    this.source = source;
    this.links = links == null ? List.of() : List.copyOf(links);
    this.status = status;
    this.reason = reason;
    this.to = to;
  }

  /**
   * {@code json} read as an operation. Values are taken as written; what does not fit is
   * refused when the operation is applied ({@code invalidOp}).
   */
  public static SpecChangeSetOp fromJson(Map<String, Object> json) {
    Object links = json.get("links");
    List<String> ls = new ArrayList<>();
    if (links instanceof List) {
      for (Object l : (List<?>) links) {
        ls.add(String.valueOf(l));
      }
    } else {
      ls = SpecRelease.splitReleaseList(links == null ? null : links.toString());
    }
    String op = s(json, "op");
    return new SpecChangeSetOp(
        op == null ? "" : op,
        s(json, "item"),
        s(json, "todo"),
        s(json, "category"),
        s(json, "title"),
        s(json, "source"),
        ls,
        s(json, "status"),
        s(json, "reason"),
        s(json, "to"));
  }

  private static String s(Map<String, Object> json, String k) {
    Object v = json.get(k);
    return v == null ? null : String.valueOf(v);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("op", op);
    if (item != null) {
      out.put("item", item);
    }
    if (todo != null) {
      out.put("todo", todo);
    }
    if (category != null) {
      out.put("category", category);
    }
    if (title != null) {
      out.put("title", title);
    }
    if (source != null) {
      out.put("source", source);
    }
    if (!links.isEmpty()) {
      out.put("links", new ArrayList<>(links));
    }
    if (status != null) {
      out.put("status", status);
    }
    if (reason != null) {
      out.put("reason", reason);
    }
    if (to != null) {
      out.put("to", to);
    }
    return out;
  }
}
