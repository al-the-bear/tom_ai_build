package tom_som_runtime;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * {@code backfill}: the accepted end state of the Phase 3 documents, carried
 * into the Blueprint (DP-part-operations-2). A port of
 * {@code tom_som_dart_runtime/lib/src/spec_backfill.dart} (and the TypeScript,
 * JavaScript, Python and Go {@code spec_backfill} modules); it reads the
 * comparison internals of {@link SpecSetCheck}.
 */
public final class SpecBackfill {
  private SpecBackfill() {}

  /** {@link #backfill(SpecDocumentSet, SpecBackfillOptions)} with the default options. */
  public static SpecBackfillResult backfill(SpecDocumentSet set) {
    return backfill(set, new SpecBackfillOptions());
  }

  /**
   * Carries the end state of the Phase 3 documents into the Blueprint, as plain
   * values: for every shared place whose holder is the Phase 3 document, the
   * holder's value — a differing or missing value written, a value the Phase 3
   * document emptied cleared, an element only in the Phase 3 document added
   * (with its stored section id, after its nearest preceding neighbour the
   * Blueprint holds, or first), an element only in the Blueprint removed
   * (DP-part-operations-3).
   *
   * <p>It leaves {@code detailOnly} places, a {@code heldHere} place the
   * documents disagree on, an element that under {@code subset} may be added,
   * and every finding across two documents: each is listed in
   * {@link SpecBackfillResult#left} with the reason.
   *
   * <p>It refuses a set holding any inline mark or annotation block
   * ({@link SpecBackfillError}, {@code setHasMarks}, the places named). It
   * writes only the Blueprint; when it changed anything it adds one entry to the
   * Blueprint's revision history (the {@code RVENT} list) naming the pairs, and
   * rewrites the Blueprint's derived places ({@code deriveFields}, plain). A
   * second run right after the first writes nothing.
   *
   * <p>The Phase 3 documents are compared as derived: each a copy with its
   * derived places derived and its {@code inverseOf} ends completed across the
   * set (an end whose other end another Phase 3 document holds gets the id that
   * end names), as the Blueprint, which holds both ends in one document,
   * derives them after the write. The documents themselves are not changed;
   * the links across two documents are still listed as left, read in the
   * documents as they are.
   */
  public static SpecBackfillResult backfill(SpecDocumentSet set, SpecBackfillOptions options) {
    Set<String> scope = SpecDocumentSet.pairScope(options.pairs);
    String bpName = set.nameOf(set.blueprintRoot);
    if (bpName == null) {
      throw new SpecBackfillError(
          SpecBackfillError.NO_BLUEPRINT, List.of(), "the set holds no Blueprint");
    }
    if (options.changes != null) {
      SpecChangeMarks.ReleaseViews views = SpecChangeMarks.specReleaseViews(set);
      SpecBackfillOptions plain = new SpecBackfillOptions();
      plain.pairs = options.pairs;
      plain.path = options.path;
      plain.author = options.author;
      plain.date = options.date;
      SpecBackfillResult r = backfill(views.views, plain);
      SpecDocument target;
      if (options.dryRun) {
        target = new SpecDocument();
        target.loadJson(set.get(bpName).toJson());
      } else {
        target = set.get(bpName);
      }
      if (!r.changes.isEmpty()) {
        new SpecChangeWriter(target, options.changes, set.model, null)
            .adopt(r.blueprint, views.befores.get(bpName), r.renamed);
      }
      return new SpecBackfillResult(target, r.changes, r.left, r.renamed);
    }
    SpecReflection refl = set.refl;

    // No review in progress.
    List<SpecSyncPlace> marked = new ArrayList<>();
    for (String name : set.names()) {
      SpecDocument doc = set.get(name);
      String rootType = set.rootOf(name);
      String root = "";
      for (SpecRoot r : refl.model.roots) {
        if (r.type.equals(rootType)) {
          root = refl.rootSegment(r);
          break;
        }
      }
      Set<String> seen = new HashSet<>();
      for (SpecReviewAnnotation a : new SpecReviewAnnotations(doc, null).list()) {
        if (!seen.add(a.path + "#" + SpecSetCheck.or(a.field))) {
          continue;
        }
        marked.add(new SpecSyncPlace(name, root, a.path, a.field, null, false));
      }
    }
    if (!marked.isEmpty()) {
      throw new SpecBackfillError(
          SpecBackfillError.SET_HAS_MARKS,
          marked,
          "the set holds " + marked.size() + " value(s) with inline marks or "
              + "annotation blocks; backfill carries the end state of an accepted "
              + "review, so decide them first");
    }

    SpecDocument bpDoc = set.get(bpName);
    SpecDocument target = bpDoc;
    if (options.dryRun) {
      target = new SpecDocument();
      target.loadJson(bpDoc.toJson());
    }
    // The Blueprint is compared with the Phase 3 documents as derived: the
    // Blueprint's own derivation, run after the write, would otherwise put back
    // what the comparison removed, and every run would undo the one before.
    // The run's date: the revision entry's day, and the date every derivation
    // of the run writes into the ids it generates.
    String date =
        options.date == null || options.date.isEmpty() ? LocalDate.now().toString() : options.date;
    SpecDocumentSet derived = derivedPhase3(set, bpName, date);
    SpecSetCheck c = new SpecSetCheck(derived);
    int index = 0;
    for (SpecSyncPair p : derived.pairs()) {
      if (scope == null || scope.contains(p.sectionId)) {
        c.comparePair(p, index);
      }
      index++;
    }
    c.compareLinkRows(scope, index++);
    // The links across two documents are the agent's; they are listed as left,
    // read in the documents as they are.
    SpecSetCheck cross = new SpecSetCheck(set);
    cross.crossChecks(scope, index);
    c.out.addAll(cross.out);
    c.out.sort(
        (a, b) -> {
          if (a.order != b.order) {
            return Integer.compare(a.order, b.order);
          }
          int k = a.key.compareTo(b.key);
          return k != 0 ? k : Integer.compare(a.finding.code.ordinal(), b.finding.code.ordinal());
        });

    String path = options.path == null || options.path.isEmpty() ? null : options.path;
    // The Blueprint before the run: an id a derived list loses because the run
    // removed its row follows the rows; any other stays and is reported.
    SpecDocument baseline = new SpecDocument();
    baseline.loadJson(target.toJson());
    Writer w = new Writer(derived, target, bpName);
    List<SpecBackfillLeft> left = new ArrayList<>();
    List<SpecSetFound> apply = new ArrayList<>();
    for (SpecSetFound o : c.out) {
      SpecSyncFinding f = o.finding;
      if (path != null && !f.blueprint.path.equals(path) && !f.blueprint.path.startsWith(path + "/")) {
        continue;
      }
      if (f.resolution == SpecSyncResolution.BACKFILL) {
        apply.add(o);
        continue;
      }
      String reason = f.resolution.value;
      if (f.holder == SpecSyncHolder.BLUEPRINT) {
        reason = SpecBackfillLeft.HELD_HERE;
      } else if (f.code == SpecSyncCode.SHARED_ELEMENT_MAY_BE_ADDED) {
        reason = SpecBackfillLeft.MAY_BE_ADDED;
      }
      left.add(new SpecBackfillLeft(f, reason));
    }
    w.apply(apply);
    Map<String, String> renamed = null;
    if (!w.changes.isEmpty()) {
      String author = options.author == null || options.author.isEmpty() ? null : options.author;
      w.revisionEntry(author, date);
      // The rows were just levelled from the document that holds them: no row
      // is proposed for a derived reference list, and only the ids whose rows
      // the run removed leave it. The derivation stays inside the pairs / path.
      SpecDeriveOptions plain = SpecDeriveOptions.plain();
      plain.at = date;
      plain.proposeUnbackedRows = false;
      plain.baseline = baseline;
      plain.scope = scope(set, scope, path);
      SpecDeriveResult rederived = SpecDeriveFields.deriveFields(set.model, target, plain);
      // deriveFields ends with the lists numbered positionally: the changes made
      // before it name the paths the document holds now.
      w.renameChanges(rederived.renamed);
      renamed = rederived.renamed;
      for (SpecDeriveChange d : rederived.changes) {
        w.changes.add(
            new SpecBackfillChange("", SpecBackfillChange.DERIVED, d.path, d.field, d.oldValue, d.newValue));
      }
    }
    return new SpecBackfillResult(target, w.changes, left, renamed);
  }

