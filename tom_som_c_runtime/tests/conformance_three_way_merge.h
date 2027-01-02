/* The three-way merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): spec_merge_three_way and
 * spec_split_into_fragments, included by tests/conformance.c. The case file
 * `three_way_merge_cases.json` (its model `change_marks.meta.json`, the
 * document `change_marks/change_marks.sbp.tomspecs.yaml`) is built by the
 * Dart reference (`three_way_merge_case_runner.dart`) and replayed as it
 * replays it: every case's outcome against its `expect` (compact JSON, key
 * order included), every merged document through its YAML, and the log —
 * `golden/three_way_merge/c.log` — against the committed file and byte for
 * byte against `dart.log`. `UPDATE_THREE_WAY_MERGE=1` (or `UPDATE_CORPUS=1`)
 * rewrites `c.log` from the outcomes.
 *
 * The case documents are built as the round-end tier builds them
 * (tw_load_case_document, shared with the take-in tier). Uses the helpers of
 * conformance_release.h and conformance_change_marks.h (CmCtx). */

#include "spec_three_way_merge.h"

/* The change time of every marked edit of a case document. */
#define TW_AT "2027-03-01T10:00+01:00"

/* The document `d` (`{name, file, edits}`) of a case, read and edited; a
 * `file` of null starts from an empty document (heap). */
