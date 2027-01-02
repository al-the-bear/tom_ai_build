package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What one operation of {@link SpecChangeSet#applyChangeSetOps} did, or why it was refused. */
public final class SpecChangeSetOpResult {
  /** The operation's position in the list, from 0. */
  public final int index;
  /** The operation. */
  public final String op;
  /** The item it wrote or concerned, {@code CHI-ITEM-<n>}, or null. */
  public final String item;
  /** The item's status after the operation ({@code removed} for a remove); null when refused. */
  public final String status;
  /** What the planning review confirms: {@code fixSized}, {@code urgent}. */
  public final List<String> confirm;
  /** Why it was refused, or null. */
  public final SpecChangeSetRefusalCode refused;
  /** The refusal in words, or null. */
  public final String message;

  /** A view of the given values ({@code confirm} null: none). */
  public SpecChangeSetOpResult(
      int index,
      String op,
      String item,
      String status,
      List<String> confirm,
      SpecChangeSetRefusalCode refused,
      String message) {
    this.index = index;
    this.op = op;
    this.item = item;
    this.status = status;
    this.confirm = confirm == null ? List.of() : List.copyOf(confirm);
    this.refused = refused;
    this.message = message;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("index", index);
    out.put("op", op);
    out.put("item", item);
    out.put("status", status);
    out.put("confirm", new ArrayList<>(confirm));
    if (refused == null) {
      out.put("refused", null);
    } else {
      Map<String, Object> r = new LinkedHashMap<>();
      r.put("code", refused.value);
      r.put("message", message);
      out.put("refused", r);
    }
    return out;
  }
}
