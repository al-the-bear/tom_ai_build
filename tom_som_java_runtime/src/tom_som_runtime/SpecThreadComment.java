package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One comment of an inline comment thread (SOM §11.9.7). */
public final class SpecThreadComment {
  /**
   * The comment mark's id, {@code M-<n>} (for the thread's own comment, the id of the mark that
   * opens the thread).
   */
  public final String id;

  /** The authors its attribution token names, joined with {@code , }; null without a token. */
  public final String author;

  /** The time in its attribution token, or null. */
  public final String at;

  /**
   * The comment's text (of a change comment or a resolved comment, the text after its quote).
   */
  public final String text;

  public SpecThreadComment(String id, String author, String at, String text) {
    this.id = id;
    this.author = author;
    this.at = at;
    this.text = text;
  }

  /** The canonical JSON form ({@code null} written explicitly). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("author", author);
    out.put("at", at);
    out.put("text", text);
    return out;
  }
}
