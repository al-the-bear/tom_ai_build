package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * A release's change report (BP-9, {@code tom_specs_release_cycles.md} §RCY-MRK-REP): the round
 * reports of the release in order, the base-to-release report, the check that every change from
 * the base is covered by some round report, and the index naming the files; and what {@link
 * #releaseReport} answers.
 *
 * <p>{@link #releaseReport} is pure: the round reports (as texts, in the order the caller found
 * them), the base's and the release's documents and what part two covers are given to it. Finding
 * and ordering the reports, reading the base, writing the folder and part two itself are the
 * caller's ({@code tomspecs :spec-release-report}).
 */
public final class SpecReleaseReport {
  /**
   * The DocSpecs schema of a release report's index: {@code change-report/1.1}, which adds the
   * release's index ({@code Kind: release}) to {@code change-report/1.0}.
   */
  public static final String RELEASE_REPORT_INDEX_DOC_SPEC = "change-report/1.1";

  /** The round reports, in order, as {@code (file name, text)}. */
  public final List<Map.Entry<String, String>> rounds;

  /** The base-to-release report. */
  public final SpecRoundEnd baseToRelease;

  /** The semantic diff from the base to the release. */
  public final SpecDiff diff;

  /** The changes from the base that no round report covers; empty for an initial development. */
  public final List<SpecEscapedChange> escaped;

  /** Whether the completeness check ran (not in an initial development). */
  public final boolean checked;

  /** Part two's coverage, as given. */
  public final List<SpecReleaseArtefactPart> artefacts;

  /** The index ({@code index.md}, {@code Kind: release}), stamped like the base-to-release report. */
  public final String index;

  /** The documents the report does not cover, as given, in order. */
  public final List<String> notCovered;

  /** A report. */
  public SpecReleaseReport(
      List<Map.Entry<String, String>> rounds,
      SpecRoundEnd baseToRelease,
      SpecDiff diff,
      List<SpecEscapedChange> escaped,
      boolean checked,
      List<SpecReleaseArtefactPart> artefacts,
      String index,
      List<String> notCovered) {
    this.rounds = List.copyOf(rounds);
    this.baseToRelease = baseToRelease;
    this.diff = diff;
    this.escaped = List.copyOf(escaped);
    this.checked = checked;
    this.artefacts = List.copyOf(artefacts);
    this.index = index;
    this.notCovered = notCovered == null ? List.of() : List.copyOf(notCovered);
  }

  /** The canonical JSON form (without the texts). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("release", new LinkedHashMap<String, Object>(baseToRelease.release));
    List<Object> files = new ArrayList<>();
    for (Map.Entry<String, String> r : rounds) {
      files.add(r.getKey());
    }
    out.put("rounds", files);
    Map<String, Object> b2r = new LinkedHashMap<>();
    b2r.put("changes", baseToRelease.changes.size());
    b2r.put("sections", baseToRelease.sections.size());
    b2r.put("unattributed", baseToRelease.unattributedCount());
    if (!baseToRelease.planningWrites.isEmpty()) {
      b2r.put("planningWrites", baseToRelease.planningWrites.size());
    }
    out.put("baseToRelease", b2r);
    out.put("diff", new LinkedHashMap<String, Object>(diff.counts()));
    Map<String, Object> completeness = new LinkedHashMap<>();
    completeness.put("checked", checked);
    List<Object> es = new ArrayList<>();
    for (SpecEscapedChange e : escaped) {
      es.add(e.toJson());
    }
    completeness.put("escaped", es);
    out.put("completeness", completeness);
    List<Object> as = new ArrayList<>();
    for (SpecReleaseArtefactPart a : artefacts) {
      as.add(a.toJson());
    }
    out.put("artefacts", as);
    if (!notCovered.isEmpty()) {
      out.put("notCovered", new ArrayList<Object>(notCovered));
    }
    return out;
  }

  private static boolean isReleaseFact(String path) {
    return path.equals("PRM/release") || path.startsWith("PRM/release/");
  }

  /**
   * The change report of a release: the round reports {@code rounds} ({@code (name, text)}, in
   * the order the caller found them) read and named {@code rounds/<nn>_<round>.change-report.md};
   * the base-to-release report from {@code base} to {@code release} ({@code base} null is an
   * initial development, compared against nothing); the completeness check (not in an initial
   * development); the index. {@code kind}, {@code baseVersion}, {@code artefacts}, {@code schemas}
   * and {@code notCovered} may be null. Throws a {@link SpecSectionHistoryRefusal} for a round
   * report and a {@link SpecRoundEndRefusal} for documents that do not form a set.
   */
  public static SpecReleaseReport releaseReport(
      SpecModel model,
      List<Map.Entry<String, String>> rounds,
      Map<String, SpecDocument> base,
      Map<String, SpecDocument> release,
      String product,
      String version,
      String kind,
      String baseVersion,
      List<SpecReleaseArtefactPart> artefacts,
      SpecSchemaResolver schemas,
      List<String> notCovered) {
    List<SpecReleaseArtefactPart> parts = artefacts == null ? List.of() : artefacts;
    List<String> uncovered = notCovered == null ? List.of() : notCovered;
    // 1. The round reports.
    List<SpecChangeReport> read = new ArrayList<>();
    List<Map.Entry<String, String>> files = new ArrayList<>();
    for (Map.Entry<String, String> round : rounds) {
      String name = round.getKey();
      SpecChangeReport r = SpecChangeReport.read(round.getValue(), name, schemas);
      if (!"round".equals(r.kind())) {
        throw new SpecSectionHistoryRefusal(
            SpecSectionHistoryRefusalCode.NOT_ROUND,
            name + " is a " + r.kind() + " report, not a round report",
            name);
      }
      read.add(r);
      String n = String.format("%02d", read.size());
      files.add(
          new AbstractMap.SimpleImmutableEntry<>(
              "rounds/" + n + "_" + r.round() + ".change-report.md", round.getValue()));
    }

    // 2. Base to release.
    boolean initial = base == null;
    Map<String, SpecDocument> baseDocs = base == null ? Map.of() : base;
    SpecRoundEnd written =
        SpecRoundEnd.baseToReleaseReport(
            model, baseDocs, release, product, version, kind, baseVersion, schemas);
    String stamp =
        written.planningWrites.isEmpty()
            ? RELEASE_REPORT_INDEX_DOC_SPEC
            : SpecRoundEnd.CHANGE_REPORT_PLANNING_DOC_SPEC;
    SpecRoundEnd b2r = written.stamped(stamp);
    SpecDiff diff =
        SpecDiff.specDiff(
            model,
            baseDocs,
            release,
            baseVersion != null ? baseVersion : "(empty)",
            version,
            SpecDiffMarks.ACCEPT,
            null,
            schemas);

    // 3. Completeness.
    List<SpecEscapedChange> escaped = new ArrayList<>();
    if (!initial) {
      Set<String> covered = new HashSet<>();
      for (SpecChangeReport r : read) {
        for (Map<String, Object> c : r.changes()) {
          Set<Object> paths = new LinkedHashSet<>();
          paths.add(c.get("path"));
          paths.add(c.get("fromPath"));
          for (Object path : paths) {
            if (path instanceof String) {
              covered.add(c.get("document") + "\u0000" + path + "\u0000" + c.get("field"));
            }
          }
          String byId =
              idKey(c.get("document"), c.get("chain"), c.get("section"), c.get("path"), c.get("field"));
          if (byId != null) {
            covered.add(byId);
          }
        }
      }
      for (SpecRoundChange c : b2r.changes) {
        if (isReleaseFact(c.change.path)) {
          continue;
        }
        String byId =
            idKey(c.document, c.chain, c.change.section, c.change.path, c.change.field);
        Set<String> paths = new LinkedHashSet<>();
        paths.add(c.change.path);
        if (c.change.fromPath != null) {
          paths.add(c.change.fromPath);
        }
        boolean hit = false;
        for (String p : paths) {
          if (covered.contains(c.document + "\u0000" + p + "\u0000" + c.change.field)) {
            hit = true;
            break;
          }
        }
        if (!hit && byId != null && covered.contains(byId)) {
          hit = true;
        }
        if (!hit) {
          escaped.add(new SpecEscapedChange(c));
        }
      }
    }

    // 4. The index.
    StringBuilder b = new StringBuilder();
    b.append("<!-- docspec: ").append(stamp).append(" -->\n");
    b.append("# <!--[CHANGE-REPORT]--> Change Report release: ")
        .append(product)
        .append(" ")
        .append(version)
        .append("\n\n");
    b.append("## <!--[REPORT]--> Report\n\n");
    b.append("Kind: release\n");
    b.append("Product: ").append(product).append("\n");
    b.append("Version: ").append(version).append("\n");
    b.append("Base: ")
        .append(baseVersion != null ? baseVersion : (initial ? "-" : "?"))
        .append("\n");
    b.append("Documents: ")
        .append(b2r.documents.isEmpty() ? "-" : String.join(", ", b2r.documents))
        .append("\n");
    b.append("Summary: ")
        .append(files.size())
        .append(" round report(s), ")
        .append(b2r.changes.size())
        .append(" change(s) from the base in ")
        .append(b2r.sections.size())
        .append(" section(s), ")
        .append(
            initial ? "not checked (initial development)" : escaped.size() + " escaped")
        .append(
            uncovered.isEmpty()
                ? ""
                : "; not covered, no YAML of record: " + String.join(", ", uncovered))
        .append("\n\n");
    b.append("## <!--[FILES]--> Files\n\n");
    b.append("The files of the report, in order.\n\n");
    for (int k = 0; k < read.size(); k++) {
      SpecChangeReport r = read.get(k);
      String f = files.get(k).getKey();
      b.append("- [")
          .append(f)
          .append("](")
          .append(f)
          .append("): ")
          .append(r.round())
          .append(r.step() == null ? "" : ", step " + r.step())
          .append(", ")
          .append(r.fromCommit())
          .append(" → ")
          .append(r.toCommit())
          .append(", ")
          .append(r.changes().size())
          .append(" change(s)")
          .append(planning(r.planningWrites().size()))
          .append("\n");
    }
    Map<String, Integer> counts = diff.counts();
    b.append("- [base-to-release.change-report.md](base-to-release.change-report.md): ")
        .append(baseVersion != null ? baseVersion : "nothing")
        .append(" → ")
        .append(version)
        .append(", ")
        .append(b2r.changes.size())
        .append(" change(s) (")
        .append(counts.get("added"))
        .append(" added, ")
        .append(counts.get("removed"))
        .append(" removed, ")
        .append(counts.get("moved"))
        .append(" moved, ")
        .append(counts.get("changed"))
        .append(" changed)")
        .append(planning(b2r.planningWrites.size()))
        .append("\n");
    b.append("- [generated-artefacts.md](generated-artefacts.md): the generated artefacts\n\n");
    b.append("## <!--[COMPLETENESS]--> Completeness\n\n");
    if (initial) {
      b.append(
          "Not checked: an initial development has no base, and its documents "
              + "were written before its first round.\n");
    } else if (escaped.isEmpty()) {
      b.append("Every change from the base is covered by a round report (")
          .append(b2r.changes.size())
          .append(" change(s)).\n");
    } else {
      b.append(escaped.size())
          .append(" of ")
          .append(b2r.changes.size())
          .append(" change(s) from the base are in no round report (escapedChange):\n\n");
      for (SpecEscapedChange e : escaped) {
        b.append("- ").append(e.message()).append("\n");
      }
    }
    b.append("\n## <!--[ARTEFACTS]--> Generated Artefacts\n\n");
    if (parts.isEmpty()) {
      b.append("No part of the generated artefacts was given.\n");
    } else {
      b.append("What `generated-artefacts.md` covers:\n\n");
      for (SpecReleaseArtefactPart a : parts) {
        b.append("- ")
            .append(a.part)
            .append(": ")
            .append(a.given ? a.summary : "not given — " + a.summary)
            .append("\n");
      }
    }

    return new SpecReleaseReport(
        files, b2r, diff, escaped, !initial, parts, b.toString(), uncovered);
  }

  private static String idKey(
      Object document, Object chain, Object section, Object path, Object field) {
    if (!(chain instanceof String) || ((String) chain).isEmpty()) {
      return null;
    }
    if (!(section instanceof String) || !(path instanceof String)) {
      return null;
    }
    String s = (String) section;
    String p = (String) path;
    if (!p.equals(s) && !p.startsWith(s + "/")) {
      return null;
    }
    return document + "\u0001" + chain + "\u0001" + p.substring(s.length()) + "\u0001" + field;
  }

  private static String planning(int n) {
    return n == 0 ? "" : ", " + n + " planning write(s)";
  }
}
