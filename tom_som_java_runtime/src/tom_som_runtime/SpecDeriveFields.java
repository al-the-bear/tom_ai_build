package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.function.Supplier;

/**
 * {@code deriveFields}: the derived places of one document, written
 * ({@code tom_specs_model_rules.md} §9.7). A port of
 * {@code tom_som_dart_runtime/lib/src/spec_derive_fields.dart} (and the
 * TypeScript, JavaScript, Python and Go {@code spec_derive_fields} modules); it
 * applies the {@link SpecLinkFix} entries {@link SpecLinkValidator} collects, in
 * the order each records.
 */
public final class SpecDeriveFields {
  private SpecDeriveFields() {}

  /** {@link #deriveFields(SpecModel, SpecDocument, SpecDeriveOptions)} with the default options (marked, in place). */
  public static SpecDeriveResult deriveFields(SpecModel model, SpecDocument doc) {
    return deriveFields(model, doc, new SpecDeriveOptions());
  }

  /**
   * Recomputes the derived places of {@code doc} in three steps, each reading
   * the result of the one before:
   *
   * <ol>
   *   <li>the missing {@code inverseOf} ends inside the document, the missing
   *       {@code @ExtractsLinks} rows in {@code generate} mode, and the stale
   *       generated rows removed (a link row left with no value at all goes too);
   *   <li>{@code @DerivedFrom} values and lists, {@code @SummaryOf}
   *       {@code repeats}, and every {@code @SameAs} copy from its holder;
   *   <li>{@code countOf}, {@code productOf} and {@code rankOf}.
   * </ol>
   *
   * <p>Then each {@code @SameAs} copy's lists take their holder's order, and the
   * document's lists are numbered {@code <list>-1 … <list>-n}, so the result is
   * the document its YAML reads back as (SOM §12); the paths it reports are the
   * new ones, and {@link SpecDeriveResult#renamed} maps the old.
   *
   * <p>With {@link SpecDeriveOptions#marked} (a document under review) every
   * change is written as inline marks attributed to the author at the time
   * given, and values are read as proposed (pending marks accepted); without it
   * values are written plain. A change it cannot mark exactly is left as it was
   * and listed as {@code unmarkable}. It never writes another document. A second
   * run right after the first writes nothing. {@link SpecDeriveOptions#dryRun}
   * works on a copy.
   */
  public static SpecDeriveResult deriveFields(
      SpecModel model, SpecDocument doc, SpecDeriveOptions options) {
    SpecDocument target = doc;
    if (options.dryRun) {
      target = new SpecDocument();
      target.loadJson(doc.toJson());
    }
    if (options.changes != null) {
      return deriveInRelease(model, target, options);
    }
    Deriver d = new Deriver(model, target, options);
    if (options.baseline != null && !options.proposeUnbackedRows) {
      d.baselineValues =
          new SpecLinkValidator(model, options.baseline, d.readProposed).run().derivedValues;
    }
    d.run();
    Map<String, String> renamed = d.renumber();
    if (renamed.isEmpty()) {
      return new SpecDeriveResult(target, d.changes, d.unresolved, renamed);
    }
    List<SpecDeriveChange> changes = new ArrayList<>();
    for (SpecDeriveChange c : d.changes) {
      changes.add(
          new SpecDeriveChange(
              c.step, c.kind, SpecListOrder.renamedPath(renamed, c.path), c.field, c.oldValue,
              c.newValue));
    }
    List<SpecValidationError> unresolved = new ArrayList<>();
    for (SpecValidationError e : d.unresolved) {
      unresolved.add(
          new SpecValidationError(SpecListOrder.renamedPath(renamed, e.path), e.code, e.message));
    }
    return new SpecDeriveResult(target, changes, unresolved, renamed);
  }

