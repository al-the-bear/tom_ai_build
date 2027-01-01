package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The {@code REL} part of a release document: the release it records. Every
 * value as written ({@code kind} {@code minor}, {@code status} {@code inWork},
 * dates as their text), {@code null} when absent.
 */
public final class SpecReleasePart {
  /** The path of the part's form ({@code PRM/release/content}). */
  public final String path;
  /** The product. */
  public final String product;
  /** The version, {@code major.minor.patch}. */
  public final String version;
  /** The release kind ({@link SpecReleaseChecks#RELEASE_KINDS}). */
  public final String kind;
  /** The release line ({@code 1.x}). */
  public final String line;
  /** The release folder's path (the form's {@code path} field). */
  public final String releasePath;
  /** The release status ({@code planned}, {@code inWork}, {@code released}, ...). */
  public final String status;
  /** The base release's version. */
  public final String base;
  /** The planned start date. */
  public final String plannedStart;
  /** The actual start date. */
  public final String actualStart;
  /** The planned release date. */
  public final String plannedRelease;
  /** The actual release date. */
  public final String actualRelease;
  /** The release tag. */
  public final String tag;
  /** The date of the next review. */
  public final String nextReview;
  /** The releases of other lines taken in. */
  public final List<SpecTakenInRelease> takenIn;
  /** The releases whose change items this release replays. */
  public final List<SpecReplayedRelease> replays;
  /** The releases of other lines this release owes a replay of. */
  public final List<SpecOwedReplay> owedReplays;

  /** The part of the given values; the lists are copied (unmodifiable). */
  public SpecReleasePart(
      String path,
      String product,
      String version,
      String kind,
      String line,
      String releasePath,
      String status,
      String base,
      String plannedStart,
      String actualStart,
      String plannedRelease,
      String actualRelease,
      String tag,
      String nextReview,
      List<SpecTakenInRelease> takenIn,
      List<SpecReplayedRelease> replays,
      List<SpecOwedReplay> owedReplays) {
    this.path = path;
    this.product = product;
    this.version = version;
    this.kind = kind;
    this.line = line;
    this.releasePath = releasePath;
    this.status = status;
    this.base = base;
    this.plannedStart = plannedStart;
    this.actualStart = actualStart;
    this.plannedRelease = plannedRelease;
    this.actualRelease = actualRelease;
    this.tag = tag;
    this.nextReview = nextReview;
    this.takenIn = List.copyOf(takenIn);
    this.replays = List.copyOf(replays);
    this.owedReplays = List.copyOf(owedReplays);
  }

  /** The canonical JSON form (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("product", product);
    out.put("version", version);
    out.put("kind", kind);
    out.put("line", line);
    out.put("releasePath", releasePath);
    out.put("status", status);
    out.put("base", base);
    out.put("plannedStart", plannedStart);
    out.put("actualStart", actualStart);
    out.put("plannedRelease", plannedRelease);
    out.put("actualRelease", actualRelease);
    out.put("tag", tag);
    out.put("nextReview", nextReview);
    List<Object> t = new ArrayList<>();
    for (SpecTakenInRelease x : takenIn) {
      t.add(x.toJson());
    }
    out.put("takenIn", t);
    List<Object> r = new ArrayList<>();
    for (SpecReplayedRelease x : replays) {
      r.add(x.toJson());
    }
    out.put("replays", r);
    List<Object> o = new ArrayList<>();
    for (SpecOwedReplay x : owedReplays) {
      o.add(x.toJson());
    }
    out.put("owedReplays", o);
    return out;
  }
}
