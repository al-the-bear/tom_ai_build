/* The release-folder tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE;
 * `tom_specs_model_rules.md` §2.7), included by tests/conformance.c:
 * spec_create_release_folder — the base's documents stripped of their
 * heading change ids, the new `PRM` with its release part and the base's open
 * state, and the refusals — `release_folder_cases.json`, replayed as the Dart
 * reference (`release_folder_case_runner.dart`) replays it: every case's
 * outcome against its `expect` (compact JSON, key order included), and the
 * log of the outcomes — `golden/release_folder/c.log` — against the committed
 * file and byte for byte against `golden/release_folder/dart.log`.
 *
 * `UPDATE_RELEASE_FOLDER=1` rewrites `c.log` from the outcomes.
 *
 * The cases use the release tier's model and documents (RelCtx). A document
 * of a case is `{name, file, edits}`: the corpus file read from YAML, its
 * `edits` (`formField`, `embedded`, `raw`, `changes`, `clear`, `addItem`)
 * applied in order. */

#include "spec_release_folder.h"

/* A JSON string of `s` (owned, freed). */
static char *cj_str_owned(char *s) {
  char *v = som_json_encode_str(s);
  free(s);
  return v;
}

/* `text` (owned, freed) parsed. */
static SomJson *cj_parse_owned(char *text) {
  SomJson *v = cj_parse(text);
  free(text);
  return v;
}

/* The document `d` (`{name, file, edits}`) of a case, read and edited
 * (heap). Shared with the change-set tier. */
