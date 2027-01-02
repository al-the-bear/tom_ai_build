package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The dependency double check ({@code tom_specs_release_cycles.md}, the dependency changes; {@code
 * tomspecs :spec-dep-check}): the two records of every dependency change and every change item —
 * the release document {@code PRM} and the todo files — compared, read-only. A port of the Dart
 * runtime's {@code spec_dep_check.dart}; the conformance tier {@code dep_check_cases.json} holds
 * the two to one outcome.
 *
 * <p>The {@code PRM} side is a {@link SpecRelease}; the todo side is a neutral snapshot, {@link
 * SpecDepTodo}, which the caller reads from the todo files, so the check itself reads no file. The
 * integration specification ({@code IIS}) and the Blueprint are read from the release's set when it
 * holds them; without the {@code IIS} the drift and the missing-dependency checks do not run.
 */
public final class SpecDepCheck {
  private SpecDepCheck() {}

  /** The media type of an interface extract (SOM §12.9). */
  public static final String DEP_FRAGMENT_MEDIA_TYPE =
      "application/vnd.tom.tomspecs.fragment+yaml";

  /** The flow statuses of a filed todo at which the interface is agreed. */
  public static final List<String> DEP_AGREED_FLOW_STATUSES = List.of("agreed", "accepted");

  /** The todo statuses of an open todo. */
  public static final List<String> OPEN_TODO_STATUSES =
      List.of(
          "not-started",
          "in-progress",
          "blocked",
          "decision-needed",
          "failed",
          "waiting-for-repeat",
          "group");

  private static final Pattern GATE = Pattern.compile("^G([0-8])(?:\\.([12]))?$");
  private static final Pattern PHASE_DIGIT = Pattern.compile("[1-8]");

  /**
   * The phase number a gate is followed by: {@code G<n>.1} stays in phase {@code n}, {@code G<n>}
   * and {@code G<n>.2} lead to {@code n + 1}; {@code GS}, {@code GE}, {@code GR} lead past every
   * phase (9). {@code null} for anything else.
   */
  public static Integer phaseAfterGate(String gate) {
    String g = gate.trim().toUpperCase(java.util.Locale.ROOT);
    if (g.equals("GS") || g.equals("GE") || g.equals("GR")) {
      return 9;
    }
    Matcher m = GATE.matcher(g);
    if (!m.matches()) {
      return null;
    }
    int n = Integer.parseInt(m.group(1));
    return "1".equals(m.group(2)) ? n : n + 1;
  }

  private static int phaseNumber(String phase, int fallback) {
    if (phase == null) {
      return fallback;
    }
    Matcher m = PHASE_DIGIT.matcher(phase);
    return m.find() ? Integer.parseInt(m.group()) : fallback;
  }

  /** Runs the double check of {@code release} against {@code options.todos}. */
  public static SpecDepCheckResult checkDependencies(
      SpecRelease release, SpecDepCheckOptions options) {
    return new Run(release, options).run();
  }

  private static boolean in(List<String> values, String v) {
    return v != null && values.contains(v);
  }

  private static String local(String c) {
    int hash = c.lastIndexOf('#');
    return hash < 0 ? c : c.substring(hash + 1);
  }

  private static final class Run {
    private final SpecRelease r;
    private final SpecDepCheckOptions o;
    private final Map<String, SpecDepTodo> byRef = new LinkedHashMap<>();
    private final SpecDocument iis;
    private final SomMetaTree tree;
    private final List<SpecDepCheckFinding> out = new ArrayList<>();

    Run(SpecRelease r, SpecDepCheckOptions o) {
      this.r = r;
      this.o = o;
      for (SpecDepTodo t : o.todos) {
        // A live record wins over an archived or deleted one of the same id.
        SpecDepTodo had = byRef.get(t.ref);
        if (had == null || (had.deleted && !t.deleted)) {
          byRef.put(t.ref, t);
        }
      }
      String iisName = r.set.nameOf("IIS");
      this.iis = iisName == null ? null : r.set.get(iisName);
      this.tree =
          iis == null ? null : SomMetaBridge.buildSomMetaTree(model(), r.set.rootOf(iisName));
    }