static SpecDocument *tw_load_case_document(CmCtx *ctx, const SomJson *d) {
  const char *file = cj_str_at(d, "file");
  SpecDocument *doc;
  if (file == NULL) {
    doc = malloc(sizeof *doc);
    spec_document_init(doc);
  } else {
    doc = cm_load(ctx, file, NULL);
  }
  const SomJson *edits = som_json_get(d, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    const SomJson *value = som_json_get(e, "value");
    const char *text = som_json_as_str(value);
    if (strncmp(op, "mark", 4) == 0) {
      SomStrList items;
      const SomJson *named = som_json_get(e, "items");
      if (named != NULL && named->type == SOM_JSON_ARRAY) {
        cj_str_list(named, &items);
      } else {
        som_strlist_init(&items);
        som_strlist_push_copy(&items, "CHI-ITEM-3");
      }
      SpecChangeContext cc = {&items, "alice", TW_AT};
      SpecChangeRefusal err;
      spec_change_refusal_init(&err);
      SpecChangeWriter *w = spec_change_writer_new(
          doc, &cc, ctx->rel.model, ctx->schemas, NULL, NULL, &err);
      if (w == NULL) {
        fprintf(stderr, "writer refused: %s\n", err.message ? err.message : "");
        exit(3);
      }
      SpecChangeMarkedText marked;
      memset(&marked, 0, sizeof marked);
      int ok = 1;
      if (strcmp(op, "markContent") == 0) {
        ok = spec_change_writer_set_value(w, p, NULL, text, &marked, &err);
        spec_change_marked_text_free(&marked);
      } else if (strcmp(op, "markFormField") == 0) {
        ok = spec_change_writer_set_value(w, p, som_json_str_or(e, "field"),
                                          text, &marked, &err);
        spec_change_marked_text_free(&marked);
      } else if (strcmp(op, "markHeadline") == 0) {
        ok = spec_change_writer_set_value(w, p, SPEC_HEADLINE_FIELD, text,
                                          &marked, &err);
        spec_change_marked_text_free(&marked);
      } else if (strcmp(op, "markAddItem") == 0) {
        char *item = spec_change_writer_add_list_item(
            w, p, cj_str_at(e, "sectionId"), &err);
        ok = item != NULL;
        free(item);
      } else if (strcmp(op, "markRemoveItem") == 0) {
        spec_change_writer_remove_list_item(w, p);
      } else if (strcmp(op, "markItemId") == 0) {
        ok = spec_change_writer_set_item_section_id(
            w, p, som_json_str_or(e, "sectionId"), &err);
      } else if (strcmp(op, "markEmbedded") == 0) {
        ok = spec_change_writer_set_embedded(w, p, value, &err);
      } else {
        fprintf(stderr, "unknown edit %s\n", op);
        exit(3);
      }
      if (!ok) {
        fprintf(stderr, "edit %s refused: %s\n", op,
                err.message ? err.message : "");
        exit(3);
      }
      spec_change_refusal_free(&err);
      spec_change_writer_free(w);
      som_strlist_free(&items);
      continue;
    }
    if (strcmp(op, "content") == 0) {
      spec_document_set_content(doc, p, text);
    } else if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(doc, p, som_json_str_or(e, "field"), text);
    } else if (strcmp(op, "headline") == 0) {
      spec_document_set_headline(doc, p, text);
    } else if (strcmp(op, "codeSpec") == 0) {
      spec_document_set_code_spec(doc, p, text);
    } else if (strcmp(op, "units") == 0) {
      spec_document_set_units(doc, p, text);
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(value, &v);
      spec_document_set_changes(doc, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(doc, p, value, ctx->rel.model, ctx->schemas, NULL);
    } else if (strcmp(op, "addItem") == 0) {
      free(spec_document_add_list_item_with_section_id(
          doc, p, cj_str_at(e, "sectionId"), NULL));
    } else if (strcmp(op, "removeItem") == 0) {
      spec_document_remove_list_item(doc, p);
    } else if (strcmp(op, "moveItem") == 0) {
      long long to = 0;
      som_json_as_i64(som_json_get(e, "toIndex"), &to);
      SpecListItemMove mv;
      spec_document_move_list_item(doc, ctx->rel.model, p, to, NULL, &mv, NULL);
      spec_list_item_move_free(&mv);
    } else if (strcmp(op, "itemId") == 0) {
      spec_document_set_item_section_id(doc, p, som_json_str_or(e, "sectionId"),
                                        NULL);
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(doc, p);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return doc;
}

/* A JSON string of the owned `s` (freed). Owned. */
static char *tw_str_owned(char *s) {
  char *j = cj_str(s);
  free(s);
  return j;
}

static void tw_free_document(SpecDocument *d) {
  spec_document_free(d);
  free(d);
}

/* The YAML of `doc`, read with the tree of the model's root it holds values
 * under. Owned. */
static char *tw_yaml(CmCtx *ctx, const SpecDocument *doc) {
  const SpecModel *m = ctx->rel.model;
  for (size_t r = 0; r < m->roots_len; r++) {
    const SpecRoot *root = &m->roots[r];
    if (spec_document_has_values_under(doc, root->section_id ? root->section_id
                                                             : root->type))
      return rel_encode(doc, rel_tree(&ctx->rel, root->type));
  }
  fprintf(stderr, "no root of the model\n");
  exit(3);
}

/* `{clean, merged, conflicts, ...}`. Owned. */
static char *tw_result_json(const SpecThreeWayResult *r) {
  char *report = spec_three_way_report_to_json(&r->report);
  char *out =
      fmt("{\"clean\":%s,%s", spec_three_way_result_clean(r) ? "true" : "false",
          report + 1);
  free(report);
  return out;
}

static char *tw_run_case(const SomJson *c, CmCtx *ctx) {
  const SomMetaTree *tree = rel_tree(&ctx->rel, "D00SolutionBlueprint");
  SpecDocument *base = tw_load_case_document(ctx, som_json_get(c, "base"));
  SpecDocument *theirs = tw_load_case_document(ctx, som_json_get(c, "theirs"));
  SpecThreeWayOptions o;
  spec_three_way_options_init(&o, ctx->rel.model);
  o.path = cj_str_at(c, "path");
  CjOut out;
  cj_obj(&out);
  if (strcmp(som_json_str_or(c, "kind"), "split") == 0) {
    const SomJson *fs = som_json_get(c, "ours");
    size_t n = som_json_array_len(fs);
    SpecAssemblyFragment *frags = calloc(n + 1, sizeof *frags);
    SpecDocument **docs = calloc(n + 1, sizeof *docs);
    for (size_t i = 0; i < n; i++) {
      docs[i] = tw_load_case_document(ctx, som_json_array_at(fs, i));
      frags[i].name = som_json_str_or(som_json_array_at(fs, i), "name");
      frags[i].document = docs[i];
    }
    SpecDocumentAssembly a;
    spec_document_assemble(frags, n, &a);
    if (a.document == NULL) {
      fprintf(stderr, "fragments do not assemble\n");
      exit(3);
    }
    SpecThreeWayResult r;
    spec_merge_three_way(base, a.document, theirs, &o, &r);
    SpecDocument **back = calloc(n + 1, sizeof *back);
    spec_split_into_fragments(ctx->rel.model, r.merged, frags, n, back);
    cj_put(&out, "result", tw_result_json(&r));
    CjOut fo;
    cj_obj(&fo);
    for (size_t i = 0; i < n; i++) {
      cj_put(&fo, frags[i].name, tw_str_owned(rel_encode(back[i], tree)));
      tw_free_document(back[i]);
      tw_free_document(docs[i]);
    }
    cj_put(&out, "fragments", cj_take(&fo));
    free(back);
    spec_three_way_result_free(&r);
    spec_document_assembly_free(&a);
    free(docs);
    free(frags);
  } else {
    SpecDocument *ours = tw_load_case_document(ctx, som_json_get(c, "ours"));
    SpecThreeWayResult r;
    spec_merge_three_way(base, ours, theirs, &o, &r);
    cj_put(&out, "result", tw_result_json(&r));
    cj_put(&out, "yaml", tw_str_owned(rel_encode(r.merged, tree)));
    spec_three_way_result_free(&r);
    tw_free_document(ours);
  }
  tw_free_document(base);
  tw_free_document(theirs);
  return cj_take(&out);
}

/* The update switch of a tier: `flag` or UPDATE_CORPUS. */
static const char *tw_update_flag(const char *flag) {
  const char *c = getenv("UPDATE_CORPUS");
  return c != NULL && strcmp(c, "1") == 0 ? "UPDATE_CORPUS" : flag;
}

/* A log line `<tag>\t<escaped text>`. */
static void tw_line(SomBuf *b, const char *tag, const char *text) {
  som_buf_puts(b, tag);
  som_buf_putc(b, '\t');
  cj_esc_into(b, text);
  som_buf_putc(b, '\n');
}

/* The log of every case, as `threeWayMergeLog` of the Dart runner writes it.
 * Owned. */
static char *tw_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM three-way merge — "
                   "corpus/three_way_merge_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    char head[64];
    snprintf(head, sizeof head, "CASE\t%zu\t", i);
    som_buf_puts(&b, head);
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    char *r = cj_text(som_json_get(e, "result"));
    tw_line(&b, "RESULT", r);
    free(r);
    const SomJson *f = som_json_get(e, "fragments");
    if (f != NULL && f->type == SOM_JSON_OBJECT) {
      for (size_t k = 0; k < f->as.object.len; k++) {
        som_buf_puts(&b, "FRAGMENT\t");
        som_buf_puts(&b, f->as.object.members[k].key);
        som_buf_putc(&b, '\t');
        SomBuf t;
        som_buf_init(&t);
        cj_dart_into(&t, f->as.object.members[k].value);
        char *v = som_buf_take(&t);
        cj_esc_into(&b, v);
        free(v);
        som_buf_putc(&b, '\n');
      }
    } else {
      som_buf_puts(&b, "YAML\t");
      cj_opt_into(&b, som_json_get(e, "yaml"));
      som_buf_putc(&b, '\n');
    }
  }
  return som_buf_take(&b);
}

