package tom_som_runtime;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * One section's history through a release, read from the release's round change reports ({@code
 * tom_specs_release_cycles.md} §RCY-MRK-RND), and what {@link #sectionHistory} answers.
 *
 * <p>{@link #sectionHistory} takes the reports of one release, in round order, follows one section
 * through them — by its path, and once known by its section-id chain, which a move keeps and whose
 * renames the reports record — and writes the history document: the section as it stood at the
 * release's base with every change of the release marked, then the section round by round.
 * Finding the reports, ordering them and writing the file are the caller's ({@code tomspecs
 * :spec-section-history}).
 */
public final class SpecSectionHistory {
  /** The section's path as asked. */
  public final String section;

  /** The document, when the rounds name one; null without history. */
  public final String document;

  /** The section's section-id chain (its latest); null without history. */
  public final String chain;

  /** The reports read, in order. */
  public final List<SpecChangeReport> reports;

  /** The rounds that changed the section, in order; empty: no history. */
  public final List<SpecSectionRound> rounds;

  /** The history document; null without history. */
  public final String markdown;

  /** A history. */
  public SpecSectionHistory(
      String section,
      String document,
      String chain,
      List<SpecChangeReport> reports,
      List<SpecSectionRound> rounds,
      String markdown) {
    this.section = section;
    this.document = document;
    this.chain = chain;
    this.reports = List.copyOf(reports);
    this.rounds = List.copyOf(rounds);
    this.markdown = markdown;
  }

  /** Whether any report holds the section. */
  public boolean hasHistory() {
    return !rounds.isEmpty();
  }

  /** The newest end commit of the reports read. */
  public String newestCommit() {
    return reports.isEmpty() ? null : reports.get(reports.size() - 1).toCommit();
  }

  /** The canonical JSON form (without the document's text). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("section", section);
    out.put("document", document);
    out.put("chain", chain);
    List<Object> names = new ArrayList<>();
    for (SpecChangeReport r : reports) {
      names.add(r.name);
    }
    out.put("reports", names);
    out.put("newestCommit", newestCommit());
    List<Object> rs = new ArrayList<>();
    for (SpecSectionRound r : rounds) {
      rs.add(r.toJson());
    }
    out.put("rounds", rs);
    out.put("noHistory", !hasHistory());
    return out;
  }

  /**
   * The history of the section {@code section} (a document path) through the round reports {@code
   * reports} of one release, in round order. {@code chain} and {@code document} may be null. No
   * report holding the section: no rounds, no document. Throws a {@link SpecSectionHistoryRefusal}
   * ({@code notRound}, {@code mixedReleases}).
   */
  public static SpecSectionHistory sectionHistory(
      List<SpecChangeReport> reports, String section, String chain, String document) {
    for (SpecChangeReport r : reports) {
      if (!"round".equals(r.kind())) {
        throw new SpecSectionHistoryRefusal(
            SpecSectionHistoryRefusalCode.NOT_ROUND,
            r.name + " is a " + r.kind() + " report, not a round report",
            r.name);
      }
    }
    for (int i = 1; i < reports.size(); i++) {
      SpecChangeReport r = reports.get(i);
      SpecChangeReport first = reports.get(0);
      if (!Objects.equals(r.product(), first.product())
          || !Objects.equals(r.version(), first.version())) {
        throw new SpecSectionHistoryRefusal(
            SpecSectionHistoryRefusalCode.MIXED_RELEASES,
            r.name
                + " is of "
                + r.product()
                + " "
                + r.version()
                + ", "
                + first.name
                + " of "
                + first.product()
                + " "
                + first.version()
                + ": a history covers one release",
            r.name);
      }
    }

    Set<String> chains = new LinkedHashSet<>();
    if (chain != null) {
      chains.add(chain);
    }
    List<SpecSectionRound> found = new ArrayList<>();
    for (int ri = reports.size() - 1; ri >= 0; ri--) {
      SpecChangeReport r = reports.get(ri);
      List<Map<String, Object>> changes = r.changes();
      for (SpecChangeReportSection s : r.sections) {
        if (document != null && !s.document.equals(document)) {
          continue;
        }
        boolean hit = chains.isEmpty() ? s.path.equals(section) : chains.contains(s.chain);
        if (!hit) {
          continue;
        }
        chains.add(s.chain);
        List<Map<String, Object>> own = new ArrayList<>();
        for (Map<String, Object> c : changes) {
          if (Objects.equals(c.get("document"), s.document)
              && Objects.equals(c.get("section"), s.path)) {
            own.add(c);
          }
        }
        for (Map<String, Object> c : own) {
          if (!"itemId".equals(c.get("what"))) {
            continue;
          }
          String[] segments = s.chain.split(" > ", -1);
          if (Objects.equals(segments[segments.length - 1], c.get("new"))
              && c.get("old") instanceof String) {
            segments[segments.length - 1] = (String) c.get("old");
            chains.add(String.join(" > ", segments));
          }
        }
        found.add(0, new SpecSectionRound(r, s, own));
        break;
      }
    }
    if (found.isEmpty()) {
      return new SpecSectionHistory(section, document, chain, reports, List.of(), null);
    }
    SpecChangeReportSection last = found.get(found.size() - 1).section;
    Set<String> ids = new LinkedHashSet<>();
    for (String c : chains) {
      String[] parts = c.split(" > ", -1);
      ids.add(parts[parts.length - 1]);
    }
    return new SpecSectionHistory(
        section,
        last.document,
        last.chain,
        reports,
        found,
        history(section, last, reports, found, ids));
  }