    private SpecModel model() {
      return r.set.model;
    }

    private void add(
        SpecDepCheckCode code, String detail, String entry, String item, String todo, String side) {
      out.add(new SpecDepCheckFinding(code, detail, entry, item, todo, side));
    }

    private SpecDepTodo todo(String ref) {
      return byRef.get(ref == null ? "" : ref);
    }

    private static boolean live(SpecDepTodo t) {
      return t != null && !t.deleted;
    }

    SpecDepCheckResult run() {
      for (String f : o.unreadable) {
        add(
            SpecDepCheckCode.TODO_FILE_UNREADABLE,
            "the todo file " + f + " does not parse; its todos are not checked",
            null,
            null,
            f,
            null);
      }
      entries();
      orphans();
      addedMembers();
      missing();
      changeItems();
      return new SpecDepCheckResult(out);
    }

    // --- Dependency changes -------------------------------------------------

    private String entryOfSource(String source, SpecRelease of) {
      SpecRelease rel = of == null ? r : of;
      if (source == null || !source.startsWith("tomspecs:")) {
        return null;
      }
      int hash = source.lastIndexOf('#');
      if (hash < 0) {
        return null;
      }
      String file = source.substring("tomspecs:".length(), hash);
      String version = rel.release.version == null ? "" : rel.release.version;
      String name = rel == r ? o.prmFile : null;
      boolean inRelease =
          file.contains("/releases/" + version + "/")
              || file.startsWith("releases/" + version + "/");
      String last = file.substring(file.lastIndexOf('/') + 1);
      boolean named = name == null ? file.endsWith(".prm.tomspecs.yaml") : last.equals(name);
      return inRelease && named ? source.substring(hash + 1) : null;
    }

    private void entries() {
      for (SpecDependencyChange d : r.dependencyChanges) {
        if ("cancelled".equals(d.status)) {
          continue;
        }
        List<SpecGeneratedTodo> resolving = new ArrayList<>();
        for (SpecGeneratedTodo g : d.generated) {
          if (live(todo(g.todo))) {
            resolving.add(g);
          }
        }
        for (SpecGeneratedTodo g : d.generated) {
          SpecDepTodo t = todo(g.todo);
          if (t != null && t.deleted) {
            add(
                SpecDepCheckCode.DEP_REF_DELETED,
                "the generated todo " + g.todo + " resolves to a deleted record",
                d.id,
                null,
                g.todo,
                null);
          }
        }
        if (resolving.isEmpty() && !o.excusedEntries.contains(d.id)) {
          List<String> names = new ArrayList<>();
          for (SpecGeneratedTodo g : d.generated) {
            names.add(String.valueOf(g.todo));
          }
          add(
              SpecDepCheckCode.DEP_NOT_FILED,
              d.generated.isEmpty()
                  ? "no todo was filed for the dependency change"
                  : "none of its generated todos ("
                      + String.join(", ", names)
                      + ") resolves to a live record",
              d.id,
              null,
              null,
              null);
        }
        for (SpecGeneratedTodo g : resolving) {
          SpecDepTodo t = todo(g.todo);
          state(d, g, t);
          drift(d, t);
        }
        // An entry a later release needs is filed now and checked like the
        // others, but neither needed by nor counted for this release's gate.
        if (d.neededByOtherRelease(r.release.version)) {
          continue;
        }
        needed(d);
        available(d);
      }
    }