  /**
   * {@code set} with each Phase 3 document replaced by a derived copy
   * ({@code deriveFields}, plain) whose {@code inverseOf} ends are also
   * completed across the set: an end whose other end is held in another Phase 3
   * document gets the id that end names, as the Blueprint, holding both ends in
   * one document, derives it. The documents of {@code set} are not changed; the
   * Blueprint is the same object. Derived on {@code day}, the run's date: a row
   * a derivation adds carries a generated id with its date code.
   */
  private static SpecDocumentSet derivedPhase3(SpecDocumentSet set, String bpName, String day) {
    Map<String, SpecDocument> copies = new LinkedHashMap<>();
    List<Map.Entry<String, SpecDocument>> entries = new ArrayList<>();
    for (String n : set.names()) {
      SpecDocument doc = set.get(n);
      if (!n.equals(bpName)) {
        SpecDocument copy = new SpecDocument();
        copy.loadJson(doc.toJson());
        doc = copy;
      }
      copies.put(n, doc);
      entries.add(Map.entry(n, doc));
    }
    SpecDocumentSet derived = new SpecDocumentSet(set.model, entries);
    derivePhase3(set.model, copies, bpName, day);
    // Each round adds the ids an end names back; a round that adds nothing
    // ends it. An added id can make a derivation inside its document, so each
    // round derives again. The rounds are bounded by the ids the set names.
    while (true) {
      SpecSetCheck check = new SpecSetCheck(derived);
      check.crossChecks(null, 0);
      boolean added = false;
      for (SpecSetFound o : check.out) {
        SpecSyncFinding f = o.finding;
        if (f.code != SpecSyncCode.CROSS_INVERSE_MISSING) {
          continue;
        }
        SpecSyncPlace d = f.detail;
        SpecDocument doc = copies.get(d.document);
        if (doc == null || d.document.equals(bpName) || d.field == null) {
          continue;
        }
        // Written where the end resolves to its form field, as inside one
        // document; an end whose entry holds no such place is the agent's.
        SpecResolution res = derived.refl.resolve(d.path);
        FormFieldSpec spec = null;
        if (res != null && res.field != null && res.field.formFields != null) {
          for (FormFieldSpec x : res.field.formFields) {
            if (x.name.equals(d.field)) {
              spec = x;
              break;
            }
          }
        }
        if (spec == null) {
          continue;
        }
        String stored = doc.formField(d.path, d.field);
        List<String> ids = SpecLinkValidator.linkIds(stored == null ? "" : stored);
        if (ids.contains(d.value)) {
          continue;
        }
        // A single-reference end already naming another id is not written: a
        // second id would break it.
        if (!ids.isEmpty() && !spec.multiple) {
          continue;
        }
        List<String> next = new ArrayList<>(ids);
        next.add(d.value);
        doc.setFormField(d.path, d.field, String.join(", ", next));
        added = true;
      }
      if (!added) {
        return derived;
      }
      derivePhase3(set.model, copies, bpName, day);
    }
  }

