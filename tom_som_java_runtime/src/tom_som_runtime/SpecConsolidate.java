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
 * The consolidation of a major ({@code tom_specs_release_cycles.md} §RCY-PRM-DLV, §RCY-MAJ): what
 * its released releases delivered, read from their release documents' delivery records ({@code
 * DLR}), the one place delivery is recorded.
 *
 * <p>{@link #consolidate} is pure: it takes the releases as read ({@link SpecRelease}, each with
 * its release's Blueprint copy) and answers a {@link SpecConsolidation}. Finding the folders and
 * writing the report are the caller's ({@code tomspecs :spec-consolidate}).
 */
public final class SpecConsolidate {
  private SpecConsolidate() {}

  /** The change item statuses from {@code taken} on: the item was planned into the release's work. */
  public static final List<String> TAKEN_ITEM_STATUSES =
      List.of("taken", "specified", "realized", "delivered");

  private static final Pattern MINOR_LINE = Pattern.compile("^([0-9]+)\\.([0-9]+)\\.");
  private static final Pattern MAJOR = Pattern.compile("^([0-9]+)\\.");
  private static final Pattern TRAILING_NUMBER = Pattern.compile("([0-9]+)$");

  /** The line of {@code version}: {@code <major>.<minor>}, or null for no version. */
  public static String releaseMinorLine(String version) {
    Matcher m = MINOR_LINE.matcher(version == null ? "" : version);
    return m.find() ? m.group(1) + "." + m.group(2) : null;
  }

  private static Integer majorOf(String version) {
    Matcher m = MAJOR.matcher(version == null ? "" : version);
    return m.find() ? Integer.valueOf(m.group(1)) : null;
  }

  private static long itemNumber(String key) {
    Matcher m = TRAILING_NUMBER.matcher(key);
    return m.find() ? Long.parseLong(m.group(1)) : 0;
  }

  private static String firstVersion(String key) {
    int c = key.indexOf(':');
    return c < 0 ? key : key.substring(0, c);
  }

  private static final class Item {
    final String key;
    final String release;
    String title;
    String status;
    String replaces;
    SpecChangeItem own;
    final Set<String> delivering = new LinkedHashSet<>();
    final Set<String> viaReplay = new LinkedHashSet<>();
    final Set<String> replayedBy = new LinkedHashSet<>();

    Item(String key, String release) {
      this.key = key;
      this.release = release;
    }
  }

  private static final class Delivery {
    final String key;
    final String version;
    final boolean replay;

    Delivery(String key, String version, boolean replay) {
      this.key = key;
      this.version = version;
      this.replay = replay;
    }
  }

  private static Map<String, Object> obj(Object... kv) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      out.put((String) kv[i], kv[i + 1]);
    }
    return out;
  }

  /**
   * What the released releases among {@code releases} — the releases of one major, each read
   * with its release's Blueprint copy — delivered: per feature, requirement and stage the
   * release that delivered it first and every one that did; per change item, at its original
   * release, whether it was delivered and where; what was planned and not delivered; the
   * dependency changes open in the newest released {@code PRM}; and the findings ({@link
   * SpecConsolidationFindingCode}).
   */
  public static SpecConsolidation consolidate(List<SpecRelease> releases) {
    List<SpecConsolidationFinding> findings = new ArrayList<>();
    List<SpecRelease> released = new ArrayList<>();
    List<String> leftOut = new ArrayList<>();
    for (SpecRelease r : releases) {
      if ("released".equals(r.release.status)) {
        released.add(r);
        continue;
      }
      leftOut.add(r.prmName);
      findings.add(
          new SpecConsolidationFinding(
              SpecConsolidationFindingCode.NOT_RELEASED,
              r.label(),
              r.prmName,
              r.label()
                  + " is "
                  + (r.release.status == null ? "without a status" : r.release.status)
                  + ", not released: its content is left out",
              r.release.version));
      for (SpecDeliveredItem d : r.deliveryRecord.items) {
        if (!Boolean.TRUE.equals(d.delivered)) {
          continue;
        }
        String what = d.changeItem != null ? d.changeItem : d.id;
        findings.add(
            new SpecConsolidationFinding(
                SpecConsolidationFindingCode.DELIVERED_WITHOUT_RELEASE,
                r.label(),
                r.prmName,
                "the delivery record of "
                    + r.label()
                    + " names "
                    + what
                    + " delivered, but the release is not released",
                what));
      }
    }
    released.sort(
        (a, b) -> SpecReleaseFolder.compareReleaseVersions(a.release.version, b.release.version));
    List<String> versions = new ArrayList<>();
    for (SpecRelease r : released) {
      versions.add(r.release.version);
    }
    Set<String> allVersions = new LinkedHashSet<>();
    for (SpecRelease r : releases) {
      allVersions.add(r.release.version);
    }

    // baseMissing: every release after the major's first needs its base.
    for (SpecRelease r : released.subList(Math.min(1, released.size()), released.size())) {
      String base = r.release.base;
      if (base != null && !base.isEmpty() && allVersions.contains(base)) {
        continue;
      }
      findings.add(
          new SpecConsolidationFinding(
              SpecConsolidationFindingCode.BASE_MISSING,
              r.label(),
              r.prmName,
              "the base "
                  + (base == null || base.isEmpty() ? "(none)" : base)
                  + " of "
                  + r.label()
                  + " is not among the releases given, and "
                  + r.label()
                  + " is not the major's first",
              base));
    }

    // The change items, at their original release.
    Map<String, Item> items = new LinkedHashMap<>();
    java.util.function.Function<String, Item> item =
        key -> items.computeIfAbsent(key, k -> new Item(k, firstVersion(k)));
    for (SpecRelease r : released) {
      String v = r.release.version;
      for (SpecChangeItem i : r.changeItems) {
        Item it = item.apply(v + ":" + i.id);
        it.title = i.title;
        it.status = i.status;
        it.own = i;
        SpecChangeItemRef rep = SpecChangeItemRef.parse(i.replaces == null ? "" : i.replaces);
        if (rep != null && rep.version != null) {
          it.replaces = rep.toString();
          item.apply(rep.toString()).replayedBy.add(it.key);
        }
      }
    }
    // Deliveries: (item key, delivering version, via a replay).
    List<Delivery> deliveries = new ArrayList<>();
    for (SpecRelease r : released) {
      String v = r.release.version;
      for (SpecDeliveredItem d : r.deliveryRecord.items) {
        if (!Boolean.TRUE.equals(d.delivered)) {
          continue;
        }
        SpecChangeItemRef ref = SpecChangeItemRef.parse(d.changeItem == null ? "" : d.changeItem);
        if (ref == null) {
          continue;
        }
        String key = ref.version == null ? v + ":" + ref.id : ref.toString();
        Item it = item.apply(key);
        if (ref.version != null
            && it.delivering.contains(ref.version)
            && !java.util.Objects.equals(releaseMinorLine(ref.version), releaseMinorLine(v))) {
          // Taken in from another line: counted once, at its original release.
          continue;
        }
        it.delivering.add(v);
        deliveries.add(new Delivery(key, v, it.replaces != null));
        if (it.replaces != null) {
          item.apply(it.replaces).delivering.add(v);
          item.apply(it.replaces).viaReplay.add(v);
        }
      }
    }
    // deliveredTwice for items: two releases of one line, a replay excepted.
    for (Item it : items.values()) {
      Map<String, List<String>> byLine = new LinkedHashMap<>();
      for (String v : it.delivering) {
        if (it.viaReplay.contains(v)) {
          continue;
        }
        String line = releaseMinorLine(v);
        byLine.computeIfAbsent(line == null ? v : line, k -> new ArrayList<>()).add(v);
      }
      for (Map.Entry<String, List<String>> e : byLine.entrySet()) {
        List<String> vs = e.getValue();
        if (vs.size() < 2) {
          continue;
        }
        SpecRelease r = releasedAt(released, vs.get(1));
        findings.add(
            new SpecConsolidationFinding(
                SpecConsolidationFindingCode.DELIVERED_TWICE,
                r.label(),
                r.prmName,
                it.key
                    + " is delivered by "
                    + String.join(" and ", vs)
                    + ", two releases of line "
                    + e.getKey(),
                it.key));
      }
    }

    // Features, requirements, stages.
    SpecRelease newest = released.isEmpty() ? null : released.get(released.size() - 1);
    SpecDocument newestBlueprint = newest == null ? null : newest.blueprint();
    Map<String, Set<String>> declared =
        newest == null || newestBlueprint == null
            ? new LinkedHashMap<>()
            : SpecReleaseChecks.releaseRegistryIds(newest.set.model, List.of(newestBlueprint));
    List<String> featureIds = declaredOf(declared, SpecReleaseChecks.FEATURE_REGISTRY);
    List<String> requirementIds = declaredOf(declared, SpecReleaseChecks.REQUIREMENT_REGISTRIES);
    List<String> stageIds = declaredOf(declared, SpecReleaseChecks.STAGE_REGISTRY);
    for (SpecRelease r : released) {
      for (SpecChangeItem i : r.changeItems) {
        named(featureIds, i.features);
        named(requirementIds, i.requirements);
        named(stageIds, i.stages);
      }
    }

    Map<String, Map<String, Boolean>> featureBy = new LinkedHashMap<>();
    Map<String, List<String>> requirementBy = new LinkedHashMap<>();
    Map<String, List<String>> stageBy = new LinkedHashMap<>();
    Map<String, List<SpecSwitchedOffFeature>> switchedOff = new LinkedHashMap<>();
    for (SpecRelease r : released) {
      String v = r.release.version;
      Set<String> off = new LinkedHashSet<>();
      for (SpecSwitchedOffFeature s : r.deliveryRecord.switchedOff) {
        off.add(s.feature);
      }
      for (SpecSwitchedOffFeature s : r.deliveryRecord.switchedOff) {
        if (s.feature != null) {
          switchedOff.computeIfAbsent(s.feature, k -> new ArrayList<>()).add(s);
        }
      }
      for (Delivery dl : deliveries) {
        if (!dl.version.equals(v)) {
          continue;
        }
        Item it = items.get(dl.key);
        SpecChangeItem own = it == null ? null : it.own;
        if (own == null) {
          continue;
        }
        for (String f : own.features) {
          feature(featureBy, off, f, v, dl.replay);
        }
        for (String q : own.requirements) {
          addOnce(requirementBy, q, v);
        }
      }
      for (SpecFeatureStatus s : r.deliveryRecord.featureStatus) {
        if (s.feature != null && "Delivered".equals(s.status)) {
          feature(featureBy, off, s.feature, v, false);
        }
      }
      for (String s : r.deliveryRecord.stagesDelivered) {
        addOnce(stageBy, s, v);
      }
    }
    // deliveredTwice for features.
    for (Map.Entry<String, Map<String, Boolean>> fe : featureBy.entrySet()) {
      Map<String, Boolean> by = fe.getValue();
      Map<String, List<String>> byLine = new LinkedHashMap<>();
      for (String v : versions) {
        if (!by.containsKey(v) || Boolean.TRUE.equals(by.get(v))) {
          continue;
        }
        String line = releaseMinorLine(v);
        byLine.computeIfAbsent(line == null ? v : line, k -> new ArrayList<>()).add(v);
      }
      for (Map.Entry<String, List<String>> e : byLine.entrySet()) {
        List<String> vs = e.getValue();
        if (vs.size() < 2) {
          continue;
        }
        SpecRelease r = releasedAt(released, vs.get(1));
        findings.add(
            new SpecConsolidationFinding(
                SpecConsolidationFindingCode.DELIVERED_TWICE,
                r.label(),
                r.prmName,
                "feature "
                    + fe.getKey()
                    + " is delivered by "
                    + String.join(" and ", vs)
                    + ", two releases of line "
                    + e.getKey(),
                fe.getKey()));
      }
    }

    Set<String> featureDecl =
        new LinkedHashSet<>(declaredOf(declared, SpecReleaseChecks.FEATURE_REGISTRY));
    List<SpecConsolidatedEntry> features = new ArrayList<>();
    for (String f : featureIds) {
      Map<String, Boolean> by = featureBy.get(f);
      List<String> ins = ordered(versions, by == null ? List.of() : by.keySet());
      List<String> offIn = new ArrayList<>();
      boolean planned = featureDecl.contains(f);
      for (SpecRelease r : released) {
        for (SpecSwitchedOffFeature s : r.deliveryRecord.switchedOff) {
          if (f.equals(s.feature)) {
            offIn.add(r.release.version);
            break;
          }
        }
        for (SpecChangeItem i : r.changeItems) {
          if (i.features.contains(f)) {
            planned = true;
          }
        }
      }
      features.add(
          new SpecConsolidatedEntry(
              f, ins.isEmpty() ? null : ins.get(0), ins, ordered(versions, offIn), planned));
    }
    List<SpecConsolidatedEntry> requirements = new ArrayList<>();
    for (String q : requirementIds) {
      List<String> ins = ordered(versions, requirementBy.getOrDefault(q, List.of()));
      requirements.add(
          new SpecConsolidatedEntry(q, ins.isEmpty() ? null : ins.get(0), ins, null, true));
    }
    for (SpecRelease r : released) {
      named(stageIds, r.deliveryRecord.stagesDelivered);
    }
    Set<String> stagePlanned =
        new LinkedHashSet<>(declaredOf(declared, SpecReleaseChecks.STAGE_REGISTRY));
    for (SpecRelease r : released) {
      for (SpecChangeItem i : r.changeItems) {
        stagePlanned.addAll(i.stages);
      }
    }
    List<SpecConsolidatedEntry> stages = new ArrayList<>();
    for (String s : stageIds) {
      List<String> ins = ordered(versions, stageBy.getOrDefault(s, List.of()));
      stages.add(
          new SpecConsolidatedEntry(
              s, ins.isEmpty() ? null : ins.get(0), ins, null, stagePlanned.contains(s)));
    }

    // The items, in release order then by their order in the change set.
    List<SpecConsolidatedItem> itemList = new ArrayList<>();
    List<String> keys = new ArrayList<>(items.keySet());
    keys.sort(
        (a, b) -> {
          int c = SpecReleaseFolder.compareReleaseVersions(firstVersion(a), firstVersion(b));
          if (c != 0) {
            return c;
          }
          return Long.compare(itemNumber(a), itemNumber(b));
        });
    for (String k : keys) {
      Item it = items.get(k);
      List<String> ins = new ArrayList<>();
      for (String v : versions) {
        if (it.delivering.contains(v)) {
          ins.add(v);
        }
      }
      for (String v : it.delivering) {
        if (!versions.contains(v)) {
          ins.add(v);
        }
      }
      List<String> lines = new ArrayList<>();
      for (String v : ins) {
        String l = releaseMinorLine(v);
        if (l != null && !lines.contains(l)) {
          lines.add(l);
        }
      }
      List<String> replayedBy = new ArrayList<>(it.replayedBy);
      replayedBy.sort(
          (a, b) -> SpecReleaseFolder.compareReleaseVersions(firstVersion(a), firstVersion(b)));
      itemList.add(
          new SpecConsolidatedItem(
              k, it.release, it.title, it.status, !ins.isEmpty(), ins, lines, replayedBy,
              it.replaces));
    }

    // What was planned and not delivered.
    List<Map<String, Object>> notItems = new ArrayList<>();
    for (SpecRelease r : released) {
      String v = r.release.version;
      for (SpecChangeItem i : r.changeItems) {
        if (!TAKEN_ITEM_STATUSES.contains(i.status)) {
          continue;
        }
        String key = v + ":" + i.id;
        if (items.get(key).delivering.contains(v)) {
          continue;
        }
        boolean recorded = false;
        for (SpecDeliveredItem d : r.deliveryRecord.items) {
          if (java.util.Objects.equals(d.changeItem, i.id) || key.equals(d.changeItem)) {
            recorded = true;
            break;
          }
        }
        notItems.add(obj("item", key, "title", i.title, "status", i.status, "recorded", recorded));
      }
    }
    List<Map<String, Object>> notSwitched = new ArrayList<>();
    for (SpecConsolidatedEntry e : features) {
      if (e.deliveredBy != null) {
        continue;
      }
      for (SpecSwitchedOffFeature s : switchedOff.getOrDefault(e.id, List.of())) {
        SpecRelease owner = null;
        for (SpecRelease x : released) {
          if (x.deliveryRecord.switchedOff.contains(s)) {
            owner = x;
            break;
          }
        }
        notSwitched.add(
            obj("feature", e.id, "release", owner.release.version, "dependency", s.dependency));
      }
    }
    List<String> notStages = new ArrayList<>();
    for (SpecConsolidatedEntry e : stages) {
      if (e.planned && e.deliveredBy == null) {
        notStages.add(e.id);
      }
    }

    List<Map<String, Object>> open = new ArrayList<>();
    if (newest != null) {
      for (SpecDependencyChange d : newest.dependencyChanges) {
        if (d.status != null
            && SpecReleaseFolder.FINISHED_DEPENDENCY_CHANGE_STATUSES.contains(d.status)) {
          continue;
        }
        open.add(
            obj(
                "release", newest.release.version,
                "id", d.id,
                "title", d.title,
                "status", d.status,
                "provider", d.provider));
      }
    }

    findings.sort(
        (a, b) -> {
          int c = Integer.compare(a.code.ordinal(), b.code.ordinal());
          if (c != 0) {
            return c;
          }
          int d = Integer.signum(a.release.compareTo(b.release));
          if (d != 0) {
            return d;
          }
          return (a.concerns == null ? "" : a.concerns)
              .compareTo(b.concerns == null ? "" : b.concerns);
        });
    SpecRelease first =
        released.isEmpty() ? (releases.isEmpty() ? null : releases.get(0)) : released.get(0);
    return new SpecConsolidation(
        first == null ? null : first.release.product,
        majorOf(versions.isEmpty() ? null : versions.get(0)),
        versions,
        leftOut,
        features,
        requirements,
        stages,
        itemList,
        new SpecNotDelivered(notItems, notSwitched, notStages),
        open,
        findings);
  }

  private static SpecRelease releasedAt(List<SpecRelease> released, String version) {
    for (SpecRelease x : released) {
      if (version.equals(x.release.version)) {
        return x;
      }
    }
    return null;
  }

  private static List<String> declaredOf(Map<String, Set<String>> declared, List<String> registries) {
    List<String> out = new ArrayList<>();
    for (String g : registries) {
      Set<String> ids = declared.get(g);
      if (ids != null) {
        out.addAll(ids);
      }
    }
    return out;
  }

  private static void named(List<String> into, Iterable<String> ids) {
    for (String id : ids) {
      if (!into.contains(id)) {
        into.add(id);
      }
    }
  }

  private static void addOnce(Map<String, List<String>> m, String k, String v) {
    List<String> l = m.computeIfAbsent(k, x -> new ArrayList<>());
    if (!l.contains(v)) {
      l.add(v);
    }
  }

  private static void feature(
      Map<String, Map<String, Boolean>> featureBy, Set<String> off, String f, String v, boolean replay) {
    if (off.contains(f)) {
      return;
    }
    Map<String, Boolean> by = featureBy.computeIfAbsent(f, k -> new LinkedHashMap<>());
    Boolean was = by.get(v);
    by.put(v, (was == null ? true : was) && replay);
  }

  private static List<String> ordered(List<String> versions, java.util.Collection<String> vs) {
    Set<String> s = new LinkedHashSet<>(vs);
    List<String> out = new ArrayList<>();
    for (String v : versions) {
      if (s.contains(v)) {
        out.add(v);
      }
    }
    return out;
  }
}
