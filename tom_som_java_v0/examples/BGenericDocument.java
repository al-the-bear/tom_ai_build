// Sample (b) — GENERIC in-memory document access (som_multiplatform_spec_model.md §6).
//
// HAND-AUTHORED — preserved across `generate_som` runs.
//
// Demonstrates editing the *same* document shape as sample (a) using ONLY the
// generic `tom_som_runtime` — string paths, no generated typed classes. This is
// the language-independent core: a sparse, path-keyed store plus the list and
// serialization helpers. Anything the typed facade can express is expressible
// here; the typed facade just makes it type-safe and discoverable.
//
// Compile + run via testkit :test, or directly:
//   javac -d build -sourcepath src:../tom_som_java_runtime/src \
//       examples/BGenericDocument.java
//   java -cp build BGenericDocument

import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_java_v0.TomSomV0Meta;

public final class BGenericDocument {
  private BGenericDocument() {}

  public static void main(String[] args) {
    SpecDocument doc = new SpecDocument();

    // Content leaves are addressed by their full path from the root segment.
    doc.setContent("SBP/content",
        "A platform that unifies our fragmented order systems.");
    doc.setContent("SBP/currentLandscape/content",
        "Three legacy systems with no shared customer record.");

    // A list: append items (each call returns the new item's path), then set a
    // content leaf under each. The list path mirrors the typed facade's
    // `operationalMetrics` accessor (segment `CUOPME-OPER-LST`).
    String listPath = "SBP/currentLandscape/CUOPME-OPER-LST";
    String item0 = doc.addListItem(listPath);
    doc.setContent(item0 + "/content", "Average order turnaround: 4.2 days.");
    String item1 = doc.addListItem(listPath);
    doc.setContent(item1 + "/content", "Manual reconciliation: ~12 hours / week.");

    // Read back generically.
    System.out.println("SBP/content = " + doc.content("SBP/content"));
    System.out.println("list item count = " + doc.listItemCount(listPath));
    for (String itemPath : doc.listItems(listPath)) {
      System.out.println("  " + itemPath + "/content = "
          + doc.content(itemPath + "/content"));
    }

    // The whole document serializes losslessly to JSON …
    System.out.println("\nDocument JSON:");
    System.out.println(Json.writePretty(doc.toJson()));

    // … and to the canonical YAML wire format (stamped with the model version).
    // Hierarchical v2 encoding walks the root's generated metadata tree.
    System.out.println("\nDocument YAML:");
    System.out.println(SpecDocumentYaml.encode(
        doc, TomSomV0Meta.D00SolutionBlueprintMetaTree, "1.0"));
  }
}
