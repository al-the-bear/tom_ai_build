package tom_som_runtime;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import java.util.function.BiFunction;
import java.util.function.Function;
import java.util.function.IntUnaryOperator;
import java.util.function.Supplier;
import java.time.OffsetDateTime;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The review annotations of a document (SOM §11.9) — comment blocks, question blocks and
 * CriticMarkup inline marks in its content and form-field values — and the operations that edit
 * them in place. A faithful port of {@code tom_som_dart_runtime/lib/src/spec_review_annotations.dart};
 * the team-review notation (SOM §11.9.8) and the merge's text-level building blocks follow {@code
 * tom_som_typescript_runtime/src/spec_review_annotations.ts}.
 *
 * <p>Every edit is byte-stable outside the annotation it touches. Positions are <b>0-based line
 * numbers within the value</b>, never character offsets. Values are visited in a fixed order —
 * content paths sorted, then form paths sorted with their field names sorted — so "document order"
 * is the same in every runtime.
 */
public final class SpecReviewAnnotations {
  /** The document. */
  public final SpecDocument doc;

  /**
   * The document's id or name, written in front of a comment id cited outside the document
   * ({@code SBP} → {@code SBP C-12}); null for bare ids.
   */
  public final String qualifier;

  /** Wraps {@code doc} with no qualifier. */
  public SpecReviewAnnotations(SpecDocument doc) {
    this(doc, null);
  }

  /**
   * The clock the write operations take a change time from when no {@code at} is passed (SOM
   * §11.9.10); null: the system clock in the writer's offset.
   */
  public final Supplier<String> clock;

  /** Wraps {@code doc}; {@code qualifier} may be null. */
  public SpecReviewAnnotations(SpecDocument doc, String qualifier) {
    this(doc, qualifier, null);
  }

  /**
   * Wraps {@code doc}; {@code qualifier} and {@code clock} may be null. {@code clock} fixes the
   * change time the writes record (the conformance drivers pass a fixed one).
   */
  public SpecReviewAnnotations(SpecDocument doc, String qualifier, Supplier<String> clock) {
    this(doc, qualifier, clock, null);
  }

  /**
   * The document's model, when known: {@link #setMarked} and {@link #markAgainst} then compare and
   * write a Markdown value in its canonical form (SOM §11.3, <i>Markdown inside a value</i>), so a
   * reformatting is no change mark. Null: every value as written.
   */
  public final SpecModel model;

  private final SpecReflection reflection;

  /**
   * Wraps {@code doc}; {@code qualifier}, {@code clock} and {@code model} may be null. {@code
   * model}, given, makes {@link #setMarked} and {@link #markAgainst} compare Markdown values in
   * their canonical form.
   */
  public SpecReviewAnnotations(
      SpecDocument doc, String qualifier, Supplier<String> clock, SpecModel model) {
    this(doc, qualifier, clock, model, null);
  }

  /**
   * The write path of a release in work, or null: {@link #setMarked} and {@link #markAgainst}
   * write release change marks through it, and an accepted proposal becomes a release change mark
   * (SOM §11.9.3).
   */
  public final SpecChangeWriter changeWriter;

  /**
   * Wraps {@code doc}; every argument but {@code doc} may be null. {@code changeWriter}: a release
   * in work (see {@link #changeWriter}).
   */
  public SpecReviewAnnotations(
      SpecDocument doc,
      String qualifier,
      Supplier<String> clock,
      SpecModel model,
      SpecChangeWriter changeWriter) {
    this.doc = doc;
    this.qualifier = qualifier;
    this.clock = clock;
    this.model = model;
    this.changeWriter = changeWriter;
    this.reflection = model == null ? null : new SpecReflection(model);
  }

  /** Whether the value at {@code path} / {@code field} is Markdown in {@link #model}. */
  private boolean isMarkdown(String path, String field) {
    return reflection != null && SpecValueMarkdown.specValueIsMarkdown(reflection, path, field);
  }

  /** The change time a write records: {@code at} normalized, else the clock's. */
  private String time(String at) {
    if (at != null) {
      return normalizeReviewTime(at);
    }
    return clock != null ? clock.get() : systemReviewTime();
  }

  // -------------------------------------------------------------------------
  // Text level: one value.
  // -------------------------------------------------------------------------

  private static final String ARROW = "⬆";
  private static final String VS16 = "️";
  private static final String QUESTION_OPEN = "**❓";
  private static final String COMBINED_OPENER = "**❓ Open questions on these fields**";
  private static final String ANSWER_LABEL = "**Answer:**";
  private static final String EM_DASH_SEP = " — ";
  private static final String STAR = "★";
  private static final String SCALES = "⚖";
  private static final String DECISION_LABEL = "**Decision:**";
  private static final String UNRESOLVED_PREFIX = "open:";

  /** The start of an individual answer line, {@code **Answer (alice, bob):**} (SOM §11.9.8). */
  private static final Pattern INDIVIDUAL_ANSWER =
      Pattern.compile("^\\*\\*Answer \\(([^)]*)\\):\\*\\*");

  /** A member id (SOM §11.9.8): lowercase letters, digits and {@code _}. */
  private static final Pattern MEMBER_ID = Pattern.compile("[a-z0-9_]+");

  private static final Pattern COMMENT_NUMBER = Pattern.compile("[1-9][0-9]*");
  private static final Pattern QUESTION_ID = Pattern.compile("[A-Z][A-Z0-9]*-[0-9]+");

  /**
   * A question header's id with its optional change time (SOM §11.9.2, §11.9.10): {@code BQ-81} or
   * {@code BQ-81 (2026-11-07T14:05+01:00)}.
   */
  private static final Pattern HEADER_ID =
      Pattern.compile("([A-Z][A-Z0-9]*-[0-9]+)(?: \\(([^)]*)\\))?");

  private static final List<String> OPENERS = Arrays.asList("{>>", "{==", "{++", "{--", "{~~");
  private static final Map<String, String> CLOSERS = new LinkedHashMap<>();

  static {
    CLOSERS.put("{>>", "<<}");
    CLOSERS.put("{==", "==}");
    CLOSERS.put("{++", "++}");
    CLOSERS.put("{--", "--}");
    CLOSERS.put("{~~", "~~}");
  }

  /** Whether {@code s} is a member id (SOM §11.9.8): lowercase letters, digits and {@code _}. */
  public static boolean isReviewMemberId(String s) {
    return MEMBER_ID.matcher(s).matches();
  }

  /**
   * A change time as annotations write it (SOM §11.9.10): minutes with the writer's UTC offset,
   * {@code 2026-11-07T14:05+01:00} or {@code 2026-11-07T13:05Z}.
   */
  private static final Pattern REVIEW_TIME =
      Pattern.compile("[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(?:Z|[+-][0-9]{2}:[0-9]{2})");

  /**
   * An ISO 8601 time a caller may pass as {@code at}: minutes, optional seconds and fraction, and
   * an offset or {@code Z}.
   */
  private static final Pattern REVIEW_TIME_IN =
      Pattern.compile(
          "([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2})(?::[0-9]{2}(?:\\.[0-9]+)?)?"
              + "(Z|[+-][0-9]{2}:[0-9]{2})");

  /** Whether {@code s} is a change time of the form SOM §11.9.10 fixes. */
  public static boolean isReviewTime(String s) {
    return REVIEW_TIME.matcher(s).matches();
  }

  /**
   * {@code at} as a change time (SOM §11.9.10): seconds and fractions cut, the offset kept as
   * given. Throws {@link SpecReviewAnnotationError} for any other shape.
   */
  public static String normalizeReviewTime(String at) {
    Matcher m = REVIEW_TIME_IN.matcher(trim(at));
    if (!m.matches()) {
      throw new SpecReviewAnnotationError(
          "\""
              + at
              + "\" is not an ISO 8601 time with an offset or Z (e.g. 2026-11-07T14:05+01:00)");
    }
    return m.group(1) + m.group(2);
  }

  /** The system clock's time as a change time in its local offset. */
  public static String systemReviewTime() {
    return systemReviewTime(OffsetDateTime.now());
  }

  /** {@code now} as a change time in its offset. */
  public static String systemReviewTime(OffsetDateTime now) {
    int secs = now.getOffset().getTotalSeconds();
    String sign = secs < 0 ? "-" : "+";
    int mins = Math.abs(secs) / 60;
    return String.format(
        Locale.ROOT,
        "%04d-%02d-%02dT%02d:%02d%s%02d:%02d",
        now.getYear(),
        now.getMonthValue(),
        now.getDayOfMonth(),
        now.getHour(),
        now.getMinute(),
        sign,
        mins / 60,
        mins % 60);
  }

  /** Comma-separated parts with a trailing change time taken off (SOM §11.9.10). */
  private static final class TimeSplit {
    final List<String> parts;
    final String time;

    TimeSplit(List<String> parts, String time) {
      this.parts = parts;
      this.time = time;
    }
  }

  /**
   * {@code parts} (a header's or an answer's comma-separated parts) split into the parts before a
   * trailing change time and the time (SOM §11.9.10).
   */
  private static TimeSplit splitTime(List<String> parts) {
    if (!parts.isEmpty() && isReviewTime(trim(parts.get(parts.size() - 1)))) {
      return new TimeSplit(
          parts.subList(0, parts.size() - 1), trim(parts.get(parts.size() - 1)));
    }
    return new TimeSplit(parts, null);
  }

  /** {@code s} split on commas, empty parts kept. */
  private static List<String> commaParts(String s) {
    return Arrays.asList(s.split(",", -1));
  }

  /** Whether an answer or a decision begins with {@code open:} (SOM §11.9.8). */
  static boolean isUnresolved(String answer) {
    return answer.startsWith(UNRESOLVED_PREFIX);
  }

  /** A conflict decision's letter: {@code a}…, {@code base}, or null (rewritten text or none). */
  static String decisionLetter(String decision) {
    String t = trimLeft(decision);
    if (t.startsWith("(base)") || t.startsWith("**(base)**")) {
      return "base";
    }
    return isUnresolved(t) ? null : leadingLetter(t);
  }

  /** Whether {@code s} starts with an individual answer label, {@code **Answer (…):**}. */
  private static boolean isIndividualAnswer(String s) {
    return INDIVIDUAL_ANSWER.matcher(s).find();
  }

  /** One parsed block of a value (lines [start, end] inclusive). */
  private static final class Block {
    final int start;
    final int end;
    final SpecReviewAnnotationKind kind;
    List<Question> questions = new ArrayList<>();
    boolean combined;
    /** The parsed comment of a comment block, else null. */
    Comment comment;
    /** The parsed conflict of a conflict block, else null. */
    Conflict conflict;

    Block(int start, int end, SpecReviewAnnotationKind kind) {
      this.start = start;
      this.end = end;
      this.kind = kind;
    }
  }

  /** One question region inside a question block. */
  private static final class Question {
    final int header;
    final int regionEnd;
    final Integer answerLine;
    final String id;
    final String topic;
    final boolean starred;
    final String text;
    final String answer;
    final List<SpecQuestionOption> options;
    final String recommended;
    final List<IndividualAnswer> answers;
    /** The time in the header (SOM §11.9.10), or null. */
    final String changedAt;
    /** The time of the team answer (SOM §11.9.10), or null. */
    final String answerChangedAt;

    Question(
        int header,
        int regionEnd,
        Integer answerLine,
        String id,
        String topic,
        boolean starred,
        String text,
        String answer,
        List<SpecQuestionOption> options,
        String recommended,
        List<IndividualAnswer> answers,
        String changedAt,
        String answerChangedAt) {
      this.header = header;
      this.regionEnd = regionEnd;
      this.answerLine = answerLine;
      this.id = id;
      this.topic = topic;
      this.starred = starred;
      this.text = text;
      this.answer = answer;
      this.options = options;
      this.recommended = recommended;
      this.answers = answers;
      this.changedAt = changedAt;
      this.answerChangedAt = answerChangedAt;
    }
  }

  /** One {@code **Answer (<ids>):**} entry of a question (SOM §11.9.8). */
  private static final class IndividualAnswer {
    /** Value line of the {@code **Answer (…):**} line. */
    final int line;
    /** Last value line of the entry with text (inclusive). */
    final int end;
    final List<String> members;
    final String answer;
    final String changedAt;

    IndividualAnswer(int line, int end, List<String> members, String answer, String changedAt) {
      this.line = line;
      this.end = end;
      this.members = members;
      this.answer = answer;
      this.changedAt = changedAt;
    }
  }

  /** One parsed conflict block (SOM §11.9.8). */
  private static final class Conflict {
    final Block block;
    /** Null when the header is malformed: the block is then not listed. */
    final String id;
    final String topic;
    final String text;
    /** The {@code (base)} text, or null when the block has none. */
    String base;
    final List<SpecConflictAlternative> alternatives = new ArrayList<>();
    String decision = "";

    Conflict(Block block, String id, String topic, String text) {
      this.block = block;
      this.id = id;
      this.topic = topic;
      this.text = text;
    }
  }

  private static boolean isLetter(char c) {
    return c >= 'a' && c <= 'z';
  }

  /** A question's options and its recommended letter (null for none). */
  private static final class ParsedOptions {
    final List<SpecQuestionOption> options;
    final String recommended;

    ParsedOptions(List<SpecQuestionOption> options, String recommended) {
      this.options = options;
      this.recommended = recommended;
    }
  }

  /**
   * The options of a question and its recommended letter (SOM §11.9.2): one option per line, {@code
   * - (a) …}, the recommended one bold, {@code - **(b)** …}. The recommended letter is the first
   * bold option's; else the first option's whose text says "recommended"; else the letter a {@code
   * *Recommendation:*} line names; else none.
   */
  private static ParsedOptions parseOptions(List<String> lines) {
    List<SpecQuestionOption> options = new ArrayList<>();
    String letter = null;
    String text = null;
    boolean bold = false;
    for (String l : lines) {
      if (l.startsWith("- ")) {
        String r = l.substring(2);
        if (r.length() >= 7
            && r.startsWith("**(")
            && isLetter(r.charAt(3))
            && r.substring(4, 7).equals(")**")) {
          if (letter != null) {
            options.add(new SpecQuestionOption(letter, trim(text), bold));
          }
          letter = r.substring(3, 4);
          text = r.substring(7);
          bold = true;
          continue;
        }
        if (r.length() >= 3 && r.charAt(0) == '(' && isLetter(r.charAt(1)) && r.charAt(2) == ')') {
          if (letter != null) {
            options.add(new SpecQuestionOption(letter, trim(text), bold));
          }
          letter = r.substring(1, 2);
          text = r.substring(3);
          bold = false;
          continue;
        }
      }
      if (letter != null && l.startsWith(" ") && !trim(l).isEmpty()) {
        text = trim(text) + " " + trim(l);
        continue;
      }
      if (letter != null) {
        options.add(new SpecQuestionOption(letter, trim(text), bold));
      }
      letter = null;
    }
    if (letter != null) {
      options.add(new SpecQuestionOption(letter, trim(text), bold));
    }
    for (SpecQuestionOption o : options) {
      if (o.bold) {
        return new ParsedOptions(options, o.letter);
      }
    }
    for (SpecQuestionOption o : options) {
      if (o.text.toLowerCase(Locale.ROOT).contains("recommended")) {
        return new ParsedOptions(options, o.letter);
      }
    }
    final String label = "*Recommendation:*";
    for (String l : lines) {
      int i = l.indexOf(label);
      if (i < 0) {
        continue;
      }
      String x = leadingLetter(l.substring(i + label.length()));
      if (x != null) {
        return new ParsedOptions(options, x);
      }
    }
    return new ParsedOptions(options, null);
  }

  /** The letter of a leading {@code (x)} or {@code **(x)**} in {@code s} (spaces skipped). */
  static String leadingLetter(String s) {
    int a = 0;
    while (a < s.length() && isWs(s.charAt(a))) {
      a++;
    }
    String t = s.substring(a);
    if (t.startsWith("**")) {
      t = t.substring(2);
    }
    if (t.length() >= 3 && t.charAt(0) == '(' && isLetter(t.charAt(1)) && t.charAt(2) == ')') {
      return t.substring(1, 2);
    }
    return null;
  }

  /** One parsed comment block. */
  private static final class Comment {
    final Block block;
    final String id;
    final String author;
    final String text;
    final String context;
    final String headerPrefix;
    final int markerEnd;

    /** The first line up to where the author's parentheses (or the text) start. */
    final String beforeAuthor;

    /** When the comment was last changed (SOM §11.9.10), or null. */
    final String changedAt;

    Comment(
        Block block,
        String id,
        String author,
        String text,
        String context,
        String headerPrefix,
        int markerEnd,
        String beforeAuthor,
        String changedAt) {
      this.block = block;
      this.id = id;
      this.author = author;
      this.text = text;
      this.context = context;
      this.headerPrefix = headerPrefix;
      this.markerEnd = markerEnd;
      this.beforeAuthor = beforeAuthor;
      this.changedAt = changedAt;
    }
  }

  /**
   * One parsed mark; start/end are UTF-16 offsets into the value. {@code end} lies after the
   * attribution token when the mark has one (SOM §11.9.8), {@code bodyEnd} always right after the
   * mark itself, so the token can be rewritten in place.
   */
  private static final class Mark {
    final int start;
    int end;
    final int bodyEnd;

    /** The offset right after the attribution token (or the mark, without one). */
    int attrEnd;

    /** Whether the mark is a release change mark (SOM §11.9.3): a change-item token follows it. */
    boolean release;

    /** A release change mark's change items, as its token names them. */
    List<String> changeItems = Collections.emptyList();

    final int line;
    final SpecMarkKind kind;
    final String text;
    final String newText;
    final String comment;
    List<String> authors = Collections.emptyList();
    List<SpecMarkVote> votes = Collections.emptyList();

    /** A comment mark's quote of a change (SOM §11.9.3), or null. */
    Quote quote;

    /** The index (among the value's marks) of the change this change comment is attached to. */
    Integer changeIndex;

    /** The index of this change's attached comment, or null. */
    Integer commentIndex;

    /** The time in the mark's attribution token (SOM §11.9.10), or null. */
    String changedAt;

    /**
     * Whether whitespace was written inside the delimiters at the leading / trailing edge of
     * {@code text} and of {@code newText} (SOM §11.9.3, edge spaces).
     */
    boolean textLead;

    boolean textTrail;
    boolean newLead;
    boolean newTrail;

    Mark(int start, int end, int line, SpecMarkKind kind, String text, String newText, String comment) {
      this.start = start;
      this.end = end;
      this.bodyEnd = end;
      this.attrEnd = end;
      this.line = line;
      this.kind = kind;
      this.text = text;
      this.newText = newText;
      this.comment = comment;
    }
  }

  /** The quote a change comment opens with (SOM §11.9.3); offsets are into the value. */
  private static final class Quote {
    final SpecMarkKind kind;
    final String oldText;
    final String newText;

    /** {@code accepted}, {@code rejected}, or null while the change is open. */
    final String outcome;

    /** Right after the quote's closing delimiter. */
    final int delimEnd;

    /** Right after the quote's {@code ]}. */
    final int end;

    /** The comment: the text after the quote, trimmed. */
    final String comment;

    Quote(
        SpecMarkKind kind,
        String oldText,
        String newText,
        String outcome,
        int delimEnd,
        int end,
        String comment) {
      this.kind = kind;
      this.oldText = oldText;
      this.newText = newText;
      this.outcome = outcome;
      this.delimEnd = delimEnd;
      this.end = end;
      this.comment = comment;
    }

    Map<String, Object> toJson() {
      Map<String, Object> out = new LinkedHashMap<>();
      out.put("kind", kind.value);
      out.put("oldText", oldText);
      out.put("newText", newText);
      out.put("outcome", outcome);
      return out;
    }
  }

  private static SpecMarkKind quoteKind(String d) {
    switch (d) {
      case "++":
        return SpecMarkKind.INSERTION;
      case "--":
        return SpecMarkKind.DELETION;
      case "~~":
        return SpecMarkKind.SUBSTITUTION;
      default:
        return null;
    }
  }

  private static boolean isBlankChar(char c) {
    return c == ' ' || c == '\t';
  }

  /**
   * Reads the quote at the start of a comment mark's inner text {@code s}, whose first character is
   * at value offset {@code at}: a {@link Quote}, null when {@code s} opens no quote, or the issue
   * ({@code unclosed}, {@code noArrow}) of one that is malformed.
   */
  private static Object readQuote(String s, int at) {
    int a = 0;
    while (a < s.length() && " \t\r\n".indexOf(s.charAt(a)) >= 0) {
      a++;
    }
    if (a + 3 > s.length() || s.charAt(a) != '[') {
      return null;
    }
    String d = s.substring(a + 1, a + 3);
    SpecMarkKind kind = quoteKind(d);
    if (kind == null) {
      return null;
    }
    int j = s.indexOf(d, a + 3);
    while (j >= 0) {
      int t = j + 2;
      while (t < s.length() && isBlankChar(s.charAt(t))) {
        t++;
      }
      String outcome = null;
      int close = -1;
      if (t < s.length() && s.charAt(t) == ']') {
        close = t;
      } else if (t < s.length() && s.charAt(t) == '|') {
        t++;
        while (t < s.length() && isBlankChar(s.charAt(t))) {
          t++;
        }
        for (String w : new String[] {"accepted", "rejected"}) {
          if (!s.startsWith(w, t)) {
            continue;
          }
          int u = t + w.length();
          while (u < s.length() && isBlankChar(s.charAt(u))) {
            u++;
          }
          if (u < s.length() && s.charAt(u) == ']') {
            outcome = w;
            close = u;
          }
          break;
        }
      }
      if (close >= 0) {
        String body = s.substring(a + 3, j);
        String oldText = "";
        String newText = "";
        switch (kind) {
          case INSERTION:
            newText = trim(body);
            break;
          case DELETION:
            oldText = trim(body);
            break;
          default:
            {
              int arrow = body.indexOf("~>");
              if (arrow < 0) {
                return "noArrow";
              }
              oldText = trim(body.substring(0, arrow));
              newText = trim(body.substring(arrow + 2));
            }
        }
        return new Quote(
            kind,
            oldText,
            newText,
            outcome,
            at + j + 2,
            at + close + 1,
            trim(s.substring(close + 1)));
      }
      j = s.indexOf(d, j + 1);
    }
    return "unclosed";
  }

  /**
   * Links each change comment to the change written directly before it whose kind and texts it
   * quotes (SOM §11.9.3).
   */
  private static void attachChangeComments(List<Mark> marks) {
    for (int k = 1; k < marks.size(); k++) {
      Quote q = marks.get(k).quote;
      Mark c = marks.get(k - 1);
      if (q == null || q.outcome != null || !isChangeMark(c.kind)) {
        continue;
      }
      if (c.end != marks.get(k).start || c.kind != q.kind) {
        continue;
      }
      if (!markReplacement(c, false).equals(q.oldText)
          || !markReplacement(c, true).equals(q.newText)) {
        continue;
      }
      marks.get(k).changeIndex = k - 1;
      c.commentIndex = k;
    }
  }

  /** The parsed header of a question. */
  private static final class Header {
    final String id;
    final String topic;
    final boolean starred;
    final String rest;
    /** The time in the header (SOM §11.9.10), or null. */
    final String changedAt;

    Header(String id, String topic, boolean starred, String rest, String changedAt) {
      this.id = id;
      this.topic = topic;
      this.starred = starred;
      this.rest = rest;
      this.changedAt = changedAt;
    }
  }

  /** Everything one value holds. */
  private static final class Parsed {
    final List<String> lines;
    final boolean[] code;
    final List<Block> blocks = new ArrayList<>();
    final List<Comment> comments = new ArrayList<>();
    final List<Mark> marks = new ArrayList<>();
    final List<String> malformed = new ArrayList<>();

    /** Malformed inline marks as (value line, issue code): unclosed, nested, noArrow. */
    final List<Object[]> markIssues = new ArrayList<>();

    /** Change-item token findings as (validation code, message), SOM §11.9.5. */
    final List<Object[]> tokenIssues = new ArrayList<>();

    Parsed(List<String> lines, boolean[] code) {
      this.lines = lines;
      this.code = code;
    }
  }

  /** Dart's {@code String.trim} whitespace set, so "trimmed" means the same here. */
  private static boolean isWs(char c) {
    switch (c) {
      case '\t':
      case '\n':
      case '\u000b':
      case '\u000c':
      case '\r':
      case ' ':
      case '\u0085':
      case ' ':
      case ' ':
      case ' ':
      case ' ':
      case ' ':
      case ' ':
      case '　':
      case '﻿':
        return true;
      default:
        return c >= ' ' && c <= ' ';
    }
  }

  static String trim(String s) {
    int a = 0;
    int b = s.length();
    while (a < b && isWs(s.charAt(a))) {
      a++;
    }
    while (b > a && isWs(s.charAt(b - 1))) {
      b--;
    }
    return s.substring(a, b);
  }

  static String trimRight(String s) {
    int b = s.length();
    while (b > 0 && isWs(s.charAt(b - 1))) {
      b--;
    }
    return s.substring(0, b);
  }

  private static List<String> splitLines(String value) {
    return new ArrayList<>(Arrays.asList(value.split("\n", -1)));
  }

  private static String lstrip(String s) {
    int i = 0;
    while (i < s.length() && (s.charAt(i) == ' ' || s.charAt(i) == '\t')) {
      i++;
    }
    return s.substring(i);
  }

  private static boolean isBlank(String s) {
    return trim(s).isEmpty();
  }