  /** {@link #deriveFields} with {@link SpecDeriveOptions#changes}: the release write path. */
  private static SpecDeriveResult deriveInRelease(
      SpecModel model, SpecDocument target, SpecDeriveOptions options) {
    SpecChangeWriter writer = new SpecChangeWriter(target, options.changes, model, null);
    SpecDocument before = SpecChangeWriter.releaseView(target, model, null);
    SpecDocument view = new SpecDocument();
    view.loadJson(before.toJson());
    SpecDeriveOptions plain = new SpecDeriveOptions();
    plain.marked = false;
    plain.readProposed = true;
    plain.at = options.at;
    plain.proposeUnbackedRows = options.proposeUnbackedRows;
    plain.baseline = options.baseline;
    plain.scope = options.scope;
    SpecDeriveResult r = deriveFields(model, view, plain);
    // A place that follows the revision history (a lookup with `newest`, the header's version,
    // date and author) is written plain: the revision entry it follows is the change of record.
    Set<String> history = new SpecLinkValidator(model, view, true).run().historyPlaces;
    for (SpecDeriveChange c : r.changes) {
      if (c.field == null || !history.contains(c.path + "#" + c.field)) {
        continue;
      }
      String value = view.formField(c.path, c.field);
      String v = value == null ? "" : value;
      target.setFormField(c.path, c.field, v);
      before.setFormField(c.path, c.field, v);
    }
    if (!r.changes.isEmpty() || !r.renamed.isEmpty()) {
      writer.adopt(view, before, r.renamed);
    }
    return new SpecDeriveResult(target, r.changes, r.unresolved, r.renamed);
  }

  private static String blankToNull(String s) {
    return s == null || s.isEmpty() ? null : s;
  }

  private static final class Deriver {
    final SpecModel model;
    final SpecDocument doc;
    final boolean marked;
    /** See {@link SpecDeriveOptions#readProposed}. */
    final boolean readProposed;
    /** See {@link SpecDeriveOptions#proposeUnbackedRows}. */
    final boolean proposeUnbackedRows;
    final String author;
    final String at;
    final SpecReviewAnnotations api;
    final List<SpecDeriveChange> changes = new ArrayList<>();
    final List<SpecValidationError> unresolved = new ArrayList<>();
    final Set<String> unresolvedKeys = new HashSet<>();
    /** The derived values of the options' {@code baseline}, by {@code <path>#<field>}. */
    Map<String, String> baselineValues;
    /** See {@link SpecDeriveOptions#scope}; {@code null}: everywhere. */
    final List<String> scope;

    boolean inScope(String path) {
      if (scope == null) {
        return true;
      }
      for (String s : scope) {
        if (path.equals(s) || path.startsWith(s + "/")) {
          return true;
        }
      }
      return false;
    }

    Deriver(SpecModel model, SpecDocument doc, SpecDeriveOptions options) {
      this.model = model;
      this.doc = doc;
      this.marked = options.marked;
      this.readProposed = options.readProposed != null ? options.readProposed : options.marked;
      this.proposeUnbackedRows = options.proposeUnbackedRows;
      this.scope = options.scope == null ? null : new ArrayList<>(options.scope);
      this.author = blankToNull(options.author);
      this.at = blankToNull(options.at);
      String fixed = this.at;
      Supplier<String> clock = fixed == null ? null : () -> fixed;
      this.api = new SpecReviewAnnotations(doc, null, clock);
    }

    SpecLinkValidator check() {
      return new SpecLinkValidator(model, doc, readProposed, proposeUnbackedRows, baselineValues)
          .run();
    }

