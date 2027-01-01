package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The delivery record of a release ({@code DLR}), written at the release. */
public final class SpecDeliveryRecord {
  /** The record's path. */
  public final String path;
  /** Whether the document holds any value under the record. */
  public final boolean present;
  /** The stages delivered. */
  public final List<String> stagesDelivered;
  /** The release change report it names. */
  public final String changeReport;
  /** The change items' deliveries. */
  public final List<SpecDeliveredItem> items;
  /** The features switched off. */
  public final List<SpecSwitchedOffFeature> switchedOff;
  /** The features' delivery status. */
  public final List<SpecFeatureStatus> featureStatus;

  /** The record of the given values; the lists are copied (unmodifiable). */
  public SpecDeliveryRecord(
      String path,
      boolean present,
      List<String> stagesDelivered,
      String changeReport,
      List<SpecDeliveredItem> items,
      List<SpecSwitchedOffFeature> switchedOff,
      List<SpecFeatureStatus> featureStatus) {
    this.path = path;
    this.present = present;
    this.stagesDelivered = List.copyOf(stagesDelivered);
    this.changeReport = changeReport;
    this.items = List.copyOf(items);
    this.switchedOff = List.copyOf(switchedOff);
    this.featureStatus = List.copyOf(featureStatus);
  }

  /** The path of the record's form. */
  public String formPath() {
    return path + "/content";
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("present", present);
    out.put("stagesDelivered", stagesDelivered);
    out.put("changeReport", changeReport);
    List<Object> i = new ArrayList<>();
    for (SpecDeliveredItem x : items) {
      i.add(x.toJson());
    }
    out.put("items", i);
    List<Object> s = new ArrayList<>();
    for (SpecSwitchedOffFeature x : switchedOff) {
      s.add(x.toJson());
    }
    out.put("switchedOff", s);
    List<Object> f = new ArrayList<>();
    for (SpecFeatureStatus x : featureStatus) {
      f.add(x.toJson());
    }
    out.put("featureStatus", f);
    return out;
  }
}
