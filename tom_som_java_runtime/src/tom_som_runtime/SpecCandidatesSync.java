package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Pattern;

/**
 * The specification's open scope in the candidates group ({@code tom_specs_release_cycles.md}
 * §RCY-CAN-PRO; {@code tomspecs :spec-candidates-sync}): the plan that keeps a product's
 * candidates group level with the Solution Blueprint's deferred features and the features of its
 * stage plan that are not delivered yet ({@code spec_candidates_sync.dart}; the conformance tier
 * {@code candidates_sync_cases.json} holds the runtimes to one outcome).
 *
 * <p>The sync computes; it writes nothing. The plan ({@link SpecCandidatesSyncPlan}, format
 * {@code candidates-sync-plan/1.0}) is applied by the extension through its todo writers ({@code
 * tomAi_syncSpecTodos}).
 *
 * <ul>
 *   <li><b>What becomes a candidate:</b> every deferred feature ({@code DFSCP}), and every feature
 *       of the stage plan ({@code FPE} with a target stage) whose target stage no released {@code
 *       PRM} delivered, that no released {@code PRM} delivered and that no release in work has in
 *       its scope: its delivery record lists the feature with another status than {@code Not in
 *       this release}.
 *   <li><b>A deferred feature that is a feature of the register</b> (its {@code feature} names it)
 *       is no candidate of its own while the feature is one: the feature's candidate carries the
 *       deferred item's text; delivered or in a release in work, it follows the feature. Linked to
 *       a feature outside the stage plan, it stays a candidate.
 *   <li><b>Groups:</b> one group per stage holding its features, one group for all deferred
 *       features, both inside the product's candidates group.
 *   <li><b>One way for the content:</b> a changed feature updates its candidate's title and
 *       description. A candidate with {@code change_item}, or inside a group with one, is taken
 *       and never touched.
 *   <li><b>Removed or delivered:</b> the candidate is cancelled with a note, never deleted.
 *   <li><b>Blocked:</b> the dependency changes of the product's releases (the {@code PRM}s'
 *       {@code DEPCH} entries, a withdrawn release's left out) that name a feature in {@code
 *       neededBy.features}, its target stage in {@code neededBy.stages} or a deferred item in
 *       {@code neededBy.deferred} block its candidate: the entry's generated todos ({@code
 *       generated}) that are still open go into {@code blocked_by}; an entry that names it but has
 *       no generated todo yet is the finding {@code unfiledDependency}.
 * </ul>
 */
public final class SpecCandidatesSync {
  private SpecCandidatesSync() {}

  /** The plan's format id. */
  public static final String CANDIDATES_SYNC_PLAN_FORMAT = "candidates-sync-plan";

  /** The plan's format version. */
  public static final String CANDIDATES_SYNC_PLAN_VERSION = "1.0";

  /** The {@code $id} of the plan's JSON Schema (bundled with {@code tomspecs}). */
  public static final String CANDIDATES_SYNC_PLAN_SCHEMA_ID =
      "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
          + "candidates-sync-plan/1.0/candidates-sync-plan.schema.json";

  /** The candidate flow every synced candidate runs, {@code candidate@<product>}. */
  public static final String CANDIDATE_FLOW = "candidate";

  /** The candidate flow's status a synced candidate is written at. */
  public static final String CANDIDATE_FLOW_ACCEPTED = "accepted";

  /** The category of a synced candidate: a planned or deferred feature. */
  public static final String CANDIDATE_CATEGORY_FEATURE = "C";

  /** The todo statuses at which a candidate is no longer the sync's to manage. */
  public static final List<String> CANDIDATE_CLOSED_STATUSES = List.of("cancelled", "completed");

  private static final String FEATURE = "FPE";
  private static final String STAGE = "STAGE";
  private static final String DEFERRED = "DFSCP";
  private static final Pattern LIST_ITEM_SEGMENT = Pattern.compile("-LST-[0-9]+$");
  private static final Pattern DEP_ENTRY = Pattern.compile("^DEP-[1-9][0-9]*$");