/* Every YAML text `yaml` reads back to itself with `tree`. */
static void tw_check_yaml(Checker *c, const char *name, const char *yaml,
                          const SomMetaTree *tree) {
  char *err = NULL;
  SpecDocument *d = spec_document_from_yaml(yaml, tree, &err);
  if (d == NULL) {
    check(c, name, 0, err ? err : "does not read");
    free(err);
    return;
  }
  char *again = rel_encode(d, tree);
  char *diff = byte_diff(name, again, yaml);
  check(c, name, strcmp(again, yaml) == 0, diff);
  free(diff);
  free(again);
  tw_free_document(d);
}

static void test_three_way_merge(Checker *c) {
  SomJson *data = read_json("three_way_merge_cases.json");
  CmCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.rel.tree_types);
  ctx.rel.model = cj_load_model(som_json_str_or(data, "model"));
  char *corpus = cj_normalize(g_corpus_dir);
  char *dir = fmt("%s/%s", corpus, som_json_str_or(data, "schemas"));
  const char *dirs[1] = {dir};
  ctx.schemas = spec_schema_resolver_new_bundled(dirs, 1, corpus);
  free(dir);
  free(corpus);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[1024];
    snprintf(name, sizeof name, "threeWayMerge.%s",
             som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, tw_run_case(kase, &ctx), 1);
  }
  const SomMetaTree *tree = rel_tree(&ctx.rel, "D00SolutionBlueprint");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const SomJson *e = som_json_get(kase, "expect");
    const char *y = cj_str_at(e, "yaml");
    const SomJson *f = som_json_get(e, "fragments");
    size_t count =
        (y != NULL) +
        (f != NULL && f->type == SOM_JSON_OBJECT ? f->as.object.len : 0);
    size_t k = 0;
    char name[1200];
    if (y != NULL) {
      if (count > 1)
        snprintf(name, sizeof name, "threeWayMerge.%s.yaml.%zu",
                 som_json_str_or(kase, "name"), k);
      else
        snprintf(name, sizeof name, "threeWayMerge.%s.yaml",
                 som_json_str_or(kase, "name"));
      tw_check_yaml(c, name, y, tree);
      k++;
    }
    for (size_t m = 0;
         f != NULL && f->type == SOM_JSON_OBJECT && m < f->as.object.len;
         m++, k++) {
      if (count > 1)
        snprintf(name, sizeof name, "threeWayMerge.%s.yaml.%zu",
                 som_json_str_or(kase, "name"), k);
      else
        snprintf(name, sizeof name, "threeWayMerge.%s.yaml",
                 som_json_str_or(kase, "name"));
      const char *v = som_json_as_str(f->as.object.members[m].value);
      tw_check_yaml(c, name, v ? v : "", tree);
    }
  }
  char *log = tw_log(cases, outcomes);
  cj_check_log(c, "threeWayMerge", "three_way_merge", log,
               tw_update_flag("UPDATE_THREE_WAY_MERGE"));
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  spec_schema_resolver_free(ctx.schemas);
  rel_ctx_free(&ctx.rel);
  som_json_free(data);
}
