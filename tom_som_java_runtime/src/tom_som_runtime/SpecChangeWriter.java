package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.function.Supplier;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The one write path of a release in work (SOM §11.9.3, <i>Release change marks</i>; SOM §11.2,
 * the heading change ids): every value it writes is marked against the value's round original
 * with the context's change items ({@link SpecReviewAnnotations#changeMarkText}), and every
 * section it changes accumulates the items in its heading change ids — the section a value belongs
 * to and no parent ({@link SpecChangeMarks#specChangeSectionOf}).
 *
 * <p>Structural writes: a new list item gets the items in its own heading's change ids and its
 * values are written plain; a removed list item puts them on the heading of its list; a moved item
 * keeps its ids and gets the items; a renamed item keeps its ids and gets the items.
 *
 * <p>Every writer goes through it: the editor ({@link SpecEditor} with a change writer), the
 * review operations' marked writes ({@link SpecReviewAnnotations} with {@code changeWriter}), and
 * the document-set operations, which run plain on the release's view of a document ({@link
 * #releaseView}) and hand the result to {@link #adopt}. A port of {@code
 * tom_som_typescript_runtime/src/release/spec_change_marks.ts}.
 */
public final class SpecChangeWriter {
  /** The document written. */
  public final SpecDocument document;

  /** What the writes are attributed to. */
  public final SpecChangeContext context;

  /** The document's model, or null (no embedded members, no Markdown canonical form). */
  public final SpecModel model;

  /** The schemas of embedded members; null: the bundled copies. */
  public final SpecSchemaResolver schemas;

  /** The change time the marks record. */
  public final String changedAt;

  private final Set<String> added = new LinkedHashSet<>();
  private SpecReflection reflectionCache;

  private static final Pattern ITEM_PATH = Pattern.compile("^(.*)-([0-9]+)$");

  /** {@link #SpecChangeWriter(SpecDocument, SpecChangeContext, SpecModel, SpecSchemaResolver, Supplier)} without a clock. */
  public SpecChangeWriter(
      SpecDocument document, SpecChangeContext context, SpecModel model, SpecSchemaResolver schemas) {
    this(document, context, model, schemas, null);
  }

  /**
   * A writer for {@code document} attributing its writes to {@code context}; {@code model},
   * {@code schemas} and {@code clock} may be null ({@code clock}: the time when the context names
   * none; null the system clock).
   *
   * @throws SpecChangeRefusal {@code noActiveChangeItems} when the context names no change item,
   *     {@code changeItemInvalid} when an item is not one or is named twice
   * @throws IllegalArgumentException when the author is not a member id
   * @throws SpecReviewAnnotationError when the time is not a change time
   */
  public SpecChangeWriter(
      SpecDocument document,
      SpecChangeContext context,
      SpecModel model,
      SpecSchemaResolver schemas,
      Supplier<String> clock) {
    this.document = document;
    this.context = context;
    this.model = model;
    this.schemas = schemas;
    this.changedAt =
        context.at != null
            ? SpecReviewAnnotations.normalizeReviewTime(context.at)
            : clock != null ? clock.get() : SpecReviewAnnotations.systemReviewTime();
    if (context.changeItems.isEmpty()) {
      throw new SpecChangeRefusal(
          SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
          "the release marks its changes, and the write names no change item");
    }
    String problem = SpecChangeItems.changesProblem(context.changeItems);
    if (problem != null) {
      throw new SpecChangeRefusal(
          SpecChangeRefusalCode.CHANGE_ITEM_INVALID,
          "the change items of the write are not a list of change items: " + problem);
    }
    if (context.author != null && !SpecReviewAnnotations.isReviewMemberId(context.author)) {
      throw new IllegalArgumentException("is not a member id");
    }
  }

  /**
   * The writer for {@code document} in {@code release}: null when its writes are plain ({@link
   * SpecChangeMarks#specChangeMode}), else a writer for {@code context}.
   *
   * @throws SpecChangeRefusal {@code releasedFolder}, and {@code noActiveChangeItems} when the
   *     release marks its writes and {@code context} is null
   */
  public static SpecChangeWriter forRelease(
      SpecDocument document,
      SpecRelease release,
      SpecChangeContext context,
      boolean allowReleased,
      SpecModel model,
      SpecSchemaResolver schemas) {
    if (SpecChangeMarks.specChangeMode(release, allowReleased) == SpecChangeMode.PLAIN) {
      return null;
    }
    if (context == null) {
      throw new SpecChangeRefusal(
          SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
          "the release "
              + release.label()
              + " is in work and marks its changes; name the change items the write serves");
    }
    return new SpecChangeWriter(document, context, model, schemas);
  }

  // --- the heading change ids ------------------------------------------------------------------

  /**
   * Adds the context's change items to the heading change ids of the section {@code sectionPath}
   * (SOM §11.2): first-written order, no item twice.
   */
  public void recordChange(String sectionPath) {
    List<String> held = document.changes(sectionPath);
    List<String> ids = held == null ? new ArrayList<>() : new ArrayList<>(held);
    boolean grew = false;
    for (String item : context.changeItems) {
      if (!ids.contains(item)) {
        ids.add(item);
        grew = true;
      }
    }
    if (grew) {
      document.setChanges(sectionPath, ids);
    }
  }

  private static boolean isUnder(String path, String prefix) {
    return path.equals(prefix) || path.startsWith(prefix + "/");
  }

  private boolean isNew(String path) {
    for (String a : added) {
      if (isUnder(path, a)) {
        return true;
      }
    }
    return false;
  }

  private boolean isEmbedded(String path, String field) {
    return field == null && model != null && SpecEmbedded.specEmbeddedContentAt(model, path) != null;
  }

  /** The list an item path {@code <list>-<n>} belongs to, or null. */
  private static String listOf(String itemPath) {
    Matcher m = ITEM_PATH.matcher(itemPath);
    return m.matches() ? m.group(1) : null;
  }

  private static List<String> sorted(Iterable<String> paths) {
    return new ArrayList<>(new TreeSet<String>(toList(paths)));
  }

  private static List<String> toList(Iterable<String> it) {
    List<String> out = new ArrayList<>();
    for (String s : it) {
      out.add(s);
    }
    return out;
  }

  private static int slashes(String s) {
    int n = 0;
    for (int i = 0; i < s.length(); i++) {
      if (s.charAt(i) == '/') {
        n++;
      }
    }
    return n;
  }

  /** A copy of {@code doc}'s stores (unbound). */
  static SpecDocument copy(SpecDocument doc) {
    SpecDocument out = new SpecDocument();
    out.loadJson(doc.toJson());
    return out;
  }

  /** A value of an embedded data model as Dart's string interpolation writes it. */
  private static String text(Object v) {
    return v == null ? "null" : String.valueOf(v);
  }

  private static String nz(String s) {
    return s == null ? "" : s;
  }

  // --- values ----------------------------------------------------------------------------------

  private String get(String path, String field) {
    String v =
        SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)
            ? document.headline(path)
            : field == null ? document.content(path) : document.formField(path, field);
    return nz(v);
  }

  private void set(String path, String field, String value) {
    if (SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)) {
      document.setHeadline(path, value);
    } else if (field == null) {
      document.setContent(path, value);
    } else {
      document.setFormField(path, field, value);
    }
  }

  /** The section a value at {@code path} / {@code field} belongs to: a headline's is its own. */
  public static String sectionOf(String path, String field) {
    return SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD.equals(field)
        ? path
        : SpecChangeMarks.specChangeSectionOf(path);
  }

  /** Whether the value at {@code path} / {@code field} is Markdown compared canonically. */
  private boolean isMarkdown(String path, String field) {
    if (model == null) {
      return false;
    }
    if (reflectionCache == null) {
      reflectionCache = new SpecReflection(model);
    }
    return SpecValueMarkdown.specValueIsMarkdown(reflectionCache, path, field);
  }

  private SpecChangeMarkedText mark(String path, String field, String current, String text) {
    SpecChangeMarkedText r =
        SpecReviewAnnotations.changeMarkText(
            current,
            text,
            context.changeItems,
            context.author,
            changedAt,
            isMarkdown(path, field));
    if (r.refused()) {
      throw new SpecChangeRefusal(
          SpecChangeRefusalCode.REVIEW_MARK_IN_THE_WAY,
          "the change at "
              + path
              + (field == null ? "" : " / " + field)
              + " touches the proposal "
              + r.refusedMark
              + "; decide it first, or change the text beside it",
          path,
          field);
    }
    return r;
  }

  /**
   * Writes {@code text} at {@code path} / {@code field} (null: content; {@code @headline}: the
   * headline) as release change marks against the value's round original, and adds the items to
   * its section's heading change ids when it changed. A value under a list item this writer added
   * is written plain. An embedded member (with the model) is read as YAML and written through
   * {@link #setEmbedded}.
   *
   * @throws SpecChangeRefusal {@code reviewMarkInTheWay}
   */
  public SpecChangeMarkedText setValue(String path, String field, String text) {
    String current = get(path, field);
    if (isNew(path)) {
      set(path, field, text);
      return new SpecChangeMarkedText(get(path, field), true, !current.equals(text));
    }
    if (isEmbedded(path, field) && !text.isEmpty()) {
      SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
      if (parsed.ok()) {
        setEmbedded(path, parsed.value);
        String now = get(path, field);
        return new SpecChangeMarkedText(now, true, !now.equals(current));
      }
    }
    SpecChangeMarkedText r = mark(path, field, current, text);
    if (r.changed) {
      set(path, field, r.text);
      recordChange(sectionOf(path, field));
    }
    return r;
  }

  /** {@link #setValue} for the content at {@code path}. */
  public SpecChangeMarkedText setContent(String path, String text) {
    return setValue(path, null, text);
  }

  /** {@link #setValue} for the form field {@code field} of the form at {@code path}. */
  public SpecChangeMarkedText setFormField(String path, String field, String text) {
    return setValue(path, field, text);
  }

  /** {@link #setValue} for the headline of the section at {@code path}. */
  public SpecChangeMarkedText setHeadline(String path, String text) {
    return setValue(path, SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD, text);
  }

  /**
   * Marks the value at {@code path} / {@code field}, already written, as a change against {@code
   * earlier} (its round original): the value is read clean and marked against {@code earlier} like
   * {@link #setValue}.
   */
  public SpecChangeMarkedText markAgainst(String path, String field, String earlier) {
    String current = get(path, field);
    String clean = SpecReviewAnnotations.releaseCleanText(current);
    SpecChangeMarkedText r = mark(path, field, earlier, clean);
    // No change: the value is its clean text — the earlier text itself, or, for a Markdown value
    // that only differs from it in form, the text as written.
    String text = r.changed ? r.text : clean;
    if (!text.equals(current)) {
      set(path, field, text);
      recordChange(sectionOf(path, field));
    }
    return new SpecChangeMarkedText(text, r.exact, !text.equals(current));
  }

  // --- embedded members ------------------------------------------------------------------------

  /**
   * Writes {@code value} (the JSON data model) at the embedded member {@code path} (SOM §11.3 rule
   * 7) as {@link SpecDocument#setEmbedded} does, with the changes to its prose strings (a string
   * whose schema declares {@code contentMediaType: text/markdown}) written as release change marks
   * inside the string; every other changed key is written as given and recorded only through the
   * heading change ids of the member's section. Entries of the list are matched by the member's
   * item key (else by position), keys by name; a new entry is written plain. Needs the model.
   */
  public void setEmbedded(String path, Object value) {
    SpecModel m = model;
    if (m == null) {
      throw new IllegalStateException("the change writer needs the model for " + path);
    }
    SpecEmbeddedContent def = SpecEmbedded.specEmbeddedContentAt(m, path);
    String current = nz(document.content(path));
    Object json = SpecEmbedded.toEmbeddedJson(value);
    if (isNew(path) || def == null) {
      document.setEmbedded(path, json, m, schemas);
      return;
    }
    Object old = null;
    boolean hasOld = false;
    if (!current.isEmpty() && !SpecEmbedded.isEmbeddedRenditionText(current)) {
      SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(current);
      if (parsed.ok()) {
        old = parsed.value;
        hasOld = true;
      }
    }
    SpecSchemaView view =
        SpecEmbedded.embeddedSchemaView(def, schemas != null ? schemas : new SpecSchemaResolver());
    Object merged = hasOld && old != null ? mergeEmbedded(path, old, json, view, def.itemKey) : json;
    document.setEmbedded(path, merged, m, schemas);
    if (!nz(document.content(path)).equals(current)) {
      recordChange(SpecChangeMarks.specChangeSectionOf(path));
    }
  }

  private Object mergeEmbedded(
      String path, Object old, Object neu, SpecSchemaView view, String itemKey) {
    if (neu instanceof String) {
      if (view != null && view.isProse() && (old instanceof String || old == null)) {
        return mark(path, null, old == null ? "" : (String) old, (String) neu).text;
      }
      return neu;
    }
    if (neu instanceof Map) {
      if (!(old instanceof Map)) {
        return neu;
      }
      Map<?, ?> o = (Map<?, ?>) old;
      Map<String, Object> out = new LinkedHashMap<>();
      for (Map.Entry<?, ?> e : ((Map<?, ?>) neu).entrySet()) {
        String key = String.valueOf(e.getKey());
        out.put(
            key,
            mergeEmbedded(path, o.get(key), e.getValue(), view == null ? null : view.child(key), null));
      }
      return out;
    }
    if (neu instanceof List) {
      if (!(old instanceof List)) {
        return neu;
      }
      List<?> o = (List<?>) old;
      List<?> n = (List<?>) neu;
      SpecSchemaView items = view == null ? null : view.items();
      List<Object> out = new ArrayList<>();
      for (int i = 0; i < n.size(); i++) {
        Object item = n.get(i);
        Object match = null;
        if (itemKey != null && item instanceof Map && ((Map<?, ?>) item).containsKey(itemKey)) {
          for (Object x : o) {
            if (x instanceof Map
                && text(((Map<?, ?>) x).get(itemKey)).equals(text(((Map<?, ?>) item).get(itemKey)))) {
              match = x;
              break;
            }
          }
        } else if (itemKey == null && i < o.size()) {
          match = o.get(i);
        }
        out.add(match == null ? item : mergeEmbedded(path, match, item, items, null));
      }
      return out;
    }
    return neu;
  }

  // --- structure -------------------------------------------------------------------------------

  /** {@link #addListItem(String, String)} with a positional id. */
  public String addListItem(String listPath) {
    return addListItem(listPath, null);
  }

  /**
   * Adds an item to the list at {@code listPath} ({@link SpecDocument#addListItem}): the item gets
   * the change items in its own heading's change ids, and the values written under it afterwards
   * are plain.
   */
  public String addListItem(String listPath, String sectionId) {
    String item = document.addListItem(listPath, sectionId);
    added.add(item);
    recordChange(item);
    return item;
  }

  /**
   * Removes the list item at {@code itemPath}: its list's heading gets the change items, unless
   * the list itself lies under an item this writer added.
   */
  public boolean removeListItem(String itemPath) {
    String list = listOf(itemPath);
    boolean ok = document.removeListItem(itemPath);
    if (!ok) {
      return false;
    }
    added.removeIf(a -> isUnder(a, itemPath));
    if (list != null && !isNew(list)) {
      recordChange(list);
    }
    return true;
  }

  /** {@link #moveListItem(SpecModel, String, int, String)} within the item's own list. */
  public SpecListItemMove moveListItem(SpecModel model, String itemPath, int toIndex) {
    return moveListItem(model, itemPath, toIndex, null);
  }

  /**
   * Moves the list item at {@code itemPath} ({@link SpecDocument#moveListItem}): it keeps its
   * heading change ids and gets the change items.
   */
  public SpecListItemMove moveListItem(
      SpecModel model, String itemPath, int toIndex, String toList) {
    SpecListItemMove move = document.moveListItem(model, itemPath, toIndex, toList);
    List<String> before = new ArrayList<>(added);
    added.clear();
    for (String a : before) {
      added.add(SpecListOrder.renamedPath(move.renamed, a));
    }
    if (!isNew(move.path)) {
      recordChange(move.path);
    }
    return move;
  }

  /**
   * Renames the list item at {@code itemPath} to {@code sectionId}: it keeps its heading change
   * ids and gets the change items.
   */
  public void setItemSectionId(String itemPath, String sectionId) {
    String before = document.itemSectionId(itemPath);
    document.setItemSectionId(itemPath, sectionId);
    if (!sectionId.equals(before) && !isNew(itemPath)) {
      recordChange(itemPath);
    }
  }

  /**
   * Clears the section at {@code path}: every list item beneath it removed, every value beneath it
   * written empty as a deletion, its {@code codeSpec} and {@code units} cleared with the change
   * items on their sections. The heading change ids stay. All or nothing.
   *
   * @throws SpecChangeRefusal nothing is cleared
   */
  public void clearSection(String path) {
    Map<String, Object> before = document.toJson();
    List<String> was = new ArrayList<>(added);
    try {
      doClearSection(path);
    } catch (SpecChangeRefusal e) {
      SpecEmbeddedBinding binding = document.embeddedBinding();
      document.setEmbeddedBinding(null);
      try {
        document.loadJson(before);
      } finally {
        document.setEmbeddedBinding(binding);
      }
      added.clear();
      added.addAll(was);
      throw e;
    }
  }

  private void doClearSection(String path) {
    SpecDocument d = document;
    List<String> lists = new ArrayList<>();
    for (String l : d.listPaths()) {
      if (isUnder(l, path)) {
        lists.add(l);
      }
    }
    lists.sort((a, b) -> Integer.compare(a.length(), b.length()));
    for (String list : lists) {
      for (String item : new ArrayList<>(d.listItems(list))) {
        removeListItem(item);
      }
    }
    for (String p : sorted(d.contentPaths())) {
      if (isUnder(p, path)) {
        setValue(p, null, "");
      }
    }
    for (String p : sorted(d.formPaths())) {
      if (!isUnder(p, path)) {
        continue;
      }
      for (String f : sorted(d.formFieldNames(p))) {
        setValue(p, f, "");
      }
    }
    for (String p : sorted(d.headlinePaths())) {
      if (isUnder(p, path)) {
        setValue(p, SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD, "");
      }
    }
    for (String p : sorted(d.codeSpecPaths())) {
      if (!isUnder(p, path)) {
        continue;
      }
      d.setCodeSpec(p, "");
      if (!isNew(p)) {
        recordChange(p);
      }
    }
    for (String p : sorted(d.unitsPaths())) {
      if (!isUnder(p, path)) {
        continue;
      }
      d.setUnits(p, "");
      if (!isNew(p)) {
        recordChange(p);
      }
    }
  }

  // --- whole documents -------------------------------------------------------------------------

  /** {@link #releaseView(SpecDocument, SpecModel, SpecSchemaResolver)} without a model. */
  public static SpecDocument releaseView(SpecDocument document) {
    return releaseView(document, null, null);
  }

  /**
   * A copy of {@code document} as the release has it so far: every release change mark accepted,
   * in content, form fields and headlines; the review marks left as written. An embedded member of
   * {@code model} is written canonically again. What an operation that does not know release
   * change marks runs on before its result is {@link #adopt}ed.
   */
  public static SpecDocument releaseView(
      SpecDocument document, SpecModel model, SpecSchemaResolver schemas) {
    SpecDocument view = copy(document);
    for (String p : new ArrayList<>(view.contentPaths())) {
      String v = view.content(p);
      if (!SpecReviewAnnotations.hasReleaseChangeMarks(v)) {
        continue;
      }
      String t = SpecReviewAnnotations.acceptReleaseChangesText(v);
      if (model != null) {
        String c = SpecEmbedded.embeddedCanonicalText(model, p, t, schemas);
        if (c != null) {
          t = c;
        }
      }
      view.setContent(p, t);
    }
    for (String p : new ArrayList<>(view.formPaths())) {
      for (String f : new ArrayList<>(view.formFieldNames(p))) {
        String v = view.formField(p, f);
        if (SpecReviewAnnotations.hasReleaseChangeMarks(v)) {
          view.setFormField(p, f, SpecReviewAnnotations.acceptReleaseChangesText(v));
        }
      }
    }
    for (String p : new ArrayList<>(view.headlinePaths())) {
      String v = view.headline(p);
      if (SpecReviewAnnotations.hasReleaseChangeMarks(v)) {
        view.setHeadline(p, SpecReviewAnnotations.acceptReleaseChangesText(v));
      }
    }
    return view;
  }

  /** {@link #adopt(SpecDocument, SpecDocument, Map)} with no renumbered items. */
  public void adopt(SpecDocument after, SpecDocument view) {
    adopt(after, view, null);
  }

  /** A value {@link #adopt} writes. */
  private void adoptValue(
      String p,
      String field,
      String a,
      String v,
      String o,
      boolean newHere,
      List<String> changedSections) {
    if (newHere) {
      return;
    }
    if (a.equals(v)) {
      set(p, field, o);
      return;
    }
    if (field == null && isEmbedded(p, field) && !a.isEmpty()) {
      SpecEmbeddedParse oldParsed = o.isEmpty() ? null : SpecEmbeddedParse.parse(o);
      SpecEmbeddedParse newParsed = SpecEmbeddedParse.parse(a);
      SpecEmbeddedContent def = SpecEmbedded.specEmbeddedContentAt(model, p);
      if (newParsed.ok() && (oldParsed == null || oldParsed.ok())) {
        SpecSchemaView schema =
            SpecEmbedded.embeddedSchemaView(def, schemas != null ? schemas : new SpecSchemaResolver());
        Object merged =
            oldParsed == null
                ? newParsed.value
                : mergeEmbedded(
                    p, oldParsed.value, newParsed.value, schema, def == null ? null : def.itemKey);
        set(p, null, SpecEmbedded.writeEmbeddedYaml(merged, schema));
        changedSections.add(SpecChangeMarks.specChangeSectionOf(p));
        return;
      }
    }
    SpecChangeMarkedText r = mark(p, field, o, a);
    set(p, field, r.text);
    if (r.changed) {
      changedSections.add(sectionOf(p, field));
    }
  }

  /**
   * Writes {@code after} — what an operation made of {@code view}, this document's {@link
   * #releaseView} as it was before the operation — into the document as release change marks.
   * {@code renamed} maps the item paths the operation renumbered, old → new (null: none).
   *
   * <p>The document takes {@code after}'s structure. A value {@code after} holds as {@code view}
   * did keeps the document's text, marks included; a changed one is marked against the document's;
   * a value cleared under a surviving section is marked deleted. An item {@code after} adds gets
   * the items in its own heading change ids and its values plain; an item it removes puts them on
   * its list's heading; an item whose stored section id changed, and a section whose {@code
   * codeSpec} or {@code units} changed, get them too. A {@code view} holding nothing is written
   * plain, its roots getting the items. All or nothing.
   *
   * @throws SpecChangeRefusal {@code reviewMarkInTheWay}; the document is left as it was
   */
  public void adopt(SpecDocument after, SpecDocument view, Map<String, String> renamed) {
    Map<String, String> ren = renamed == null ? Collections.emptyMap() : renamed;
    SpecDocument original = copy(document);
    Map<String, String> inverse = new LinkedHashMap<>();
    for (Map.Entry<String, String> e : ren.entrySet()) {
      inverse.put(e.getValue(), e.getKey());
    }
    Map<String, String> forward = new LinkedHashMap<>(ren);
    boolean fresh = view.isEmpty();

    Set<String> kept = new HashSet<>();
    List<String> addedItems = new ArrayList<>();
    List<String> renamedIds = new ArrayList<>();
    List<String> lists = new ArrayList<>(after.listPaths());
    lists.sort(
        (a, b) -> {
          int d = slashes(a) - slashes(b);
          return d != 0 ? d : a.compareTo(b);
        });
    for (String list : lists) {
      List<String> oldItems = view.listItems(SpecListOrder.renamedPath(inverse, list));
      Map<String, String> byId = new HashMap<>();
      for (String o : oldItems) {
        String id = view.itemSectionId(o);
        if (id != null) {
          byId.put(id, o);
        }
      }
      List<String> items = after.listItems(list);
      Map<String, String> match = new HashMap<>();
      Set<String> claimed = new HashSet<>();
      for (String item : items) {
        String id = after.itemSectionId(item);
        String o = id == null ? null : byId.get(id);
        if (o != null && !claimed.contains(o)) {
          claimed.add(o);
          match.put(item, o);
        }
      }
      for (String item : items) {
        if (match.containsKey(item)) {
          continue;
        }
        String o = SpecListOrder.renamedPath(inverse, item);
        if (oldItems.contains(o) && !claimed.contains(o)) {
          claimed.add(o);
          match.put(item, o);
        }
      }
      for (String item : items) {
        String o = match.get(item);
        if (o == null) {
          addedItems.add(item);
          continue;
        }
        kept.add(o);
        if (!o.equals(SpecListOrder.renamedPath(inverse, item))) {
          inverse.put(item, o);
          forward.put(o, item);
        }
        String a = after.itemSectionId(item);
        String b = view.itemSectionId(o);
        if (a == null ? b != null : !a.equals(b)) {
          renamedIds.add(item);
        }
      }
    }

    SpecEmbeddedBinding binding = document.embeddedBinding();
    document.setEmbeddedBinding(null);
    document.loadJson(after.toJson());
    List<String> changedSections = new ArrayList<>();
    try {
      for (String p : sorted(after.contentPaths())) {
        String old = SpecListOrder.renamedPath(inverse, p);
        adoptValue(
            p,
            null,
            nz(after.content(p)),
            nz(view.content(old)),
            nz(original.content(old)),
            isNewHere(p, fresh, addedItems),
            changedSections);
      }
      for (String p : sorted(after.formPaths())) {
        String old = SpecListOrder.renamedPath(inverse, p);
        for (String f : sorted(after.formFieldNames(p))) {
          adoptValue(
              p,
              f,
              nz(after.formField(p, f)),
              nz(view.formField(old, f)),
              nz(original.formField(old, f)),
              isNewHere(p, fresh, addedItems),
              changedSections);
        }
      }
      for (String p : sorted(after.headlinePaths())) {
        String old = SpecListOrder.renamedPath(inverse, p);
        adoptValue(
            p,
            SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD,
            nz(after.headline(p)),
            nz(view.headline(old)),
            nz(original.headline(old)),
            isNewHere(p, fresh, addedItems),
            changedSections);
      }
      for (String old : sorted(view.contentPaths())) {
        String p = SpecListOrder.renamedPath(forward, old);
        if (!liveOld(old, view, kept) || after.content(p) != null) {
          continue;
        }
        adoptValue(
            p,
            null,
            "",
            nz(view.content(old)),
            nz(original.content(old)),
            isNewHere(p, fresh, addedItems),
            changedSections);
      }
      for (String old : sorted(view.formPaths())) {
        String p = SpecListOrder.renamedPath(forward, old);
        if (!liveOld(old, view, kept)) {
          continue;
        }
        for (String f : sorted(view.formFieldNames(old))) {
          if (after.formField(p, f) != null) {
            continue;
          }
          adoptValue(
              p,
              f,
              "",
              nz(view.formField(old, f)),
              nz(original.formField(old, f)),
              isNewHere(p, fresh, addedItems),
              changedSections);
        }
      }
      for (String old : sorted(view.headlinePaths())) {
        String p = SpecListOrder.renamedPath(forward, old);
        if (!liveOld(old, view, kept) || after.headline(p) != null) {
          continue;
        }
        adoptValue(
            p,
            SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD,
            "",
            nz(view.headline(old)),
            nz(original.headline(old)),
            isNewHere(p, fresh, addedItems),
            changedSections);
      }
    } catch (SpecChangeRefusal e) {
      document.loadJson(original.toJson());
      throw e;
    } finally {
      document.setEmbeddedBinding(binding);
    }

    if (fresh) {
      Set<String> roots = new TreeSet<>();
      List<String> all = new ArrayList<>();
      all.addAll(after.contentPaths());
      all.addAll(after.formPaths());
      all.addAll(after.listPaths());
      all.addAll(after.headlinePaths());
      for (String p : all) {
        roots.add(p.split("/", -1)[0]);
      }
      for (String r : roots) {
        recordChange(r);
      }
      return;
    }
    for (String s : changedSections) {
      recordChange(s);
    }
    for (String item : addedItems) {
      String list = listOf(item);
      if (list != null && isNewHere(list, fresh, addedItems)) {
        continue;
      }
      recordChange(item);
    }
    for (String list : sorted(view.listPaths())) {
      if (!liveOld(list, view, kept)) {
        continue;
      }
      boolean removed = false;
      for (String i : view.listItems(list)) {
        removed |= !kept.contains(i);
      }
      if (removed) {
        recordChange(SpecListOrder.renamedPath(forward, list));
      }
    }
    for (String item : renamedIds) {
      recordChange(item);
    }
    Set<String> places = new LinkedHashSet<>();
    places.addAll(after.codeSpecPaths());
    places.addAll(after.unitsPaths());
    for (String old : view.codeSpecPaths()) {
      if (liveOld(old, view, kept)) {
        places.add(SpecListOrder.renamedPath(forward, old));
      }
    }
    for (String old : view.unitsPaths()) {
      if (liveOld(old, view, kept)) {
        places.add(SpecListOrder.renamedPath(forward, old));
      }
    }
    for (String p : sorted(places)) {
      if (isNewHere(p, fresh, addedItems)) {
        continue;
      }
      String old = SpecListOrder.renamedPath(inverse, p);
      if (!java.util.Objects.equals(after.codeSpec(p), view.codeSpec(old))
          || !java.util.Objects.equals(after.units(p), view.units(old))) {
        recordChange(p);
      }
    }
  }

  private static boolean isNewHere(String p, boolean fresh, List<String> addedItems) {
    if (fresh) {
      return true;
    }
    for (String a : addedItems) {
      if (isUnder(p, a)) {
        return true;
      }
    }
    return false;
  }

  /** Whether every item an old path lies under survives. */
  private static boolean liveOld(String old, SpecDocument view, Set<String> kept) {
    String prefix = "";
    for (String s : old.split("/", -1)) {
      prefix = prefix.isEmpty() ? s : prefix + "/" + s;
      String list = listOf(prefix);
      if (list != null && view.listItems(list).contains(prefix) && !kept.contains(prefix)) {
        return false;
      }
    }
    return true;
  }
}