    private void state(SpecDependencyChange d, SpecGeneratedTodo g, SpecDepTodo t) {
      String own = entryOfSource(t.source, null);
      if (!d.id.equals(own) && !sharedAccepted(d, t)) {
        add(
            SpecDepCheckCode.DEP_STATE_MISMATCH,
            t.source == null
                ? "the todo carries no source back to the entry"
                : "the todo's source "
                    + t.source
                    + " names another entry, and no release of the product has that entry for the"
                    + " same interface",
            d.id,
            null,
            t.ref,
            null);
      }
      if (g.status != null && !g.status.equals(t.status)) {
        add(
            SpecDepCheckCode.DEP_STATE_MISMATCH,
            "the entry records the status "
                + g.status
                + ", the todo is "
                + (t.status == null ? "(none)" : t.status),
            d.id,
            null,
            t.ref,
            null);
      }
      if (g.flow != null) {
        int at = g.flow.indexOf('@');
        String process = at < 0 ? g.flow : g.flow.substring(0, at);
        String owner = at < 0 ? null : g.flow.substring(at + 1);
        SpecDepTodoProcess entry = null;
        for (SpecDepTodoProcess p : t.processes) {
          String pOwner = p.owner == null ? t.quest() : p.owner;
          if (p.process.equals(process) && (owner == null || pOwner.equals(owner))) {
            entry = p;
          }
        }
        if (entry == null) {
          add(
              SpecDepCheckCode.DEP_STATE_MISMATCH,
              "the entry records the flow " + g.flow + ", the todo does not run it",
              d.id,
              null,
              t.ref,
              null);
        } else if (g.flowStatus != null && !g.flowStatus.equals(entry.status)) {
          add(
              SpecDepCheckCode.DEP_STATE_MISMATCH,
              "the entry records the flow status "
                  + g.flowStatus
                  + ", the todo's "
                  + g.flow
                  + " is "
                  + (entry.status == null ? "(none)" : entry.status),
              d.id,
              null,
              t.ref,
              null);
        }
      }
    }

    private boolean sharedAccepted(SpecDependencyChange d, SpecDepTodo t) {
      for (SpecRelease other : o.otherReleases) {
        String id = entryOfSource(t.source, other);
        if (id == null) {
          continue;
        }
        for (SpecDependencyChange od : other.dependencyChanges) {
          if (od.id.equals(id) && java.util.Objects.equals(od.interfacePath, d.interfacePath)) {
            return driftOf(d, t) == null;
          }
        }
      }
      return false;
    }

    /**
     * Whether the section at {@code path} differs between {@code a} and {@code b}: the semantic
     * diff (inline marks read accepted) restricted to {@code path}. Two documents that do not form
     * a set differ.
     */
    private boolean differs(SpecDocument a, SpecDocument b, String path) {
      Map<String, SpecDocument> from = new LinkedHashMap<>();
      from.put("integration", a);
      Map<String, SpecDocument> to = new LinkedHashMap<>();
      to.put("integration", b);
      try {
        return !SpecDiff.specDiff(model(), from, to, "from", "to", SpecDiffMarks.ACCEPT, path, null)
            .isEmpty();
      } catch (SpecDiffRefusal e) {
        return true;
      }
    }

    /** {@code null} when the body agrees with the section, else {side, detail}. */
    private String[] driftOf(SpecDependencyChange d, SpecDepTodo t) {
      if (iis == null || t.body == null || !DEP_FRAGMENT_MEDIA_TYPE.equals(t.bodyType)) {
        return null;
      }
      SpecDocument body;
      Map<String, String> header;
      // The interface's own fragment: the first document of the body; the fragments of other
      // documents after it hold referenced entries only.
      String own = SpecSyncCheck.extractBodyDocuments(t.body).get(0);
      try {
        body = SpecDocumentYaml.decode(own, tree).document;
        header = header(own);
      } catch (RuntimeException e) {
        return new String[] {
          "unknown", "the body is no interface extract that reads: " + e.getMessage()
        };
      }
      String path = header.get("path");
      if (path == null) {
        path = d.interfacePath == null ? "" : d.interfacePath;
      }
      // A body taken before extracts kept the items ahead of a kept one holds
      // the interface's item at an earlier position: placed back by its id.
      SpecSyncCheck.alignExtract(model(), body, iis, path);
      if (!differs(body, iis, path)) {
        return null;
      }
      String commit = header.get("commit");
      SpecDocument at = commit == null ? null : o.integrationAt.get(commit);
      if (at == null) {
        return new String[] {
          "unknown",
          "the body differs from "
              + d.interfacePath
              + "; the section at the extract's commit "
              + (commit == null ? "(none)" : commit)
              + " was not given, so the side is unknown"
        };
      }
      boolean ours = differs(at, iis, path);
      boolean theirs = differs(at, body, path);
      String side = ours && theirs ? "both" : ours ? "ours" : "theirs";
      String detail;
      if (side.equals("ours")) {
        detail =
            d.interfacePath
                + " changed since the extract was taken; the body is to be refreshed (sent to the"
                + " provider as a proposal)";
      } else if (side.equals("theirs")) {
        detail = "the provider edited the body: a proposal for our interface";
      } else {
        detail = "both " + d.interfacePath + " and the body changed since the extract was taken";
      }
      return new String[] {side, detail};
    }

