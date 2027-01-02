import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import tom_som_runtime.SpecChangeContext;
import tom_som_runtime.SpecChangeWriter;
import tom_som_runtime.SpecDocument;

/**
 * The case documents of the release-cycle tiers: a document {@code {name, file, edits}} read
 * from the corpus and edited, as {@code loadCaseDocument} of the Dart and TypeScript round-end
 * runners builds it ({@code tom_som_dart_runtime/test/round_end_case_runner.dart}). Shared by
 * the diff, round-end, release-report, three-way-merge and take-in runners.
 */
public final class CaseDocuments {
  private CaseDocuments() {}

  /** The change time of every marked edit. */
  static final String AT = "2027-03-01T10:00+01:00";

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return (Map<String, Object>) o;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : List.of();
  }

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }

  private static String optStr(Map<String, Object> m, String key) {
    Object v = m.get(key);
    return v instanceof String ? (String) v : null;
  }

  /**
   * The document {@code d} ({@code {name, file, edits}}) of a case, read and edited; a {@code
   * file} of null starts from an empty document.
   */
  static SpecDocument loadCaseDocument(ChangeMarkCaseRunner.Ctx ctx, Object d) {
    Map<String, Object> dm = map(d);
    String file = optStr(dm, "file");
    SpecDocument doc = file == null ? new SpecDocument() : ctx.load(file, List.of());
    for (Object eo : list(dm.get("edits"))) {
      Map<String, Object> e = map(eo);
      String p = (String) e.get("path");
      Object value = e.get("value");
      switch ((String) e.get("op")) {
        case "content":
          doc.setContent(p, (String) value);
          break;
        case "formField":
          doc.setFormField(p, (String) e.get("field"), (String) value);
          break;
        case "headline":
          doc.setHeadline(p, (String) value);
          break;
        case "codeSpec":
          doc.setCodeSpec(p, (String) value);
          break;
        case "units":
          doc.setUnits(p, (String) value);
          break;
        case "changes":
          doc.setChanges(p, strs(value));
          break;
        case "embedded":
          doc.setEmbedded(p, value, ctx.model, ctx.schemas);
          break;
        case "addItem":
          doc.addListItem(p, optStr(e, "sectionId"));
          break;
        case "removeItem":
          doc.removeListItem(p);
          break;
        case "moveItem":
          doc.moveListItem(ctx.model, p, ((Number) e.get("toIndex")).intValue());
          break;
        case "itemId":
          doc.setItemSectionId(p, (String) e.get("sectionId"));
          break;
        case "clear":
          doc.removeValuesUnder(p);
          break;
        case "markContent":
          writer(ctx, doc, e).setContent(p, (String) value);
          break;
        case "markFormField":
          writer(ctx, doc, e).setFormField(p, (String) e.get("field"), (String) value);
          break;
        case "markHeadline":
          writer(ctx, doc, e).setHeadline(p, (String) value);
          break;
        case "markAddItem":
          writer(ctx, doc, e).addListItem(p, optStr(e, "sectionId"));
          break;
        case "markRemoveItem":
          writer(ctx, doc, e).removeListItem(p);
          break;
        case "markMoveItem":
          writer(ctx, doc, e).moveListItem(ctx.model, p, ((Number) e.get("toIndex")).intValue());
          break;
        case "markItemId":
          writer(ctx, doc, e).setItemSectionId(p, (String) e.get("sectionId"));
          break;
        case "markEmbedded":
          writer(ctx, doc, e).setEmbedded(p, value);
          break;
        default:
          throw new IllegalStateException("unknown edit " + e.get("op"));
      }
    }
    return doc;
  }

  private static SpecChangeWriter writer(
      ChangeMarkCaseRunner.Ctx ctx, SpecDocument doc, Map<String, Object> e) {
    Object items = e.get("items");
    List<String> ids = items instanceof List ? strs(items) : List.of("CHI-ITEM-3");
    return new SpecChangeWriter(
        doc, new SpecChangeContext(ids, "alice", AT), ctx.model, ctx.schemas);
  }
}