  private static void derivePhase3(
      SpecModel model, Map<String, SpecDocument> copies, String bpName, String day) {
    for (Map.Entry<String, SpecDocument> e : copies.entrySet()) {
      if (!e.getKey().equals(bpName)) {
        SpecDeriveOptions plain = SpecDeriveOptions.plain();
        plain.at = day;
        SpecDeriveFields.deriveFields(model, e.getValue(), plain);
      }
    }
  }

  /**
   * The Blueprint paths a run over {@code pairs} and {@code path} may write: the
   * selected pairs' Blueprint anchors, cut to {@code path}; {@code null}:
   * everywhere.
   */
  private static List<String> scope(SpecDocumentSet set, Set<String> pairs, String path) {
    if (pairs == null) {
      return path == null ? null : List.of(path);
    }
    List<String> out = new ArrayList<>();
    for (SpecSyncPair p : set.pairs()) {
      if (!pairs.contains(p.sectionId)) {
        continue;
      }
      if (path == null || underPath(p.blueprintAnchor, path)) {
        out.add(p.blueprintAnchor);
      } else if (underPath(path, p.blueprintAnchor)) {
        out.add(path);
      }
    }
    return out;
  }

  private static boolean underPath(String p, String of) {
    return p.equals(of) || p.startsWith(of + "/");
  }