  /**
   * The id stem of the candidates the sync files for {@code product}: the product without a
   * leading {@code tom_} and without other characters than letters and digits, then {@code cand}
   * ({@code tom_uam} → {@code uamcand}).
   */
  public static String candidatesSyncIdStem(String product) {
    String p = product;
    if (p.startsWith("tom_")) {
      p = p.substring(4);
    }
    return p.replaceAll("[^a-z0-9]", "") + "cand";
  }

  /** The file synced candidates and their groups are created in. */
  public static String candidatesFileOf(String quest) {
    return "candidates." + quest + ".todo.yaml";
  }

  /** Plans the sync of the product's candidates group with {@code blueprint}. */
  public static SpecCandidatesSyncPlan planCandidatesSync(
      SpecDocument blueprint, SpecModel model, SpecCandidatesSyncOptions options) {
    return new Sync(blueprint, model, options).run();
  }

  private static final class Item {
    final String kind;
    final String id;
    final String path;
    final String listId;

    Item(String kind, String id, String path, String listId) {
      this.kind = kind;
      this.id = id;
      this.path = path;
      this.listId = listId;
    }
  }

  /**
   * A dependency change that needs a candidate: the entry as the findings name it ({@code
   * <product>@<version>#DEP-<n>}) and the todos filed for it.
   */
  private static final class Need {
    final String label;
    final List<String> todos;

    Need(String label, List<String> todos) {
      this.label = label;
      this.todos = todos;
    }
  }

  /** The needs of {@code a} then {@code b}, each label once, in the order found. */
  private static List<Need> merged(List<Need> a, List<Need> b) {
    List<Need> out = new ArrayList<>();
    Set<String> seen = new HashSet<>();
    for (List<Need> l : List.of(a, b)) {
      for (Need n : l) {
        if (seen.add(n.label)) {
          out.add(n);
        }
      }
    }
    return out;
  }

  /** A wanted candidate; compared by identity. */
  private static final class Wanted {
    final String kind;
    final String id;
    final String title;
    final String description;
    final String group;
    /** The dependency changes that need it, in the order found. */
    final List<Need> dependencies;

    Wanted(
        String kind,
        String id,
        String title,
        String description,
        String group,
        List<Need> dependencies) {
      this.kind = kind;
      this.id = id;
      this.title = title;
      this.description = description;
      this.group = group;
      this.dependencies = dependencies;
    }
  }

  private static final class Sync {
    final SpecDocument doc;
    final SpecModel model;
    final String quest;
    final String product;
    final String bp;
    final List<SpecRelease> releases;
    final List<SpecDepTodo> todos;
    final String file;
    final String stem;
    final Map<String, SpecDepTodo> byRef = new HashMap<>();
    final Map<String, String> parentOf = new HashMap<>();
    final List<Map<String, Object>> ensureGroups = new ArrayList<>();
    final List<Map<String, Object>> create = new ArrayList<>();
    final List<Map<String, Object>> update = new ArrayList<>();
    final List<Map<String, Object>> move = new ArrayList<>();
    final List<Map<String, Object>> cancel = new ArrayList<>();
    final List<Map<String, Object>> findings = new ArrayList<>();

    Sync(SpecDocument doc, SpecModel model, SpecCandidatesSyncOptions o) {
      this.doc = doc;
      this.model = model;
      this.quest = o.quest;
      this.product = o.product;
      this.bp = o.blueprintSource;
      this.releases = o.releases;
      this.todos = o.todos;
      this.file = candidatesFileOf(quest);
      this.stem = candidatesSyncIdStem(product);
    }

    String source(String id) {
      return "tomspecs:" + bp + "#" + id;
    }

    private static boolean closed(String status) {
      return CANDIDATE_CLOSED_STATUSES.contains(status == null ? "" : status);
    }

    private final class Found {
      final SpecDepTodo live;
      final boolean taken;

      Found(SpecDepTodo live, boolean taken) {
        this.live = live;
        this.taken = taken;
      }
    }

