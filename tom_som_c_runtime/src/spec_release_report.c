/* spec_release_report — a release's change report. A port of the Dart
 * reference `spec_release_report.dart`; see include/spec_release_report.h. */
#include "spec_release_report.h"

#include <stdlib.h>
#include <string.h>

#include "spec_rcy_internal.h"
#include "spec_section_history.h"

void spec_release_report_refusal_free(SpecReleaseReportRefusal *r) {
  free(r->message);
  r->message = NULL;
  r->code = NULL;
}

void spec_release_report_free(SpecReleaseReport *r) {
  som_strlist_free(&r->round_files);
  som_strlist_free(&r->round_texts);
  spec_round_end_free(&r->base_to_release);
  spec_diff_free(&r->diff);
  free(r->escaped);
  free(r->artefacts);
  free(r->index);
  som_strlist_free(&r->not_covered);
  memset(r, 0, sizeof *r);
}

static int is_release_fact(const char *path) {
  return rcy_under(path, "PRM/release");
}

static SomJson *jv_str(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static SomJson *escaped_value(const SpecRoundChange *c) {
  const SpecVersionChange *v = &c->change;
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "code", som_json_new_str("escapedChange"));
  som_json_object_put(o, "document", som_json_new_str(c->document));
  som_json_object_put(o, "path", som_json_new_str(v->path));
  som_json_object_put(o, "field", jv_str(v->field));
  som_json_object_put(o, "kind",
                      som_json_new_str(spec_version_change_kind_name(v->kind)));
  som_json_object_put(o, "what",
                      som_json_new_str(spec_version_value_kind_name(v->what)));
  char *field = v->field == NULL ? som_strdup("") : rcy_fmt(" (%s)", v->field);
  char *msg = rcy_fmt("the %s %s at %s%s in %s is in no round report",
                      spec_version_change_kind_name(v->kind),
                      spec_version_value_kind_name(v->what), v->path, field,
                      c->document);
  som_json_object_put(o, "message", som_json_new_str(msg));
  free(field);
  free(msg);
  return o;
}

char *spec_escaped_change_to_json(const SpecRoundChange *c) {
  SomJson *o = escaped_value(c);
  char *out = spec_json_encode(o);
  som_json_free(o);
  return out;
}

char *spec_release_report_to_json(const SpecReleaseReport *r) {
  const SpecRoundEnd *b = &r->base_to_release;
  SomJson *o = som_json_new_object();
  SomJson *rel = som_json_new_object();
  som_json_object_put(rel, "product", jv_str(b->product));
  som_json_object_put(rel, "version", jv_str(b->version));
  som_json_object_put(rel, "kind", jv_str(b->kind));
  som_json_object_put(o, "release", rel);
  SomJson *rounds = som_json_new_array();
  for (size_t i = 0; i < r->round_files.len; i++)
    som_json_array_push(rounds, som_json_new_str(r->round_files.items[i]));
  som_json_object_put(o, "rounds", rounds);
  SomJson *b2r = som_json_new_object();
  som_json_object_put(b2r, "changes",
                      som_json_new_int((long long)b->changes_len));
  som_json_object_put(b2r, "sections",
                      som_json_new_int((long long)b->sections_len));
  som_json_object_put(
      b2r, "unattributed",
      som_json_new_int((long long)spec_round_end_unattributed(b)));
  if (b->planning_writes_len > 0)
    som_json_object_put(b2r, "planningWrites",
                        som_json_new_int((long long)b->planning_writes_len));
  som_json_object_put(o, "baseToRelease", b2r);
  size_t c[SPEC_DIFF_CHANGE_KIND_COUNT];
  size_t total = spec_diff_counts(&r->diff, c);
  SomJson *counts = som_json_new_object();
  for (int k = 0; k < SPEC_DIFF_CHANGE_KIND_COUNT; k++)
    som_json_object_put(counts, spec_diff_change_kind_name(k),
                        som_json_new_int((long long)c[k]));
  som_json_object_put(counts, "total", som_json_new_int((long long)total));
  som_json_object_put(o, "diff", counts);
  SomJson *comp = som_json_new_object();
  som_json_object_put(comp, "checked", som_json_new_bool(r->checked));
  SomJson *esc = som_json_new_array();
  for (size_t i = 0; i < r->escaped_len; i++)
    som_json_array_push(esc, escaped_value(&b->changes[r->escaped[i]]));
  som_json_object_put(comp, "escaped", esc);
  som_json_object_put(o, "completeness", comp);
  SomJson *arts = som_json_new_array();
  for (size_t i = 0; i < r->artefacts_len; i++) {
    SomJson *a = som_json_new_object();
    som_json_object_put(a, "part", som_json_new_str(r->artefacts[i].part));
    som_json_object_put(a, "given", som_json_new_bool(r->artefacts[i].given));
    som_json_object_put(a, "summary",
                        som_json_new_str(r->artefacts[i].summary));
    som_json_array_push(arts, a);
  }
  som_json_object_put(o, "artefacts", arts);
  if (r->not_covered.len > 0) {
    SomJson *nc = som_json_new_array();
    for (size_t i = 0; i < r->not_covered.len; i++)
      som_json_array_push(nc, som_json_new_str(r->not_covered.items[i]));
    som_json_object_put(o, "notCovered", nc);
  }
  char *out = spec_json_encode(o);
  som_json_free(o);
  return out;
}