  // ---------------------------------------------------------------------------------------------
  // The document
  // ---------------------------------------------------------------------------------------------

  private static String history(
      String section,
      SpecChangeReportSection last,
      List<SpecChangeReport> reports,
      List<SpecSectionRound> rounds,
      Set<String> ids) {
    SpecChangeReport first = reports.get(0);
    StringBuilder b = new StringBuilder();
    b.append("# <!--[SECTION-HISTORY]--> Section History: ").append(last.chain).append("\n\n");
    b.append("Product: ").append(first.product()).append("\n");
    b.append("Version: ").append(first.version()).append("\n");
    b.append("Document: ").append(last.document).append("\n");
    b.append("Section: ").append(section).append("\n");
    b.append("Chain: ").append(last.chain).append("\n");
    List<String> rep = new ArrayList<>();
    for (SpecChangeReport r : reports) {
      rep.add(r.round() + " (" + r.name + ")");
    }
    b.append("Reports: ").append(String.join(", ", rep)).append("\n");
    b.append("NewestCommit: ").append(reports.get(reports.size() - 1).toCommit()).append("\n");
    List<String> rn = new ArrayList<>();
    for (SpecSectionRound r : rounds) {
      rn.add(String.valueOf(r.report.round()));
    }
    b.append("Rounds: ").append(String.join(", ", rn)).append("\n");

    // Through the release.
    String base = rounds.get(0).section.start;
    SpecSectionRound lastRound = rounds.get(rounds.size() - 1);
    boolean removed = lastRound.section.now == null;
    String newest =
        lastRound.section.now != null
            ? lastRound.section.now
            : lastRound.section.start != null ? lastRound.section.start : "";
    List<SpecReleaseChangeMark> marks = new ArrayList<>();
    for (SpecSectionRound r : rounds) {
      marks.addAll(
          SpecReviewAnnotations.releaseChangeMarksOf(r.section.now == null ? "" : r.section.now));
    }
    b.append("\n## <!--[THROUGH-RELEASE]--> Through the Release\n\n");
    String firstRound = rounds.get(0).report.round();
    b.append(
            base == null
                ? "The section did not exist at the release's base: it was added in "
                    + firstRound
                    + ". Every change of the release is marked, each naming the change items of "
                    + "the round marks it overlaps."
                : "The section as it stood at the release's base (the start of "
                    + firstRound
                    + "), every change of the release marked, each naming the change items of "
                    + "the round marks it overlaps.")
        .append("\n\n");
    b.append(
            trimRight(
                markedDiff(clean(base == null ? "" : base, ids), clean(newest, ids), marks)))
        .append("\n");
    if (removed) {
      List<String> items = lastRound.changeItems();
      b.append("\nRemoved in ")
          .append(lastRound.report.round())
          .append(items.isEmpty() ? "" : " (" + String.join(", ", items) + ")")
          .append(lastRound.unattributed() > 0 ? ", unattributed" : "")
          .append(".\n");
    }
    List<String> conflicts = new ArrayList<>();
    for (SpecSectionRound r : rounds) {
      for (String c :
          SpecReviewAnnotations.conflictBlocksOf(r.section.now == null ? "" : r.section.now)) {
        if (conflicts.contains(c)) {
          continue;
        }
        conflicts.add(c);
        b.append("\nConflict recorded in ").append(r.report.round()).append(":\n\n");
        b.append(c).append("\n");
      }
    }

    // Round by round.
    b.append("\n## <!--[ROUNDS]--> Round by Round\n");
    for (int k = 0; k < rounds.size(); k++) {
      SpecSectionRound r = rounds.get(k);
      SpecChangeReportSection s = r.section;
      List<String> items = r.changeItems();
      b.append("\n### <!--[ROUND-")
          .append(k + 1)
          .append("]--> ")
          .append(r.report.round())
          .append("\n\n");
      b.append("Report: ").append(r.report.name).append("\n");
      if (r.report.step() != null) {
        b.append("Step: ").append(r.report.step()).append("\n");
      }
      b.append("FromCommit: ").append(r.report.fromCommit()).append("\n");
      b.append("ToCommit: ").append(r.report.toCommit()).append("\n");
      b.append("Path: ").append(s.path).append("\n");
      b.append("ChangeItems: ")
          .append(items.isEmpty() ? "-" : String.join(", ", items))
          .append("\n");
      b.append("Unattributed: ").append(r.unattributed()).append("\n");
      List<String> described = new ArrayList<>();
      for (Map<String, Object> c : r.changes) {
        described.add(describe(c));
      }
      b.append("Changes: ").append(String.join("; ", described)).append("\n\n");
      if (s.start == null) {
        b.append("Added in this round.\n\n");
      }
      if (s.now != null) {
        b.append(trimRight(display(s.now))).append("\n");
      } else {
        b.append("Removed in this round; it stood:\n\n");
        b.append(trimRight(display(s.start == null ? "" : s.start))).append("\n");
      }
    }
    return b.toString();
  }

