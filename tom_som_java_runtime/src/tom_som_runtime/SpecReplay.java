package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * A replay: another line's released release run again as a new patch release, once the release
 * that receives it is past Phase 3 ({@code tom_specs_release_cycles.md} §RCY-PAR-REP): {@link
 * #replay}, and the debt recorded before it ({@link #oweReplay}, {@link #owedReplayStates}). It
 * writes the release part's lists through the take-in's helpers ({@link SpecTakeIn}).
 */
public final class SpecReplay {
  private SpecReplay() {}

  private static final Pattern ITEM_NUMBER = Pattern.compile("^CHI-ITEM-([1-9][0-9]*)$");

  /**
   * Sets up a replay of the released release {@code items} as a new patch release on the
   * released release {@code onto}: the release folder {@link SpecReleaseFolder#createReleaseFolder}
   * creates from {@code onto} (kind {@code patch}, {@code line} default that of {@code onto};
   * {@code version}, {@code releases}, {@code prmName}, {@code schemas}, {@code date} and {@code
   * author} as it takes them), whose change set gets one item per item of {@code items} — the
   * ones named by {@code select} (null: every item not dropped or moved) — with title, category
   * and links copied, {@code replaces: <items version>:<item>}, status {@code proposed}; its
   * {@code PRM} gets the version of {@code items} in its {@code replays}.
   *
   * @throws SpecReplayRefusal {@code prmInvalid}, {@code notReleased}, {@code productMismatch},
   *     {@code alreadyTakenIn}, {@code wrongDirection}, {@code unknownItem}, {@code
   *     nothingToReplay}, {@code kindRefusesCategory}
   * @throws SpecReleaseFolderRefusal the release folder's refusals
   */
  public static SpecReplayResult replay(
      SpecModel model,
      SpecDocument items,
      SpecReleaseFolderBase onto,
      String version,
      String line,
      List<String> select,
      List<SpecRelease> releases,
      String prmName,
      SpecSchemaResolver schemas,
      String date,
      String author) {
    SpecRelease from = releaseOf(model, items, "the replayed release");
    SpecRelease into = releaseOf(model, onto.prm, "the release replayed onto");
    checkReceives(from, into, "replayed onto");
    if (!"released".equals(into.release.status)) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.NOT_RELEASED,
          "the release replayed onto "
              + into.label()
              + " is "
              + (into.release.status == null ? "without a status" : into.release.status)
              + ", not released; a replay is set up on a released release",
          into.release.version);
    }

    String fromVersion = from.release.version;
    List<SpecChangeItem> replayable = new ArrayList<>();
    for (SpecChangeItem i : from.changeItems) {
      if (!SpecReleaseChecks.LEFT_ITEM_STATUSES.contains(i.status)) {
        replayable.add(i);
      }
    }
    List<SpecChangeItem> chosen;
    if (select == null) {
      chosen = replayable;
    } else {
      chosen = new ArrayList<>();
      for (String id : select) {
        SpecChangeItem item = null;
        for (SpecChangeItem i : replayable) {
          if (id.equals(i.id)) {
            item = i;
            break;
          }
        }
        if (item == null) {
          boolean known = false;
          for (SpecChangeItem i : from.changeItems) {
            if (id.equals(i.id)) {
              known = true;
            }
          }
          throw new SpecReplayRefusal(
              SpecReplayRefusalCode.UNKNOWN_ITEM,
              id + " is no item " + from.label() + " delivered" + (known ? " (dropped or moved)" : ""),
              id);
        }
        if (!chosen.contains(item)) {
          chosen.add(item);
        }
      }
    }
    if (chosen.isEmpty()) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.NOTHING_TO_REPLAY,
          from.label() + " has no item to replay",
          fromVersion);
    }
    for (SpecChangeItem i : chosen) {
      if (SpecReleaseChecks.releaseCategoryCondition("patch", i.category == null ? "" : i.category)
          == null) {
        throw new SpecReplayRefusal(
            SpecReplayRefusalCode.KIND_REFUSES_CATEGORY,
            "a patch release takes no "
                + (i.category == null ? "uncategorised" : i.category)
                + " item: "
                + fromVersion
                + ":"
                + i.id
                + " is planned by hand",
            fromVersion + ":" + i.id);
      }
    }

    SpecReleaseFolder folder =
        SpecReleaseFolder.createReleaseFolder(
            model,
            into.release.product,
            version,
            "patch",
            line != null ? line : into.release.line,
            onto,
            releases,
            prmName,
            schemas,
            date,
            author);

    SpecDocument prm = folder.prm;
    SpecRelease fresh = releaseOf(model, prm, "the new release");
    List<SpecReplayedItem> setUp = new ArrayList<>();
    long n = 0;
    for (SpecChangeItem i : fresh.changeItems) {
      Matcher m = ITEM_NUMBER.matcher(i.id == null ? "" : i.id);
      if (m.matches() && Long.parseLong(m.group(1)) > n) {
        n = Long.parseLong(m.group(1));
      }
    }
    for (SpecChangeItem i : chosen) {
      String id = "CHI-ITEM-" + (++n);
      String path = prm.addListItem(fresh.changeSetPath, id);
      String form = path + "/content";
      if (i.title != null) {
        prm.setHeadline(path, i.title);
      }
      for (String field : List.of("category", "features", "requirements", "stages")) {
        String value = items.formField(i.formPath(), field);
        if (value != null && !value.isEmpty()) {
          prm.setFormField(form, field, value);
        }
      }
      String replaces = fromVersion + ":" + i.id;
      prm.setFormField(form, "status", "proposed");
      prm.setFormField(form, "replaces", replaces);
      setUp.add(new SpecReplayedItem(id, replaces, i.title, i.category));
    }
    Map<String, String> values = new LinkedHashMap<>();
    values.put("version", fromVersion);
    SpecTakeIn.addReleaseEntry(
        model, prm, "replays", capitalised(from.release.kind) + " " + fromVersion + " replayed", values);
    return new SpecReplayResult(folder, fromVersion, setUp);
  }

  /**
   * Records in the release document {@code release} of a release in work that it owes a replay
   * of the released release {@code items}: an entry {@code {version, date}} in its {@code
   * owedReplays} ({@code date} may be null). A version owed already answers {@link
   * SpecOweReplayResult#alreadyOwed} and changes nothing; {@code release} itself is never
   * changed.
   *
   * @throws SpecReplayRefusal {@code prmInvalid}, {@code notReleased}, {@code notInWork}, {@code
   *     productMismatch}, {@code alreadyTakenIn}, {@code wrongDirection}
   */
  public static SpecOweReplayResult oweReplay(
      SpecModel model, SpecDocument release, SpecDocument items, String date) {
    SpecRelease from = releaseOf(model, items, "the replayed release");
    SpecRelease into = releaseOf(model, release, "the release in work");
    String status = into.release.status;
    if ("released".equals(status) || "withdrawn".equals(status)) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.NOT_IN_WORK,
          into.label() + " is " + status + "; nothing is written into a released folder",
          into.release.version);
    }
    checkReceives(from, into, "owing the replay");
    String version = from.release.version;
    for (SpecOwedReplay o : into.release.owedReplays) {
      if (version.equals(o.version)) {
        return new SpecOweReplayResult(release, version, o.id, true);
      }
    }
    SpecDocument prm = new SpecDocument();
    prm.loadJson(release.toJson());
    prm.setEmbeddedBinding(release.embeddedBinding());
    Map<String, String> values = new LinkedHashMap<>();
    values.put("version", version);
    values.put("date", date);
    String path =
        SpecTakeIn.addReleaseEntry(
            model,
            prm,
            "owedReplays",
            "Replay of "
                + capitalised(from.release.kind).toLowerCase(java.util.Locale.ROOT)
                + " "
                + version
                + " owed",
            values);
    String id = prm.itemSectionId(path);
    return new SpecOweReplayResult(
        prm, version, id != null ? id : path.substring(path.lastIndexOf('/') + 1), false);
  }

  /**
   * The owed replays of {@code release}, each settled once a release document of its product
   * among {@code product} names the version in its {@code replays} (documents of other products
   * are ignored).
   */
  public static List<SpecOwedReplayState> owedReplayStates(
      SpecRelease release, List<SpecRelease> product) {
    List<SpecOwedReplayState> out = new ArrayList<>();
    for (SpecOwedReplay o : release.release.owedReplays) {
      List<String> by = new ArrayList<>();
      for (SpecRelease r : product) {
        if (!java.util.Objects.equals(r.release.product, release.release.product)) {
          continue;
        }
        for (SpecReplayedRelease p : r.release.replays) {
          if (java.util.Objects.equals(p.version, o.version)) {
            by.add(r.prmName);
            break;
          }
        }
      }
      out.add(new SpecOwedReplayState(o, by));
    }
    return out;
  }

  /** The release of {@code prm}, refused as {@code prmInvalid} when it holds none or no version. */
  private static SpecRelease releaseOf(SpecModel model, SpecDocument prm, String what) {
    SpecRelease r;
    try {
      r = SpecChangeMarks.specReleaseOfPrm(model, prm);
    } catch (SpecDocumentSetError e) {
      r = null;
    }
    if (r == null || r.release.version == null || r.release.version.isEmpty()) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.PRM_INVALID,
          what + " has no release document (PRM) with a version",
          null);
    }
    return r;
  }

  /** The checks of a release {@code from} received by {@code into} by replay. */
  private static void checkReceives(SpecRelease from, SpecRelease into, String what) {
    String version = from.release.version;
    if (!"released".equals(from.release.status)) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.NOT_RELEASED,
          "the replayed release "
              + from.label()
              + " is "
              + (from.release.status == null ? "without a status" : from.release.status)
              + ", not released",
          version);
    }
    if (!java.util.Objects.equals(from.release.product, into.release.product)) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.PRODUCT_MISMATCH,
          from.label() + " and " + into.label() + " are releases of different products",
          from.release.product);
    }
    for (SpecTakenInRelease t : into.release.takenIn) {
      if (version.equals(t.version)) {
        throw new SpecReplayRefusal(
            SpecReplayRefusalCode.ALREADY_TAKEN_IN,
            into.label() + " took " + version + " in already",
            version);
      }
    }
    if (!SpecTakeIn.takeInFlowsForward(from.release, into.release)) {
      throw new SpecReplayRefusal(
          SpecReplayRefusalCode.WRONG_DIRECTION,
          "results flow forward only: "
              + (from.release.kind == null ? "a release" : from.release.kind)
              + " "
              + version
              + " does not flow into "
              + (into.release.kind == null ? "release" : into.release.kind)
              + " "
              + into.release.version
              + " ("
              + what
              + ")",
          version);
    }
  }

  private static String capitalised(String kind) {
    String k = kind == null || kind.isEmpty() ? "release" : kind;
    return k.substring(0, 1).toUpperCase(java.util.Locale.ROOT) + k.substring(1);
  }
}
