package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A provider of the release ({@code PRV}), {@code PRV-PROV-<n>}.
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecProvider {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The provider's name: the item's headline. */
  public final String name;
  /** Its kind, as written. */
  public final String kind;
  /** Its quest. */
  public final String quest;
  /** Its repository. */
  public final String repository;
  /** Its fork or organisation. */
  public final String forkOrOrganisation;
  /** Its spec root. */
  public final String specRoot;
  /** Its flow, as written. */
  public final String flow;

  /** A view of the given values. */
  public SpecProvider(String path, String id, String name, String kind, String quest, String repository, String forkOrOrganisation, String specRoot, String flow) {
    this.path = path;
    this.id = id;
    this.name = name;
    this.kind = kind;
    this.quest = quest;
    this.repository = repository;
    this.forkOrOrganisation = forkOrOrganisation;
    this.specRoot = specRoot;
    this.flow = flow;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("name", name);
    out.put("kind", kind);
    out.put("quest", quest);
    out.put("repository", repository);
    out.put("forkOrOrganisation", forkOrOrganisation);
    out.put("specRoot", specRoot);
    out.put("flow", flow);
    return out;
  }
}