    private void drift(SpecDependencyChange d, SpecDepTodo t) {
      String[] drift = driftOf(d, t);
      if (drift == null) {
        return;
      }
      add(SpecDepCheckCode.DEP_BODY_DRIFT, drift[1], d.id, null, t.ref, drift[0]);
    }

    private boolean itemNeeds(String ref) {
      SpecChangeItem i = r.item(local(ref));
      return i != null && !in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status);
    }

    private void needed(SpecDependencyChange d) {
      Set<String> features = new LinkedHashSet<>();
      for (SpecChangeItem i : r.changeItems) {
        if (!in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status)) {
          features.addAll(i.features);
        }
      }
      SpecDocument bp = r.blueprint();
      Map<String, Set<String>> bpIds =
          bp == null ? null : SpecReleaseChecks.releaseRegistryIds(model(), List.of(bp));
      boolean needed = false;
      for (String c : d.neededByChangeItems) {
        needed = needed || itemNeeds(c);
      }
      for (String f : d.neededByFeatures) {
        needed =
            needed
                || features.contains(f)
                || (bpIds != null && bpIds.containsKey("FPE") && bpIds.get("FPE").contains(f));
      }
      for (String s : d.neededByStages) {
        needed =
            needed
                || bpIds == null
                || (bpIds.containsKey("STAGE") && bpIds.get("STAGE").contains(s));
      }
      for (String x : d.neededByDeferred) {
        needed =
            needed
                || bpIds == null
                || (bpIds.containsKey("DFSCP") && bpIds.get("DFSCP").contains(x));
      }
      if (!needed) {
        add(
            SpecDepCheckCode.DEP_UNNEEDED,
            "no change item, feature, stage or deferred item needs the dependency change any more",
            d.id,
            null,
            null,
            null);
      }
    }

    private boolean isAvailable(SpecDependencyChange d) {
      return SpecReleaseChecks.dependencyChangeAvailable(d, null);
    }

    private boolean isAgreed(SpecDependencyChange d) {
      if (isAvailable(d)) {
        return true;
      }
      for (SpecGeneratedTodo g : d.generated) {
        SpecDepTodo t = todo(g.todo);
        if (!live(t)) {
          continue;
        }
        for (SpecDepTodoProcess p : t.processes) {
          if (in(DEP_AGREED_FLOW_STATUSES, p.status)) {
            return true;
          }
        }
      }
      return false;
    }

    private static String needs(List<String> takers) {
      return String.join(", ", takers) + (takers.size() == 1 ? " needs" : " need");
    }

    private void available(SpecDependencyChange d) {
      List<String> takers = new ArrayList<>();
      for (SpecChangeItem i : r.changeItems) {
        if (!in(SpecConsolidate.TAKEN_ITEM_STATUSES, i.status)) {
          continue;
        }
        boolean named = false;
        for (String c : d.neededByChangeItems) {
          named = named || local(c).equals(i.id);
        }
        for (String f : i.features) {
          named = named || d.neededByFeatures.contains(f);
        }
        if (named) {
          takers.add(i.id);
        }
      }
      if (takers.isEmpty()) {
        return;
      }
      String g = o.gate;
      if (g == null) {
        if (SpecReleaseChecks.dependencyChangeAvailable(d, r.release.plannedRelease)) {
          return;
        }
        add(
            SpecDepCheckCode.DEP_NOT_AVAILABLE,
            needs(takers)
                + " it; it is neither available nor planned available by the release ("
                + (r.release.plannedRelease == null
                    ? "no planned release date"
                    : r.release.plannedRelease)
                + ")",
            d.id,
            null,
            null,
            null);
        return;
      }
      Integer next = phaseAfterGate(g);
      if (next == null) {
        return;
      }
      int byContract = phaseNumber(d.byContract, 4);
      int byImplementation = phaseNumber(d.byImplementation, 7);
      if (byImplementation <= next && !isAvailable(d)) {
        add(
            SpecDepCheckCode.DEP_NOT_AVAILABLE,
            needs(takers)
                + " it available before phase "
                + byImplementation
                + "; at "
                + g
                + " not every todo it filed is completed",
            d.id,
            null,
            null,
            null);
      } else if (byContract <= next && !isAgreed(d)) {
        add(
            SpecDepCheckCode.DEP_NOT_AVAILABLE,
            needs(takers)
                + " it agreed before phase "
                + byContract
                + "; at "
                + g
                + " no todo it filed is agreed or accepted",
            d.id,
            null,
            null,
            null);
      }
    }

    private void orphans() {
      Set<String> ids = new LinkedHashSet<>();
      for (SpecDependencyChange d : r.dependencyChanges) {
        ids.add(d.id);
      }
      for (SpecDepTodo t : byRef.values()) {
        if (t.deleted) {
          continue;
        }
        String id = entryOfSource(t.source, null);
        if (id != null && !ids.contains(id)) {
          add(
              SpecDepCheckCode.DEP_ORPHAN_TODO,
              "its source " + t.source + " names " + id + ", which the PRM does not have",
              id,
              null,
              t.ref,
              null);
        }
      }
    }

    private void addedMembers() {
      Set<String> listed = new LinkedHashSet<>();
      for (SpecDependencyChange d : r.dependencyChanges) {
        for (SpecGeneratedTodo g : d.generated) {
          if (g.todo != null) {
            listed.add(g.todo);
          }
        }
      }
      for (SpecDependencyChange d : r.dependencyChanges) {
        for (SpecGeneratedTodo g : d.generated) {
          SpecDepTodo group = todo(g.todo);
          if (group == null || group.deleted) {
            continue;
          }
          for (String m : group.members) {
            String ref = m.contains("/") ? m : group.quest() + "/" + m;
            if (listed.contains(ref)) {
              continue;
            }
            add(
                SpecDepCheckCode.DEP_ADDED_TODO,
                "a member of the generated group " + group.ref + " that no entry lists",
                d.id,
                null,
                ref,
                null);
          }
        }
      }
    }

    private void missing() {
      SpecDocument doc = iis;
      if (doc == null) {
        return;
      }
      Set<String> providers = new LinkedHashSet<>();
      for (SpecProvider p : r.providers) {
        providers.add(p.id);
      }
      String list = "IIS/externalInterfaces/EIE-INTE-LST";
      for (String item : doc.listItems(list)) {
        String form = item + "/EIE-IDEN";
        String provider = doc.formField(form, "provider");
        provider = provider == null ? "" : provider.trim();
        if (provider.isEmpty()) {
          continue;
        }
        if ("true".equals(doc.formField(form, "providerOffersAsIs"))) {
          continue;
        }
        boolean covered = false;
        for (SpecDependencyChange d : r.dependencyChanges) {
          if (!"cancelled".equals(d.status)
              && d.interfacePath != null
              && (d.interfacePath.equals(item) || d.interfacePath.startsWith(item + "/"))) {
            covered = true;
          }
        }
        if (covered) {
          continue;
        }
        add(
            SpecDepCheckCode.DEP_MISSING,
            providers.contains(provider)
                ? "the interface uses "
                    + provider
                    + " and has no dependency change; file one, or record that the provider offers"
                    + " it as is"
                : "the interface names the provider "
                    + provider
                    + ", which the PRM's providers do not have",
            item,
            null,
            null,
            null);
      }
    }

    // --- Change items -------------------------------------------------------

    private void changeItems() {
      String label = r.label();
      Map<String, List<SpecDepTodo>> naming = new LinkedHashMap<>();
      for (SpecDepTodo t : byRef.values()) {
        if (t.deleted || t.changeItem == null) {
          continue;
        }
        String ci = t.changeItem;
        int hash = ci.indexOf('#');
        if (hash < 0 || !ci.substring(0, hash).equals(label)) {
          continue;
        }
        String id = ci.substring(hash + 1);
        SpecChangeItem i = r.item(id);
        if (i == null || in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status)) {
          add(
              SpecDepCheckCode.CI_TODO_NOT_IN_SET,
              i == null
                  ? "its change_item names " + id + ", which the change set does not have"
                  : "its change_item names " + id + ", which is " + i.status,
              null,
              id,
              t.ref,
              null);
          continue;
        }
        naming.computeIfAbsent(id, k -> new ArrayList<>()).add(t);
      }
      for (Map.Entry<String, List<SpecDepTodo>> e : naming.entrySet()) {
        if (e.getValue().size() < 2) {
          continue;
        }
        List<String> refs = new ArrayList<>();
        for (SpecDepTodo t : e.getValue()) {
          refs.add(t.ref);
        }
        add(
            SpecDepCheckCode.CI_TWO_TODOS,
            "named by " + String.join(", ", refs),
            null,
            e.getKey(),
            null,
            null);
      }
      for (SpecChangeItem i : r.changeItems) {
        if (in(SpecReleaseChecks.LEFT_ITEM_STATUSES, i.status)) {
          continue;
        }
        String ref = i.todo == null ? "" : i.todo.trim();
        SpecDepTodo t = byRef.get(ref);
        if (ref.isEmpty() || !live(t)) {
          add(
              SpecDepCheckCode.CI_NO_TODO,
              ref.isEmpty()
                  ? "the item names no todo"
                  : "its todo " + ref + " does not resolve to a live record",
              null,
              i.id,
              ref.isEmpty() ? null : ref,
              null);
          continue;
        }
        if (in(SpecConsolidate.TAKEN_ITEM_STATUSES, i.status) && "cancelled".equals(t.status)) {
          add(
              SpecDepCheckCode.CI_STATE_MISMATCH,
              "the item is " + i.status + ", its todo is cancelled",
              null,
              i.id,
              ref,
              null);
        } else if ("delivered".equals(i.status) && in(OPEN_TODO_STATUSES, t.status)) {
          add(
              SpecDepCheckCode.CI_STATE_MISMATCH,
              "the item is delivered, its todo is " + t.status,
              null,
              i.id,
              ref,
              null);
        }
      }
    }
  }

  /** The {@code fragment:} header of an extract text, its scalar keys. */
  private static Map<String, String> header(String text) {
    int at = text.indexOf("\nfragment:");
    int start = text.startsWith("fragment:") ? 0 : at + 1;
    Map<String, String> out = new LinkedHashMap<>();
    if (at < 0 && start != 0) {
      return out;
    }
    String[] lines = text.substring(start).split("\n", -1);
    for (int k = 1; k < lines.length; k++) {
      String line = lines[k];
      if (!line.startsWith("  ")) {
        break;
      }
      String l = line.trim();
      int c = l.indexOf(':');
      if (c < 0) {
        continue;
      }
      String v = l.substring(c + 1).trim();
      if (v.equals("null")) {
        continue;
      }
      if (v.length() >= 2 && v.startsWith("\"") && v.endsWith("\"")) {
        v = v.substring(1, v.length() - 1);
      }
      out.put(l.substring(0, c), v);
    }
    return out;
  }
}