    SpecCandidatesSyncPlan run() {
      for (SpecDepTodo t : todos) {
        byRef.put(t.ref, t);
      }
      for (SpecDepTodo t : todos) {
        if (t.deleted) {
          continue;
        }
        for (String member : t.members) {
          parentOf.putIfAbsent(memberRef(t, member), t.ref);
        }
      }

      // --- The Blueprint.
      List<Item> items = items();
      List<Item> stages = new ArrayList<>();
      List<Item> features = new ArrayList<>();
      List<Item> deferred = new ArrayList<>();
      for (Item i : items) {
        if (i.kind.equals(STAGE)) {
          stages.add(i);
        } else if (i.kind.equals(FEATURE)) {
          features.add(i);
        } else if (i.kind.equals(DEFERRED)) {
          deferred.add(i);
        }
      }
      Set<String> stageIds = new HashSet<>();
      for (Item s : stages) {
        stageIds.add(s.id);
      }

      // --- What the released releases delivered.
      List<String> used = new ArrayList<>();
      Map<String, String> deliveredStages = new HashMap<>();
      Map<String, String> deliveredFeatures = new HashMap<>();
      for (SpecRelease r : releases) {
        if (!"released".equals(r.release.status) || !Objects.equals(r.release.product, product)) {
          continue;
        }
        String label = r.label();
        used.add(label);
        for (String s : r.deliveryRecord.stagesDelivered) {
          deliveredStages.putIfAbsent(s, label);
        }
        for (SpecFeatureStatus f : r.deliveryRecord.featureStatus) {
          if (f.feature != null
              && f.status != null
              && f.status.toLowerCase(Locale.ROOT).equals("delivered")) {
            deliveredFeatures.putIfAbsent(f.feature, label);
          }
        }
        Set<String> deliveredItems = new HashSet<>();
        for (SpecDeliveredItem i : r.deliveryRecord.items) {
          if (Boolean.TRUE.equals(i.delivered) && i.changeItem != null) {
            deliveredItems.add(i.changeItem);
          }
        }
        for (SpecChangeItem i : r.changeItems) {
          if (!"delivered".equals(i.status) && !deliveredItems.contains(i.id)) {
            continue;
          }
          for (String f : i.features) {
            deliveredFeatures.putIfAbsent(f, label);
          }
        }
      }
      // What a release in work has in its scope: every feature its delivery record lists with
      // another status than `Not in this release`.
      Map<String, String> inWorkFeatures = new HashMap<>();
      for (SpecRelease r : releases) {
        if (!"inWork".equals(r.release.status) || !Objects.equals(r.release.product, product)) {
          continue;
        }
        for (SpecFeatureStatus f : r.deliveryRecord.featureStatus) {
          String status =
              (f.status == null ? "" : f.status).toLowerCase(Locale.ROOT).replaceAll("[^a-z]", "");
          if (f.feature != null && !status.isEmpty() && !status.equals("notinthisrelease")) {
            inWorkFeatures.putIfAbsent(f.feature, r.label());
          }
        }
      }

      // --- The dependency changes of the product's releases, by what they name in `neededBy`.
      Map<String, List<Need>> needsFeature = new HashMap<>();
      Map<String, List<Need>> needsStage = new HashMap<>();
      Map<String, List<Need>> needsDeferred = new HashMap<>();
      for (SpecRelease r : releases) {
        if ("withdrawn".equals(r.release.status) || !Objects.equals(r.release.product, product)) {
          continue;
        }
        for (SpecDependencyChange d : r.dependencyChanges) {
          List<String> filed = new ArrayList<>();
          for (SpecGeneratedTodo g : d.generated) {
            if (g.todo != null) {
              filed.add(g.todo);
            }
          }
          Need n = new Need(r.label() + "#" + d.id, filed);
          for (String f : d.neededByFeatures) {
            needsFeature.computeIfAbsent(f, k -> new ArrayList<>()).add(n);
          }
          for (String st : d.neededByStages) {
            needsStage.computeIfAbsent(st, k -> new ArrayList<>()).add(n);
          }
          for (String x : d.neededByDeferred) {
            needsDeferred.computeIfAbsent(x, k -> new ArrayList<>()).add(n);
          }
        }
      }

      // --- The candidates the specification asks for, and why the others are not.
      List<Wanted> wanted = new ArrayList<>();
      Map<String, String> notWanted = new HashMap<>();
      Map<String, String> stageTitles = new HashMap<>();
      Map<String, String> includedIn = new HashMap<>();
      for (Item s : stages) {
        stageTitles.put(s.id, firstNonNull(doc.headline(s.path), field(s.path, "name"), s.id));
        for (String f : SpecRelease.splitReleaseList(field(s.path, "includedFeatures"))) {
          includedIn.putIfAbsent(f, s.id);
        }
      }
      for (Item f : features) {
        String target = field(f.path, "targetStage");
        if (target == null) {
          target = includedIn.get(f.id);
        }
        if (target == null) {
          notWanted.put(f.id, "it is no longer in the stage plan");
          continue;
        }
        String stageDelivered = deliveredStages.get(target);
        String featureDelivered = deliveredFeatures.get(f.id);
        if (featureDelivered != null || stageDelivered != null) {
          String by = featureDelivered != null ? featureDelivered : stageDelivered;
          notWanted.put(f.id, "it was delivered by " + by);
          continue;
        }
        String inWork = inWorkFeatures.get(f.id);
        if (inWork != null) {
          notWanted.put(f.id, "it is in the scope of " + inWork + ", in work");
          continue;
        }
        if (!stageIds.contains(target)) {
          finding(
              "unknownStage",
              "the target stage " + target + " names no stage of the stage plan",
              f.id,
              null);
        }
        wanted.add(
            new Wanted(
                "feature",
                f.id,
                firstNonNull(doc.headline(f.path), field(f.path, "name"), f.id),
                field(f.path, "featureDescription"),
                "stage/" + target,
                merged(
                    needsFeature.getOrDefault(f.id, List.of()),
                    needsStage.getOrDefault(target, List.of()))));
      }
      Set<String> featureIds = new HashSet<>();
      for (Item f : features) {
        featureIds.add(f.id);
      }
      for (Item d : deferred) {
        String delivered = deliveredFeatures.get(d.id);
        if (delivered != null) {
          notWanted.put(d.id, "it was delivered by " + delivered);
          continue;
        }
        String text = field(d.path, "itemDescription");
        String linked = field(d.path, "feature");
        if (linked != null && !featureIds.contains(linked)) {
          finding(
              "unknownFeature",
              "the deferred item names " + linked + ", no feature of the register",
              d.id,
              null);
        } else if (linked != null) {
          int i = -1;
          for (int k = 0; k < wanted.size(); k++) {
            if (wanted.get(k).id.equals(linked)) {
              i = k;
              break;
            }
          }
          if (i >= 0) {
            // One candidate: the feature's, carrying the deferred item.
            Wanted w = wanted.get(i);
            String deferredText = deferredDescription(d.path, text);
            List<String> parts = new ArrayList<>();
            if (w.description != null) {
              parts.add(w.description);
            }
            if (deferredText != null) {
              parts.add("Deferred item " + d.id + ": " + deferredText);
            }
            List<Need> deps =
                merged(w.dependencies, needsDeferred.getOrDefault(d.id, List.of()));
            wanted.set(
                i, new Wanted(w.kind, w.id, w.title, String.join("\n\n", parts), w.group, deps));
            notWanted.put(d.id, "it is the feature " + linked + ", whose candidate it is");
            continue;
          }
          String why = notWanted.get(linked);
          if (why != null && !why.startsWith("it is no longer")) {
            notWanted.put(d.id, "it is the feature " + linked + ": " + why);
            continue;
          }
        }
        String title = doc.headline(d.path);
        if (title == null && text != null) {
          title = text.split("\n", -1)[0].trim();
        }
        if (title == null) {
          title = d.id;
        }
        wanted.add(
            new Wanted(
                "deferred",
                d.id,
                title,
                deferredDescription(d.path, text),
                "deferred",
                needsDeferred.getOrDefault(d.id, List.of())));
      }
      String deferredListId = deferred.isEmpty() ? null : deferred.get(0).listId;

      // --- The todos the sync owns: this product's, filed from a Blueprint.
      Map<String, List<SpecDepTodo>> owned = new LinkedHashMap<>();
      for (SpecDepTodo t : todos) {
        if (t.deleted || !t.quest().equals(quest) || !Objects.equals(t.product, product)) {
          continue;
        }
        String id = fragmentOf(t.source);
        if (id == null) {
          continue;
        }
        owned.computeIfAbsent(id, k -> new ArrayList<>()).add(t);
      }
      for (List<SpecDepTodo> l : owned.values()) {
        l.sort((a, b) -> a.ref.compareTo(b.ref));
      }

      String candidatesGroup = null;
      List<SpecDepTodo> sorted = new ArrayList<>(todos);
      sorted.sort((a, b) -> a.ref.compareTo(b.ref));
      for (SpecDepTodo t : sorted) {
        if (t.deleted || !"candidates".equals(t.groupKind) || !Objects.equals(t.product, product)) {
          continue;
        }
        if (closed(t.status)) {
          continue;
        }
        candidatesGroup = t.ref;
        break;
      }

      // --- The groups.
      Map<String, String> groupRefs = new HashMap<>();
      List<String> groupsNeeded = new ArrayList<>();
      Map<Wanted, SpecDepTodo> managed = new LinkedHashMap<>();
      for (Wanted w : wanted) {
        Found f = find(owned, w.id);
        if (f.taken) {
          continue;
        }
        managed.put(w, f.live);
        if (!groupsNeeded.contains(w.group)) {
          groupsNeeded.add(w.group);
        }
      }
      String candidatesKey = candidatesGroup != null ? candidatesGroup : "candidates";
      if (candidatesGroup == null && !managed.isEmpty()) {
        Map<String, Object> g = new LinkedHashMap<>();
        g.put("key", "candidates");
        g.put("kind", "candidates");
        g.put("quest", quest);
        g.put("file", file);
        g.put("stem", stem);
        g.put("title", "Candidates of " + product);
        g.put("product", product);
        ensureGroups.add(g);
      }
      List<String> orderedGroups = new ArrayList<>();
      for (Item s : stages) {
        if (groupsNeeded.contains("stage/" + s.id)) {
          orderedGroups.add("stage/" + s.id);
        }
      }
      for (String g : groupsNeeded) {
        if (g.startsWith("stage/") && !stageIds.contains(g.substring(6))) {
          orderedGroups.add(g);
        }
      }
      if (groupsNeeded.contains("deferred")) {
        orderedGroups.add("deferred");
      }
      for (String key : orderedGroups) {
        boolean isDeferred = key.equals("deferred");
        String id = isDeferred ? deferredListId : key.substring(6);
        String title =
            isDeferred
                ? "Deferred features"
                : "Stage " + (stageTitles.containsKey(id) ? stageTitles.get(id) : id);
        String description =
            isDeferred
                ? "The deferred features of the Solution Blueprint."
                : "The open features of stage " + id + " of the Solution Blueprint.";
        SpecDepTodo live = find(owned, id).live;
        if (live != null) {
          groupRefs.put(key, live.ref);
          Map<String, Object> fields = new LinkedHashMap<>();
          fields.put("title", title);
          fields.put("description", description);
          fields.put("source", source(id));
          updateTodo(live, fields, id);
          if (!Objects.equals(parentOf.get(live.ref), candidatesGroup)) {
            moveTodo(live, candidatesKey, id);
          }
          continue;
        }
        groupRefs.put(key, key);
        Map<String, Object> g = new LinkedHashMap<>();
        g.put("key", key);
        g.put("kind", isDeferred ? "deferred" : "stage");
        g.put("quest", quest);
        g.put("file", file);
        g.put("stem", stem);
        g.put("title", title);
        g.put("description", description);
        g.put("source", source(id));
        g.put("product", product);
        g.put("group", candidatesKey);
        ensureGroups.add(g);
      }

      // --- The candidates.
      for (Map.Entry<Wanted, SpecDepTodo> e : managed.entrySet()) {
        Wanted w = e.getKey();
        SpecDepTodo live = e.getValue();
        List<String> blockers = blockers(w);
        String group = groupRefs.get(w.group);
        if (live == null) {
          Map<String, Object> c = new LinkedHashMap<>();
          c.put("key", w.kind + "/" + w.id);
          c.put("kind", w.kind);
          c.put("item", w.id);
          c.put("quest", quest);
          c.put("file", file);
          c.put("stem", stem);
          c.put("title", w.title);
          if (w.description != null) {
            c.put("description", w.description);
          }
          c.put("source", source(w.id));
          c.put("product", product);
          c.put("category", CANDIDATE_CATEGORY_FEATURE);
          c.put("group", group);
          c.put("status", blockers.isEmpty() ? "not-started" : "blocked");
          if (!blockers.isEmpty()) {
            c.put("blocked_by", new ArrayList<Object>(blockers));
          }
          Map<String, Object> process = new LinkedHashMap<>();
          process.put("process", CANDIDATE_FLOW);
          process.put("owner", product);
          process.put("status", CANDIDATE_FLOW_ACCEPTED);
          List<Object> processes = new ArrayList<>();
          processes.add(process);
          c.put("processes", processes);
          create.add(c);
          continue;
        }
        Map<String, Object> fields = new LinkedHashMap<>();
        fields.put("title", w.title);
        fields.put("description", w.description);
        fields.put("source", source(w.id));
        List<String> had = new ArrayList<>();
        for (String b : live.blockedBy) {
          had.add(local(b));
        }
        had.sort(null);
        if (!had.equals(blockers)) {
          fields.put("blocked_by", new ArrayList<Object>(blockers));
        }
        if (!blockers.isEmpty() && "not-started".equals(live.status)) {
          fields.put("status", "blocked");
        } else if (blockers.isEmpty() && "blocked".equals(live.status)) {
          fields.put("status", "not-started");
        }
        updateTodo(live, fields, w.id);
        if (!Objects.equals(parentOf.get(live.ref), group)) {
          moveTodo(live, group, w.id);
        }
      }

      // --- What the specification no longer asks for.
      Set<String> wantedIds = new HashSet<>();
      for (Wanted w : managed.keySet()) {
        wantedIds.add(w.id);
      }
      for (String g : orderedGroups) {
        wantedIds.add(g.equals("deferred") ? deferredListId : g.substring(6));
      }
      Set<String> cancelled = new HashSet<>();
      List<SpecDepTodo> leftOver = new ArrayList<>();
      for (Map.Entry<String, List<SpecDepTodo>> e : owned.entrySet()) {
        String id = e.getKey();
        if (wantedIds.contains(id)) {
          continue;
        }
        for (SpecDepTodo t : e.getValue()) {
          if (isTaken(t) || closed(t.status)) {
            continue;
          }
          if ("group".equals(t.status)) {
            leftOver.add(t);
            continue;
          }
          cancelled.add(t.ref);
          String why = notWanted.get(id);
          Map<String, Object> x = new LinkedHashMap<>();
          x.put("todo", t.ref);
          x.put("quest", quest);
          x.put("file", t.file != null ? t.file : file);
          x.put("source", t.source);
          x.put("kind", "candidate");
          x.put("item", id);
          x.put(
              "note",
              why != null
                  ? "Cancelled by the candidates sync: " + why + "."
                  : "Cancelled by the candidates sync: it was removed from the specification.");
          cancel.add(x);
        }
      }
      for (SpecDepTodo g : leftOver) {
        boolean open = false;
        for (String member : g.members) {
          String m = memberRef(g, member);
          if (cancelled.contains(m)) {
            continue;
          }
          boolean moved = false;
          for (Map<String, Object> x : move) {
            if (m.equals(x.get("todo"))) {
              moved = true;
              break;
            }
          }
          if (moved) {
            continue;
          }
          SpecDepTodo t = byRef.get(m);
          if (t != null && !t.deleted && !closed(t.status)) {
            open = true;
            break;
          }
        }
        if (open) {
          continue;
        }
        String id = fragmentOf(g.source);
        Map<String, Object> x = new LinkedHashMap<>();
        x.put("todo", g.ref);
        x.put("quest", quest);
        x.put("file", g.file != null ? g.file : file);
        x.put("source", g.source);
        x.put("kind", "group");
        x.put("item", id);
        x.put("note", "Cancelled by the candidates sync: no open feature of " + id + " is left.");
        cancel.add(x);
      }

      java.util.Comparator<Map<String, Object>> byTodo =
          (a, b) -> String.valueOf(a.get("todo")).compareTo(String.valueOf(b.get("todo")));
      update.sort(byTodo);
      move.sort(byTodo);
      cancel.sort(byTodo);
      return new SpecCandidatesSyncPlan(
          quest,
          product,
          bp,
          stem,
          candidatesGroup,
          used,
          ensureGroups,
          create,
          update,
          move,
          cancel,
          findings);
    }