  /**
   * The version after {@code v}: its last number raised by one ({@code 1.2} →
   * {@code 1.3}), {@code 1} when it is empty, {@code <v>.1} when it holds no
   * number.
   */
  public static String bump(String v) {
    int end = -1;
    for (int i = v.length() - 1; i >= 0; i--) {
      if (isDigit(v.charAt(i))) {
        end = i + 1;
        break;
      }
    }
    if (end < 0) {
      return v.isEmpty() ? "1" : v + ".1";
    }
    int start = end;
    while (start > 0 && isDigit(v.charAt(start - 1))) {
      start--;
    }
    long n;
    try {
      n = Long.parseLong(v.substring(start, end));
    } catch (NumberFormatException e) {
      return v + ".1";
    }
    return v.substring(0, start) + (n + 1) + v.substring(end);
  }

  private static boolean isDigit(char c) {
    return c >= '0' && c <= '9';
  }

  private static String listOf(String item) {
    return item.substring(0, item.lastIndexOf('-'));
  }

  private static String idInKey(String key) {
    return key.substring(key.lastIndexOf('[') + 1, key.length() - 1);
  }

  private static String rel(String key) {
    String body = key.substring(2);
    int hash = body.indexOf('#');
    return hash >= 0 ? body.substring(0, hash) : body;
  }

  /** The longest key of {@code mapped} that {@code path} is or lies beneath ({@code strict}: beneath only). */
  private static String longestPrefix(Map<String, String> mapped, String path, boolean strict) {
    String best = null;
    for (String from : mapped.keySet()) {
      boolean hit = path.startsWith(from + "/") || (!strict && path.equals(from));
      if (hit && (best == null || from.length() > best.length())) {
        best = from;
      }
    }
    return best;
  }

  /** The ids to add to one reference field. */
  private static final class Ids {
    final String pair;
    final List<String> add = new ArrayList<>();

    Ids(String pair) {
      this.pair = pair;
    }
  }

  private static final class Writer {
    final SpecDocumentSet set;
    final SpecDocument doc;
    final String name;
    final List<SpecBackfillChange> changes = new ArrayList<>();
    final Set<String> pairs = new HashSet<>();

    Writer(SpecDocumentSet set, SpecDocument doc, String name) {
      this.set = set;
      this.doc = doc;
      this.name = name;
    }

    void write(String pair, String path, String field, String value) {
      String old = SpecSetCheck.getValue(doc, path, field);
      if (old.strip().equals(value.strip())) {
        return;
      }
      SpecSetCheck.setValue(doc, path, field, value);
      pairs.add(pair);
      changes.add(new SpecBackfillChange(pair, SpecBackfillChange.VALUE, path, field, old, value));
    }

    String idOf(String item) {
      return SpecListOrder.itemId(set.refl, doc, item);
    }

