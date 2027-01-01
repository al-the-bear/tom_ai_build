import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.function.BiFunction;
import java.util.regex.Pattern;
import tom_som_runtime.Json;
import tom_som_runtime.SomMetaBridge;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecChangeContext;
import tom_som_runtime.SpecChangeMarks;
import tom_som_runtime.SpecChangeRefusal;
import tom_som_runtime.SpecChangeWriter;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentSet;
import tom_som_runtime.SpecDocumentStrip;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecEditor;
import tom_som_runtime.SpecEmbeddedBinding;
import tom_som_runtime.SpecEmbeddedException;
import tom_som_runtime.SpecJsonSchemaChecker;
import tom_som_runtime.SpecListItemMove;
import tom_som_runtime.SpecMarkDecision;
import tom_som_runtime.SpecMarkEntry;
import tom_som_runtime.SpecMarkReport;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecRenameChange;
import tom_som_runtime.SpecReviewAnnotation;
import tom_som_runtime.SpecReviewAnnotationError;
import tom_som_runtime.SpecReviewAnnotationKind;
import tom_som_runtime.SpecReviewAnnotations;
import tom_som_runtime.SpecRoot;
import tom_som_runtime.SpecSchemaResolver;
import tom_som_runtime.SpecStripMerge;
import tom_som_runtime.SpecStripMergeOptions;
import tom_som_runtime.SpecStripMergeResult;
import tom_som_runtime.SpecValidationError;
import tom_som_runtime.SpecValidator;

/**
 * The release-change-marks tier of the conformance corpus (SOM §11.9.3 <i>Release change
 * marks</i>, SOM §11.9.5, SOM §11.9.6, SOM §11.2 {@code changes}): the two case files the Dart
 * reference ({@code tom_som_dart_runtime/test/change_mark_case_runner.dart}) builds, replayed as
 * it replays them:
 *
 * <ul>
 *   <li>{@code corpus/release_mark_cases.json} — the notation read: the change-item token parsed,
 *       listed, validated, never decided in a review; log {@code golden/release_marks/java.log};
 *   <li>{@code corpus/change_write_cases.json} — the write path ({@code SpecChangeWriter}, {@code
 *       changeMarkText}, {@code specChangeMode}) and the writers on it; log {@code
 *       golden/change_write/java.log}.
 * </ul>
 *
 * <p>Every case's outcome is compared with its {@code expect} (compact JSON, key order included),
 * and each log against the committed {@code java.log} and byte for byte against {@code dart.log}.
 * {@code UPDATE_CHANGE_MARKS=1} rewrites both {@code java.log} files from the outcomes.
 *
 * <p>Both files use the model {@code change_marks.meta.json}, the documents {@code
 * change_marks/change_marks.sbp.tomspecs.yaml} and {@code release/release.prm.tomspecs.yaml}, and
 * the schema folder {@code change_schemas/}. A case's {@code edits} are applied plainly, in order,
 * first.
 *
 * <p>Run alone with {@code java -cp build ChangeMarkCaseRunner ../tom_som_conformance/corpus}; the
 * conformance runner runs it as one of its tiers ({@link #run}).
 */
public final class ChangeMarkCaseRunner {
  private ChangeMarkCaseRunner() {}

  /** Records one verdict: its name, whether it holds, and what differs when it does not. */
  public interface Check {
    void check(String name, boolean ok, String detail);
  }

  private static final String SBP_FILE = "change_marks/change_marks.sbp.tomspecs.yaml";
  private static final String PRM_FILE = "release/release.prm.tomspecs.yaml";
  private static final String SCHEMAS_DIR = "change_schemas";
  private static final int LOG_FORMAT = 1;

  private static final Set<String> VALIDATION_CODES =
      Set.of(
          "annotationMalformed",
          "changeTokenWithoutMark",
          "changeTokenMalformed",
          "changeItemInvalid",
          "changesMalformed",
          "embeddedSchema",
          "embeddedParse");

  @SuppressWarnings("unchecked")
  private static Map<String, Object> map(Object o) {
    return o instanceof Map ? (Map<String, Object>) o : null;
  }

  @SuppressWarnings("unchecked")
  private static List<Object> list(Object o) {
    return o instanceof List ? (List<Object>) o : new ArrayList<>();
  }

