package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The semantic diff of two specification versions (RC-T1, {@code tom_specs_release_cycles.md}):
 * two document sets compared document by document and section by section, built on {@link
 * SpecVersionCompare#compareSpecVersions}, and its answer.
 *
 * <p>{@link #specDiff} is pure: it takes both sides as documents (each a map of file name to
 * document; the files of one root are fragments of one document) and answers every change by
 * document path — {@code added}, {@code removed}, {@code moved} (list items matched by section id;
 * an item moved to another list keeping its stored section id), {@code changed} — with the old and
 * new value, a word diff for text, embedded values by entry and the heading change ids of the
 * changed section beside it. {@link #specDiffMarkdown} writes the report. Reading files, folders
 * and git versions is the caller's ({@code tomspecs :spec-diff}).
 */
public final class SpecDiff {
  /** The earlier side, as named. */
  public final String from;

  /** The later side, as named. */
  public final String to;

  /** Every document either side holds, the later side's first. */
  public final List<SpecDiffDocument> documents;

  /** Creates a diff. */
  public SpecDiff(String from, String to, List<SpecDiffDocument> documents) {
    this.from = from;
    this.to = to;
    this.documents = List.copyOf(documents);
  }

  /** How many changes of each kind, and in all ({@code total}). */
  public Map<String, Integer> counts() {
    Map<String, Integer> c = new LinkedHashMap<>();
    for (SpecDiffChangeKind k : SpecDiffChangeKind.values()) {
      c.put(k.value, 0);
    }
    int total = 0;
    for (SpecDiffDocument d : documents) {
      for (SpecDiffChange ch : d.changes) {
        c.put(ch.kind.value, c.get(ch.kind.value) + 1);
        total++;
      }
    }
    c.put("total", total);
    return c;
  }

  /** Whether the two sides are equal. */
  public boolean isEmpty() {
    for (SpecDiffDocument d : documents) {
      if (!d.changes.isEmpty()) {
        return false;
      }
    }
    return true;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("from", from);
    out.put("to", to);
    List<Object> d = new ArrayList<>();
    for (SpecDiffDocument x : documents) {
      d.add(x.toJson());
    }
    out.put("documents", d);
    out.put("counts", new LinkedHashMap<String, Object>(counts()));
    return out;
  }

  /** {@link #specDiff(SpecModel, Map, Map, String, String, SpecDiffMarks, String, SpecSchemaResolver)} with the sides named {@code from} / {@code to}, marks accepted, the whole documents. */
  public static SpecDiff specDiff(
      SpecModel model, Map<String, SpecDocument> from, Map<String, SpecDocument> to) {
    return specDiff(model, from, to, "from", "to", SpecDiffMarks.ACCEPT, null, null);
  }

  /**
   * The semantic diff of {@code from} and {@code to} (each a map of file name to document; the
   * files of one root are fragments of one document, assembled first — refused {@code
   * fromDocuments} / {@code toDocuments}), named {@code fromLabel} and {@code toLabel}: documents
   * matched by their root; each side's inline marks read as {@code marks} says; each pair compared
   * value by value; {@code path} (or null) keeps the changes at or below a document path (a move by
   * either of its paths); beside each change the heading change ids of its section.
   *
   * @throws SpecDiffRefusal when a side's documents do not form a document set
   */
  public static SpecDiff specDiff(
      SpecModel model,
      Map<String, SpecDocument> from,
      Map<String, SpecDocument> to,
      String fromLabel,
      String toLabel,
      SpecDiffMarks marks,
      String path,
      SpecSchemaResolver schemas) {
    SpecDocumentSet fromSet =
        assemble(model, from, SpecDiffRefusalCode.FROM_DOCUMENTS, fromLabel);
    SpecDocumentSet toSet = assemble(model, to, SpecDiffRefusalCode.TO_DOCUMENTS, toLabel);
    SpecReflection refl = new SpecReflection(model);
    List<Object[]> pairs = new ArrayList<>();
    for (String name : toSet.names()) {
      String root = toSet.rootOf(name);
      String old = fromSet.nameOf(root);
      pairs.add(
          new Object[] {
            name, root, old == null ? new SpecDocument() : fromSet.get(old), toSet.get(name)
          });
    }
    for (String name : fromSet.names()) {
      String root = fromSet.rootOf(name);
      if (toSet.nameOf(root) != null) {
        continue;
      }
      pairs.add(new Object[] {name, root, fromSet.get(name), new SpecDocument()});
    }
    List<SpecDiffDocument> documents = new ArrayList<>();
    for (Object[] pr : pairs) {
      SpecDocument a = resolved((SpecDocument) pr[2], marks);
      SpecDocument b = resolved((SpecDocument) pr[3], marks);
      List<SpecDiffChange> changes = diffDocument(model, a, b);
      List<SpecDiffChange> kept;
      if (path == null) {
        kept = changes;
      } else {
        kept = new ArrayList<>();
        for (SpecDiffChange c : changes) {
          if (under(c.path, path) || (c.from != null && under(c.from, path))) {
            kept.add(c);
          }
        }
      }
      documents.add(
          new SpecDiffDocument(
              (String) pr[0], refl.rootSegment(model.rootByType((String) pr[1])), kept));
    }
    return new SpecDiff(fromLabel, toLabel, documents);
  }

  private static SpecDocumentSet assemble(
      SpecModel model,
      Map<String, SpecDocument> docs,
      SpecDiffRefusalCode code,
      String label) {
    try {
      return SpecDocumentSet.fromFragments(model, new ArrayList<>(docs.entrySet()));
    } catch (SpecDocumentSetError e) {
      throw new SpecDiffRefusal(
          code,
          "the " + label + " documents do not form a set: " + e.getMessage(),
          e.toJson());
    }
  }

  private static boolean under(String p, String prefix) {
    return p.equals(prefix) || p.startsWith(prefix + "/");
  }

  /** A copy of {@code doc} with every text read as {@code marks} says. */
  private static SpecDocument resolved(SpecDocument doc, SpecDiffMarks marks) {
    if (marks == SpecDiffMarks.KEEP) {
      return doc;
    }
    boolean accept = marks == SpecDiffMarks.ACCEPT;
    SpecDocument copy = new SpecDocument();
    copy.loadJson(doc.toJson());
    for (String p : new ArrayList<>(copy.contentPaths())) {
      copy.setContent(p, read(copy.content(p), accept));
    }
    for (String p : new ArrayList<>(copy.formPaths())) {
      for (String f : new ArrayList<>(copy.formFieldNames(p))) {
        copy.setFormField(p, f, read(copy.formField(p, f), accept));
      }
    }
    for (String p : new ArrayList<>(copy.headlinePaths())) {
      copy.setHeadline(p, read(copy.headline(p), accept));
    }
    return copy;
  }

  private static String read(String v, boolean accept) {
    return v.contains("{") || v.contains(">")
        ? SpecReviewAnnotations.applyInlineMarksText(
            SpecReviewAnnotations.removeAnnotationBlocksText(v), accept)
        : v;
  }

  private static List<String> ids(SpecDocument d, String section) {
    List<String> v = d.changes(section);
    return v == null || v.isEmpty() ? null : v;
  }

  private static SpecDiffChangeKind kindOf(SpecVersionChangeKind k) {
    return SpecDiffChangeKind.byValue(k.value);
  }

  /** The changes of {@code b} against {@code a}, one document's two versions. */
  private static List<SpecDiffChange> diffDocument(SpecModel model, SpecDocument a, SpecDocument b) {
    SpecVersionComparison cmp =
        SpecVersionCompare.compareSpecVersions(a, b, model, SpecCompareView.RAW);
    List<SpecDiffChange> out = new ArrayList<>();

    Map<String, SpecVersionChange> added = new HashMap<>();
    Map<String, SpecVersionChange> removed = new HashMap<>();
    Set<String> addedTwice = new HashSet<>();
    Set<String> removedTwice = new HashSet<>();
    List<String> addedOrder = new ArrayList<>();
    for (SpecVersionChange c : cmp.changes) {
      if (c.what != SpecVersionValueKind.ITEM) {
        continue;
      }
      boolean isAdded = c.kind == SpecVersionChangeKind.ADDED;
      String id = isAdded ? b.itemSectionId(c.path) : a.itemSectionId(c.path);
      if (id == null) {
        continue;
      }
      Map<String, SpecVersionChange> map = isAdded ? added : removed;
      Set<String> twice = isAdded ? addedTwice : removedTwice;
      if (map.containsKey(id)) {
        twice.add(id);
      } else if (isAdded) {
        addedOrder.add(id);
      }
      map.put(id, c);
    }
    Set<String> crossMoved = new LinkedHashSet<>();
    for (String id : addedOrder) {
      if (removed.containsKey(id) && !addedTwice.contains(id) && !removedTwice.contains(id)) {
        crossMoved.add(id);
      }
    }

    for (SpecVersionChange c : cmp.changes) {
      switch (c.what) {
        case ORDER:
          continue;
        case ITEM:
          {
            String id =
                c.kind == SpecVersionChangeKind.ADDED
                    ? b.itemSectionId(c.path)
                    : a.itemSectionId(c.path);
            if (id != null && crossMoved.contains(id)) {
              if (c.kind == SpecVersionChangeKind.REMOVED) {
                continue;
              }
              String old = removed.get(id).path;
              out.add(
                  new SpecDiffChange(
                      c.path, SpecDiffChangeKind.MOVED, c.path, null, old, c.path, null, null,
                      null, ids(b, c.path)));
              subtree(a, old, b, c.path, out);
              continue;
            }
            out.add(
                new SpecDiffChange(
                    c.path,
                    kindOf(c.kind),
                    c.section,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    ids(c.kind == SpecVersionChangeKind.REMOVED ? a : b, c.section)));
            break;
          }
        case ITEM_ID:
          out.add(
              new SpecDiffChange(
                  c.path,
                  SpecDiffChangeKind.CHANGED,
                  c.section,
                  "@sectionId",
                  null,
                  null,
                  c.oldValue,
                  c.newValue,
                  null,
                  ids(b, c.section)));
          break;
        default:
          value(c, c.path, c.section, a, b, out);
      }
    }

    Map<String, String> renamed = cmp.renamed;
    for (Map.Entry<String, String> e : renamed.entrySet()) {
      String o = e.getKey();
      String n = e.getValue();
      if (o.equals(n)) {
        continue;
      }
      String parent = null;
      for (String k : renamed.keySet()) {
        if (!k.equals(o)
            && o.startsWith(k + "/")
            && (parent == null || k.length() > parent.length())) {
          parent = k;
        }
      }
      if (parent != null && (renamed.get(parent) + o.substring(parent.length())).equals(n)) {
        continue;
      }
      out.add(
          new SpecDiffChange(
              n, SpecDiffChangeKind.MOVED, n, null, o, n, null, null, null, ids(b, n)));
    }

    List<Integer> order = new ArrayList<>();
    for (int i = 0; i < out.size(); i++) {
      order.add(i);
    }
    order.sort(
        (x, y) -> {
          int c = out.get(x).path.compareTo(out.get(y).path);
          return c != 0 ? c : Integer.compare(x, y);
        });
    List<SpecDiffChange> sorted = new ArrayList<>();
    for (int i : order) {
      sorted.add(out.get(i));
    }
    return sorted;
  }

  private static void value(
      SpecVersionChange c,
      String p,
      String s,
      SpecDocument a,
      SpecDocument b,
      List<SpecDiffChange> out) {
    boolean removed = c.kind == SpecVersionChangeKind.REMOVED;
    List<String> changeIds = ids(removed ? a : b, s);
    SpecDiffChangeKind kind = kindOf(c.kind);
    if (c.embedded != null && !c.embedded.isEmpty()) {
      for (SpecEmbeddedChange e : c.embedded) {
        out.add(
            new SpecDiffChange(
                p,
                kindOf(e.kind),
                s,
                e.key == null ? e.pointer : "#" + e.key + e.pointer,
                null,
                null,
                e.oldValue,
                e.newValue,
                null,
                changeIds));
      }
      return;
    }
    boolean text =
        c.what == SpecVersionValueKind.CONTENT
            || c.what == SpecVersionValueKind.FORM_FIELD
            || c.what == SpecVersionValueKind.HEADLINE;
    String textDiff =
        text
                && c.kind == SpecVersionChangeKind.CHANGED
                && c.oldValue != null
                && c.newValue != null
            ? SpecReviewAnnotations.markChangeText(c.oldValue, c.newValue).text
            : null;
    out.add(
        new SpecDiffChange(
            p, kind, s, c.field, null, null, c.oldValue, c.newValue, textDiff, changeIds));
  }

  /** One value under an item: its kind, path, field and text. */
  private static final class Val {
    final SpecVersionValueKind what;
    final String path;
    final String field;
    final String text;

    Val(SpecVersionValueKind what, String path, String field, String text) {
      this.what = what;
      this.path = path;
      this.field = field;
      this.text = text;
    }
  }

  private static Map<String, Val> values(SpecDocument d, String item) {
    Map<String, Val> m = new HashMap<>();
    for (String p : d.contentPaths()) {
      String v = under(p, item) ? d.content(p) : null;
      if (v != null && !v.isEmpty()) {
        m.put("c" + p.substring(item.length()), new Val(SpecVersionValueKind.CONTENT, p, null, v));
      }
    }
    for (String p : d.formPaths()) {
      if (!under(p, item)) {
        continue;
      }
      for (String f : d.formFieldNames(p)) {
        String v = d.formField(p, f);
        if (v != null && !v.isEmpty()) {
          m.put(
              "f" + p.substring(item.length()) + "\u0000" + f,
              new Val(SpecVersionValueKind.FORM_FIELD, p, f, v));
        }
      }
    }
    for (String p : d.headlinePaths()) {
      String v = under(p, item) ? d.headline(p) : null;
      if (v != null && !v.isEmpty()) {
        m.put(
            "h" + p.substring(item.length()),
            new Val(SpecVersionValueKind.HEADLINE, p, "@headline", v));
      }
    }
    for (String p : d.codeSpecPaths()) {
      String v = under(p, item) ? d.codeSpec(p) : null;
      if (v != null && !v.isEmpty()) {
        m.put(
            "s" + p.substring(item.length()),
            new Val(SpecVersionValueKind.CODE_SPEC, p, "@codeSpec", v));
      }
    }
    for (String p : d.unitsPaths()) {
      String v = under(p, item) ? d.units(p) : null;
      if (v != null && !v.isEmpty()) {
        m.put(
            "u" + p.substring(item.length()), new Val(SpecVersionValueKind.UNITS, p, "@units", v));
      }
    }
    return m;
  }

  /**
   * The values under {@code oldItem} of {@code a} compared with those under {@code newItem} of
   * {@code b} by their place inside the item, each change at its later path (the earlier one for a
   * removal) with its section.
   */
  private static void subtree(
      SpecDocument a, String oldItem, SpecDocument b, String newItem, List<SpecDiffChange> out) {
    Map<String, Val> before = values(a, oldItem);
    Map<String, Val> after = values(b, newItem);
    Set<String> keys = new TreeSet<>(before.keySet());
    keys.addAll(after.keySet());
    for (String k : keys) {
      Val x = before.get(k);
      Val y = after.get(k);
      if (x != null && y != null && x.text.equals(y.text)) {
        continue;
      }
      SpecVersionChangeKind kind =
          x == null
              ? SpecVersionChangeKind.ADDED
              : y == null ? SpecVersionChangeKind.REMOVED : SpecVersionChangeKind.CHANGED;
      Val v = y != null ? y : x;
      String at = v.path;
      String section = SpecChangeMarks.specChangeSectionOf(at);
      SpecVersionChange c =
          new SpecVersionChange(
              kind,
              v.what,
              at,
              x == null ? null : x.path,
              v.field,
              section,
              null,
              x == null ? null : x.text,
              y == null ? null : y.text,
              null);
      boolean own =
          v.what == SpecVersionValueKind.HEADLINE
              || v.what == SpecVersionValueKind.CODE_SPEC
              || v.what == SpecVersionValueKind.UNITS;
      value(c, at, own ? at : section, a, b, out);
    }
  }

  // --- the report ----------------------------------------------------------

  /**
   * {@code diff} as a Markdown report: a header with the two sides and the counts, then per
   * document and per section its changes, each with its old and new value and its text diff.
   */
  public static String specDiffMarkdown(SpecDiff diff) {
    Map<String, Integer> counts = diff.counts();
    StringBuilder b = new StringBuilder();
    b.append("# Specification Diff\n\n");
    b.append("From: ").append(diff.from).append('\n');
    b.append("To: ").append(diff.to).append('\n');
    b.append("Summary: ")
        .append(counts.get("total"))
        .append(" change(s): ")
        .append(counts.get("added"))
        .append(" added, ")
        .append(counts.get("removed"))
        .append(" removed, ")
        .append(counts.get("moved"))
        .append(" moved, ")
        .append(counts.get("changed"))
        .append(" changed\n");
    for (SpecDiffDocument d : diff.documents) {
      b.append("\n## ").append(d.document).append(" (").append(d.root).append(")\n\n");
      if (d.changes.isEmpty()) {
        b.append("No change.\n");
        continue;
      }
      Map<String, List<SpecDiffChange>> sections = new LinkedHashMap<>();
      for (SpecDiffChange c : d.changes) {
        sections.computeIfAbsent(c.section, k -> new ArrayList<>()).add(c);
      }
      boolean first = true;
      for (Map.Entry<String, List<SpecDiffChange>> e : sections.entrySet()) {
        if (!first) {
          b.append('\n');
        }
        first = false;
        b.append("### `").append(e.getKey()).append("`\n");
        List<String> ids = e.getValue().get(0).changeIds;
        if (ids != null) {
          b.append("\nChange ids: ").append(String.join(", ", ids)).append('\n');
        }
        for (SpecDiffChange c : e.getValue()) {
          b.append("\n- ").append(describe(c)).append('\n');
          if (c.oldValue != null) {
            b.append(value("Old", c.oldValue)).append('\n');
          }
          if (c.newValue != null) {
            b.append(value("New", c.newValue)).append('\n');
          }
          if (c.textDiff != null) {
            b.append(value("Diff", c.textDiff)).append('\n');
          }
        }
      }
    }
    return b.toString();
  }

  private static String describe(SpecDiffChange c) {
    if (c.kind == SpecDiffChangeKind.MOVED) {
      return "**moved** `" + c.from + "` → `" + c.to + "`";
    }
    String where = c.field == null ? "`" + c.path + "`" : "`" + c.path + "` `" + c.field + "`";
    return "**" + c.kind.value + "** " + where;
  }

  private static final Pattern BACKTICKS = Pattern.compile("^`+");

  /** A value under a change: one line inline, several lines fenced. */
  private static String value(String label, Object value) {
    String text =
        value instanceof String
            ? (String) value
            : SpecEmbedded.writeEmbeddedYaml(value).replaceAll("\\s+$", "");
    if (!text.contains("\n")) {
      return "  - " + label + ": " + text;
    }
    int longest = 0;
    for (String line : text.split("\n", -1)) {
      Matcher m = BACKTICKS.matcher(line.replaceAll("^\\s+", ""));
      if (m.find() && m.group().length() > longest) {
        longest = m.group().length();
      }
    }
    String fence = "`".repeat(longest + 1 < 3 ? 3 : longest + 1);
    List<String> body = new ArrayList<>();
    for (String l : text.split("\n", -1)) {
      body.add(l.isEmpty() ? "" : "    " + l);
    }
    return "  - " + label + ":\n\n    " + fence + "text\n" + String.join("\n", body) + "\n    " + fence;
  }
}
