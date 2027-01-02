/* The cross-product check tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
 * §9.7.1), included by tests/conformance.c: spec_sync_check over
 * `sync_check_cases.json` (the release tier's model, and
 * `sync_partner.meta.json` for a partner of another model version),
 * replayed as the Dart reference (`sync_check_case_runner.dart`) replays it:
 * every case against its `expect` (compact JSON, key order included), every
 * verdict covered, and the log — `golden/sync_check/c.log` — against the
 * committed file and byte for byte against `golden/sync_check/dart.log`.
 *
 * `UPDATE_SYNC_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_sync_check.h"

/* A document `{file?, edits}` of a case, read (or empty) and edited (heap). */
static SpecDocument *syc_load(RelCtx *ctx, const SomJson *d) {
  const char *file = cj_str_at(d, "file");
  SpecDocument *doc;
  if (file != NULL) {
    doc = rel_load(ctx, file);
  } else {
    doc = calloc(1, sizeof(SpecDocument));
    spec_document_init(doc);
  }
  const SomJson *edits = som_json_get(d, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(doc, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(doc, p);
    } else if (strcmp(op, "addItem") == 0) {
      free(spec_document_add_list_item_with_section_id(
          doc, p, som_json_str_or(e, "sectionId"), NULL));
    } else if (strcmp(op, "itemId") == 0) {
      spec_document_set_item_section_id(doc, p, som_json_str_or(e, "value"),
                                        NULL);
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(doc, p, &v);
      som_strlist_free(&v);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return doc;
}

/* A side's documents and set. */
typedef struct {
  size_t len;
  SpecDocument **docs;
  SpecDocumentSet set;
  SpecSyncSide side;
} SycSide;

static void syc_side(RelCtx *ctx, const SpecModel *partner_model,
                     const SomJson *s, SycSide *out) {
  const SpecModel *model = strcmp(som_json_str_or(s, "model"), "partner") == 0
                               ? partner_model
                               : ctx->model;
  const SomJson *ds = som_json_get(s, "documents");
  out->len = som_json_array_len(ds);
  out->docs = calloc(out->len + 1, sizeof(SpecDocument *));
  SpecNamedDocument *named = calloc(out->len + 1, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < out->len; i++) {
    const SomJson *d = som_json_array_at(ds, i);
    out->docs[i] = syc_load(ctx, d);
    named[i].name = som_json_str_or(d, "name");
    named[i].document = out->docs[i];
  }
  SpecDocumentSetError e;
  spec_document_set_error_init(&e);
  if (!spec_document_set_new(model, named, out->len, &out->set, &e)) {
    fprintf(stderr, "a side's documents do not form a set\n");
    exit(3);
  }
  spec_document_set_error_free(&e);
  free(named);
  out->side.product = som_json_str_or(s, "product");
  out->side.set = &out->set;
  out->side.model_version = NULL;
}

static void syc_side_free(SycSide *s) {
  spec_document_set_free(&s->set);
  for (size_t i = 0; i < s->len; i++)
    rel_doc_free(s->docs[i]);
  free(s->docs);
}

static char *syc_run_case(const SomJson *c, RelCtx *ctx,
                          const SpecModel *partner_model) {
  SycSide ours, partner;
  syc_side(ctx, partner_model, som_json_get(c, "ours"), &ours);
  const SomJson *p = som_json_get(c, "partner");
  int has_partner = p != NULL && p->type == SOM_JSON_OBJECT;
  if (has_partner)
    syc_side(ctx, partner_model, p, &partner);
  const SomJson *a = som_json_get(c, "agreed");
  size_t na = a != NULL && a->type == SOM_JSON_OBJECT ? a->as.object.len : 0;
  SpecSyncAgreed *agreed = calloc(na + 1, sizeof(SpecSyncAgreed));
  SpecDocument **adocs = calloc(na + 1, sizeof(SpecDocument *));
  for (size_t i = 0; i < na; i++) {
    const SomJson *v = a->as.object.members[i].value;
    adocs[i] = syc_load(ctx, som_json_get(v, "document"));
    agreed[i].id = a->as.object.members[i].key;
    agreed[i].document = adocs[i];
    agreed[i].path = som_json_str_or(v, "path");
    agreed[i].model = NULL;
  }
  const SomJson *only = som_json_get(c, "only");
  SomStrList only_list;
  int has_only = only != NULL && only->type == SOM_JSON_ARRAY;
  if (has_only)
    cj_str_list(only, &only_list);
  SpecSyncResult r;
  spec_sync_check(&ours.side, has_partner ? &partner.side : NULL,
                  som_json_str_or(c, "partnerProduct"), agreed, na,
                  has_only ? &only_list : NULL, &r);
  char *json = spec_sync_result_to_json(&r);
  spec_sync_result_free(&r);
  if (has_only)
    som_strlist_free(&only_list);
  for (size_t i = 0; i < na; i++)
    rel_doc_free(adocs[i]);
  free(adocs);
  free(agreed);
  if (has_partner)
    syc_side_free(&partner);
  syc_side_free(&ours);
  return json;
}

static void syc_join(SomBuf *b, const SomJson *v) {
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    cj_dart_into(b, som_json_array_at(v, i));
  }
}

static char *syc_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM cross-product check \xE2\x80\x94 "
                   "corpus/sync_check_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    const SomJson *ss = som_json_get(e, "sections");
    for (size_t k = 0; k < som_json_array_len(ss); k++) {
      const SomJson *s = som_json_array_at(ss, k);
      som_buf_puts(&b, "SECTION\t");
      cj_dart_into(&b, som_json_get(s, "section"));
      som_buf_putc(&b, '\t');
      cj_dart_into(&b, som_json_get(s, "side"));
      som_buf_putc(&b, '\t');
      cj_dart_into(&b, som_json_get(s, "verdict"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, som_json_get(s, "reason"));
      som_buf_putc(&b, '\n');
      const SomJson *es = som_json_get(s, "entries");
      for (size_t x = 0; x < som_json_array_len(es); x++) {
        const SomJson *en = som_json_array_at(es, x);
        som_buf_puts(&b, "ENTRY\t");
        cj_opt_into(&b, som_json_get(en, "path"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(en, "old"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(en, "new"));
        som_buf_putc(&b, '\n');
      }
      const SomJson *nc = som_json_get(s, "notComparable");
      if (som_json_array_len(nc) > 0) {
        SomBuf t;
        som_buf_init(&t);
        syc_join(&t, nc);
        char *joined = som_buf_take(&t);
        som_buf_puts(&b, "NOTCOMPARABLE\t");
        cj_esc_into(&b, joined);
        som_buf_putc(&b, '\n');
        free(joined);
      }
      const SomJson *oi = som_json_get(s, "ourChangeItems");
      const SomJson *pi = som_json_get(s, "partnerChangeItems");
      if (som_json_array_len(oi) > 0 || som_json_array_len(pi) > 0) {
        som_buf_puts(&b, "ITEMS\t");
        if (som_json_array_len(oi) == 0)
          som_buf_putc(&b, '-');
        else
          syc_join(&b, oi);
        som_buf_putc(&b, '\t');
        if (som_json_array_len(pi) == 0)
          som_buf_putc(&b, '-');
        else
          syc_join(&b, pi);
        som_buf_putc(&b, '\n');
      }
    }
    som_buf_puts(&b, "CLEAN\t");
    cj_dart_into(&b, som_json_get(e, "clean"));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_sync_check(Checker *c) {
  SomJson *data = read_json("sync_check_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  SpecModel *partner_model =
      cj_load_model(som_json_str_or(data, "partnerModel"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **expects = calloc(n + 1, sizeof(SomJson *));
  SomStrList verdicts;
  som_strlist_init(&verdicts);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "sync_check.%s", som_json_str_or(kase, "name"));
    expects[i] =
        cj_expect(c, name, kase, syc_run_case(kase, &ctx, partner_model), 1);
    const SomJson *ss = som_json_get(som_json_get(kase, "expect"), "sections");
    for (size_t k = 0; k < som_json_array_len(ss); k++) {
      const char *v = som_json_str_or(som_json_array_at(ss, k), "verdict");
      if (!som_strlist_contains(&verdicts, v))
        som_strlist_push_copy(&verdicts, v);
    }
  }
  int all = verdicts.len == SPEC_SYNC_VERDICT_COUNT;
  for (int k = 0; k < SPEC_SYNC_VERDICT_COUNT; k++)
    all &= som_strlist_contains(&verdicts,
                                spec_sync_verdict_name((SpecSyncVerdict)k));
  char *joined = som_strlist_join(&verdicts, ", ");
  check(c, "sync_check.every verdict has a case", all, joined);
  free(joined);
  som_strlist_free(&verdicts);
  char *log = syc_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "sync_check", "sync_check", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_SYNC_CHECK");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  spec_model_free(partner_model);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