    /**
     * The link rows: a converse the Phase 3 row says at least as much as goes,
     * a row held only at the other end comes in with every value the Phase 3
     * row holds, and a row held at both ends takes the Phase 3 type and text.
     * A row at neither end, or one saying more here, is the agent's and never
     * reaches this.
     */
    void applyLinkRows(List<SpecSetFound> found) {
      for (SpecSetFound o : found) {
        SpecSyncFinding f = o.finding;
        if (f.code != SpecSyncCode.SHARED_LINK_ROW_CONVERSE
            && f.code != SpecSyncCode.SHARED_LINK_ROW_ONLY_IN_BLUEPRINT) {
          continue;
        }
        if (!doc.removeListItem(f.blueprint.path)) {
          continue;
        }
        pairs.add(f.pair);
        changes.add(
            new SpecBackfillChange(
                f.pair, SpecBackfillChange.ELEMENT_REMOVED, f.blueprint.path, null,
                f.blueprint.valueOr(), ""));
      }
      for (SpecSetFound o : found) {
        SpecSyncFinding f = o.finding;
        if (f.code != SpecSyncCode.SHARED_LINK_ROW_DIFFERS) {
          continue;
        }
        write(f.pair, f.blueprint.path, f.blueprint.field, f.detail.valueOr());
      }
      for (SpecSetFound o : found) {
        SpecSyncFinding f = o.finding;
        if (f.code != SpecSyncCode.SHARED_LINK_ROW_MISSING) {
          continue;
        }
        SpecDocument source = set.get(f.detail.document);
        String row = f.detail.path;
        String item = doc.addListItem(f.blueprint.path);
        pairs.add(f.pair);
        changes.add(
            new SpecBackfillChange(
                f.pair, SpecBackfillChange.ELEMENT_ADDED, item, null, "", f.detail.valueOr()));
        for (String p : new ArrayList<>(source.formPaths())) {
          if (!p.equals(row) && !p.startsWith(row + "/")) {
            continue;
          }
          for (String field : new ArrayList<>(source.formFieldNames(p))) {
            String v = SpecSetCheck.or(source.formField(p, field));
            if (!v.isEmpty()) {
              doc.setFormField(item + p.substring(row.length()), field, v);
            }
          }
        }
        for (String p : new ArrayList<>(source.contentPaths())) {
          if (!p.equals(row) && !p.startsWith(row + "/")) {
            continue;
          }
          String v = SpecSetCheck.or(source.content(p));
          if (!v.isEmpty()) {
            doc.setContent(item + p.substring(row.length()), v);
          }
        }
        for (String p : new ArrayList<>(source.headlinePaths())) {
          if (!p.equals(row) && !p.startsWith(row + "/")) {
            continue;
          }
          String v = SpecSetCheck.or(source.headline(p));
          if (!v.isEmpty()) {
            doc.setHeadline(item + p.substring(row.length()), v);
          }
        }
      }
    }