  private static Object get(Map<String, Object> m, String key) {
    return m == null ? null : m.get(key);
  }

  private static String str(Map<String, Object> m, String key) {
    return (String) get(m, key);
  }

  private static String optStr(Map<String, Object> m, String key) {
    Object v = get(m, key);
    return v instanceof String ? (String) v : null;
  }

  private static List<String> strs(Object v) {
    List<String> out = new ArrayList<>();
    for (Object x : list(v)) {
      out.add(String.valueOf(x));
    }
    return out;
  }

  private static Map<String, Object> o(Object... kv) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (int i = 0; i < kv.length; i += 2) {
      out.put((String) kv[i], kv[i + 1]);
    }
    return out;
  }

  private static String jsonText(Object v) {
    return SpecJsonSchemaChecker.jsonText(v);
  }

  /** What every case is replayed with. */
  static final class Ctx {
    final Path corpusDir;
    final SpecModel model;
    final SpecSchemaResolver schemas;
    private final Map<String, SomMetaTree> trees = new HashMap<>();

    Ctx(Path corpusDir, SpecModel model) {
      this.corpusDir = corpusDir;
      this.model = model;
      this.schemas =
          new SpecSchemaResolver(
              List.of(corpusDir.resolve(SCHEMAS_DIR).toString()), corpusDir.toString(), null);
    }

    SomMetaTree tree(String rootType) {
      return trees.computeIfAbsent(rootType, t -> SomMetaBridge.buildSomMetaTree(model, t));
    }

    String rootOf(String text) {
      for (SpecRoot r : model.roots) {
        Pattern p =
            Pattern.compile(
                "(?m)^\\s*"
                    + Pattern.quote(r.sectionId == null ? "" : r.sectionId)
                    + " "
                    + Pattern.quote(r.type)
                    + ":");
        if (p.matcher(text).find()) {
          return r.type;
        }
      }
      throw new IllegalStateException("no root of the model");
    }

    /** The document of the corpus file {@code file} with {@code edits} applied. */
    SpecDocument load(String file, Object edits) {
      String text;
      try {
        text = read(corpusDir.resolve(file));
      } catch (IOException e) {
        throw new IllegalStateException(e);
      }
      SpecDocument doc = SpecDocument.fromYaml(text, tree(rootOf(text)));
      doc.setEmbeddedBinding(null);
      for (Object eo : list(edits)) {
        Map<String, Object> e = map(eo);
        String p = str(e, "path");
        switch (str(e, "op")) {
          case "content":
            doc.setContent(p, str(e, "value"));
            break;
          case "formField":
            doc.setFormField(p, str(e, "field"), str(e, "value"));
            break;
          case "headline":
            doc.setHeadline(p, str(e, "value"));
            break;
          case "changes":
            doc.setChanges(p, strs(e.get("value")));
            break;
          case "embedded":
            doc.setEmbedded(p, e.get("value"), model, schemas);
            break;
          case "removeItem":
            doc.removeListItem(p);
            break;
          default:
            throw new IllegalStateException("unknown edit " + str(e, "op"));
        }
      }
      return doc;
    }
  }

  /** The store entries of {@code doc}, flattened ({@code content|<path>}, ...). */
  static Map<String, String> stores(SpecDocument doc) {
    Map<String, String> out = new LinkedHashMap<>();
    for (String p : doc.contentPaths()) {
      out.put("content|" + p, doc.content(p));
    }
    for (String p : doc.formPaths()) {
      for (String f : doc.formFieldNames(p)) {
        out.put("forms|" + p + "|" + f, doc.formField(p, f));
      }
    }
    for (String p : doc.headlinePaths()) {
      out.put("headlines|" + p, doc.headline(p));
    }
    for (String p : doc.listPaths()) {
      List<String> parts = new ArrayList<>();
      for (String i : doc.listItems(p)) {
        String id = doc.itemSectionId(i);
        parts.add(id == null ? i : i + "=" + id);
      }
      out.put("lists|" + p, String.join(",", parts));
    }
    for (String p : doc.codeSpecPaths()) {
      out.put("codeSpecs|" + p, doc.codeSpec(p));
    }
    for (String p : doc.unitsPaths()) {
      out.put("units|" + p, doc.units(p));
    }
    for (String p : doc.changesPaths()) {
      out.put("changes|" + p, String.join(",", doc.changes(p)));
    }
    return out;
  }

  /** The entries {@code after} changed against {@code before}, {@code [key, before, after]}. */
  static List<Object> diff(Map<String, String> before, SpecDocument after) {
    Map<String, String> now = stores(after);
    Set<String> keys = new TreeSet<>(before.keySet());
    keys.addAll(now.keySet());
    List<Object> out = new ArrayList<>();
    for (String k : keys) {
      String b = before.get(k);
      String a = now.get(k);
      if (!Objects.equals(b, a)) {
        List<Object> row = new ArrayList<>();
        row.add(k);
        row.add(b);
        row.add(a);
        out.add(row);
      }
    }
    return out;
  }

  private static Map<String, Object> refusal(RuntimeException e) {
    if (e instanceof SpecChangeRefusal) {
      return o("refused", ((SpecChangeRefusal) e).toJson());
    }
    if (e instanceof SpecReviewAnnotationError) {
      return o("error", e.getMessage());
    }
    if (e instanceof SpecEmbeddedException) {
      return o("error", ((SpecEmbeddedException) e).code + ": " + e.getMessage());
    }
    if (e instanceof NullPointerException
        || e instanceof ClassCastException
        || e instanceof IndexOutOfBoundsException) {
      throw e;
    }
    return o("error", e.getMessage());
  }

  private static SpecChangeContext context(Object co) {
    Map<String, Object> c = map(co);
    return new SpecChangeContext(strs(get(c, "changeItems")), optStr(c, "author"), optStr(c, "at"));
  }

  private static int intOf(Object v) {
    return ((Number) v).intValue();
  }

  /** The outcome of case {@code c} of {@code release_mark_cases.json}, as its {@code expect}. */
  static Map<String, Object> runReleaseMarkCase(Map<String, Object> c, Ctx ctx) {
    switch (str(c, "kind")) {
      case "text": {
        String v = str(c, "value");
        String text;
        switch (str(c, "op")) {
          case "acceptAll":
            text = SpecReviewAnnotations.decideAllMarksText(v, true);
            break;
          case "rejectAll":
            text = SpecReviewAnnotations.decideAllMarksText(v, false);
            break;
          case "applyAccept":
            text = SpecReviewAnnotations.applyInlineMarksText(v, true);
            break;
          case "applyReject":
            text = SpecReviewAnnotations.applyInlineMarksText(v, false);
            break;
          case "applyAcceptSkip":
            text = SpecReviewAnnotations.applyInlineMarksText(v, true, true);
            break;
          case "strip":
            text = SpecReviewAnnotations.stripAnnotationsText(v);
            break;
          case "acceptRelease":
            text = SpecReviewAnnotations.acceptReleaseChangesText(v);
            break;
          case "rejectRelease":
            text = SpecReviewAnnotations.rejectReleaseChangesText(v);
            break;
          case "releaseClean":
            text = SpecReviewAnnotations.releaseCleanText(v);
            break;
          case "removeBlocks":
            text = SpecReviewAnnotations.removeAnnotationBlocksText(v);
            break;
          default:
            throw new IllegalStateException("unknown op " + str(c, "op"));
        }
        return o("text", text, "hasReleaseChanges", SpecReviewAnnotations.hasReleaseChangeMarks(v));
      }
      case "list": {
        SpecReviewAnnotations api =
            new SpecReviewAnnotations(ctx.load(str(c, "document"), c.get("edits")), "SBP");
        List<Object> marks = new ArrayList<>();
        for (SpecMarkEntry m : api.listMarks()) {
          marks.add(m.toJson(true));
        }
        List<Object> annotations = new ArrayList<>();
        for (SpecReviewAnnotation a : api.list()) {
          if (a.kind == SpecReviewAnnotationKind.MARK) {
            annotations.add(a.toJson(true));
          }
        }
        return o("marks", marks, "annotations", annotations, "counts", api.counts().toJson());
      }
      case "roundTrip": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        SomMetaTree tree = ctx.tree("D00SolutionBlueprint");
        String yaml = SpecDocumentYaml.encode(d, tree, null);
        String markdown = d.toMarkdown(ctx.model, "D00SolutionBlueprint");
        SpecDocument back = SpecDocument.fromMarkdown(markdown, ctx.model).document;
        String again = SpecDocumentYaml.encode(back, tree, null);
        return o("yaml", yaml, "markdown", markdown, "again", again.equals(yaml));
      }
      case "validate": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        d.setEmbeddedBinding(new SpecEmbeddedBinding(ctx.model));
        List<Object> errors = new ArrayList<>();
        for (SpecValidationError e : SpecValidator.validateDocument(ctx.model, d, ctx.schemas)) {
          if (VALIDATION_CODES.contains(e.code.value)) {
            errors.add(o("path", e.path, "code", e.code.value, "message", e.message));
          }
        }
        return o("errors", errors);
      }
      case "decide": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        Object co = c.get("context");
        SpecReviewAnnotations api =
            new SpecReviewAnnotations(
                d,
                null,
                null,
                null,
                co == null ? null : new SpecChangeWriter(d, context(co), ctx.model, ctx.schemas));
        Map<String, Object> outcome;
        try {
          SpecMarkReport report;
          switch (str(c, "op")) {
            case "acceptAll":
              report = api.acceptAllMarks(optStr(c, "path"));
              break;
            case "rejectAll":
              report = api.rejectAllMarks(optStr(c, "path"));
              break;
            case "removeAll":
              report = api.removeAllAnnotations();
              break;
            case "decideMarks": {
              Map<String, SpecMarkDecision> decisions = new LinkedHashMap<>();
              for (Map.Entry<String, Object> e : map(c.get("decisions")).entrySet()) {
                decisions.put(e.getKey(), SpecMarkDecision.fromValue((String) e.getValue()));
              }
              report = api.decideMarks(decisions, api.revision());
              break;
            }
            case "applyMark":
              api.applyMark(
                  str(c, "path"),
                  optStr(c, "field"),
                  intOf(c.get("index")),
                  Boolean.TRUE.equals(c.get("accept")));
              report = new SpecMarkReport(new ArrayList<>(), new ArrayList<>());
              break;
            default:
              throw new IllegalStateException("unknown op " + str(c, "op"));
          }
          outcome = o("report", report.toJson(true));
        } catch (RuntimeException e) {
          outcome = refusal(e);
        }
        outcome.put("diff", diff(before, d));
        return outcome;
      }
      case "propose": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        SpecReviewAnnotations api = new SpecReviewAnnotations(d);
        Map<String, Object> outcome;
        try {
          outcome =
              o(
                  "result",
                  api.setMarked(
                          str(c, "path"),
                          optStr(c, "field"),
                          str(c, "text"),
                          optStr(c, "author"),
                          optStr(c, "at"))
                      .toJson());
        } catch (RuntimeException e) {
          outcome = refusal(e);
        }
        List<Object> marks = new ArrayList<>();
        for (SpecMarkEntry m : api.listMarks()) {
          marks.add(m.toJson(true));
        }
        outcome.put("marks", marks);
        return outcome;
      }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  /** Applies the writer {@code op} with {@code w} (null: the document plainly) to {@code d}. */
  private static Map<String, Object> writerOp(
      Map<String, Object> op, SpecDocument d, SpecChangeWriter w, Ctx ctx) {
    String p = optStr(op, "path");
    try {
      switch (str(op, "op")) {
        case "setContent":
          if (w == null) {
            d.setContent(p, str(op, "text"));
            return o("plain", d.content(p) == null ? "" : d.content(p));
          }
          return o("result", w.setContent(p, str(op, "text")).toJson());
        case "setFormField":
          if (w == null) {
            d.setFormField(p, str(op, "field"), str(op, "text"));
            String v = d.formField(p, str(op, "field"));
            return o("plain", v == null ? "" : v);
          }
          return o("result", w.setFormField(p, str(op, "field"), str(op, "text")).toJson());
        case "setHeadline":
          if (w == null) {
            d.setHeadline(p, str(op, "text"));
            return o("plain", d.headline(p) == null ? "" : d.headline(p));
          }
          return o("result", w.setHeadline(p, str(op, "text")).toJson());
        case "markAgainst":
          return o("result", w.markAgainst(p, optStr(op, "field"), str(op, "earlier")).toJson());
        case "addListItem": {
          String id = optStr(op, "sectionId");
          return o("path", w == null ? d.addListItem(p, id) : w.addListItem(p, id));
        }
        case "removeListItem":
          return o("ok", w == null ? d.removeListItem(p) : w.removeListItem(p));
        case "moveListItem": {
          int toIndex = intOf(op.get("toIndex"));
          String toList = optStr(op, "toList");
          SpecListItemMove move =
              w == null
                  ? d.moveListItem(ctx.model, p, toIndex, toList)
                  : w.moveListItem(ctx.model, p, toIndex, toList);
          return o("path", move.path);
        }
        case "setItemSectionId":
          if (w == null) {
            d.setItemSectionId(p, str(op, "sectionId"));
          } else {
            w.setItemSectionId(p, str(op, "sectionId"));
          }
          return o("ok", true);
        case "clearSection":
          if (w == null) {
            d.removeValuesUnder(p);
          } else {
            w.clearSection(p);
          }
          return o("ok", true);
        case "setEmbedded":
          if (w == null) {
            d.setEmbedded(p, op.get("value"), ctx.model, ctx.schemas);
          } else {
            w.setEmbedded(p, op.get("value"));
          }
          return o("text", d.content(p) == null ? "" : d.content(p));
        default:
          throw new IllegalStateException("unknown op " + str(op, "op"));
      }
    } catch (IllegalStateException e) {
      if (e.getMessage() != null && e.getMessage().startsWith("unknown op ")) {
        throw e;
      }
      return refusal(e);
    } catch (RuntimeException e) {
      return refusal(e);
    }
  }

  /** The outcome of case {@code c} of {@code change_write_cases.json}, as its {@code expect}. */
  static Map<String, Object> runChangeWriteCase(Map<String, Object> c, Ctx ctx) {
    switch (str(c, "kind")) {
      case "text": {
        return new LinkedHashMap<>(
            SpecReviewAnnotations.changeMarkText(
                    str(c, "current"),
                    str(c, "text"),
                    strs(c.get("changeItems")),
                    optStr(c, "author"),
                    optStr(c, "at"))
                .toJson());
      }
      case "mode": {
        SpecDocument prm = ctx.load(PRM_FILE, c.get("prmEdits"));
        try {
          return o(
              "mode",
              SpecChangeMarks.specChangeMode(
                      SpecChangeMarks.specReleaseOfPrm(ctx.model, prm),
                      Boolean.TRUE.equals(c.get("allowReleased")))
                  .value);
        } catch (SpecChangeRefusal e) {
          return o("refused", e.toJson());
        }
      }
      case "writer": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        SpecChangeWriter w;
        String state;
        try {
          Map<String, Object> prm = map(c.get("prm"));
          Object ctxJson = c.get("context");
          if (prm == null) {
            w = new SpecChangeWriter(d, context(ctxJson), ctx.model, ctx.schemas);
          } else {
            w =
                SpecChangeWriter.forRelease(
                    d,
                    SpecChangeMarks.specReleaseOfPrm(ctx.model, ctx.load(PRM_FILE, prm.get("edits"))),
                    ctxJson == null ? null : context(ctxJson),
                    Boolean.TRUE.equals(prm.get("allowReleased")),
                    ctx.model,
                    ctx.schemas);
          }
          state = w == null ? "plain" : "marked";
        } catch (SpecChangeRefusal e) {
          return o(
              "writer", "refused", "refused", e.toJson(), "outcomes", new ArrayList<>(), "diff",
              new ArrayList<>());
        }
        List<Object> outcomes = new ArrayList<>();
        for (Object op : list(c.get("ops"))) {
          outcomes.add(writerOp(map(op), d, w, ctx));
        }
        return o("writer", state, "outcomes", outcomes, "diff", diff(before, d));
      }
      case "editor": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        SpecEditor editor =
            SpecEditor.forModel(
                d,
                ctx.model,
                ctx.schemas,
                new SpecChangeWriter(d, context(c.get("context")), ctx.model, ctx.schemas));
        List<Object> outcomes = new ArrayList<>();
        for (Object opo : list(c.get("ops"))) {
          Map<String, Object> op = map(opo);
          String p = str(op, "path");
          try {
            switch (str(op, "op")) {
              case "setValue":
                editor.setValue(p, op.get("value"));
                outcomes.add(o("ok", true));
                break;
              case "setFormValue":
                editor.setFormValue(p, str(op, "field"), op.get("value"));
                outcomes.add(o("ok", true));
                break;
              case "setHeadline":
                editor.setHeadline(p, optStr(op, "value"));
                outcomes.add(o("ok", true));
                break;
              case "addListItem":
                outcomes.add(o("path", editor.addListItem(p, optStr(op, "sectionId"))));
                break;
              case "removeListItem":
                outcomes.add(o("ok", editor.removeListItem(p)));
                break;
              case "moveListItem":
                outcomes.add(
                    o(
                        "path",
                        editor.moveListItem(p, intOf(op.get("toIndex")), optStr(op, "toList")).path));
                break;
              case "clearSection":
                editor.clearSection(p);
                outcomes.add(o("ok", true));
                break;
              default:
                throw new IllegalStateException("unknown op " + str(op, "op"));
            }
          } catch (SpecChangeRefusal e) {
            outcomes.add(o("refused", e.toJson()));
          }
        }
        return o("outcomes", outcomes, "diff", diff(before, d));
      }
      case "annotations": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        SpecReviewAnnotations api =
            new SpecReviewAnnotations(
                d,
                null,
                null,
                null,
                new SpecChangeWriter(d, context(c.get("context")), ctx.model, ctx.schemas));
        List<Object> outcomes = new ArrayList<>();
        for (Object opo : list(c.get("ops"))) {
          Map<String, Object> op = map(opo);
          try {
            Object r =
                "setMarked".equals(str(op, "op"))
                    ? api.setMarked(str(op, "path"), optStr(op, "field"), str(op, "text")).toJson()
                    : api.markAgainst(str(op, "path"), optStr(op, "field"), str(op, "earlier"))
                        .toJson();
            outcomes.add(o("result", r));
          } catch (SpecChangeRefusal e) {
            outcomes.add(o("refused", e.toJson()));
          }
        }
        return o("outcomes", outcomes, "diff", diff(before, d));
      }
      case "adopt": {
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        SpecDocument view = SpecChangeWriter.releaseView(d, ctx.model, null);
        SpecDocument after = new SpecDocument();
        after.loadJson(view.toJson());
        for (Object op : list(c.get("viewOps"))) {
          writerOp(map(op), after, null, ctx);
        }
        Map<String, String> renamed = new LinkedHashMap<>();
        Map<String, Object> r = map(c.get("renamed"));
        if (r != null) {
          for (Map.Entry<String, Object> e : r.entrySet()) {
            renamed.put(e.getKey(), String.valueOf(e.getValue()));
          }
        }
        Map<String, Object> outcome = new LinkedHashMap<>();
        try {
          new SpecChangeWriter(d, context(c.get("context")), ctx.model, ctx.schemas)
              .adopt(after, view, renamed);
        } catch (SpecChangeRefusal e) {
          outcome.put("refused", e.toJson());
        }
        outcome.put("diff", diff(before, d));
        return outcome;
      }
      case "renameId": {
        Map<String, Object> edits = map(c.get("edits"));
        Map<String, SpecDocument> docs = new LinkedHashMap<>();
        for (String f : List.of(SBP_FILE, PRM_FILE)) {
          String name = f.substring(f.lastIndexOf('/') + 1);
          docs.put(name, ctx.load(f, get(edits, name)));
        }
        Map<String, Map<String, String>> before = new LinkedHashMap<>();
        for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
          before.put(e.getKey(), stores(e.getValue()));
        }
        List<Map.Entry<String, SpecDocument>> entries = new ArrayList<>();
        for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
          entries.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
        }
        SpecDocumentSet set = new SpecDocumentSet(ctx.model, entries);
        List<SpecRenameChange> changes =
            SpecDocumentSet.renameId(
                set, str(c, "from"), str(c, "to"), context(c.get("context")));
        Map<String, Object> diffs = new LinkedHashMap<>();
        for (Map.Entry<String, SpecDocument> e : docs.entrySet()) {
          diffs.put(e.getKey(), diff(before.get(e.getKey()), e.getValue()));
        }
        List<Object> cj = new ArrayList<>();
        for (SpecRenameChange x : changes) {
          cj.add(x.toJson());
        }
        return o("changes", cj, "diffs", diffs);
      }
      case "stripMerge": {
        // A readable rendition of the document (the switches of the case), edited with
        // `readableEdits` and merged back: with `context` as a release in work (the merged values
        // release change marks), without one plainly (the initial development).
        SpecDocument d = ctx.load(str(c, "document"), c.get("edits"));
        Map<String, String> before = stores(d);
        String readable =
            SpecDocumentStrip.strip(d, ConformanceRunner.stripOptions(c), ctx.model, null, null)
                .readable;
        Object ctxJson = c.get("context");
        SpecStripMergeResult r =
            SpecStripMerge.merge(
                d,
                ConformanceRunner.applyCaseEdits(readable, c.get("readableEdits")),
                new SpecStripMergeOptions(ctx.model)
                    .changes(ctxJson == null ? null : context(ctxJson)));
        return o(
            "exitCode",
            r.exitCode(),
            "report",
            new ArrayList<Object>(r.report()),
            "diff",
            diff(before, r.document == null ? d : r.document));
      }
      default:
        throw new IllegalStateException("unknown case kind " + str(c, "kind"));
    }
  }

  // --- the logs ----------------------------------------------------------------------------------

  private static String esc(String s) {
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t");
  }

  private static String field(Object v) {
    if (v == null) {
      return "-";
    }
    if (v instanceof String) {
      return esc((String) v);
    }
    if (v instanceof Boolean) {
      return v.toString();
    }
    if (v instanceof Integer || v instanceof Long) {
      return v.toString();
    }
    return jsonText(v);
  }

  /**
   * The log of {@code cases} (of the file {@code file}), as {@code changeMarksLog} of the Dart
   * runner writes it: a header, then per case a {@code CASE} line and one line per key of its
   * outcome, in order.
   */
  @SuppressWarnings("unchecked")
  static String changeMarksLog(String file, List<Object> cases, List<Map<String, Object>> outcomes) {
    StringBuilder b = new StringBuilder();
    java.util.function.Consumer<String> w = line -> b.append(line).append('\n');
    w.accept("# TomSpecs SOM release change marks — corpus/" + file + ".");
    w.accept("# Dart and TypeScript must emit byte-identical output.");
    w.accept("FORMAT\t" + LOG_FORMAT);
    for (int i = 0; i < cases.size(); i++) {
      Map<String, Object> c = map(cases.get(i));
      w.accept("CASE\t" + i + "\t" + str(c, "kind") + "\t" + esc(str(c, "name")));
      Map<String, Object> e = (Map<String, Object>) Json.parse(jsonText(outcomes.get(i)));
      for (Map.Entry<String, Object> en : e.entrySet()) {
        String key = en.getKey();
        Object value = en.getValue();
        if (key.equals("diff")) {
          List<Object> l = list(value);
          for (Object d : l) {
            List<Object> r = list(d);
            w.accept("DIFF\t" + field(r.get(0)) + "\t" + field(r.get(1)) + "\t" + field(r.get(2)));
          }
          w.accept("DIFFS\t" + l.size());
        } else if (key.equals("outcomes")) {
          for (Object x : list(value)) {
            w.accept("OUTCOME\t" + jsonText(x));
          }
        } else if (key.equals("diffs")) {
          for (Map.Entry<String, Object> de : map(value).entrySet()) {
            for (Object d : list(de.getValue())) {
              List<Object> r = list(d);
              w.accept(
                  "DIFF\t" + de.getKey() + "\t" + field(r.get(0)) + "\t" + field(r.get(1)) + "\t"
                      + field(r.get(2)));
            }
          }
        } else {
          w.accept(key + "\t" + field(value));
        }
      }
    }
    return b.toString();
  }

  // --- the tier ----------------------------------------------------------------------------------

  private static String firstDiff(String actual, String expected) {
    String[] a = actual.split("\n", -1);
    String[] e = expected.split("\n", -1);
    for (int i = 0; i < Math.max(a.length, e.length); i++) {
      String x = i < a.length ? a[i] : "<EOF>";
      String y = i < e.length ? e[i] : "<EOF>";
      if (!x.equals(y)) {
        return "first diff at line " + (i + 1) + ": got " + Json.write(x) + " want " + Json.write(y);
      }
    }
    return "";
  }

  private static void runFile(
      Path corpusDir,
      Check check,
      String file,
      String golden,
      String prefix,
      BiFunction<Map<String, Object>, Ctx, Map<String, Object>> run)
      throws IOException {
    Map<String, Object> data = map(Json.parse(read(corpusDir.resolve(file))));
    Ctx ctx =
        new Ctx(
            corpusDir,
            SpecModel.fromJson(map(Json.parse(read(corpusDir.resolve(str(data, "model")))))));
    List<Object> cases = list(data.get("cases"));
    List<Map<String, Object>> outcomes = new ArrayList<>();
    for (Object co : cases) {
      Map<String, Object> c = map(co);
      String name = prefix + "." + str(c, "name");
      Map<String, Object> outcome;
      try {
        outcome = run.apply(c, ctx);
      } catch (RuntimeException e) {
        java.io.StringWriter trace = new java.io.StringWriter();
        e.printStackTrace(new java.io.PrintWriter(trace));
        check.check(name, false, "threw " + trace);
        outcome = new LinkedHashMap<>();
      }
      outcomes.add(outcome);
      if (!outcome.isEmpty()) {
        String got = jsonText(outcome);
        String want = jsonText(c.get("expect"));
        check.check(name, got.equals(want), "got " + got + " want " + want);
      }
    }
    Path dir = corpusDir.getParent().resolve("golden").resolve(golden);
    String log = changeMarksLog(file, cases, outcomes);
    Path ownPath = dir.resolve("java.log");
    if ("1".equals(System.getenv("UPDATE_CHANGE_MARKS"))) {
      Files.createDirectories(dir);
      Files.write(ownPath, log.getBytes(StandardCharsets.UTF_8));
    }
    String own = Files.exists(ownPath) ? read(ownPath) : null;
    check.check(
        prefix + ".log == golden/" + golden + "/java.log",
        log.equals(own),
        own == null ? "java.log is missing (UPDATE_CHANGE_MARKS=1 writes it)" : firstDiff(log, own));
    String dart = read(dir.resolve("dart.log"));
    check.check(
        prefix + ".log == golden/" + golden + "/dart.log", log.equals(dart), firstDiff(log, dart));
  }

  /**
   * Replays {@code release_mark_cases.json} and {@code change_write_cases.json} below {@code
   * corpus}: each case against its {@code expect}, each log against its {@code java.log}
   * (rewritten with {@code UPDATE_CHANGE_MARKS=1}) and against its {@code dart.log}.
   */
  public static void run(Path corpus, Check check) throws IOException {
    Path corpusDir = corpus.toAbsolutePath().normalize();
    runFile(
        corpusDir,
        check,
        "release_mark_cases.json",
        "release_marks",
        "releaseMarks",
        ChangeMarkCaseRunner::runReleaseMarkCase);
    runFile(
        corpusDir,
        check,
        "change_write_cases.json",
        "change_write",
        "changeWrite",
        ChangeMarkCaseRunner::runChangeWriteCase);
  }

  private static String read(Path p) throws IOException {
    return new String(Files.readAllBytes(p), StandardCharsets.UTF_8);
  }

  public static void main(String[] args) throws IOException {
    Path corpus = Paths.get(args.length > 0 ? args[0] : "../tom_som_conformance/corpus");
    int[] passed = {0};
    List<String> failed = new ArrayList<>();
    run(
        corpus,
        (name, ok, detail) -> {
          if (ok) {
            passed[0]++;
          } else {
            failed.add(detail == null || detail.isEmpty() ? name : name + ": " + detail);
          }
        });
    if (!failed.isEmpty()) {
      System.out.println(
          "FAIL: " + failed.size() + "/" + (passed[0] + failed.size()) + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + passed[0] + " change-mark checks passed");
  }
}