    void run() {
      // Step 1: link ends and rows. Removals first, so a row removed and a row
      // added for the same id do not cancel out.
      SpecLinkValidator v = check();
      List<SpecLinkFix> step1 = new ArrayList<>();
      for (SpecLinkFix f : v.fixes) {
        if (f.step == 1) {
          step1.add(f);
        }
      }
      for (SpecLinkFix f : step1) {
        if (f.kind.equals(SpecLinkFix.REMOVE_ROW)) {
          if (!inScope(f.path)) {
            continue;
          }
          removeRow(1, f.path, f.empty);
        }
      }
      for (SpecLinkFix f : step1) {
        if (!f.kind.equals(SpecLinkFix.REMOVE_ROW)) {
          apply(f, v);
        }
      }
      // A row step 1 added may need rows of its own — the other end of a
      // symmetric row proposed for an unbacked derived id: the additions again
      // until nothing moves. Removals are not repeated: a row whose values are
      // proposed for deletion reads as empty and must stay for the review.
      for (int round = 0; round < 4; round++) {
        int before = changes.size();
        v = check();
        for (SpecLinkFix f : v.fixes) {
          if (f.step == 1 && !f.kind.equals(SpecLinkFix.REMOVE_ROW)) {
            apply(f, v);
          }
        }
        if (changes.size() == before) {
          break;
        }
      }

      // Step 2: derived values and lists, then (reading them) the repeats and
      // the copies; again until nothing moves, which DERIVE-ACYCLIC bounds.
      for (int i = 0; i < 4; i++) {
        v = check();
        int before = changes.size();
        for (SpecLinkFix f : v.fixes) {
          if (f.step == 2 && !f.kind.equals(SpecLinkFix.COPY)) {
            apply(f, v);
          }
        }
        v = check();
        for (SpecLinkFix f : v.fixes) {
          if (f.kind.equals(SpecLinkFix.COPY)) {
            apply(f, v);
          }
        }
        if (changes.size() == before) {
          break;
        }
      }
      for (SpecValidationError e : v.errors) {
        if (e.code == SpecValidationCode.DERIVED_LOOKUP_MISS
            || (!proposeUnbackedRows
                && e.code == SpecValidationCode.DERIVED_VALUE_UNBACKED
                && inScope(e.path))) {
          addUnresolved(e);
        }
      }

      // Step 3: counts, products, ranks.
      for (SpecDerivedNumber n : SpecValidator.derivedNumbers(model, doc, readProposed)) {
        if (!inScope(n.path)) {
          continue;
        }
        write(3, n.path, n.field, n.value);
      }
    }

    /**
     * Puts each {@code @SameAs} copy's lists in its holder's order and numbers
     * the document's lists positionally, when it changed anything or a copy's
     * order differs; answers the item paths renamed.
     */
    Map<String, String> renumber() {
      SpecReflection refl = new SpecReflection(model);
      Map<String, List<String>> orders = new LinkedHashMap<>();
      for (String[] pair : check().sameAsPairs()) {
        String copy = pair[0];
        String holder = pair[1];
        for (String list : new ArrayList<>(doc.listPaths())) {
          if (!list.startsWith(copy + "/")) {
            continue;
          }
          String theirs = holderOf(refl, copy, holder, list);
          if (theirs == null) {
            continue;
          }
          Map<String, Integer> rank = new HashMap<>();
          List<String> holderItems = doc.listItems(theirs);
          for (int i = 0; i < holderItems.size(); i++) {
            rank.put(SpecListOrder.itemId(refl, doc, holderItems.get(i)), i);
          }
          List<String> items = new ArrayList<>(doc.listItems(list));
          Map<String, Integer> rankOf = new HashMap<>();
          for (String item : items) {
            Integer r = rank.get(SpecListOrder.itemId(refl, doc, item));
            rankOf.put(item, r == null ? rank.size() : r);
          }
          List<String> order = new ArrayList<>(items);
          // List.sort is stable: equal ranks keep the list's order.
          order.sort((a, b) -> Integer.compare(rankOf.get(a), rankOf.get(b)));
          if (!order.equals(items)) {
            orders.put(list, order);
          }
        }
      }
      if (changes.isEmpty() && orders.isEmpty()) {
        return new LinkedHashMap<>();
      }
      return SpecListOrder.renumberLists(model, doc, orders);
    }

