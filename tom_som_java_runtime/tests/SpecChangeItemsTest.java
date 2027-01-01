import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import tom_som_runtime.SpecChangeItemRef;
import tom_som_runtime.SpecChangeItems;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecRelease;
import tom_som_runtime.SpecReleaseChecks;

/**
 * Dependency-free unit tests for the change items of a release ({@link
 * SpecChangeItems}, {@link SpecChangeItemRef}), the heading change ids store of
 * {@link SpecDocument} (SOM §11.2 {@code changes}) and the small helpers of
 * {@link SpecRelease} and {@link SpecReleaseChecks}. The corpus cases are
 * {@code ReleaseCaseRunner}'s; this is a plain {@code main()} that exits 0 on
 * success and 1 on failure.
 */
public final class SpecChangeItemsTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static void eq(String name, Object got, Object want) {
    if (want == null ? got == null : want.equals(got)) {
      passed++;
    } else {
      failed.add(name + ": " + got + " != " + want);
    }
  }

  public static void main(String[] args) {
    // The patterns.
    eq("version.plain", SpecChangeItems.isReleaseVersion("1.4.1"), true);
    eq("version.pre", SpecChangeItems.isReleaseVersion("2.0.0-rc.1"), true);
    eq("version.leadingZero", SpecChangeItems.isReleaseVersion("01.0.0"), false);
    eq("item.plain", SpecChangeItems.isChangeItem("CHI-ITEM-3"), true);
    eq("item.zero", SpecChangeItems.isChangeItem("CHI-ITEM-0"), false);

    SpecChangeItemRef q = SpecChangeItemRef.parse("1.4.1:CHI-ITEM-2");
    eq("ref.version", q.version, "1.4.1");
    eq("ref.id", q.id, "CHI-ITEM-2");
    eq("ref.qualified", q.qualified(), true);
    eq("ref.toString", q.toString(), "1.4.1:CHI-ITEM-2");
    eq("ref.plain", SpecChangeItemRef.parse("CHI-ITEM-7").qualified(), false);
    eq("ref.invalid", SpecChangeItemRef.parse("CI-3"), null);

    // changesProblem names the first problem.
    eq("problem.none", SpecChangeItems.changesProblem(List.of("CHI-ITEM-1", "1.0.0:CHI-ITEM-1")), null);
    eq("problem.empty", SpecChangeItems.changesProblem(List.of("CHI-ITEM-1", "")), "item 2 is empty");
    eq(
        "problem.space",
        SpecChangeItems.changesProblem(List.of(" CHI-ITEM-1")),
        "item 1 (\" CHI-ITEM-1\") holds a space");
    eq(
        "problem.form",
        SpecChangeItems.changesProblem(List.of("CI-3")),
        "item 1 (\"CI-3\") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>");
    eq(
        "problem.twice",
        SpecChangeItems.changesProblem(List.of("CHI-ITEM-2", "CHI-ITEM-2")),
        "item 2 (\"CHI-ITEM-2\") is named twice");

    // The store: set, read, clear, purge, JSON round trip.
    SpecDocument doc = new SpecDocument();
    doc.setChanges("SBP/REQS", List.of("CHI-ITEM-1", "1.4.1:CHI-ITEM-2"));
    eq("store.read", doc.changes("SBP/REQS"), List.of("CHI-ITEM-1", "1.4.1:CHI-ITEM-2"));
    eq("store.unset", doc.changes("SBP"), null);
    eq("store.hasValuesUnder", doc.hasValuesUnder("SBP"), true);
    eq("store.notEmpty", doc.isEmpty(), false);
    Map<String, Object> json = doc.toJson();
    eq("store.json", json.get("changes").toString(), "{SBP/REQS=[CHI-ITEM-1, 1.4.1:CHI-ITEM-2]}");
    SpecDocument copy = new SpecDocument();
    copy.loadJson(json);
    eq("store.loadJson", copy.changes("SBP/REQS"), doc.changes("SBP/REQS"));
    doc.removeValuesUnder("SBP");
    eq("store.purged", doc.changesPaths().isEmpty(), true);
    copy.setChanges("SBP/REQS", List.of());
    eq("store.cleared", copy.isEmpty(), true);

    // The release helpers.
    eq("split", SpecRelease.splitReleaseList(" FPE-1, ,FPE-2 "), List.of("FPE-1", "FPE-2"));
    eq("split.null", SpecRelease.splitReleaseList(null), List.of());
    eq("condition.patchA", SpecReleaseChecks.releaseCategoryCondition("patch", "aRequest"), "fixSized");
    eq("condition.none", SpecReleaseChecks.releaseCategoryCondition("initial", "dFix"), null);

    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + (passed + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed + " checks passed");
  }
}
