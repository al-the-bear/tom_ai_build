/* The history-reset tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MAJ), included by tests/conformance.c:
 * `major_baseline_cases.json`, its model `major_baseline.meta.json` and its
 * documents, replayed as the Dart reference (`major_baseline_case_runner.dart`)
 * replays them — every case against its `expect` (compact JSON, key order
 * included), every refusal code and document status covered, and the log
 * against `golden/major_baseline/c.log` and byte for byte against `dart.log`.
 * `UPDATE_MAJOR_BASELINE=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`.
 *
 * The helpers shared with the clarification tier (the documents of a case
 * with its edits, the log's value printers) live here. */

#include "spec_major_baseline.h"

/* The documents of `files`, named by file name, with `edits` applied (ops
 * formField, clear, addItem, removeItem). */
static void mb_documents(RelCtx *ctx, const SomJson *files,
                         const SomJson *edits, RelDocs *out) {
  SomStrList names;
  cj_str_list(files, &names);
  rel_documents(ctx, &names, NULL, NULL, out);
  som_strlist_free(&names);
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    SpecDocument *d = NULL;
    for (size_t k = 0; k < out->names.len; k++) {
      if (strcmp(out->names.items[k], som_json_str_or(e, "document")) == 0)
        d = out->docs[k];
    }
    if (d == NULL) {
      fprintf(stderr, "edit of an unknown document %s\n",
              som_json_str_or(e, "document"));
      exit(3);
    }
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(d, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(d, p);
    } else if (strcmp(op, "addItem") == 0) {
      free(spec_document_add_list_item_with_section_id(
          d, p, som_json_str_or(e, "sectionId"), NULL));
    } else if (strcmp(op, "removeItem") == 0) {
      spec_document_remove_list_item(d, p);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
}

/* The named documents of `docs` (borrowed). Free the array. */
static SpecNamedDocument *mb_named(const RelDocs *docs) {
  SpecNamedDocument *named =
      calloc(docs->names.len + 1, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < docs->names.len; i++) {
    named[i].name = docs->names.items[i];
    named[i].document = docs->docs[i];
  }
  return named;
}

/* `-` for null, else the escaped text; appended. */
static void mb_opt(SomBuf *b, const SomJson *v) { cj_opt_into(b, v); }

/* The escaped text of `v`; appended. */
static void mb_esc(SomBuf *b, const SomJson *v) {
  SomBuf t;
  som_buf_init(&t);
  cj_dart_into(&t, v);
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

static void mb_tab(SomBuf *b) { som_buf_putc(b, '\t'); }

static int mb_reachable(void *ctx, const char *revision) {
  return som_strlist_contains((const SomStrList *)ctx, revision);
}

static void mb_part(const SomJson *r, SpecReleasePart *p) {
  memset(p, 0, sizeof *p);
  p->path = "PRM/release/content";
  p->version = cj_str_at(r, "version");
  p->kind = cj_str_at(r, "kind");
  p->status = cj_str_at(r, "status");
  p->tag = cj_str_at(r, "tag");
}

/* The entries of `list` in `doc`: path, id and form (fields sorted). */
static SomJson *mb_entries(const SpecDocument *doc, const char *list) {
  SomJson *a = som_json_new_array();
  const SomStrList *items = spec_document_list_items(doc, list);
  for (size_t i = 0; items != NULL && i < items->len; i++) {
    const char *item = items->items[i];
    char form[1024];
    snprintf(form, sizeof form, "%s/content", item);
    SomStrList names;
    spec_document_form_field_names(doc, form, &names);
    for (size_t x = 1; x < names.len; x++) {
      char *s = names.items[x];
      size_t j = x;
      while (j > 0 && strcmp(names.items[j - 1], s) > 0) {
        names.items[j] = names.items[j - 1];
        j--;
      }
      names.items[j] = s;
    }
    SomJson *fields = som_json_new_object();
    for (size_t k = 0; k < names.len; k++) {
      const char *v = spec_document_form_field(doc, form, names.items[k]);
      som_json_object_put(fields, names.items[k],
                          v == NULL ? som_json_new_null()
                                    : som_json_new_str(v));
    }
    som_strlist_free(&names);
    SomJson *o = som_json_new_object();
    som_json_object_put(o, "path", som_json_new_str(item));
    char *id = spec_item_id_of(doc, item);
    som_json_object_put(o, "id", som_json_new_str(id));
    free(id);
    som_json_object_put(o, "fields", fields);
    som_json_array_push(a, o);
  }
  return a;
}

static char *major_baseline_case(RelCtx *ctx, const SomJson *kase,
                                 const SomJson *files) {
  RelDocs docs;
  mb_documents(ctx, files, som_json_get(kase, "edits"), &docs);
  SpecNamedDocument *named = mb_named(&docs);
  SomStrList reachable;
  cj_str_list(som_json_get(kase, "reachable"), &reachable);
  SpecReleasePart release, previous;
  mb_part(som_json_get(kase, "release"), &release);
  mb_part(som_json_get(kase, "previous"), &previous);
  SpecMajorBaseline r;
  SpecMajorBaselineRefusal refusal;
  SomJson *o;
  if (spec_major_baseline(ctx->model, named, docs.names.len, &release,
                          &previous, mb_reachable, &reachable,
                          som_json_str_or(kase, "deliveryRecord"),
                          som_json_str_or(kase, "date"),
                          cj_str_at(kase, "author"), &r, &refusal)) {
    o = spec_major_baseline_to_json(&r);
    SomJson *written = som_json_new_object();
    for (size_t i = 0; i < r.documents_len; i++) {
      const SpecBaselineDocument *d = &r.documents[i];
      if (d->written != NULL)
        som_json_object_put(written, d->name, mb_entries(d->written, d->list));
    }
    som_json_object_put(o, "written", written);
    spec_major_baseline_free(&r);
  } else {
    o = som_json_new_object();
    som_json_object_put(o, "refused",
                        spec_major_baseline_refusal_to_json(&refusal));
    spec_major_baseline_refusal_free(&refusal);
  }
  som_strlist_free(&reachable);
  free(named);
  rel_docs_free(&docs);
  char *text = cj_text(o);
  som_json_free(o);
  return text;
}

static void major_baseline_log_case(SomBuf *b, size_t i, const SomJson *kase,
                                    const SomJson *e) {
  som_buf_puts(b, "CASE\t");
  som_buf_puti(b, (long long)i);
  mb_tab(b);
  som_buf_puts(b, som_json_str_or(kase, "name"));
  som_buf_putc(b, '\n');
  const SomJson *refused = som_json_get(e, "refused");
  if (refused != NULL && refused->type == SOM_JSON_OBJECT) {
    som_buf_puts(b, "REFUSED\t");
    cj_dart_into(b, som_json_get(refused, "code"));
    mb_tab(b);
    mb_opt(b, som_json_get(refused, "concerns"));
    mb_tab(b);
    mb_esc(b, som_json_get(refused, "message"));
    som_buf_putc(b, '\n');
    const SomJson *entries = som_json_get(refused, "entries");
    for (size_t k = 0; k < som_json_array_len(entries); k++) {
      const SomJson *x = som_json_array_at(entries, k);
      som_buf_puts(b, "UNREACHABLE\t");
      cj_dart_into(b, som_json_get(x, "document"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(x, "id"));
      mb_tab(b);
      mb_opt(b, som_json_get(x, "changeId"));
      som_buf_putc(b, '\n');
    }
    return;
  }
  const SomJson *entry = som_json_get(e, "entry");
  som_buf_puts(b, "BASELINE\t");
  cj_dart_into(b, som_json_get(e, "major"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(e, "release"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(e, "previous"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(e, "tag"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(entry, "id"));
  som_buf_puts(b, "\nENTRY\t");
  cj_dart_into(b, som_json_get(entry, "version"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(entry, "date"));
  mb_tab(b);
  cj_dart_into(b, som_json_get(entry, "changeId"));
  mb_tab(b);
  mb_esc(b, som_json_get(entry, "summary"));
  som_buf_putc(b, '\n');
  const SomJson *written = som_json_get(e, "written");
  const SomJson *documents = som_json_get(e, "documents");
  for (size_t k = 0; k < som_json_array_len(documents); k++) {
    const SomJson *d = som_json_array_at(documents, k);
    som_buf_puts(b, "DOCUMENT\t");
    cj_dart_into(b, som_json_get(d, "name"));
    mb_tab(b);
    cj_dart_into(b, som_json_get(d, "status"));
    mb_tab(b);
    mb_opt(b, som_json_get(d, "entry"));
    mb_tab(b);
    mb_opt(b, som_json_get(d, "author"));
    som_buf_putc(b, '\n');
    const SomJson *dropped = som_json_get(d, "dropped");
    for (size_t x = 0; x < som_json_array_len(dropped); x++) {
      const SomJson *y = som_json_array_at(dropped, x);
      som_buf_puts(b, "DROPPED\t");
      cj_dart_into(b, som_json_get(y, "id"));
      mb_tab(b);
      mb_opt(b, som_json_get(y, "version"));
      mb_tab(b);
      mb_opt(b, som_json_get(y, "changeId"));
      som_buf_putc(b, '\n');
    }
    const SomJson *kept = som_json_get(written, som_json_str_or(d, "name"));
    for (size_t x = 0; x < som_json_array_len(kept); x++) {
      const SomJson *y = som_json_array_at(kept, x);
      const SomJson *f = som_json_get(y, "fields");
      som_buf_puts(b, "KEPT\t");
      cj_dart_into(b, som_json_get(y, "id"));
      mb_tab(b);
      mb_opt(b, som_json_get(f, "version"));
      mb_tab(b);
      mb_opt(b, som_json_get(f, "author"));
      mb_tab(b);
      mb_opt(b, som_json_get(f, "changeId"));
      som_buf_putc(b, '\n');
    }
  }
}

/* The update switch: `UPDATE_CORPUS` when it is set, else `own`. */
static const char *mb_update_switch(const char *own) {
  const char *flag = getenv("UPDATE_CORPUS");
  return flag != NULL && strcmp(flag, "1") == 0 ? "UPDATE_CORPUS" : own;
}

static void test_major_baseline(Checker *c) {
  SomJson *data = read_json("major_baseline_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  som_strlist_init(&ctx.tree_types);
  const SomJson *files = som_json_get(data, "documents");
  const SomJson *cases = som_json_get(data, "cases");
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM history reset at a major — "
                   "corpus/major_baseline_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  SomStrList codes, statuses;
  som_strlist_init(&codes);
  som_strlist_init(&statuses);
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "major_baseline.%s",
             som_json_str_or(kase, "name"));
    SomJson *e =
        cj_expect(c, name, kase, major_baseline_case(&ctx, kase, files), 1);
    major_baseline_log_case(&b, i, kase, e);
    som_json_free(e);
    const SomJson *want = som_json_get(kase, "expect");
    const SomJson *r = som_json_get(want, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT &&
        !som_strlist_contains(&codes, som_json_str_or(r, "code")))
      som_strlist_push_copy(&codes, som_json_str_or(r, "code"));
    const SomJson *ds = som_json_get(want, "documents");
    for (size_t k = 0; k < som_json_array_len(ds); k++) {
      const char *s = som_json_str_or(som_json_array_at(ds, k), "status");
      if (!som_strlist_contains(&statuses, s))
        som_strlist_push_copy(&statuses, s);
    }
  }
  check(c, "major_baseline.every refusal code has a case",
        codes.len == SPEC_MAJOR_BASELINE_REFUSAL_CODE_COUNT, NULL);
  check(c, "major_baseline.every document status has a case",
        statuses.len == SPEC_BASELINE_STATUS_COUNT, NULL);
  som_strlist_free(&codes);
  som_strlist_free(&statuses);
  char *log = som_buf_take(&b);
  cj_check_log(c, "major_baseline", "major_baseline", log,
               mb_update_switch("UPDATE_MAJOR_BASELINE"));
  free(log);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