    /** The live candidate of {@code id}, and whether one of its todos is taken or completed. */
    private Found find(Map<String, List<SpecDepTodo>> owned, String id) {
      SpecDepTodo live = null;
      boolean taken = false;
      for (SpecDepTodo t : owned.getOrDefault(id, List.of())) {
        if ("cancelled".equals(t.status)) {
          continue;
        }
        if (isTaken(t) || "completed".equals(t.status)) {
          taken = true;
          continue;
        }
        if (live == null) {
          live = t;
        } else {
          finding(
              "duplicateCandidate",
              t.ref
                  + " is a second candidate of "
                  + id
                  + " beside "
                  + live.ref
                  + "; only "
                  + live.ref
                  + " is kept level",
              id,
              t.ref);
        }
      }
      return new Found(taken ? null : live, taken);
    }

    /** The feature register, stage plan and deferred list of the Blueprint root, in order. */
    private List<Item> items() {
      SpecReflection refl = new SpecReflection(model);
      List<Item> out = new ArrayList<>();
      for (String listPath : new TreeSet<>(doc.listPaths())) {
        // The Blueprint's own lists; a file holding another root too (a detail document's copy)
        // never doubles a feature.
        if (!listPath.startsWith(SpecRelease.BLUEPRINT_ROOT_SECTION_ID + "/")) {
          continue;
        }
        SpecResolution res = refl.resolve(listPath);
        SpecField field = res == null ? null : res.field;
        List<String> listItems = doc.listItems(listPath);
        String listId = listPath.substring(listPath.lastIndexOf('/') + 1);
        for (int i = 0; i < listItems.size(); i++) {
          SpecResolution ir = refl.resolve(listItems.get(i));
          String kind = ir == null || ir.targetClass == null ? null : ir.targetClass.sectionId;
          if (!FEATURE.equals(kind) && !STAGE.equals(kind) && !DEFERRED.equals(kind)) {
            continue;
          }
          String id =
              SpecSectionId.effectiveListItemSectionId(
                  doc.itemSectionId(listItems.get(i)),
                  field == null ? null : field.sectionIdPattern,
                  i + 1,
                  field == null ? listId : field.name);
          out.add(new Item(kind, id, listItems.get(i), listId));
        }
      }
      return out;
    }