  /** The fenced-code flag of every line. */
  private static boolean[] codeLines(List<String> lines) {
    boolean[] code = new boolean[lines.size()];
    char fenceChar = 0;
    int fenceLen = 0;
    for (int i = 0; i < lines.size(); i++) {
      String t = lstrip(lines.get(i));
      if (fenceChar == 0) {
        char c = t.isEmpty() ? 0 : t.charAt(0);
        if (c == '`' || c == '~') {
          int n = 0;
          while (n < t.length() && t.charAt(n) == c) {
            n++;
          }
          if (n >= 3) {
            fenceChar = c;
            fenceLen = n;
            code[i] = true;
          }
        }
      } else {
        code[i] = true;
        int n = 0;
        while (n < t.length() && t.charAt(n) == fenceChar) {
          n++;
        }
        if (n >= fenceLen && trim(t.substring(n)).isEmpty()) {
          fenceChar = 0;
        }
      }
    }
    return code;
  }

  private static boolean isQuoteLine(String line) {
    return lstrip(line).startsWith(">");
  }

  /** The line inside the quote: after {@code >} and one following space. */
  private static String inner(String line) {
    String t = lstrip(line);
    String s = t.isEmpty() ? "" : t.substring(1);
    if (s.startsWith(" ")) {
      s = s.substring(1);
    }
    return s;
  }

  private static Parsed parse(String value) {
    List<String> lines = splitLines(value);
    boolean[] code = codeLines(lines);
    Parsed p = new Parsed(lines, code);

    int i = 0;
    while (i < lines.size()) {
      if (code[i] || !isQuoteLine(lines.get(i))) {
        i++;
        continue;
      }
      int s = i;
      while (i + 1 < lines.size() && !code[i + 1] && isQuoteLine(lines.get(i + 1))) {
        i++;
      }
      int e = i;
      String first = inner(lines.get(s));
      if (first.startsWith(ARROW)) {
        Block b = new Block(s, e, SpecReviewAnnotationKind.COMMENT);
        p.blocks.add(b);
        b.comment = parseComment(p, b);
        p.comments.add(b.comment);
      } else if (first.startsWith(QUESTION_OPEN)) {
        Block b = new Block(s, e, SpecReviewAnnotationKind.QUESTION);
        p.blocks.add(b);
        parseQuestions(p, b);
      } else if (first.startsWith(SCALES)) {
        Block b = new Block(s, e, SpecReviewAnnotationKind.CONFLICT);
        p.blocks.add(b);
        b.conflict = parseConflict(p, b);
      }
      i = e + 1;
    }

    parseMarks(p);
    return p;
  }

  private static String context(Parsed p, int blockStart) {
    int k = blockStart - 1;
    while (k >= 0 && (isBlank(p.lines.get(k)) || isQuoteLine(p.lines.get(k)))) {
      k--;
    }
    if (k < 0) {
      return "";
    }
    int end = k;
    while (k - 1 >= 0 && !isBlank(p.lines.get(k - 1)) && !isQuoteLine(p.lines.get(k - 1))) {
      k--;
    }
    return String.join("\n", p.lines.subList(k, end + 1));
  }

  private static Comment parseComment(Parsed p, Block b) {
    String raw0 = p.lines.get(b.start);
    String rest = inner(raw0).substring(ARROW.length());
    if (rest.startsWith(VS16)) {
      rest = rest.substring(VS16.length());
    }
    int markerEnd = raw0.length() - rest.length();
    rest = lstrip(rest);
    String id = null;
    if (rest.startsWith("**C-")) {
      int close = rest.indexOf("**", 4);
      if (close >= 0) {
        String n = rest.substring(4, close);
        if (COMMENT_NUMBER.matcher(n).matches()) {
          id = "C-" + n;
        } else {
          p.malformed.add(
              "line " + b.start + ": comment id \"C-" + n + "\" is not C-<number> (SOM §11.9.1)");
        }
        rest = lstrip(rest.substring(close + 2));
      }
    }
    String author = null;
    String changedAt = null;
    String beforeAuthor = raw0.substring(0, raw0.length() - rest.length());
    if (rest.startsWith("(")) {
      int close = rest.indexOf(')');
      if (close > 0) {
        TimeSplit split = splitTime(commaParts(rest.substring(1, close)));
        changedAt = split.time;
        String a = trim(String.join(",", split.parts));
        author = split.time == null ? rest.substring(1, close) : (a.isEmpty() ? null : a);
        rest = rest.substring(close + 1);
        if (rest.startsWith(":")) {
          rest = rest.substring(1);
        }
        rest = lstrip(rest);
      }
    } else if (rest.startsWith(":")) {
      rest = lstrip(rest.substring(1));
    }
    String headerPrefix = raw0.substring(0, raw0.length() - rest.length());
    List<String> textLines = new ArrayList<>();
    textLines.add(rest);
    for (int k = b.start + 1; k <= b.end; k++) {
      String in = inner(p.lines.get(k));
      String t = lstrip(in);
      if (t.startsWith(QUESTION_OPEN) || t.startsWith(ANSWER_LABEL) || isIndividualAnswer(t)) {
        p.malformed.add(
            "line "
                + k
                + ": a comment block holds a question or an answer; the question goes into its"
                + " own block after the comment (SOM §11.9.1)");
      }
      textLines.add(in);
    }
    return new Comment(
        b,
        id,
        author,
        trim(String.join("\n", textLines)),
        context(p, b.start),
        headerPrefix,
        markerEnd,
        beforeAuthor,
        changedAt);
  }

  /** Parses a question header's remainder after {@code **❓ }; null when malformed. */
  private static Header parseHeader(String in) {
    String h = in.substring(QUESTION_OPEN.length() + 1);
    int sep = h.indexOf(EM_DASH_SEP);
    if (sep <= 0) {
      return null;
    }
    Matcher idMatch = HEADER_ID.matcher(h.substring(0, sep));
    if (!idMatch.matches()) {
      return null;
    }
    String id = idMatch.group(1);
    String changedAt = idMatch.group(2);
    if (changedAt != null && !isReviewTime(changedAt)) {
      return null;
    }
    String t = h.substring(sep + EM_DASH_SEP.length());
    boolean starred = false;
    if (t.startsWith(STAR + " ")) {
      starred = true;
      t = t.substring(STAR.length() + 1);
    }
    int close = t.indexOf(":**");
    if (close < 0) {
      return null;
    }
    String topic = t.substring(0, close);
    String rest = t.substring(close + 3);
    if (rest.startsWith(" ")) {
      rest = rest.substring(1);
    }
    return new Header(id, topic, starred, rest, changedAt);
  }

  /**
   * The time of a team answer line {@code **Answer (<time>):**} (SOM §11.9.10), or null when
   * {@code line} is no such line.
   */
  private static String teamAnswerTime(String line) {
    Matcher m = INDIVIDUAL_ANSWER.matcher(line);
    if (!m.find()) {
      return null;
    }
    String t = trim(m.group(1));
    return isReviewTime(t) ? t : null;
  }

  /**
   * The length of a team answer's label on {@code line} ({@code **Answer:**} or {@code **Answer
   * (<time>):**}), or null when {@code line} does not start with one.
   */
  private static Integer teamAnswerLabelLength(String line) {
    if (line.startsWith(ANSWER_LABEL)) {
      return ANSWER_LABEL.length();
    }
    if (teamAnswerTime(line) == null) {
      return null;
    }
    Matcher m = INDIVIDUAL_ANSWER.matcher(line);
    m.find();
    return m.group(0).length();
  }

  private static void parseQuestions(Parsed p, Block b) {
    List<String> in = new ArrayList<>();
    for (int k = b.start; k <= b.end; k++) {
      in.add(inner(p.lines.get(k)));
    }
    b.combined = in.get(0).startsWith(COMBINED_OPENER);
    List<Integer> keys = new ArrayList<>();
    Map<Integer, Header> headers = new LinkedHashMap<>();
    for (int k = 0; k < in.size(); k++) {
      if (!in.get(k).startsWith(QUESTION_OPEN + " ")) {
        continue;
      }
      if (in.get(k).startsWith(COMBINED_OPENER)) {
        continue;
      }
      Header h = parseHeader(in.get(k));
      if (h == null) {
        p.malformed.add(
            "line "
                + (b.start + k)
                + ": question header is not \"**❓ <ID> — <topic>:**\" or"
                + " \"**❓ <ID> (<time>) — <topic>:**\" (SOM §11.9.2)");
        continue;
      }
      keys.add(k);
      headers.put(k, h);
    }
    List<Question> list = new ArrayList<>();
    for (int q = 0; q < keys.size(); q++) {
      int k = keys.get(q);
      Header h = headers.get(k);
      int regionEnd = q + 1 < keys.size() ? keys.get(q + 1) - 1 : in.size() - 1;
      // Every `**Answer` line of the region: the individual ones and the team's.
      List<Integer> answerLines = new ArrayList<>();
      for (int m = k + 1; m <= regionEnd; m++) {
        if (in.get(m).startsWith(ANSWER_LABEL) || isIndividualAnswer(in.get(m))) {
          answerLines.add(m);
        }
      }
      // The question's text ends before its first answer line of either kind.
      int textEnd = answerLines.isEmpty() ? regionEnd : answerLines.get(0) - 1;
      ParsedOptions po =
          parseOptions(
              textEnd >= k + 1 ? in.subList(k + 1, textEnd + 1) : Collections.emptyList());
      List<String> textParts = new ArrayList<>();
      textParts.add(h.rest);
      if (textEnd >= k + 1) {
        textParts.addAll(in.subList(k + 1, textEnd + 1));
      }
      String text = trim(String.join("\n", textParts));
      Integer answer = null;
      List<IndividualAnswer> individual = new ArrayList<>();
      Set<String> answered = new HashSet<>();
      for (int m : answerLines) {
        if (teamAnswerLabelLength(in.get(m)) != null) {
          if (answer == null) {
            answer = m;
          }
          continue;
        }
        Matcher match = INDIVIDUAL_ANSWER.matcher(in.get(m));
        match.find();
        TimeSplit memberParts = splitTime(commaParts(match.group(1)));
        List<String> members = new ArrayList<>();
        for (String x : memberParts.parts) {
          members.add(trim(x));
        }
        for (String member : members) {
          if (answered.contains(member)) {
            p.malformed.add(
                "line "
                    + (b.start + m)
                    + ": "
                    + member
                    + " already answered "
                    + h.id
                    + "; a member answers a question at most once (SOM §11.9.8)");
          }
          answered.add(member);
        }
        int end = answerEnd(answerLines, m, regionEnd);
        while (end > m && trim(in.get(end)).isEmpty()) {
          end--;
        }
        individual.add(
            new IndividualAnswer(
                b.start + m,
                b.start + end,
                members,
                answerText(in, answerLines, m, match.group(0).length(), regionEnd),
                memberParts.time));
      }
      list.add(
          new Question(
              b.start + k,
              b.start + regionEnd,
              answer == null ? null : b.start + answer,
              h.id,
              h.topic,
              h.starred,
              text,
              answer == null
                  ? ""
                  : answerText(
                      in, answerLines, answer, teamAnswerLabelLength(in.get(answer)), regionEnd),
              po.options,
              po.recommended,
              individual,
              h.changedAt,
              answer == null ? null : teamAnswerTime(in.get(answer))));
    }
    b.questions = list;
  }

  /**
   * The last line of the answer at {@code m}: an answer runs to the next {@code **Answer} line or
   * the end of the region.
   */
  private static int answerEnd(List<Integer> answerLines, int m, int regionEnd) {
    for (int x : answerLines) {
      if (x > m) {
        return x - 1;
      }
    }
    return regionEnd;
  }

  /** The text of the answer at line {@code m}, after its label of {@code label} chars, trimmed. */
  private static String answerText(
      List<String> in, List<Integer> answerLines, int m, int label, int regionEnd) {
    List<String> parts = new ArrayList<>();
    parts.add(in.get(m).substring(label));
    int end = answerEnd(answerLines, m, regionEnd);
    if (end >= m + 1) {
      parts.addAll(in.subList(m + 1, end + 1));
    }
    return trim(String.join("\n", parts));
  }

  /** {@code - (base) …}: the base line of a conflict block. */
  private static final Pattern CONFLICT_BASE = Pattern.compile("- \\(base\\)(?: (.*))?");

  /** {@code - (a) **alice, bob:** …}: a lettered alternative. */
  private static final Pattern CONFLICT_ALTERNATIVE =
      Pattern.compile("- \\(([a-z])\\)(?: \\*\\*([^*]*):\\*\\*)?(?: (.*))?");

  /** The header after the marker: {@code **X-<n> — <topic>:** <text>}. */
  private static final Pattern CONFLICT_HEADER =
      Pattern.compile("\\*\\*(X-[1-9][0-9]*) — (.+?):\\*\\*(?: (.*))?");

  /** The entry of a conflict block being read: the base (letter null) or an alternative. */
  private static final class OpenEntry {
    final String letter;
    final List<String> members;
    final List<String> lines = new ArrayList<>();

    OpenEntry(String letter, List<String> members, String first) {
      this.letter = letter;
      this.members = members;
      lines.add(first);
    }
  }

  private static void closeEntry(Conflict c, OpenEntry open) {
    if (open == null) {
      return;
    }
    String text = trim(String.join("\n", open.lines));
    if (open.letter == null) {
      c.base = text;
    } else {
      c.alternatives.add(new SpecConflictAlternative(open.letter, open.members, text));
    }
  }

  /**
   * A conflict block (SOM §11.9.8): the header, the {@code (base)} line and the lettered
   * alternatives — each continuing on lines indented under it, its line breaks kept — then {@code
   * **Decision:**}. A malformed header leaves the block unlisted; a missing base line or
   * alternative is a finding.
   */
  private static Conflict parseConflict(Parsed p, Block b) {
    List<String> in = new ArrayList<>();
    for (int k = b.start; k <= b.end; k++) {
      in.add(inner(p.lines.get(k)));
    }
    String rest = in.get(0).substring(SCALES.length());
    if (rest.startsWith(VS16)) {
      rest = rest.substring(VS16.length());
    }
    Matcher header = CONFLICT_HEADER.matcher(trimLeft(rest));
    boolean ok = header.matches();
    Conflict c =
        new Conflict(
            b,
            ok ? header.group(1) : null,
            ok ? header.group(2) : "",
            ok && header.group(3) != null ? trim(header.group(3)) : "");
    if (!ok) {
      p.malformed.add(
          "line "
              + b.start
              + ": conflict header is not \"⚖️ **X-<n> — <topic>:**\" (SOM §11.9.8)");
    }
    int decisionLine = in.size();
    for (int k = 1; k < in.size(); k++) {
      if (in.get(k).startsWith(DECISION_LABEL)) {
        decisionLine = k;
        break;
      }
    }
    OpenEntry open = null;
    for (int k = 1; k < decisionLine; k++) {
      String l = in.get(k);
      Matcher base = CONFLICT_BASE.matcher(l);
      Matcher alt = CONFLICT_ALTERNATIVE.matcher(l);
      if (base.matches()) {
        closeEntry(c, open);
        open = new OpenEntry(null, new ArrayList<>(), base.group(1) == null ? "" : base.group(1));
      } else if (alt.matches()) {
        closeEntry(c, open);
        List<String> members = new ArrayList<>();
        if (alt.group(2) != null) {
          for (String x : alt.group(2).split(",", -1)) {
            String t = trim(x);
            if (!t.isEmpty()) {
              members.add(t);
            }
          }
        }
        open = new OpenEntry(alt.group(1), members, alt.group(3) == null ? "" : alt.group(3));
      } else if (open != null && l.startsWith(" ")) {
        open.lines.add(l.startsWith("  ") ? l.substring(2) : lstrip(l));
      } else {
        closeEntry(c, open);
        open = null;
      }
    }
    closeEntry(c, open);
    if (decisionLine < in.size()) {
      List<String> parts = new ArrayList<>();
      parts.add(in.get(decisionLine).substring(DECISION_LABEL.length()));
      parts.addAll(in.subList(decisionLine + 1, in.size()));
      c.decision = trim(String.join("\n", parts));
    }
    if (ok && c.base == null) {
      p.malformed.add(
          "line " + b.start + ": conflict " + c.id + " has no \"(base)\" line (SOM §11.9.8)");
    }
    if (ok && c.alternatives.isEmpty()) {
      p.malformed.add(
          "line " + b.start + ": conflict " + c.id + " has no lettered alternative (SOM §11.9.8)");
    }
    return c;
  }

  private static boolean hasOpener(String s) {
    for (String o : OPENERS) {
      if (s.contains(o)) {
        return true;
      }
    }
    return false;
  }

  /** The offset of the {@code \n} before the first blank line after {@code from}, or the length. */
  private static int paragraphEnd(String text, int from) {
    int i = text.indexOf('\n', from);
    while (i >= 0) {
      int next = text.indexOf('\n', i + 1);
      String line = text.substring(i + 1, next < 0 ? text.length() : next);
      if (trim(line).isEmpty()) {
        return i;
      }
      i = next;
    }
    return text.length();
  }

  private static void parseMarks(Parsed p) {
    int[] lineStart = new int[p.lines.size()];
    int off = 0;
    for (int k = 0; k < p.lines.size(); k++) {
      lineStart[k] = off;
      off += p.lines.get(k).length() + 1;
    }
    String value = String.join("\n", p.lines);
    IntUnaryOperator lineOf =
        offset -> {
          int lo = 0;
          for (int k = 0; k < lineStart.length; k++) {
            if (lineStart[k] <= offset) {
              lo = k;
            }
          }
          return lo;
        };

    int k = 0;
    int n = p.lines.size();
    while (k < n) {
      if (p.code[k]) {
        k++;
        continue;
      }
      int segStartLine = k;
      while (k < n && !p.code[k]) {
        k++;
      }
      int segStart = lineStart[segStartLine];
      int segEnd = lineStart[k - 1] + p.lines.get(k - 1).length();
      scanSegment(p, value.substring(segStart, segEnd), segStart, lineOf);
    }
    attachChangeComments(p.marks);
  }

  private static void scanSegment(Parsed p, String seg, int base, IntUnaryOperator lineOf) {
    int i = 0;
    int len = seg.length();
    while (i < len) {
      char c = seg.charAt(i);
      if (c == '`') {
        int n = 0;
        while (i + n < len && seg.charAt(i + n) == '`') {
          n++;
        }
        int j = i + n;
        int closeAt = -1;
        while (j < len) {
          if (seg.charAt(j) == '`') {
            int m = 0;
            while (j + m < len && seg.charAt(j + m) == '`') {
              m++;
            }
            if (m == n) {
              closeAt = j;
              break;
            }
            j += m;
          } else {
            j++;
          }
        }
        i = closeAt < 0 ? i + n : closeAt + n;
        continue;
      }
      if (c == '{' && seg.startsWith("{@", i)) {
        // A token that no mark precedes directly (a mark's own token is read with the mark,
        // below).
        int line = lineOf.applyAsInt(base + i);
        p.malformed.add(
            "line "
                + line
                + ": an attribution token \"{@\" does not follow a mark directly (SOM §11.9.8)");
        int close = seg.indexOf('}', i + 2);
        i = close < 0 ? i + 2 : close + 1;
        continue;
      }
      if (c == '{' && seg.startsWith("{#", i)) {
        // A change-item token no change mark precedes directly (a mark's own token is read with
        // the mark, below). `{#…}` is also the reading notation's id attribute: only a token
        // naming a change item is read as one.
        int lineEnd = seg.indexOf('\n', i);
        int close = seg.indexOf('}', i + 2);
        if (close >= 0 && (lineEnd < 0 || close < lineEnd)) {
          String inside = seg.substring(i + 2, close);
          if (inside.contains("CHI-ITEM")) {
            p.tokenIssues.add(
                new Object[] {
                  SpecValidationCode.CHANGE_TOKEN_WITHOUT_MARK,
                  "line "
                      + lineOf.applyAsInt(base + i)
                      + ": the change-item token \"{#"
                      + inside
                      + "}\" does not follow an insert, delete or substitute mark directly (SOM"
                      + " §11.9.3)"
                });
            i = close + 1;
            continue;
          }
        }
        i += 2;
        continue;
      }
      if (c != '{' || i + 3 > len) {
        i++;
        continue;
      }
      String opener = seg.substring(i, i + 3);
      if (!OPENERS.contains(opener)) {
        i++;
        continue;
      }
      String closer = CLOSERS.get(opener);
      int close = seg.indexOf(closer, i + 3);
      int pend = paragraphEnd(seg, i);
      int line = lineOf.applyAsInt(base + i);
      if (close < 0 || close > pend) {
        p.malformed.add(
            "line "
                + line
                + ": inline mark \""
                + opener
                + "\" is not closed in its paragraph (SOM §11.9.3)");
        p.markIssues.add(new Object[] {line, "unclosed"});
        i += 3;
        continue;
      }
      String in = seg.substring(i + 3, close);
      if (hasOpener(in)) {
        p.malformed.add("line " + line + ": inline marks do not nest (SOM §11.9.3)");
        p.markIssues.add(new Object[] {line, "nested"});
        i = close + 3;
        continue;
      }
      int end = close + 3;
      int before = p.marks.size();
      switch (opener) {
        case "{>>":
          {
            Mark cm = new Mark(base + i, base + end, line, SpecMarkKind.COMMENT, "", null, trim(in));
            Object q = readQuote(in, base + i + 3);
            if (q instanceof Quote) {
              cm.quote = (Quote) q;
            } else if ("unclosed".equals(q)) {
              p.malformed.add(
                  "line "
                      + line
                      + ": the quote of a change comment is not closed; it is read as a plain"
                      + " comment (SOM §11.9.3)");
            } else if ("noArrow".equals(q)) {
              p.malformed.add(
                  "line "
                      + line
                      + ": the quote of a change comment has no \"~>\"; it is read as a plain"
                      + " comment (SOM §11.9.3)");
            }
            p.marks.add(cm);
            break;
          }
        case "{==":
          {
            String comment = null;
            if (seg.startsWith("{>>", end)) {
              int c2 = seg.indexOf("<<}", end + 3);
              if (c2 >= 0 && c2 <= paragraphEnd(seg, end)) {
                String ci = seg.substring(end + 3, c2);
                if (!hasOpener(ci)) {
                  comment = trim(ci);
                  end = c2 + 3;
                }
              }
            }
            p.marks.add(
                new Mark(base + i, base + end, line, SpecMarkKind.HIGHLIGHT, trim(in), null, comment));
            break;
          }
        case "{++":
          {
            Mark mk =
                new Mark(base + i, base + end, line, SpecMarkKind.INSERTION, trim(in), null, null);
            mk.textLead = wsEdge(in, true);
            mk.textTrail = wsEdge(in, false);
            p.marks.add(mk);
            break;
          }
        case "{--":
          {
            Mark mk =
                new Mark(base + i, base + end, line, SpecMarkKind.DELETION, trim(in), null, null);
            mk.textLead = wsEdge(in, true);
            mk.textTrail = wsEdge(in, false);
            p.marks.add(mk);
            break;
          }
        default:
          {
            int arrow = in.indexOf("~>");
            if (arrow < 0) {
              p.malformed.add("line " + line + ": a substitution has no \"~>\" (SOM §11.9.3)");
              p.markIssues.add(new Object[] {line, "noArrow"});
              i = end;
              continue;
            }
            String oldRaw = in.substring(0, arrow);
            String newRaw = in.substring(arrow + 2);
            Mark mk =
                new Mark(
                    base + i,
                    base + end,
                    line,
                    SpecMarkKind.SUBSTITUTION,
                    trim(oldRaw),
                    trim(newRaw),
                    null);
            mk.textLead = wsEdge(oldRaw, true);
            mk.textTrail = wsEdge(oldRaw, false);
            mk.newLead = wsEdge(newRaw, true);
            mk.newTrail = wsEdge(newRaw, false);
            p.marks.add(mk);
            break;
          }
      }
      if (p.marks.size() > before) {
        Mark m = p.marks.get(p.marks.size() - 1);
        if (seg.startsWith("{@", end)) {
          end = attachToken(p, seg, end, base, m);
        }
        m.attrEnd = base + end;
        if (isChangeMark(m.kind) && seg.startsWith("{#", end)) {
          end = attachChangeToken(p, seg, end, base, m);
        }
      }
      i = end;
    }
  }