    void apply(List<SpecSetFound> found) {
      applyLinkRows(found);

      // Content only the Blueprint holds is the agent's (resolution agent):
      // nothing tells whether the Phase 3 document removed it or the Blueprint
      // gained it later, so no run removes or clears it.

      // 1. Values, and the ids of reference fields.
      Map<String, Ids> ids = new LinkedHashMap<>();
      for (SpecSetFound o : found) {
        SpecSyncFinding f = o.finding;
        if (o.key.startsWith("i:")) {
          continue;
        }
        String field = f.blueprint.field;
        String idKey = f.blueprint.path + "#" + SpecSetCheck.or(field);
        switch (f.code) {
          case SHARED_VALUE_DIFFERS:
          case SHARED_VALUE_DIFFERS_IN_WHITESPACE:
          case SHARED_VALUE_DIFFERS_IN_NOTATION:
          case SHARED_VALUE_MISSING:
            write(f.pair, f.blueprint.path, field, o.d.values.get(o.key).value);
            break;
          case SHARED_ELEMENT_MISSING:
            {
              Ids e = ids.computeIfAbsent(idKey, k -> new Ids(f.pair));
              if (!e.add.contains(f.detail.valueOr())) {
                e.add.add(f.detail.valueOr());
              }
              break;
            }
          default:
            break;
        }
      }
      for (Map.Entry<String, Ids> entry : ids.entrySet()) {
        Ids e = entry.getValue();
        String key = entry.getKey();
        int hash = key.lastIndexOf('#');
        String p = key.substring(0, hash);
        String field = key.substring(hash + 1);
        if (field.isEmpty()) {
          field = null;
        }
        List<String> now = new ArrayList<>();
        for (String s : SpecSetCheck.getValue(doc, p, field).split(",", -1)) {
          String t = s.strip();
          if (!t.isEmpty()) {
            now.add(t);
          }
        }
        for (String x : e.add) {
          if (!now.contains(x)) {
            now.add(x);
          }
        }
        write(e.pair, p, field, String.join(", ", now));
      }

      // 2. Elements only in the Phase 3 document come in, each with every value
      // the pair shares beneath it, then take their place.
      Map<String, List<String[]>> byList = new LinkedHashMap<>(); // list -> [id], with order
      Map<String, List<List<String>>> ordersByList = new LinkedHashMap<>();
      for (SpecSetFound o : found) {
        if (o.finding.code != SpecSyncCode.SHARED_ELEMENT_MISSING || !o.key.startsWith("i:")) {
          continue;
        }
        SpecSetSide d = o.d;
        String rel = o.key.substring(2);
        String id = idInKey(rel);
        String lst = o.finding.blueprint.path;
        String detailItem = d.items.get(rel);
        String item = doc.addListItem(lst, id);
        pairs.add(o.finding.pair);
        changes.add(
            new SpecBackfillChange(o.finding.pair, SpecBackfillChange.ELEMENT_ADDED, item, null, "", id));
        // Nested elements first (shortest key first), then the values.
        Map<String, String> mapped = new LinkedHashMap<>();
        mapped.put(detailItem, item);
        List<String> nested = new ArrayList<>();
        for (String k : d.itemKeys) {
          if (k.startsWith(rel + "/")) {
            nested.add(k);
          }
        }
        nested.sort((x, y) -> Integer.compare(x.length(), y.length()));
        for (String k : nested) {
          String dPath = d.items.get(k);
          String parentFrom = longestPrefix(mapped, dPath, true);
          if (parentFrom == null) {
            continue;
          }
          String parentTo = mapped.get(parentFrom);
          String seg = dPath.substring(parentFrom.length() + 1);
          mapped.put(dPath, doc.addListItem(parentTo + "/" + seg.substring(0, seg.lastIndexOf('-')), idInKey(k)));
        }
        for (Map.Entry<String, SpecSetValue> ve : d.values.entrySet()) {
          String r = rel(ve.getKey());
          if (!r.equals(rel) && !r.startsWith(rel + "/")) {
            continue;
          }
          SpecSetValue v = ve.getValue();
          String from = longestPrefix(mapped, v.path, false);
          if (from == null || v.value.isEmpty()) {
            continue;
          }
          SpecSetCheck.setValue(doc, mapped.get(from) + v.path.substring(from.length()), v.field, v.value);
        }
        // The detail list's order, by id.
        SpecDocument detailDoc = set.get(o.finding.detail.document);
        List<String> order = new ArrayList<>();
        for (String it : detailDoc.listItems(listOf(detailItem))) {
          order.add(SpecSetCheck.effectiveItemId(set.refl, detailDoc, it));
        }
        byList.computeIfAbsent(lst, k -> new ArrayList<>()).add(new String[] {id});
        ordersByList.computeIfAbsent(lst, k -> new ArrayList<>()).add(order);
      }
      // Each list takes its new elements in one reorder: an element goes after
      // its nearest preceding neighbour (in the Phase 3 order) the Blueprint
      // holds, or first.
      List<String> listOrder = new ArrayList<>(byList.keySet());
      Map<String, List<String>> orders = new HashMap<>();
      for (String lst : listOrder) {
        List<String[]> entries = byList.get(lst);
        List<List<String>> entryOrders = ordersByList.get(lst);
        Set<String> newIds = new HashSet<>();
        for (String[] a : entries) {
          newIds.add(a[0]);
        }
        List<String> items = doc.listItems(lst);
        List<String> orderNow = new ArrayList<>();
        for (String i : items) {
          if (!newIds.contains(idOf(i))) {
            orderNow.add(i);
          }
        }
        for (int n = 0; n < entries.size(); n++) {
          String aId = entries.get(n)[0];
          List<String> aOrder = entryOrders.get(n);
          String item = null;
          for (String i : items) {
            if (idOf(i).equals(aId)) {
              item = i;
              break;
            }
          }
          List<String> before;
          int at = aOrder.indexOf(aId);
          if (at >= 0) {
            before = aOrder.subList(0, at);
          } else if (!aOrder.isEmpty()) {
            before = aOrder.subList(0, aOrder.size() - 1);
          } else {
            before = List.of();
          }
          int pos = 0;
          for (int j = before.size() - 1; j >= 0; j--) {
            int k = -1;
            for (int m = 0; m < orderNow.size(); m++) {
              if (idOf(orderNow.get(m)).equals(before.get(j))) {
                k = m;
                break;
              }
            }
            if (k >= 0) {
              pos = k + 1;
              break;
            }
          }
          orderNow.add(pos, item);
        }
        orders.put(lst, orderNow);
      }
      // The lists numbered positionally; each change is reported at the place
      // it took.
      renameChanges(SpecListOrder.renumberLists(set.model, doc, orders));
    }

