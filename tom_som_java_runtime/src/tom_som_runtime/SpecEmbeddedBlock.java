package tom_som_runtime;

import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The fenced {@code yaml} block of an embedded section's text: its content
 * and the line of its first content line; or why the text holds no single
 * block — a port of the Dart {@code SpecEmbeddedBlock} /
 * {@code findEmbeddedYamlBlock}.
 */
public final class SpecEmbeddedBlock {
  private static final Pattern OPENING = Pattern.compile("^ {0,3}(`{3,}|~{3,})\\s*([^\\s`]*)");

  /** The YAML between the fences. */
  public final String content;

  /** The line (1-based, in the numbering the caller gave) of {@link #content}'s first line. */
  public final int contentLine;

  /** Why there is no single block; {@code null} when there is one. */
  public final String problem;

  private SpecEmbeddedBlock(String content, int contentLine, String problem) {
    this.content = content;
    this.contentLine = contentLine;
    this.problem = problem;
  }

  /**
   * The one fenced {@code yaml} block of an embedded section's text {@code
   * lines} (DocSpecs specification, <i>Embedded YAML</i>: exactly one block
   * whose language is {@code yaml}, nothing beside it but blank lines), or why
   * there is none. {@code firstLine} is the line number of {@code lines[0]}.
   */
  public static SpecEmbeddedBlock find(List<String> lines, int firstLine) {
    List<int[]> blocks = new ArrayList<>();
    List<String> languages = new ArrayList<>();
    int i = 0;
    boolean outside = false;
    while (i < lines.size()) {
      Matcher match = OPENING.matcher(lines.get(i));
      if (!match.find()) {
        if (!lines.get(i).trim().isEmpty()) {
          outside = true;
        }
        i++;
        continue;
      }
      String fence = match.group(1);
      String language = match.group(2).toLowerCase(java.util.Locale.ROOT);
      Pattern closing =
          Pattern.compile(
              "^ {0,3}" + Pattern.quote(fence.substring(0, 1)) + "{" + fence.length() + ",}\\s*$");
      int end = i + 1;
      while (end < lines.size() && !closing.matcher(lines.get(end)).find()) {
        end++;
      }
      if (end >= lines.size()) {
        return new SpecEmbeddedBlock(
            "", 0, "the fenced block opened on line " + (firstLine + i) + " is never closed");
      }
      blocks.add(new int[] {i, end});
      languages.add(language);
      i = end + 1;
    }
    List<int[]> yamlBlocks = new ArrayList<>();
    for (int b = 0; b < blocks.size(); b++) {
      if (languages.get(b).equals("yaml")) {
        yamlBlocks.add(blocks.get(b));
      }
    }
    if (yamlBlocks.isEmpty()) {
      return new SpecEmbeddedBlock("", 0, "the section holds no fenced yaml block");
    }
    if (yamlBlocks.size() > 1) {
      return new SpecEmbeddedBlock(
          "",
          0,
          "the section holds "
              + yamlBlocks.size()
              + " fenced yaml blocks; it must hold exactly one");
    }
    if (blocks.size() > 1 || outside) {
      return new SpecEmbeddedBlock(
          "",
          0,
          "the section holds text beside its fenced yaml block; it must hold the block alone");
    }
    int[] only = yamlBlocks.get(0);
    return new SpecEmbeddedBlock(
        String.join("\n", lines.subList(only[0] + 1, only[1])), firstLine + only[0] + 1, null);
  }

  /** {@link #find(List, int)} with {@code lines[0]} on line 1. */
  public static SpecEmbeddedBlock find(List<String> lines) {
    return find(lines, 1);
  }
}