  private static String describe(Map<String, Object> c) {
    Object w = c.get("what");
    String what;
    if ("formField".equals(w)) {
      what = "form field " + c.get("field");
    } else if ("item".equals(w)) {
      what = "item " + (c.get("sectionId") != null ? c.get("sectionId") : c.get("path"));
    } else if ("itemId".equals(w)) {
      what = "section id";
    } else if (w instanceof String) {
      what = (String) w;
    } else {
      what = "";
    }
    List<String> items = new ArrayList<>();
    for (Object i : (List<?>) c.get("changeItems")) {
      items.add((String) i);
    }
    return c.get("kind")
        + " "
        + what
        + (items.isEmpty() ? "" : " (" + String.join(", ", items) + ")")
        + (Boolean.TRUE.equals(c.get("unattributed")) ? ", unattributed" : "");
  }

  /** Dart's {@code \s}: the ECMAScript white space and line terminators. */
  private static final String WS_CLASS =
      "\\t\\n\\u000B\\f\\r \\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000\\uFEFF";

  private static final String WS = "[" + WS_CLASS + "]";

  private static final Pattern HASH_HEADING = Pattern.compile("^#+ (.*)$");
  private static final Pattern DIV_HEADING =
      Pattern.compile("^<div class=\"heading[0-9]+\"[^>]*>(.*)</div>$");
  private static final Pattern KEY_VALUE = Pattern.compile("<!--\\[[^\\]]*\\][^>]*-->" + WS + "*");
  private static final Pattern ANCHOR = Pattern.compile("<a id=\"[^\"]*\"></a>" + WS + "?");
  private static final Pattern HEADING_ID = Pattern.compile("<!--\\[([^\\]]+)\\]");
  private static final Pattern CELL_SPLIT = Pattern.compile("(?<!\\\\)\\|");

  /** Whether {@code c} is white space as Dart's {@code trim} reads it. */
  private static boolean isDartSpace(char c) {
    return (c >= 0x09 && c <= 0x0D)
        || c == ' '
        || c == 0x85
        || c == 0xA0
        || c == 0x1680
        || (c >= 0x2000 && c <= 0x200A)
        || c == 0x2028
        || c == 0x2029
        || c == 0x202F
        || c == 0x205F
        || c == 0x3000
        || c == 0xFEFF;
  }

  private static boolean blank(String s) {
    for (int i = 0; i < s.length(); i++) {
      if (!isDartSpace(s.charAt(i))) {
        return false;
      }
    }
    return true;
  }

  private static String trimRight(String s) {
    int e = s.length();
    while (e > 0 && isDartSpace(s.charAt(e - 1))) {
      e--;
    }
    return s.substring(0, e);
  }

  private static String trim(String s) {
    int st = 0;
    int e = s.length();
    while (st < e && isDartSpace(s.charAt(st))) {
      st++;
    }
    while (e > st && isDartSpace(s.charAt(e - 1))) {
      e--;
    }
    return s.substring(st, e);
  }