static SpecDocument *rlf_load(RelCtx *ctx, const SomJson *d) {
  SpecDocument *doc = rel_load(ctx, som_json_str_or(d, "file"));
  const SomJson *edits = som_json_get(d, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(doc, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(doc, p, som_json_get(e, "value"), ctx->model, NULL,
                        NULL);
    } else if (strcmp(op, "raw") == 0) {
      spec_document_set_content_raw(doc, p, som_json_str_or(e, "value"));
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(doc, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(doc, p);
    } else if (strcmp(op, "addItem") == 0) {
      free(spec_document_add_list_item_with_section_id(
          doc, p, som_json_str_or(e, "sectionId"), NULL));
    } else if (strcmp(op, "content") == 0) {
      spec_document_set_content(doc, p, som_json_str_or(e, "value"));
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return doc;
}

/* The YAML of `doc` under the tree of the first root it populates. Owned. */
static char *rlf_yaml(RelCtx *ctx, const SpecDocument *doc) {
  for (size_t r = 0; r < ctx->model->roots_len; r++) {
    if (spec_document_has_values_under(doc, ctx->model->roots[r].section_id))
      return rel_encode(doc, rel_tree(ctx, ctx->model->roots[r].type));
  }
  fprintf(stderr, "a document without a root\n");
  exit(3);
}

/* Releases read from `{name, file, edits}` documents, one set each. */
typedef struct {
  size_t len;
  SpecDocument **docs;
  SpecDocumentSet *sets;
  SpecRelease *releases;
  const SpecRelease **ptrs;
} RlfReleases;

static void rlf_releases(RelCtx *ctx, const SomJson *rs, RlfReleases *out) {
  size_t n = som_json_array_len(rs);
  out->len = n;
  out->docs = calloc(n + 1, sizeof(SpecDocument *));
  out->sets = calloc(n + 1, sizeof(SpecDocumentSet));
  out->releases = calloc(n + 1, sizeof(SpecRelease));
  out->ptrs = calloc(n + 1, sizeof(SpecRelease *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *r = som_json_array_at(rs, i);
    out->docs[i] = rlf_load(ctx, r);
    SpecNamedDocument named = {som_json_str_or(r, "name"), out->docs[i]};
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    if (!spec_document_set_new(ctx->model, &named, 1, &out->sets[i], &e) ||
        !spec_release_read(&out->sets[i], &out->releases[i])) {
      fprintf(stderr, "a release without a PRM\n");
      exit(3);
    }
    spec_document_set_error_free(&e);
    out->ptrs[i] = &out->releases[i];
  }
}

static void rlf_releases_free(RlfReleases *r) {
  for (size_t i = 0; i < r->len; i++) {
    spec_release_free(&r->releases[i]);
    spec_document_set_free(&r->sets[i]);
    rel_doc_free(r->docs[i]);
  }
  free(r->docs);
  free(r->sets);
  free(r->releases);
  free(r->ptrs);
}

static char *rlf_run_case(const SomJson *c, RelCtx *ctx) {
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "versions") == 0) {
    const SomJson *pairs = som_json_get(c, "pairs");
    CjOut rows;
    cj_arr(&rows);
    for (size_t i = 0; i < som_json_array_len(pairs); i++) {
      const SomJson *p = som_json_array_at(pairs, i);
      const char *base = som_json_as_str(som_json_array_at(p, 0));
      const char *version = som_json_as_str(som_json_array_at(p, 1));
      int order = spec_compare_release_versions(version, base);
      CjOut row;
      cj_arr(&row);
      cj_push(&row, cj_str(base));
      cj_push(&row, cj_str(version));
      cj_push(&row, cj_str(order < 0    ? "below"
                           : order == 0 ? "equal"
                                        : "above"));
      cj_push(&row, cj_opt_str(spec_release_version_bump(base, version)));
      cj_push(&rows, cj_take(&row));
    }
    cj_put(&o, "rows", cj_take(&rows));
    return cj_take(&o);
  }
  if (strcmp(kind, "create") != 0) {
    fprintf(stderr, "unknown case kind %s\n", kind);
    exit(3);
  }
  const SomJson *request = som_json_get(c, "request");
  const SomJson *b = som_json_get(c, "base");
  SpecReleaseFolderBase base;
  SpecNamedDocument *named = NULL;
  SpecDocument **base_docs = NULL;
  SpecDocument *base_prm = NULL;
  size_t nd = 0;
  int has_base = b != NULL && b->type == SOM_JSON_OBJECT;
  if (has_base) {
    const SomJson *ds = som_json_get(b, "documents");
    nd = som_json_array_len(ds);
    named = calloc(nd + 1, sizeof(SpecNamedDocument));
    base_docs = calloc(nd + 1, sizeof(SpecDocument *));
    for (size_t i = 0; i < nd; i++) {
      const SomJson *d = som_json_array_at(ds, i);
      base_docs[i] = rlf_load(ctx, d);
      named[i].name = som_json_str_or(d, "name");
      named[i].document = base_docs[i];
    }
    base_prm = rlf_load(ctx, som_json_get(b, "prm"));
    base.documents = named;
    base.documents_len = nd;
    base.prm_name = som_json_str_or(som_json_get(b, "prm"), "name");
    base.prm = base_prm;
  }
  RlfReleases releases;
  rlf_releases(ctx, som_json_get(c, "releases"), &releases);
  SpecReleaseFolderRequest q;
  memset(&q, 0, sizeof q);
  q.product = som_json_str_or(request, "product");
  q.version = som_json_str_or(request, "version");
  q.kind = som_json_str_or(request, "kind");
  q.line = cj_str_at(request, "line");
  q.prm_name = cj_str_at(request, "prmName");
  q.date = cj_str_at(request, "date");
  q.author = cj_str_at(request, "author");
  q.base = has_base ? &base : NULL;
  q.releases = releases.ptrs;
  q.releases_len = releases.len;
  SpecReleaseFolder folder;
  SpecReleaseFolderRefusal refusal;
  if (spec_create_release_folder(ctx->model, &q, &folder, &refusal)) {
    cj_put(&o, "refused", som_strdup("null"));
    cj_put(&o, "folder", spec_release_folder_to_json(&folder));
    CjOut docs;
    cj_obj(&docs);
    for (size_t i = 0; i < folder.document_names.len; i++)
      cj_put(&docs, folder.document_names.items[i],
             cj_str_owned(rlf_yaml(ctx, folder.documents[i])));
    cj_put(&o, "documents", cj_take(&docs));
    cj_put(&o, "prm", cj_str_owned(rlf_yaml(ctx, folder.prm)));
    spec_release_folder_free(&folder);
  } else {
    cj_put(&o, "refused", spec_release_folder_refusal_to_json(&refusal));
    cj_put(&o, "folder", som_strdup("null"));
    cj_put(&o, "documents", som_strdup("null"));
    cj_put(&o, "prm", som_strdup("null"));
    spec_release_folder_refusal_free(&refusal);
  }
  rlf_releases_free(&releases);
  for (size_t i = 0; i < nd; i++)
    rel_doc_free(base_docs[i]);
  free(base_docs);
  free(named);
  if (base_prm != NULL)
    rel_doc_free(base_prm);
  return cj_take(&o);
}

/* The ids of a JSON list joined with `,`, `-` when empty; appended. */
static void rlf_ids_into(SomBuf *b, const SomJson *v) {
  if (som_json_array_len(v) == 0) {
    som_buf_putc(b, '-');
    return;
  }
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    cj_dart_into(b, som_json_array_at(v, i));
  }
}

static char *rlf_log(const SomJson *cases, SomJson **outcomes) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM release folders \xE2\x80\x94 "
                   "corpus/release_folder_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    const SomJson *e = outcomes[i];
    const char *kind = som_json_str_or(c, "kind");
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, kind);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(c, "name"));
    som_buf_putc(&b, '\n');
    if (strcmp(kind, "versions") == 0) {
      const SomJson *rows = som_json_get(e, "rows");
      for (size_t k = 0; k < som_json_array_len(rows); k++) {
        const SomJson *r = som_json_array_at(rows, k);
        som_buf_puts(&b, "VERSION");
        for (size_t x = 0; x < 3; x++) {
          som_buf_putc(&b, '\t');
          cj_dart_into(&b, som_json_array_at(r, x));
        }
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_array_at(r, 3));
        som_buf_putc(&b, '\n');
      }
      som_buf_puts(&b, "COUNT\t");
      som_buf_puti(&b, (long long)som_json_array_len(rows));
      som_buf_putc(&b, '\n');
      continue;
    }
    const SomJson *r = som_json_get(e, "refused");
    if (!cj_is_null(r)) {
      som_buf_puts(&b, "REFUSED\t");
      cj_dart_into(&b, som_json_get(r, "code"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, som_json_get(r, "concerns"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, som_json_get(r, "message"));
      som_buf_putc(&b, '\n');
      const SomJson *set = som_json_get(r, "set");
      if (!cj_is_null(set)) {
        som_buf_puts(&b, "SET\t");
        cj_text_into(&b, set);
        som_buf_putc(&b, '\n');
      }
      continue;
    }
    som_buf_puts(&b, "REFUSED\t-\n");
    const SomJson *f = som_json_get(e, "folder");
    const SomJson *rel = som_json_get(f, "release");
    for (size_t k = 0; k < rel->as.object.len; k++) {
      som_buf_puts(&b, "RELEASE\t");
      som_buf_puts(&b, rel->as.object.members[k].key);
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, rel->as.object.members[k].value);
      som_buf_putc(&b, '\n');
    }
    const char *groups[] = {"carried", "left"};
    const char *upper[] = {"CARRIED", "LEFT"};
    for (size_t g = 0; g < 2; g++) {
      const SomJson *m = som_json_get(f, groups[g]);
      for (size_t k = 0; k < m->as.object.len; k++) {
        som_buf_puts(&b, upper[g]);
        som_buf_putc(&b, '\t');
        som_buf_puts(&b, m->as.object.members[k].key);
        som_buf_putc(&b, '\t');
        rlf_ids_into(&b, m->as.object.members[k].value);
        som_buf_putc(&b, '\n');
      }
    }
    const SomJson *st = som_json_get(f, "stripped");
    for (size_t k = 0; k < st->as.object.len; k++) {
      som_buf_puts(&b, "STRIPPED\t");
      som_buf_puts(&b, st->as.object.members[k].key);
      som_buf_putc(&b, '\t');
      rlf_ids_into(&b, st->as.object.members[k].value);
      som_buf_putc(&b, '\n');
    }
    const SomJson *docs = som_json_get(e, "documents");
    for (size_t k = 0; k < docs->as.object.len; k++) {
      som_buf_puts(&b, "DOCUMENT\t");
      som_buf_puts(&b, docs->as.object.members[k].key);
      som_buf_putc(&b, '\t');
      cj_esc_into(&b, som_json_as_str(docs->as.object.members[k].value));
      som_buf_putc(&b, '\n');
    }
    som_buf_puts(&b, "COUNT\t");
    som_buf_puti(&b, (long long)docs->as.object.len);
    som_buf_puts(&b, "\nPRM\t");
    cj_dart_into(&b, som_json_get(f, "prm"));
    som_buf_putc(&b, '\t');
    cj_esc_into(&b, som_json_str_or(e, "prm"));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

/* Replays the cases of `file` with `run`, checking each against its `expect`
 * (compact JSON, key order included) and the log against the goldens.
 * Shared by the tiers of this group. */
static void rlf_tier(Checker *c, const char *file, const char *prefix,
                     const char *dir, const char *update,
                     char *(*run)(const SomJson *, RelCtx *),
                     char *(*log)(const SomJson *, SomJson **)) {
  SomJson *data = read_json(file);
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "%s.%s", prefix, som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, run(kase, &ctx), 1);
  }
  char *text = log(cases, outcomes);
  cj_check_log(c, prefix, dir, text, update);
  free(text);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  rel_ctx_free(&ctx);
  som_json_free(data);
}

static void test_release_folder(Checker *c) {
  rlf_tier(c, "release_folder_cases.json", "releaseFolder", "release_folder",
           "UPDATE_RELEASE_FOLDER", rlf_run_case, rlf_log);
}