    /** {@code changes} carried through {@code renamed} (old item path → new). */
    void renameChanges(Map<String, String> renamed) {
      if (renamed.isEmpty()) {
        return;
      }
      for (int i = 0; i < changes.size(); i++) {
        SpecBackfillChange c = changes.get(i);
        String path = SpecListOrder.renamedPath(renamed, c.path);
        if (path.equals(c.path)) {
          continue;
        }
        changes.set(i, new SpecBackfillChange(c.pair, c.kind, path, c.field, c.oldValue, c.newValue));
      }
    }

    /**
     * One entry in the Blueprint's revision history naming the pairs: the
     * history entry of the run, its summary naming the backfill. Its author is
     * {@code author} when the caller names one ({@code null}: none), else the
     * newest entry's: the document's author stays the document's (the header's
     * is derived from the history).
     */
    void revisionEntry(String author, String date) {
      SpecReflection refl = set.refl;
      String lst = null;
      for (SpecSectionPosition p : SpecPlace.sectionPositions(refl, set.blueprintRoot)) {
        if (!p.isMember || p.member == null || p.member.kind != SpecFieldKind.LIST) {
          continue;
        }
        if (p.path.contains("-*")) {
          continue;
        }
        SpecClass el = refl.classNamed(p.member.elementType);
        if (el == null || !"RVENT".equals(el.sectionId)) {
          continue;
        }
        lst = p.path;
        break;
      }
      if (lst == null) {
        return;
      }
      List<String> items = doc.listItems(lst);
      String last =
          items.isEmpty() ? "" : SpecSetCheck.or(doc.formField(items.get(items.size() - 1) + "/content", "version"));
      String version = bump(last);
      String lastAuthor =
          items.isEmpty()
              ? ""
              : SpecSetCheck.or(doc.formField(items.get(items.size() - 1) + "/content", "author"))
                  .strip();
      String item = doc.addListItem(lst);
      List<String> names = new ArrayList<>();
      for (SpecSyncPair p : set.pairs()) {
        if (pairs.contains(p.sectionId) && !names.contains(p.sectionId)) {
          names.add(p.sectionId);
        }
      }
      List<String> others = new ArrayList<>();
      for (String n : set.names()) {
        if (!n.equals(name)) {
          others.add(n);
        }
      }
      String summary =
          "Backfilled from " + String.join(", ", others) + ": " + String.join(", ", names);
      doc.setFormField(item + "/content", "version", version);
      doc.setFormField(item + "/content", "date", date);
      doc.setFormField(item + "/content", "author", author != null ? author : lastAuthor);
      doc.setFormField(item + "/content", "summary", summary);
      changes.add(new SpecBackfillChange("", SpecBackfillChange.REVISION, item, null, "", version));
    }
  }
}