  /**
   * Reads the attribution token {@code {@…}} at {@code at} (SOM §11.9.8) into {@code m}, which it
   * directly follows, and returns the segment offset after it. The token is part of the mark — its
   * markup, its decision — so {@code m.end} moves past it. A token that breaks the grammar is still
   * part of the mark (it goes with the mark on a decision) and is a finding; its members are then
   * not listed.
   */
  private static int attachToken(Parsed p, String seg, int at, int base, Mark m) {
    int lineEnd = seg.indexOf('\n', at);
    int close = seg.indexOf('}', at + 2);
    if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
      p.malformed.add("line " + m.line + ": attribution token \"{@\" is not closed (SOM §11.9.8)");
      return at;
    }
    TokenRead read = readToken(seg.substring(at + 2, close), m.kind);
    m.changedAt = read.time;
    if (read.error != null) {
      p.malformed.add("line " + m.line + ": attribution token " + read.error + " (SOM §11.9.8)");
    } else {
      m.authors = read.authors;
      m.votes = read.votes;
    }
    m.end = base + close + 1;
    return close + 1;
  }

  /**
   * Reads the change-item token {@code {#…}} at {@code at} (SOM §11.9.3) into {@code m}, which it
   * directly follows (after its attribution token), and returns the segment offset after it. The
   * token makes {@code m} a release change mark and is part of it; a token that breaks the grammar
   * (SOM §11.9.5) still makes the mark one and is a finding.
   */
  private static int attachChangeToken(Parsed p, String seg, int at, int base, Mark m) {
    int lineEnd = seg.indexOf('\n', at);
    int close = seg.indexOf('}', at + 2);
    if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
      p.tokenIssues.add(
          new Object[] {
            SpecValidationCode.CHANGE_TOKEN_MALFORMED,
            "line " + m.line + ": the change-item token \"{#\" is not closed on its line (SOM"
                + " §11.9.3)"
          });
      return at;
    }
    String inside = seg.substring(at + 2, close);
    m.release = true;
    String problem = changeTokenProblem(inside);
    if (problem != null) {
      p.tokenIssues.add(
          new Object[] {
            SpecValidationCode.CHANGE_TOKEN_MALFORMED,
            "line "
                + m.line
                + ": the change-item token \"{#"
                + inside
                + "}\" is not a comma-separated list of items: "
                + problem
                + " (SOM §11.9.5)"
          });
    } else {
      m.changeItems = Arrays.asList(inside.split(",", -1));
      for (String item : m.changeItems) {
        if (!SpecChangeItems.CHANGE_ITEM_PATTERN.matcher(item).find()) {
          p.tokenIssues.add(
              new Object[] {
                SpecValidationCode.CHANGE_ITEM_INVALID,
                "line "
                    + m.line
                    + ": item \""
                    + item
                    + "\" of the change-item token is neither CHI-ITEM-<n> nor"
                    + " <version>:CHI-ITEM-<n> (SOM §11.9.5)"
              });
        }
      }
    }
    m.end = base + close + 1;
    return close + 1;
  }

  /**
   * Why the inside of a change-item token (between {@code {#} and <code>}</code>) does not read as
   * a comma-separated list of items (SOM §11.9.5, {@code changeTokenMalformed}), or null when it
   * does: it is empty, holds a space, or has an empty item.
   */
  public static String changeTokenProblem(String inside) {
    if (inside.isEmpty()) {
      return "it is empty";
    }
    for (int i = 0; i < inside.length(); i++) {
      if (isJsSpace(inside.charAt(i))) {
        return "it holds a space";
      }
    }
    String[] items = inside.split(",", -1);
    for (int i = 0; i < items.length; i++) {
      if (items[i].isEmpty()) {
        return "item " + (i + 1) + " is empty";
      }
    }
    return null;
  }

  /** Whether {@code c} is whitespace as JavaScript's {@code \\s} reads it. */
  private static boolean isJsSpace(char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u000B' || c == '\f'
        || c == '\u00A0' || c == '\u1680' || (c >= '\u2000' && c <= '\u200A') || c == '\u2028'
        || c == '\u2029' || c == '\u202F' || c == '\u205F' || c == '\u3000' || c == '\uFEFF';
  }

  /**
   * The change-item token {@code {#…}} for {@code items} (SOM §11.9.3), written after a mark's
   * attribution token.
   */
  public static String formatChangeToken(List<String> items) {
    return "{#" + String.join(",", items) + "}";
  }

  /** Whether a mark kind is a change, which alone takes votes (SOM §11.9.8). */
  static boolean isChangeMark(SpecMarkKind kind) {
    return kind == SpecMarkKind.INSERTION
        || kind == SpecMarkKind.DELETION
        || kind == SpecMarkKind.SUBSTITUTION;
  }

  /** The members a token names, or the reason it breaks the grammar. */
  private static final class TokenRead {
    final List<String> authors;
    final List<SpecMarkVote> votes;
    final String error;

    /** The token's change time (SOM §11.9.10), or null. */
    String time;

    TokenRead(List<String> authors, List<SpecMarkVote> votes, String error) {
      this.authors = authors;
      this.votes = votes;
      this.error = error;
    }

    static TokenRead refused(String error) {
      return new TokenRead(null, null, error);
    }
  }

  /** A run of whitespace as JavaScript's {@code \s} reads it, for the token grammar. */
  private static final Pattern WS_RUN =
      Pattern.compile("[\\s\\u00a0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000\\ufeff]+");

  private static final Pattern COMMA_WS =
      Pattern.compile(",[\\s\\u00a0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000\\ufeff]+");

  /**
   * The members of a token's inside, {@code <authors>[ <votes>][ <time>]}, or the reason it breaks
   * the grammar of SOM §11.9.8; its change time (SOM §11.9.10) in {@code time} either way.
   */
  private static TokenRead readToken(String inside, SpecMarkKind kind) {
    List<String> words = new ArrayList<>();
    for (String w : WS_RUN.split(trim(COMMA_WS.matcher(inside).replaceAll(",")), -1)) {
      if (!w.isEmpty()) {
        words.add(w);
      }
    }
    if (words.isEmpty()) {
      return TokenRead.refused("is empty");
    }
    String time = null;
    if (isReviewTime(words.get(words.size() - 1))) {
      time = words.remove(words.size() - 1);
    }
    TokenRead read = readMembers(words, kind);
    read.time = time;
    return read;
  }

  /**
   * The authors and votes of a token's words (its time taken off), or the reason they break the
   * grammar of SOM §11.9.8.
   */
  private static TokenRead readMembers(List<String> words, SpecMarkKind kind) {
    if (words.isEmpty()) {
      return new TokenRead(new ArrayList<>(), new ArrayList<>(), null);
    }
    List<String> authors = new ArrayList<>();
    List<SpecMarkVote> votes = new ArrayList<>();
    int k = 0;
    if (!words.get(0).startsWith("+") && !words.get(0).startsWith("-")) {
      authors.addAll(Arrays.asList(words.get(0).split(",", -1)));
      k = 1;
    }
    for (; k < words.size(); k++) {
      String w = words.get(k);
      if (!w.startsWith("+") && !w.startsWith("-")) {
        return TokenRead.refused("has \"" + w + "\" where a vote belongs");
      }
      votes.add(
          new SpecMarkVote(
              w.substring(1), w.startsWith("+") ? SpecMarkDecision.ACCEPT : SpecMarkDecision.REJECT));
    }
    Set<String> seen = new HashSet<>();
    List<String> ids = new ArrayList<>(authors);
    for (SpecMarkVote v : votes) {
      ids.add(v.member);
    }
    for (String id : ids) {
      if (!MEMBER_ID.matcher(id).matches()) {
        return TokenRead.refused("names \"" + id + "\", which is not a member id");
      }
      if (!seen.add(id)) {
        return TokenRead.refused("names " + id + " twice, or as author and voter");
      }
    }
    if (!votes.isEmpty() && !isChangeMark(kind)) {
      return TokenRead.refused(
          "carries votes on a " + kind.value + " mark, which takes authors only");
    }
    return new TokenRead(authors, votes, null);
  }

  /** One sortable entry of {@link #annotationsOf}. */
  private static final class Ordered {
    final int line;
    final int rank;
    final int seq;
    final SpecReviewAnnotation annotation;

    Ordered(int line, int rank, int seq, SpecReviewAnnotation annotation) {
      this.line = line;
      this.rank = rank;
      this.seq = seq;
      this.annotation = annotation;
    }
  }

  /** The annotations of one value, in order: by line, blocks before marks, then scan order. */
  private static List<SpecReviewAnnotation> annotationsOf(
      Parsed p, String path, String field, String qualifier) {
    List<Ordered> out = new ArrayList<>();
    int seq = 0;
    for (Block b : p.blocks) {
      if (b.kind == SpecReviewAnnotationKind.COMMENT) {
        Comment c = null;
        for (Comment x : p.comments) {
          if (x.block == b) {
            c = x;
            break;
          }
        }
        out.add(
            new Ordered(
                b.start,
                0,
                seq++,
                new SpecReviewAnnotation(
                    SpecReviewAnnotationKind.COMMENT,
                    path,
                    field,
                    b.start,
                    c.id,
                    qualifier != null && c.id != null ? qualifier + " " + c.id : null,
                    c.author,
                    c.text,
                    c.context,
                    null,
                    false,
                    false,
                    "",
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    c.changedAt)));
      } else if (b.kind == SpecReviewAnnotationKind.CONFLICT) {
        Conflict c = b.conflict;
        if (c.id == null) {
          continue;
        }
        out.add(
            new Ordered(
                b.start,
                0,
                seq++,
                new SpecReviewAnnotation(
                    SpecReviewAnnotationKind.CONFLICT,
                    path,
                    field,
                    b.start,
                    c.id,
                    qualifier != null ? qualifier + " " + c.id : null,
                    null,
                    c.text,
                    "",
                    c.topic,
                    false,
                    false,
                    c.decision,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    null,
                    c.base == null ? "" : c.base,
                    c.alternatives)));
      } else {
        for (Question q : b.questions) {
          List<SpecIndividualAnswer> answers = new ArrayList<>();
          for (IndividualAnswer a : q.answers) {
            answers.add(new SpecIndividualAnswer(a.members, a.answer, a.changedAt));
          }
          out.add(
              new Ordered(
                  q.header,
                  0,
                  seq++,
                  new SpecReviewAnnotation(
                      SpecReviewAnnotationKind.QUESTION,
                      path,
                      field,
                      q.header,
                      q.id,
                      null,
                      null,
                      q.text,
                      "",
                      q.topic,
                      q.starred,
                      b.combined,
                      q.answer,
                      q.options,
                      q.recommended,
                      null,
                      null,
                      null,
                      null,
                      null,
                      answers,
                      null,
                      null,
                      q.changedAt,
                      q.answerChangedAt)));
        }
      }
    }
    for (Mark m : p.marks) {
      out.add(
          new Ordered(
              m.line,
              1,
              seq++,
              new SpecReviewAnnotation(
                  SpecReviewAnnotationKind.MARK,
                  path,
                  field,
                  m.line,
                  null,
                  null,
                  null,
                  m.text,
                  "",
                  null,
                  false,
                  false,
                  "",
                  null,
                  null,
                  m.kind,
                  m.newText,
                  m.comment,
                  m.authors,
                  m.votes,
                  null,
                  null,
                  null,
                  m.changedAt,
                  null,
                  m.release,
                  m.changeItems)));
    }
    out.sort(
        Comparator.comparingInt((Ordered o) -> o.line)
            .thenComparingInt(o -> o.rank)
            .thenComparingInt(o -> o.seq));
    List<SpecReviewAnnotation> result = new ArrayList<>();
    for (Ordered o : out) {
      result.add(o.annotation);
    }
    return result;
  }

  /** The paragraphs of a value as {first line, last line}, blank-separated and fence-aware. */
  private static List<int[]> paragraphs(List<String> lines, boolean[] code) {
    List<int[]> out = new ArrayList<>();
    int k = 0;
    while (k < lines.size()) {
      if (isBlank(lines.get(k)) && !code[k]) {
        k++;
        continue;
      }
      int s = k;
      while (k + 1 < lines.size() && !(isBlank(lines.get(k + 1)) && !code[k + 1])) {
        k++;
      }
      out.add(new int[] {s, k});
      k++;
    }
    return out;
  }

  /** Inserts {@code block} after value line {@code end} (-1: at the start), one blank line on each side. */
  private static String insertAfterLine(String value, int end, List<String> block) {
    if (value.isEmpty()) {
      return String.join("\n", block);
    }
    List<String> lines = splitLines(value);
    List<String> before = lines.subList(0, end + 1);
    List<String> rest = lines.subList(end + 1, lines.size());
    List<String> out = new ArrayList<>(before);
    if (!before.isEmpty()) {
      out.add("");
    }
    out.addAll(block);
    if (!rest.isEmpty()) {
      if (!isBlank(rest.get(0))) {
        out.add("");
      }
      out.addAll(rest);
    }
    return String.join("\n", out);
  }

  /** Removes value lines [s, e] and one adjacent blank line. */
  private static String removeLines(String value, int s, int e) {
    List<String> lines = splitLines(value);
    int from = s;
    int to = e;
    if (to + 1 < lines.size() && isBlank(lines.get(to + 1))) {
      to++;
    } else if (from - 1 >= 0 && isBlank(lines.get(from - 1))) {
      from--;
    }
    lines.subList(from, to + 1).clear();
    String out = String.join("\n", lines);
    return trim(out).isEmpty() ? "" : out;
  }

  private static List<String> quoted(List<String> lines) {
    List<String> out = new ArrayList<>();
    for (String l : lines) {
      out.add(l.isEmpty() ? ">" : "> " + l);
    }
    return out;
  }

  /** The lines of a comment block; {@code author} may be null. */
  public static List<String> formatCommentBlock(String id, String text, String author) {
    return formatCommentBlock(id, text, author, null);
  }

  /**
   * The lines of a comment block; {@code changedAt} goes into the header's parentheses after the
   * author (SOM §11.9.10).
   */
  public static List<String> formatCommentBlock(
      String id, String text, String author, String changedAt) {
    List<String> t = splitLines(text);
    StringBuilder head = new StringBuilder("> " + ARROW + VS16 + " **" + id + "**");
    String who = authorAndTime(author, changedAt);
    if (who != null) {
      head.append(" (").append(who).append("):");
    }
    if (!t.get(0).isEmpty()) {
      head.append(' ').append(t.get(0));
    }
    List<String> out = new ArrayList<>();
    out.add(head.toString());
    out.addAll(quoted(t.subList(1, t.size())));
    return out;
  }

  /** The lines of a question block. */
  public static List<String> formatQuestionBlock(SpecQuestionDraft q) {
    return formatQuestionBlock(q, null);
  }

  /**
   * The lines of a question block; {@code changedAt} (null: none) is written after the id (SOM
   * §11.9.10).
   */
  public static List<String> formatQuestionBlock(SpecQuestionDraft q, String changedAt) {
    List<String> t = splitLines(q.text);
    List<String> lines = new ArrayList<>();
    lines.add(
        "> "
            + QUESTION_OPEN
            + " "
            + (changedAt == null ? q.id : q.id + " (" + changedAt + ")")
            + EM_DASH_SEP
            + (q.starred ? STAR + " " : "")
            + q.topic
            + ":** "
            + t.get(0));
    lines.addAll(quoted(t.subList(1, t.size())));
    for (String o : q.options) {
      if (q.recommended != null && o.startsWith("(" + q.recommended + ")")) {
        lines.add("> - **(" + q.recommended + ")**" + o.substring(3));
      } else {
        lines.add("> - " + o);
      }
    }
    if (!q.recommendation.isEmpty() || !q.assumption.isEmpty()) {
      lines.add(">");
      if (!q.recommendation.isEmpty()) {
        lines.add("> *Recommendation:* " + q.recommendation);
      }
      if (!q.assumption.isEmpty()) {
        lines.add("> *Working assumption until answered:* " + q.assumption);
      }
    }
    lines.add(">");
    lines.add("> " + ANSWER_LABEL);
    return lines;
  }

  /** Letters and digits (any script); punctuation and spaces are not. */
  private static boolean wordCharAt(String s, int i) {
    if (i < 0 || i >= s.length()) {
      return false;
    }
    char c = s.charAt(i);
    String cs = String.valueOf(c);
    return !cs.toLowerCase(Locale.ROOT).equals(cs.toUpperCase(Locale.ROOT))
        || (c >= '0' && c <= '9');
  }

  private static boolean wordChar(String s) {
    return !s.isEmpty() && wordCharAt(s, s.length() - 1);
  }

  private static boolean isSpace(char c) {
    return c == ' ' || c == '\t';
  }

  private static String trimEndSpaces(String s) {
    int k = s.length();
    while (k > 0 && isSpace(s.charAt(k - 1))) {
      k--;
    }
    return s.substring(0, k);
  }

  private static String trimStartSpaces(String s) {
    int k = 0;
    while (k < s.length() && isSpace(s.charAt(k))) {
      k++;
    }
    return s.substring(k);
  }

  /**
   * Applies a mark's replacement with the whitespace rules of SOM §11.9.3: never join two words,
   * keep an edge space written inside a change mark after punctuation and before a word, never
   * leave a double space or a space before punctuation, and a mark that was a whole line leaves no
   * blank line. The mark is removed rather than decided.
   */
  private static String replaceMark(String value, Mark m, String replacement0) {
    return replaceMark(value, m, replacement0, null);
  }

  /**
   * As {@link #replaceMark(String, Mark, String)}; {@code accept} names the decision the
   * replacement comes from, null when the mark is removed rather than decided.
   */
  private static String replaceMark(String value, Mark m, String replacement0, Boolean accept) {
    String replacement = replacement0;
    String before = value.substring(0, m.start);
    String after = value.substring(m.end);
    if (replacement.isEmpty()) {
      String tb = trimEndSpaces(before);
      String ta = trimStartSpaces(after);
      boolean lineStart = tb.isEmpty() || tb.endsWith("\n");
      boolean lineEnd = ta.isEmpty() || ta.startsWith("\n");
      if (lineStart && lineEnd) {
        // The mark was the whole line: the line goes, and with it one of the
        // newlines around it; a blank line left doubled is merged.
        before = tb;
        after = ta;
        if (after.startsWith("\n")) {
          after = after.substring(1);
        } else if (before.endsWith("\n")) {
          before = before.substring(0, before.length() - 1);
        }
        if ((before.isEmpty() || before.endsWith("\n\n")) && after.startsWith("\n")) {
          after = after.substring(1);
        }
        if (after.isEmpty()) {
          while (before.endsWith("\n")) {
            before = before.substring(0, before.length() - 1);
          }
        }
        return before + after;
      }
      if (!before.isEmpty() && isSpace(before.charAt(before.length() - 1))) {
        if (!after.isEmpty() && isSpace(after.charAt(0))) {
          after = trimStartSpaces(after);
        } else if (after.isEmpty()
            || after.startsWith("\n")
            || CLOSING_PUNCTUATION.indexOf(after.charAt(0)) >= 0) {
          before = trimEndSpaces(before);
        }
      } else if ((before.isEmpty() || before.endsWith("\n"))
          && !after.isEmpty()
          && isSpace(after.charAt(0))) {
        after = trimStartSpaces(after);
      }
      return before + after;
    }
    // Never join two words: a mark written flush against a word keeps a space
    // on that side. An edge space written inside a change mark, beside the
    // text the decision keeps, is kept after punctuation and before a word or
    // an opening bracket.
    boolean[] edges = accept == null ? new boolean[] {false, false} : keptEdges(m, accept);
    boolean lead = edges[0];
    boolean trail = edges[1];
    if ((wordChar(before) && wordCharAt(replacement, 0))
        || (lead
            && !before.isEmpty()
            && CLOSING_PUNCTUATION.indexOf(before.charAt(before.length() - 1)) >= 0)) {
      replacement = " " + replacement;
    }
    if (!after.isEmpty()
        && ((wordCharAt(replacement, replacement.length() - 1) && wordCharAt(after, 0))
            || (trail && (wordCharAt(after, 0) || "([".indexOf(after.charAt(0)) >= 0)))) {
      replacement = replacement + " ";
    }
    return before + replacement + after;
  }

  /**
   * The punctuation no space is left before, and after which an edge space is kept (SOM §11.9.3).
   */
  private static final String CLOSING_PUNCTUATION = ".,;:!?)]}";

  /**
   * Whether {@code raw}, a mark's text as written between its delimiters, begins ({@code leading})
   * or ends with whitespace.
   */
  private static boolean wsEdge(String raw, boolean leading) {
    return !raw.isEmpty() && isWs(raw.charAt(leading ? 0 : raw.length() - 1));
  }

  /**
   * The edge spaces written beside the text {@code accept} keeps of {@code m}: the leading and the
   * trailing one.
   */
  private static boolean[] keptEdges(Mark m, boolean accept) {
    if (m.kind == SpecMarkKind.INSERTION && accept) {
      return new boolean[] {m.textLead, m.textTrail};
    }
    if (m.kind == SpecMarkKind.DELETION && !accept) {
      return new boolean[] {m.textLead, m.textTrail};
    }
    if (m.kind == SpecMarkKind.SUBSTITUTION) {
      return accept
          ? new boolean[] {m.newLead, m.newTrail}
          : new boolean[] {m.textLead, m.textTrail};
    }
    return new boolean[] {false, false};
  }

  private static String markReplacement(Mark m, boolean accept) {
    switch (m.kind) {
      case INSERTION:
        return accept ? m.text : "";
      case DELETION:
        return accept ? "" : m.text;
      case SUBSTITUTION:
        return accept ? m.newText : m.text;
      case HIGHLIGHT:
        return m.text;
      default:
        return "";
    }
  }

  /**
   * {@code value} with every inline mark accepted ({@code accept}) or rejected, and every highlight
   * and comment mark removed, by the rules of SOM §11.9.3. Marks in code and malformed marks stay
   * as written.
   */
  public static String applyInlineMarksText(String value, boolean accept) {
    return applyInlineMarksText(value, accept, false);
  }

  /**
   * {@link #applyInlineMarksText(String, boolean)}; it reads a value, so a release change mark
   * (SOM §11.9.3) is accepted or rejected like any other. {@code skipReleaseChanges} makes it a
   * decision instead, as a review takes it: the release change marks stay as written.
   */
  public static String applyInlineMarksText(
      String value, boolean accept, boolean skipReleaseChanges) {
    String v = value;
    List<Mark> marks = parse(v).marks;
    for (int k = marks.size() - 1; k >= 0; k--) {
      Mark m = marks.get(k);
      if (skipReleaseChanges && m.release) {
        continue;
      }
      v = replaceMark(v, m, markReplacement(m, accept), accept);
    }
    return v;
  }

  /**
   * {@code value} with its marks decided by {@code decide} — true accepts, false rejects, null
   * leaves a mark — from the last up, by the whitespace rules of SOM §11.9.3.
   */
  private static String decideWhere(String value, Function<Mark, Boolean> decide) {
    if (value.indexOf('{') < 0) {
      return value;
    }
    String v = value;
    List<Mark> marks = parse(v).marks;
    for (int k = marks.size() - 1; k >= 0; k--) {
      Boolean accept = decide.apply(marks.get(k));
      if (accept == null) {
        continue;
      }
      v = replaceMark(v, marks.get(k), markReplacement(marks.get(k), accept), accept);
    }
    return v;
  }

  /**
   * Whether {@code value} holds a release change mark (SOM §11.9.3): an insert, delete or
   * substitute mark followed by a change-item token.
   */
  public static boolean hasReleaseChangeMarks(String value) {
    if (!value.contains("{#")) {
      return false;
    }
    for (Mark m : parse(value).marks) {
      if (m.release) {
        return true;
      }
    }
    return false;
  }

  /**
   * {@code value} as the release has it so far: every release change mark accepted (its token
   * removed with it), every review mark left as written.
   */
  public static String acceptReleaseChangesText(String value) {
    return decideWhere(value, m -> m.release ? Boolean.TRUE : null);
  }

  /**
   * {@code value} as the release has it so far, read clean: every release change mark accepted,
   * every review mark rejected — the text a writer of the release compares its own with.
   */
  public static String releaseCleanText(String value) {
    return decideWhere(value, m -> m.release);
  }

  /**
   * {@code value} as the round began: every release change mark rejected, every review mark left
   * as written (SOM §11.9.3, the value's round original).
   */
  public static String rejectReleaseChangesText(String value) {
    return decideWhere(value, m -> m.release ? Boolean.FALSE : null);
  }

  /**
   * The release change marks of {@code value}, in order: every insert, delete or substitute mark
   * followed by a change-item token (SOM §11.9.3). Marks in code and malformed marks are not read.
   */
  public static List<SpecReleaseChangeMark> releaseChangeMarksOf(String value) {
    List<SpecReleaseChangeMark> out = new ArrayList<>();
    if (!value.contains("{#")) {
      return out;
    }
    for (Mark m : parse(value).marks) {
      if (!m.release) {
        continue;
      }
      String added =
          m.kind == SpecMarkKind.INSERTION
              ? m.text
              : m.kind == SpecMarkKind.SUBSTITUTION ? (m.newText == null ? "" : m.newText) : "";
      out.add(
          new SpecReleaseChangeMark(
              m.kind, m.kind == SpecMarkKind.INSERTION ? "" : m.text, added, m.changeItems));
    }
    return out;
  }

  /**
   * The conflict blocks of {@code value} (SOM §11.9.8), in order, each its lines as written joined
   * by line breaks.
   */
  public static List<String> conflictBlocksOf(String value) {
    List<String> out = new ArrayList<>();
    if (!value.contains("X-")) {
      return out;
    }
    Parsed p = parse(value);
    for (Block b : p.blocks) {
      if (b.kind == SpecReviewAnnotationKind.CONFLICT) {
        out.add(String.join("\n", p.lines.subList(b.start, b.end + 1)));
      }
    }
    return out;
  }

  /** Why a review does not decide the release change mark {@code what} names. */
  private static String releaseRefusal(String what, List<String> items) {
    return what
        + " is a release change mark of "
        + String.join(",", items)
        + ": a review does not decide it; it is removed, its change kept, at the round's end"
        + " (SOM §11.9.3)";
  }

  /**
   * {@code value} with every inline mark accepted ({@code accept}) or rejected, as accept all /
   * reject all write it (SOM §11.9.3): change comments stay, an attached one records the outcome;
   * every other highlight and comment mark is removed. Marks in code and malformed marks stay as
   * written.
   */
  public static String decideAllMarksText(String value, boolean accept) {
    List<Mark> marks = parse(value).marks;
    String v = value;
    for (int k = marks.size() - 1; k >= 0; k--) {
      if (marks.get(k).quote != null || marks.get(k).release) {
        continue;
      }
      v = decideMark(v, marks, k, accept);
    }
    return v;
  }

  /**
   * {@code value} with the mark {@code k} of {@code marks} decided; a change's attached comment
   * records the outcome (SOM §11.9.3).
   */
  private static String decideMark(String value, List<Mark> marks, int k, boolean accept) {
    Mark m = marks.get(k);
    String v = value;
    Integer ci = m.commentIndex;
    if (ci != null) {
      v = recordOutcome(v, marks.get(ci).quote, accept);
    }
    return replaceMark(v, m, markReplacement(m, accept), accept);
  }

  /**
   * {@code value} with the outcome written into the quote {@code q}: everything from its closing
   * delimiter to its {@code ]} becomes {@code " | accepted]"} or {@code " | rejected]"}.
   */
  private static String recordOutcome(String value, Quote q, boolean accept) {
    return value.substring(0, q.delimEnd)
        + " | "
        + (accept ? "accepted" : "rejected")
        + "]"
        + value.substring(q.end);
  }

  private static final Pattern BLANK_LINE_IN = Pattern.compile("\\n[ \\t\\r]*\\n");

  /**
   * The trimmed {@code text} of an inline comment, refused when it is empty or holds a mark
   * delimiter or a blank line.
   */
  private static String checkInlineComment(String text) {
    String t = trim(text);
    if (t.isEmpty()) {
      throw new SpecReviewAnnotationError("a comment needs text");
    }
    boolean delimiter = t.contains("<<}");
    for (String o : OPENERS) {
      delimiter = delimiter || t.contains(o);
    }
    if (delimiter || BLANK_LINE_IN.matcher(t).find()) {
      throw new SpecReviewAnnotationError(
          "a comment cannot hold a mark delimiter or a blank line");
    }
    return t;
  }

  /** The whitespace of the change-comment anchors (SOM §11.9.3). */
  private static boolean isAnchorSpace(char c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
  }

  private static int nonSpaceCount(String s) {
    int n = 0;
    for (int i = 0; i < s.length(); i++) {
      if (!isAnchorSpace(s.charAt(i))) {
        n++;
      }
    }
    return n;
  }

  /** Where {@code k} non-whitespace characters of {@code r} (with its marks {@code rm}) pass. */
  private static int anchorPlace(String r, List<Mark> rm, int k) {
    if (k == 0) {
      return 0;
    }
    int n = 0;
    int i = 0;
    int mi = 0;
    while (i < r.length()) {
      if (mi < rm.size() && rm.get(mi).start == i) {
        Mark m = rm.get(mi++);
        n += m.kind == SpecMarkKind.INSERTION ? 0 : nonSpaceCount(m.text);
        i = m.end;
        if (n >= k) {
          return i;
        }
        continue;
      }
      if (!isAnchorSpace(r.charAt(i))) {
        n++;
      }
      i++;
      if (n >= k) {
        return i;
      }
    }
    return r.length();
  }

  /**
   * {@code after} (a value just written as marks) with an attribution token on every change mark it
   * lacks one on (SOM §11.9.10): the token of the same change in {@code before} (same kind, old and
   * new text; each used once, in order) when {@code before} held it, else a new one with {@code
   * author} and {@code time}.
   */
  private static String stampMarks(String before, String after, String author, String time) {
    List<String> oldKeys = new ArrayList<>();
    List<String> oldTokens = new ArrayList<>();
    for (Mark m : parse(before).marks) {
      if (isChangeMark(m.kind)) {
        oldKeys.add(stampKey(m));
        oldTokens.add(before.substring(m.bodyEnd, m.attrEnd));
      }
    }
    boolean[] used = new boolean[oldKeys.size()];
    List<String> authors = new ArrayList<>();
    if (author != null) {
      authors.add(author);
    }
    String fresh = formatAttributionToken(authors, Collections.emptyList(), time);
    List<Integer> insertAt = new ArrayList<>();
    List<String> insertToken = new ArrayList<>();
    for (Mark m : parse(after).marks) {
      if (!isChangeMark(m.kind) || m.attrEnd > m.bodyEnd) {
        continue;
      }
      String k = stampKey(m);
      String token = fresh;
      for (int i = 0; i < oldKeys.size(); i++) {
        if (!used[i] && oldKeys.get(i).equals(k)) {
          used[i] = true;
          token = oldTokens.get(i);
          break;
        }
      }
      if (!token.isEmpty()) {
        insertAt.add(m.bodyEnd);
        insertToken.add(token);
      }
    }
    String v = after;
    for (int i = insertAt.size() - 1; i >= 0; i--) {
      int at = insertAt.get(i);
      v = v.substring(0, at) + insertToken.get(i) + v.substring(at);
    }
    return v;
  }

  /** A change mark's identity for {@link #stampMarks}: kind, old text and new text. */
  private static String stampKey(Mark m) {
    return m.kind.value
        + "\u0000"
        + markReplacement(m, false)
        + "\u0000"
        + markReplacement(m, true);
  }

  /**
   * {@code setMarked} with the value's change comments kept (SOM §11.9.3): taken out of the
   * original, then written back where their anchor falls.
   */
  private static SpecMarkedChange markKeepingChangeComments(String current, String text) {
    // 1. The original: every mark rejected except the change comments.
    String original = current;
    List<Mark> marks = parse(current).marks;
    for (int k = marks.size() - 1; k >= 0; k--) {
      if (marks.get(k).quote != null) {
        continue;
      }
      original =
          replaceMark(original, marks.get(k), markReplacement(marks.get(k), false), false);
    }
    // 2. Each change comment's markup, anchor and leading space.
    List<Mark> kept = new ArrayList<>();
    for (Mark m : parse(original).marks) {
      if (m.quote != null) {
        kept.add(m);
      }
    }
    List<String> markups = new ArrayList<>();
    List<Integer> counts = new ArrayList<>();
    List<Boolean> spaces = new ArrayList<>();
    int counted = 0;
    int from = 0;
    for (Mark m : kept) {
      counted += nonSpaceCount(original.substring(from, m.start));
      from = m.end;
      markups.add(original.substring(m.start, m.end));
      counts.add(counted);
      spaces.add(m.start > 0 && isBlankChar(original.charAt(m.start - 1)));
    }
    // 3. Removed, compared.
    String base = original;
    for (int k = kept.size() - 1; k >= 0; k--) {
      base = replaceMark(base, kept.get(k), "");
    }
    SpecMarkedChange result = markChangeText(base, text);
    if (kept.isEmpty()) {
      return result;
    }
    // 4. Written back where k non-whitespace characters have passed.
    String r = result.text;
    List<Mark> rm = parse(r).marks;
    int[] at = new int[kept.size()];
    for (int j = 0; j < kept.size(); j++) {
      at[j] = anchorPlace(r, rm, counts.get(j));
    }
    String out = r;
    for (int j = kept.size() - 1; j >= 0; j--) {
      out =
          out.substring(0, at[j])
              + (spaces.get(j) ? " " : "")
              + markups.get(j)
              + out.substring(at[j]);
    }
    return new SpecMarkedChange(out, result.exact);
  }

  /**
   * The malformed review annotations of {@code value} (SOM §11.9.3), one message each; empty when
   * every block and mark is well formed. What a merge back (SOM §11.10) checks a merged value
   * against.
   */
  public static List<String> annotationIssuesText(String value) {
    Parsed p = parse(value);
    List<String> out = new ArrayList<>(p.malformed);
    for (Object[] t : p.tokenIssues) {
      out.add((String) t[1]);
    }
    return out;
  }

  /**
   * {@code value} without its comment, question and conflict blocks; its inline marks stay as
   * written. Two values that differ only in their blocks are equal here: what the release write
   * path takes for no change of the specification (SOM §11.9.5).
   */
  public static String removeAnnotationBlocksText(String value) {
    String v = value;
    while (true) {
      Parsed p = parse(v);
      if (p.blocks.isEmpty()) {
        return v;
      }
      Block b = p.blocks.get(p.blocks.size() - 1);
      v = removeLines(v, b.start, b.end);
    }
  }

  /**
   * {@code value} with its comment, question and conflict blocks replaced, in order, by those of
   * {@code blocksFrom}; null when the two hold a different number of blocks. The text between the
   * blocks stays {@code value}'s.
   */
  public static String replaceAnnotationBlocksText(String value, String blocksFrom) {
    Parsed mine = parse(value);
    Parsed theirs = parse(blocksFrom);
    if (mine.blocks.size() != theirs.blocks.size()) {
      return null;
    }
    List<String> lines = new ArrayList<>(mine.lines);
    for (int k = mine.blocks.size() - 1; k >= 0; k--) {
      Block b = mine.blocks.get(k);
      Block o = theirs.blocks.get(k);
      List<String> repl = new ArrayList<>(theirs.lines.subList(o.start, o.end + 1));
      lines.subList(b.start, b.end + 1).clear();
      lines.addAll(b.start, repl);
    }
    return String.join("\n", lines);
  }

  /**
   * How many comment and question blocks and inline marks {@code value} holds: what {@link
   * #stripAnnotationsText} removes, as a strip's report counts it.
   */
  public static int countAnnotationsText(String value) {
    Parsed p = parse(value);
    return p.blocks.size() + p.marks.size();
  }

  /**
   * {@code value} without any comment block, question block or inline mark (every mark accepted).
   * Plain quotes and code stay.
   */
  public static String stripAnnotationsText(String value) {
    String v = value;
    // Blocks, from the last up, so earlier line numbers stay valid.
    while (true) {
      Parsed p = parse(v);
      if (p.blocks.isEmpty()) {
        break;
      }
      Block b = p.blocks.get(p.blocks.size() - 1);
      v = removeLines(v, b.start, b.end);
    }
    while (true) {
      Parsed p = parse(v);
      if (p.marks.isEmpty()) {
        break;
      }
      Mark m = p.marks.get(p.marks.size() - 1);
      v = replaceMark(v, m, markReplacement(m, true), true);
    }
    return v;
  }

  // -------------------------------------------------------------------------
  // Team reviews (SOM §11.9.8): individual answers and applying conflicts.
  // -------------------------------------------------------------------------

  /** Whether an answer carries anything beyond an option letter (SOM §11.9.8). */
  private static boolean isCommentedAnswer(String answer, List<SpecQuestionOption> options) {
    String letter = leadingLetter(answer);
    if (letter == null) {
      return true;
    }
    String t = trimLeft(answer);
    boolean bold = t.startsWith("**(") && t.length() >= 7 && t.substring(4, 7).equals(")**");
    int from = bold ? 7 : t.startsWith("**") ? 2 + 3 : 3;
    String rest = trim(from <= t.length() ? t.substring(from) : "");
    if (rest.isEmpty()) {
      return false;
    }
    for (SpecQuestionOption o : options) {
      if (o.letter.equals(letter)) {
        return !rest.equals(o.text);
      }
    }
    return true;
  }

  /** The lines of one individual-answer entry. */
  /**
   * A comment header's parentheses: the author and the change time, either alone, or null when
   * there is neither (SOM §11.9.10).
   */
  private static String authorAndTime(String author, String changedAt) {
    String a = author != null && !author.isEmpty() ? author : null;
    if (a == null) {
      return changedAt;
    }
    return changedAt == null ? a : a + ", " + changedAt;
  }

  private static List<String> individualAnswerLines(
      List<String> members, String answer, String changedAt) {
    List<String> a = splitLines(answer);
    List<String> who = new ArrayList<>(members);
    if (changedAt != null) {
      who.add(changedAt);
    }
    List<String> out = new ArrayList<>();
    out.add(trimRight("> **Answer (" + String.join(", ", who) + "):** " + a.get(0)));
    out.addAll(quoted(a.subList(1, a.size())));
    return out;
  }

  /** One entry while an individual answer is set: its members, answer and kept lines. */
  private static final class AnswerEntry {
    final List<String> members;
    final String answer;
    /** The entry's lines as written; null once it changed and is written anew. */
    List<String> lines;
    final String changedAt;

    AnswerEntry(List<String> members, String answer, List<String> lines, String changedAt) {
      this.members = members;
      this.answer = answer;
      this.lines = lines;
      this.changedAt = changedAt;
    }
  }

  /**
   * {@code value} with member {@code member}'s individual answer to question {@code q} set to
   * {@code answer} (SOM §11.9.8): the member leaves the line it was on (a line left empty goes); a
   * non-empty answer that is not commented joins the line whose answer is identical and not
   * commented, at its end, and otherwise gets a new line after the last individual answer. The
   * first individual answer opens the run before the team's {@code **Answer:**}, with a {@code >}
   * line between run and team answer, and a run left empty takes that line with it. Entries left
   * alone keep their bytes.
   */
  private static String setIndividualAnswer(
      String value, Question q, String member, String answer, String changedAt) {
    List<String> lines = splitLines(value);
    List<AnswerEntry> entries = new ArrayList<>();
    for (IndividualAnswer a : q.answers) {
      entries.add(
          new AnswerEntry(
              new ArrayList<>(a.members),
              a.answer,
              new ArrayList<>(lines.subList(a.line, a.end + 1)),
              a.changedAt));
    }
    for (AnswerEntry e : entries) {
      if (e.members.remove(member)) {
        e.lines = null;
      }
    }
    List<AnswerEntry> kept = new ArrayList<>();
    for (AnswerEntry e : entries) {
      if (!e.members.isEmpty()) {
        kept.add(e);
      }
    }
    String text = trim(answer);
    if (!text.isEmpty()) {
      AnswerEntry join = null;
      if (!isCommentedAnswer(text, q.options)) {
        for (AnswerEntry e : kept) {
          if (e.answer.equals(text)
              && Objects.equals(e.changedAt, changedAt)
              && !isCommentedAnswer(e.answer, q.options)) {
            join = e;
            break;
          }
        }
      }
      if (join != null) {
        join.members.add(member);
        join.lines = null;
      } else {
        List<String> members = new ArrayList<>();
        members.add(member);
        kept.add(new AnswerEntry(members, text, null, changedAt));
      }
    }
    List<String> run = new ArrayList<>();
    for (AnswerEntry e : kept) {
      run.addAll(
          e.lines != null ? e.lines : individualAnswerLines(e.members, e.answer, e.changedAt));
    }
    if (!q.answers.isEmpty()) {
      int from = q.answers.get(0).line;
      int to = q.answers.get(q.answers.size() - 1).end;
      // A run left empty takes its separating `>` line with it.
      if (run.isEmpty() && to + 1 < lines.size() && trim(inner(lines.get(to + 1))).isEmpty()) {
        to++;
      }
      List<String> range = lines.subList(from, to + 1);
      range.clear();
      range.addAll(run);
    } else if (!run.isEmpty()) {
      if (q.answerLine != null) {
        List<String> insert = new ArrayList<>(run);
        insert.add(">");
        lines.addAll(q.answerLine, insert);
      } else {
        int last = q.regionEnd;
        while (last > q.header && trim(inner(lines.get(last))).isEmpty()) {
          last--;
        }
        List<String> insert = new ArrayList<>();
        insert.add(">");
        insert.addAll(run);
        lines.addAll(last + 1, insert);
      }
    }
    return String.join("\n", lines);
  }

  /**
   * Topics of the structural conflicts a merge writes (SOM §11.9.9); their decisions are not
   * text.
   */
  private static final Set<String> STRUCTURAL_TOPICS =
      new HashSet<>(Arrays.asList("Item removed", "Item moved", "Headline changed"));

  /** A decided conflict, as {@code removeAllAnnotations} found it before any change. */
  private static final class DecidedConflict {
    final String path;
    final String field;
    /** The block's position among the value's conflict blocks. */
    final int index;
    final String id;
    final int line;
    final String decision;

    DecidedConflict(String path, String field, int index, String id, int line, String decision) {
      this.path = path;
      this.field = field;
      this.index = index;
      this.id = id;
      this.line = line;
      this.decision = decision;
    }
  }

  /** The text a conflict's decision chooses: the base, an alternative, or the rewritten text. */
  private static String chosenText(Conflict c) {
    String letter = decisionLetter(c.decision);
    if ("base".equals(letter)) {
      return c.base == null ? "" : c.base;
    }
    if (letter != null) {
      for (SpecConflictAlternative a : c.alternatives) {
        if (a.letter.equals(letter)) {
          return a.text;
        }
      }
    }
    return c.decision;
  }

  private static boolean isBlockStart(Parsed p, int line) {
    for (Block b : p.blocks) {
      if (b.start == line) {
        return true;
      }
    }
    return false;
  }

  /** The text paragraphs (no annotation block) of a parsed value, as {first, last} lines. */
  private static List<int[]> textParagraphs(Parsed p) {
    List<int[]> out = new ArrayList<>();
    for (int[] r : paragraphs(p.lines, p.code)) {
      if (!isBlockStart(p, r[0])) {
        out.add(r);
      }
    }
    return out;
  }

  /** {@code value} with the lines [s, e] replaced by {@code text}. */
  private static String replaceLines(String value, int s, int e, String text) {
    List<String> lines = splitLines(value);
    List<String> range = lines.subList(s, e + 1);
    range.clear();
    range.addAll(splitLines(text));
    return String.join("\n", lines);
  }

  /**
   * {@code value} with the text paragraph directly before block {@code b} (annotation blocks
   * between them skipped) replaced by {@code text}; with none, {@code text} goes before the block.
   */
  private static String replaceParagraphBefore(String value, Block b, String text) {
    int[] last = null;
    for (int[] r : textParagraphs(parse(value))) {
      if (r[1] < b.start) {
        last = r;
      }
    }
    if (last == null) {
      return insertAfterLine(value, b.start - 1, splitLines(text));
    }
    return replaceLines(value, last[0], last[1], text);
  }

  /**
   * {@code value} with the run of text paragraphs directly before block {@code b} — a whole-value
   * unit (SOM §11.9.9) — replaced by {@code text}.
   */
  private static String replaceTextRun(String value, Block b, String text) {
    Parsed p = parse(value);
    List<int[]> paras = new ArrayList<>();
    for (int[] r : paragraphs(p.lines, p.code)) {
      if (r[1] < b.start) {
        paras.add(r);
      }
    }
    int k = paras.size();
    while (k > 0 && !isBlockStart(p, paras.get(k - 1)[0])) {
      k--;
    }
    if (k == paras.size()) {
      return insertAfterLine(value, b.start - 1, splitLines(text));
    }
    return replaceLines(value, paras.get(k)[0], paras.get(paras.size() - 1)[1], text);
  }

  // -------------------------------------------------------------------------
  // Document level.
  // -------------------------------------------------------------------------

  /** One value: its path, its field (null for content) and its text. */
  private static final class Value {
    final String path;
    final String field;
    final String text;

    Value(String path, String field, String text) {
      this.path = path;
      this.field = field;
      this.text = text;
    }
  }

  private static List<String> sorted(Set<String> keys) {
    List<String> out = new ArrayList<>(keys);
    Collections.sort(out);
    return out;
  }

  /**
   * The reserved field name under which a headline is a value of the review
   * operations ({@link #setMarked}, the mark listing, the decisions): a headline
   * takes inline marks (SOM §11.9.3), named as the place grammar names it
   * ({@code <SECTIONID>.@headline}).
   */
  public static final String K_SPEC_HEADLINE_FIELD = "@headline";

  /**
   * Every value, in document order: content, form fields, then the headlines
   * that hold an inline mark, under the reserved field
   * {@link #K_SPEC_HEADLINE_FIELD} (SOM §11.9.3). A headline without a mark is
   * no value here, so a document's revision is what it was before headlines
   * could be marked.
   */
  private List<Value> values() {
    List<Value> out = new ArrayList<>();
    for (String path : sorted(doc.contentPaths())) {
      String v = doc.content(path);
      out.add(new Value(path, null, v == null ? "" : v));
    }
    for (String path : sorted(doc.formPaths())) {
      for (String f : sorted(doc.formFieldNames(path))) {
        String v = doc.formField(path, f);
        out.add(new Value(path, f, v == null ? "" : v));
      }
    }
    for (String path : sorted(doc.headlinePaths())) {
      String v = doc.headline(path);
      if (v != null && v.indexOf('{') >= 0 && !parse(v).marks.isEmpty()) {
        out.add(new Value(path, K_SPEC_HEADLINE_FIELD, v));
      }
    }
    return out;
  }

  private String get(String path, String field) {
    String v;
    if (field == null) {
      v = doc.content(path);
    } else if (field.equals(K_SPEC_HEADLINE_FIELD)) {
      v = doc.headline(path);
    } else {
      v = doc.formField(path, field);
    }
    return v == null ? "" : v;
  }

  /**
   * {@code value} as it is written at {@code path} / {@code field}: an embedded
   * member of a bound document canonically ({@link SpecEmbeddedBinding#canonical});
   * {@code null}, with the refusal added to {@code refused}, when it does not
   * read or pass.
   */
  private String writable(String path, String field, String value, List<SpecMarkRefusal> refused) {
    SpecEmbeddedBinding binding = doc.embeddedBinding();
    if (field != null || value.isEmpty() || binding == null || binding.contentAt(path) == null) {
      return value;
    }
    try {
      return binding.canonical(doc, path, value);
    } catch (SpecEmbeddedException e) {
      refused.add(new SpecMarkRefusal(path, e.code, e.getMessage()));
      return null;
    }
  }

  private void set(String path, String field, String value) {
    if (field == null) {
      doc.setContent(path, value);
    } else if (field.equals(K_SPEC_HEADLINE_FIELD)) {
      doc.setHeadline(path, value);
    } else {
      doc.setFormField(path, field, value);
    }
  }

  /**
   * Refuses a comment or question block in a headline: a headline is one line,
   * it takes inline marks, never a block.
   */
  private static void refuseBlockIn(String field) {
    if (K_SPEC_HEADLINE_FIELD.equals(field)) {
      throw new SpecReviewAnnotationError(
          "a headline takes inline marks only, not a comment or question block");
    }
  }

  /** Every annotation, in document order. */
  public List<SpecReviewAnnotation> list() {
    List<SpecReviewAnnotation> out = new ArrayList<>();
    for (Value v : values()) {
      out.addAll(annotationsOf(parse(v.text), v.path, v.field, qualifier));
    }
    return out;
  }

  /** The counts a report needs. */
  public SpecReviewAnnotationCounts counts() {
    int q = 0;
    int open = 0;
    int unresolved = 0;
    int c = 0;
    int m = 0;
    int x = 0;
    int openX = 0;
    for (SpecReviewAnnotation a : list()) {
      switch (a.kind) {
        case QUESTION:
          q++;
          if (a.open()) {
            open++;
          }
          if (a.unresolved()) {
            unresolved++;
          }
          break;
        case COMMENT:
          c++;
          break;
        case CONFLICT:
          x++;
          if (a.open()) {
            openX++;
          }
          break;
        case MARK:
          m++;
          break;
      }
    }
    return new SpecReviewAnnotationCounts(q, open, q - open, c, m, unresolved, x, openX);
  }

  private int highestCommentNumber() {
    int high = 0;
    for (SpecReviewAnnotation a : list()) {
      if (a.kind == SpecReviewAnnotationKind.COMMENT && a.id != null) {
        int n = Integer.parseInt(a.id.substring(2));
        if (n > high) {
          high = n;
        }
      }
    }
    return high;
  }

  /** {@link #nextCommentId(int)} with floor 0. */
  public String nextCommentId() {
    return nextCommentId(0);
  }

  /**
   * The id the next comment gets: {@code C-<n>}, n = the highest number in the document (or
   * {@code floor}, when higher) plus one. Writes nothing.
   */
  public String nextCommentId(int floor) {
    int high = highestCommentNumber();
    return "C-" + (Math.max(high, floor) + 1);
  }

  /** {@link #assignCommentIds(int)} with floor 0. */
  public List<String> assignCommentIds() {
    return assignCommentIds(0);
  }

  /**
   * Gives every comment without an id the next one, in document order, and returns the ids
   * assigned. Nothing else changes.
   */
  public List<String> assignCommentIds(int floor) {
    int next = Math.max(highestCommentNumber(), floor) + 1;
    List<String> assigned = new ArrayList<>();
    for (Value v : values()) {
      Parsed p = parse(v.text);
      List<Comment> bare = new ArrayList<>();
      for (Comment c : p.comments) {
        if (c.id == null) {
          bare.add(c);
        }
      }
      if (bare.isEmpty()) {
        continue;
      }
      List<String> lines = splitLines(v.text);
      for (Comment c : bare) {
        String id = "C-" + next++;
        assigned.add(id);
        String raw = lines.get(c.block.start);
        int at = c.markerEnd;
        String line;
        if (at < raw.length() && raw.charAt(at) == ' ') {
          line = raw.substring(0, at + 1) + "**" + id + "** " + raw.substring(at + 1);
        } else if (at >= raw.length()) {
          line = raw + " **" + id + "**";
        } else {
          line = raw.substring(0, at) + " **" + id + "** " + raw.substring(at);
        }
        lines.set(c.block.start, line);
      }
      set(v.path, v.field, String.join("\n", lines));
    }
    return assigned;
  }

  /**
   * Inserts a comment block after paragraph {@code afterParagraph} (0-based; -1: at the start) of
   * the value at {@code path} / {@code field} (null for content), and returns its id — {@code id}
   * when given, else the next free one. {@code author} and {@code id} may be null.
   */
  public String insertComment(
      String path, String field, int afterParagraph, String text, String author, String id) {
    return insertComment(path, field, afterParagraph, text, author, id, null);
  }

  /**
   * {@link #insertComment(String, String, int, String, String, String)} whose header records the
   * change time {@code at}, else the clock's (SOM §11.9.10); {@code at} may be null.
   */
  public String insertComment(
      String path,
      String field,
      int afterParagraph,
      String text,
      String author,
      String id,
      String at) {
    String time = time(at);
    String cid = id != null ? id : nextCommentId();
    refuseBlockIn(field);
    String value = get(path, field);
    int end = paragraphLastLine(value, afterParagraph);
    set(path, field, insertAfterLine(value, end, formatCommentBlock(cid, text, author, time)));
    return cid;
  }

  /**
   * Inserts a question block after paragraph {@code afterParagraph} (0-based; -1: at the start) of
   * the value at {@code path} / {@code field} (null for content); its header carries the clock's
   * time (SOM §11.9.10).
   */
  public void insertQuestion(
      String path, String field, int afterParagraph, SpecQuestionDraft question) {
    insertQuestion(path, field, afterParagraph, question, null);
  }

  /**
   * {@link #insertQuestion(String, String, int, SpecQuestionDraft)} whose header carries the time
   * {@code at}, else the clock's (SOM §11.9.10); {@code at} may be null.
   */
  public void insertQuestion(
      String path, String field, int afterParagraph, SpecQuestionDraft question, String at) {
    String time = time(at);
    refuseBlockIn(field);
    String value = get(path, field);
    int end = paragraphLastLine(value, afterParagraph);
    set(path, field, insertAfterLine(value, end, formatQuestionBlock(question, time)));
  }

  /**
   * Inserts a question block directly after the comment {@code commentId}; its header carries the
   * clock's time (SOM §11.9.10).
   */
  public void insertQuestionAfterComment(String commentId, SpecQuestionDraft question) {
    insertQuestionAfterComment(commentId, question, null);
  }

  /**
   * {@link #insertQuestionAfterComment(String, SpecQuestionDraft)} whose header carries the time
   * {@code at}, else the clock's (SOM §11.9.10); {@code at} may be null.
   */
  public void insertQuestionAfterComment(String commentId, SpecQuestionDraft question, String at) {
    String time = time(at);
    FoundComment f = findComment(commentId);
    set(
        f.value.path,
        f.value.field,
        insertAfterLine(
            f.value.text, f.comment.block.end, formatQuestionBlock(question, time)));
  }

  /**
   * Writes {@code answer} as the question's team answer, {@code **Answer (<time>):**} with the
   * clock's time (SOM §11.9.10); empty reopens it as {@code **Answer:**}.
   */
  public void setAnswer(String questionId, String answer) {
    setAnswer(questionId, answer, null);
  }

  /**
   * Writes {@code answer} as the question's team answer, {@code **Answer (<time>):**} with the
   * clock's time (SOM §11.9.10); empty reopens it as {@code **Answer:**}. With an
   * {@code author}, writes that member's individual answer instead, grouped and placed by the rules
   * of SOM §11.9.8 (empty: only takes the member out); an author that is not a member id is
   * refused. {@code author} may be null.
   */
  public void setAnswer(String questionId, String answer, String author) {
    setAnswer(questionId, answer, author, null);
  }

  /**
   * {@link #setAnswer(String, String, String)} whose team or individual answer records the change
   * time {@code at}, else the clock's (SOM §11.9.10); {@code at} may be null.
   */
  public void setAnswer(String questionId, String answer, String author, String at) {
    if (author != null && !isReviewMemberId(author)) {
      throw new SpecReviewAnnotationError(
          "\"" + author + "\" is not a member id (lowercase letters, digits and _)");
    }
    FoundQuestion f = findQuestion(questionId);
    Question q = f.question;
    if (author != null) {
      String time = trim(answer).isEmpty() ? null : time(at);
      set(
          f.value.path,
          f.value.field,
          setIndividualAnswer(f.value.text, q, author, answer, time));
      return;
    }
    List<String> lines = splitLines(f.value.text);
    List<String> a = splitLines(answer);
    List<String> written = new ArrayList<>();
    if (answer.isEmpty()) {
      written.add("> " + ANSWER_LABEL);
    } else {
      written.add("> **Answer (" + time(at) + "):** " + a.get(0));
      written.addAll(quoted(a.subList(1, a.size())));
    }
    // The answer runs to the region's last non-empty line.
    int last = q.regionEnd;
    while (last > q.header && trim(inner(lines.get(last))).isEmpty()) {
      last--;
    }
    if (q.answerLine != null) {
      int from = q.answerLine;
      int to = last < from ? from : last;
      List<String> range = lines.subList(from, to + 1);
      range.clear();
      range.addAll(written);
    } else {
      List<String> insert = new ArrayList<>();
      insert.add(">");
      insert.addAll(written);
      lines.addAll(last + 1, insert);
    }
    set(f.value.path, f.value.field, String.join("\n", lines));
  }

  /** Replaces a comment's text; its marker, id and author stay as written. */
  public void editComment(String commentId, String text) {
    editComment(commentId, text, null);
  }

  /**
   * Replaces a comment's text; its marker, id and author stay as written, the change time becomes
   * {@code at}, else the clock's (SOM §11.9.10). {@code at} may be null.
   */
  public void editComment(String commentId, String text, String at) {
    String time = time(at);
    FoundComment f = findComment(commentId);
    Comment c = f.comment;
    List<String> lines = splitLines(f.value.text);
    List<String> t = splitLines(text);
    List<String> block = new ArrayList<>();
    String who = authorAndTime(c.author, time);
    block.add(trimRight(trimRight(c.beforeAuthor) + " (" + who + "): " + t.get(0)));
    block.addAll(quoted(t.subList(1, t.size())));
    List<String> range = lines.subList(c.block.start, c.block.end + 1);
    range.clear();
    range.addAll(block);
    set(f.value.path, f.value.field, String.join("\n", lines));
  }

  /**
   * Removes one comment or question by id (a qualified comment id, {@code SBP C-12}, is accepted).
   * A question of a combined block takes only its own lines; the block goes when its last question
   * does.
   */
  public void resolve(String id) {
    String bare = id.contains(" ") ? id.substring(id.lastIndexOf(' ') + 1) : id;
    if (bare.startsWith("C-")) {
      FoundComment f = findComment(bare);
      set(
          f.value.path,
          f.value.field,
          removeLines(f.value.text, f.comment.block.start, f.comment.block.end));
      return;
    }
    FoundQuestion f = findQuestion(bare);
    Block b = f.block;
    Question q = f.question;
    if (b.questions.size() == 1) {
      set(f.value.path, f.value.field, removeLines(f.value.text, b.start, b.end));
      return;
    }
    List<String> lines = splitLines(f.value.text);
    lines.subList(q.header, q.regionEnd + 1).clear();
    // A last question leaves the separator `>` lines of the one before it.
    int end = b.end - (q.regionEnd - q.header + 1);
    while (end > b.start && trim(inner(lines.get(end))).isEmpty()) {
      lines.remove(end);
      end--;
    }
    set(f.value.path, f.value.field, String.join("\n", lines));
  }

  /**
   * Accepts ({@code accept}) or rejects the inline mark {@code index} (0-based among the marks of
   * the value at {@code path} / {@code field}, null for content).
   */
  public void applyMark(String path, String field, int index, boolean accept) {
    String value = get(path, field);
    List<Mark> marks = parse(value).marks;
    if (index < 0 || index >= marks.size()) {
      throw new SpecReviewAnnotationError(
          "no inline mark " + index + " at " + path + (field == null ? "" : " / " + field));
    }
    if (marks.get(index).release) {
      throw new SpecReviewAnnotationError(
          releaseRefusal(
              "mark " + index + " at " + path + (field == null ? "" : " / " + field),
              marks.get(index).changeItems));
    }
    set(path, field, decideMark(value, marks, index, accept));
  }

  private static final long FNV_OFFSET = 0xcbf29ce484222325L;
  private static final long FNV_PRIME = 0x100000001b3L;

  private static long fnvAdd(long h0, String s) {
    long h = h0;
    for (byte b : s.getBytes(StandardCharsets.UTF_8)) {
      h = (h ^ (b & 0xff)) * FNV_PRIME;
    }
    return h * FNV_PRIME;
  }

  /**
   * The revision the mark ids are stable for: FNV-1a 64-bit over the UTF-8 of every value in
   * document order (path, NUL, field or empty, NUL, text, NUL), as 16 lower-case hex digits. Any
   * change to a value changes it.
   */
  public String revision() {
    long h = FNV_OFFSET;
    for (Value v : values()) {
      h = fnvAdd(h, v.path);
      h = fnvAdd(h, v.field == null ? "" : v.field);
      h = fnvAdd(h, v.text);
    }
    String hex = Long.toUnsignedString(h, 16);
    StringBuilder sb = new StringBuilder();
    for (int k = hex.length(); k < 16; k++) {
      sb.append('0');
    }
    return sb.append(hex).toString();
  }

  private static boolean under(String path, String under) {
    return under == null || path.equals(under) || path.startsWith(under + "/");
  }

  /** Every inline mark of the document, in document order. */
  public List<SpecMarkEntry> listMarks() {
    return listMarks(null);
  }

  /** Every inline mark of the subtree at {@code path} (null: the document), in document order. */
  public List<SpecMarkEntry> listMarks(String path) {
    List<SpecMarkEntry> out = new ArrayList<>();
    int n = 0;
    for (Value v : values()) {
      Parsed p = parse(v.text);
      List<int[]> paras = paragraphs(p.lines, p.code);
      int first = n + 1;
      for (Mark m : p.marks) {
        String id = "M-" + (++n);
        if (!under(v.path, path)) {
          continue;
        }
        int[] para = new int[] {m.line, m.line};
        for (int[] r : paras) {
          if (r[0] <= m.line && m.line <= r[1]) {
            para = r;
            break;
          }
        }
        out.add(
            new SpecMarkEntry(
                id,
                v.path,
                v.field,
                m.line,
                m.kind,
                markReplacement(m, false),
                markReplacement(m, true),
                m.quote != null ? m.quote.comment : m.comment,
                v.text.substring(m.start, m.end),
                String.join("\n", p.lines.subList(para[0], para[1] + 1)),
                m.authors,
                m.votes,
                m.quote == null ? null : m.quote.toJson(),
                m.commentIndex == null ? null : "M-" + (first + m.commentIndex),
                m.changeIndex == null ? null : "M-" + (first + m.changeIndex),
                m.changedAt,
                m.release,
                m.changeItems));
      }
    }
    return out;
  }

  /**
   * Applies {@code decide} to every mark in the subtree {@code underPath} (null: the whole
   * document), one write per value.
   */
  private SpecMarkReport applyMarks(
      BiFunction<String, Mark, SpecMarkDecision> decide, String underPath) {
    return applyMarks(decide, underPath, false);
  }

  /**
   * {@link #applyMarks(BiFunction, String)}; {@code skipReleaseChanges} reports every release
   * change mark in scope as skipped.
   */
  private SpecMarkReport applyMarks(
      BiFunction<String, Mark, SpecMarkDecision> decide,
      String underPath,
      boolean skipReleaseChanges) {
    List<SpecMarkOutcome> applied = new ArrayList<>();
    List<SpecMarkIssue> issues = new ArrayList<>();
    List<SpecMarkRefusal> refused = new ArrayList<>();
    List<SpecMarkSkip> skipped = new ArrayList<>();
    int n = 0;
    for (Value val : values()) {
      Parsed p = parse(val.text);
      List<String> ids = new ArrayList<>();
      for (int k = 0; k < p.marks.size(); k++) {
        ids.add("M-" + (++n));
      }
      if (!under(val.path, underPath)) {
        continue;
      }
      for (Object[] issue : p.markIssues) {
        issues.add(new SpecMarkIssue(val.path, val.field, (Integer) issue[0], (String) issue[1]));
      }
      if (skipReleaseChanges) {
        for (int k = 0; k < p.marks.size(); k++) {
          Mark m = p.marks.get(k);
          if (!m.release) {
            continue;
          }
          skipped.add(
              new SpecMarkSkip(
                  ids.get(k),
                  val.path,
                  val.field,
                  m.line,
                  m.kind,
                  m.changeItems,
                  val.text.substring(m.start, m.end)));
        }
      }
      String v = val.text;
      List<SpecMarkOutcome> outcomes = new ArrayList<>();
      SpecMarkDecision[] decided = new SpecMarkDecision[p.marks.size()];
      for (int k = 0; k < p.marks.size(); k++) {
        decided[k] = decide.apply(ids.get(k), p.marks.get(k));
      }
      for (int k = p.marks.size() - 1; k >= 0; k--) {
        if (!isDecided(decided[k])) {
          continue;
        }
        SpecMarkDecision d = decided[k];
        Mark m = p.marks.get(k);
        String repl = markReplacement(m, d == SpecMarkDecision.ACCEPT);
        Integer ci = m.commentIndex;
        if (ci != null && !isDecided(decided[ci])) {
          v = recordOutcome(v, p.marks.get(ci).quote, d == SpecMarkDecision.ACCEPT);
        }
        outcomes.add(
            0,
            new SpecMarkOutcome(
                ids.get(k),
                val.path,
                val.field,
                m.line,
                m.kind,
                d,
                val.text.substring(m.start, m.end),
                repl));
        v = replaceMark(v, m, repl, d == SpecMarkDecision.ACCEPT);
      }
      if (!v.equals(val.text)) {
        String written = writable(val.path, val.field, v, refused);
        if (written == null) {
          continue;
        }
        set(val.path, val.field, written);
      }
      applied.addAll(outcomes);
    }
    return new SpecMarkReport(applied, issues, null, refused, skipped);
  }

  private static boolean isDecided(SpecMarkDecision d) {
    return d != null && d != SpecMarkDecision.LEAVE;
  }

  /**
   * Applies one decision per named mark in one write. Refused — nothing changes — when the document
   * is no longer at {@code revision}, or when a decision names a mark that does not exist. Marks
   * not named, and marks decided {@code LEAVE}, stay.
   */
  public SpecMarkReport decideMarks(Map<String, SpecMarkDecision> decisions, String revision) {
    String current = revision();
    if (!revision.equals(current)) {
      throw new SpecReviewAnnotationError(
          "the document changed since revision "
              + revision
              + " (now "
              + current
              + "); list the marks again");
    }
    Map<String, SpecMarkEntry> known = new HashMap<>();
    for (SpecMarkEntry m : listMarks()) {
      known.put(m.id, m);
    }
    for (Map.Entry<String, SpecMarkDecision> e : decisions.entrySet()) {
      SpecMarkEntry m = known.get(e.getKey());
      if (m == null) {
        throw new SpecReviewAnnotationError("no inline mark " + e.getKey() + " in the document");
      }
      if (m.releaseChange && e.getValue() != SpecMarkDecision.LEAVE) {
        throw new SpecReviewAnnotationError(releaseRefusal(e.getKey(), m.changeItems));
      }
    }
    if (changeWriter != null) {
      return decideWithWriter(decisions, changeWriter, null, false);
    }
    return applyMarks((id, m) -> decisions.get(id), null);
  }

  /** A value's accepted proposals, for {@link #decideWithWriter}. */
  private static final class AcceptedAt {
    final String path;
    final String field;
    final Set<String> ids = new HashSet<>();

    AcceptedAt(String path, String field) {
      this.path = path;
      this.field = field;
    }
  }

  /** Whether {@code kind} is a change a reviewer proposes: an insertion, deletion or substitution. */
  private static boolean isChangeKind(SpecMarkKind kind) {
    return kind == SpecMarkKind.INSERTION
        || kind == SpecMarkKind.DELETION
        || kind == SpecMarkKind.SUBSTITUTION;
  }

  /** A value of {@code d}: content (field null), the headline or a form field. */
  private static String getOn(SpecDocument d, String path, String field) {
    String v =
        field == null
            ? d.content(path)
            : field.equals(K_SPEC_HEADLINE_FIELD) ? d.headline(path) : d.formField(path, field);
    return v == null ? "" : v;
  }

  private static void setOn(SpecDocument d, String path, String field, String text) {
    if (field == null) {
      d.setContent(path, text);
    } else if (field.equals(K_SPEC_HEADLINE_FIELD)) {
      d.setHeadline(path, text);
    } else {
      d.setFormField(path, field, text);
    }
  }

  /**
   * {@code decisions} in a release in work (SOM §11.9.3): an accepted change proposal becomes a
   * release change mark through {@code writer}. The proposal is rejected, then its value is written
   * through the writer as it reads with the proposal accepted — every other proposal rejected, the
   * release's own marks accepted — so the writer marks it against the round original, keeps the
   * other proposals and records the section's heading change ids. Every other decision is applied
   * as without a writer.
   */
  private SpecMarkReport decideWithWriter(
      Map<String, SpecMarkDecision> decisions,
      SpecChangeWriter writer,
      String underPath,
      boolean skipReleaseChanges) {
    List<SpecMarkEntry> marks = listMarks();
    Map<String, SpecMarkEntry> byId = new HashMap<>();
    for (SpecMarkEntry m : marks) {
      byId.put(m.id, m);
    }
    Map<String, SpecMarkDecision> plain = new HashMap<>();
    Map<String, AcceptedAt> accepted = new LinkedHashMap<>();
    for (Map.Entry<String, SpecMarkDecision> e : decisions.entrySet()) {
      String id = e.getKey();
      SpecMarkDecision d = e.getValue();
      SpecMarkEntry m = byId.get(id);
      if (d == SpecMarkDecision.ACCEPT && isChangeKind(m.markKind) && !m.releaseChange) {
        String key = m.path + "\u0000" + (m.field == null ? "" : m.field);
        AcceptedAt at = accepted.computeIfAbsent(key, k -> new AcceptedAt(m.path, m.field));
        at.ids.add(id);
        plain.put(id, SpecMarkDecision.REJECT);
      } else {
        plain.put(id, d);
      }
    }
    // What each value reads with its accepted proposals taken, on a scratch copy of the value,
    // before anything changes.
    List<String[]> targets = new ArrayList<>();
    for (AcceptedAt at : accepted.values()) {
      SpecDocument scratch = new SpecDocument();
      setOn(scratch, at.path, at.field, getOn(doc, at.path, at.field));
      List<SpecMarkEntry> own = new ArrayList<>();
      for (SpecMarkEntry m : marks) {
        if (m.path.equals(at.path) && Objects.equals(m.field, at.field)) {
          own.add(m);
        }
      }
      SpecReviewAnnotations local = new SpecReviewAnnotations(scratch);
      List<SpecMarkEntry> localMarks = local.listMarks();
      Map<String, SpecMarkDecision> take = new LinkedHashMap<>();
      for (int k = 0; k < own.size(); k++) {
        take.put(
            localMarks.get(k).id,
            at.ids.contains(own.get(k).id) ? SpecMarkDecision.ACCEPT : SpecMarkDecision.LEAVE);
      }
      local.decideMarks(take, local.revision());
      targets.add(
          new String[] {at.path, at.field, releaseCleanText(getOn(scratch, at.path, at.field))});
    }
    SpecMarkReport report = applyMarks((id, m) -> plain.get(id), underPath, skipReleaseChanges);
    for (String[] t : targets) {
      writer.setValue(t[0], t[1], t[2]);
    }
    Set<String> taken = new HashSet<>();
    for (AcceptedAt at : accepted.values()) {
      taken.addAll(at.ids);
    }
    List<SpecMarkOutcome> applied = new ArrayList<>();
    for (SpecMarkOutcome o : report.applied) {
      applied.add(
          taken.contains(o.id)
              ? new SpecMarkOutcome(
                  o.id,
                  o.path,
                  o.field,
                  o.line,
                  o.markKind,
                  SpecMarkDecision.ACCEPT,
                  o.markup,
                  o.markKind == SpecMarkKind.DELETION ? "" : byId.get(o.id).newText)
              : o);
    }
    return new SpecMarkReport(
        applied, report.malformed, report.conflicts, report.refused, report.skipped);
  }

  /** Accepts every inline mark of the document. */
  public SpecMarkReport acceptAllMarks() {
    return acceptAllMarks(null);
  }

  /**
   * Accepts every inline mark under {@code path} (null: the whole document), except change
   * comments and release change marks, which stay (SOM §11.9.3); the release change marks are
   * reported as skipped. With a {@link #changeWriter} every accepted change proposal becomes a
   * release change mark, as {@link #decideMarks} writes it.
   */
  public SpecMarkReport acceptAllMarks(String path) {
    if (changeWriter == null) {
      return applyMarks(
          (id, m) -> m.quote == null && !m.release ? SpecMarkDecision.ACCEPT : null, path, true);
    }
    Map<String, SpecMarkDecision> decisions = new LinkedHashMap<>();
    for (SpecMarkEntry m : listMarks(path)) {
      if (m.quotedChange == null && !m.releaseChange) {
        decisions.put(m.id, SpecMarkDecision.ACCEPT);
      }
    }
    return decideWithWriter(decisions, changeWriter, path, true);
  }

  /** Rejects every inline mark of the document. */
  public SpecMarkReport rejectAllMarks() {
    return rejectAllMarks(null);
  }

  /**
   * Rejects every inline mark under {@code path} (null: the whole document), except change
   * comments, which stay (SOM §11.9.3).
   */
  public SpecMarkReport rejectAllMarks(String path) {
    return applyMarks(
        (id, m) -> m.quote == null && !m.release ? SpecMarkDecision.REJECT : null, path, true);
  }

  /** A mark found by its id, with its value. */
  private static final class FoundMark {
    final Value value;
    final Parsed parsed;
    final int index;

    FoundMark(Value value, Parsed parsed, int index) {
      this.value = value;
      this.parsed = parsed;
      this.index = index;
    }
  }

  /**
   * The mark {@code M-<n>} {@code markId} with its value, refused when the document is no longer at
   * {@code revision} (when given) or holds no such mark.
   */
  private FoundMark findMark(String markId, String revision) {
    if (revision != null) {
      String current = revision();
      if (!revision.equals(current)) {
        throw new SpecReviewAnnotationError(
            "the document changed since revision "
                + revision
                + " (now "
                + current
                + "); list the marks again");
      }
    }
    int n = 0;
    for (Value v : values()) {
      Parsed p = parse(v.text);
      for (int k = 0; k < p.marks.size(); k++) {
        if (("M-" + (++n)).equals(markId)) {
          return new FoundMark(v, p, k);
        }
      }
    }
    throw new SpecReviewAnnotationError("no inline mark " + markId + " in the document");
  }

  /** {@link #commentChange(String, String, String, String)} without an author or revision. */
  public String commentChange(String markId, String text) {
    return commentChange(markId, text, null, null);
  }

  /**
   * Writes a change comment (SOM §11.9.3) directly after the change mark {@code markId}, its quote
   * written from the mark and {@code text} after it, with an attribution token {@code {@author}}
   * when {@code author} is given (null: none), and returns the new comment's id. Refused — nothing
   * changes — for an unknown id, a stale {@code revision} (null: not checked), a mark that is not a
   * change or already has an attached comment, a change its quote cannot hold, a {@code text} that
   * is empty or holds a mark delimiter or a blank line, and an {@code author} that is not a member
   * id.
   */
  public String commentChange(String markId, String text, String author, String revision) {
    return commentChange(markId, text, author, revision, null);
  }

  /**
   * {@link #commentChange(String, String, String, String)} whose token records the change time
   * {@code at}, else the clock's (SOM §11.9.10); {@code at} may be null.
   */
  public String commentChange(
      String markId, String text, String author, String revision, String at) {
    String time = time(at);
    FoundMark f = findMark(markId, revision);
    Mark m = f.parsed.marks.get(f.index);
    String value = f.value.text;
    if (!isChangeMark(m.kind)) {
      throw new SpecReviewAnnotationError(
          markId + " is a " + m.kind.value + " mark, not a change");
    }
    if (m.commentIndex != null) {
      throw new SpecReviewAnnotationError(markId + " already has a comment; edit it instead");
    }
    String comment = checkInlineComment(text);
    if (author != null && !isReviewMemberId(author)) {
      throw new SpecReviewAnnotationError("\"" + author + "\" is not a member id");
    }
    String d;
    switch (m.kind) {
      case INSERTION:
        d = "++";
        break;
      case DELETION:
        d = "--";
        break;
      default:
        d = "~~";
    }
    String body = m.kind == SpecMarkKind.SUBSTITUTION ? m.text + " ~> " + m.newText : m.text;
    if (body.contains(d + "]") || body.contains("<<}")) {
      throw new SpecReviewAnnotationError(
          markId + " holds \"" + d + "]\" or \"<<}\", which its quote cannot hold");
    }
    String markup =
        "{>> [" + d + " " + body + " " + d + "] " + comment + " <<}"
            + formatAttributionToken(
                author == null ? Collections.emptyList() : Collections.singletonList(author),
                Collections.emptyList(),
                time);
    set(
        f.value.path,
        f.value.field,
        value.substring(0, m.end) + markup + value.substring(m.end));
    return "M-" + (Integer.parseInt(markId.substring(2)) + 1);
  }

  /** {@link #editMarkComment(String, String, String)} without a revision check. */
  public void editMarkComment(String markId, String text) {
    editMarkComment(markId, text, null);
  }

  /**
   * Replaces the comment of the comment mark, change comment or commented highlight {@code markId}
   * with {@code text} (SOM §11.9.3). A change comment keeps its quote as written, and the
   * attribution token stays. Refused — nothing changes — for an unknown id, a stale {@code
   * revision} (null: not checked), a mark that holds no comment, and a {@code text} that is empty
   * or holds a mark delimiter or a blank line.
   */
  public void editMarkComment(String markId, String text, String revision) {
    editMarkComment(markId, text, revision, null);
  }

  /**
   * {@link #editMarkComment(String, String, String)} whose token's change time becomes {@code at},
   * else the clock's (SOM §11.9.10); authors and votes stay. {@code at} may be null.
   */
  public void editMarkComment(String markId, String text, String revision, String at) {
    String time = time(at);
    FoundMark f = findMark(markId, revision);
    Mark m = f.parsed.marks.get(f.index);
    String value = f.value.text;
    String comment = checkInlineComment(text);
    String markup;
    if (m.kind == SpecMarkKind.COMMENT) {
      Quote q = m.quote;
      int open = m.start + 3;
      markup =
          q == null
              ? "{>> " + comment + " <<}"
              : "{>> " + trimLeft(value.substring(open, q.end)) + " " + comment + " <<}";
    } else if (m.kind == SpecMarkKind.HIGHLIGHT && m.comment != null) {
      markup = "{== " + m.text + " ==}{>> " + comment + " <<}";
    } else {
      throw new SpecReviewAnnotationError(markId + " holds no comment");
    }
    String token = formatAttributionToken(m.authors, m.votes, time);
    set(
        f.value.path,
        f.value.field,
        value.substring(0, m.start) + markup + token + value.substring(m.end));
  }

  /**
   * Removes every annotation and writes the result back: every inline mark accepted, every
   * conflict's decision applied (SOM §11.9.8), every comment, question and conflict block removed.
   * Malformed marks stay and are reported. Refused — nothing changes — while a conflict is open,
   * unresolved ({@code open:}), malformed, or decided for a letter it has no alternative for.
   */
  public SpecMarkReport removeAllAnnotations() {
    if (changeWriter != null) {
      return removeAllInRelease(changeWriter);
    }
    List<DecidedConflict> decided = decidedConflicts();
    SpecMarkReport marks = applyMarks((id, m) -> SpecMarkDecision.ACCEPT, null);
    List<SpecConflictOutcome> outcomes = new ArrayList<>();
    List<SpecMarkRefusal> refused = new ArrayList<>(marks.refused);
    Set<String> refusedPaths = new HashSet<>();
    for (SpecMarkRefusal r : refused) {
      refusedPaths.add(r.path);
    }
    for (Value val : values()) {
      if (val.field == null && refusedPaths.contains(val.path)) {
        continue;
      }
      String v = val.text;
      List<DecidedConflict> here = new ArrayList<>();
      for (DecidedConflict d : decided) {
        if (d.path.equals(val.path) && Objects.equals(d.field, val.field)) {
          here.add(d);
        }
      }
      if (!here.isEmpty()) {
        v = applyConflicts(val.path, val.field, v, here, outcomes);
      }
      while (true) {
        Parsed p = parse(v);
        if (p.blocks.isEmpty()) {
          break;
        }
        Block b = p.blocks.get(p.blocks.size() - 1);
        v = removeLines(v, b.start, b.end);
      }
      if (!v.equals(val.text)) {
        String written = writable(val.path, val.field, v, refused);
        if (written != null) {
          set(val.path, val.field, written);
        }
      }
    }
    List<SpecConflictOutcome> kept = new ArrayList<>();
    for (SpecConflictOutcome o : outcomes) {
      boolean dropped = false;
      if (o.field == null) {
        for (SpecMarkRefusal r : refused) {
          dropped |= r.path.equals(o.path);
        }
      }
      if (!dropped) {
        kept.add(o);
      }
    }
    return new SpecMarkReport(marks.applied, marks.malformed, kept, refused);
  }

  /**
   * Every conflict block of the document with the line it opens on, in document order — or the
   * refusal of {@code removeAllAnnotations} when one of them cannot be applied.
   */
  private List<DecidedConflict> decidedConflicts() {
    List<DecidedConflict> out = new ArrayList<>();
    for (Value val : values()) {
      Parsed p = parse(val.text);
      int index = 0;
      for (Block b : p.blocks) {
        if (b.kind != SpecReviewAnnotationKind.CONFLICT) {
          continue;
        }
        Conflict c = b.conflict;
        String where =
            val.path + (val.field == null ? "" : " / " + val.field) + ", line " + b.start;
        if (c.id == null || c.base == null || c.alternatives.isEmpty()) {
          throw new SpecReviewAnnotationError(
              where + ": a malformed conflict block cannot be applied");
        }
        if (c.decision.isEmpty() || isUnresolved(c.decision)) {
          throw new SpecReviewAnnotationError(
              where
                  + ": conflict "
                  + c.id
                  + " is "
                  + (c.decision.isEmpty() ? "open" : "unresolved")
                  + "; decide it before removing the annotations");
        }
        String letter = decisionLetter(c.decision);
        if (letter != null && !letter.equals("base") && !hasAlternative(c, letter)) {
          throw new SpecReviewAnnotationError(
              where + ": conflict " + c.id + " has no alternative (" + letter + ")");
        }
        out.add(new DecidedConflict(val.path, val.field, index++, c.id, b.start, c.decision));
      }
    }
    return out;
  }

  private static boolean hasAlternative(Conflict c, String letter) {
    for (SpecConflictAlternative a : c.alternatives) {
      if (a.letter.equals(letter)) {
        return true;
      }
    }
    return false;
  }

  /**
   * Applies the decided conflicts of one value (marks already accepted), from the last block up so
   * earlier line numbers stay valid, and records each. Where the chosen text goes follows the
   * conflict's text (SOM §11.9.8, "Applying"): a form field, another value, this value's text
   * paragraphs, or — the default — the text paragraph directly before the block.
   */
  private String applyConflicts(
      String path,
      String field,
      String value,
      List<DecidedConflict> decided,
      List<SpecConflictOutcome> outcomes) {
    String v = value;
    List<SpecConflictOutcome> recorded = new ArrayList<>();
    List<Block> conflicts = new ArrayList<>();
    for (Block b : parse(v).blocks) {
      if (b.kind == SpecReviewAnnotationKind.CONFLICT) {
        conflicts.add(b);
      }
    }
    for (int k = conflicts.size() - 1; k >= 0; k--) {
      DecidedConflict d = null;
      for (DecidedConflict x : decided) {
        if (x.index == k) {
          d = x;
          break;
        }
      }
      Conflict c = conflicts.get(k).conflict;
      String result = chosenText(c);
      recorded.add(0, new SpecConflictOutcome(d.id, path, field, d.line, d.decision, result));
      v = applyConflict(path, field, v, c, result);
    }
    outcomes.addAll(recorded);
    return v;
  }

  private static final Pattern FIELD_TARGET = Pattern.compile("(\\S+) (\\S+)");
  private static final Pattern VALUE_TARGET = Pattern.compile("[^\\s,]+/[^\\s,]+");

  /**
   * {@link #removeAllAnnotations} in a release in work: the release change marks stay, every other
   * mark is accepted — a change proposal as a release change mark through {@code writer} — and
   * every comment and question block is removed. A conflict block is refused, nothing removed.
   */
  private SpecMarkReport removeAllInRelease(SpecChangeWriter writer) {
    List<String> conflicts = new ArrayList<>();
    for (SpecReviewAnnotation a : list()) {
      if (a.kind == SpecReviewAnnotationKind.CONFLICT) {
        conflicts.add(a.id != null ? a.id : a.path);
      }
    }
    if (!conflicts.isEmpty()) {
      throw new SpecReviewAnnotationError(
          "the document holds conflict blocks ("
              + String.join(", ", conflicts)
              + "): in a release in work a decided conflict is not applied by removing the"
              + " annotations; write the decided text and remove the block");
    }
    Map<String, SpecMarkDecision> decisions = new LinkedHashMap<>();
    for (SpecMarkEntry m : listMarks()) {
      if (!m.releaseChange) {
        decisions.put(m.id, SpecMarkDecision.ACCEPT);
      }
    }
    SpecMarkReport marks = decideWithWriter(decisions, writer, null, false);
    List<SpecMarkRefusal> refused = new ArrayList<>(marks.refused);
    for (Value val : values()) {
      String v = removeAnnotationBlocksText(val.text);
      if (!v.equals(val.text)) {
        String written = writable(val.path, val.field, v, refused);
        if (written != null) {
          set(val.path, val.field, written);
        }
      }
    }
    return new SpecMarkReport(marks.applied, marks.malformed, new ArrayList<>(), refused);
  }

  private String applyConflict(String path, String field, String value, Conflict c, String result) {
    if (STRUCTURAL_TOPICS.contains(c.topic)) {
      return value;
    }
    Matcher target = FIELD_TARGET.matcher(c.text);
    // A heading's markers (a three-way merge's `Value changed`): the chosen codeSpec or units goes
    // to the heading.
    if (target.matches() && target.group(2).equals("codeSpec")) {
      doc.setCodeSpec(target.group(1), result);
      return value;
    }
    if (target.matches() && target.group(2).equals("units")) {
      doc.setUnits(target.group(1), result);
      return value;
    }
    if (target.matches() && doc.formField(target.group(1), target.group(2)) != null) {
      doc.setFormField(target.group(1), target.group(2), result);
      return value;
    }
    if (field == null && c.text.equals(path)) {
      return replaceTextRun(value, c.block, result);
    }
    if (VALUE_TARGET.matcher(c.text).matches() && !c.text.equals(path)) {
      doc.setContent(c.text, result);
      return value;
    }
    return replaceParagraphBefore(value, c.block, result);
  }

  /**
   * Writes {@code text} at {@code path} / {@code field} (null for content) as a marked change
   * against the value there now (SOM §11.9.3). A value that already holds change marks is compared
   * from its original — every mark rejected — so a second edit of the same passage updates its mark
   * instead of nesting one.
   */
  public SpecMarkedChange setMarked(String path, String field, String text) {
    return setMarked(path, field, text, null, null);
  }

  /**
   * {@link #setMarked(String, String, String)} with every change mark carrying a token (SOM
   * §11.9.10): an unchanged mark keeps its own, a new one gets {@code author} and {@code at} (else
   * the clock's time). {@code author} and {@code at} may be null.
   */
  public SpecMarkedChange setMarked(
      String path, String field, String text, String author, String at) {
    if (changeWriter != null) {
      SpecChangeMarkedText r = changeWriter.setValue(path, field, text);
      return new SpecMarkedChange(r.text, r.exact);
    }
    checkAuthor(author);
    String time = time(at);
    String current = get(path, field);
    String base = acceptReleaseChangesText(current);
    // A Markdown value is marked in its canonical form: a reformatting is no change mark (SOM
    // §11.3, *Markdown inside a value*).
    boolean canonical = base.equals(current) && isMarkdown(path, field);
    String from = canonical ? SpecValueMarkdown.specNormalizeValueMarkdown(base) : base;
    SpecMarkedChange result =
        markKeepingChangeComments(from, canonical ? SpecValueMarkdown.specNormalizeValueMarkdown(text) : text);
    SpecMarkedChange stamped =
        new SpecMarkedChange(
            keepReleaseChanges(
                path, field, current, base, stampMarks(from, result.text, author, time)),
            result.exact);
    set(path, field, stamped.text);
    return stamped;
  }

  /**
   * {@code proposed}, marks written against {@code base} ({@code current} with its release change
   * marks accepted), carried onto {@code current} so that its release change marks stay as they
   * are (SOM §11.9.3). Refused when a proposal touches one.
   */
  private static String keepReleaseChanges(
      String path, String field, String current, String base, String proposed) {
    if (base.equals(current)) {
      return proposed;
    }
    String kept = transplantEdits(base, proposed, current);
    if (kept == null) {
      throw new SpecReviewAnnotationError(
          "the change at "
              + path
              + (field == null ? "" : " / " + field)
              + " touches a release change mark; a proposal stays a separate mark beside it (SOM"
              + " §11.9.3)");
    }
    return kept;
  }

  private static void checkAuthor(String author) {
    if (author != null && !isReviewMemberId(author)) {
      throw new SpecReviewAnnotationError(
          "\"" + author + "\" is not a member id (lowercase letters, digits and _)");
    }
  }

  /**
   * Marks the value at {@code path} / {@code field} (null for content) as a change against {@code
   * earlier}, an earlier version of it.
   */
  public SpecMarkedChange markAgainst(String path, String field, String earlier) {
    return markAgainst(path, field, earlier, null, null);
  }

  /**
   * {@link #markAgainst(String, String, String)} with its change marks stamped as {@link
   * #setMarked(String, String, String, String, String)} stamps them.
   */
  public SpecMarkedChange markAgainst(
      String path, String field, String earlier, String author, String at) {
    if (changeWriter != null) {
      SpecChangeMarkedText r = changeWriter.markAgainst(path, field, earlier);
      return new SpecMarkedChange(r.text, r.exact);
    }
    checkAuthor(author);
    String time = time(at);
    String current = get(path, field);
    String base = acceptReleaseChangesText(current);
    boolean canonical = base.equals(current) && isMarkdown(path, field);
    String from = canonical ? SpecValueMarkdown.specNormalizeValueMarkdown(base) : base;
    SpecMarkedChange result =
        markChangeText(canonical ? SpecValueMarkdown.specNormalizeValueMarkdown(earlier) : earlier, from);
    SpecMarkedChange stamped =
        new SpecMarkedChange(
            keepReleaseChanges(
                path, field, current, base, stampMarks(from, result.text, author, time)),
            result.exact);
    set(path, field, stamped.text);
    return stamped;
  }

  /**
   * The paragraphs of the value at {@code path} / {@code field} (null for the content), in order —
   * the units {@code afterParagraph} of {@link #insertComment} and {@code insertQuestion} counts.
   *
   * @throws SpecReviewAnnotationError when the document holds no such value
   */
  public List<SpecParagraph> paragraphs(String path, String field) {
    String value = field == null ? doc.content(path) : doc.formField(path, field);
    if (value == null) {
      throw new SpecReviewAnnotationError(
          "no value at " + path + (field == null ? "" : " / " + field));
    }
    Parsed p = parse(value);
    List<int[]> paras = paragraphs(p.lines, p.code);
    List<SpecParagraph> out = new ArrayList<>();
    for (int i = 0; i < paras.size(); i++) {
      int s = paras.get(i)[0];
      int e = paras.get(i)[1];
      String annotation = null;
      for (Block b : p.blocks) {
        if (b.start == s) {
          annotation = b.kind.value;
          break;
        }
      }
      out.add(new SpecParagraph(i, s, e, String.join("\n", p.lines.subList(s, e + 1)), annotation));
    }
    return out;
  }

  /** The paragraphs of the content value at {@code path}. */
  public List<SpecParagraph> paragraphs(String path) {
    return paragraphs(path, null);
  }

  /**
   * A copy of the document without any annotation, for reading. The document
   * is unchanged.
   *
   * <p>The strip of SOM §11.10 with {@code drop: [comments]} ({@link
   * SpecDocumentStrip#strip}): every value is stripped, headlines included.
   */
  public SpecDocument stripped() {
    Set<String> drop = new HashSet<>(Arrays.asList("comments"));
    return SpecDocumentStrip.strip(doc, new SpecStripOptions(drop, null, null, false, false))
        .document;
  }

  private static int paragraphLastLine(String value, int afterParagraph) {
    if (afterParagraph < 0) {
      return -1;
    }
    List<String> lines = splitLines(value);
    List<int[]> paras = paragraphs(lines, codeLines(lines));
    if (value.isEmpty() || afterParagraph >= paras.size()) {
      throw new SpecReviewAnnotationError(
          "the value has "
              + (value.isEmpty() ? 0 : paras.size())
              + " paragraph(s); there is no paragraph "
              + afterParagraph);
    }
    return paras.get(afterParagraph)[1];
  }

  private static final class FoundComment {
    final Value value;
    final Comment comment;

    FoundComment(Value value, Comment comment) {
      this.value = value;
      this.comment = comment;
    }
  }

  private static final class FoundQuestion {
    final Value value;
    final Block block;
    final Question question;

    FoundQuestion(Value value, Block block, Question question) {
      this.value = value;
      this.block = block;
      this.question = question;
    }
  }

  private FoundComment findComment(String id) {
    for (Value v : values()) {
      for (Comment c : parse(v.text).comments) {
        if (id.equals(c.id)) {
          return new FoundComment(v, c);
        }
      }
    }
    throw new SpecReviewAnnotationError("no comment " + id + " in the document");
  }

  private FoundQuestion findQuestion(String id) {
    for (Value v : values()) {
      Parsed p = parse(v.text);
      for (Block b : p.blocks) {
        for (Question q : b.questions) {
          if (q.id.equals(id)) {
            return new FoundQuestion(v, b, q);
          }
        }
      }
    }
    throw new SpecReviewAnnotationError("no question " + id + " in the document");
  }

  /** The instance-tier findings on annotations (SOM §11.9.5), ordered by path. */
  public List<SpecValidationError> validate() {
    List<SpecValidationError> errors = new ArrayList<>();
    Set<String> seen = new HashSet<>();
    for (Value v : values()) {
      Parsed p = parse(v.text);
      String where = v.field == null ? v.path : v.path + " / " + v.field;
      for (String m : p.malformed) {
        errors.add(
            new SpecValidationError(
                v.path, SpecValidationCode.ANNOTATION_MALFORMED, where + ", " + m));
      }
      for (Object[] t : p.tokenIssues) {
        errors.add(
            new SpecValidationError(v.path, (SpecValidationCode) t[0], where + ", " + t[1]));
      }
      if (v.field != null) {
        for (Block b : p.blocks) {
          errors.add(
              new SpecValidationError(
                  v.path,
                  SpecValidationCode.ANNOTATION_MISPLACED,
                  where
                      + ", line "
                      + b.start
                      + ": a "
                      + b.kind.value
                      + " block sits in a form field value; it belongs in the form's preamble,"
                      + " above the first field (SOM §11.9.4)"));
        }
      }
      List<String> ids = new ArrayList<>();
      for (Comment c : p.comments) {
        if (c.id != null) {
          ids.add(c.id);
        }
      }
      for (Block b : p.blocks) {
        for (Question q : b.questions) {
          ids.add(q.id);
        }
        if (b.conflict != null && b.conflict.id != null) {
          ids.add(b.conflict.id);
        }
      }
      for (String id : ids) {
        if (!seen.add(id)) {
          errors.add(
              new SpecValidationError(
                  v.path,
                  SpecValidationCode.DUPLICATE_ANNOTATION_ID,
                  where + ": " + id + " is used more than once in the document"));
        }
      }
    }
    // List.sort is stable: equal paths keep their finding order.
    errors.sort(Comparator.comparing((SpecValidationError e) -> e.path));
    return errors;
  }

  // -------------------------------------------------------------------------
  // Writing changes as inline marks (SOM §11.9.3, annot5).
  // -------------------------------------------------------------------------

  /**
   * One token of a value: a run of whitespace, a word (a run of non-whitespace with inline code
   * spans kept whole) or a fenced code block (its lines). With punctuation split, each punctuation
   * mark at a word's start or end is a token of its own.
   */
  private static final class Tok {
    final String text;
    final boolean space;

    Tok(String text, boolean space) {
      this.text = text;
      this.space = space;
    }
  }

  /** One diff op: 0 keep, 1 delete (old), 2 insert (new). */
  private static final class Op {
    final int kind;
    final Tok tok;

    Op(int kind, Tok tok) {
      this.kind = kind;
      this.tok = tok;
    }
  }

  /** Space, tab or newline. */
  private static boolean isMarkWs(char c) {
    return c == ' ' || c == '\t' || c == '\n';
  }

  private static void addTok(List<Tok> out, String t, boolean space) {
    if (t.isEmpty()) {
      return;
    }
    if (space && !out.isEmpty() && out.get(out.size() - 1).space) {
      out.set(out.size() - 1, new Tok(out.get(out.size() - 1).text + t, true));
    } else {
      out.add(new Tok(t, space));
    }
  }

  /**
   * The punctuation a word's ends are split at when {@link #tokens(String, boolean)} splits
   * punctuation (never a mark delimiter, an emphasis marker or a backtick).
   */
  private static boolean isEdgePunct(char c) {
    return ".,;:!?()[]\"'\u00ab\u00bb\u2026".indexOf(c) >= 0;
  }

  private static void addWords(List<Tok> out, String s, boolean splitPunct) {
    int i = 0;
    int len = s.length();
    while (i < len) {
      if (isMarkWs(s.charAt(i))) {
        int st = i;
        while (i < len && isMarkWs(s.charAt(i))) {
          i++;
        }
        addTok(out, s.substring(st, i), true);
        continue;
      }
      int st = i;
      while (i < len && !isMarkWs(s.charAt(i))) {
        if (s.charAt(i) == '`') {
          int n = 0;
          while (i + n < len && s.charAt(i + n) == '`') {
            n++;
          }
          // The matching run of exactly n backticks ends the span.
          int j = i + n;
          int close = -1;
          while (j < len) {
            if (s.charAt(j) == '`') {
              int m = 0;
              while (j + m < len && s.charAt(j + m) == '`') {
                m++;
              }
              if (m == n) {
                close = j;
                break;
              }
              j += m;
            } else {
              j++;
            }
          }
          i = close < 0 ? i + n : close + n;
          continue;
        }
        i++;
      }
      String w = s.substring(st, i);
      if (!splitPunct || w.indexOf('`') >= 0) {
        addTok(out, w, false);
        continue;
      }
      int a = 0;
      int b = w.length();
      while (a < b && isEdgePunct(w.charAt(a))) {
        a++;
      }
      while (b > a && isEdgePunct(w.charAt(b - 1))) {
        b--;
      }
      // Each punctuation mark is a token, so `).` still keeps its `.`.
      for (int q = 0; q < a; q++) {
        addTok(out, w.substring(q, q + 1), false);
      }
      addTok(out, w.substring(a, b), false);
      for (int q = b; q < w.length(); q++) {
        addTok(out, w.substring(q, q + 1), false);
      }
    }
  }

  private static List<Tok> tokens(String value) {
    return tokens(value, false);
  }

  private static List<Tok> tokens(String value, boolean splitPunct) {
    List<Tok> out = new ArrayList<>();
    List<String> lines = splitLines(value);
    boolean[] code = codeLines(lines);
    int k = 0;
    while (k < lines.size()) {
      if (k > 0) {
        addTok(out, "\n", true);
      }
      int st = k;
      boolean isCode = code[k];
      while (k + 1 < lines.size() && code[k + 1] == isCode) {
        k++;
      }
      String run = String.join("\n", lines.subList(st, k + 1));
      if (isCode) {
        addTok(out, run, false);
      } else {
        addWords(out, run, splitPunct);
      }
      k++;
    }
    return out;
  }

  /** The diff of two token lists. LCS over token text; ties prefer the deletion. */
  private static List<Op> diff(List<Tok> a, List<Tok> b) {
    int n = a.size();
    int m = b.size();
    int[][] l = new int[n + 1][m + 1];
    for (int i = n - 1; i >= 0; i--) {
      for (int j = m - 1; j >= 0; j--) {
        l[i][j] =
            a.get(i).text.equals(b.get(j).text)
                ? l[i + 1][j + 1] + 1
                : (l[i + 1][j] >= l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
      }
    }
    List<Op> ops = new ArrayList<>();
    int i = 0;
    int j = 0;
    while (i < n || j < m) {
      if (i < n && j < m && a.get(i).text.equals(b.get(j).text)) {
        ops.add(new Op(0, a.get(i)));
        i++;
        j++;
      } else if (j >= m || (i < n && l[i + 1][j] >= l[i][j + 1])) {
        ops.add(new Op(1, a.get(i)));
        i++;
      } else {
        ops.add(new Op(2, b.get(j)));
        j++;
      }
    }
    return ops;
  }

  /** {@code s} with its leading and trailing spaces, tabs and newlines removed. */
  private static String trimMarkWs(String s) {
    int a = 0;
    int b = s.length();
    while (a < b && isMarkWs(s.charAt(a))) {
      a++;
    }
    while (b > a && isMarkWs(s.charAt(b - 1))) {
      b--;
    }
    return s.substring(a, b);
  }

  private static String trimLeft(String s) {
    int a = 0;
    while (a < s.length() && isWs(s.charAt(a))) {
      a++;
    }
    return s.substring(a);
  }

  private static String leadWs(String x) {
    return x.substring(0, x.length() - trimLeft(x).length());
  }

  private static String trailWs(String x) {
    return x.substring(trimRight(x).length());
  }

  /** The markup for one region whose old text is {@code o} and new text is {@code n}. */
  private static String markup(String o, String n) {
    if (o.isEmpty()) {
      return "{++ " + n + " ++}";
    }
    if (n.isEmpty()) {
      return "{-- " + o + " --}";
    }
    return "{~~ " + o + " ~> " + n + " ~~}";
  }

  /**
   * The marked emission for the region [r0, r1) of {@code ops}, with the old and the new text
   * around it, or null when no mark round-trips there.
   */
  private static String emitRegion(
      List<Op> ops,
      int r0,
      int r1,
      String oldBefore,
      String newBefore,
      String oldAfter,
      String newAfter) {
    StringBuilder o = new StringBuilder();
    StringBuilder n = new StringBuilder();
    for (int k = r0; k < r1; k++) {
      Op op = ops.get(k);
      if (op.kind != 2) {
        o.append(op.tok.text);
      }
      if (op.kind != 1) {
        n.append(op.tok.text);
      }
    }
    String os = o.toString();
    String ns = n.toString();
    // Whitespace the two sides share at the edges stays outside the mark.
    int lead = 0;
    while (lead < os.length()
        && lead < ns.length()
        && os.charAt(lead) == ns.charAt(lead)
        && isMarkWs(os.charAt(lead))) {
      lead++;
    }
    int trail = 0;
    while (trail < os.length() - lead
        && trail < ns.length() - lead
        && os.charAt(os.length() - 1 - trail) == ns.charAt(ns.length() - 1 - trail)
        && isMarkWs(os.charAt(os.length() - 1 - trail))) {
      trail++;
    }
    String oi = os.substring(lead, os.length() - trail);
    String ni = ns.substring(lead, ns.length() - trail);
    // The mark's content is trimmed when read, so it must already be trimmed; the whitespace still
    // differing is placed outside, and the tidy rules then have to restore the other side.
    String ot = trimMarkWs(oi);
    String nt = trimMarkWs(ni);
    if (ot.isEmpty() && nt.isEmpty()) {
      return null;
    }
    String pre = os.substring(0, lead);
    String post = os.substring(os.length() - trail);
    String mk = markup(ot, nt);
    String[][] candidates = {
      {leadWs(ni), trailWs(ni)},
      {leadWs(oi), trailWs(oi)},
      {"", ""},
      {leadWs(ni), ""},
      {"", trailWs(ni)},
    };
    for (String[] c : candidates) {
      String emission = pre + c[0] + mk + c[1] + post;
      String acc = applyInlineMarksText(newBefore + emission + newAfter, true);
      String rej = applyInlineMarksText(oldBefore + emission + oldAfter, false);
      if (acc.equals(newBefore + ns + newAfter) && rej.equals(oldBefore + os + oldAfter)) {
        return emission;
      }
    }
    return null;
  }

  private static String side(List<Op> ops, int from, int to, int skip) {
    StringBuilder b = new StringBuilder();
    for (int q = from; q < to; q++) {
      if (ops.get(q).kind != skip) {
        b.append(ops.get(q).tok.text);
      }
    }
    return b.toString();
  }

  /**
   * Marks the token-level differences of {@code o} → {@code n}, where the text before them is
   * {@code ob} (old) / {@code nb} (new) and after them {@code oa} / {@code na}. Null when the marks
   * do not round-trip. {@code splitPunct} splits a word's punctuation off (see {@link
   * #tokens(String, boolean)}).
   */
  private static String markTokens(
      String o, String n, String ob, String nb, String oa, String na, boolean splitPunct) {
    List<Tok> a = tokens(o, splitPunct);
    List<Tok> b = tokens(n, splitPunct);
    String forward = markOps(diff(a, b), o, n, ob, nb, oa, na);
    if (forward != null || !splitPunct) {
      return forward;
    }
    // Split punctuation repeats: `)` against ` (see))` keeps the first `)` and cuts the insertion
    // around it, where keeping the last marks it whole.
    List<Tok> ar = new ArrayList<>(a);
    Collections.reverse(ar);
    List<Tok> br = new ArrayList<>(b);
    Collections.reverse(br);
    List<Op> fromEnd = diff(ar, br);
    Collections.reverse(fromEnd);
    return markOps(fromEnd, o, n, ob, nb, oa, na);
  }

  /** {@link #markTokens} for one alignment {@code ops} of {@code o} → {@code n}. */
  private static String markOps(
      List<Op> ops, String o, String n, String ob, String nb, String oa, String na) {
    int end = ops.size();
    List<int[]> runs = new ArrayList<>();
    int k = 0;
    while (k < end) {
      if (ops.get(k).kind == 0) {
        k++;
        continue;
      }
      int s = k;
      while (k < end && ops.get(k).kind != 0) {
        k++;
      }
      runs.add(new int[] {s, k});
    }
    // Changes separated by at most two unchanged words are one mark.
    List<int[]> merged = new ArrayList<>();
    for (int[] r : runs) {
      if (!merged.isEmpty()) {
        int[] last = merged.get(merged.size() - 1);
        int words = 0;
        for (int q = last[1]; q < r[0]; q++) {
          if (!ops.get(q).tok.space) {
            words++;
          }
        }
        if (words <= 2) {
          merged.set(merged.size() - 1, new int[] {last[0], r[1]});
          continue;
        }
      }
      merged.add(r);
    }
    runs = merged;

    // Left to right; a region that does not round-trip grows by one token on each side and is
    // tried again.
    StringBuilder out = new StringBuilder();
    int pos = 0;
    for (int ri = 0; ri < runs.size(); ri++) {
      int r0 = runs.get(ri)[0];
      int r1 = runs.get(ri)[1];
      if (r0 < pos) {
        r0 = pos;
      }
      String emission;
      while (true) {
        emission =
            emitRegion(
                ops,
                r0,
                r1,
                ob + side(ops, 0, r0, 2),
                nb + side(ops, 0, r0, 1),
                side(ops, r1, end, 2) + oa,
                side(ops, r1, end, 1) + na);
        if (emission != null || (r0 <= pos && r1 >= end)) {
          break;
        }
        if (r0 > pos) {
          r0--;
        }
        if (r1 < end) {
          r1++;
        }
      }
      if (emission == null) {
        return null;
      }
      out.append(side(ops, pos, r0, 1)).append(emission);
      pos = r1;
      while (ri + 1 < runs.size() && runs.get(ri + 1)[1] <= pos) {
        ri++;
      }
    }
    out.append(side(ops, pos, end, 1));
    String text = out.toString();
    if (!applyInlineMarksText(nb + text + na, true).equals(nb + n + na)
        || !applyInlineMarksText(ob + text + oa, false).equals(ob + o + oa)) {
      return null;
    }
    return text;
  }

  /**
   * A whole line marked as inserted ({@code ++}) or deleted ({@code --}): its indentation stays
   * outside the mark; a blank line stays blank.
   */
  private static String lineMark(String line, String d) {
    String body = trimLeft(line);
    if (trim(body).isEmpty()) {
      return line;
    }
    String indent = line.substring(0, line.length() - body.length());
    return indent + "{" + d + " " + trimRight(body) + " " + d + "}";
  }

  private static List<String> nonBlank(List<String> ls) {
    List<String> out = new ArrayList<>();
    for (String l : ls) {
      if (!trim(l).isEmpty()) {
        out.add(l);
      }
    }
    return out;
  }

  private static List<String> concat(List<String> a, List<String> b) {
    List<String> out = new ArrayList<>(a);
    out.addAll(b);
    return out;
  }

  private static List<String> concat(List<String> a, List<String> b, List<String> c) {
    List<String> out = concat(a, b);
    out.addAll(c);
    return out;
  }

  /**
   * {@code newValue} with its differences from {@code oldValue} marked, so that accepting every mark
   * gives exactly {@code newValue} and rejecting every mark exactly {@code oldValue} (SOM §11.9.3).
   * The diff runs by line, then by word inside a changed run of lines; changes separated by at
   * most two unchanged words are one mark, and nothing inside code is marked. Words are kept whole;
   * only when no mark of whole words round-trips is a word's punctuation split off ({@code . Next}
   * → {@code  only. Next} marks {@code  {++ only ++}. Next}), before a changed line is marked whole.
   */
  public static SpecMarkedChange markChangeText(String oldValue, String newValue) {
    return markChangeText(oldValue, newValue, null, null);
  }

  /**
   * {@link #markChangeText(String, String)} for a stretch of a line: {@code before} and {@code
   * after}, when given, are the text of the line around the stretch; {@code oldValue} and {@code
   * newValue} are then that stretch, the same {@code before} and {@code after} standing on both
   * sides (they may hold marks of their own). The stretch's marks are checked in its line —
   * accepting every mark of {@code before + marked + after} gives the line with {@code newValue},
   * rejecting every mark the line with {@code oldValue} — and a stretch is never marked with
   * whole-line marks: when no inline mark round-trips, the whole stretch is one substitution and
   * the result is not {@link SpecMarkedChange#exact}. With both {@code null} or empty it is the
   * two-argument form.
   */
  public static SpecMarkedChange markChangeText(
      String oldValue, String newValue, String before, String after) {
    if (oldValue.equals(newValue)) {
      return new SpecMarkedChange(newValue, true);
    }
    // A stretch with no text around it is a whole line: its line is marked as a value's is.
    String bf = before == null ? "" : before;
    String af = after == null ? "" : after;
    if (!bf.isEmpty() || !af.isEmpty()) {
      return markStretch(oldValue, newValue, bf, af);
    }
    List<String> ol = splitLines(oldValue);
    List<String> nl = splitLines(newValue);
    boolean[] oc = codeLines(ol);
    boolean[] nc = codeLines(nl);
    List<Tok> ot = new ArrayList<>();
    for (String l : ol) {
      ot.add(new Tok(l, false));
    }
    List<Tok> nt = new ArrayList<>();
    for (String l : nl) {
      nt.add(new Tok(l, false));
    }
    List<Op> lops = diff(ot, nt);
    List<String> out = new ArrayList<>();
    boolean exact = true;
    int oi = 0;
    int ni = 0;
    int k = 0;
    while (k < lops.size()) {
      if (lops.get(k).kind == 0) {
        out.add(nl.get(ni));
        oi++;
        ni++;
        k++;
        continue;
      }
      int d0 = oi;
      int n0 = ni;
      while (k < lops.size() && lops.get(k).kind != 0) {
        if (lops.get(k).kind == 1) {
          oi++;
        } else {
          ni++;
        }
        k++;
      }
      List<String> del = ol.subList(d0, oi);
      List<String> ins = nl.subList(n0, ni);
      List<String> ob = ol.subList(0, d0);
      List<String> oa = ol.subList(oi, ol.size());
      List<String> nb = nl.subList(0, n0);
      List<String> na = nl.subList(ni, nl.size());
      List<String> emitted = null;
      boolean inCode = false;
      for (int q = d0; q < oi; q++) {
        inCode |= oc[q];
      }
      for (int q = n0; q < ni; q++) {
        inCode |= nc[q];
      }
      if (!inCode) {
        List<List<String>> candidates = new ArrayList<>();
        if (!del.isEmpty() && !ins.isEmpty()) {
          String jd = String.join("\n", del);
          String ji = String.join("\n", ins);
          String job = ob.isEmpty() ? "" : String.join("\n", ob) + "\n";
          String jnb = nb.isEmpty() ? "" : String.join("\n", nb) + "\n";
          String joa = oa.isEmpty() ? "" : "\n" + String.join("\n", oa);
          String jna = na.isEmpty() ? "" : "\n" + String.join("\n", na);
          // Whole words first, so every change they mark keeps its marks.
          String t = markTokens(jd, ji, job, jnb, joa, jna, false);
          if (t == null) {
            t = markTokens(jd, ji, job, jnb, joa, jna, true);
          }
          if (t != null) {
            candidates.add(splitLines(t));
          }
        }
        List<String> dm = new ArrayList<>();
        for (String l : del) {
          dm.add(lineMark(l, "--"));
        }
        List<String> im = new ArrayList<>();
        for (String l : ins) {
          im.add(lineMark(l, "++"));
        }
        candidates.add(concat(dm, im));
        candidates.add(concat(nonBlank(dm), im));
        candidates.add(concat(dm, nonBlank(im)));
        candidates.add(concat(nonBlank(dm), nonBlank(im)));
        for (List<String> e : candidates) {
          if (applyInlineMarksText(String.join("\n", concat(nb, e, na)), true).equals(newValue)
              && applyInlineMarksText(String.join("\n", concat(ob, e, oa)), false)
                  .equals(oldValue)) {
            emitted = e;
            break;
          }
        }
      }
      if (emitted == null) {
        exact = false;
        out.addAll(ins);
      } else {
        out.addAll(emitted);
      }
    }
    String text = String.join("\n", out);
    if (exact
        && (!applyInlineMarksText(text, true).equals(newValue)
            || !applyInlineMarksText(text, false).equals(oldValue))) {
      SpecMarkedChange w = whitespaceSideChange(oldValue, newValue);
      return w != null ? w : new SpecMarkedChange(newValue, false);
    }
    if (!exact) {
      SpecMarkedChange w = whitespaceSideChange(oldValue, newValue);
      return w != null ? w : new SpecMarkedChange(text, false);
    }
    return new SpecMarkedChange(text, exact);
  }

  /**
   * {@link #markChangeText(String, String, String, String)} for a stretch of a line: {@code o} →
   * {@code n} between {@code before} and {@code after}. The token marks are made against the line's
   * text with the other marks of {@code before} and {@code after} taken (the accepted side) or
   * undone (the rejected side); every candidate is then checked in the line as written. Whole-line
   * marks are never tried.
   */
  private static SpecMarkedChange markStretch(String o, String n, String before, String after) {
    String wantNew = applyInlineMarksText(before + n + after, true);
    String wantOld = applyInlineMarksText(before + o + after, false);
    String bA = applyInlineMarksText(before, true);
    String bR = applyInlineMarksText(before, false);
    String aA = applyInlineMarksText(after, true);
    String aR = applyInlineMarksText(after, false);
    boolean inCode = false;
    for (boolean c : codeLines(splitLines(bR + o + aR))) {
      inCode |= c;
    }
    for (boolean c : codeLines(splitLines(bA + n + aA))) {
      inCode |= c;
    }
    if (!inCode) {
      for (boolean splitPunct : new boolean[] {false, true}) {
        String t = markTokens(o, n, bR, bA, aR, aA, splitPunct);
        if (t != null && stretchInLine(t, before, after, wantNew, wantOld)) {
          return new SpecMarkedChange(t, true);
        }
      }
      for (String m : stretchMarks(o, n)) {
        if (stretchInLine(m, before, after, wantNew, wantOld)) {
          return new SpecMarkedChange(m, true);
        }
      }
    }
    List<String> fallback = stretchMarks(o, n);
    return new SpecMarkedChange(fallback.isEmpty() ? n : fallback.get(0), false);
  }

  private static boolean stretchInLine(
      String m, String before, String after, String wantNew, String wantOld) {
    String line = before + m + after;
    return applyInlineMarksText(line, true).equals(wantNew)
        && applyInlineMarksText(line, false).equals(wantOld);
  }

  /**
   * The whole stretch {@code o} → {@code n} as one mark — a substitution, an insertion or a
   * deletion of its text without the white space at its ends — with that white space outside the
   * mark, taken from either side or left out. The mark is written with its delimiters padded
   * first, then tight ({@code {~~. Next~> only~~}}): text that starts with closing punctuation,
   * tight against the mark, keeps the tidy rules' space before it out when the mark in front of
   * the stretch is undone.
   */
  private static List<String> stretchMarks(String o, String n) {
    String ot = trim(o);
    String nt = trim(n);
    List<String> marks;
    if (!ot.isEmpty() && !nt.isEmpty()) {
      marks = Arrays.asList("{~~ " + ot + " ~> " + nt + " ~~}", "{~~" + ot + "~> " + nt + "~~}");
    } else if (!nt.isEmpty()) {
      marks = Arrays.asList("{++ " + nt + " ++}", "{++" + nt + "++}");
    } else if (!ot.isEmpty()) {
      marks = Arrays.asList("{-- " + ot + " --}", "{--" + ot + "--}");
    } else {
      return new ArrayList<>();
    }
    List<String> out = new ArrayList<>();
    for (String mark : marks) {
      for (String l : new LinkedHashSet<>(Arrays.asList(leadWs(n), leadWs(o), ""))) {
        for (String t : new LinkedHashSet<>(Arrays.asList(trailWs(n), trailWs(o), ""))) {
          String m = l + mark + t;
          if (!out.contains(m)) {
            out.add(m);
          }
        }
      }
    }
    return out;
  }

  /**
   * The change from or to a value of white space alone: every line of the other side marked whole,
   * its white space outside the mark. Null when neither side is white space alone, when both are,
   * or when the marks do not give the other side back.
   *
   * <p>A line holding nothing but a mark is a whole line (SOM §11.9.3): taking the mark away removes
   * the line with its spaces, so the white-space side comes back empty. A value of white space
   * alone reads as empty, so the change is exact all the same.
   */
  private static SpecMarkedChange whitespaceSideChange(String oldValue, String newValue) {
    boolean oldBlank = trim(oldValue).isEmpty();
    boolean newBlank = trim(newValue).isEmpty();
    if (oldBlank == newBlank) {
      return null;
    }
    boolean added = oldBlank;
    String side = added ? newValue : oldValue;
    List<String> lines = splitLines(side);
    for (boolean c : codeLines(lines)) {
      if (c) {
        return null;
      }
    }
    String d = added ? "++" : "--";
    List<String> marked = new ArrayList<>();
    for (String l : lines) {
      if (trim(l).isEmpty()) {
        marked.add(l);
      } else {
        marked.add(
            l.substring(0, l.length() - trimLeft(l).length())
                + "{"
                + d
                + " "
                + trim(l)
                + " "
                + d
                + "}"
                + l.substring(trimRight(l).length()));
      }
    }
    String text = String.join("\n", marked);
    String kept = applyInlineMarksText(text, added);
    String gone = applyInlineMarksText(text, !added);
    if (!kept.equals(side) || !trim(gone).isEmpty()) {
      return null;
    }
    return new SpecMarkedChange(text, true);
  }

  // -------------------------------------------------------------------------
  // Text-level building blocks of the merge (SOM §11.9.9). Package-private: for
  // SpecReviewMerge only.
  // -------------------------------------------------------------------------

  /** One paragraph of a value as the merge sees it: text, or an annotation block. */
  static final class ReviewPiece {
    /** {@code text}, or the kind value of the annotation block the paragraph opens with. */
    final String kind;
    /** The paragraph's lines, verbatim. */
    final String text;
    /** A comment's id (null without one), a conflict's id (null when malformed). */
    final String id;
    /** A comment's author, null without one. */
    final String author;
    /** A comment's text. */
    final String commentText;
    /** The ids of a question block's questions. */
    final List<String> questionIds;

    /** A comment's change time (SOM §11.9.10), null without one. */
    final String changedAt;

    ReviewPiece(
        String kind,
        String text,
        String id,
        String author,
        String commentText,
        List<String> questionIds) {
      this(kind, text, id, author, commentText, questionIds, null);
    }

    ReviewPiece(
        String kind,
        String text,
        String id,
        String author,
        String commentText,
        List<String> questionIds,
        String changedAt) {
      this.kind = kind;
      this.text = text;
      this.id = id;
      this.author = author;
      this.commentText = commentText;
      this.questionIds = questionIds;
      this.changedAt = changedAt;
    }

    boolean isText() {
      return kind.equals("text");
    }
  }

  /** The paragraphs of {@code value} (SOM §11.9.1), each classified. */
  static List<ReviewPiece> reviewPieces(String value) {
    List<ReviewPiece> out = new ArrayList<>();
    if (value.isEmpty()) {
      return out;
    }
    Parsed p = parse(value);
    for (int[] r : paragraphs(p.lines, p.code)) {
      Block b = null;
      for (Block x : p.blocks) {
        if (x.start == r[0]) {
          b = x;
          break;
        }
      }
      String text = String.join("\n", p.lines.subList(r[0], r[1] + 1));
      if (b == null) {
        out.add(new ReviewPiece("text", text, null, null, "", new ArrayList<>()));
        continue;
      }
      List<String> questionIds = new ArrayList<>();
      for (Question q : b.questions) {
        questionIds.add(q.id);
      }
      String id =
          b.comment != null ? b.comment.id : b.conflict != null ? b.conflict.id : null;
      out.add(
          new ReviewPiece(
              b.kind.value,
              text,
              id,
              b.comment == null ? null : b.comment.author,
              b.comment == null ? "" : b.comment.text,
              questionIds,
              b.comment == null ? null : b.comment.changedAt));
    }
    return out;
  }

  /** One inline mark of a value, with what its decisions leave. */
  static final class ReviewMark {
    final int start;
    final int end;
    final int bodyEnd;

    /** The offset right after the attribution token (the mark's end without a change token). */
    final int attributionEnd;

    /** Whether it is a release change mark (SOM §11.9.3). */
    final boolean releaseChange;

    /** A release change mark's change items. */
    final List<String> changeItems;

    final SpecMarkKind kind;
    /** The mark as written, its attribution token included. */
    final String markup;
    final List<String> authors;
    final List<SpecMarkVote> votes;
    /** The text accepting it leaves. */
    final String accepted;
    /** The text rejecting it leaves. */
    final String rejected;

    /** Its token's change time (SOM §11.9.10), or null. */
    final String changedAt;

    ReviewMark(String value, Mark m) {
      this.start = m.start;
      this.end = m.end;
      this.bodyEnd = m.bodyEnd;
      this.attributionEnd = m.attrEnd;
      this.releaseChange = m.release;
      this.changeItems = m.changeItems;
      this.kind = m.kind;
      this.markup = value.substring(m.start, m.end);
      this.authors = m.authors;
      this.votes = m.votes;
      this.accepted = markReplacement(m, true);
      this.rejected = markReplacement(m, false);
      this.changedAt = m.changedAt;
    }

    /** Whether the mark carries an attribution token. */
    boolean hasToken() {
      return attributionEnd > bodyEnd;
    }
  }

  /** The inline marks of {@code value}, in order (marks in code are not marks). */
  static List<ReviewMark> reviewMarks(String value) {
    List<ReviewMark> out = new ArrayList<>();
    for (Mark m : parse(value).marks) {
      out.add(new ReviewMark(value, m));
    }
    return out;
  }

  /**
   * {@code value} with the marks {@code decisions} names (by index into {@link #reviewMarks})
   * accepted ({@code true}) or rejected, by the whitespace rules of SOM §11.9.3.
   */
  static String decideReviewMarks(String value, Map<Integer, Boolean> decisions) {
    List<Mark> marks = parse(value).marks;
    String v = value;
    for (int k = marks.size() - 1; k >= 0; k--) {
      Boolean accept = decisions.get(k);
      if (accept == null) {
        continue;
      }
      v = replaceMark(v, marks.get(k), markReplacement(marks.get(k), accept), accept);
    }
    return v;
  }

  /** The attribution token for {@code authors} and {@code votes}, {@code {@agent +alice -bob}}. */
  static String formatAttributionToken(List<String> authors, List<SpecMarkVote> votes) {
    return formatAttributionToken(authors, votes, null);
  }

  /**
   * The attribution token for {@code authors}, {@code votes} and {@code changedAt}, {@code {@agent
   * +alice -bob 2026-11-07T14:05+01:00}} (SOM §11.9.8, §11.9.10); empty when there is nothing to
   * write.
   */
  static String formatAttributionToken(
      List<String> authors, List<SpecMarkVote> votes, String changedAt) {
    List<String> parts = new ArrayList<>();
    if (!authors.isEmpty()) {
      parts.add(String.join(",", authors));
    }
    for (SpecMarkVote x : votes) {
      parts.add((x.accepts() ? "+" : "-") + x.member);
    }
    if (changedAt != null) {
      parts.add(changedAt);
    }
    return parts.isEmpty() ? "" : "{@" + String.join(" ", parts) + "}";
  }

  /** {@code value} with mark {@code m}'s token replaced by one for {@code authors} and {@code votes}. */
  static String withAttribution(
      String value, ReviewMark m, List<String> authors, List<SpecMarkVote> votes) {
    return value.substring(0, m.bodyEnd)
        + formatAttributionToken(authors, votes, m.changedAt)
        + value.substring(m.attributionEnd);
  }

  /** The team answer of every question of {@code value}, by id, in order. */
  static Map<String, String> reviewTeamAnswers(String value) {
    Map<String, String> out = new LinkedHashMap<>();
    for (Block b : parse(value).blocks) {
      for (Question q : b.questions) {
        out.putIfAbsent(q.id, q.answer);
      }
    }
    return out;
  }

  /**
   * The time of every question's team answer in {@code value}, by id (SOM §11.9.10): the first
   * question with that id; null for an answer written without one.
   */
  static Map<String, String> reviewTeamAnswerTimes(String value) {
    Map<String, String> out = new LinkedHashMap<>();
    for (Block b : parse(value).blocks) {
      for (Question q : b.questions) {
        if (!out.containsKey(q.id)) {
          out.put(q.id, q.answerChangedAt);
        }
      }
    }
    return out;
  }

  /**
   * {@code value} with {@code member}'s individual answer to question {@code questionId} set, as
   * {@code setAnswer} with an author does; null when the value holds no such question.
   */
  static String setIndividualAnswerText(
      String value, String questionId, String member, String answer) {
    return setIndividualAnswerText(value, questionId, member, answer, null);
  }

  /**
   * {@link #setIndividualAnswerText(String, String, String, String)} whose new entry records the
   * change time {@code changedAt} (null: none).
   */
  static String setIndividualAnswerText(
      String value, String questionId, String member, String answer, String changedAt) {
    for (Block b : parse(value).blocks) {
      for (Question q : b.questions) {
        if (q.id.equals(questionId)) {
          return setIndividualAnswer(value, q, member, answer, changedAt);
        }
      }
    }
    return null;
  }

  /** The lines of a conflict's text: the first after its prefix, the rest indented under it. */
  private static List<String> alternativeLines(String prefix, String text) {
    List<String> t = splitLines(text);
    List<String> out = new ArrayList<>();
    out.add(trimRight("> - " + prefix + " " + t.get(0)));
    for (String l : t.subList(1, t.size())) {
      out.add(">   " + l);
    }
    return out;
  }

  /**
   * The lines of a conflict block (SOM §11.9.8): the header, the {@code (base)} line, one lettered
   * alternative per entry naming its members, and an empty {@code **Decision:**}. A text's further
   * lines are indented under it, so a reader gets them back with their line breaks.
   */
  public static List<String> formatConflictBlock(
      String id,
      String topic,
      String text,
      String base,
      List<SpecConflictAlternative> alternatives) {
    List<String> out = new ArrayList<>();
    out.add(trimRight("> " + SCALES + VS16 + " **" + id + EM_DASH_SEP + topic + ":** " + text));
    out.addAll(alternativeLines("(base)", base));
    for (SpecConflictAlternative a : alternatives) {
      out.addAll(
          alternativeLines("(" + a.letter + ") **" + String.join(", ", a.members) + ":**", a.text));
    }
    out.add(">");
    out.add("> " + DECISION_LABEL);
    return out;
  }

  /**
   * Carries the edits {@code x} → {@code y} over to {@code b}, a text equal to {@code x} except
   * where marks of {@code b} were decided in {@code x} (SOM §11.9.9, step 3): every edit lands in
   * {@code b} at the place {@code x} and {@code b} agree on. Null when an edit touches or borders a
   * place where they differ — the edit overlaps a decided mark. Both diffs are the token diffs of
   * {@code markChangeText}.
   */
  static String transplantEdits(String x, String y, String b) {
    List<Tok> xt = tokens(x);
    List<Tok> bt = tokens(b);
    // Where each token of x is in b (-1: x and b differ there).
    int[] toB = new int[xt.size()];
    Arrays.fill(toB, -1);
    int i = 0;
    int j = 0;
    for (Op op : diff(xt, bt)) {
      if (op.kind == 0) {
        toB[i++] = j++;
      } else if (op.kind == 1) {
        i++;
      } else {
        j++;
      }
    }
    // The edits x → y as {first x token, end x token} and the inserted text.
    List<int[]> hunks = new ArrayList<>();
    List<String> inserts = new ArrayList<>();
    i = 0;
    int[] open = null;
    StringBuilder ins = null;
    for (Op op : diff(xt, tokens(y))) {
      if (op.kind == 0) {
        if (open != null) {
          hunks.add(open);
          inserts.add(ins.toString());
        }
        open = null;
        i++;
        continue;
      }
      if (open == null) {
        open = new int[] {i, i};
        ins = new StringBuilder();
      }
      if (op.kind == 1) {
        open[1] = ++i;
      } else {
        ins.append(op.tok.text);
      }
    }
    if (open != null) {
      hunks.add(open);
      inserts.add(ins.toString());
    }
    List<String> out = new ArrayList<>();
    for (Tok t : bt) {
      out.add(t.text);
    }
    for (int h = hunks.size() - 1; h >= 0; h--) {
      int[] at = landing(toB, hunks.get(h)[0], hunks.get(h)[1], bt.size());
      if (at == null) {
        return null;
      }
      List<String> range = out.subList(at[0], at[1]);
      range.clear();
      range.add(inserts.get(h));
    }
    return String.join("", out);
  }

  /**
   * The b-token range an x-token range [x0, x1) lands on, or null when it is not one.
   *
   * <p>A replaced range lands where its tokens are in b, which must be contiguous there; its
   * neighbours are not consulted, because the token diff may align a neighbouring space with
   * another space of b (beside a decided mark) without the range touching that mark. A pure
   * insertion ({@code x0 == x1}) has no tokens of its own, so both neighbours must sit next to each
   * other in b.
   */
  private static int[] landing(int[] toB, int x0, int x1, int bLength) {
    for (int k = x0; k < x1; k++) {
      if (toB[k] < 0 || (k > x0 && toB[k] != toB[k - 1] + 1)) {
        return null;
      }
    }
    if (x1 > x0) {
      return new int[] {toB[x0], toB[x1 - 1] + 1};
    }
    // The neighbours must sit next to the insertion point in b too.
    int left = x0 == 0 ? -1 : toB[x0 - 1];
    int right = x1 == toB.length ? bLength : toB[x1];
    if ((x0 > 0 && left < 0) || (x1 < toB.length && right < 0)) {
      return null;
    }
    if (left + 1 != right) {
      return null;
    }
    return new int[] {left + 1, left + 1};
  }

  // ---------------------------------------------------------------------------------------------
  // Release change marks written (SOM §11.9.3, *Release change marks*).
  // ---------------------------------------------------------------------------------------------

  /**
   * The range a mark covers in the value with every mark rejected, counted in non-whitespace
   * characters: its start, and its end (equal for an insertion or a comment).
   */
  private static List<int[]> rejectedRanges(String value, List<Mark> marks) {
    List<int[]> out = new ArrayList<>();
    int n = 0;
    int pos = 0;
    for (Mark m : marks) {
      n += nonSpaceCount(value.substring(pos, m.start));
      int ext = nonSpaceCount(markReplacement(m, false));
      out.add(new int[] {n, n + ext});
      n += ext;
      pos = m.end;
    }
    return out;
  }

  /**
   * Whether two ranges of {@link #rejectedRanges} overlap: they share a character, or one is empty
   * and lies within or at an edge of the other.
   */
  private static boolean rangesOverlap(int[] a, int[] b) {
    if (a[0] == a[1]) {
      return b[0] <= a[0] && a[0] <= b[1];
    }
    if (b[0] == b[1]) {
      return a[0] <= b[0] && b[0] <= a[1];
    }
    return a[0] < b[1] && b[0] < a[1];
  }

  /** {@link #changeMarkText(String, String, List, String, String, boolean)}, not canonical. */
  public static SpecChangeMarkedText changeMarkText(
      String current, String text, List<String> changeItems, String author, String changedAt) {
    return changeMarkText(current, text, changeItems, author, changedAt, false);
  }

  /**
   * Writes {@code text} into the value {@code current} of a release in work as release change
   * marks (SOM §11.9.3, <i>Release change marks</i>), the write path every writer of a release
   * goes through ({@link SpecChangeWriter}):
   *
   * <ol>
   *   <li><b>The writer's text.</b> {@code text} equal to {@code current} is no change. Any other
   *       is read clean: its release change marks accepted, its review marks rejected. Equal to the
   *       value as the release has it, it is no change either.
   *   <li><b>The round original</b> is {@code current} with every mark rejected; the clean text is
   *       marked against it with {@link #markChangeText}, so a second edit in the same round
   *       updates its marks and never nests one.
   *   <li><b>The tokens.</b> A mark equal to a release change mark of {@code current} keeps that
   *       mark's attribution and change-item tokens. Every other mark gets an attribution token for
   *       {@code author} and {@code changedAt} and a change-item token naming the items of every
   *       release change mark of {@code current} it overlaps, then {@code changeItems} —
   *       first-written order, no item twice.
   *   <li><b>Review marks</b> of {@code current} stay separate marks where they are; an edit that
   *       touches or borders one is refused, naming it ({@link SpecChangeMarkedText#refusedMark}),
   *       and nothing changes.
   *   <li><b>Lines it leaves alone</b> are kept as written, their marks and tokens with them; only
   *       the runs of changed lines are marked again.
   *   <li><b>Marks it leaves alone on a changed line</b> — a release change mark whose release
   *       text the new text keeps whole — are held while the run is marked again and put back as
   *       written.
   * </ol>
   *
   * <p>With {@code canonical} (a Markdown value, SOM §11.3) the two are compared in their canonical
   * form first: a text that differs from the release's only by what {@link
   * SpecValueMarkdown#specNormalizeValueMarkdown} rewrites is no change.
   */
  public static SpecChangeMarkedText changeMarkText(
      String current,
      String text,
      List<String> changeItems,
      String author,
      String changedAt,
      boolean canonical) {
    if (text.equals(current)) {
      return new SpecChangeMarkedText(current, true, false);
    }
    if (canonical) {
      String clean =
          SpecValueMarkdown.specNormalizeValueMarkdown(decideWhere(text, m -> m.release));
      String release = decideWhere(current, m -> m.release);
      if (clean.equals(SpecValueMarkdown.specNormalizeValueMarkdown(release))) {
        return new SpecChangeMarkedText(current, true, false);
      }
    }
    String clean = decideWhere(text, m -> m.release);
    if (clean.equals(decideWhere(current, m -> m.release))) {
      return new SpecChangeMarkedText(current, true, false);
    }
    SpecChangeMarkedText byLine = changeMarkByLine(current, clean, changeItems, author, changedAt);
    return byLine != null
        ? byLine
        : changeMarkHolding(current, clean, changeItems, author, changedAt);
  }

  /**
   * The units {@link #changeMarkText} keeps or marks again: the lines of {@code value}, a line
   * break inside one of {@code marks} (from, end) or inside a fenced code block joining two lines
   * into one unit.
   */
  private static List<String> lineUnits(String value, List<int[]> marks) {
    List<String> lines = splitLines(value);
    boolean[] code = codeLines(lines);
    List<String> units = new ArrayList<>();
    int pos = 0;
    for (int k = 0; k < lines.size(); k++) {
      boolean joins = false;
      if (k > 0) {
        if (code[k] && code[k - 1]) {
          joins = true;
        } else {
          for (int[] ab : marks) {
            if (ab[0] < pos - 1 && pos - 1 < ab[1]) {
              joins = true;
              break;
            }
          }
        }
      }
      if (joins) {
        units.set(units.size() - 1, units.get(units.size() - 1) + "\n" + lines.get(k));
      } else {
        units.add(lines.get(k));
      }
      pos += lines.get(k).length() + 1;
    }
    return units;
  }

  /** One segment of {@link #changeMarkByLine}: units of current, new lines, kept. */
  private static final class LineSegment {
    final List<Integer> raw;
    final List<String> neu;
    final boolean keep;

    LineSegment(List<Integer> raw, List<String> neu, boolean keep) {
      this.raw = new ArrayList<>(raw);
      this.neu = new ArrayList<>(neu);
      this.keep = keep;
    }
  }

  private static void putSegment(
      List<LineSegment> segments, List<Integer> raw, List<String> neu, boolean keep) {
    LineSegment last = segments.isEmpty() ? null : segments.get(segments.size() - 1);
    if (last != null && !last.keep && !keep) {
      last.raw.addAll(raw);
      last.neu.addAll(neu);
    } else {
      segments.add(new LineSegment(raw, neu, keep));
    }
  }

  private static boolean lastKept(List<LineSegment> segments) {
    return !segments.isEmpty() && segments.get(segments.size() - 1).keep;
  }

  private static List<int[]> markRanges(String value) {
    List<int[]> out = new ArrayList<>();
    for (Mark m : parse(value).marks) {
      out.add(new int[] {m.start, m.end});
    }
    return out;
  }

  /**
   * {@link #changeMarkText} line by line (its step 5): null when {@code current} is one unit, or
   * when its units marked one by one do not read back as {@code clean} and the round original.
   */
  private static SpecChangeMarkedText changeMarkByLine(
      String current, String clean, List<String> changeItems, String author, String changedAt) {
    List<String> units = lineUnits(current, markRanges(current));
    if (units.size() < 2) {
      return null;
    }
    List<String> cleans = new ArrayList<>();
    for (String u : units) {
      String c = decideWhere(u, m -> m.release);
      cleans.add(c.isEmpty() && !trim(u).isEmpty() ? null : c);
    }
    List<Integer> shown = new ArrayList<>();
    for (int k = 0; k < units.size(); k++) {
      if (cleans.get(k) != null) {
        shown.add(k);
      }
    }
    List<String> shownTexts = new ArrayList<>();
    for (int k : shown) {
      shownTexts.add(cleans.get(k));
    }
    if (!String.join("\n", shownTexts).equals(decideWhere(current, m -> m.release))) {
      return null;
    }
    List<String> target = lineUnits(clean, Collections.emptyList());
    List<Tok> a = new ArrayList<>();
    for (String t : shownTexts) {
      a.add(new Tok(t, false));
    }
    List<Tok> b = new ArrayList<>();
    for (String t : target) {
      b.add(new Tok(t, false));
    }
    List<Op> ops = diff(a, b);
    List<LineSegment> segments = new ArrayList<>();
    int next = 0;
    int s = 0;
    int t = 0;
    for (Op op : ops) {
      if (op.kind == 2) {
        putSegment(segments, Collections.emptyList(), Collections.singletonList(target.get(t++)), false);
        continue;
      }
      int k = shown.get(s++);
      List<Integer> gone = new ArrayList<>();
      for (int q = next; q < k; q++) {
        gone.add(q);
      }
      next = k + 1;
      if (op.kind == 0) {
        if (!gone.isEmpty()) {
          putSegment(segments, gone, Collections.emptyList(), lastKept(segments));
        }
        putSegment(segments, Collections.singletonList(k), Collections.emptyList(), true);
        t++;
      } else {
        List<Integer> run = new ArrayList<>(gone);
        run.add(k);
        putSegment(segments, run, Collections.emptyList(), false);
      }
    }
    if (next < units.size()) {
      List<Integer> rest = new ArrayList<>();
      for (int q = next; q < units.size(); q++) {
        rest.add(q);
      }
      putSegment(segments, rest, Collections.emptyList(), lastKept(segments));
    }
    boolean anyMarked = false;
    for (LineSegment g : segments) {
      anyMarked |= !g.keep;
    }
    if (!anyMarked) {
      return null;
    }
    List<String> out = new ArrayList<>();
    boolean exact = true;
    for (LineSegment g : segments) {
      List<String> rawLines = new ArrayList<>();
      for (int k : g.raw) {
        rawLines.add(units.get(k));
      }
      String run = String.join("\n", rawLines);
      if (g.keep) {
        out.add(run);
        continue;
      }
      SpecChangeMarkedText r =
          changeMarkHolding(run, String.join("\n", g.neu), changeItems, author, changedAt);
      if (r.refused()) {
        return new SpecChangeMarkedText(current, r.exact, false, r.refusedMark);
      }
      exact = exact && r.exact;
      if (r.text.isEmpty() && g.neu.isEmpty()) {
        continue;
      }
      out.add(r.text);
    }
    String text = String.join("\n", out);
    if (!decideWhere(text, m -> m.release).equals(clean)
        || !applyInlineMarksText(text, false).equals(applyInlineMarksText(current, false))) {
      return null;
    }
    return new SpecChangeMarkedText(text, exact, !text.equals(current));
  }

  /** How often {@code p} occurs in {@code text} (non-overlapping). */
  private static int occurrences(String text, String p) {
    int n = 0;
    int at = text.indexOf(p);
    while (at >= 0) {
      n++;
      at = text.indexOf(p, at + p.length());
    }
    return n;
  }

  /**
   * {@link #changeMarkValue} with the release change marks the edit leaves alone held: each
   * stands for one placeholder on both sides while the rest is marked again, and is put back as
   * written, its tokens with it (SOM §11.9.3, <i>What a write leaves alone</i>). Falls back to
   * {@link #changeMarkValue} when nothing can be held, or when the marks put back do not give the
   * new text and the round original.
   */
  private static SpecChangeMarkedText changeMarkHolding(
      String current, String clean, List<String> changeItems, String author, String changedAt) {
    HeldMarks held = heldReleaseMarks(current, clean);
    if (held != null) {
      SpecChangeMarkedText r = changeMarkValue(held.current, held.clean, changeItems, author, changedAt);
      if (!r.refused()) {
        String text = r.text;
        boolean whole = true;
        for (int i = 0; i < held.markups.size(); i++) {
          String p = holdToken(i);
          if (occurrences(text, p) != 1) {
            whole = false;
            break;
          }
          int at = text.indexOf(p);
          text = text.substring(0, at) + held.markups.get(i) + text.substring(at + p.length());
        }
        if (whole) {
          List<Mark> marks = parse(text).marks;
          boolean all = true;
          for (String u : held.markups) {
            boolean found = false;
            for (Mark m : marks) {
              if (text.substring(m.start, m.end).equals(u)) {
                found = true;
                break;
              }
            }
            all &= found;
          }
          if (all
              && decideWhere(text, m -> m.release).equals(clean)
              && applyInlineMarksText(text, false).equals(applyInlineMarksText(current, false))) {
            return new SpecChangeMarkedText(text, r.exact, !text.equals(current));
          }
        }
      }
    }
    return changeMarkValue(current, clean, changeItems, author, changedAt);
  }

  /** The placeholder a held release change mark {@code i} stands for: private-use characters. */
  private static String holdToken(int i) {
    return "" + i + "";
  }

  /** {@link #heldReleaseMarks}' answer. */
  private static final class HeldMarks {
    final String current;
    final String clean;
    final List<String> markups;

    HeldMarks(String current, String clean, List<String> markups) {
      this.current = current;
      this.clean = clean;
      this.markups = markups;
    }
  }

  /** {@code current} with the marks {@code ks} of {@code c} standing for their placeholders. */
  private static String withHolds(String current, Parsed c, List<Integer> ks) {
    String out = current;
    for (int i = ks.size() - 1; i >= 0; i--) {
      Mark m = c.marks.get(ks.get(i));
      out = out.substring(0, m.start) + holdToken(i) + out.substring(m.end);
    }
    return out;
  }

  /**
   * {@code current} and {@code clean} with the release change marks the edit leaves alone replaced
   * by their placeholders, and those marks as written, in order; null when there is none. A mark
   * carrying a change comment is not held.
   */
  private static HeldMarks heldReleaseMarks(String current, String clean) {
    Parsed c = parse(current);
    if (current.contains("") || clean.contains("")) {
      return null;
    }
    List<Integer> candidates = new ArrayList<>();
    for (int k = 0; k < c.marks.size(); k++) {
      if (!c.marks.get(k).release) {
        continue;
      }
      boolean commented = false;
      for (Mark m : c.marks) {
        if (m.quote != null && m.changeIndex != null && m.changeIndex == k) {
          commented = true;
          break;
        }
      }
      if (!commented) {
        candidates.add(k);
      }
    }
    if (candidates.isEmpty()) {
      return null;
    }
    String release = decideWhere(current, m -> m.release);
    List<int[]> spans = new ArrayList<>();
    for (int k : candidates) {
      String one = decideWhere(withHolds(current, c, Collections.singletonList(k)), m -> m.release);
      String p = holdToken(0);
      int at = one.indexOf(p);
      boolean fits = false;
      String before = "";
      String after = "";
      if (at >= 0) {
        before = one.substring(0, at);
        after = one.substring(at + p.length());
        fits =
            before.length() + after.length() <= release.length()
                && release.startsWith(before)
                && release.endsWith(after);
      }
      spans.add(fits ? new int[] {before.length(), release.length() - after.length()} : null);
    }
    int[] at = keptCharacters(release, clean);
    List<Integer> kept = new ArrayList<>();
    List<int[]> cleanSpans = new ArrayList<>();
    for (int i = 0; i < candidates.size(); i++) {
      int[] span = spans.get(i);
      if (span == null) {
        continue;
      }
      int from = span[0];
      int to = span[1];
      if (from == to) {
        continue;
      }
      int first = at[from];
      boolean whole = first >= 0;
      for (int q = from; whole && q < to; q++) {
        whole = at[q] == first + (q - from);
      }
      if (!whole) {
        continue;
      }
      kept.add(candidates.get(i));
      cleanSpans.add(new int[] {first, first + (to - from)});
    }
    if (kept.isEmpty()) {
      return null;
    }
    String cln = clean;
    for (int i = kept.size() - 1; i >= 0; i--) {
      int[] sp = cleanSpans.get(i);
      cln = cln.substring(0, sp[0]) + holdToken(i) + cln.substring(sp[1]);
    }
    List<String> markups = new ArrayList<>();
    for (int k : kept) {
      markups.add(current.substring(c.marks.get(k).start, c.marks.get(k).end));
    }
    return new HeldMarks(withHolds(current, c, kept), cln, markups);
  }

  /**
   * For each character of {@code a}, its index in {@code b} when the character diff keeps it,
   * else -1 (the shared start and end matched first).
   */
  private static int[] keptCharacters(String a, String b) {
    int[] out = new int[a.length()];
    Arrays.fill(out, -1);
    int head = 0;
    while (head < a.length() && head < b.length() && a.charAt(head) == b.charAt(head)) {
      out[head] = head;
      head++;
    }
    int tail = 0;
    while (tail < a.length() - head
        && tail < b.length() - head
        && a.charAt(a.length() - 1 - tail) == b.charAt(b.length() - 1 - tail)) {
      out[a.length() - 1 - tail] = b.length() - 1 - tail;
      tail++;
    }
    String am = a.substring(head, a.length() - tail);
    String bm = b.substring(head, b.length() - tail);
    List<Tok> ta = new ArrayList<>();
    for (int q = 0; q < am.length(); q++) {
      ta.add(new Tok(String.valueOf(am.charAt(q)), false));
    }
    List<Tok> tb = new ArrayList<>();
    for (int q = 0; q < bm.length(); q++) {
      tb.add(new Tok(String.valueOf(bm.charAt(q)), false));
    }
    int i = head;
    int j = head;
    for (Op op : diff(ta, tb)) {
      if (op.kind == 0) {
        out[i++] = j++;
      } else if (op.kind == 1) {
        i++;
      } else {
        j++;
      }
    }
    return out;
  }

  /** Whether the comment mark {@code m} is a change comment attached to a release change mark. */
  private static boolean travels(Parsed c, Mark m) {
    return m.quote != null && m.changeIndex != null && c.marks.get(m.changeIndex).release;
  }

  /**
   * {@link #changeMarkText} for the whole value (its steps 2–4), {@code clean} the writer's text
   * read clean.
   */
  private static SpecChangeMarkedText changeMarkValue(
      String current, String clean, List<String> changeItems, String author, String changedAt) {
    Parsed c = parse(current);
    List<Mark> reviewMarks = new ArrayList<>();
    for (Mark m : c.marks) {
      if (!m.release && !travels(c, m)) {
        reviewMarks.add(m);
      }
    }
    String withProposals = current;
    for (int k = c.marks.size() - 1; k >= 0; k--) {
      Mark m = c.marks.get(k);
      if (m.release) {
        withProposals = replaceMark(withProposals, m, markReplacement(m, false), false);
      } else if (travels(c, m)) {
        withProposals = replaceMark(withProposals, m, "");
      }
    }
    String original = applyInlineMarksText(withProposals, false);
    SpecMarkedChange marked = markChangeText(original, clean);
    List<Mark> released = new ArrayList<>();
    List<int[]> oldRanges = rejectedRanges(current, c.marks);
    List<int[]> releasedRanges = new ArrayList<>();
    for (int k = 0; k < c.marks.size(); k++) {
      if (c.marks.get(k).release) {
        released.add(c.marks.get(k));
        releasedRanges.add(oldRanges.get(k));
      }
    }
    List<Mark> newMarks = parse(marked.text).marks;
    List<int[]> newRanges = rejectedRanges(marked.text, newMarks);
    boolean[] used = new boolean[released.size()];
    int[] wentTo = new int[released.size()];
    Arrays.fill(wentTo, -1);
    List<String> authors = new ArrayList<>();
    if (author != null) {
      authors.add(author);
    }
    String fresh = formatAttributionToken(authors, Collections.emptyList(), changedAt);
    // (offset, order, text) inserted into the marked text.
    List<Object[]> all = new ArrayList<>();
    for (int j = 0; j < newMarks.size(); j++) {
      Mark m = newMarks.get(j);
      if (!isChangeMark(m.kind)) {
        continue;
      }
      String token = null;
      for (int i = 0; i < released.size(); i++) {
        Mark r = released.get(i);
        if (used[i]
            || r.kind != m.kind
            || releasedRanges.get(i)[0] != newRanges.get(j)[0]
            || !markReplacement(r, false).equals(markReplacement(m, false))
            || !markReplacement(r, true).equals(markReplacement(m, true))) {
          continue;
        }
        used[i] = true;
        wentTo[i] = j;
        token = current.substring(r.bodyEnd, r.end);
        break;
      }
      if (token == null) {
        List<String> items = new ArrayList<>();
        for (int i = 0; i < released.size(); i++) {
          if (!rangesOverlap(releasedRanges.get(i), newRanges.get(j))) {
            continue;
          }
          if (wentTo[i] < 0) {
            wentTo[i] = j;
          }
          for (String item : released.get(i).changeItems) {
            if (!items.contains(item)) {
              items.add(item);
            }
          }
        }
        for (String item : changeItems) {
          if (!items.contains(item)) {
            items.add(item);
          }
        }
        token = fresh + formatChangeToken(items);
      }
      all.add(new Object[] {m.bodyEnd, 0, token});
    }
    int order = 1;
    for (int k = 0; k < c.marks.size(); k++) {
      Mark m = c.marks.get(k);
      if (!travels(c, m)) {
        continue;
      }
      Mark target = c.marks.get(m.changeIndex);
      int i = released.indexOf(target);
      String markup = current.substring(m.start, m.end);
      int j = wentTo[i];
      int at =
          j >= 0
              ? newMarks.get(j).bodyEnd
              : anchorPlace(marked.text, newMarks, releasedRanges.get(i)[1]);
      all.add(new Object[] {at, order++, markup});
    }
    all.sort(
        Comparator.comparingInt((Object[] x) -> (Integer) x[0])
            .thenComparingInt(x -> (Integer) x[1]));
    String out = marked.text;
    for (int k = all.size() - 1; k >= 0; k--) {
      int at = (Integer) all.get(k)[0];
      out = out.substring(0, at) + all.get(k)[2] + out.substring(at);
    }
    if (!reviewMarks.isEmpty()) {
      String kept = transplantEdits(original, out, withProposals);
      if (kept == null) {
        for (Mark r : reviewMarks) {
          String alone =
              decideWhere(
                  current, m -> m.release ? Boolean.FALSE : m.start == r.start ? null : Boolean.FALSE);
          if (transplantEdits(original, out, alone) == null) {
            return new SpecChangeMarkedText(
                current, marked.exact, false, current.substring(r.start, r.end));
          }
        }
        Mark r0 = reviewMarks.get(0);
        return new SpecChangeMarkedText(
            current, marked.exact, false, current.substring(r0.start, r0.end));
      }
      out = kept;
    }
    return new SpecChangeMarkedText(out, marked.exact, !out.equals(current));
  }
}
