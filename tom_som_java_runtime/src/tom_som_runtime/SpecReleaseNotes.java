package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecReleaseViews#releaseNotes} answers. */
public final class SpecReleaseNotes {
  /** The release's product; null when absent. */
  public final String product;

  /** The release's version; null when absent. */
  public final String version;

  /** The release's kind; null when absent. */
  public final String kind;

  /** The release's status; null when absent. */
  public final String status;

  /** The release's base; null when absent. */
  public final String base;

  /** The change set. */
  public final List<SpecReleaseNoteItem> items;

  /** Whether the release is released, so the delivery record counts. */
  public final boolean released;

  /** The diff summary per document; null for an initial development. */
  public final List<SpecReleaseNoteDocument> diff;

  /** Notes. */
  public SpecReleaseNotes(
      String product,
      String version,
      String kind,
      String status,
      String base,
      List<SpecReleaseNoteItem> items,
      boolean released,
      List<SpecReleaseNoteDocument> diff) {
    this.product = product;
    this.version = version;
    this.kind = kind;
    this.status = status;
    this.base = base;
    this.items = List.copyOf(items);
    this.released = released;
    this.diff = diff == null ? null : List.copyOf(diff);
  }

  /** The items delivered. */
  public List<SpecReleaseNoteItem> delivered() {
    List<SpecReleaseNoteItem> out = new ArrayList<>();
    for (SpecReleaseNoteItem i : items) {
      if (Boolean.TRUE.equals(i.delivered)) {
        out.add(i);
      }
    }
    return out;
  }

  /** The items not delivered (released only). */
  public List<SpecReleaseNoteItem> notDelivered() {
    List<SpecReleaseNoteItem> out = new ArrayList<>();
    for (SpecReleaseNoteItem i : items) {
      if (released && !Boolean.TRUE.equals(i.delivered)) {
        out.add(i);
      }
    }
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("product", product);
    out.put("version", version);
    out.put("kind", kind);
    out.put("status", status);
    out.put("base", base);
    out.put("released", released);
    List<Object> is = new ArrayList<>();
    for (SpecReleaseNoteItem i : items) {
      is.add(i.toJson());
    }
    out.put("items", is);
    List<Object> d = new ArrayList<>();
    for (SpecReleaseNoteItem i : delivered()) {
      d.add(i.id);
    }
    out.put("delivered", d);
    List<Object> nd = new ArrayList<>();
    for (SpecReleaseNoteItem i : notDelivered()) {
      nd.add(i.id);
    }
    out.put("notDelivered", nd);
    if (diff == null) {
      out.put("diff", null);
    } else {
      List<Object> ds = new ArrayList<>();
      for (SpecReleaseNoteDocument x : diff) {
        ds.add(x.toJson());
      }
      out.put("diff", ds);
    }
    return out;
  }
}