/* A JSON value as Dart's string interpolation prints it. */
static char *dart_text(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return som_strdup("null");
  if (v->type == SOM_JSON_STR)
    return som_strdup(v->as.str);
  if (v->type == SOM_JSON_BOOL)
    return som_strdup(v->as.boolean ? "true" : "false");
  return spec_json_encode(v);
}

/* The key of a change by its section's chain; NULL when it has none. */
static char *id_key(const char *document, const SomJson *chain,
                    const char *section, const char *path,
                    const char *field_text) {
  if (chain == NULL || chain->type != SOM_JSON_STR || chain->as.str[0] == '\0')
    return NULL;
  if (section == NULL || path == NULL)
    return NULL;
  if (!rcy_under(path, section))
    return NULL;
  return rcy_fmt("%s\x01%s\x01%s\x01%s", document, chain->as.str,
                 path + strlen(section), field_text);
}

static const char *json_s(const SomJson *o, const char *k) {
  return som_json_as_str(som_json_get(o, k));
}

int spec_release_report(const SpecModel *model, const SpecNamedReport *rounds,
                        size_t rounds_len, const SpecNamedDocument *base,
                        size_t base_len, int has_base,
                        const SpecNamedDocument *release, size_t release_len,
                        const char *product, const char *version,
                        const char *kind, const char *base_version,
                        const SpecReleaseArtefactPart *artefacts,
                        size_t artefacts_len, const SomStrList *not_covered,
                        SpecSchemaResolver *schemas, SpecReleaseReport *out,
                        SpecReleaseReportRefusal *refusal) {
  memset(out, 0, sizeof *out);
  refusal->code = NULL;
  refusal->message = NULL;
  som_strlist_init(&out->round_files);
  som_strlist_init(&out->round_texts);
  som_strlist_init(&out->not_covered);

  /* 1. The round reports. */
  SpecChangeReport *read = calloc(rounds_len + 1, sizeof *read);
  size_t read_len = 0;
  int ok = 1;
  for (size_t i = 0; i < rounds_len && ok; i++) {
    SpecSectionHistoryRefusal r;
    if (!spec_change_report_read(rounds[i].text, rounds[i].name, schemas,
                                 &read[read_len], &r)) {
      refusal->code = spec_section_history_refusal_code_name(r.code);
      refusal->message = som_strdup(r.message);
      spec_section_history_refusal_free(&r);
      ok = 0;
      break;
    }
    spec_section_history_refusal_free(&r);
    SpecChangeReport *cr = &read[read_len++];
    const char *k = spec_change_report_str(cr, "kind");
    if (k == NULL || strcmp(k, "round") != 0) {
      refusal->code = "notRound";
      refusal->message = rcy_fmt("%s is a %s report, not a round report",
                                 rounds[i].name, k == NULL ? "null" : k);
      ok = 0;
      break;
    }
    const char *round = spec_change_report_str(cr, "round");
    som_strlist_push(&out->round_files,
                     rcy_fmt("rounds/%02zu_%s.change-report.md", read_len,
                             round == NULL ? "null" : round));
    som_strlist_push_copy(&out->round_texts, rounds[i].text);
  }

  /* 2. Base to release. */
  int initial = !has_base;
  if (ok) {
    SpecRoundEndRefusal r;
    if (!spec_base_to_release_report(
            model, base, has_base ? base_len : 0, release, release_len, product,
            version, kind, base_version, schemas, &out->base_to_release, &r)) {
      refusal->code = spec_round_end_refusal_code_name(r.code);
      refusal->message = som_strdup(r.message);
      ok = 0;
    }
    spec_round_end_refusal_free(&r);
  }
  const char *stamp = NULL;
  if (ok) {
    SpecRoundEnd *b2r = &out->base_to_release;
    stamp = b2r->planning_writes_len == 0 ? SPEC_RELEASE_REPORT_INDEX_DOCSPEC
                                          : SPEC_CHANGE_REPORT_PLANNING_DOCSPEC;
    const char *prefix = "<!-- docspec: change-report/";
    if (rcy_starts(b2r->report, prefix)) {
      const char *p = b2r->report + strlen(prefix);
      while ((*p >= '0' && *p <= '9') || *p == '.')
        p++;
      if (rcy_starts(p, " -->")) {
        char *stamped =
            rcy_fmt("<!-- docspec: %s -->%s", stamp, p + strlen(" -->"));
        free(b2r->report);
        b2r->report = stamped;
      }
    }
    SpecDiffRefusal dr;
    if (!spec_diff(model, base, has_base ? base_len : 0, release, release_len,
                   base_version == NULL ? "(empty)" : base_version, version,
                   SPEC_DIFF_MARKS_ACCEPT, NULL, schemas, &out->diff, &dr)) {
      refusal->code = spec_diff_refusal_code_name(dr.code);
      refusal->message = som_strdup(dr.message);
      ok = 0;
    }
    spec_diff_refusal_free(&dr);
  }
  if (!ok) {
    for (size_t i = 0; i < read_len; i++)
      spec_change_report_free(&read[i]);
    free(read);
    spec_release_report_free(out);
    return 0;
  }
  const SpecRoundEnd *b2r = &out->base_to_release;

  /* 3. Completeness. */
  if (!initial) {
    SomMap covered;
    som_map_init(&covered);
    for (size_t i = 0; i < read_len; i++) {
      const SomJson *changes = spec_change_report_changes(&read[i]);
      for (size_t k = 0; k < som_json_array_len(changes); k++) {
        const SomJson *c = som_json_array_at(changes, k);
        char *doc = dart_text(som_json_get(c, "document"));
        char *field = dart_text(som_json_get(c, "field"));
        const char *paths[2] = {json_s(c, "path"), json_s(c, "fromPath")};
        for (int p = 0; p < 2; p++) {
          if (paths[p] == NULL)
            continue;
          char *key = rcy_fmt("%s\x02%s\x02%s", doc, paths[p], field);
          som_map_set(&covered, key, "");
          free(key);
        }
        char *by_id = id_key(doc, som_json_get(c, "chain"),
                             json_s(c, "section"), json_s(c, "path"), field);
        if (by_id != NULL)
          som_map_set(&covered, by_id, "");
        free(by_id);
        free(doc);
        free(field);
      }
    }
    for (size_t i = 0; i < b2r->changes_len; i++) {
      const SpecRoundChange *c = &b2r->changes[i];
      if (is_release_fact(c->change.path))
        continue;
      const char *field = c->change.field == NULL ? "null" : c->change.field;
      SomJson *chain = som_json_new_str(c->chain);
      char *by_id =
          id_key(c->document, chain, c->change.section, c->change.path, field);
      som_json_free(chain);
      int hit = 0;
      const char *paths[2] = {c->change.path, c->change.from_path};
      for (int p = 0; p < 2 && !hit; p++) {
        if (paths[p] == NULL)
          continue;
        char *key = rcy_fmt("%s\x02%s\x02%s", c->document, paths[p], field);
        hit = som_map_get(&covered, key) != NULL;
        free(key);
      }
      if (!hit && by_id != NULL)
        hit = som_map_get(&covered, by_id) != NULL;
      free(by_id);
      if (!hit) {
        out->escaped =
            realloc(out->escaped, (out->escaped_len + 1) * sizeof(size_t));
        out->escaped[out->escaped_len++] = i;
      }
    }
    som_map_free(&covered);
  }
  out->checked = !initial;
  out->artefacts = calloc(artefacts_len + 1, sizeof *out->artefacts);
  for (size_t i = 0; i < artefacts_len; i++)
    out->artefacts[i] = artefacts[i];
  out->artefacts_len = artefacts_len;
  if (not_covered != NULL)
    for (size_t i = 0; i < not_covered->len; i++)
      som_strlist_push_copy(&out->not_covered, not_covered->items[i]);

  /* 4. The index. */
  SomBuf b;
  som_buf_init(&b);
  char *docs = b2r->documents.len == 0
                   ? som_strdup("-")
                   : som_strlist_join(&b2r->documents, ", ");
  char *nc = out->not_covered.len == 0
                 ? som_strdup("")
                 : som_strlist_join(&out->not_covered, ", ");
  char *nc_text = out->not_covered.len == 0
                      ? som_strdup("")
                      : rcy_fmt("; not covered, no YAML of record: %s", nc);
  char *checked = initial ? som_strdup("not checked (initial development)")
                          : rcy_fmt("%zu escaped", out->escaped_len);
  char *t = rcy_fmt(
      "<!-- docspec: %s -->\n# <!--[CHANGE-REPORT]--> Change Report release: "
      "%s %s\n\n## <!--[REPORT]--> Report\n\nKind: release\nProduct: "
      "%s\nVersion: %s\nBase: %s\nDocuments: %s\nSummary: %zu round "
      "report(s), %zu change(s) from the base in %zu section(s), %s%s\n\n## "
      "<!--[FILES]--> Files\n\nThe files of the report, in order.\n\n",
      stamp, product, version, product, version,
      base_version != NULL ? base_version : (initial ? "-" : "?"), docs,
      out->round_files.len, b2r->changes_len, b2r->sections_len, checked,
      nc_text);
  som_buf_puts(&b, t);
  free(t);
  free(docs);
  free(nc);
  free(nc_text);
  free(checked);
  for (size_t k = 0; k < read_len; k++) {
    const SpecChangeReport *r = &read[k];
    const char *step = spec_change_report_str(r, "step");
    const SomJson *pw = spec_change_report_planning_writes(r);
    size_t npw = som_json_array_len(pw);
    char *st = step == NULL ? som_strdup("") : rcy_fmt(", step %s", step);
    char *pl =
        npw == 0 ? som_strdup("") : rcy_fmt(", %zu planning write(s)", npw);
    const char *round = spec_change_report_str(r, "round");
    const char *fc = spec_change_report_str(r, "fromCommit");
    const char *tc = spec_change_report_str(r, "toCommit");
    t = rcy_fmt("- [%s](%s): %s%s, %s \xe2\x86\x92 %s, %zu change(s)%s\n",
                out->round_files.items[k], out->round_files.items[k],
                round == NULL ? "null" : round, st, fc == NULL ? "null" : fc,
                tc == NULL ? "null" : tc,
                som_json_array_len(spec_change_report_changes(r)), pl);
    som_buf_puts(&b, t);
    free(t);
    free(st);
    free(pl);
  }
  size_t c[SPEC_DIFF_CHANGE_KIND_COUNT];
  spec_diff_counts(&out->diff, c);
  char *pl = b2r->planning_writes_len == 0
                 ? som_strdup("")
                 : rcy_fmt(", %zu planning write(s)", b2r->planning_writes_len);
  t = rcy_fmt("- [base-to-release.change-report.md](base-to-release.change-"
              "report.md): %s \xe2\x86\x92 %s, %zu change(s) (%zu added, %zu "
              "removed, %zu moved, %zu changed)%s\n- "
              "[generated-artefacts.md](generated-artefacts.md): the "
              "generated artefacts\n\n## <!--[COMPLETENESS]--> "
              "Completeness\n\n",
              base_version == NULL ? "nothing" : base_version, version,
              b2r->changes_len, c[0], c[1], c[2], c[3], pl);
  som_buf_puts(&b, t);
  free(t);
  free(pl);
  if (initial) {
    som_buf_puts(&b, "Not checked: an initial development has no base, and "
                     "its documents were written before its first round.\n");
  } else if (out->escaped_len == 0) {
    t = rcy_fmt("Every change from the base is covered by a round report "
                "(%zu change(s)).\n",
                b2r->changes_len);
    som_buf_puts(&b, t);
    free(t);
  } else {
    t = rcy_fmt("%zu of %zu change(s) from the base are in no round report "
                "(escapedChange):\n\n",
                out->escaped_len, b2r->changes_len);
    som_buf_puts(&b, t);
    free(t);
    for (size_t i = 0; i < out->escaped_len; i++) {
      SomJson *e = escaped_value(&b2r->changes[out->escaped[i]]);
      som_buf_puts(&b, "- ");
      som_buf_puts(&b, json_s(e, "message"));
      som_buf_putc(&b, '\n');
      som_json_free(e);
    }
  }
  som_buf_puts(&b, "\n## <!--[ARTEFACTS]--> Generated Artefacts\n\n");
  if (artefacts_len == 0) {
    som_buf_puts(&b, "No part of the generated artefacts was given.\n");
  } else {
    som_buf_puts(&b, "What `generated-artefacts.md` covers:\n\n");
    for (size_t i = 0; i < artefacts_len; i++) {
      const SpecReleaseArtefactPart *a = &artefacts[i];
      t = a->given ? rcy_fmt("- %s: %s\n", a->part, a->summary)
                   : rcy_fmt("- %s: not given \xe2\x80\x94 %s\n", a->part,
                             a->summary);
      som_buf_puts(&b, t);
      free(t);
    }
  }
  out->index = som_buf_take(&b);
  for (size_t i = 0; i < read_len; i++)
    spec_change_report_free(&read[i]);
  free(read);
  return 1;
}
