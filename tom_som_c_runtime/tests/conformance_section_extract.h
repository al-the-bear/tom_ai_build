/* The section-extract tier of the conformance corpus (SOM §12.9;
 * `tom_specs_model_rules.md` §9.7.1), included by tests/conformance.c:
 * spec_section_extract_in_set over `section_extract_cases.json` (model
 * `section_extract.meta.json`; documents
 * `section_extract/section_extract.iis.tomspecs.yaml` and the release tier's
 * Blueprint `release/release.sbp.tomspecs.yaml`), replayed as the Dart
 * reference (`section_extract_case_runner.dart`) replays it: the documents
 * loaded as a set, the extract of `path` of `document` taken with the set
 * when `set` is true, and `{referenced, external, fragments, markdown}`
 * compared with `expect` (compact JSON, key order included). */

#include "spec_sync_check.h"

static char *sxc_run_case(const SomJson *c, RelCtx *ctx) {
  SomStrList files;
  cj_str_list(som_json_get(c, "documents"), &files);
  RelDocs docs;
  rel_documents(ctx, &files, NULL, NULL, &docs);
  som_strlist_free(&files);
  SpecDocumentSet set;
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (!rel_set_of(ctx, &docs, 1, &set, &err)) {
    fprintf(stderr, "section_extract: the documents do not form a set\n");
    exit(3);
  }
  spec_document_set_error_free(&err);
  rel_docs_free(&docs);
  const char *name = rel_base_name(som_json_str_or(c, "document"));
  const SpecDocument *doc = spec_document_set_get(&set, name);
  if (doc == NULL) {
    fprintf(stderr, "section_extract: no document %s\n", name);
    exit(3);
  }
  const SomJson *use = som_json_get(c, "set");
  int with_set = use != NULL && use->type == SOM_JSON_BOOL && use->as.boolean;
  SpecSectionExtract x;
  spec_section_extract_in_set(ctx->model, doc, som_json_str_or(c, "path"),
                              with_set ? &set : NULL, &x);

  CjOut o, fs, md, mf;
  cj_obj(&o);
  cj_put(&o, "referenced", cj_strs(&x.referenced));
  cj_put(&o, "external", cj_strs(&x.external));
  cj_arr(&fs);
  cj_obj(&mf);
  for (size_t i = 0; i < x.fragments_len; i++) {
    const SpecExtractFragment *f = &x.fragments[i];
    CjOut e;
    cj_obj(&e);
    cj_put(&e, "name", cj_str(f->name));
    cj_put(&e, "rootType", cj_str(f->root_type));
    cj_put(&e, "referenced", cj_strs(&f->referenced));
    cj_push(&fs, cj_take(&e));
    char *m =
        spec_document_to_markdown(f->document, ctx->model, f->root_type, NULL);
    cj_put(&mf, f->name, cj_str(m != NULL ? m : ""));
    free(m);
  }
  cj_put(&o, "fragments", cj_take(&fs));
  cj_obj(&md);
  char *m = spec_document_to_markdown(
      x.document, ctx->model, spec_document_set_root_of(&set, name), NULL);
  cj_put(&md, "document", cj_str(m != NULL ? m : ""));
  free(m);
  cj_put(&md, "fragments", cj_take(&mf));
  cj_put(&o, "markdown", cj_take(&md));
  spec_section_extract_free(&x);
  spec_document_set_free(&set);
  return cj_take(&o);
}

static void test_section_extract(Checker *c) {
  SomJson *data = read_json("section_extract_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  int across = 0;
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "section_extract.%s",
             som_json_str_or(kase, "name"));
    som_json_free(cj_expect(c, name, kase, sxc_run_case(kase, &ctx), 1));
    across |= som_json_array_len(
                  som_json_get(som_json_get(kase, "expect"), "fragments")) > 0;
  }
  check(c, "section_extract.a case takes an entry from another document",
        across, NULL);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