    /** A copy's list → its holder's list, matching items by id on the way. */
    private String holderOf(SpecReflection refl, String copy, String holder, String copyList) {
      String c = copy;
      String h = holder;
      for (String seg : copyList.substring(copy.length() + 1).split("/", -1)) {
        c = c + "/" + seg;
        if (!isItem(c)) {
          h = h + "/" + seg;
          continue;
        }
        String id = SpecListOrder.itemId(refl, doc, c);
        String list = h + "/" + seg.substring(0, seg.lastIndexOf('-'));
        String match = null;
        for (String i : doc.listItems(list)) {
          if (SpecListOrder.itemId(refl, doc, i).equals(id)) {
            match = i;
            break;
          }
        }
        if (match == null) {
          return null;
        }
        h = match;
      }
      return h;
    }

    private boolean isItem(String path) {
      int dash = path.lastIndexOf('-');
      return dash > 0 && doc.listItems(path.substring(0, dash)).contains(path);
    }

    void addUnresolved(SpecValidationError e) {
      if (unresolvedKeys.add(e.code.value + " " + e.path + " " + e.message)) {
        unresolved.add(e);
      }
    }

    /**
     * Writes {@code value} at {@code path} / {@code field}: plainly, or marked
     * against the value there (compared from its original, so a change already
     * proposed is not proposed again).
     */
    void write(int step, String path, String field, String value) {
      String current = SpecSetCheck.getValue(doc, path, field);
      if (!marked) {
        String reading =
            readProposed ? SpecReviewAnnotations.applyInlineMarksText(current, true) : current;
        if (reading.strip().equals(value.strip())) {
          return;
        }
        SpecSetCheck.setValue(doc, path, field, value);
      } else {
        if (SpecReviewAnnotations.applyInlineMarksText(current, true).strip().equals(value.strip())) {
          return;
        }
        String original = SpecReviewAnnotations.applyInlineMarksText(current, false);
        if (!SpecReviewAnnotations.markChangeText(original, value).exact) {
          String what = field != null ? "form field \"" + field + "\"" : "the content";
          addUnresolved(
              new SpecValidationError(
                  path,
                  SpecValidationCode.UNMARKABLE,
                  what + " would become \"" + value + "\", a change that cannot "
                      + "be marked exactly; it is left for the agent"));
          return;
        }
        api.setMarked(path, field, value, author, at);
      }
      String now = SpecSetCheck.getValue(doc, path, field);
      if (!now.equals(current)) {
        changes.add(new SpecDeriveChange(step, SpecDeriveChange.VALUE, path, field, current, now));
      }
    }

    void addRow(int step, String lst, List<String> keys, Map<String, String> values) {
      String item = doc.addListItem(lst, newId(lst));
      changes.add(SpecDeriveChange.row(step, SpecDeriveChange.ROW_ADDED, item));
      for (String k : keys) {
        int hash = k.indexOf('#');
        String rel = hash >= 0 ? k.substring(0, hash) : k;
        String field = hash >= 0 ? k.substring(hash + 1) : null;
        write(step, item + "/" + rel, field, values.get(k));
      }
      reportRequiredGaps(item);
    }

    /**
     * The required fields of a row it added that no source gives: listed in
     * {@link #unresolved} ({@code missingRequiredField}), so the agent fills
     * them rather than the row failing the required-fields check unexplained.
     */
    void reportRequiredGaps(String item) {
      SpecReflection refl = new SpecReflection(model);
      for (String form : new TreeSet<>(doc.formPaths())) {
        if (!form.startsWith(item + "/")) {
          continue;
        }
        SpecResolution res = refl.resolve(form);
        if (res == null || res.field == null) {
          continue;
        }
        for (FormFieldSpec ff : res.field.formFields) {
          if (!ff.required) {
            continue;
          }
          String v = doc.formField(form, ff.name);
          if (v != null && !v.strip().isEmpty()) {
            continue;
          }
          addUnresolved(
              new SpecValidationError(
                  form,
                  SpecValidationCode.MISSING_REQUIRED_FIELD,
                  "form field \"" + ff.name + "\" is required, but no source gives it for the row"
                      + " deriveFields added: fill it"));
        }
      }
    }

