package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The change set of a release written: change items added, taken, removed, dropped and moved in
 * its {@code PRM} ({@code tom_specs_release_cycles.md} §RCY-MOD, the planning of a release).
 *
 * <p>{@link #applyChangeSetOps} is the {@code PRM} half of a change item: the extension's
 * planning tool writes the todo half. It is planning state, not a specification change: no
 * change marks and no heading change ids are written.
 */
public final class SpecChangeSet {
  private SpecChangeSet() {}

  /** The categories as the operations write them, A to F, and the model's names. */
  public static final Map<String, String> CHANGE_CATEGORY_LETTERS = letters();

  /** The sources a change item comes from ({@code ChangeSource}). */
  public static final List<String> CHANGE_SOURCES =
      List.of("request", "issue", "feature", "stage", "team");

  /** The link prefixes and the form field each goes to: features, requirements, stages. */
  public static final Map<String, String> CHANGE_LINK_FIELDS = linkFields();

  /** The statuses an item may be {@code remove}d in. */
  public static final List<String> REMOVABLE_ITEM_STATUSES = List.of("proposed", "taken");

  private static Map<String, String> letters() {
    Map<String, String> m = new LinkedHashMap<>();
    m.put("A", "aRequest");
    m.put("B", "bInternal");
    m.put("C", "cFeature");
    m.put("D", "dFix");
    m.put("E", "eCoreIdea");
    m.put("F", "fDefect");
    return java.util.Collections.unmodifiableMap(m);
  }

  private static Map<String, String> linkFields() {
    Map<String, String> m = new LinkedHashMap<>();
    m.put("FPE-", "features");
    m.put("FRE-", "requirements");
    m.put("TERQ-", "requirements");
    m.put("SECRQ-", "requirements");
    m.put("ORRQ-", "requirements");
    m.put("STAGE-", "stages");
    return java.util.Collections.unmodifiableMap(m);
  }

  private static final class Refuse extends RuntimeException {
    private static final long serialVersionUID = 1L;
    final SpecChangeSetRefusalCode code;
    final String item;

    Refuse(SpecChangeSetRefusalCode code, String message, String item) {
      super(message);
      this.code = code;
      this.item = item;
    }

    Refuse(SpecChangeSetRefusalCode code, String message) {
      this(code, message, null);
    }
  }

  /**
   * Applies {@code ops} to the change set of the release document {@code prm}, in order and all
   * or nothing: every operation is checked against the change set as the operations before it
   * left it; when one is refused, the others are still checked and no document is answered.
   * {@code prm} itself is never changed. With {@code blueprint} (may be null) links are resolved
   * against its registries and a C item's features against the {@code PRM}'s dependency changes
   * ({@code featureBlocked}).
   *
   * @throws SpecChangeSetError when {@code prm} holds no release
   */
  public static SpecChangeSetResult applyChangeSetOps(
      SpecModel model, SpecDocument prm, List<SpecChangeSetOp> ops, SpecDocument blueprint) {
    SpecDocument work = new SpecDocument();
    work.loadJson(prm.toJson());

    Map<String, Set<String>> declared =
        blueprint == null
            ? new LinkedHashMap<>()
            : SpecReleaseChecks.releaseRegistryIds(model, List.of(blueprint));
    Map<String, List<String>> registries = new LinkedHashMap<>();
    registries.put("features", SpecReleaseChecks.FEATURE_REGISTRY);
    registries.put("requirements", SpecReleaseChecks.REQUIREMENT_REGISTRIES);
    registries.put("stages", SpecReleaseChecks.STAGE_REGISTRY);

    read(model, work, blueprint);
    List<SpecChangeSetOpResult> results = new ArrayList<>();
    boolean refused = false;
    for (int index = 0; index < ops.size(); index++) {
      SpecChangeSetOp o = ops.get(index);
      try {
        SpecRelease release = read(model, work, blueprint);
        SpecReleasePart rel = release.release;
        if ("released".equals(rel.status) || "withdrawn".equals(rel.status)) {
          throw new Refuse(
              SpecChangeSetRefusalCode.RELEASE_CLOSED,
              "the release "
                  + (rel.version == null ? "" : rel.version)
                  + " is "
                  + rel.status
                  + ": its change set is closed");
        }
        if ("initial".equals(rel.kind)) {
          throw new Refuse(
              SpecChangeSetRefusalCode.INITIAL_DEVELOPMENT,
              "the initial development has no change set");
        }
        switch (o.op) {
          case "add":
            results.add(add(o, index, release, work, declared, registries, blueprint != null));
            break;
          case "take":
            {
              SpecChangeItem i = item(o, release);
              if (!"proposed".equals(i.status)) {
                throw new Refuse(
                    SpecChangeSetRefusalCode.WRONG_STATUS,
                    i.id + " is " + statusText(i) + "; only a proposed item is taken",
                    i.id);
              }
              work.setFormField(i.formPath(), "status", "taken");
              results.add(
                  new SpecChangeSetOpResult(
                      index, o.op, i.id, "taken", confirm(rel.kind, i.category), null, null));
              break;
            }
          case "remove":
            {
              SpecChangeItem i = item(o, release);
              if (!REMOVABLE_ITEM_STATUSES.contains(i.status)) {
                throw new Refuse(
                    SpecChangeSetRefusalCode.WRONG_STATUS,
                    i.id
                        + " is "
                        + statusText(i)
                        + "; only a proposed or taken item is removed (drop or move it instead)",
                    i.id);
              }
              work.removeListItem(i.path);
              results.add(new SpecChangeSetOpResult(index, o.op, i.id, "removed", null, null, null));
              break;
            }
          case "drop":
          case "move":
            {
              SpecChangeItem i = item(o, release);
              String reason = o.reason == null ? "" : o.reason.strip();
              if (reason.isEmpty()) {
                throw new Refuse(
                    SpecChangeSetRefusalCode.INVALID_OP, o.op + " of " + i.id + " gives no reason", i.id);
              }
              String to = o.to == null ? "" : o.to.strip();
              if (o.op.equals("move") && !SpecChangeItems.RELEASE_VERSION_PATTERN.matcher(to).find()) {
                throw new Refuse(
                    SpecChangeSetRefusalCode.INVALID_OP,
                    "move of "
                        + i.id
                        + " names no release version to move to ("
                        + (to.isEmpty() ? "none" : "\"" + to + "\"")
                        + ")",
                    i.id);
              }
              if (!SpecReleaseChecks.CHANGED_ITEM_STATUSES.contains(i.status)) {
                boolean removable = REMOVABLE_ITEM_STATUSES.contains(i.status);
                throw new Refuse(
                    SpecChangeSetRefusalCode.WRONG_STATUS,
                    i.id
                        + " is "
                        + statusText(i)
                        + "; only an item from specified on is "
                        + (o.op.equals("drop") ? "dropped" : "moved")
                        + (removable ? " (remove it instead)" : ""),
                    i.id);
              }
              String status = o.op.equals("drop") ? "dropped" : "moved";
              work.setFormField(i.formPath(), "status", status);
              work.setFormField(
                  i.formPath(),
                  "statusReason",
                  o.op.equals("move") ? "to " + to + ": " + reason : reason);
              results.add(new SpecChangeSetOpResult(index, o.op, i.id, status, null, null, null));
              break;
            }
          default:
            throw new Refuse(
                SpecChangeSetRefusalCode.INVALID_OP,
                "\"" + o.op + "\" is no operation (add, take, remove, drop, move)",
                o.item);
        }
      } catch (Refuse e) {
        refused = true;
        results.add(
            new SpecChangeSetOpResult(
                index, o.op, e.item != null ? e.item : o.item, null, null, e.code, e.getMessage()));
      }
    }
    return new SpecChangeSetResult(
        results, refused ? null : work, blueprint == null ? "notRun" : "run");
  }

  private static String statusText(SpecChangeItem i) {
    return i.status == null ? "without a status" : i.status;
  }

  private static SpecRelease read(SpecModel model, SpecDocument work, SpecDocument blueprint) {
    SpecRelease r;
    try {
      List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
      docs.add(SpecReleaseFolder.entry("prm.tomspecs.yaml", work));
      if (blueprint != null) {
        docs.add(SpecReleaseFolder.entry("sbp.tomspecs.yaml", blueprint));
      }
      r = SpecRelease.read(new SpecDocumentSet(model, docs));
    } catch (SpecDocumentSetError e) {
      throw new SpecChangeSetError("the documents do not form a set: " + e.toString());
    }
    if (r == null) {
      throw new SpecChangeSetError("the release document holds no release (PRM)");
    }
    return r;
  }

  private static SpecChangeItem item(SpecChangeSetOp o, SpecRelease release) {
    String id = o.item;
    if (id == null || id.isEmpty()) {
      throw new Refuse(SpecChangeSetRefusalCode.INVALID_OP, o.op + " names no item");
    }
    for (SpecChangeItem i : release.changeItems) {
      if (id.equals(i.id)) {
        return i;
      }
    }
    throw new Refuse(
        SpecChangeSetRefusalCode.UNKNOWN_ITEM, "no item of the change set is " + id, id);
  }

  /** What the planning review confirms for an item of {@code category} in a {@code kind}. */
  private static List<String> confirm(String kind, String category) {
    List<String> out = new ArrayList<>();
    if ("patch".equals(kind) && "aRequest".equals(category)) {
      out.add("fixSized");
    }
    if ("emergency".equals(kind)) {
      out.add("urgent");
    }
    return out;
  }

  private static final Pattern TODO_REF = Pattern.compile("^[^/\\s]+/[^/\\s]+$");
  private static final Pattern ITEM_NUMBER = Pattern.compile("^CHI-ITEM-([1-9][0-9]*)$");

  private static SpecChangeSetOpResult add(
      SpecChangeSetOp o,
      int index,
      SpecRelease release,
      SpecDocument work,
      Map<String, Set<String>> declared,
      Map<String, List<String>> registries,
      boolean checkFeatures) {
    String todo = o.todo == null ? "" : o.todo.strip();
    if (!TODO_REF.matcher(todo).matches()) {
      throw new Refuse(
          SpecChangeSetRefusalCode.INVALID_OP,
          "add names no todo as <quest>/<id> ("
              + (todo.isEmpty() ? "none" : "\"" + todo + "\"")
              + ")");
    }
    String title = o.title == null ? "" : o.title.strip();
    if (title.isEmpty() || title.contains("\n")) {
      throw new Refuse(
          SpecChangeSetRefusalCode.INVALID_OP, "add of " + todo + " gives no title on one line");
    }
    String written = o.category == null ? "" : o.category.strip();
    String category = CHANGE_CATEGORY_LETTERS.get(written);
    if (category == null && SpecReleaseChecks.CHANGE_CATEGORIES.contains(written)) {
      category = written;
    }
    if (category == null) {
      throw new Refuse(
          SpecChangeSetRefusalCode.INVALID_OP,
          "add of "
              + todo
              + " gives no category A to F ("
              + (written.isEmpty() ? "none" : "\"" + written + "\"")
              + ")");
    }
    String source = o.source == null ? null : o.source.strip();
    if (source != null && !CHANGE_SOURCES.contains(source)) {
      throw new Refuse(
          SpecChangeSetRefusalCode.INVALID_OP,
          "the source \"" + source + "\" is none of " + String.join(", ", CHANGE_SOURCES));
    }
    String status = o.status == null ? "proposed" : o.status.strip();
    if (!status.equals("proposed") && !status.equals("taken")) {
      throw new Refuse(
          SpecChangeSetRefusalCode.INVALID_OP,
          "an item is added proposed or taken, not \"" + status + "\"");
    }

    String kind = release.release.kind == null ? "" : release.release.kind;
    if (SpecReleaseChecks.releaseCategoryCondition(kind, category) == null) {
      throw new Refuse(
          SpecChangeSetRefusalCode.KIND_REFUSES_CATEGORY,
          (kind.equals("emergency") ? "an" : "a")
              + " "
              + kind
              + " release takes no "
              + category
              + " item");
    }
    for (SpecChangeItem i : release.changeItems) {
      if (todo.equals(i.todo)) {
        throw new Refuse(
            SpecChangeSetRefusalCode.TODO_IN_SET,
            "the todo " + todo + " is " + i.id + " of the change set already",
            i.id);
      }
    }

    Map<String, List<String>> byField = new LinkedHashMap<>();
    byField.put("features", new ArrayList<>());
    byField.put("requirements", new ArrayList<>());
    byField.put("stages", new ArrayList<>());
    for (String raw : o.links) {
      String link = raw.strip();
      String field = null;
      for (Map.Entry<String, String> e : CHANGE_LINK_FIELDS.entrySet()) {
        if (link.startsWith(e.getKey())) {
          field = e.getValue();
          break;
        }
      }
      if (field == null) {
        throw new Refuse(
            SpecChangeSetRefusalCode.UNKNOWN_LINK,
            "the link \""
                + link
                + "\" is no feature (FPE-), requirement (FRE-, TERQ-, SECRQ-, ORRQ-) or stage (STAGE-)");
      }
      List<String> groups = registries.get(field);
      if (checkFeatures) {
        boolean found = false;
        for (String g : groups) {
          Set<String> ids = declared.get(g);
          if (ids != null && ids.contains(link)) {
            found = true;
            break;
          }
        }
        if (!found) {
          throw new Refuse(
              SpecChangeSetRefusalCode.UNKNOWN_LINK,
              "the link "
                  + link
                  + " is declared by no entry of "
                  + String.join(", ", groups)
                  + " in the Blueprint");
        }
      }
      List<String> list = byField.get(field);
      if (!list.contains(link)) {
        list.add(link);
      }
    }
    if (checkFeatures && category.equals("cFeature")) {
      String planned = release.release.plannedRelease;
      for (String f : byField.get("features")) {
        for (SpecDependencyChange d : release.dependencyChanges) {
          if (!d.neededByFeatures.contains(f)) {
            continue;
          }
          if (SpecReleaseChecks.dependencyChangeAvailable(d, planned)) {
            continue;
          }
          throw new Refuse(
              SpecChangeSetRefusalCode.FEATURE_BLOCKED,
              "feature " + f + " needs " + d.id + ", which is still unavailable for this release");
        }
      }
    }

    long highest = 0;
    for (SpecChangeItem i : release.changeItems) {
      Matcher m = ITEM_NUMBER.matcher(i.id == null ? "" : i.id);
      if (m.matches()) {
        long n = Long.parseLong(m.group(1));
        if (n > highest) {
          highest = n;
        }
      }
    }
    String id = "CHI-ITEM-" + (highest + 1);
    String path = work.addListItem(release.changeSetPath, id);
    String form = path + "/content";
    work.setHeadline(path, title);
    work.setFormField(form, "category", category);
    work.setFormField(form, "todo", todo);
    if (source != null) {
      work.setFormField(form, "source", source);
    }
    for (Map.Entry<String, List<String>> e : byField.entrySet()) {
      if (!e.getValue().isEmpty()) {
        work.setFormField(form, e.getKey(), String.join(", ", e.getValue()));
      }
    }
    work.setFormField(form, "status", status);
    return new SpecChangeSetOpResult(
        index, o.op, id, status, confirm(kind, category), null, null);
  }
}
