package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The three-way merge of two versions of a specification document against their common base
 * ({@code tom_specs_release_cycles.md} §RCY-PAR-TAK, a take-in and a merge of lines): {@link
 * #mergeThreeWay}, and {@link #splitIntoFragments}.
 *
 * <p>Built on the team review merge's pieces ({@link SpecReviewMerge}): paths canonical by section
 * id, the homes of blocks, text and typed values, items copied whole and compared whole, moves
 * found by the longest common subsequence and the conflict block of SOM §11.9.8 — where the review
 * merge writes each copy's change as an attributed mark, the three-way merge takes a change as
 * written: it merges specifications, not reviews.
 */
public final class SpecThreeWayMerge {
  private SpecThreeWayMerge() {}

  /**
   * Merges two versions of one document, {@code ours} and {@code theirs}, against their common
   * {@code base} ({@code tom_specs_release_cycles.md} §RCY-PAR-TAK), per section and per value —
   * never as one text. None of the three is written; the result is ours with their changes taken:
   * items matched by section id (added, removed, moved within or across lists), values taken from
   * the side that changed them, a value both changed differently kept as the base's (or ours)
   * beside an {@code X-<n>} conflict block, embedded values merged as data by key, heading change
   * ids merged as sets. Conflict blocks are numbered after the highest {@code X-<n>} of ours.
   */
  public static SpecThreeWayResult mergeThreeWay(
      SpecDocument base, SpecDocument ours, SpecDocument theirs, SpecThreeWayOptions options) {
    return new ThreeWay(base, ours, theirs, options).run();
  }

  /**
   * {@code merged} (a document assembled from {@code fragments}, each holding part of it) cut back
   * into its fragments: every value goes to the fragment that holds it, or its nearest ancestor, in
   * {@code fragments} — by section id, so an item a merge added or moved goes with its list — and
   * to the first fragment when none does. {@code model} resolves the paths.
   */
  @SuppressWarnings("unchecked")
  public static Map<String, SpecDocument> splitIntoFragments(
      SpecModel model, SpecDocument merged, Map<String, SpecDocument> fragments) {
    SpecReflection refl = new SpecReflection(model);
    List<String> names = new ArrayList<>(fragments.keySet());
    Map<String, String> owner = new HashMap<>();
    for (Map.Entry<String, SpecDocument> e : fragments.entrySet()) {
      SpecReviewMerge.CanonicalPaths canon = new SpecReviewMerge.CanonicalPaths(e.getValue(), refl);
      for (String p : allPaths(e.getValue())) {
        owner.putIfAbsent(canon.of(p), e.getKey());
      }
    }
    SpecReviewMerge.CanonicalPaths canon = new SpecReviewMerge.CanonicalPaths(merged, refl);
    java.util.function.Function<String, String> ownerOf =
        path -> {
          String[] segs = canon.of(path).split("/", -1);
          for (int k = segs.length; k > 0; k--) {
            String o = owner.get(SpecReviewMerge.join(segs, 0, k));
            if (o != null) {
              return o;
            }
          }
          return names.get(0);
        };
    Map<String, Object> json = merged.toJson();
    Map<String, Map<String, Object>> out = new LinkedHashMap<>();
    for (String n : names) {
      out.put(n, new LinkedHashMap<>());
    }
    for (Map.Entry<String, Object> store : json.entrySet()) {
      String key = store.getKey();
      if (!(store.getValue() instanceof Map)) {
        continue;
      }
      for (Map.Entry<String, Object> entry : ((Map<String, Object>) store.getValue()).entrySet()) {
        String p = entry.getKey();
        Object value = entry.getValue();
        if (key.equals("forms") && value instanceof Map) {
          for (Map.Entry<String, Object> fe : ((Map<String, Object>) value).entrySet()) {
            String fragment = owner.get(canon.of(p) + "\u0000" + fe.getKey());
            if (fragment == null) {
              fragment = ownerOf.apply(p);
            }
            Map<String, Object> forms =
                (Map<String, Object>)
                    out.get(fragment).computeIfAbsent(key, x -> new LinkedHashMap<String, Object>());
            ((Map<String, Object>) forms.computeIfAbsent(p, x -> new LinkedHashMap<String, Object>()))
                .put(fe.getKey(), fe.getValue());
          }
        } else {
          Map<String, Object> s =
              (Map<String, Object>)
                  out.get(ownerOf.apply(p))
                      .computeIfAbsent(key, x -> new LinkedHashMap<String, Object>());
          s.put(p, value);
        }
      }
    }
    Map<String, SpecDocument> result = new LinkedHashMap<>();
    for (String n : names) {
      SpecDocument d = new SpecDocument();
      d.loadJson(out.get(n));
      result.put(n, d);
    }
    return result;
  }

  /** Every path a document holds a value or a list at. */
  private static Set<String> allPaths(SpecDocument d) {
    Set<String> out = new LinkedHashSet<>(d.contentPaths());
    out.addAll(d.formPaths());
    out.addAll(d.headlinePaths());
    out.addAll(d.codeSpecPaths());
    out.addAll(d.unitsPaths());
    out.addAll(d.changesPaths());
    for (String l : d.listPaths()) {
      out.add(l);
      out.addAll(d.listItems(l));
    }
    return out;
  }

  /**
   * One document of a three-way merge, with its paths canonical and an item's identity: its
   * section id when the document holds it once, so an item moved to another list is still the
   * same item.
   */
  static final class Side {
    final SpecDocument doc;
    final SpecReviewMerge.CanonicalPaths canon;

    /** Section id → canonical item path, for ids the document holds once. */
    final Map<String, String> byId = new HashMap<>();

    Side(SpecDocument doc, SpecReflection refl) {
      this.doc = doc;
      this.canon = new SpecReviewMerge.CanonicalPaths(doc, refl);
      Map<String, Integer> seen = new HashMap<>();
      for (String l : doc.listPaths()) {
        for (String item : doc.listItems(l)) {
          String id = canon.idOf(item);
          seen.merge(id, 1, Integer::sum);
          byId.put(id, canon.of(item));
        }
      }
      byId.keySet().removeIf(id -> seen.get(id) > 1);
    }

    /** The canonical item paths of the list at canonical {@code list}; null when the document lacks its parent. */
    List<String> items(String list) {
      String p = canon.pathOf(list);
      if (p == null) {
        return null;
      }
      List<String> out = new ArrayList<>();
      for (String i : doc.listItems(p)) {
        out.add(canon.of(i));
      }
      return out;
    }
  }

  /** The section id of a canonical item path ({@code <list>#<id>}). */
  static String idOfCanonical(String item) {
    return item.substring(item.lastIndexOf('#') + 1);
  }

  /** The canonical list of a canonical item path. */
  static String listOfCanonical(String item) {
    return item.substring(0, item.lastIndexOf('#'));
  }

  private static int hashCount(String s) {
    return s.split("#", -1).length;
  }

  private static final Pattern HASH = Pattern.compile("#([^/]+)");
  private static final Pattern LAST_HASH = Pattern.compile("#([^/#]+)$");
  private static final Pattern CONFLICT_ID = Pattern.compile("\\*\\*X-([0-9]+)");
  private static final Pattern STEM = Pattern.compile("^(.*?)(\\d*)$", Pattern.DOTALL);

  /** A value that does not read. */
  private static final Object UNREAD = new Object();

  private static String j(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  private static final class ThreeWay {
    final SpecThreeWayOptions o;
    final SpecReflection refl;
    final SpecDocument merged;
    final Side b;
    final Side us;
    final Side th;
    final SpecThreeWayReport report = new SpecThreeWayReport();
    Integer nextConflict;

    /** Blocks to append to a content value, by its path, in order. */
    final Map<String, List<String>> appends = new LinkedHashMap<>();

    /** Items both sides added under one id with different content (canonical). */
    final Set<String> colliding = new LinkedHashSet<>();

    /** Their ids given a new one, old → new. */
    final Map<String, String> renames = new LinkedHashMap<>();

    /** The merged paths of the items taken from them. */
    final List<String> fromTheirs = new ArrayList<>();

    /** Base items one side removed while the other changed or moved them. */
    final Set<String> keptRemovedByUs = new LinkedHashSet<>();

    final Set<String> keptRemovedByThem = new LinkedHashSet<>();

    final String scope;

    ThreeWay(SpecDocument base, SpecDocument ours, SpecDocument theirs, SpecThreeWayOptions o) {
      this.o = o;
      this.refl = new SpecReflection(o.model);
      this.merged = SpecReviewMerge.copyDocument(ours);
      this.b = new Side(base, refl);
      this.us = new Side(ours, refl);
      this.th = new Side(theirs, refl);
      this.scope = o.path == null ? null : identity(us, o.path);
    }

    /**
     * The canonical form of {@code path} in {@code side}: an item the base holds once is named by
     * the base's canonical path wherever the side holds it.
     */
    String identity(Side side, String path) {
      String c = side.canon.of(path);
      // Collect (id, end) pairs, then walk them from the last.
      List<String[]> found = new ArrayList<>();
      Matcher m = HASH.matcher(c);
      while (m.find()) {
        found.add(new String[] {m.group(1), Integer.toString(m.end())});
      }
      for (int k = found.size() - 1; k >= 0; k--) {
        String id = found.get(k)[0];
        int end = Integer.parseInt(found.get(k)[1]);
        String there = b.byId.get(id);
        String own = side.byId.get(id);
        if (there == null || own == null) {
          continue;
        }
        if (!c.substring(0, end).equals(own)) {
          continue;
        }
        return there + c.substring(end);
      }
      return c;
    }

    boolean inScope(String node) {
      return scope == null
          || SpecReviewMerge.under(node, scope)
          || SpecReviewMerge.under(scope, node);
    }

    /** The merged document's path for an identity, or null when the merged document lacks one of its items. */
    String mergedPath(String node) {
      Side mergedSide = new Side(merged, refl);
      String[] segs = node.split("/", -1);
      for (int k = segs.length; k > 0; k--) {
        Matcher m = LAST_HASH.matcher(segs[k - 1]);
        if (!m.find()) {
          continue;
        }
        String prefix = SpecReviewMerge.join(segs, 0, k);
        String here = mergedSide.byId.get(m.group(1));
        String item = mergedSide.canon.pathOf(here != null ? here : prefix);
        if (item == null) {
          continue;
        }
        String rest = SpecReviewMerge.join(segs, k, segs.length);
        // An item below the one found that the merged document lacks: none.
        if (rest.contains("#")) {
          return null;
        }
        return rest.isEmpty() ? item : item + "/" + rest;
      }
      return node.contains("#") ? null : node;
    }

    String conflict(
        String topic,
        String text,
        String base,
        String ours,
        String theirs,
        String path,
        String field,
        Integer paragraph) {
      if (nextConflict == null) {
        nextConflict = highestConflictId(merged);
      }
      nextConflict++;
      String id = "X-" + nextConflict;
      report.conflicts.add(
          new SpecThreeWayConflict(id, topic, path, field, paragraph, base, ours, theirs));
      List<SpecConflictAlternative> alternatives = new ArrayList<>();
      alternatives.add(new SpecConflictAlternative("a", List.of(o.oursLabel), ours));
      alternatives.add(new SpecConflictAlternative("b", List.of(o.theirsLabel), theirs));
      return String.join(
          "\n", SpecReviewAnnotations.formatConflictBlock(id, topic, text, base, alternatives));
    }

    String conflict(String topic, String text, String base, String ours, String theirs, String path) {
      return conflict(topic, text, base, ours, theirs, path, null, null);
    }

    void append(String home, String block) {
      appends.computeIfAbsent(home, x -> new ArrayList<>()).add(block);
    }

    /** Where a block about the node at merged {@code path} goes. */
    String homeOf(String path) {
      String h = SpecReviewMerge.blockHome(merged, refl, path, true);
      return h != null ? h : rootContent();
    }

    /**
     * Where a block about the value at merged {@code path} goes when the value cannot hold it: the
     * content of the nearest ancestor of the value's own section.
     */
    String outsideOf(String path) {
      String h = SpecReviewMerge.blockHome(merged, refl, SpecPaths.parentPath(path), false);
      return h != null ? h : rootContent();
    }

    String rootContent() {
      String root = SpecReviewMerge.rootOf(merged, refl);
      SpecRoot r = refl.rootForSegment(root);
      SpecClass cls = refl.classNamed(r == null ? null : r.type);
      SpecField content = SpecReviewMerge.classField(cls, "content", SpecFieldKind.CONTENT);
      return root + "/" + (content == null ? "content" : refl.fieldSegment(content));
    }

    SpecThreeWayResult run() {
      structure();
      values();
      applyRenames();
      for (Map.Entry<String, List<String>> e : appends.entrySet()) {
        String value = merged.content(e.getKey());
        if (value == null) {
          value = "";
        }
        List<String> parts = new ArrayList<>();
        if (!value.isEmpty()) {
          parts.add(value);
        }
        parts.addAll(e.getValue());
        merged.setContent(e.getKey(), String.join("\n\n", parts));
      }
      return new SpecThreeWayResult(merged, report);
    }

    // --- structure: items added, removed and moved --------------------------------------------

    /** Where {@code side} holds base item {@code item}: its canonical item path there, or null when removed. */
    String whereIn(Side side, String item) {
      String id = idOfCanonical(item);
      if (item.equals(b.byId.get(id))) {
        return side.byId.get(id);
      }
      return side.canon.pathOf(item) == null ? null : item;
    }

    /** The identity of the list {@code side} holds its item {@code at} (canonical) in. */
    String listIdentity(Side side, String at) {
      return identity(side, side.canon.pathOf(listOfCanonical(at)));
    }

    boolean changed(Side s, String at, String baseSig) {
      return at != null
          && !SpecReviewMerge.itemSignature(s.doc, s.canon.pathOf(at)).equals(baseSig);
    }

    void structure() {
      List<String> baseItems = new ArrayList<>();
      for (String l : b.doc.listPaths()) {
        for (String i : b.doc.listItems(l)) {
          baseItems.add(b.canon.of(i));
        }
      }
      baseItems.sort((x, y) -> Integer.compare(hashCount(x), hashCount(y)));
      Set<String> gone = new LinkedHashSet<>();
      for (String item : baseItems) {
        if (SpecReviewMerge.underAny(item, gone)) {
          continue;
        }
        String baseList = listOfCanonical(item);
        String inOurs = whereIn(us, item);
        String inTheirs = inScope(item) ? whereIn(th, item) : inOurs;
        Side theirSide = inScope(item) ? th : us;
        String baseSig = SpecReviewMerge.itemSignature(b.doc, b.canon.pathOf(item));
        String listO = inOurs == null ? null : listIdentity(us, inOurs);
        String listT = inTheirs == null ? null : listIdentity(theirSide, inTheirs);
        String basePath = b.canon.pathOf(item);
        if (inOurs == null && inTheirs == null) {
          report.removed.add(new SpecThreeWayChange(basePath, null, "both", "removed"));
          gone.add(item);
        } else if (inTheirs == null) {
          String at = mergedPath(item);
          if (changed(us, inOurs, baseSig) || !Objects.equals(listO, baseList)) {
            keptRemovedByThem.add(item);
            append(
                homeOf(at),
                conflict(
                    "Item removed",
                    at,
                    "kept",
                    !Objects.equals(listO, baseList) ? "moved" : "changed",
                    "removed",
                    at));
          } else {
            merged.removeListItem(at);
            report.removed.add(new SpecThreeWayChange(basePath, null, "theirs", "removed"));
            gone.add(item);
          }
        } else if (inOurs == null) {
          if (changed(th, inTheirs, baseSig) || !Objects.equals(listT, baseList)) {
            String added = insertFromTheirs(inTheirs, th.doc, null, null);
            if (added != null) {
              keptRemovedByUs.add(item);
              append(
                  homeOf(added),
                  conflict(
                      "Item removed",
                      added,
                      "kept",
                      "removed",
                      !Objects.equals(listT, baseList) ? "moved" : "changed",
                      added));
            }
          } else {
            report.removed.add(new SpecThreeWayChange(basePath, null, "ours", "removed"));
            gone.add(item);
          }
        } else if (!Objects.equals(listO, listT)) {
          // Moved to another list on one side, or to different ones.
          if (Objects.equals(listO, baseList)) {
            moveToList(item, inTheirs);
          } else if (!Objects.equals(listT, baseList)) {
            String at = mergedPath(item);
            append(
                homeOf(at),
                conflict(
                    "Item moved",
                    at,
                    "in " + baseList,
                    "moved to " + listO,
                    "moved to " + listT,
                    at));
          } else {
            report.moved.add(new SpecThreeWayChange(mergedPath(item), null, "ours", "moved"));
          }
        } else if (!Objects.equals(listO, baseList)) {
          report.moved.add(new SpecThreeWayChange(mergedPath(item), null, "both", "moved"));
        }
      }

      // Items added; order within each base list.
      Set<String> listSet = new LinkedHashSet<>();
      for (String l : th.doc.listPaths()) {
        listSet.add(th.canon.of(l));
      }
      List<String> lists = new ArrayList<>(listSet);
      lists.sort((x, y) -> Integer.compare(hashCount(x), hashCount(y)));
      for (String list : lists) {
        addedItems(list);
      }
      for (String l : b.doc.listPaths()) {
        order(b.canon.of(l));
      }
      Set<String> theirIds = new HashSet<>();
      for (String l : th.doc.listPaths()) {
        for (String i : th.doc.listItems(l)) {
          theirIds.add(identity(th, i));
        }
      }
      for (String l : us.doc.listPaths()) {
        for (String i : us.doc.listItems(l)) {
          String id = us.canon.idOf(i);
          if (b.byId.containsKey(id) || b.canon.pathOf(us.canon.of(i)) != null) {
            continue;
          }
          Set<String> addedCanon = new LinkedHashSet<>();
          for (SpecThreeWayChange a : report.added) {
            addedCanon.add(us.canon.of(a.path));
          }
          if (SpecReviewMerge.underAny(us.canon.of(i), addedCanon)) {
            continue;
          }
          String at = mergedPath(identity(us, i));
          if (at == null) {
            continue;
          }
          report.added.add(
              new SpecThreeWayChange(
                  at, null, theirIds.contains(identity(us, i)) ? "both" : "ours", "added"));
        }
      }
    }

    /**
     * Adds item {@code item} of {@code src} (canonical in theirs) to its merged list, after the
     * item that precedes it in theirs, with everything under it as {@code src} holds it at {@code
     * srcPath} (null: {@code item} in theirs); answers its merged path, or null when the merged
     * document lacks the list's parent.
     */
    String insertFromTheirs(String item, SpecDocument src, String srcPath, String sectionId) {
      String list = listOfCanonical(item);
      String listPath = mergedPath(identity(th, th.canon.pathOf(list)));
      if (listPath == null) {
        return null;
      }
      List<String> theirsItems = th.items(list);
      int k = theirsItems.indexOf(item);
      List<String> ids = new ArrayList<>(merged.listItems(listPath));
      String anchor = null;
      for (int x = k - 1; x >= 0; x--) {
        String at = mergedPath(identity(th, th.canon.pathOf(theirsItems.get(x))));
        if (at != null && ids.contains(at)) {
          anchor = at;
          break;
        }
      }
      int at = anchor == null ? 0 : ids.indexOf(anchor) + 1;
      String path =
          merged.addListItem(listPath, sectionId != null ? sectionId : idOfCanonical(item));
      if (at < ids.size()) {
        path = merged.moveListItem(o.model, path, at).path;
      }
      SpecReviewMerge.copyItem(
          src, srcPath != null ? srcPath : th.canon.pathOf(item), merged, path, null, refl);
      fromTheirs.add(path);
      return path;
    }

    /** Moves the merged item of base item {@code item} to the list they moved it to. */
    void moveToList(String item, String theirsItem) {
      String from = mergedPath(item);
      SpecDocument snapshot = SpecReviewMerge.copyDocument(merged);
      merged.removeListItem(from);
      String to = insertFromTheirs(theirsItem, snapshot, from, null);
      if (to == null) {
        merged.loadJson(snapshot.toJson());
        return;
      }
      report.moved.add(new SpecThreeWayChange(to, null, "theirs", "moved"));
    }

    /** Takes the items they added to {@code list} (canonical). */
    void addedItems(String list) {
      if (!inScope(list)) {
        return;
      }
      List<String> theirs = th.items(list);
      if (theirs == null) {
        return;
      }
      List<String> ours = us.items(list);
      for (String item : theirs) {
        String id = idOfCanonical(item);
        if (b.byId.containsKey(id) || b.canon.pathOf(item) != null) {
          continue;
        }
        String theirSig = SpecReviewMerge.itemSignature(th.doc, th.canon.pathOf(item));
        if (ours != null && ours.contains(item)) {
          // Both added an item under this id: alike, one item; different, the ids collided and
          // theirs is added beside ours under a new id.
          if (SpecReviewMerge.itemSignature(us.doc, us.canon.pathOf(item)).equals(theirSig)) {
            continue;
          }
          String fresh = freshId(id);
          String at = insertFromTheirs(item, th.doc, null, fresh);
          if (at != null) {
            colliding.add(item);
            renames.put(id, fresh);
            report.added.add(new SpecThreeWayChange(at, null, "theirs", "added"));
            report.renamed.add(new SpecThreeWayRename(id, fresh, at));
          }
          continue;
        }
        // Ours added the same item to another list: it is there already.
        String elsewhere = us.byId.get(id);
        if (elsewhere != null
            && SpecReviewMerge.itemSignature(us.doc, us.canon.pathOf(elsewhere))
                .equals(theirSig)) {
          continue;
        }
        String at = insertFromTheirs(item, th.doc, null, null);
        if (at != null) {
          report.added.add(new SpecThreeWayChange(at, null, "theirs", "added"));
        }
      }
    }

    private List<String> kept(Side s, String list, List<String> baseIds) {
      List<String> out = new ArrayList<>();
      List<String> items = s.items(list);
      if (items == null) {
        return out;
      }
      for (String i : items) {
        if (baseIds.contains(i)) {
          out.add(i);
        }
      }
      return out;
    }

    private static List<String> only(List<String> l, List<String> keep) {
      List<String> out = new ArrayList<>();
      for (String i : l) {
        if (keep.contains(i)) {
          out.add(i);
        }
      }
      return out;
    }

    private static String before(List<String> l, String id) {
      int k = l.indexOf(id);
      return k == 0 ? null : l.get(k - 1);
    }

    /** Applies their moves within the base list {@code list} (canonical). */
    void order(String list) {
      if (!inScope(list)) {
        return;
      }
      String listPath = mergedPath(list);
      List<String> baseIds = b.items(list);
      if (listPath == null || baseIds == null) {
        return;
      }
      List<String> ok = kept(us, list, baseIds);
      List<String> tk = kept(th, list, baseIds);
      List<String> keptBase = new ArrayList<>();
      for (String i : baseIds) {
        if (ok.contains(i) && tk.contains(i)) {
          keptBase.add(i);
        }
      }
      List<String> ok2 = only(ok, keptBase);
      List<String> tk2 = only(tk, keptBase);
      Set<String> movedO = SpecReviewMerge.moved(keptBase, ok2);
      Set<String> movedT = SpecReviewMerge.moved(keptBase, tk2);
      for (String id : movedO) {
        if (!movedT.contains(id)) {
          report.moved.add(new SpecThreeWayChange(mergedPath(id), null, "ours", "moved"));
        }
      }
      for (String id : tk2) {
        if (!movedT.contains(id)) {
          continue;
        }
        String at = mergedPath(id);
        if (movedO.contains(id)) {
          if (Objects.equals(before(ok2, id), before(tk2, id))) {
            report.moved.add(new SpecThreeWayChange(at, null, "both", "moved"));
            continue;
          }
          append(
              homeOf(at),
              conflict(
                  "Item moved",
                  at,
                  "position " + (keptBase.indexOf(id) + 1),
                  "moved to position " + (ok2.indexOf(id) + 1),
                  "moved to position " + (tk2.indexOf(id) + 1),
                  at));
          continue;
        }
        // Theirs alone moved it: after its predecessor in theirs.
        int k = tk2.indexOf(id);
        List<String> items = merged.listItems(listPath);
        int to = 0;
        for (int x = k - 1; x >= 0; x--) {
          String pp = mergedPath(tk2.get(x));
          if (pp != null && !pp.equals(at) && items.contains(pp)) {
            List<String> without = new ArrayList<>(items);
            without.remove(at);
            to = without.indexOf(pp) + 1;
            break;
          }
        }
        merged.moveListItem(o.model, at, to);
        report.moved.add(new SpecThreeWayChange(mergedPath(id), null, "theirs", "moved"));
      }
    }

    // --- values ---------------------------------------------------------------------------------

    private Map<String, String> read(Side s) {
      SpecDocument d = s.doc;
      Map<String, String> out = new HashMap<>();
      for (String p : d.contentPaths()) {
        out.put(key(s, "c", p, null), d.content(p));
      }
      for (String p : d.formPaths()) {
        for (String f : d.formFieldNames(p)) {
          out.put(key(s, "f", p, f), d.formField(p, f));
        }
      }
      for (String p : d.headlinePaths()) {
        out.put(key(s, "h", p, null), d.headline(p));
      }
      for (String p : d.codeSpecPaths()) {
        out.put(key(s, "s", p, null), d.codeSpec(p));
      }
      for (String p : d.unitsPaths()) {
        out.put(key(s, "u", p, null), d.units(p));
      }
      for (String p : d.changesPaths()) {
        out.put(key(s, "x", p, null), String.join(",", d.changes(p)));
      }
      return out;
    }

    private String key(Side s, String kind, String path, String field) {
      return kind + "\u0000" + identity(s, path) + "\u0000" + (field == null ? "" : field);
    }

    private static String kindOf(String from, String to) {
      return from == null ? "added" : to == null ? "removed" : "changed";
    }

    private String seen(String kind, String v) {
      return v == null || kind.equals("x") || o.view == null ? v : o.view.apply(v);
    }

    void values() {
      Map<String, String> bv = read(b);
      Map<String, String> ov = read(us);
      Map<String, String> tv = read(th);
      Set<String> keySet = new TreeSet<>(bv.keySet());
      keySet.addAll(ov.keySet());
      keySet.addAll(tv.keySet());
      for (String k : keySet) {
        String[] parts = k.split("\u0000", -1);
        String kind = parts[0];
        String node = parts[1];
        String field = parts[2].isEmpty() ? null : parts[2];
        String rawBase = bv.get(k);
        String rawOurs = ov.get(k);
        String rawTheirs = inScope(node) ? tv.get(k) : rawOurs;
        // An item one side removed and the other kept changed stands as the keeping side holds it.
        if (SpecReviewMerge.underAny(node, keptRemovedByThem)) {
          rawTheirs = rawOurs;
        }
        if (SpecReviewMerge.underAny(node, keptRemovedByUs)) {
          rawOurs = rawTheirs;
        }
        // Their item under a colliding id was added under a new one.
        if (SpecReviewMerge.underAny(node, colliding)) {
          rawTheirs = rawOurs;
        }
        if (kind.equals("x") && !o.mergeChangeIds) {
          continue;
        }
        String base = seen(kind, rawBase);
        String ours = seen(kind, rawOurs);
        String theirs = seen(kind, rawTheirs);
        String label;
        switch (kind) {
          case "h":
            label = "headline";
            break;
          case "s":
            label = "codeSpec";
            break;
          case "u":
            label = "units";
            break;
          case "x":
            label = "changes";
            break;
          default:
            label = field;
        }
        String path = mergedPath(node);
        if (path == null) {
          continue;
        }
        if (Objects.equals(ours, theirs)) {
          if (!Objects.equals(ours, base)) {
            String from =
                SpecReviewMerge.underAny(node, keptRemovedByThem)
                        || SpecReviewMerge.underAny(node, colliding)
                    ? "ours"
                    : SpecReviewMerge.underAny(node, keptRemovedByUs) ? "theirs" : "both";
            report.merged.add(new SpecThreeWayChange(path, label, from, kindOf(base, ours)));
          }
          continue;
        }
        if (Objects.equals(theirs, base)) {
          report.merged.add(new SpecThreeWayChange(path, label, "ours", kindOf(base, ours)));
          continue;
        }
        if (kind.equals("x")) {
          mergeChanges(path, base, ours, theirs);
          continue;
        }
        // A derived value both sides changed is no conflict: ours stands.
        if (kind.equals("f") && !Objects.equals(ours, base) && isDerived(path, field)) {
          report.merged.add(new SpecThreeWayChange(path, label, "ours", kindOf(base, ours)));
          continue;
        }
        if (Objects.equals(ours, base)) {
          put(kind, path, field, rawTheirs);
          report.merged.add(new SpecThreeWayChange(path, label, "theirs", kindOf(base, theirs)));
          continue;
        }
        // Both changed, differently: the base (or ours) stays, and a block.
        put(kind, path, field, o.conflictKeepsOurs ? rawOurs : rawBase);
        switch (kind) {
          case "c":
            mergeContent(
                path,
                rawBase == null ? "" : rawBase,
                rawOurs == null ? "" : rawOurs,
                rawTheirs == null ? "" : rawTheirs);
            break;
          case "f":
            append(
                path,
                conflict(
                    SpecReviewMerge.isText(refl, path, field)
                        ? "Conflicting changes"
                        : "Value changed",
                    path + " " + field,
                    nz(base),
                    nz(ours),
                    nz(theirs),
                    path,
                    field,
                    null));
            break;
          case "h":
            append(
                homeOf(path),
                conflict(
                    "Headline changed",
                    path,
                    nz(base),
                    nz(ours),
                    nz(theirs),
                    path,
                    "headline",
                    null));
            break;
          default:
            append(
                homeOf(path),
                conflict(
                    "Value changed",
                    path + " " + label,
                    nz(base),
                    nz(ours),
                    nz(theirs),
                    path,
                    label,
                    null));
        }
      }
    }

    private static String nz(String s) {
      return s == null ? "" : s;
    }

    /** Whether {@code field} of the form at {@code path} is derived ({@code Field.derivedFrom}). */
    boolean isDerived(String path, String field) {
      SpecResolution res = refl.resolve(path);
      if (res == null || res.field == null || res.field.formFields == null) {
        return false;
      }
      for (FormFieldSpec f : res.field.formFields) {
        if (f.name.equals(field)) {
          return f.derivedFrom != null;
        }
      }
      return false;
    }

    /**
     * A new id for their item that collided with ours on {@code id}: the same stem, numbered above
     * every id of that stem in the merged document, in theirs and in the base.
     */
    String freshId(String id) {
      Matcher sm = STEM.matcher(id);
      sm.matches();
      String stem = sm.group(1);
      long top = 0;
      Pattern pattern = Pattern.compile("^" + Pattern.quote(stem) + "(\\d+)$");
      for (SpecDocument d : List.of(merged, th.doc, b.doc)) {
        Side side = new Side(d, refl);
        for (String l : d.listPaths()) {
          for (String i : d.listItems(l)) {
            Matcher m = pattern.matcher(side.canon.idOf(i));
            if (m.find()) {
              top = Math.max(top, Long.parseLong(m.group(1)));
            }
          }
        }
      }
      for (String used : renames.values()) {
        Matcher m = pattern.matcher(used);
        if (m.find()) {
          top = Math.max(top, Long.parseLong(m.group(1)));
        }
      }
      return stem + (top + 1);
    }

    /** Carries {@link #renames} into the values of the items taken from them. */
    void applyRenames() {
      if (renames.isEmpty()) {
        return;
      }
      List<String> ids = new ArrayList<>(renames.keySet());
      ids.sort((x, y) -> Integer.compare(y.length(), x.length()));
      List<String> quoted = new ArrayList<>();
      for (String id : ids) {
        quoted.add(Pattern.quote(id));
      }
      Pattern token =
          Pattern.compile(
              "(?<![A-Za-z0-9_-])(" + String.join("|", quoted) + ")(?![A-Za-z0-9_-])");
      for (String p : new ArrayList<>(merged.contentPaths())) {
        if (!taken(p)) {
          continue;
        }
        String v = merged.content(p);
        String r = rename(token, v);
        if (!r.equals(v)) {
          merged.setContent(p, r);
        }
      }
      for (String p : new ArrayList<>(merged.formPaths())) {
        if (!taken(p)) {
          continue;
        }
        for (String f : new ArrayList<>(merged.formFieldNames(p))) {
          String v = merged.formField(p, f);
          String r = rename(token, v);
          if (!r.equals(v)) {
            merged.setFormField(p, f, r);
          }
        }
      }
    }

    private boolean taken(String p) {
      for (String t : fromTheirs) {
        if (SpecReviewMerge.under(p, t)) {
          return true;
        }
      }
      return false;
    }

    private String rename(Pattern token, String v) {
      Matcher m = token.matcher(v);
      StringBuilder sb = new StringBuilder();
      while (m.find()) {
        m.appendReplacement(sb, Matcher.quoteReplacement(renames.get(m.group(1))));
      }
      m.appendTail(sb);
      return sb.toString();
    }

    void put(String kind, String path, String field, String value) {
      String v = value == null ? "" : value;
      switch (kind) {
        case "c":
          merged.setContent(path, v);
          break;
        case "f":
          merged.setFormField(path, field, v);
          break;
        case "h":
          merged.setHeadline(path, v);
          break;
        case "s":
          merged.setCodeSpec(path, v);
          break;
        case "u":
          merged.setUnits(path, v);
          break;
        default:
          break;
      }
    }

    private static List<String> splitIds(String v) {
      return v == null || v.isEmpty() ? List.of() : List.of(v.split(",", -1));
    }

    /** Heading change ids, merged as sets. */
    void mergeChanges(String path, String base, String ours, String theirs) {
      List<String> b0 = splitIds(base);
      List<String> o0 = splitIds(ours);
      List<String> t0 = splitIds(theirs);
      List<String> out = new ArrayList<>();
      for (String x : o0) {
        if (!b0.contains(x) || t0.contains(x)) {
          out.add(x);
        }
      }
      for (String x : t0) {
        if (!b0.contains(x) && !o0.contains(x)) {
          out.add(x);
        }
      }
      merged.setChanges(path, out);
      report.merged.add(new SpecThreeWayChange(path, "changes", "both", "changed"));
    }

    private String view(String v) {
      return o.view == null ? v : o.view.apply(v);
    }

    private static List<String> units(String v) {
      List<String> out = new ArrayList<>();
      for (SpecReviewAnnotations.ReviewPiece p : SpecReviewAnnotations.reviewPieces(v)) {
        out.add(p.text);
      }
      return out;
    }

    /** A content value both sides changed: embedded as data, typed as a value, text by paragraph. */
    void mergeContent(String path, String base, String ours, String theirs) {
      SpecEmbeddedContent def = SpecEmbedded.specEmbeddedContentAt(o.model, path);
      if (def != null && mergeEmbedded(path, def, base, ours, theirs)) {
        return;
      }
      if (!SpecReviewMerge.isText(refl, path, null)) {
        append(outsideOf(path), conflict("Value changed", path, base, ours, theirs, path));
        return;
      }
      List<String> bu = units(view(base));
      List<String> ou = units(view(ours));
      List<String> tu = units(view(theirs));
      List<String> rb = units(base);
      List<String> ro = units(ours);
      List<String> rt = units(theirs);
      boolean aligned =
          rb.size() == bu.size() && ro.size() == ou.size() && rt.size() == tu.size();
      if (!aligned || bu.size() != ou.size() || bu.size() != tu.size()) {
        String keptText = o.conflictKeepsOurs ? ours : base;
        List<String> parts = new ArrayList<>();
        if (!keptText.isEmpty()) {
          parts.add(keptText);
        }
        parts.add(conflict("Conflicting changes", path, base, ours, theirs, path));
        merged.setContent(path, String.join("\n\n", parts));
        return;
      }
      List<String> out = new ArrayList<>();
      for (int u = 0; u < bu.size(); u++) {
        if (ou.get(u).equals(tu.get(u)) || tu.get(u).equals(bu.get(u))) {
          out.add(ro.get(u));
        } else if (ou.get(u).equals(bu.get(u))) {
          out.add(rt.get(u));
        } else {
          out.add(o.conflictKeepsOurs ? ro.get(u) : rb.get(u));
          out.add(
              conflict(
                  "Conflicting changes",
                  path + ", paragraph " + u,
                  rb.get(u),
                  ro.get(u),
                  rt.get(u),
                  path,
                  null,
                  u));
        }
      }
      merged.setContent(path, String.join("\n\n", out));
      report.merged.add(new SpecThreeWayChange(path, null, "both", "changed"));
    }

    private Object data(String raw) {
      String v = view(raw);
      if (v.isEmpty()) {
        return null;
      }
      if (SpecEmbedded.isEmbeddedRenditionText(v)) {
        return UNREAD;
      }
      SpecEmbeddedParse p = SpecEmbeddedParse.parse(v);
      return p.ok() ? p.value : UNREAD;
    }

    private String text(String path, Object v) {
      if (v == null) {
        return "";
      }
      String yaml = SpecEmbedded.writeEmbeddedYaml(v).stripTrailing();
      String canonical = SpecEmbedded.embeddedCanonicalText(o.model, path, yaml);
      return canonical != null ? canonical : yaml;
    }

    /** An embedded value both sides changed, merged as data; false when one of the three does not read. */
    boolean mergeEmbedded(
        String path, SpecEmbeddedContent def, String base, String ours, String theirs) {
      Object bd = data(base);
      Object od = data(ours);
      Object td = data(theirs);
      if (bd == UNREAD || od == UNREAD || td == UNREAD) {
        return false;
      }
      List<String> places = new ArrayList<>();
      Object withBase = mergeData(bd, od, td, def.itemKey, "", places, "base");
      if (places.isEmpty()) {
        merged.setContent(path, text(path, withBase));
        report.merged.add(new SpecThreeWayChange(path, null, "both", "changed"));
        return true;
      }
      Object withOurs = mergeData(bd, od, td, def.itemKey, "", new ArrayList<>(), "ours");
      Object withTheirs = mergeData(bd, od, td, def.itemKey, "", new ArrayList<>(), "theirs");
      // The YAML holds no block: the value keeps the base's places (or ours), and the block, at
      // the nearest ancestor's content, names the value.
      merged.setContent(path, o.conflictKeepsOurs ? ours : text(path, withBase));
      append(
          outsideOf(path),
          conflict(
              "Conflicting changes",
              path,
              text(path, withBase),
              text(path, withOurs),
              text(path, withTheirs),
              path));
      return true;
    }
  }

  private static Object pick(String prefer, Object base, Object ours, Object theirs) {
    switch (prefer) {
      case "ours":
        return ours;
      case "theirs":
        return theirs;
      default:
        return base;
    }
  }

  /**
   * {@code ours} and {@code theirs} (JSON data) merged against {@code base}: a keyed list's entries
   * by {@code itemKey}, a mapping's entries by key, any other value whole. A place both changed
   * differently takes {@code prefer}'s value and is added to {@code places} as its pointer.
   */
  @SuppressWarnings("unchecked")
  private static Object mergeData(
      Object base,
      Object ours,
      Object theirs,
      String itemKey,
      String at,
      List<String> places,
      String prefer) {
    if (j(ours).equals(j(theirs)) || j(theirs).equals(j(base))) {
      return ours;
    }
    if (j(ours).equals(j(base))) {
      return theirs;
    }
    if (ours instanceof Map && theirs instanceof Map && (base == null || base instanceof Map)) {
      Map<Object, Object> bm = base == null ? Collections.emptyMap() : (Map<Object, Object>) base;
      Map<Object, Object> om = (Map<Object, Object>) ours;
      Map<Object, Object> tm = (Map<Object, Object>) theirs;
      Map<String, Object> out = new LinkedHashMap<>();
      Set<Object> keys = new LinkedHashSet<>(om.keySet());
      keys.addAll(tm.keySet());
      for (Object k : keys) {
        boolean inO = om.containsKey(k);
        boolean inT = tm.containsKey(k);
        Object v =
            mergeData(
                bm.get(k),
                inO ? om.get(k) : null,
                inT ? tm.get(k) : null,
                null,
                at + "/" + k,
                places,
                prefer);
        boolean removed =
            (!inO && bm.containsKey(k) && j(tm.get(k)).equals(j(bm.get(k))))
                || (!inT && bm.containsKey(k) && j(om.get(k)).equals(j(bm.get(k))));
        if (!removed && v != null) {
          out.put(String.valueOf(k), v);
        }
      }
      return out;
    }
    if (itemKey != null
        && ours instanceof List
        && theirs instanceof List
        && (base == null || base instanceof List)) {
      List<List<Object>> all = new ArrayList<>();
      all.add((List<Object>) ours);
      all.add((List<Object>) theirs);
      if (base instanceof List) {
        all.add((List<Object>) base);
      }
      for (List<Object> l : all) {
        for (Object e : l) {
          if (keyOf(e, itemKey) == null) {
            places.add(at);
            return pick(prefer, base, ours, theirs);
          }
        }
      }
      Map<String, Object> bk = byKey(base == null ? List.of() : (List<Object>) base, itemKey);
      Map<String, Object> ok = byKey((List<Object>) ours, itemKey);
      Map<String, Object> tk = byKey((List<Object>) theirs, itemKey);
      List<Object> out = new ArrayList<>();
      List<String> order = new ArrayList<>(ok.keySet());
      for (String k : tk.keySet()) {
        if (!ok.containsKey(k)) {
          order.add(k);
        }
      }
      for (String k : order) {
        boolean inO = ok.containsKey(k);
        boolean inT = tk.containsKey(k);
        boolean inB = bk.containsKey(k);
        if (inB && !inO && j(tk.get(k)).equals(j(bk.get(k)))) {
          continue;
        }
        if (inB && !inT && j(ok.get(k)).equals(j(bk.get(k)))) {
          continue;
        }
        if (inB && (!inO || !inT)) {
          // Removed on one side, changed on the other.
          places.add(at + "/" + k);
          Object v = pick(prefer, bk.get(k), ok.get(k), tk.get(k));
          if (v != null) {
            out.add(v);
          }
          continue;
        }
        out.add(mergeData(bk.get(k), ok.get(k), tk.get(k), null, at + "/" + k, places, prefer));
      }
      return out;
    }
    places.add(at);
    return pick(prefer, base, ours, theirs);
  }

  @SuppressWarnings("unchecked")
  private static String keyOf(Object e, String itemKey) {
    if (e instanceof Map && ((Map<Object, Object>) e).containsKey(itemKey)) {
      return String.valueOf(((Map<Object, Object>) e).get(itemKey));
    }
    return null;
  }

  private static Map<String, Object> byKey(List<Object> l, String itemKey) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (Object e : l) {
      String k = keyOf(e, itemKey);
      if (k != null) {
        out.put(k, e);
      }
    }
    return out;
  }

  /** The highest {@code X-<n>} of the conflict blocks {@code doc} holds already. */
  static int highestConflictId(SpecDocument doc) {
    int n = 0;
    for (String p : doc.contentPaths()) {
      Matcher m = CONFLICT_ID.matcher(doc.content(p));
      while (m.find()) {
        int k = Integer.parseInt(m.group(1));
        if (k > n) {
          n = k;
        }
      }
    }
    return n;
  }
}