    /**
     * The id a row added to {@code lst} stores: the list's generated id
     * ({@code <prefix><two-letter date><n>}, dated {@code at}, else today),
     * which no position can mean — an anonymous item would take the positional
     * id {@code <prefix><position>}, which a sibling may store already and
     * which a later insert moves; {@code null} for a list without a section-id
     * pattern.
     */
    String newId(String lst) {
      SpecReflection refl = new SpecReflection(model);
      SpecResolution res = refl.resolve(lst);
      String pattern = res == null || res.field == null ? null : res.field.sectionIdPattern;
      if (pattern == null) {
        return null;
      }
      java.time.LocalDate date = null;
      if (at != null && at.length() >= 10) {
        try {
          date = java.time.LocalDate.parse(at.substring(0, 10));
        } catch (java.time.format.DateTimeParseException e) {
          date = null;
        }
      }
      if (date == null) {
        date = java.time.LocalDate.now();
      }
      List<String> ids = new ArrayList<>();
      for (String i : doc.listItems(lst)) {
        ids.add(SpecListOrder.itemId(refl, doc, i));
      }
      return SpecSectionId.generateListItemSectionId(
          pattern, date.getMonthValue(), date.getDayOfMonth(), ids);
    }

    void removeRow(int step, String row, boolean empty) {
      if (!marked || empty) {
        if (!doc.removeListItem(row)) {
          return;
        }
        changes.add(SpecDeriveChange.row(step, SpecDeriveChange.ROW_REMOVED, row));
        return;
      }
      // Under review: every value of the row is proposed for deletion; once
      // accepted, the empty row goes with the next run.
      int before = changes.size();
      for (String p : new TreeSet<>(doc.contentPaths())) {
        if (inside(p, row)) {
          write(step, p, null, "");
        }
      }
      for (String p : new TreeSet<>(doc.formPaths())) {
        if (!inside(p, row)) {
          continue;
        }
        for (String f : new TreeSet<>(doc.formFieldNames(p))) {
          write(step, p, f, "");
        }
      }
      if (changes.size() > before) {
        changes.add(before, SpecDeriveChange.row(step, SpecDeriveChange.ROW_REMOVED, row));
      }
    }

    void apply(SpecLinkFix f, SpecLinkValidator v) {
      if (!inScope(f.path)) {
        return;
      }
      switch (f.kind) {
        case SpecLinkFix.SET:
          write(f.step, f.path, f.field, f.value);
          break;
        case SpecLinkFix.APPEND:
          {
            List<String> ids = SpecLinkValidator.linkIds(v.formValue(f.path, f.field));
            if (ids.contains(f.value)) {
              return;
            }
            ids.add(f.value);
            write(f.step, f.path, f.field, String.join(", ", ids));
            break;
          }
        case SpecLinkFix.ADD_ROW:
          addRow(f.step, f.path, f.orderedValueKeys(), f.values);
          break;
        case SpecLinkFix.REMOVE_ROW:
          removeRow(f.step, f.path, f.empty);
          break;
        case SpecLinkFix.LIST:
          applyList(f, v);
          break;
        case SpecLinkFix.COPY:
          applyCopy(f.path, f.holder, v);
          break;
        default:
          break;
      }
    }