  /** A section's part as the history shows it: its heading a bold {@code Heading:} line. */
  private static String display(String part) {
    String[] lines = part.split("\n", -1);
    for (int k = 0; k < lines.length; k++) {
      String line = lines[k];
      if (k == 0) {
        Matcher h = HASH_HEADING.matcher(line);
        boolean found = h.find();
        if (!found) {
          h = DIV_HEADING.matcher(line);
          found = h.find();
        }
        if (found) {
          line = "**Heading:** " + KEY_VALUE.matcher(h.group(1)).replaceAll("");
        }
      }
      lines[k] = ANCHOR.matcher(line).replaceAll("");
    }
    return String.join("\n", lines);
  }

  private static String clean(String part, Set<String> ids) {
    Matcher m = HEADING_ID.matcher(part.split("\n", -1)[0]);
    String own = m.find() ? m.group(1) : null;
    String shown =
        display(
            SpecReviewAnnotations.removeAnnotationBlocksText(
                SpecReviewAnnotations.releaseCleanText(part)));
    if (own == null || ids.contains(own)) {
      return shown;
    }
    String row = rowView(shown, ids);
    return row != null ? row : shown;
  }

  private static List<String> cells(String row) {
    String[] cells = CELL_SPLIT.split(trim(row), -1);
    List<String> out = new ArrayList<>();
    for (int i = 1; i < cells.length - 1; i++) {
      out.add(trim(cells[i]));
    }
    return out;
  }

  private static String rowView(String shown, Set<String> ids) {
    String[] lines = shown.split("\n", -1);
    for (int k = 0; k < lines.length; k++) {
      String line = lines[k];
      if (!line.startsWith("|")) {
        continue;
      }
      List<String> cells = cells(line);
      if (cells.isEmpty() || !ids.contains(cells.get(0))) {
        continue;
      }
      int h = k;
      while (h > 0 && lines[h - 1].startsWith("|")) {
        h--;
      }
      if (h >= k - 1) {
        return null;
      }
      List<String> labels = cells(lines[h]);
      StringBuilder b = new StringBuilder();
      b.append("**Heading:** ").append(cells.get(0)).append("\n\n");
      b.append("| TomSpecField | Value |\n");
      b.append("| --- | --- |");
      for (int c = 1; c < cells.size() && c < labels.size(); c++) {
        b.append("\n").append(SpecMarkdownTable.row(Arrays.asList(labels.get(c), cells.get(c))));
      }
      return b.toString();
    }
    return null;
  }

  // ---------------------------------------------------------------------------------------------
  // The marked difference
  // ---------------------------------------------------------------------------------------------

  /** An operation of a difference: {@code =} kept, {@code -} only in the older, {@code +} newer. */
  private static final class Op {
    final char kind;
    final String text;

    Op(char kind, String text) {
      this.kind = kind;
      this.text = text;
    }
  }

  private static List<Op> lcs(List<String> a, List<String> b) {
    int n = a.size();
    int m = b.size();
    int[][] dp = new int[n + 1][m + 1];
    for (int i = n - 1; i >= 0; i--) {
      for (int j = m - 1; j >= 0; j--) {
        dp[i][j] =
            a.get(i).equals(b.get(j))
                ? dp[i + 1][j + 1] + 1
                : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
      }
    }
    List<Op> ops = new ArrayList<>();
    int i = 0;
    int j = 0;
    while (i < n && j < m) {
      if (a.get(i).equals(b.get(j))) {
        ops.add(new Op('=', a.get(i)));
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        ops.add(new Op('-', a.get(i++)));
      } else {
        ops.add(new Op('+', b.get(j++)));
      }
    }
    while (i < n) {
      ops.add(new Op('-', a.get(i++)));
    }
    while (j < m) {
      ops.add(new Op('+', b.get(j++)));
    }
    return ops;
  }

  /** {@code ops} with every run ending with the whitespace kept before it moved left. */
  private static List<Op> slide(List<Op> ops) {
    List<Op> o = new ArrayList<>(ops);
    for (int k = 1; k < o.size(); k++) {
      if (o.get(k).kind == '=' || o.get(k - 1).kind != '=') {
        continue;
      }
      int e = k;
      while (e + 1 < o.size() && o.get(e + 1).kind == o.get(k).kind) {
        e++;
      }
      while (k >= 1
          && o.get(k - 1).kind == '='
          && blank(o.get(k - 1).text)
          && o.get(e).text.equals(o.get(k - 1).text)) {
        char kind = o.get(k).kind;
        String t = o.get(k - 1).text;
        List<String> run = new ArrayList<>();
        for (int i = k; i < e; i++) {
          run.add(o.get(i).text);
        }
        List<Op> repl = new ArrayList<>();
        repl.add(new Op(kind, t));
        for (String r : run) {
          repl.add(new Op(kind, r));
        }
        repl.add(new Op('=', t));
        for (int i = 0; i < repl.size(); i++) {
          o.set(k - 1 + i, repl.get(i));
        }
        k--;
        e--;
      }
      k = e;
    }
    return o;
  }