    /** The first non-empty value of the form field {@code name} in a form of the item. */
    private String field(String item, String name) {
      TreeSet<String> forms = new TreeSet<>();
      for (String f : doc.formPaths()) {
        if (!f.startsWith(item + "/")) {
          continue;
        }
        boolean inItem = false;
        for (String s : f.substring(item.length() + 1).split("/", -1)) {
          if (LIST_ITEM_SEGMENT.matcher(s).find()) {
            inItem = true;
            break;
          }
        }
        if (!inItem) {
          forms.add(f);
        }
      }
      for (String f : forms) {
        String v = doc.formField(f, name);
        if (v != null) {
          v = v.trim();
          if (!v.isEmpty()) {
            return v;
          }
        }
      }
      return null;
    }

    private String deferredDescription(String path, String text) {
      List<String> lines = new ArrayList<>();
      if (text != null) {
        lines.add(text);
      }
      String phase = field(path, "targetPhase");
      if (phase != null) {
        lines.add("Target phase: " + phase);
      }
      String reason = field(path, "deferralReason");
      if (reason != null) {
        lines.add("Deferral reason: " + reason);
      }
      return lines.isEmpty() ? null : String.join("\n\n", lines);
    }

    /**
     * The open generated todos of the dependency changes that need {@code w}, as {@code
     * blocked_by} names them; an entry no todo was filed for yet is a finding. A generated todo
     * the snapshot does not hold blocks nothing (the dependency check reports it).
     */
    private List<String> blockers(Wanted w) {
      TreeSet<String> out = new TreeSet<>();
      for (Need dep : w.dependencies) {
        if (dep.todos.isEmpty()) {
          finding(
              "unfiledDependency",
              "the dependency change " + dep.label + " has no generated todo yet",
              w.id,
              null);
          continue;
        }
        for (String ref : dep.todos) {
          SpecDepTodo t = byRef.get(ref);
          if (t == null || t.deleted || closed(t.status)) {
            continue;
          }
          out.add(local(t.ref));
        }
      }
      return new ArrayList<>(out);
    }