    /**
     * Makes the list hold one element per wanted tuple: elements matching no
     * tuple removed, tuples matching no element added.
     */
    void applyList(SpecLinkFix f, SpecLinkValidator v) {
      List<String> places = f.orderedTupleKeys();
      List<String> wanted = new ArrayList<>();
      for (Map<String, String> t : f.tuples) {
        wanted.add(tupleKey(places, t));
      }
      List<String> keep = new ArrayList<>();
      for (String el : doc.listItems(f.path)) {
        Map<String, String> t = new LinkedHashMap<>();
        for (String p : places) {
          t.put(p, v.placeValue(p, el));
        }
        String k = tupleKey(places, t);
        if (wanted.remove(k)) {
          keep.add(k);
        } else {
          removeRow(2, el, false);
        }
      }
      for (Map<String, String> t : f.tuples) {
        if (keep.remove(tupleKey(places, t))) {
          continue;
        }
        Map<String, String> values = new LinkedHashMap<>();
        String probe = f.path + "-0";
        for (String p : places) {
          SpecPlaceResolution r = v.at(p, probe);
          if (r == null) {
            continue;
          }
          String rel = r.path.length() <= probe.length() + 1 ? "" : r.path.substring(probe.length() + 1);
          if (r.field() != null) {
            rel = rel + "#" + r.field();
          }
          values.put(rel, t.get(p));
        }
        addRow(2, f.path, new ArrayList<>(values.keySet()), values);
      }
    }

    /**
     * Fills the copy at {@code copyPath} from its holder: every value and
     * element the holder has and the copy lacks. A value the copy holds
     * already, and an element only the copy holds, stay as they are.
     */
    void applyCopy(String copyPath, String holder, SpecLinkValidator v) {
      Map<String, SpecLinkValidator.SubtreeValue> theirs = v.subtree(holder);
      Map<String, SpecLinkValidator.SubtreeValue> mine = v.subtree(copyPath);

      // The copy is filled, never overwritten: a place it holds a value at, or
      // an element only it holds, may be the newer side (the Blueprint ahead of
      // its holder); the validator reports it (`sameAsMismatch`).
      for (String k : new TreeSet<>(theirs.keySet())) {
        if (k.startsWith("i:")) {
          pathIn(copyPath, k.substring(2), true, v);
          continue;
        }
        if (mine.containsKey(k)) {
          continue;
        }
        String[] split = split(k);
        if (split == null) {
          continue;
        }
        String path = pathIn(copyPath, split[0], true, v);
        if (path == null) {
          continue;
        }
        write(2, path, split[1], theirs.get(k).value);
      }
    }

    /**
     * The path {@code rel} (list items {@code LIST[id]}) stands for in the copy;
     * a missing item created with {@code create}, else {@code null}.
     */
    String pathIn(String copyPath, String rel, boolean create, SpecLinkValidator v) {
      String cur = copyPath;
      if (rel.isEmpty()) {
        return cur;
      }
      for (String seg : rel.split("/", -1)) {
        int bracket = seg.indexOf('[');
        if (bracket < 0) {
          cur = cur + "/" + seg;
          continue;
        }
        String lst = cur + "/" + seg.substring(0, bracket);
        String id = seg.substring(bracket + 1, seg.length() - 1);
        String found = null;
        for (String i : doc.listItems(lst)) {
          if (v.itemId(i).equals(id)) {
            found = i;
            break;
          }
        }
        if (found != null) {
          cur = found;
        } else if (!create) {
          return null;
        } else {
          cur = doc.addListItem(lst, id);
          v.itemIds.put(cur, id);
          changes.add(SpecDeriveChange.row(2, SpecDeriveChange.ROW_ADDED, cur));
        }
      }
      return cur;
    }
  }

  private static String tupleKey(List<String> places, Map<String, String> t) {
    List<String> parts = new ArrayList<>();
    for (String p : places) {
      String v = t.get(p);
      parts.add(v == null ? "" : v);
    }
    return String.join(" | ", parts);
  }

  private static boolean inside(String p, String root) {
    return p.equals(root) || p.startsWith(root + "/");
  }

  /** A subtree value key as {@code [rel, field]} (field {@code null}: content), {@code null} for an item key. */
  private static String[] split(String key) {
    String body = key.substring(2);
    switch (key.charAt(0)) {
      case 'f':
        {
          int hash = body.indexOf('#');
          return new String[] {body.substring(0, hash), body.substring(hash + 1)};
        }
      case 'c':
        return new String[] {body, null};
      case 'h':
        return new String[] {body, SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD};
      default:
        return null;
    }
  }
}
