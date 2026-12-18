package tom_som_runtime;

import java.util.List;

/**
 * The table row every Markdown writer of the runtime emits (SOM §11.4) — a
 * port of {@code spec_markdown_table.dart}.
 */
public final class SpecMarkdownTable {
  private SpecMarkdownTable() {}

  /**
   * One table row of {@code cells} in the compact style the workspace's
   * Markdown lint asks for (markdownlint MD060 {@code compact}): one space
   * either side of a cell, {@code | |} for an empty one.
   *
   * <pre>{@code
   * SpecMarkdownTable.row(List.of("Id", "", "Note")); // "| Id | | Note |"
   * }</pre>
   */
  public static String row(List<String> cells) {
    StringBuilder b = new StringBuilder("|");
    for (int i = 0; i < cells.size(); i++) {
      if (i > 0) {
        b.append('|');
      }
      String c = cells.get(i);
      b.append(c.isEmpty() ? " " : " " + c + " ");
    }
    return b.append('|').toString();
  }
}
