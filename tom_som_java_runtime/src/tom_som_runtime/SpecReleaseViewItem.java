package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One item the release view judged: an item that belongs to features. */
public final class SpecReleaseViewItem {
  /** The document's name. */
  public final String document;

  /** The item's path. */
  public final String path;

  /** The item's id. */
  public final String id;

  /** The features it belongs to. */
  public final List<String> features;

  /** How it stands. */
  public final SpecReleaseViewState state;

  /** An item. */
  public SpecReleaseViewItem(
      String document, String path, String id, List<String> features, SpecReleaseViewState state) {
    this.document = document;
    this.path = path;
    this.id = id;
    this.features = List.copyOf(features);
    this.state = state;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("id", id);
    out.put("features", new ArrayList<Object>(features));
    out.put("state", state.value);
    return out;
  }
}
