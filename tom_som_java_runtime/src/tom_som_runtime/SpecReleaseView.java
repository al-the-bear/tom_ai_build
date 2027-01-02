package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecReleaseViews#releaseView} answers. */
public final class SpecReleaseView {
  /** The features the release delivers, sorted. */
  public final List<String> features;

  /** The features deferred, sorted. */
  public final List<String> deferred;

  /** What is done with the others. */
  public final SpecReleaseViewLater later;

  /** The path the view is restricted to, null when none. */
  public final String path;

  /** Every item judged, by document then path. */
  public final List<SpecReleaseViewItem> items;

  /** The filtered documents, by name. */
  public final Map<String, SpecDocument> documents;

  /** A view. */
  public SpecReleaseView(
      List<String> features,
      List<String> deferred,
      SpecReleaseViewLater later,
      String path,
      List<SpecReleaseViewItem> items,
      Map<String, SpecDocument> documents) {
    this.features = List.copyOf(features);
    this.deferred = List.copyOf(deferred);
    this.later = later;
    this.path = path;
    this.items = List.copyOf(items);
    this.documents = documents;
  }

  /** The canonical JSON form (the documents' values are not part of it). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("features", new ArrayList<Object>(features));
    out.put("deferred", new ArrayList<Object>(deferred));
    out.put("later", later.value);
    out.put("path", path);
    List<Object> is = new ArrayList<>();
    for (SpecReleaseViewItem i : items) {
      is.add(i.toJson());
    }
    out.put("items", is);
    return out;
  }
}
