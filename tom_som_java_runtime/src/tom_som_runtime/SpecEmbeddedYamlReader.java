package tom_som_runtime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * The YAML reader of embedded values ({@link SpecEmbeddedParse#parse}): a
 * dependency-free reader of the YAML 1.2 a hand-written embedded value holds,
 * into nodes that know their line and their source span. {@link Yaml} reads
 * only the constrained subset the {@code *.tomspecs.yaml} codec writes; an
 * embedded value is written by hand, so this reader takes what the Dart
 * reference's {@code package:yaml} takes there:
 *
 * <ul>
 *   <li>block mappings and sequences (compact {@code - key: v} and {@code - - x}
 *       included, a sequence at its key's indentation too);
 *   <li>plain scalars (folded over continuation lines), single- and
 *       double-quoted scalars (with their escapes and line folding), literal
 *       and folded block scalars ({@code |}, {@code >}, chomping and an
 *       explicit indentation indicator);
 *   <li>flow sequences and mappings, nested;
 *   <li>anchors and aliases (an alias is the anchored node itself), the tag
 *       {@code !!str} (other tags are read and ignored), comments, and a
 *       leading {@code ---} / trailing {@code ...} document marker.
 * </ul>
 *
 * A plain scalar is typed by the YAML 1.2 core schema ({@link Yaml#typedScalar}):
 * a date stays its string. What it does not read is an error at a line
 * ({@link YamlError}); a duplicate mapping key is one too, as it is for
 * {@code package:yaml}. Package-private: {@link SpecEmbeddedParse} is the API.
 */
final class SpecEmbeddedYamlReader {
  /** A node: a scalar, a mapping or a sequence, with its line and span. */
  static final class Node {
    static final int SCALAR = 0;
    static final int MAP = 1;
    static final int SEQ = 2;

    final int kind;
    /** The 1-based line the node starts on. */
    final int line;
    /** The source span of a scalar: offsets [start, end). */
    int start;
    int end;
    /** A scalar's value (core-schema typed when plain). */
    Object value;
    /** A scalar's source text (a key's, for a finding). */
    String text;
    final List<Node> keys = new ArrayList<>();
    final List<Node> values = new ArrayList<>();
    final List<Node> items = new ArrayList<>();

    Node(int kind, int line) {
      this.kind = kind;
      this.line = line;
    }
  }

  /** Why the text does not read, at a 1-based line. */
  static final class YamlError extends RuntimeException {
    private static final long serialVersionUID = 1L;
    final int line;

    YamlError(String message, int line) {
      super(message);
      this.line = line;
    }
  }

  private final String s;
  private final int len;
  private int pos;
  private final int[] lineStarts;
  private final Map<String, Node> anchors = new HashMap<>();

  private SpecEmbeddedYamlReader(String text) {
    this.s = text;
    this.len = text.length();
    List<Integer> starts = new ArrayList<>();
    starts.add(0);
    for (int i = 0; i < len; i++) {
      if (text.charAt(i) == '\n') {
        starts.add(i + 1);
      }
    }
    lineStarts = new int[starts.size()];
    for (int i = 0; i < lineStarts.length; i++) {
      lineStarts[i] = starts.get(i);
    }
  }

  /** Reads {@code text}: its root node (an empty text: a null scalar at line 1). */
  static Node read(String text) {
    return new SpecEmbeddedYamlReader(text).document();
  }

  // --- positions ------------------------------------------------------------

  private int lineIndex(int offset) {
    int lo = 0;
    int hi = lineStarts.length - 1;
    while (lo < hi) {
      int mid = (lo + hi + 1) >>> 1;
      if (lineStarts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  private int line(int offset) {
    return lineIndex(offset) + 1;
  }

  private int col(int offset) {
    return offset - lineStarts[lineIndex(offset)];
  }

  private int lineEnd(int offset) {
    int e = s.indexOf('\n', offset);
    return e < 0 ? len : e;
  }

  private char at(int i) {
    return i < len ? s.charAt(i) : '\0';
  }

  private boolean isBreak(char c) {
    return c == '\n' || c == '\r' || c == '\0';
  }

  private boolean isBlank(char c) {
    return c == ' ' || c == '\t' || isBreak(c);
  }

  private boolean onlyWhitespaceBefore(int offset) {
    for (int i = lineStarts[lineIndex(offset)]; i < offset; i++) {
      char c = s.charAt(i);
      if (c != ' ' && c != '\t') {
        return false;
      }
    }
    return true;
  }

  private void skipInlineSpaces() {
    while (pos < len && (s.charAt(pos) == ' ' || s.charAt(pos) == '\t')) {
      pos++;
    }
  }

  /** After the inline spaces: the end of the line, or a comment. */
  private boolean atLineEndOrComment() {
    skipInlineSpaces();
    char c = at(pos);
    if (isBreak(c)) {
      return true;
    }
    return c == '#' && (pos == 0 || s.charAt(pos - 1) == ' ' || s.charAt(pos - 1) == '\t'
        || onlyWhitespaceBefore(pos));
  }

  /**
   * Moves to the next content character that starts a line's content: stays
   * when {@code pos} already is one; else the rest of the line must be blank
   * or a comment. False at the end of the text.
   */
  private boolean gotoContent() {
    while (true) {
      skipInlineSpaces();
      if (pos >= len) {
        return false;
      }
      char c = s.charAt(pos);
      if (c == '\n' || c == '\r') {
        pos++;
        continue;
      }
      if (c == '#' && (pos == 0 || isBlank(s.charAt(pos - 1)))) {
        pos = lineEnd(pos);
        continue;
      }
      if (!onlyWhitespaceBefore(pos)) {
        throw new YamlError("unexpected text after a value", line(pos));
      }
      for (int i = lineStarts[lineIndex(pos)]; i < pos; i++) {
        if (s.charAt(i) == '\t') {
          throw new YamlError("tab characters must not be used in indentation", line(pos));
        }
      }
      return true;
    }
  }

  private boolean isSeqIndicator() {
    return at(pos) == '-' && isBlank(at(pos + 1));
  }

  private boolean isDocumentMarker() {
    return col(pos) == 0
        && (s.startsWith("---", pos) || s.startsWith("...", pos))
        && isBlank(at(pos + 3));
  }

  // --- the document ---------------------------------------------------------

  private Node document() {
    pos = 0;
    if (!gotoContent()) {
      return emptyScalar(1, 0);
    }
    while (at(pos) == '%' && col(pos) == 0) {
      pos = lineEnd(pos);
      if (!gotoContent()) {
        return emptyScalar(1, 0);
      }
    }
    if (s.startsWith("---", pos) && isBlank(at(pos + 3)) && col(pos) == 0) {
      int markerLine = line(pos);
      pos += 3;
      if (atLineEndOrComment()) {
        if (!gotoContent() || isDocumentMarker()) {
          Node empty = emptyScalar(markerLine, pos);
          finish();
          return empty;
        }
      }
    }
    Node root;
    if (isDocumentMarker() && s.startsWith("...", pos)) {
      root = emptyScalar(line(pos), pos);
    } else {
      root = blockNode(-1);
    }
    finish();
    return root;
  }

  private void finish() {
    if (!gotoContent()) {
      return;
    }
    if (isDocumentMarker() && s.startsWith("...", pos)) {
      pos += 3;
      if (!gotoContent()) {
        return;
      }
    }
    if (isDocumentMarker()) {
      throw new YamlError("only one document is allowed", line(pos));
    }
    throw new YamlError("unexpected content", line(pos));
  }

  private Node emptyScalar(int line, int offset) {
    Node n = new Node(Node.SCALAR, line);
    n.start = offset;
    n.end = offset;
    n.text = "";
    n.value = null;
    return n;
  }

  // --- block nodes ----------------------------------------------------------

  /** The node starting at {@code pos} (a line's content, or after "- "). */
  private Node blockNode(int parentIndent) {
    int propsLine = line(pos);
    String[] props = properties();
    Node node;
    if ((props[0] != null || props[1] != null) && atLineEndOrComment()) {
      node = nodeOnNextLines(parentIndent, propsLine, pos, false);
    } else if (isSeqIndicator()) {
      node = blockSequence(col(pos));
    } else if (looksLikeMapKey()) {
      node = blockMapping(col(pos));
    } else {
      node = inlineNode(parentIndent);
    }
    return withProperties(node, props);
  }

  /** The node of a value whose line holds nothing more: on the lines below. */
  private Node nodeOnNextLines(int indent, int emptyLine, int emptyOffset, boolean seqAtIndent) {
    if (!gotoContent() || isDocumentMarker()) {
      return emptyScalar(emptyLine, emptyOffset);
    }
    int c = col(pos);
    if (c > indent) {
      return blockNode(indent);
    }
    if (seqAtIndent && c == indent && isSeqIndicator()) {
      return blockSequence(indent);
    }
    return emptyScalar(emptyLine, emptyOffset);
  }

  /** Reads the anchor and tag before a node: {anchor, tag}, each or null. */
  private String[] properties() {
    String anchor = null;
    String tag = null;
    while (true) {
      char c = at(pos);
      if (c == '&' || c == '!') {
        int start = ++pos;
        while (pos < len && !isBlank(s.charAt(pos)) && ",[]{}".indexOf(s.charAt(pos)) < 0) {
          pos++;
        }
        String name = s.substring(start, pos);
        if (c == '&') {
          if (name.isEmpty()) {
            throw new YamlError("an anchor needs a name", line(pos));
          }
          anchor = name;
        } else {
          tag = "!" + name;
        }
        skipInlineSpaces();
        continue;
      }
      return new String[] {anchor, tag};
    }
  }

  private Node withProperties(Node node, String[] props) {
    if (props[1] != null && node.kind == Node.SCALAR
        && (props[1].equals("!!str") || props[1].equals("!"))) {
      node.value = node.text == null ? "" : node.value instanceof String ? node.value : node.text;
    }
    if (props[0] != null) {
      anchors.put(props[0], node);
    }
    return node;
  }

  /** Whether the content at {@code pos} is a block mapping's key. */
  private boolean looksLikeMapKey() {
    int end = lineEnd(pos);
    int i = pos;
    char c = at(i);
    if (c == '?' && isBlank(at(i + 1))) {
      throw new YamlError("complex mapping keys are not supported", line(pos));
    }
    if (c == '"' || c == '\'') {
      i++;
      while (i < end) {
        char d = s.charAt(i);
        if (d == '\\' && c == '"') {
          i += 2;
          continue;
        }
        if (d == c) {
          if (c == '\'' && at(i + 1) == '\'') {
            i += 2;
            continue;
          }
          break;
        }
        i++;
      }
      if (i >= end) {
        return false;
      }
      i++;
      while (i < end && (s.charAt(i) == ' ' || s.charAt(i) == '\t')) {
        i++;
      }
      return at(i) == ':' && isBlank(at(i + 1));
    }
    if (c == '[' || c == '{' || c == '|' || c == '>' || c == '*' || c == '#') {
      return false;
    }
    for (; i < end; i++) {
      char d = s.charAt(i);
      if (d == '#' && i > pos && (s.charAt(i - 1) == ' ' || s.charAt(i - 1) == '\t')) {
        return false;
      }
      if (d == ':' && isBlank(at(i + 1))) {
        return true;
      }
    }
    return false;
  }

  private Node blockSequence(int indent) {
    Node seq = new Node(Node.SEQ, line(pos));
    while (true) {
      int itemLine = line(pos);
      int itemOffset = pos;
      pos++;
      Node item;
      if (atLineEndOrComment()) {
        item = nodeOnNextLines(indent, itemLine, itemOffset + 1, false);
      } else {
        item = blockNode(indent);
      }
      seq.items.add(item);
      if (!gotoContent() || isDocumentMarker()) {
        return seq;
      }
      int c = col(pos);
      if (c < indent) {
        return seq;
      }
      if (c > indent) {
        throw new YamlError("bad indentation of a sequence entry", line(pos));
      }
      if (!isSeqIndicator()) {
        return seq;
      }
    }
  }

  private Node blockMapping(int indent) {
    Node map = new Node(Node.MAP, line(pos));
    while (true) {
      if (isSeqIndicator()) {
        throw new YamlError("a sequence entry is not allowed in a mapping", line(pos));
      }
      if (!looksLikeMapKey()) {
        throw new YamlError("expected a mapping key", line(pos));
      }
      Node key = mappingKey();
      skipInlineSpaces();
      if (at(pos) != ':') {
        throw new YamlError("expected ':'", line(pos));
      }
      pos++;
      Node value;
      if (atLineEndOrComment()) {
        value = nodeOnNextLines(indent, key.line, pos, true);
      } else {
        int propsLine = line(pos);
        String[] props = properties();
        if ((props[0] != null || props[1] != null) && atLineEndOrComment()) {
          value = withProperties(nodeOnNextLines(indent, propsLine, pos, true), props);
        } else {
          value = withProperties(inlineNode(indent), props);
        }
      }
      for (Node k : map.keys) {
        if (Objects.equals(k.value, key.value)
            && (k.value == null || k.value.getClass() == key.value.getClass())) {
          throw new YamlError("duplicate mapping key", key.line);
        }
      }
      map.keys.add(key);
      map.values.add(value);
      if (!gotoContent() || isDocumentMarker()) {
        return map;
      }
      int c = col(pos);
      if (c < indent) {
        return map;
      }
      if (c > indent) {
        throw new YamlError("bad indentation of a mapping entry", line(pos));
      }
    }
  }

  /** A block mapping's key: a quoted or a plain scalar on one line. */
  private Node mappingKey() {
    char c = at(pos);
    if (c == '"' || c == '\'') {
      return quoted(-1);
    }
    int start = pos;
    int end = lineEnd(pos);
    int i = pos;
    while (i < end && !(s.charAt(i) == ':' && isBlank(at(i + 1)))) {
      i++;
    }
    int e = i;
    while (e > start && (s.charAt(e - 1) == ' ' || s.charAt(e - 1) == '\t')) {
      e--;
    }
    Node key = new Node(Node.SCALAR, line(start));
    key.start = start;
    key.end = e;
    key.text = s.substring(start, e);
    key.value = Yaml.typedScalar(key.text);
    pos = e;
    return key;
  }

  /** A node written inline: a scalar, a flow collection, an alias. */
  private Node inlineNode(int indent) {
    char c = at(pos);
    if (c == '|' || c == '>') {
      return blockScalar(indent);
    }
    if (c == '[' || c == '{') {
      return flowCollection();
    }
    if (c == '*') {
      return alias();
    }
    if (c == '"' || c == '\'') {
      return quoted(indent);
    }
    if (isSeqIndicator()) {
      throw new YamlError("a sequence entry is not allowed here", line(pos));
    }
    if ((c == '?' || c == ':') && isBlank(at(pos + 1))) {
      throw new YamlError("a mapping entry is not allowed here", line(pos));
    }
    if (c == '@' || c == '`' || c == '%') {
      throw new YamlError("a plain scalar cannot start with '" + c + "'", line(pos));
    }
    return plainScalar(indent);
  }

  private Node alias() {
    int start = ++pos;
    while (pos < len && !isBlank(s.charAt(pos)) && ",[]{}".indexOf(s.charAt(pos)) < 0) {
      pos++;
    }
    String name = s.substring(start, pos);
    Node target = anchors.get(name);
    if (target == null) {
      throw new YamlError("undefined alias " + name, line(start));
    }
    return target;
  }

  /** A plain scalar in block context, folded over its continuation lines. */
  private Node plainScalar(int indent) {
    int start = pos;
    Node node = new Node(Node.SCALAR, line(start));
    StringBuilder text = new StringBuilder();
    int end = plainLine(text);
    int lastEnd = end;
    // Continuation lines: indented past the parent, not a comment.
    while (true) {
      int save = pos;
      int breaks = 0;
      int p = lineEnd(pos);
      boolean continued = false;
      while (p < len) {
        int ls = p + 1;
        int q = ls;
        while (q < len && (s.charAt(q) == ' ' || s.charAt(q) == '\t')) {
          q++;
        }
        char d = at(q);
        if (d == '\n' || (d == '\r' && at(q + 1) == '\n') || q >= len) {
          if (q >= len) {
            break;
          }
          breaks++;
          p = lineEnd(q);
          continue;
        }
        if (d == '#' || q - ls <= indent || (q - ls == 0
            && (s.startsWith("---", q) || s.startsWith("...", q)) && isBlank(at(q + 3)))) {
          break;
        }
        pos = q;
        StringBuilder more = new StringBuilder();
        int e = plainLine(more);
        if (breaks == 0) {
          text.append(' ');
        } else {
          for (int k = 0; k < breaks; k++) {
            text.append('\n');
          }
        }
        text.append(more);
        lastEnd = e;
        continued = true;
        break;
      }
      if (!continued) {
        pos = save;
        break;
      }
    }
    pos = lastEnd;
    node.start = start;
    node.end = lastEnd;
    node.text = text.toString();
    node.value = Yaml.typedScalar(node.text);
    return node;
  }

  /** One line of a plain scalar from {@code pos}: appends it, answers its end. */
  private int plainLine(StringBuilder out) {
    int start = pos;
    int end = lineEnd(pos);
    int i = pos;
    while (i < end) {
      char d = s.charAt(i);
      if (d == '#' && i > start && (s.charAt(i - 1) == ' ' || s.charAt(i - 1) == '\t')) {
        break;
      }
      if (d == ':' && isBlank(at(i + 1))) {
        throw new YamlError("mapping values are not allowed here", line(i));
      }
      i++;
    }
    int e = i;
    while (e > start && isBlank(s.charAt(e - 1))) {
      e--;
    }
    out.append(s, start, e);
    pos = e;
    return e;
  }

  /** A single- or double-quoted scalar, folded over its lines. */
  private Node quoted(int indent) {
    int start = pos;
    char q = s.charAt(pos++);
    Node node = new Node(Node.SCALAR, line(start));
    StringBuilder out = new StringBuilder();
    while (true) {
      if (pos >= len) {
        throw new YamlError("unterminated quoted scalar", line(len));
      }
      char c = s.charAt(pos);
      if (c == q) {
        if (q == '\'' && at(pos + 1) == '\'') {
          out.append('\'');
          pos += 2;
          continue;
        }
        pos++;
        break;
      }
      if (c == '\r' || c == '\n') {
        // Folding: trailing white space dropped, a single break is a space,
        // each further empty line a line feed.
        int e = out.length();
        while (e > 0 && (out.charAt(e - 1) == ' ' || out.charAt(e - 1) == '\t')) {
          e--;
        }
        out.setLength(e);
        int breaks = 0;
        while (pos < len) {
          char d = s.charAt(pos);
          if (d == '\n') {
            breaks++;
            pos++;
          } else if (d == ' ' || d == '\t' || d == '\r') {
            pos++;
          } else {
            break;
          }
        }
        if (breaks <= 1) {
          out.append(' ');
        } else {
          for (int k = 1; k < breaks; k++) {
            out.append('\n');
          }
        }
        continue;
      }
      if (q == '"' && c == '\\') {
        pos++;
        char e = at(pos);
        if (e == '\n' || e == '\r') {
          // An escaped line break: the lines join with nothing between.
          while (pos < len && (s.charAt(pos) == '\n' || s.charAt(pos) == '\r'
              || s.charAt(pos) == ' ' || s.charAt(pos) == '\t')) {
            if (s.charAt(pos) == '\n') {
              pos++;
              while (pos < len && (s.charAt(pos) == ' ' || s.charAt(pos) == '\t')) {
                pos++;
              }
              break;
            }
            pos++;
          }
          continue;
        }
        pos++;
        switch (e) {
          case '0': out.append('\0'); break;
          case 'a': out.append('\u0007'); break;
          case 'b': out.append('\b'); break;
          case 't': case '\t': out.append('\t'); break;
          case 'n': out.append('\n'); break;
          case 'v': out.append('\u000b'); break;
          case 'f': out.append('\f'); break;
          case 'r': out.append('\r'); break;
          case 'e': out.append('\u001b'); break;
          case ' ': out.append(' '); break;
          case '"': out.append('"'); break;
          case '/': out.append('/'); break;
          case '\\': out.append('\\'); break;
          case 'N': out.append('\u0085'); break;
          case '_': out.append(' '); break;
          case 'L': out.append(' '); break;
          case 'P': out.append(' '); break;
          case 'x': out.appendCodePoint(hex(2)); break;
          case 'u': out.appendCodePoint(hex(4)); break;
          case 'U': out.appendCodePoint(hex(8)); break;
          default:
            throw new YamlError("unknown escape \\" + e, line(pos - 1));
        }
        continue;
      }
      out.append(c);
      pos++;
    }
    node.start = start;
    node.end = pos;
    node.text = s.substring(start, pos);
    node.value = out.toString();
    return node;
  }

  private int hex(int digits) {
    if (pos + digits > len) {
      throw new YamlError("a short escape", line(pos));
    }
    try {
      int v = Integer.parseInt(s.substring(pos, pos + digits), 16);
      pos += digits;
      return v;
    } catch (NumberFormatException e) {
      throw new YamlError("an invalid escape", line(pos));
    }
  }

  /** A literal ({@code |}) or folded ({@code >}) block scalar. */
  private Node blockScalar(int indent) {
    int start = pos;
    boolean literal = s.charAt(pos) == '|';
    Node node = new Node(Node.SCALAR, line(start));
    pos++;
    char chomp = ' ';
    int explicit = 0;
    for (int k = 0; k < 2; k++) {
      char c = at(pos);
      if ((c == '-' || c == '+') && chomp == ' ') {
        chomp = c;
        pos++;
      } else if (c >= '1' && c <= '9' && explicit == 0) {
        explicit = c - '0';
        pos++;
      }
    }
    if (!atLineEndOrComment()) {
      throw new YamlError("unexpected text after a block scalar indicator", line(pos));
    }
    int p = lineEnd(pos);
    p = p < len ? p + 1 : len;
    int contentIndent = explicit > 0 ? Math.max(indent, 0) + explicit : -1;
    List<String> lines = new ArrayList<>();
    int consumedEnd = p;
    int q = p;
    while (q < len) {
      int e = lineEnd(q);
      String raw = s.substring(q, e);
      if (raw.endsWith("\r")) {
        raw = raw.substring(0, raw.length() - 1);
      }
      int sp = 0;
      while (sp < raw.length() && raw.charAt(sp) == ' ') {
        sp++;
      }
      boolean empty = raw.trim().isEmpty();
      if (!empty) {
        if (contentIndent < 0) {
          if (sp <= indent) {
            break;
          }
          contentIndent = sp;
        }
        if (sp < contentIndent) {
          break;
        }
      }
      if (empty) {
        lines.add(contentIndent >= 0 && raw.length() > contentIndent
            ? raw.substring(contentIndent)
            : "");
      } else {
        lines.add(raw.substring(contentIndent));
      }
      consumedEnd = e < len ? e + 1 : len;
      q = consumedEnd;
      if (e >= len) {
        break;
      }
    }
    // Trailing empty lines.
    int trailing = 0;
    while (trailing < lines.size() && lines.get(lines.size() - 1 - trailing).trim().isEmpty()) {
      trailing++;
    }
    List<String> body = lines.subList(0, lines.size() - trailing);
    StringBuilder out = new StringBuilder();
    if (literal) {
      out.append(String.join("\n", body));
    } else {
      boolean prevMore = false;
      boolean first = true;
      int pendingBreaks = 0;
      for (String l : body) {
        if (l.isEmpty()) {
          pendingBreaks++;
          continue;
        }
        boolean more = l.startsWith(" ") || l.startsWith("\t");
        if (!first) {
          if (pendingBreaks == 0) {
            out.append(more || prevMore ? "\n" : " ");
          } else {
            for (int k = 0; k < (more || prevMore ? pendingBreaks + 1 : pendingBreaks); k++) {
              out.append('\n');
            }
          }
        } else {
          for (int k = 0; k < pendingBreaks; k++) {
            out.append('\n');
          }
        }
        out.append(l);
        pendingBreaks = 0;
        prevMore = more;
        first = false;
      }
    }
    if (!body.isEmpty()) {
      if (chomp == '+') {
        for (int k = 0; k <= trailing; k++) {
          out.append('\n');
        }
      } else if (chomp == ' ') {
        out.append('\n');
      }
    } else if (chomp == '+') {
      for (int k = 0; k < trailing; k++) {
        out.append('\n');
      }
    }
    node.start = start;
    node.end = consumedEnd;
    node.text = s.substring(start, Math.min(consumedEnd, len));
    node.value = out.toString();
    pos = consumedEnd;
    return node;
  }

  // --- flow collections -----------------------------------------------------

  private void skipFlowSpace() {
    while (pos < len) {
      char c = s.charAt(pos);
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
        pos++;
      } else if (c == '#' && (pos == 0 || isBlank(s.charAt(pos - 1)))) {
        pos = lineEnd(pos);
      } else {
        return;
      }
    }
  }

  private Node flowCollection() {
    char open = s.charAt(pos);
    char close = open == '[' ? ']' : '}';
    Node node = new Node(open == '[' ? Node.SEQ : Node.MAP, line(pos));
    pos++;
    while (true) {
      skipFlowSpace();
      if (pos >= len) {
        throw new YamlError("the flow collection is never closed", line(len));
      }
      if (s.charAt(pos) == close) {
        pos++;
        return node;
      }
      Node first = flowNode();
      skipFlowSpace();
      Node second = null;
      boolean pair = false;
      if (at(pos) == ':') {
        pair = true;
        pos++;
        skipFlowSpace();
        char d = at(pos);
        if (pos >= len) {
          throw new YamlError("the flow collection is never closed", line(len));
        }
        second = d == ',' || d == close ? emptyScalar(line(pos), pos) : flowNode();
        skipFlowSpace();
      }
      if (open == '{') {
        Node value = pair ? second : emptyScalar(first.line, first.end);
        for (Node k : node.keys) {
          if (Objects.equals(k.value, first.value) && k.kind == Node.SCALAR
              && first.kind == Node.SCALAR) {
            throw new YamlError("duplicate mapping key", first.line);
          }
        }
        node.keys.add(first);
        node.values.add(value);
      } else if (pair) {
        Node single = new Node(Node.MAP, first.line);
        single.keys.add(first);
        single.values.add(second);
        node.items.add(single);
      } else {
        node.items.add(first);
      }
      if (pos >= len) {
        throw new YamlError("the flow collection is never closed", line(len));
      }
      char d = s.charAt(pos);
      if (d == ',') {
        pos++;
        continue;
      }
      if (d != close) {
        throw new YamlError("expected ',' or '" + close + "'", line(pos));
      }
    }
  }

  private Node flowNode() {
    String[] props = properties();
    skipFlowSpace();
    char c = at(pos);
    Node node;
    if (c == '[' || c == '{') {
      node = flowCollection();
    } else if (c == '*') {
      node = alias();
    } else if (c == '"' || c == '\'') {
      node = quoted(-1);
    } else if (c == ',' || c == ']' || c == '}' || pos >= len) {
      node = emptyScalar(line(pos), pos);
    } else {
      int start = pos;
      while (pos < len) {
        char d = s.charAt(pos);
        if (d == ',' || d == '[' || d == ']' || d == '{' || d == '}' || d == '\n' || d == '\r') {
          break;
        }
        if (d == ':' && (isBlank(at(pos + 1)) || ",[]{}".indexOf(at(pos + 1)) >= 0)) {
          break;
        }
        if (d == '#' && pos > start && isBlank(s.charAt(pos - 1))) {
          break;
        }
        pos++;
      }
      int e = pos;
      while (e > start && (s.charAt(e - 1) == ' ' || s.charAt(e - 1) == '\t')) {
        e--;
      }
      node = new Node(Node.SCALAR, line(start));
      node.start = start;
      node.end = e;
      node.text = s.substring(start, e);
      node.value = Yaml.typedScalar(node.text);
    }
    return withProperties(node, props);
  }
}