    private String local(String ref) {
      return ref.startsWith(quest + "/") ? ref.substring(quest.length() + 1) : ref;
    }

    private boolean isTaken(SpecDepTodo t) {
      Set<String> seen = new HashSet<>();
      SpecDepTodo at = t;
      while (at != null && seen.add(at.ref)) {
        if (at.changeItem != null) {
          return true;
        }
        String parent = parentOf.get(at.ref);
        at = parent == null ? null : byRef.get(parent);
      }
      return false;
    }

    private static String fragmentOf(String source) {
      if (source == null || !source.startsWith("tomspecs:")) {
        return null;
      }
      int hash = source.lastIndexOf('#');
      if (hash < 0) {
        return null;
      }
      String id = source.substring(hash + 1);
      return id.isEmpty() || DEP_ENTRY.matcher(id).matches() ? null : id;
    }

    private void updateTodo(SpecDepTodo t, Map<String, Object> wantedFields, String id) {
      Map<String, Object> changed = new LinkedHashMap<>();
      for (Map.Entry<String, Object> e : wantedFields.entrySet()) {
        String key = e.getKey();
        Object value = e.getValue();
        String had;
        switch (key) {
          case "title":
            had = t.title;
            break;
          case "description":
            had = t.description;
            break;
          case "source":
            had = t.source;
            break;
          case "status":
            had = t.status;
            break;
          default:
            had = null;
        }
        if (key.equals("blocked_by") || key.equals("status") || !Objects.equals(had, value)) {
          changed.put(key, value);
        }
      }
      if (changed.isEmpty()) {
        return;
      }
      Map<String, Object> u = new LinkedHashMap<>();
      u.put("todo", t.ref);
      u.put("quest", quest);
      u.put("file", t.file != null ? t.file : file);
      u.put("source", source(id));
      u.put("item", id);
      u.put("fields", changed);
      update.add(u);
    }

    private void moveTodo(SpecDepTodo t, String to, String id) {
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("todo", t.ref);
      m.put("quest", quest);
      m.put("file", t.file != null ? t.file : file);
      m.put("source", source(id));
      m.put("item", id);
      m.put("from", parentOf.get(t.ref));
      m.put("to", to);
      move.add(m);
    }

    private void finding(String code, String detail, String item, String todo) {
      Map<String, Object> f = new LinkedHashMap<>();
      f.put("code", code);
      if (item != null) {
        f.put("item", item);
      }
      if (todo != null) {
        f.put("todo", todo);
      }
      f.put("detail", detail);
      if (findings.contains(f)) {
        return;
      }
      findings.add(f);
    }
  }

  /**
   * A member {@code m} of the group {@code g} as {@code <quest>/<id>}: a todo file names a member
   * of the group's own quest by its id alone.
   */
  private static String memberRef(SpecDepTodo g, String m) {
    return m.contains("/") ? m : g.quest() + "/" + m;
  }

  private static String firstNonNull(String a, String b, String c) {
    return a != null ? a : b != null ? b : c;
  }
}
