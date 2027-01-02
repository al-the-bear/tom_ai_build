import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecExtractFragment;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecSectionExtract;
import tom_som_runtime.SpecSyncCheck;

/**
 * The section extract across the documents of a set (SOM §12.9; tom_specs rcyfin2), beyond the
 * corpus tier {@code section_extract_cases.json}: an id the section's own document does not hold
 * taken from another document as a fragment, the Blueprint looked in last, {@code external} only
 * the ids no document holds; and {@link SpecSyncCheck#extractBodyDocuments}. A plain {@code
 * main()} that exits 0 on success and 1 on failure.
 */
public final class SpecSectionExtractTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static final String CORPUS = "../tom_som_conformance/corpus/";
  private static final String IIS = "section_extract.iis.tomspecs.yaml";
  private static final String SBP = "release.sbp.tomspecs.yaml";
  private static final String PRM = "release.prm.tomspecs.yaml";
  private static final String ITEM = "IIS/externalInterfaces/EIE-INTE-LST-1";

  private static void eq(String name, Object got, Object want) {
    if (Objects.equals(got, want)) {
      passed++;
    } else {
      failed.add(name + ": got " + got + " want " + want);
    }
  }

  private static String read(String file) throws IOException {
    return new String(Files.readAllBytes(Paths.get(CORPUS + file)), StandardCharsets.UTF_8);
  }

  /**
   * The corpus IIS and Blueprint plus a PRM holding the provider {@code PRV-PROV-1} and, when
   * {@code shadow}, an entry stored under the Blueprint's id {@code FPE-ITEM-1}.
   */
  private static SpecDocumentSet set(SpecModel model, boolean shadow) throws IOException {
    SpecDocumentSet loaded =
        SpecDocumentSet.load(
            model,
            List.of(
                CORPUS + "release/release.sbp.tomspecs.yaml",
                CORPUS + "section_extract/section_extract.iis.tomspecs.yaml"));
    SpecDocument iis = loaded.get(IIS);
    iis.setFormField(ITEM + "/EIE-USES", "errors", "PRV-PROV-1,ERR-EXPORT-LIMIT");
    SpecDocument prm = new SpecDocument();
    String provider = prm.addListItem("PRM/PRV-PROV-LST", "PRV-PROV-1");
    prm.setFormField(provider, "name", "Tom Core");
    if (shadow) {
      String item = prm.addListItem("PRM/PRV-PROV-LST", "FPE-ITEM-1");
      prm.setFormField(item, "name", "The export feature, in full");
    }
    List<Map.Entry<String, SpecDocument>> docs = new ArrayList<>();
    docs.add(new AbstractMap.SimpleImmutableEntry<>(SBP, loaded.get(SBP)));
    docs.add(new AbstractMap.SimpleImmutableEntry<>(PRM, prm));
    docs.add(new AbstractMap.SimpleImmutableEntry<>(IIS, iis));
    return new SpecDocumentSet(model, docs);
  }

  private static List<String> names(SpecSectionExtract x) {
    List<String> out = new ArrayList<>();
    for (SpecExtractFragment f : x.fragments) {
      out.add(f.name + " " + f.rootType + " " + f.referenced);
    }
    return out;
  }

  private static void setLookup(SpecModel model) throws IOException {
    // Each document giving an entry is a fragment, in the set's order; external only the id no
    // document holds.
    SpecDocumentSet s = set(model, false);
    SpecSectionExtract x = SpecSyncCheck.sectionExtract(model, s.get(IIS), ITEM, s);
    eq("own referenced", x.referenced, List.of("IIS/externalInterfaces/EIE-INTE-LST-2"));
    eq("external", x.external, List.of("ERR-EXPORT-LIMIT"));
    eq(
        "fragments in the set's order",
        names(x),
        List.of(
            SBP + " D00SolutionBlueprint [SBP/FPE-ITEM-LST-1]",
            PRM + " D14ProductReleaseManagement [PRM/PRV-PROV-LST-1]"));
    SpecExtractFragment prmFragment = x.fragments.get(1);
    eq("the fragment keeps the entry", prmFragment.document.formField("PRM/PRV-PROV-LST-1", "name"), "Tom Core");
    SpecExtractFragment sbpFragment = x.fragments.get(0);
    eq(
        "the fragment drops what is not referenced",
        sbpFragment.document.formField("SBP/FPE-ITEM-LST-2", "name"),
        null);

    // The Blueprint last: an id another document holds too is taken from that document.
    SpecDocumentSet shadowed = set(model, true);
    SpecSectionExtract y =
        SpecSyncCheck.sectionExtract(model, shadowed.get(IIS), ITEM, shadowed);
    eq(
        "the Blueprint is looked in last",
        names(y),
        List.of(PRM + " D14ProductReleaseManagement [PRM/PRV-PROV-LST-2, PRM/PRV-PROV-LST-1]"));
    eq("external with the shadow", y.external, List.of("ERR-EXPORT-LIMIT"));

    // Without the set, every id the own document lacks is external, no fragment.
    SpecSectionExtract z = SpecSyncCheck.sectionExtract(model, s.get(IIS), ITEM);
    eq(
        "without the set",
        z.external,
        List.of("FPE-ITEM-1", "PRV-PROV-1", "ERR-EXPORT-LIMIT"));
    eq("without the set: no fragment", z.fragments.size(), 0);

    // The section's own document, when the set holds it, is passed over: an extract of the
    // Blueprint gives no fragment of itself.
    SpecSectionExtract w = SpecSyncCheck.sectionExtract(model, s.get(SBP), "SBP/FPE-ITEM-LST-1", s);
    eq("own document passed over", w.fragments.size(), 0);
  }

  private static void bodyDocuments() {
    eq("one document", SpecSyncCheck.extractBodyDocuments("a: 1\n"), List.of("a: 1\n"));
    eq(
        "split at a line that is --- alone",
        SpecSyncCheck.extractBodyDocuments("a: 1\n---\nb: 2\n---\n\n"),
        List.of("a: 1\n", "b: 2\n"));
    eq(
        "the first part always",
        SpecSyncCheck.extractBodyDocuments("---\nb: 2\n"),
        List.of("", "b: 2\n"));
    eq(
        "--- inside a line is no separator",
        SpecSyncCheck.extractBodyDocuments("a: x---\n  ---y\n"),
        List.of("a: x---\n  ---y\n"));
    eq(
        "a separator at the end without a newline",
        SpecSyncCheck.extractBodyDocuments("a: 1\n---"),
        List.of("a: 1\n"));
  }

  public static void main(String[] args) throws IOException {
    SpecModel model = SpecModel.fromJson(Json.parseObject(read("section_extract.meta.json")));
    setLookup(model);
    bodyDocuments();
    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + (passed + failed.size()));
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed + " section extract checks passed");
  }
}
