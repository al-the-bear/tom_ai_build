package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The dependency update ({@code tom_specs_release_cycles.md} §RCY-DEP-UPD; {@code tomspecs
 * :spec-dep-update}): what is to be filed for the release document {@code PRM}'s dependency
 * changes, the back-sync of the todos already filed, the double check, the planning state written
 * into the entries, and the proposals for a person ({@code spec_dep_update.dart}).
 *
 * <p>The update computes; it writes nothing but the {@code PRM}'s dependency changes, and those
 * only through {@link SpecDepUpdateResult#writeTo}. The todo side is a plan ({@link
 * SpecDepUpdatePlan}, format {@code dependency-update-plan/1.0}) the extension applies through its
 * todo writers, and its record of what it created comes back through {@link
 * #applyDependencyUpdate}.
 *
 * <p>Like {@link SpecDepCheck#checkDependencies} it reads no file: the todos are a {@link
 * SpecDepTodo} snapshot, the interface extracts and the provider releases' statuses are given by
 * the caller ({@link SpecDepUpdateOptions}), so it runs alike in every runtime. The round end reads
 * its {@link #specPlanningWrites}.
 */
public final class SpecDepUpdate {
  private SpecDepUpdate() {}

  /** The plan's format id. */
  public static final String DEP_UPDATE_PLAN_FORMAT = "dependency-update-plan";

  /** The plan's format version. */
  public static final String DEP_UPDATE_PLAN_VERSION = "1.0";

  /** The {@code $id} of the plan's JSON Schema (bundled with {@code tomspecs}). */
  public static final String DEP_UPDATE_PLAN_SCHEMA_ID =
      "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
          + "dependency-update-plan/1.0/dependency-update-plan.schema.json";

  /** The format id of the extension's record of what it created. */
  public static final String DEP_UPDATE_APPLIED_FORMAT = "dependency-update-applied";

  /** The owner's tracking flow, {@code tracking@<owner quest>}, on every filed todo. */
  public static final String DEP_TRACKING_FLOW = "tracking";

  /** The events every filed todo raises the dependency update on ({@code on_event}). */
  public static final List<Map<String, Object>> DEP_UPDATE_ON_EVENT =
      List.of(event("status"), event("flow"), event("member_added"));

  private static Map<String, Object> event(String when) {
    Map<String, Object> m = new LinkedHashMap<>();
    m.put("when", when);
    m.put("action", "dependency_update");
    return Collections.unmodifiableMap(m);
  }

  /** The media type of the release document's dependency changes (dependency change 1.2). */
  public static final String DEP_CHANGES_MEDIA_TYPE =
      "application/vnd.tom.tomspecs.dependency-changes+yaml";

  /**
   * The places of an entry the dependency update writes as planning state, never a change of the
   * specification ({@link #specPlanningWrites}).
   */
  public static final List<String> DEP_PLANNING_PLACES =
      List.of(
          "/spec/generated",
          "/spec/state",
          "/spec/plannedAvailability",
          "/spec/providerRelease",
          "/spec/providerReleaseStatus");

  /**
   * The entry states ({@code spec.state}, dependency change 1.2), in the order the update derives
   * them.
   */
  public static final List<String> DEP_ENTRY_STATES =
      List.of(
          "to-file", "filed", "accepted", "agreed", "in-work", "available", "refused", "withdrawn");

  /**
   * The entry states at which the interface is agreed: a feature needing only such entries is
   * takeable.
   */
  public static final List<String> DEP_AGREED_STATES = List.of("agreed", "in-work", "available");

  /**
   * The tracking flow's status for an entry state ({@code tracking.flow.yaml}); {@code to-file} has
   * none: nothing is filed to track.
   */
  public static final Map<String, String> DEP_TRACKING_STATUS_OF_STATE = trackingStatusOfState();

  private static Map<String, String> trackingStatusOfState() {
    Map<String, String> m = new LinkedHashMap<>();
    m.put("filed", "filed");
    m.put("accepted", "accepted");
    m.put("agreed", "accepted");
    m.put("in-work", "in-work");
    m.put("available", "delivered");
    m.put("refused", "refused");
    m.put("withdrawn", "withdrawn");
    return Collections.unmodifiableMap(m);
  }

  /** The flow statuses that refuse a filed todo. */
  public static final List<String> DEP_REFUSED_FLOW_STATUSES = List.of("refused", "rejected");

  /** The negotiation's end statuses whose interface is a proposal. */
  public static final List<String> DEP_NEGOTIATION_OUTCOMES = List.of("agreed", "modified");

  /**
   * The planning writes among {@code changes}, the changes of an embedded value of the content
   * {@code def} ({@link SpecVersionCompare#diffEmbeddedValues}): by index, the changes of every
   * entry of the dependency changes whose changes are all at or below a {@link
   * #DEP_PLANNING_PLACES} place. An entry added or removed whole, or one with any other change,
   * contributes none. Empty for any other value.
   */
  public static Set<Integer> specPlanningWrites(
      SpecEmbeddedContent def, List<SpecEmbeddedChange> changes) {
    Set<Integer> out = new LinkedHashSet<>();
    if (def == null || !DEP_CHANGES_MEDIA_TYPE.equals(def.mediaType)) {
      return out;
    }
    Map<String, List<Integer>> byEntry = new LinkedHashMap<>();
    Set<String> mixed = new LinkedHashSet<>();
    for (int i = 0; i < changes.size(); i++) {
      String key = changes.get(i).key;
      if (key == null) {
        continue;
      }
      byEntry.computeIfAbsent(key, k -> new ArrayList<>()).add(i);
      if (!atPlace(changes.get(i).pointer)) {
        mixed.add(key);
      }
    }
    for (Map.Entry<String, List<Integer>> e : byEntry.entrySet()) {
      if (!mixed.contains(e.getKey())) {
        out.addAll(e.getValue());
      }
    }
    return out;
  }

  private static boolean atPlace(String pointer) {
    for (String p : DEP_PLANNING_PLACES) {
      if (pointer.equals(p) || pointer.startsWith(p + "/")) {
        return true;
      }
    }
    return false;
  }

  /**
   * The tracking flow of a group shared by several entries, from the tracking statuses of the
   * entries its members serve: {@code withdrawn} when every entry is, {@code refused} when every
   * one left is refused, {@code delivered} when every one left has ended, {@code in-work} while one
   * is in work or delivered, {@code accepted} when one is accepted, else {@code filed}; {@code
   * null} for none (left alone).
   */
  public static String depGroupTrackingStatus(Iterable<String> statuses) {
    List<String> all = new ArrayList<>();
    for (String s : statuses) {
      all.add(s);
    }
    if (all.isEmpty()) {
      return null;
    }
    List<String> open = new ArrayList<>();
    for (String s : all) {
      if (!"withdrawn".equals(s)) {
        open.add(s);
      }
    }
    if (open.isEmpty()) {
      return "withdrawn";
    }
    boolean allRefused = true;
    boolean allEnded = true;
    boolean working = false;
    for (String s : open) {
      allRefused &= "refused".equals(s);
      allEnded &= "delivered".equals(s) || "refused".equals(s);
      working |= "in-work".equals(s) || "delivered".equals(s);
    }
    if (allRefused) {
      return "refused";
    }
    if (allEnded) {
      return "delivered";
    }
    if (working) {
      return "in-work";
    }
    if (open.contains("accepted")) {
      return "accepted";
    }
    return "filed";
  }

  private static final Pattern NOT_ID = Pattern.compile("[^a-z0-9]");
  private static final Pattern NOT_DIGIT = Pattern.compile("[^0-9]");

  /**
   * The id stem of the todos the update files for {@code release}: the product without a leading
   * {@code tom_} and without underscores, {@code dep}, and the version's digits ({@code
   * tom_uam@1.1.0} → {@code uamdep110}).
   */
  public static String depUpdateIdStem(SpecRelease release) {
    String product = release.release.product == null ? "product" : release.release.product;
    if (product.startsWith("tom_")) {
      product = product.substring(4);
    }
    product = NOT_ID.matcher(product).replaceAll("");
    String version = release.release.version == null ? "" : release.release.version;
    return product + "dep" + NOT_DIGIT.matcher(version).replaceAll("");
  }

  /**
   * Plans the dependency update of {@code release} ({@code tom_specs_release_cycles.md}
   * §RCY-DEP-BAC, §RCY-DEP-UPD) with {@code options}: {@code todos}, {@code ownerQuest}, {@code
   * prmSource}, {@code interfaceBodies}, {@code providerReleases}, {@code phaseDates} (a phase
   * number from {@code phase4}, {@code beforePhase4}; {@code beforeRelease} is 9), and the check's
   * options as {@link SpecDepCheck#checkDependencies} takes them.
   *
   * @throws SpecDepUpdateRefusal when the dependency changes do not read
   */
  public static SpecDepUpdateResult planDependencyUpdate(
      SpecRelease release, SpecDepUpdateOptions options) {
    refuseUnreadable(release);
    Update u = new Update(release, options, new LinkedHashMap<>());
    List<Map<String, Object>> entries = u.backSync();
    u.fileTodos();
    return u.finish(entries, options);
  }

  /**
   * Writes the extension's record of what it created ({@code applied}, format {@code
   * dependency-update-applied}: {@code created}, each {@code {key, entry, todo, flow?, flowStatus?,
   * status?}}) into the entries' {@code generated}, then back-syncs and re-checks as {@link
   * #planDependencyUpdate} does; the plan's {@code create} and {@code place} are then empty for
   * what was applied.
   *
   * @throws SpecDepUpdateRefusal {@code appliedInvalid} for a record of another format or naming
   *     an entry the {@code PRM} lacks, and what {@link #planDependencyUpdate} throws
   */
  public static SpecDepUpdateResult applyDependencyUpdate(
      SpecRelease release, Map<String, Object> applied, SpecDepUpdateOptions options) {
    refuseUnreadable(release);
    if (!DEP_UPDATE_APPLIED_FORMAT.equals(applied.get("format"))) {
      throw new SpecDepUpdateRefusal(
          "appliedInvalid", "the applied record is no " + DEP_UPDATE_APPLIED_FORMAT + " record");
    }
    Set<String> ids = new LinkedHashSet<>();
    for (SpecDependencyChange d : release.dependencyChanges) {
      ids.add(d.id);
    }
    Map<String, List<Map<String, Object>>> byEntry = new LinkedHashMap<>();
    Object created = applied.get("created");
    if (created instanceof List) {
      for (Object co : (List<?>) created) {
        if (!(co instanceof Map)
            || !(((Map<?, ?>) co).get("entry") instanceof String)
            || !(((Map<?, ?>) co).get("todo") instanceof String)) {
          throw new SpecDepUpdateRefusal(
              "appliedInvalid", "every created todo names its entry and its todo");
        }
        Map<?, ?> c = (Map<?, ?>) co;
        String entry = (String) c.get("entry");
        if (!ids.contains(entry)) {
          throw new SpecDepUpdateRefusal(
              "appliedInvalid",
              "the applied record names " + entry + ", which the PRM does not have");
        }
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("todo", c.get("todo"));
        for (String k : List.of("flow", "flowStatus", "status")) {
          if (c.get(k) != null) {
            item.put(k, c.get(k));
          }
        }
        byEntry.computeIfAbsent(entry, k -> new ArrayList<>()).add(item);
      }
    }
    Update u = new Update(release, options, byEntry);
    List<Map<String, Object>> entries = u.backSync();
    u.fileTodos();
    return u.finish(entries, options);
  }

  private static void refuseUnreadable(SpecRelease release) {
    String error = release.dependencyChangesError;
    if (error != null) {
      throw new SpecDepUpdateRefusal(
          error,
          "the dependency changes ("
              + release.dependencyChangesPath
              + ") do not read as YAML; nothing is written until a person repairs the block");
    }
    // A block that reads, but as no list, holds no entry the update could rewrite without losing
    // what a person wrote there.
    String path = release.dependencyChangesPath;
    String text = release.prm.content(path);
    if (text == null || text.trim().isEmpty()) {
      return;
    }
    if (release.prm.embedded(path) instanceof List) {
      return;
    }
    throw new SpecDepUpdateRefusal(
        "embeddedSchema",
        "the dependency changes ("
            + path
            + ") are no list of entries; nothing is written until a person repairs the block");
  }

  private static final Pattern PHASE_DIGIT = Pattern.compile("[1-9]");

  /** The phase number in {@code phase4}, {@code beforePhase4}; {@code beforeRelease} is 9. */
  private static Integer phaseNumber(String v) {
    if (v == null) {
      return null;
    }
    if ("beforeRelease".equals(v)) {
      return 9;
    }
    Matcher m = PHASE_DIGIT.matcher(v);
    return m.find() ? Integer.valueOf(m.group()) : null;
  }

  private static int phaseOr(String v, int otherwise) {
    Integer n = phaseNumber(v);
    return n == null ? otherwise : n;
  }

  private static final Pattern DATE = Pattern.compile("^[0-9]{4}-[0-9]{2}-[0-9]{2}$");

  private static final Pattern STAGE_ITEM = Pattern.compile("/STAGE-STAG-LST-([0-9]+)(/|$)");

  /** Whether {@code list} holds {@code v} ({@code null} never). */
  private static boolean in(List<String> list, String v) {
    return v != null && list.contains(v);
  }

  private static String text(Object v) {
    return String.valueOf(v);
  }

  private static final class Update {
    final SpecRelease r;
    final String ownerQuest;
    final String prmSource;
    final Map<String, String> bodies;
    final Map<String, String> providerReleases;
    final Map<String, String> phaseDates;
    final Map<String, List<Map<String, Object>>> applied;
    final Map<String, SpecDepTodo> byRef = new LinkedHashMap<>();
    final String stem;

    final List<Map<String, Object>> create = new ArrayList<>();
    final List<Map<String, Object>> update = new ArrayList<>();
    final List<Map<String, Object>> place = new ArrayList<>();
    final List<Map<String, Object>> messages = new ArrayList<>();
    final List<Map<String, Object>> writes = new ArrayList<>();

    /** The state each entry was derived to, by id. */
    final Map<String, String> states = new LinkedHashMap<>();

    /** The generated items each entry holds after the back-sync, by id. */
    final Map<String, List<Map<String, Object>>> generated = new LinkedHashMap<>();

    /** The todos an entry gains ({@code placeIn}) or gives up ({@code placeOut}). */
    final Map<String, List<String>> placeIn = new LinkedHashMap<>();

    final Map<String, Set<String>> placeOut = new LinkedHashMap<>();

    /** The live groups the entries list, each with the first entry listing it. */
    final Map<String, String> groupsListed = new LinkedHashMap<>();

    Update(
        SpecRelease r,
        SpecDepUpdateOptions o,
        Map<String, List<Map<String, Object>>> applied) {
      this.r = r;
      this.ownerQuest = o.ownerQuest;
      this.prmSource = o.prmSource;
      this.bodies = o.interfaceBodies;
      this.providerReleases = o.providerReleases;
      this.phaseDates = o.phaseDates;
      this.applied = applied;
      for (SpecDepTodo t : o.todos) {
        SpecDepTodo had = byRef.get(t.ref);
        if (had == null || (had.deleted && !t.deleted)) {
          byRef.put(t.ref, t);
        }
      }
      this.stem = depUpdateIdStem(r);
    }

    String prmFile() {
      return prmSource.substring(prmSource.lastIndexOf('/') + 1);
    }

    String ownerFile() {
      return "todos." + ownerQuest + ".todo.yaml";
    }

    String sourceOf(SpecDependencyChange d) {
      return "tomspecs:" + prmSource + "#" + d.id;
    }

    SpecProvider providerOf(SpecDependencyChange d) {
      for (SpecProvider p : r.providers) {
        if (Objects.equals(p.id, d.provider)) {
          return p;
        }
      }
      return null;
    }

    static boolean live(SpecDepTodo t) {
      return t != null && !t.deleted;
    }

    SpecDepTodo todoOf(Map<String, Object> item) {
      return byRef.get(text(item.get("todo")));
    }

    // --- Back-sync ---------------------------------------------------------

    /** The entries with the planning state brought in, in their order. */
    List<Map<String, Object>> backSync() {
      place();
      List<Map<String, Object>> out = new ArrayList<>();
      for (SpecDependencyChange d : r.dependencyChanges) {
        Map<String, Object> entry = copy(d.entry);
        Map<String, Object> spec =
            entry.get("spec") instanceof Map
                ? copy((Map<?, ?>) entry.get("spec"))
                : new LinkedHashMap<>();
        entry.put("spec", spec);

        Set<String> gone = placeOut.getOrDefault(d.id, Set.of());
        List<Map<String, Object>> items = new ArrayList<>();
        for (SpecGeneratedTodo g : d.generated) {
          if (g.todo == null || !gone.contains(g.todo)) {
            items.add(item(g));
          }
        }
        for (Map<String, Object> a : applied.getOrDefault(d.id, List.of())) {
          if (holds(items, a.get("todo"))) {
            continue;
          }
          items.add(copy(a));
        }
        for (String ref : placeIn.getOrDefault(d.id, List.of())) {
          if (holds(items, ref)) {
            continue;
          }
          Map<String, Object> i = new LinkedHashMap<>();
          i.put("todo", ref);
          items.add(i);
        }
        // Each item as its todo holds it now; a deleted todo keeps its item.
        for (Map<String, Object> i : items) {
          SpecDepTodo t = todoOf(i);
          if (!live(t)) {
            continue;
          }
          if (t.status != null) {
            i.put("status", t.status);
          }
          String flow = (String) i.get("flow");
          SpecDepTodoProcess p = flow == null ? null : process(t, flow);
          if (p != null && p.status != null) {
            i.put("flowStatus", p.status);
          }
        }
        // The schema's key order: todo, flow, flowStatus, status.
        for (int n = 0; n < items.size(); n++) {
          Map<String, Object> i = items.get(n);
          Map<String, Object> ordered = new LinkedHashMap<>();
          for (String k : List.of("todo", "flow", "flowStatus", "status")) {
            if (i.get(k) != null) {
              ordered.put(k, i.get(k));
            }
          }
          items.set(n, ordered);
        }
        generated.put(d.id, items);

        SpecProvider provider = providerOf(d);
        List<Map<String, Object>> work = workItems(d, items);
        String due = plannedAvailability(work);
        String providerRelease = null;
        String providerStatus = null;
        SpecDepTodo candidateTodo =
            !"candidate".equals(d.form) || work.isEmpty() ? null : todoOf(work.get(0));
        if (live(candidateTodo)) {
          String ci = candidateTodo.changeItem;
          int hash = ci == null ? -1 : ci.indexOf('#');
          if (ci != null && hash > 0) {
            providerRelease = ci.substring(0, hash);
            // A release whose PRM was not read keeps the status recorded.
            providerStatus = providerReleases.get(providerRelease);
            if (providerStatus == null && providerRelease.equals(d.providerRelease)) {
              providerStatus = d.providerReleaseStatus;
            }
          }
        }
        String state = state(d, items, work, providerStatus);
        states.put(d.id, state);

        set(d, spec, "generated", items.isEmpty() ? null : items);
        set(d, spec, "state", state);
        set(d, spec, "plannedAvailability", due != null ? due : d.plannedAvailability);
        // A deleted candidate keeps what was recorded.
        if (live(candidateTodo)) {
          set(d, spec, "providerRelease", providerRelease);
          set(d, spec, "providerReleaseStatus", providerStatus);
        }
        out.add(entry);

        trackingUpdates(d, items, state, provider);
      }
      groupTracking();
      return out;
    }

    static boolean holds(List<Map<String, Object>> items, Object todo) {
      for (Map<String, Object> i : items) {
        if (same(i.get("todo"), todo)) {
          return true;
        }
      }
      return false;
    }

    // --- Placing added members ----------------------------------------------

    static String refIn(String quest, String id) {
      return id.contains("/") ? id : quest + "/" + id;
    }

    static boolean isGroup(SpecDepTodo t, String itemStatus) {
      String s = t != null && t.status != null ? t.status : itemStatus;
      return "group".equals(s);
    }

    /** The entry whose todo {@code source} is: an entry of this {@code PRM}, else null. */
    String entryOfOwnSource(String source) {
      for (SpecDependencyChange d : r.dependencyChanges) {
        if (sourceOf(d).equals(source)) {
          return d.id;
        }
      }
      return null;
    }

    /**
     * The entry todo {@code t} serves: its {@code source}; the todo whose work filed it when that
     * is an entry's todo ({@code anchors}); the one entry its {@code blocked_by} / {@code
     * dependencies} name a todo of. Null: it cannot be attributed.
     */
    String attribute(SpecDepTodo t, Map<String, String> anchors) {
      String source = t.source;
      if (source != null && source.startsWith("tomspecs:")) {
        return entryOfOwnSource(source);
      }
      String by = t.filedByTodo == null ? null : anchors.get(refIn(t.quest(), t.filedByTodo));
      if (by != null) {
        return by;
      }
      Set<String> linked = new LinkedHashSet<>();
      List<String> links = new ArrayList<>(t.blockedBy);
      links.addAll(t.dependencies);
      for (String l : links) {
        String a = anchors.get(refIn(t.quest(), l));
        if (a != null) {
          linked.add(a);
        }
      }
      return linked.size() == 1 ? linked.iterator().next() : null;
    }

    /**
     * Attributes every todo the entries hold or their groups comprise to its own entry ({@link
     * #attribute}); a group is never attributed, and what cannot be attributed stays where it is.
     */
    void place() {
      Map<String, String> anchors = new LinkedHashMap<>();
      Map<String, String> listedIn = new LinkedHashMap<>();
      List<String> candidates = new ArrayList<>();
      for (SpecDependencyChange d : r.dependencyChanges) {
        for (SpecGeneratedTodo g : d.generated) {
          String ref = g.todo;
          if (ref == null) {
            continue;
          }
          listedIn.putIfAbsent(ref, d.id);
          SpecDepTodo t = byRef.get(ref);
          if (!live(t)) {
            continue;
          }
          if (isGroup(t, g.status)) {
            groupsListed.putIfAbsent(ref, d.id);
            for (String m : t.members) {
              addCandidate(candidates, refIn(t.quest(), m));
            }
          } else if (sourceOf(d).equals(t.source)) {
            anchors.put(ref, d.id);
          } else {
            addCandidate(candidates, ref);
          }
        }
      }
      // Attributed todos anchor the ones filed by or linked to them.
      Map<String, String> attributed = new LinkedHashMap<>();
      for (boolean changed = true; changed; ) {
        changed = false;
        for (String ref : candidates) {
          if (attributed.containsKey(ref) || anchors.containsKey(ref)) {
            continue;
          }
          SpecDepTodo t = byRef.get(ref);
          if (!live(t) || isGroup(t, null)) {
            continue;
          }
          Map<String, String> known = new LinkedHashMap<>(anchors);
          known.putAll(attributed);
          String entry = attribute(t, known);
          if (entry == null) {
            continue;
          }
          attributed.put(ref, entry);
          changed = true;
        }
      }
      for (String ref : candidates) {
        String entry = attributed.get(ref);
        String listed = listedIn.get(ref);
        if (entry == null || entry.equals(listed)) {
          continue;
        }
        if (listed != null) {
          placeOut.computeIfAbsent(listed, k -> new LinkedHashSet<>()).add(ref);
        }
        placeIn.computeIfAbsent(entry, k -> new ArrayList<>()).add(ref);
      }
    }

    static void addCandidate(List<String> candidates, String ref) {
      if (!candidates.contains(ref)) {
        candidates.add(ref);
      }
    }

    /**
     * The tracking flow of every group the entries list, derived from the entries its members serve
     * ({@link #depGroupTrackingStatus}); a group whose members serve no entry takes the entry
     * listing it.
     */
    void groupTracking() {
      for (Map.Entry<String, String> gl : groupsListed.entrySet()) {
        String ref = gl.getKey();
        String listing = gl.getValue();
        SpecDepTodo g = byRef.get(ref);
        Set<String> members = new LinkedHashSet<>();
        for (String m : g.members) {
          members.add(refIn(g.quest(), m));
        }
        List<String> entries = new ArrayList<>();
        for (Map.Entry<String, List<Map<String, Object>>> e : generated.entrySet()) {
          for (Map<String, Object> i : e.getValue()) {
            if (!same(i.get("todo"), ref) && members.contains(text(i.get("todo")))) {
              entries.add(e.getKey());
              break;
            }
          }
        }
        List<String> statuses = new ArrayList<>();
        for (String e : entries.isEmpty() ? List.of(listing) : entries) {
          String s = DEP_TRACKING_STATUS_OF_STATE.get(states.get(e));
          if (s != null) {
            statuses.add(s);
          }
        }
        String status = depGroupTrackingStatus(statuses);
        if (status == null) {
          continue;
        }
        SpecDepTodoProcess tracking = process(g, DEP_TRACKING_FLOW + "@" + ownerQuest);
        if (tracking != null && status.equals(tracking.status)) {
          continue;
        }
        Map<String, Object> fields = new LinkedHashMap<>();
        fields.put("processes", List.of(trackingProcess(status)));
        update.add(updateOf(listing, ref, g.quest(), fields));
      }
    }

    Map<String, Object> trackingProcess(String status) {
      Map<String, Object> p = new LinkedHashMap<>();
      p.put("process", DEP_TRACKING_FLOW);
      p.put("owner", ownerQuest);
      if (status != null) {
        p.put("status", status);
      }
      return p;
    }

    static Map<String, Object> updateOf(
        String entry, String todo, String quest, Map<String, Object> fields) {
      Map<String, Object> u = new LinkedHashMap<>();
      u.put("entry", entry);
      u.put("todo", todo);
      u.put("quest", quest);
      u.put("file", "todos." + quest + ".todo.yaml");
      u.put("fields", fields);
      return u;
    }

    static Map<String, Object> item(SpecGeneratedTodo g) {
      Map<String, Object> i = new LinkedHashMap<>();
      if (g.todo != null) {
        i.put("todo", g.todo);
      }
      if (g.flow != null) {
        i.put("flow", g.flow);
      }
      if (g.flowStatus != null) {
        i.put("flowStatus", g.flowStatus);
      }
      if (g.status != null) {
        i.put("status", g.status);
      }
      return i;
    }

    static SpecDepTodoProcess process(SpecDepTodo t, String flow) {
      int at = flow.indexOf('@');
      String process = at < 0 ? flow : flow.substring(0, at);
      String owner = at < 0 ? null : flow.substring(at + 1);
      SpecDepTodoProcess found = null;
      for (SpecDepTodoProcess p : t.processes) {
        String pOwner = p.owner != null ? p.owner : t.quest();
        if (process.equals(p.process) && (owner == null || pOwner.equals(owner))) {
          found = p;
        }
      }
      return found;
    }

    /**
     * The items whose todos do the work: every item but a group's for a change entry, else the
     * first that is no group (the update writes the primary todo first).
     */
    static List<Map<String, Object>> workItems(
        SpecDependencyChange d, List<Map<String, Object>> items) {
      List<Map<String, Object>> work = new ArrayList<>();
      for (Map<String, Object> i : items) {
        if (!"group".equals(i.get("status"))) {
          work.add(i);
        }
      }
      if ("change".equals(d.form) || work.isEmpty()) {
        return work;
      }
      return new ArrayList<>(List.of(work.get(0)));
    }

    /** The latest {@code due} of the live work todos, or null. */
    String plannedAvailability(List<Map<String, Object>> work) {
      String latest = null;
      for (Map<String, Object> i : work) {
        SpecDepTodo t = todoOf(i);
        String due = live(t) ? t.due : null;
        if (due == null || !DATE.matcher(due).find()) {
          continue;
        }
        if (latest == null || due.compareTo(latest) > 0) {
          latest = due;
        }
      }
      return latest;
    }

    /**
     * The entry's state ({@code tom_specs_release_cycles.md} §RCY-DEP-BAC), the first rule that
     * holds: withdrawn, to-file, the recorded state (no live work todo), refused, available,
     * in-work, agreed, accepted, filed.
     */
    String state(
        SpecDependencyChange d,
        List<Map<String, Object>> items,
        List<Map<String, Object>> work,
        String providerStatus) {
      if ("cancelled".equals(d.status)) {
        return "withdrawn";
      }
      if (items.isEmpty()) {
        return "to-file";
      }
      List<SpecDepTodo> todos = new ArrayList<>();
      for (Map<String, Object> i : work) {
        SpecDepTodo t = todoOf(i);
        if (live(t)) {
          todos.add(t);
        }
      }
      if (todos.isEmpty()) {
        return d.state != null ? d.state : "filed";
      }
      List<String> flows = new ArrayList<>();
      for (Map<String, Object> i : work) {
        if (i.get("flowStatus") != null) {
          flows.add(text(i.get("flowStatus")));
        }
      }
      boolean refused = false;
      for (SpecDepTodo t : todos) {
        refused |= "failed".equals(t.status) || "cancelled".equals(t.status);
      }
      for (String f : flows) {
        refused |= in(DEP_REFUSED_FLOW_STATUSES, f);
      }
      if (refused) {
        return "refused";
      }
      boolean candidate = "candidate".equals(d.form);
      boolean allCompleted = true;
      boolean anyStarted = false;
      for (SpecDepTodo t : todos) {
        allCompleted &= "completed".equals(t.status);
        anyStarted |= "in-progress".equals(t.status) || "completed".equals(t.status);
      }
      if (candidate ? "released".equals(providerStatus) : allCompleted) {
        return "available";
      }
      // Only a change or our fork's change is worked in the todo itself; a negotiation or a watch
      // in progress is no work on the interface.
      boolean worked = "change".equals(d.form) || "fork".equals(d.form);
      if (candidate ? "inWork".equals(providerStatus) : worked && anyStarted) {
        return "in-work";
      }
      if (candidate ? providerStatus != null : flows.contains("agreed")) {
        return "agreed";
      }
      if (flows.contains("accepted")) {
        return "accepted";
      }
      return "filed";
    }

    /** Sets {@code key} of {@code spec} to {@code value} (null removes it); records the write. */
    void set(SpecDependencyChange d, Map<String, Object> spec, String key, Object value) {
      Object old = spec.get(key);
      if (same(old, value)) {
        return;
      }
      if (value == null) {
        spec.remove(key);
      } else {
        spec.put(key, value);
      }
      Map<String, Object> w = new LinkedHashMap<>();
      w.put("entry", d.id);
      w.put("field", "spec." + key);
      w.put("old", old);
      w.put("new", value);
      writes.add(w);
    }

    /**
     * The owner's tracking flow follows the entry's state on every live todo it filed but a group;
     * a todo whose {@code source} names an earlier {@code PRM} (the entry moved here), or none when
     * {@link #place} placed it here, is pointed at this one. Nothing else of a filed todo is set.
     */
    void trackingUpdates(
        SpecDependencyChange d,
        List<Map<String, Object>> items,
        String state,
        SpecProvider provider) {
      boolean told = false;
      for (Map<String, Object> i : items) {
        String ref = text(i.get("todo"));
        SpecDepTodo t = byRef.get(ref);
        if (!live(t) || isGroup(t, null)) {
          continue;
        }
        Map<String, Object> fields = new LinkedHashMap<>();
        SpecDepTodoProcess tracking = process(t, DEP_TRACKING_FLOW + "@" + ownerQuest);
        String status = DEP_TRACKING_STATUS_OF_STATE.get(state);
        if (status != null && (tracking == null || !status.equals(tracking.status))) {
          fields.put("processes", List.of(trackingProcess(status)));
        }
        String source = sourceOf(d);
        if (!source.equals(t.source)
            && (movedHere(t.source)
                || (t.source == null && placeIn.getOrDefault(d.id, List.of()).contains(ref)))) {
          fields.put("source", source);
        }
        if (fields.isEmpty()) {
          continue;
        }
        update.add(updateOf(d.id, ref, t.quest(), fields));
        if ("withdrawn".equals(state) && !told && provider != null && provider.quest != null) {
          told = true;
          Map<String, Object> m = new LinkedHashMap<>();
          m.put("entry", d.id);
          m.put("to", "questMaster");
          m.put("quest", provider.quest);
          m.put(
              "text",
              r.label()
                  + " withdrew its dependency change "
                  + d.id
                  + " ("
                  + (d.title != null ? d.title : d.interfacePath)
                  + "); the todos filed for it are no longer needed by "
                  + r.label()
                  + ".");
          messages.add(m);
        }
      }
    }

    /**
     * Whether {@code source} names an entry in another release's {@code PRM} of the same product
     * folder: the entry moved to this {@code PRM}.
     */
    boolean movedHere(String source) {
      if (source == null || !source.startsWith("tomspecs:")) {
        return false;
      }
      int hash = source.lastIndexOf('#');
      if (hash < 0) {
        return false;
      }
      String file = source.substring("tomspecs:".length(), hash);
      String[] here = prmSource.split("/releases/", -1);
      String[] there = file.split("/releases/", -1);
      return here.length == 2
          && there.length == 2
          && here[0].equals(there[0])
          && !file.equals(prmSource);
    }

    // --- Filing ------------------------------------------------------------

    /** The plan's {@code create} and {@code place} for every entry nothing was filed for. */
    void fileTodos() {
      Map<String, String> groups = new LinkedHashMap<>(); // provider → group key or ref
      for (SpecDependencyChange d : r.dependencyChanges) {
        List<Map<String, Object>> items = generated.getOrDefault(d.id, List.of());
        if (!"cancelled".equals(d.status) && "change".equals(d.form) && !items.isEmpty()) {
          for (Map<String, Object> i : items) {
            SpecDepTodo t = todoOf(i);
            if ("group".equals(i.get("status")) && live(t)) {
              groups.putIfAbsent(d.provider == null ? "" : d.provider, text(i.get("todo")));
            }
          }
        }
      }
      for (SpecDependencyChange d : r.dependencyChanges) {
        if ("cancelled".equals(d.status)) {
          continue;
        }
        if (!generated.getOrDefault(d.id, List.of()).isEmpty()) {
          continue;
        }
        SpecProvider provider = providerOf(d);
        if (d.form == null) {
          continue;
        }
        switch (d.form) {
          case "candidate":
            candidate(d, provider);
            break;
          case "change":
            change(d, provider, groups);
            break;
          case "fork":
            fork(d);
            break;
          case "negotiation":
            negotiation(d, provider);
            break;
          case "product":
            product(d, provider);
            break;
          default:
            break;
        }
      }
    }

    static String name(SpecProvider p) {
      if (p == null) {
        return "the provider";
      }
      return p.name != null ? p.name : p.id != null ? p.id : "the provider";
    }

    /**
     * The date of {@code phase} of this release's phase plan: null for an entry a later release
     * needs, whose phases are that release's.
     */
    String dueOf(SpecDependencyChange d, String phase) {
      if (d.neededByOtherRelease(r.release.version)) {
        return null;
      }
      Integer n = phaseNumber(phase);
      return n == null ? null : phaseDates.get("phase" + n);
    }

    /** The options of one filed todo. */
    static final class TodoOptions {
      List<Map<String, Object>> flows = List.of();
      boolean body;
      boolean userAction;
      String due;
      Map<String, Object> remind;
      List<Map<String, Object>> reminders;
      String group;
      String category;
      boolean optional;
      boolean primary;
    }

    static Map<String, Object> flow(String process, String owner) {
      Map<String, Object> f = new LinkedHashMap<>();
      f.put("process", process);
      if (owner != null) {
        f.put("owner", owner);
      }
      return f;
    }

    static Map<String, Object> rule(String rule) {
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("rule", rule);
      return m;
    }

    Map<String, Object> todo(SpecDependencyChange d, String role, String title, TodoOptions o) {
      String b = o.body ? bodies.get(d.id) : null;
      Map<String, Object> t = new LinkedHashMap<>();
      t.put("key", d.id + "/" + role);
      t.put("entry", d.id);
      t.put("role", role);
      t.put("quest", ownerQuest);
      t.put("file", ownerFile());
      t.put("stem", stem);
      t.put("title", title);
      if (d.entry.get("description") instanceof String) {
        t.put("description", d.entry.get("description"));
      }
      if (b != null) {
        t.put("body", b);
        t.put("body_type", SpecDepCheck.DEP_FRAGMENT_MEDIA_TYPE);
      }
      t.put("source", sourceOf(d));
      if (o.category != null) {
        t.put("category", o.category);
      }
      if (o.userAction) {
        t.put("user_action", true);
      }
      if (o.due != null) {
        t.put("due", o.due);
      }
      if (o.remind != null) {
        t.put("remind", o.remind);
      }
      if (o.reminders != null) {
        t.put("reminders", o.reminders);
      }
      if (o.group != null) {
        t.put("group", o.group);
      }
      if (o.optional) {
        t.put("optional", true);
      }
      if (o.primary) {
        t.put("primary", true);
      }
      List<Object> processes = new ArrayList<>();
      processes.add(trackingProcess(null));
      processes.addAll(o.flows);
      t.put("processes", processes);
      t.put("on_event", DEP_UPDATE_ON_EVENT);
      return t;
    }

    String titleOf(SpecDependencyChange d) {
      return d.title != null ? d.title : d.id;
    }

    void candidate(SpecDependencyChange d, SpecProvider p) {
      String quest = p == null ? null : p.quest;
      String flow = p != null && p.flow != null ? p.flow : "candidate";
      TodoOptions o = new TodoOptions();
      o.body = true;
      o.category = "A";
      o.due = dueOf(d, d.byContract);
      o.primary = true;
      o.flows = List.of(flow(flow, quest));
      Map<String, Object> todo = todo(d, "candidate", titleOf(d), o);
      create.add(todo);
      Map<String, Object> pl = new LinkedHashMap<>();
      pl.put("entry", d.id);
      pl.put("kind", "candidatesGroup");
      pl.put("target", todo.get("key"));
      pl.put("quest", quest);
      pl.put("file", quest == null ? null : "todos." + quest + ".todo.yaml");
      pl.put("provider", d.provider);
      pl.put(
          "detail",
          "a reference todo to the candidate in the candidates group of "
              + name(p)
              + ", through its candidates write path");
      place.add(pl);
    }

    @SuppressWarnings("unchecked")
    void change(SpecDependencyChange d, SpecProvider p, Map<String, String> groups) {
      String key = d.provider == null ? "" : d.provider;
      String group = groups.get(key);
      if (group == null) {
        group = "group/" + key;
        groups.put(key, group);
        // By position, then in written order (a stable sort).
        List<SpecSyncPoint> points = new ArrayList<>();
        for (SpecSyncPoint s : r.syncPoints) {
          if (Objects.equals(s.partnerProduct, d.provider)) {
            points.add(s);
          }
        }
        points.sort((a, b) -> Integer.compare(phaseOr(a.position, 9), phaseOr(b.position, 9)));
        Map<String, Object> g = new LinkedHashMap<>();
        g.put("key", group);
        g.put("entry", d.id);
        g.put("role", "group");
        g.put("quest", ownerQuest);
        g.put("file", ownerFile());
        g.put("stem", stem);
        g.put("title", "Dependency changes of " + r.label() + " at " + name(p));
        g.put("status", "group");
        g.put("source", sourceOf(d));
        g.put("members", new ArrayList<String>());
        List<Map<String, Object>> phases = new ArrayList<>();
        for (SpecSyncPoint s : points) {
          Map<String, Object> ph = new LinkedHashMap<>();
          ph.put("moment", s.id);
          ph.put("position", s.position);
          ph.put("members", new ArrayList<String>());
          phases.add(ph);
        }
        g.put("phases", phases);
        g.put("processes", List.of(trackingProcess(null)));
        g.put("on_event", DEP_UPDATE_ON_EVENT);
        create.add(g);
        String quest = p == null ? null : p.quest;
        Map<String, Object> pl = new LinkedHashMap<>();
        pl.put("entry", d.id);
        pl.put("kind", "questMaster");
        pl.put("target", group);
        pl.put("quest", quest);
        pl.put("file", quest == null ? null : "todos." + quest + ".todo.yaml");
        pl.put("provider", d.provider);
        pl.put(
            "detail",
            "a reference todo to the group in the quest of "
                + name(p)
                + ", delivered as a request to its quest master, who places it in its own lane");
        place.add(pl);
      }
      TodoOptions o = new TodoOptions();
      o.body = true;
      o.group = group;
      o.due = dueOf(d, d.byImplementation);
      o.primary = true;
      o.flows = p != null && p.flow != null ? List.of(flow(p.flow, p.quest)) : List.of();
      Map<String, Object> member = todo(d, "change", titleOf(d), o);
      create.add(member);
      String memberKey = text(member.get("key"));
      for (Map<String, Object> c : create) {
        if (!group.equals(c.get("key"))) {
          continue;
        }
        ((List<String>) c.get("members")).add(memberKey);
        List<Map<String, Object>> phases = (List<Map<String, Object>>) c.get("phases");
        if (phases.isEmpty()) {
          continue;
        }
        int contract = phaseOr(d.byContract, 4);
        Map<String, Object> at = phases.get(phases.size() - 1);
        for (Map<String, Object> ph : phases) {
          if (phaseOr((String) ph.get("position"), 9) >= contract) {
            at = ph;
            break;
          }
        }
        ((List<String>) at.get("members")).add(memberKey);
      }
    }

    void fork(SpecDependencyChange d) {
      String title = titleOf(d);
      String due = dueOf(d, d.byImplementation);
      TodoOptions change = new TodoOptions();
      change.body = true;
      change.primary = true;
      change.due = due;
      create.add(todo(d, "change", title, change));
      TodoOptions pr = new TodoOptions();
      pr.userAction = true;
      pr.flows = List.of(flow("pull-request", ownerQuest));
      create.add(todo(d, "pullRequest", "File the pull request upstream: " + title, pr));
      TodoOptions recheck = new TodoOptions();
      recheck.due = due;
      if (due != null) {
        Map<String, Object> before = new LinkedHashMap<>();
        before.put("before", "P7D");
        before.put("time", "09:00");
        recheck.reminders = List.of(before);
      } else {
        recheck.remind = rule("weekly");
      }
      create.add(todo(d, "recheck", "Re-check what upstream did: " + title, recheck));
    }

    void negotiation(SpecDependencyChange d, SpecProvider p) {
      TodoOptions o = new TodoOptions();
      o.body = true;
      o.userAction = true;
      o.primary = true;
      o.due = dueOf(d, d.byContract);
      o.flows = List.of(flow("negotiation", ownerQuest));
      create.add(todo(d, "negotiation", "Negotiate with " + name(p) + ": " + titleOf(d), o));
    }

    void product(SpecDependencyChange d, SpecProvider p) {
      TodoOptions watch = new TodoOptions();
      watch.primary = true;
      watch.remind = rule("monthly");
      create.add(
          todo(d, "watch", "Watch the releases of " + name(p) + ": " + titleOf(d), watch));
      TodoOptions request = new TodoOptions();
      request.body = true;
      request.userAction = true;
      request.optional = true;
      create.add(todo(d, "request", "Ask " + name(p) + ": " + titleOf(d), request));
    }

    // --- The check, the proposals, the derived ------------------------------

    SpecDepUpdateResult finish(List<Map<String, Object>> entries, SpecDepUpdateOptions o) {
      SpecRelease after = writes.isEmpty() ? r : reread(entries);
      SpecDepCheckResult check =
          SpecDepCheck.checkDependencies(
              after,
              new SpecDepCheckOptions(
                  new ArrayList<>(byRef.values()),
                  o.unreadable,
                  o.otherReleases,
                  o.excusedEntries,
                  o.gate,
                  prmFile(),
                  o.integrationAt));
      SpecDepUpdatePlan plan =
          new SpecDepUpdatePlan(
              r.label(),
              prmSource,
              ownerQuest,
              stem,
              create,
              update,
              place,
              proposals(check),
              messages,
              derived(),
              writes,
              check);
      return new SpecDepUpdateResult(plan, entries, r.dependencyChangesPath);
    }

    /** The release with {@code entries} written into a copy of its {@code PRM}. */
    SpecRelease reread(List<Map<String, Object>> entries) {
      SpecDocument prm = SpecChangeWriter.copy(r.prm);
      prm.setEmbedded(r.dependencyChangesPath, entries, r.set.model);
      List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
      for (String n : r.set.names()) {
        docs.add(
            new AbstractMap.SimpleImmutableEntry<>(n, n.equals(r.prmName) ? prm : r.set.get(n)));
      }
      return SpecRelease.read(new SpecDocumentSet(r.set.model, docs));
    }

    /** The live group the entries list that comprises {@code todo}, or null. */
    String groupOf(String todo) {
      for (String ref : groupsListed.keySet()) {
        SpecDepTodo g = byRef.get(ref);
        for (String m : g.members) {
          if (refIn(g.quest(), m).equals(todo)) {
            return ref;
          }
        }
      }
      return null;
    }

    List<Map<String, Object>> proposals(SpecDepCheckResult check) {
      List<Map<String, Object>> out = new ArrayList<>();
      for (SpecDepCheckFinding f : check.findings) {
        SpecDepTodo t = f.todo == null ? null : byRef.get(f.todo);
        Map<String, Object> p = new LinkedHashMap<>();
        switch (f.code) {
          case DEP_BODY_DRIFT:
            {
              String ours = bodies.get(f.entry);
              boolean negotiation = false;
              if (t != null) {
                for (SpecDepTodoProcess x : t.processes) {
                  negotiation |=
                      "negotiation".equals(x.process) && in(DEP_NEGOTIATION_OUTCOMES, x.status);
                }
              }
              SpecDepProposalKind kind =
                  "ours".equals(f.side)
                      ? SpecDepProposalKind.BODY_REFRESH
                      : negotiation
                          ? SpecDepProposalKind.NEGOTIATION_OUTCOME
                          : SpecDepProposalKind.INTERFACE_CHANGED;
              p.put("kind", kind.value);
              p.put("entry", f.entry);
              p.put("todo", f.todo);
              p.put("concerns", "text");
              p.put("side", f.side);
              p.put("ours", ours);
              p.put("theirs", t == null ? null : t.body);
              p.put(
                  "options",
                  kind == SpecDepProposalKind.BODY_REFRESH
                      ? List.of("send", "keep")
                      : List.of("adopt", "keep"));
              p.put("detail", f.detail);
              out.add(p);
              break;
            }
          case DEP_ADDED_TODO:
            p.put("kind", SpecDepProposalKind.MEMBER_ADDED.value);
            p.put("entry", f.entry);
            p.put("todo", f.todo);
            p.put("group", groupOf(f.todo));
            p.put("concerns", "todo");
            p.put("ours", null);
            p.put("theirs", f.todo);
            p.put("options", List.of("newEntry", "addToEntry", "ignore"));
            p.put("detail", f.detail);
            out.add(p);
            break;
          case DEP_REF_DELETED:
            p.put("kind", SpecDepProposalKind.TODO_DELETED.value);
            p.put("entry", f.entry);
            p.put("todo", f.todo);
            p.put("concerns", "todo");
            p.put("ours", f.todo);
            p.put("theirs", null);
            p.put("options", List.of("refile", "markRefused"));
            p.put("detail", f.detail);
            out.add(p);
            break;
          default:
            break;
        }
      }
      return out;
    }

    boolean agreed(String entry) {
      return in(DEP_AGREED_STATES, states.get(entry));
    }

    static void addOnce(Map<String, List<String>> m, String key, String v) {
      List<String> l = m.computeIfAbsent(key, k -> new ArrayList<>());
      if (!l.contains(v)) {
        l.add(v);
      }
    }

    /**
     * The features the entries are needed by, each takeable when every entry it needs is agreed
     * ({@code waitingFor} the others); the stages, each ready when every feature of it is takeable
     * and every entry it needs directly is agreed (a stage's {@code includedFeatures} read from the
     * Blueprint). Withdrawn entries need nothing.
     */
    Map<String, Object> derived() {
      List<SpecDependencyChange> active = new ArrayList<>();
      for (SpecDependencyChange d : r.dependencyChanges) {
        if (!"withdrawn".equals(states.get(d.id))) {
          active.add(d);
        }
      }
      Map<String, List<String>> itemFeatures = new LinkedHashMap<>();
      for (SpecChangeItem i : r.changeItems) {
        if (!in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status)) {
          itemFeatures.put(i.id, i.features);
        }
      }
      Map<String, List<String>> needs = new LinkedHashMap<>();
      for (SpecDependencyChange d : active) {
        for (String f : d.neededByFeatures) {
          addOnce(needs, f, d.id);
        }
        for (String c : d.neededByChangeItems) {
          String local = c.contains("#") ? c.substring(c.lastIndexOf('#') + 1) : c;
          for (String f : itemFeatures.getOrDefault(local, List.of())) {
            addOnce(needs, f, d.id);
          }
        }
      }
      for (List<String> fs : itemFeatures.values()) {
        for (String f : fs) {
          needs.computeIfAbsent(f, k -> new ArrayList<>());
        }
      }
      List<String> featureIds = new ArrayList<>(needs.keySet());
      Collections.sort(featureIds);
      List<Object> features = new ArrayList<>();
      Set<String> takeable = new LinkedHashSet<>();
      for (String f : featureIds) {
        List<String> es = needs.get(f);
        List<String> waiting = new ArrayList<>();
        for (String e : es) {
          if (!agreed(e)) {
            waiting.add(e);
          }
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("feature", f);
        m.put("takeable", waiting.isEmpty());
        m.put("entries", es);
        m.put("waitingFor", waiting);
        features.add(m);
        if (waiting.isEmpty()) {
          takeable.add(f);
        }
      }

      Map<String, List<String>> stageFeatures = new LinkedHashMap<>();
      Map<String, List<String>> stageEntries = new LinkedHashMap<>();
      for (SpecChangeItem i : r.changeItems) {
        if (in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status)) {
          continue;
        }
        for (String s : i.stages) {
          stageFeatures.computeIfAbsent(s, k -> new ArrayList<>());
          for (String f : i.features) {
            addOnce(stageFeatures, s, f);
          }
        }
      }
      SpecDocument bp = r.blueprint();
      if (bp != null) {
        for (String form : bp.formPaths()) {
          Matcher m = STAGE_ITEM.matcher(form);
          if (!m.find()) {
            continue;
          }
          String item = form.substring(0, m.end() - (m.group(2).isEmpty() ? 0 : 1));
          String id = bp.itemSectionId(item);
          if (id == null) {
            id = "STAGE-STAG-" + m.group(1);
          }
          String included = bp.formField(form, "includedFeatures");
          if (included == null) {
            continue;
          }
          for (String f : SpecRelease.splitReleaseList(included)) {
            addOnce(stageFeatures, id, f);
          }
        }
      }
      for (SpecDependencyChange d : active) {
        for (String s : d.neededByStages) {
          addOnce(stageEntries, s, d.id);
          stageFeatures.computeIfAbsent(s, k -> new ArrayList<>());
        }
      }
      List<String> stageIds = new ArrayList<>(stageFeatures.keySet());
      Collections.sort(stageIds);
      List<Object> stages = new ArrayList<>();
      for (String s : stageIds) {
        List<String> fs = stageFeatures.get(s);
        Collections.sort(fs);
        List<String> es = stageEntries.getOrDefault(s, List.of());
        List<String> waiting = new ArrayList<>();
        for (String f : fs) {
          if (!takeable.contains(f) && needs.containsKey(f)) {
            waiting.add(f);
          }
        }
        for (String e : es) {
          if (!agreed(e)) {
            waiting.add(e);
          }
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("stage", s);
        m.put("ready", waiting.isEmpty());
        m.put("features", fs);
        m.put("waitingFor", waiting);
        stages.add(m);
      }
      Map<String, Object> out = new LinkedHashMap<>();
      out.put("features", features);
      out.put("stages", stages);
      return out;
    }
  }

  private static Map<String, Object> copy(Map<?, ?> m) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (Map.Entry<?, ?> e : m.entrySet()) {
      out.put(String.valueOf(e.getKey()), copyValue(e.getValue()));
    }
    return out;
  }

  private static Object copyValue(Object v) {
    if (v instanceof Map) {
      return copy((Map<?, ?>) v);
    }
    if (v instanceof List) {
      List<Object> out = new ArrayList<>();
      for (Object x : (List<?>) v) {
        out.add(copyValue(x));
      }
      return out;
    }
    return v;
  }

  private static boolean same(Object a, Object b) {
    if (a instanceof Map && b instanceof Map) {
      Map<?, ?> x = (Map<?, ?>) a;
      Map<?, ?> y = (Map<?, ?>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (Map.Entry<?, ?> e : x.entrySet()) {
        if (!y.containsKey(e.getKey()) || !same(e.getValue(), y.get(e.getKey()))) {
          return false;
        }
      }
      return true;
    }
    if (a instanceof List && b instanceof List) {
      List<?> x = (List<?>) a;
      List<?> y = (List<?>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (int i = 0; i < x.size(); i++) {
        if (!same(x.get(i), y.get(i))) {
          return false;
        }
      }
      return true;
    }
    return a == null ? b == null : a.equals(b);
  }
}
