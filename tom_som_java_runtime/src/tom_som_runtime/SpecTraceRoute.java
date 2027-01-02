package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One section's routing to a CodeSpecs area: its path, the area code and the area's IR document. */
public final class SpecTraceRoute {
  /** The path of the routed node. */
  public final String path;

  /** The area code. */
  public final String area;

  /** The area's IR document. */
  public final String irDocument;

  /** A route. */
  public SpecTraceRoute(String path, String area, String irDocument) {
    this.path = path;
    this.area = area;
    this.irDocument = irDocument;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("area", area);
    out.put("irDocument", irDocument);
    return out;
  }
}
