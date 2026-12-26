package tom_som_runtime;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.function.Function;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The canonical form of Markdown inside a value (SOM §11.3, <i>Markdown inside a value</i>) — a
 * port of the Dart runtime's {@code spec_value_markdown.dart}.
 *
 * <p>{@link #normalize} writes a value's Markdown in the form the workspace's Markdown lint
 * accepts, without changing what it says: compact tables, {@code *} emphasis, same-document
 * references as {@code [ID]}, bold lines as lead-ins, {@code {name}} placeholders, autolinked URLs,
 * single blank lines and two-space list nesting. Fenced code, code spans, blockquotes (which hold
 * the review notation's comment, question and conflict blocks), the inline review marks and their
 * tokens, the reading notation's fences, attributes and citation shapes, and the divs the codec
 * writes ({@code refs}, {@code records}, {@code rejected}) pass through as written. The result is
 * a fixed point: normalizing it again changes nothing.
 *
 * <p>The patterns follow the Dart (JavaScript) regular expressions: {@code \s} is JavaScript's
 * white space (written out below, as Java's is ASCII only), {@code $} is the end of the input
 * ({@code \z}), {@code .} stops at JavaScript's line terminators only.
 */
public final class SpecValueMarkdown {
  private SpecValueMarkdown() {}

  /** JavaScript's {@code \s}, the members of a character class. */
  private static final String WS =
      "\\t\\n\\x0B\\f\\r \\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000\\uFEFF";

  /** JavaScript's {@code \s}. */
  private static final String S = "[" + WS + "]";

  /** JavaScript's {@code \S}. */
  private static final String NS = "[^" + WS + "]";

  /**
   * {@code text} in the canonical form of value Markdown (SOM §11.3).
   *
   * <pre>{@code
   * SpecValueMarkdown.specNormalizeValueMarkdown("_Extrapolated — see x_notes.md._");
   * // "*Extrapolated — see x_notes.md.*"
   * }</pre>
   */
  public static String specNormalizeValueMarkdown(String text) {
    List<String> lines = split(text);
    List<Kind> kinds = classify(lines);
    List<String> inline = normalizeInline(lines, kinds);
    return String.join("\n", normalizeBlocks(inline, kinds));
  }

  /**
   * Whether the value at {@code path} (a form's {@code field}, when not null) holds Markdown the
   * canonical form applies to (SOM §11.3): the text of a content leaf, a section's own body or a
   * form's preamble, unless it is an embedded member; or a form field of type {@code String} that
   * is no {@code code}, {@code url}, enum or reference field. A headline (the reserved field {@code
   * @headline}), a typed scalar, an enum value, a scalar list item and a path {@code reflection}
   * does not resolve are not.
   */
  public static boolean specValueIsMarkdown(SpecReflection reflection, String path, String field) {
    if ("@headline".equals(field)) {
      return false;
    }
    SpecResolution r = reflection.resolve(path);
    if (r == null) {
      return false;
    }
    if (field == null) {
      return r.kind != SpecNodeKind.SCALAR
          && r.kind != SpecNodeKind.ENUM_VALUE
          && r.kind != SpecNodeKind.LIST_ITEM_SCALAR
          && !isEmbedded(r.field);
    }
    if (r.kind != SpecNodeKind.FORM || r.field == null || r.field.formFields == null) {
      return false;
    }
    for (FormFieldSpec f : r.field.formFields) {
      if (!f.name.equals(field)) {
        continue;
      }
      return !f.code
          && !f.url
          && (f.enumValues == null || f.enumValues.isEmpty())
          && (f.refersTo == null || f.refersTo.isEmpty())
          && "String".equals(f.type == null ? null : f.type.replace("?", ""));
    }
    return false;
  }

  /**
   * Whether the value at {@code path} / {@code field} is a URL field ({@code Field.url}): stored
   * bare and never normalized as Markdown (SOM §11.3); {@link #specUrlAutolink} writes it, {@link
   * #specNormalizeUrlValue} reads it.
   */
  public static boolean specValueIsUrl(SpecReflection reflection, String path, String field) {
    SpecResolution r = reflection.resolve(path);
    if (r == null
        || r.kind != SpecNodeKind.FORM
        || r.field == null
        || r.field.formFields == null) {
      return false;
    }
    for (FormFieldSpec f : r.field.formFields) {
      if (f.name.equals(field)) {
        return f.url;
      }
    }
    return false;
  }

  /** One absolute URL ({@code http}, {@code https}, {@code ftp}) and nothing else. */
  private static final Pattern ONE_URL =
      Pattern.compile("^(?:https?|ftp)://[^" + WS + "<>`\u2026{}]+\\z");

  /** One absolute URL as an autolink. */
  private static final Pattern ONE_AUTOLINK =
      Pattern.compile("^<((?:https?|ftp)://[^" + WS + "<>`]+)>\\z");

  /**
   * A URL field's value as a rendition writes it (SOM §11.4): a value that is one absolute URL as
   * the autolink {@code <url>}, any other value as it is.
   */
  public static String specUrlAutolink(String value) {
    return ONE_URL.matcher(value).find() ? "<" + value + ">" : value;
  }

  /**
   * A URL field's value in its stored form (SOM §11.3): an autolink {@code <url>} that is the
   * whole value is read as the bare URL; any other value stays as it is. A fixed point, and the
   * inverse of {@link #specUrlAutolink}.
   */
  public static String specNormalizeUrlValue(String value) {
    Matcher m = ONE_AUTOLINK.matcher(trim(value));
    return m.find() ? m.group(1) : value;
  }

  /**
   * The canonical form of the value at {@code path} / {@code field}: a Markdown value ({@link
   * #specValueIsMarkdown}) normalized, a URL field's value ({@link #specValueIsUrl}) in its stored
   * form, any other value as it is.
   */
  public static String specCanonicalValue(
      SpecReflection reflection, String path, String field, String value) {
    if (specValueIsMarkdown(reflection, path, field)) {
      return specNormalizeValueMarkdown(value);
    }
    if (field != null && specValueIsUrl(reflection, path, field)) {
      return specNormalizeUrlValue(value);
    }
    return value;
  }

  /**
   * A copy of {@code doc} with every Markdown value ({@link #specValueIsMarkdown}) in its canonical
   * form and every URL field's value ({@link #specValueIsUrl}) in its stored form: what reading the
   * document's rendition stages (SOM §11.7), so {@code parse(render(doc))} equals it.
   */
  public static SpecDocument specCanonicalValues(SpecModel model, SpecDocument doc) {
    SpecDocument out = new SpecDocument();
    out.loadJson(doc.toJson());
    SpecReflection reflection = new SpecReflection(model);
    for (String path : new ArrayList<>(out.contentPaths())) {
      if (!specValueIsMarkdown(reflection, path, null)) {
        continue;
      }
      String v = out.content(path);
      v = v == null ? "" : v;
      String c = specNormalizeValueMarkdown(v);
      if (!c.equals(v)) {
        out.setContent(path, c);
      }
    }
    for (String path : new ArrayList<>(out.formPaths())) {
      for (String field : new ArrayList<>(out.formFieldNames(path))) {
        String v = out.formField(path, field);
        v = v == null ? "" : v;
        String c = specCanonicalValue(reflection, path, field, v);
        if (!c.equals(v)) {
          out.setFormField(path, field, c);
        }
      }
    }
    return out;
  }

  /** Whether {@code field} holds embedded content (its content type {@code Embedded}). */
  static boolean isEmbedded(SpecField field) {
    if (field == null) {
      return false;
    }
    SpecAnnotation a = field.annotation("ContentType");
    Object type = field.contentType != null ? field.contentType : a == null ? null : a.argument("type");
    return "Embedded".equals(type);
  }

  /**
   * {@code markdown} (a rendition) with every bare same-document reference {@code [ID]} in its
   * prose written as a link to the heading's anchor (SOM §11.3): {@code [ID](#ID)}, or {@code
   * [ID](#A/B/ID)} for the one qualified anchor ending in {@code /ID}; {@code anchorOf} answers the
   * anchor, null for none, and the reference then stays {@code [ID]}.
   */
  public static String specLinkValueReferences(String markdown, Function<String, String> anchorOf) {
    List<String> lines = split(markdown);
    List<Kind> kinds = classify(lines);
    List<String> out = new ArrayList<>();
    int i = 0;
    while (i < lines.size()) {
      if (kinds.get(i) != Kind.PROSE) {
        out.add(lines.get(i++));
        continue;
      }
      int j = i;
      while (j < lines.size() && kinds.get(j) == Kind.PROSE) {
        j++;
      }
      String text = String.join("\n", lines.subList(i, j));
      out.add(text.contains("[") ? linkBare(text, anchorOf) : text);
      i = j;
    }
    return String.join("\n", out);
  }

  /** A bare reference: {@code [ID]} not followed by a destination, bracket, attributes or colon. */
  private static final Pattern BARE_REFERENCE =
      Pattern.compile("(?<![\\]!\\\\])\\[([A-Za-z0-9][A-Za-z0-9_.\\-]*)\\](?![(\\[{:])");

  private static String linkBare(String text, Function<String, String> anchorOf) {
    Masks m = new Masks();
    String s = maskLiterals(text, m);
    s =
        replaceAll(
            BARE_REFERENCE,
            s,
            x -> {
              String id = x.group(1);
              String anchor = anchorOf.apply(id);
              return anchor == null ? x.group(0) : "[" + id + "](#" + anchor + ")";
            });
    return m.restore(s);
  }

  /** What the normalizer never touches inline, masked in {@code m}. */
  private static String maskLiterals(String text, Masks m) {
    String s = maskCodeSpans(text, m);
    s = m.maskAll(s, ESCAPE);
    for (Pattern re : REVIEW_MARKS) {
      s = m.maskAll(s, re);
    }
    s = m.maskAll(s, CITATION);
    s = m.maskAll(s, SPAN_ATTRIBUTES);
    s = m.maskAll(s, LINK_DESTINATION);
    s = m.maskAll(s, AUTOLINK);
    s = m.maskAll(s, ALLOWED_HTML);
    return s;
  }

  // ---------------------------------------------------------------------------
  // Lines.
  // ---------------------------------------------------------------------------

  /** What a line of a value is, for the normalizer. */
  private enum Kind {
    /** Text the normalizer writes canonically. */
    PROSE,
    /** A fence line or a line inside fenced code. */
    CODE,
    /** A blockquote line. */
    QUOTE,
    /** A reading-notation div fence, or a line of a codec div. */
    DIV
  }

  private static List<String> split(String text) {
    return new ArrayList<>(Arrays.asList(text.split("\n", -1)));
  }

  private static final Pattern FENCE_OPEN =
      Pattern.compile("^ {0,3}(`{3,}|~{3,})([^\\n\\r\\u2028\\u2029]*)\\z");
  private static final Pattern FENCE_CLOSE = Pattern.compile("^ {0,3}(`{3,}|~{3,})" + S + "*\\z");
  private static final Pattern DIV_FENCE = Pattern.compile("^ {0,3}:{3,}");
  private static final Pattern QUOTE_LINE = Pattern.compile("^ {0,3}>");

  /** The opening fence of a div the codec writes itself: {@code refs}, {@code records}, {@code rejected}. */
  private static final Pattern CODEC_DIV_OPEN =
      Pattern.compile(
          "^ {0,3}:{3,}"
              + S
              + "*(?:\\{\\.(?:refs|records|rejected)(?:["
              + WS
              + "}])[^}]*\\}?|(?:refs|records|rejected))"
              + S
              + "*\\z");

  private static final Pattern DIV_CLOSE = Pattern.compile("^ {0,3}:{3,}" + S + "*\\z");

  private static List<Kind> classify(List<String> lines) {
    List<Kind> kinds = new ArrayList<>();
    String fence = null;
    // Inside a div the codec writes (its fences included): the depth of the divs open in it.
    int codecDiv = 0;
    for (String line : lines) {
      if (codecDiv > 0) {
        kinds.add(Kind.DIV);
        if (DIV_CLOSE.matcher(line).find()) {
          codecDiv--;
        } else if (DIV_FENCE.matcher(line).find()) {
          codecDiv++;
        }
        continue;
      }
      if (fence == null && CODEC_DIV_OPEN.matcher(line).find()) {
        kinds.add(Kind.DIV);
        codecDiv = 1;
        continue;
      }
      if (fence != null) {
        kinds.add(Kind.CODE);
        Matcher close = FENCE_CLOSE.matcher(line);
        if (close.find()
            && close.group(1).charAt(0) == fence.charAt(0)
            && close.group(1).length() >= fence.length()) {
          fence = null;
        }
        continue;
      }
      Matcher open = FENCE_OPEN.matcher(line);
      if (open.find() && !(open.group(1).charAt(0) == '`' && open.group(2).contains("`"))) {
        fence = open.group(1);
        kinds.add(Kind.CODE);
      } else if (QUOTE_LINE.matcher(line).find()) {
        kinds.add(Kind.QUOTE);
      } else if (DIV_FENCE.matcher(line).find()) {
        kinds.add(Kind.DIV);
      } else {
        kinds.add(Kind.PROSE);
      }
    }
    return kinds;
  }

  // ---------------------------------------------------------------------------
  // Inline: each run of prose lines, its literal parts masked.
  // ---------------------------------------------------------------------------

  /** A masked part: {@code <n>}. */
  private static final Pattern PLACEHOLDER = Pattern.compile("\\uE000(\\d+)\\uE001");

  private static final class Masks {
    final List<String> parts = new ArrayList<>();

    String mask(String s) {
      parts.add(s);
      return "" + (parts.size() - 1) + "";
    }

    String maskAll(String s, Pattern re) {
      return replaceAll(re, s, m -> mask(m.group(0)));
    }

    String restore(String s) {
      String out = s;
      while (PLACEHOLDER.matcher(out).find()) {
        out = replaceAll(PLACEHOLDER, out, m -> parts.get(Integer.parseInt(m.group(1))));
      }
      return out;
    }
  }

  /** {@code s} with every match of {@code re} replaced by {@code f}'s text, taken literally. */
  private static String replaceAll(Pattern re, String s, Function<Matcher, String> f) {
    Matcher m = re.matcher(s);
    StringBuilder b = new StringBuilder();
    int last = 0;
    while (m.find()) {
      b.append(s, last, m.start()).append(f.apply(m));
      last = m.end();
    }
    return b.append(s, last, s.length()).toString();
  }

  private static final Pattern ESCAPE = Pattern.compile("\\\\[!-/:-@\\[-`{-~]");
  private static final List<Pattern> REVIEW_MARKS =
      Arrays.asList(
          Pattern.compile("\\{\\+\\+[\\s\\S]*?\\+\\+\\}"),
          Pattern.compile("\\{--[\\s\\S]*?--\\}"),
          Pattern.compile("\\{~~[\\s\\S]*?~~\\}"),
          Pattern.compile("\\{==[\\s\\S]*?==\\}"),
          Pattern.compile("\\{>>[\\s\\S]*?<<\\}"),
          Pattern.compile("\\{[@#][^}\\n]*\\}"));
  private static final Pattern CITATION =
      Pattern.compile("\\((?:->|<-|<~) [^()\\n]*(?:\\([^()\\n]*\\)[^()\\n]*)*\\)");
  private static final Pattern SPAN_ATTRIBUTES = Pattern.compile("\\]\\{[^}\\n]*\\}");
  private static final Pattern SAME_DOCUMENT_LINK =
      Pattern.compile("\\[([^\\[\\]\\n]+)\\]\\(#([^()" + WS + "]+)\\)");
  private static final Pattern LINK_DESTINATION = Pattern.compile("\\]\\([^)\\n]*\\)");
  private static final Pattern AUTOLINK =
      Pattern.compile(
          "<(?:[A-Za-z][A-Za-z0-9+.\\-]{1,31}:[^"
              + WS
              + "<>]*|[^"
              + WS
              + "<>@]+@[^"
              + WS
              + "<>@]+)>");
  private static final Pattern ALLOWED_HTML =
      Pattern.compile(
          "<!--[\\s\\S]*?-->|</?(?:a|br|details|summary)(?:" + S + "[^<>]*)?/?>",
          Pattern.CASE_INSENSITIVE);
  private static final Pattern PLACEHOLDER_TAG =
      Pattern.compile(
          "(?<![\\]\\p{L}\\p{N}])<([A-Za-z][A-Za-z0-9_.\\-]*(?: [A-Za-z0-9_.\\-]+)*)>");
  /** The marks of a schematic URL: an ellipsis or a {@code {placeholder}}. */
  private static final Pattern SCHEMATIC_URL = Pattern.compile("[\u2026{}]");

  private static final Pattern BARE_URL =
      Pattern.compile("(?<![\\w/:.@\\-])(?:https?|ftp)://[^" + WS + "<>\\uE000\\uE001]+");
  private static final Pattern STRONG =
      Pattern.compile(
          "(?<![\\p{L}\\p{N}_])__(?![" + WS + "_])([^\\n]*?[^" + WS + "_])__(?![\\p{L}\\p{N}_])");
  private static final Pattern EMPHASIS =
      Pattern.compile(
          "(?<![\\p{L}\\p{N}_])_(?![" + WS + "_])([^\\n]*?[^" + WS + "_])_(?![\\p{L}\\p{N}_])");

  private static List<String> normalizeInline(List<String> lines, List<Kind> kinds) {
    List<String> out = new ArrayList<>();
    int i = 0;
    while (i < lines.size()) {
      if (kinds.get(i) != Kind.PROSE) {
        out.add(lines.get(i++));
        continue;
      }
      int j = i;
      while (j < lines.size() && kinds.get(j) == Kind.PROSE) {
        j++;
      }
      out.addAll(split(inline(String.join("\n", lines.subList(i, j)))));
      i = j;
    }
    return out;
  }

  private static String inline(String text) {
    Masks m = new Masks();
    String s = maskCodeSpans(text, m);
    s = m.maskAll(s, ESCAPE);
    for (Pattern re : REVIEW_MARKS) {
      s = m.maskAll(s, re);
    }
    s = m.maskAll(s, CITATION);
    s = m.maskAll(s, SPAN_ATTRIBUTES);
    // A reference to a section of this document is its id in brackets.
    s =
        replaceAll(
            SAME_DOCUMENT_LINK,
            s,
            x -> {
              String id = x.group(1);
              String anchor = x.group(2);
              String last = anchor.substring(anchor.lastIndexOf('/') + 1);
              return last.equals(id) ? "[" + id + "]" : x.group(0);
            });
    s = m.maskAll(s, LINK_DESTINATION);
    s = m.maskAll(s, AUTOLINK);
    s = m.maskAll(s, ALLOWED_HTML);
    s = replaceAll(PLACEHOLDER_TAG, s, x -> "{" + x.group(1) + "}");
    s =
        replaceAll(
            BARE_URL,
            s,
            x -> {
              String[] ur = trimUrl(x.group(0));
              // A schematic URL (`https://…/t/{slug}`) names no address: an autolink would
              // link to nothing, so it is left for the author (a code span).
              if (SCHEMATIC_URL.matcher(ur[0]).find()) {
                return x.group(0);
              }
              return m.mask("<" + ur[0] + ">") + ur[1];
            });
    s = replaceAll(STRONG, s, x -> x.group(1).contains("*") ? x.group(0) : "**" + x.group(1) + "**");
    s = replaceAll(EMPHASIS, s, x -> x.group(1).contains("*") ? x.group(0) : "*" + x.group(1) + "*");
    return m.restore(s);
  }

  /**
   * Masks every code span (CommonMark: a backtick run closed by the next run of the same length);
   * an unclosed run and an escaped backtick stay text.
   */
  private static String maskCodeSpans(String s, Masks m) {
    StringBuilder b = new StringBuilder();
    int i = 0;
    while (i < s.length()) {
      // A backslash escape outside a code span: an escaped backtick opens none.
      if (s.charAt(i) == '\\' && i + 1 < s.length()) {
        b.append(s, i, i + 2);
        i += 2;
        continue;
      }
      if (s.charAt(i) != '`') {
        b.append(s.charAt(i++));
        continue;
      }
      int n = i;
      while (n < s.length() && s.charAt(n) == '`') {
        n++;
      }
      int run = n - i;
      int k = n;
      int close = -1;
      while (k < s.length()) {
        if (s.charAt(k) != '`') {
          k++;
          continue;
        }
        int e = k;
        while (e < s.length() && s.charAt(e) == '`') {
          e++;
        }
        if (e - k == run) {
          close = e;
          break;
        }
        k = e;
      }
      if (close < 0) {
        b.append(s, i, n);
        i = n;
      } else {
        b.append(m.mask(s.substring(i, close)));
        i = close;
      }
    }
    return b.toString();
  }

  /**
   * A bare URL without the punctuation that ends its sentence (GFM's autolink rule): trailing
   * {@code .,:;!?'"*_} and a {@code )} the URL does not open. Answers the URL and the rest.
   */
  private static String[] trimUrl(String url) {
    int end = url.length();
    while (end > 0) {
      char c = url.charAt(end - 1);
      if (".,:;!?'\"*_".indexOf(c) >= 0) {
        end--;
      } else if (c == ')' && count(url, end, ')') > count(url, end, '(')) {
        end--;
      } else {
        break;
      }
    }
    return new String[] {url.substring(0, end), url.substring(end)};
  }

  private static int count(String s, int end, char c) {
    int n = 0;
    for (int i = 0; i < end; i++) {
      if (s.charAt(i) == c) {
        n++;
      }
    }
    return n;
  }

  // ---------------------------------------------------------------------------
  // Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
  // ---------------------------------------------------------------------------

  private static final Pattern DELIMITER_ROW =
      Pattern.compile(
          "^ {0,3}\\|?" + S + "*:?-+:?" + S + "*(?:\\|" + S + "*:?-+:?" + S + "*)*\\|?" + S
              + "*\\z");
  private static final Pattern BOLD_LINE =
      Pattern.compile("^\\*\\*(?![" + WS + "*])([^*\\n]*[^" + WS + "*])\\*\\*\\z");
  private static final Pattern LIST_ITEM = Pattern.compile("^( *)([-*+]|\\d{1,9}[.)])( +|\\z)");
  private static final Pattern BULLET_ITEM = Pattern.compile("^( *)[-*+] +" + NS);
  private static final Pattern PIPE = Pattern.compile("(?<!\\\\)\\|");

  /** A line and its kind. */
  private static final class Line {
    final String text;
    final Kind kind;

    Line(String text, Kind kind) {
      this.text = text;
      this.kind = kind;
    }
  }

  private static List<String> normalizeBlocks(List<String> lines, List<Kind> kinds) {
    List<Line> ls = new ArrayList<>();
    for (int i = 0; i < lines.size(); i++) {
      ls.add(new Line(lines.get(i), kinds.get(i)));
    }
    ls = tables(ls);
    ls = leadIns(ls);
    ls = lists(ls);
    return blankLines(ls);
  }

  private static String trim(String s) {
    return SpecReviewAnnotations.trim(s);
  }

  private static boolean isBlank(Line l) {
    return l.kind == Kind.PROSE && trim(l.text).isEmpty();
  }

  /** Splits a table row on its unescaped pipes, the outer ones dropped. */
  private static List<String> cells(String row) {
    String r = trim(row);
    if (r.startsWith("|")) {
      r = r.substring(1);
    }
    if (r.endsWith("|") && !r.endsWith("\\|")) {
      r = r.substring(0, r.length() - 1);
    }
    List<String> cells = new ArrayList<>();
    StringBuilder b = new StringBuilder();
    for (int i = 0; i < r.length(); i++) {
      char c = r.charAt(i);
      if (c == '\\' && i + 1 < r.length()) {
        b.append(c).append(r.charAt(i + 1));
        i++;
      } else if (c == '|') {
        cells.add(trim(b.toString()));
        b.setLength(0);
      } else {
        b.append(c);
      }
    }
    cells.add(trim(b.toString()));
    return cells;
  }

  private static String delimiterCell(String c) {
    return (c.startsWith(":") ? ":" : "") + "---" + (c.endsWith(":") ? ":" : "");
  }

  private static boolean hasPipe(String s) {
    return PIPE.matcher(s).find();
  }

  private static List<Line> tables(List<Line> ls) {
    List<Line> out = new ArrayList<>();
    int i = 0;
    while (i < ls.size()) {
      Line l = ls.get(i);
      boolean isTable =
          l.kind == Kind.PROSE
              && hasPipe(l.text)
              && i + 1 < ls.size()
              && ls.get(i + 1).kind == Kind.PROSE
              && hasPipe(ls.get(i + 1).text)
              && DELIMITER_ROW.matcher(ls.get(i + 1).text).find()
              && cells(l.text).size() == cells(ls.get(i + 1).text).size();
      if (!isTable) {
        out.add(ls.get(i++));
        continue;
      }
      if (!out.isEmpty() && !isBlank(out.get(out.size() - 1))) {
        out.add(new Line("", Kind.PROSE));
      }
      out.add(new Line(SpecMarkdownTable.row(cells(l.text)), Kind.PROSE));
      List<String> delims = new ArrayList<>();
      for (String c : cells(ls.get(i + 1).text)) {
        delims.add(delimiterCell(c));
      }
      out.add(new Line(SpecMarkdownTable.row(delims), Kind.PROSE));
      int j = i + 2;
      while (j < ls.size()
          && ls.get(j).kind == Kind.PROSE
          && !trim(ls.get(j).text).isEmpty()
          && hasPipe(ls.get(j).text)) {
        out.add(new Line(SpecMarkdownTable.row(cells(ls.get(j).text)), Kind.PROSE));
        j++;
      }
      if (j < ls.size() && !isBlank(ls.get(j))) {
        out.add(new Line("", Kind.PROSE));
      }
      i = j;
    }
    return out;
  }

  /** Whether {@code l} can follow a bold line as the paragraph it heads. */
  private static boolean isParagraphLine(Line l) {
    return l.kind == Kind.PROSE
        && !trim(l.text).isEmpty()
        && !l.text.startsWith(" ")
        && !l.text.startsWith("**")
        && !l.text.startsWith("|")
        && !l.text.startsWith("\\#")
        && !l.text.startsWith("<")
        && !LIST_ITEM.matcher(l.text).find();
  }

  private static List<Line> leadIns(List<Line> ls) {
    List<Line> out = new ArrayList<>();
    int i = 0;
    while (i < ls.size()) {
      Line l = ls.get(i);
      Matcher bold = l.kind == Kind.PROSE ? BOLD_LINE.matcher(l.text) : null;
      boolean found = bold != null && bold.find();
      boolean startsBlock = out.isEmpty() || isBlank(out.get(out.size() - 1));
      if (found && startsBlock) {
        int j = i + 1;
        if (j < ls.size() && isBlank(ls.get(j))) {
          j++;
        }
        if (j < ls.size() && isParagraphLine(ls.get(j))) {
          String label = bold.group(1);
          String stop = ".:!?".indexOf(label.charAt(label.length() - 1)) >= 0 ? "" : ".";
          out.add(new Line("**" + label + stop + "** " + ls.get(j).text, Kind.PROSE));
          i = j + 1;
          continue;
        }
      }
      out.add(ls.get(i++));
    }
    return out;
  }

  /**
   * Bullet lists nested by three or four spaces are written with two-space nesting, where that
   * keeps the structure: every line of the list a bullet item, every indent a multiple of the unit,
   * no level skipped.
   */
  private static List<Line> lists(List<Line> ls) {
    List<Line> out = new ArrayList<>(ls);
    int i = 0;
    while (i < out.size()) {
      if (out.get(i).kind != Kind.PROSE || !BULLET_ITEM.matcher(out.get(i).text).find()) {
        i++;
        continue;
      }
      int j = i;
      while (j < out.size()
          && out.get(j).kind == Kind.PROSE
          && !trim(out.get(j).text).isEmpty()) {
        j++;
      }
      List<Line> block = new ArrayList<>(out.subList(i, j));
      List<Integer> indents = new ArrayList<>();
      boolean safe = true;
      for (Line l : block) {
        Matcher m = BULLET_ITEM.matcher(l.text);
        if (!m.find()) {
          safe = false;
          break;
        }
        indents.add(m.group(1).length());
      }
      int unit = 0;
      for (int n : indents) {
        if (n > 0 && (unit == 0 || n < unit)) {
          unit = n;
        }
      }
      // Four spaces under a two-column bullet still nest; more would read as indented code, so
      // only a unit of three or four is rewritten.
      if (safe && unit > 2 && unit <= 4 && indents.get(0) == 0) {
        int level = 0;
        for (int n : indents) {
          if (n % unit != 0 || n / unit > level + 1) {
            safe = false;
          }
          level = n / unit;
        }
        if (safe) {
          for (int k = 0; k < block.size(); k++) {
            int lv = indents.get(k) / unit;
            out.set(
                i + k,
                new Line("  ".repeat(lv) + block.get(k).text.substring(indents.get(k)), Kind.PROSE));
          }
        }
      }
      i = j;
    }
    return out;
  }

  /** Single blank lines, none at the start or the end; a prose line of white space alone is blank. */
  private static List<String> blankLines(List<Line> ls) {
    List<String> out = new ArrayList<>();
    boolean blank = false;
    for (Line l : ls) {
      if (isBlank(l)) {
        blank = !out.isEmpty();
        continue;
      }
      if (blank) {
        out.add("");
      }
      blank = false;
      out.add(l.text);
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Prose references.
  // ---------------------------------------------------------------------------

  /**
   * The section ids the prose of a stored value names, for the instance tier's prose-reference
   * check ({@code danglingProseReference}, SOM §9) and the document set's ({@code
   * crossProseReferenceDangling}). Read from the prose lines only, with what the normalizer never
   * touches masked: fenced code, blockquotes, code spans, review marks, citations and divs the
   * codec writes name nothing.
   */
  static final class ProseReferences {
    /** The ids of bare references {@code [ID]}: a section of the same document. */
    final List<String> sameDocument;

    /**
     * Section-id shaped words written without brackets ({@code INEN-INTE-UC-12}): upper-case
     * segments joined by hyphens, two segments at least.
     */
    final List<String> bare;

    /** The links into another document, {@code [ID](<file>#<anchor>)}: {id, file}. */
    final List<String[]> links;

    ProseReferences(List<String> sameDocument, List<String> bare, List<String[]> links) {
      this.sameDocument = sameDocument;
      this.bare = bare;
      this.links = links;
    }
  }

  /** A link whose destination {@link #maskLiterals} masked: {@code [text} and the mask. */
  private static final Pattern MASKED_LINK =
      Pattern.compile("\\[([A-Za-z0-9][A-Za-z0-9_.\\-]*)\\uE000(\\d+)\\uE001");

  /** A masked destination {@code ](<file>#<anchor>)}: a file before the hash names another document. */
  private static final Pattern FILE_DESTINATION =
      Pattern.compile("^\\]\\(([^#()" + WS + "]+)#([^()" + WS + "]+)\\)\\z");

  /**
   * A section-id shaped word outside brackets: upper-case letters and digits in two segments at
   * least, joined by single hyphens. A word after a colon is a release-qualified id ({@code
   * 1.0.2:CHI-ITEM-7}): another release's item, not read.
   */
  private static final Pattern BARE_SECTION_ID =
      Pattern.compile(
          "(?<![A-Za-z0-9_\\-\\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\\-])");

  /** The section ids {@code value}'s prose names (see {@link ProseReferences}). */
  static ProseReferences specProseReferences(String value) {
    List<String> same = new ArrayList<>();
    List<String> bare = new ArrayList<>();
    List<String[]> links = new ArrayList<>();
    List<String> lines = split(value);
    List<Kind> kinds = classify(lines);
    int i = 0;
    while (i < lines.size()) {
      if (kinds.get(i) != Kind.PROSE) {
        i++;
        continue;
      }
      int j = i;
      while (j < lines.size() && kinds.get(j) == Kind.PROSE) {
        j++;
      }
      Masks m = new Masks();
      String s = maskLiterals(String.join("\n", lines.subList(i, j)), m);
      Matcher x = BARE_REFERENCE.matcher(s);
      while (x.find()) {
        same.add(x.group(1));
      }
      x = MASKED_LINK.matcher(s);
      while (x.find()) {
        String dest = m.parts.get(Integer.parseInt(x.group(2)));
        Matcher d = FILE_DESTINATION.matcher(dest);
        if (d.find()) {
          links.add(new String[] {x.group(1), d.group(1)});
        }
      }
      x = BARE_SECTION_ID.matcher(s);
      while (x.find()) {
        bare.add(x.group(1));
      }
      i = j;
    }
    return new ProseReferences(same, bare, links);
  }
}