  private static final Pattern TOKEN =
      Pattern.compile(WS + "+|[A-Za-z0-9_]+|[^" + WS_CLASS + "A-Za-z0-9_]");

  private static List<String> tokens(String s) {
    List<String> out = new ArrayList<>();
    Matcher m = TOKEN.matcher(s);
    while (m.find()) {
      out.add(m.group());
    }
    return out;
  }

  private static String markedDiff(
      String older, String newer, List<SpecReleaseChangeMark> marks) {
    List<String> out = new ArrayList<>();
    List<Op> ops =
        lcs(Arrays.asList(older.split("\n", -1)), Arrays.asList(newer.split("\n", -1)));
    int k = 0;
    while (k < ops.size()) {
      if (ops.get(k).kind == '=') {
        out.add(ops.get(k).text);
        k++;
        continue;
      }
      List<String> gone = new ArrayList<>();
      List<String> come = new ArrayList<>();
      while (k < ops.size() && ops.get(k).kind != '=') {
        (ops.get(k).kind == '-' ? gone : come).add(ops.get(k).text);
        k++;
      }
      int paired = Math.min(gone.size(), come.size());
      for (int p = 0; p < paired; p++) {
        out.add(markedLine(gone.get(p), come.get(p), marks));
      }
      for (int p = paired; p < gone.size(); p++) {
        String g = gone.get(p);
        if (!blank(g)) {
          out.add(mark(g, "", marks));
        }
      }
      for (int p = paired; p < come.size(); p++) {
        String c = come.get(p);
        out.add(blank(c) ? c : mark("", c, marks));
      }
    }
    return String.join("\n", out);
  }

  private static String markedLine(
      String older, String newer, List<SpecReleaseChangeMark> marks) {
    List<Op> ops = slide(lcs(tokens(older), tokens(newer)));
    StringBuilder b = new StringBuilder();
    int k = 0;
    while (k < ops.size()) {
      if (ops.get(k).kind == '=') {
        b.append(ops.get(k).text);
        k++;
        continue;
      }
      StringBuilder gone = new StringBuilder();
      StringBuilder come = new StringBuilder();
      while (k < ops.size()) {
        Op op = ops.get(k);
        if (op.kind == '=') {
          int e = k;
          while (e < ops.size() && ops.get(e).kind == '=' && blank(ops.get(e).text)) {
            e++;
          }
          if (e == k || e == ops.size() || ops.get(e).kind == '=') {
            break;
          }
          for (int w = k; w < e; w++) {
            gone.append(ops.get(w).text);
            come.append(ops.get(w).text);
          }
          k = e;
          continue;
        }
        (op.kind == '-' ? gone : come).append(op.text);
        k++;
      }
      b.append(mark(gone.toString(), come.toString(), marks));
    }
    return b.toString();
  }

  private static Set<String> words(String s) {
    Set<String> out = new LinkedHashSet<>();
    for (String t : tokens(s)) {
      if (!blank(t)) {
        out.add(t);
      }
    }
    return out;
  }

  private static boolean overlap(String a, String b) {
    Set<String> x = words(a);
    Set<String> y = words(b);
    return !x.isEmpty() && !y.isEmpty() && (y.containsAll(x) || x.containsAll(y));
  }

  private static String mark(String gone, String come, List<SpecReleaseChangeMark> marks) {
    List<String> items = new ArrayList<>();
    for (SpecReleaseChangeMark m : marks) {
      if (overlap(m.removed, gone) || overlap(m.added, come)) {
        for (String i : m.changeItems) {
          if (!items.contains(i)) {
            items.add(i);
          }
        }
      }
    }
    String mark =
        gone.isEmpty()
            ? "{++" + come + "++}"
            : come.isEmpty() ? "{--" + gone + "--}" : "{~~" + gone + "~>" + come + "~~}";
    return items.isEmpty() ? mark : mark + SpecReviewAnnotations.formatChangeToken(items);
  }
}
