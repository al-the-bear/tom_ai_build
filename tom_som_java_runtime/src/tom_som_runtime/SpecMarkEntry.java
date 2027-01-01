package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One inline mark as {@link SpecReviewAnnotations#listMarks} reports it. */
public final class SpecMarkEntry {
  /**
   * {@code M-<n>}: the mark's 1-based position among all marks of the document, in document
   * order. Stable for one {@link SpecReviewAnnotations#revision}.
   */
  public final String id;

  /** The value's path. */
  public final String path;

  /** The form field, or null for content. */
  public final String field;

  /** The 0-based line within the value where the mark opens. */
  public final int line;

  /** The mark's kind. */
  public final SpecMarkKind markKind;

  /** The text after rejecting the mark. */
  public final String oldText;

  /** The text after accepting the mark. */
  public final String newText;

  /** A comment mark's or a commented highlight's comment; null when there is none. */
  public final String comment;

  /** The mark as written. */
  public final String markup;

  /** The paragraph holding the mark, verbatim — for display. */
  public final String context;

  /** The authors its attribution token names (SOM §11.9.8); empty without one. */
  public final List<String> authors;

  /** The votes its attribution token records; empty without one. */
  public final List<SpecMarkVote> votes;

  /**
   * A change comment's quote (SOM §11.9.3): {@code kind}, {@code oldText}, {@code newText} and
   * {@code outcome}; null for any other mark. Its {@link #comment} is the text after the quote.
   */
  public final Map<String, Object> quotedChange;

  /** A change's attached comment, by id; null without one. */
  public final String commentId;

  /** The change an attached change comment is about, by id; null otherwise. */
  public final String changeId;

  /** When the mark was last changed (SOM §11.9.10), or null. */
  public final String changedAt;

  /** Whether the mark is a release change mark (SOM §11.9.3): never decided in a review. */
  public final boolean releaseChange;

  /** A release change mark's change items, as its token names them. */
  public final List<String> changeItems;

  public SpecMarkEntry(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      String oldText,
      String newText,
      String comment,
      String markup,
      String context) {
    this(id, path, field, line, markKind, oldText, newText, comment, markup, context, null, null);
  }

  public SpecMarkEntry(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      String oldText,
      String newText,
      String comment,
      String markup,
      String context,
      List<String> authors,
      List<SpecMarkVote> votes) {
    this(
        id, path, field, line, markKind, oldText, newText, comment, markup, context, authors, votes,
        null, null, null);
  }

  public SpecMarkEntry(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      String oldText,
      String newText,
      String comment,
      String markup,
      String context,
      List<String> authors,
      List<SpecMarkVote> votes,
      Map<String, Object> quotedChange,
      String commentId,
      String changeId) {
    this(
        id, path, field, line, markKind, oldText, newText, comment, markup, context, authors, votes,
        quotedChange, commentId, changeId, null);
  }

  public SpecMarkEntry(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      String oldText,
      String newText,
      String comment,
      String markup,
      String context,
      List<String> authors,
      List<SpecMarkVote> votes,
      Map<String, Object> quotedChange,
      String commentId,
      String changeId,
      String changedAt) {
    this(
        id, path, field, line, markKind, oldText, newText, comment, markup, context, authors, votes,
        quotedChange, commentId, changeId, changedAt, false, null);
  }

  /** The full form: {@code releaseChange} and {@code changeItems} of a release change mark. */
  public SpecMarkEntry(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      String oldText,
      String newText,
      String comment,
      String markup,
      String context,
      List<String> authors,
      List<SpecMarkVote> votes,
      Map<String, Object> quotedChange,
      String commentId,
      String changeId,
      String changedAt,
      boolean releaseChange,
      List<String> changeItems) {
    this.releaseChange = releaseChange;
    this.changeItems =
        changeItems == null
            ? Collections.emptyList()
            : Collections.unmodifiableList(new ArrayList<>(changeItems));
    this.id = id;
    this.path = path;
    this.field = field;
    this.line = line;
    this.markKind = markKind;
    this.oldText = oldText;
    this.newText = newText;
    this.comment = comment;
    this.markup = markup;
    this.context = context;
    this.authors =
        authors == null
            ? Collections.emptyList()
            : Collections.unmodifiableList(new ArrayList<>(authors));
    this.votes =
        votes == null ? Collections.emptyList() : Collections.unmodifiableList(new ArrayList<>(votes));
    this.quotedChange =
        quotedChange == null
            ? null
            : Collections.unmodifiableMap(new LinkedHashMap<>(quotedChange));
    this.commentId = commentId;
    this.changeId = changeId;
    this.changedAt = changedAt;
  }

  /** The canonical JSON form the older case files pin. */
  public Map<String, Object> toJson() {
    return toJson(false);
  }

  /**
   * The canonical JSON form; {@code team} adds {@code authors} and {@code votes}, the form {@code
   * team_annotation_cases.json} pins (SOM §11.9.8). {@code quotedChange}, {@code commentId} and
   * {@code changeId} appear only on the marks they describe.
   */
  public Map<String, Object> toJson(boolean team) {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("path", path);
    out.put("field", field);
    out.put("line", line);
    out.put("markKind", markKind.value);
    out.put("oldText", oldText);
    out.put("newText", newText);
    out.put("comment", comment);
    out.put("markup", markup);
    out.put("context", context);
    if (releaseChange) {
      out.put("kind", "change");
      out.put("changeItems", new ArrayList<Object>(changeItems));
    }
    if (quotedChange != null) {
      out.put("quotedChange", new LinkedHashMap<String, Object>(quotedChange));
    }
    if (commentId != null) {
      out.put("commentId", commentId);
    }
    if (changeId != null) {
      out.put("changeId", changeId);
    }
    if (changedAt != null) {
      out.put("changedAt", changedAt);
    }
    if (team) {
      out.put("authors", new ArrayList<Object>(authors));
      List<Object> v = new ArrayList<>();
      for (SpecMarkVote x : votes) {
        v.add(x.toJson());
      }
      out.put("votes", v);
    }
    return out;
  }
}
