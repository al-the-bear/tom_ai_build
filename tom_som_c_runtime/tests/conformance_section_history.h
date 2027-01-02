/* The section-history tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND), included by
 * tests/conformance.c: `section_history_cases.json` — the release change
 * marks and conflict blocks of a part (spec_release_change_marks_of,
 * spec_conflict_blocks_of), reading a round report (spec_change_report_read)
 * and a section's history (spec_section_history) — replayed as the Dart
 * reference (`section_history_case_runner.dart`) replays it: every case
 * against its `expect` (compact JSON, key order included), every refusal code
 * covered, the log `golden/section_history/c.log` against the committed file
 * and byte for byte against `dart.log`. `UPDATE_SECTION_HISTORY=1` (or
 * `UPDATE_CORPUS=1`) rewrites `c.log`.
 *
 * Uses the helpers of conformance_diff.h (RcyA). */

#include "spec_section_history.h"

/* The report `i` of the case file's `reports`, read (heap; NULL with
 * `*refusal` when refused). */
static SpecChangeReport *sh_report(const SomJson *reports, size_t i,
                                   SpecSectionHistoryRefusal *refusal) {
  const SomJson *r = som_json_array_at(reports, i);
  SpecChangeReport *out = malloc(sizeof *out);
  if (!spec_change_report_read(som_json_str_or(r, "text"),
                               som_json_str_or(r, "name"), NULL, out,
                               refusal)) {
    free(out);
    return NULL;
  }
  return out;
}

static void sh_report_free(SpecChangeReport *r) {
  if (r == NULL)
    return;
  spec_change_report_free(r);
  free(r);
}

static char *section_history_case(const SomJson *c, void *vctx) {
  const SomJson *reports = vctx;
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "marks") == 0) {
    CjOut rows;
    cj_arr(&rows);
    const SomJson *texts = som_json_get(c, "texts");
    for (size_t i = 0; i < som_json_array_len(texts); i++) {
      const char *t = som_json_as_str(som_json_array_at(texts, i));
      CjOut row, marks;
      cj_arr(&row);
      cj_push(&row, cj_str(t));
      cj_arr(&marks);
      SpecReleaseChangeMarks ms;
      spec_release_change_marks_of(t, &ms);
      for (size_t k = 0; k < ms.len; k++)
        cj_push(&marks, spec_release_change_mark_to_json(&ms.items[k]));
      spec_release_change_marks_free(&ms);
      cj_push(&row, cj_take(&marks));
      SomStrList blocks;
      spec_conflict_blocks_of(t, &blocks);
      cj_push(&row, cj_strs(&blocks));
      som_strlist_free(&blocks);
      cj_push(&rows, cj_take(&row));
    }
    cj_put(&o, "rows", cj_take(&rows));
  } else if (strcmp(kind, "read") == 0) {
    SpecSectionHistoryRefusal refusal;
    long long i = 0;
    som_json_as_i64(som_json_get(c, "report"), &i);
    SpecChangeReport *r = sh_report(reports, (size_t)i, &refusal);
    if (r != NULL) {
      cj_put(&o, "refused", som_strdup("null"));
      CjOut rep, secs;
      cj_obj(&rep);
      cj_put(&rep, "name", cj_str(r->name));
      cj_put(&rep, "data", cj_text(r->data));
      cj_arr(&secs);
      for (size_t k = 0; k < r->sections_len; k++)
        cj_push(&secs, spec_change_report_section_to_json(&r->sections[k]));
      cj_put(&rep, "sections", cj_take(&secs));
      cj_put(&o, "report", cj_take(&rep));
    } else {
      cj_put(&o, "refused", spec_section_history_refusal_to_json(&refusal));
      cj_put(&o, "report", som_strdup("null"));
    }
    spec_section_history_refusal_free(&refusal);
    sh_report_free(r);
  } else if (strcmp(kind, "history") == 0) {
    const SomJson *which = som_json_get(c, "reports");
    size_t n = som_json_array_len(which);
    SpecChangeReport **rs = calloc(n + 1, sizeof *rs);
    SpecSectionHistoryRefusal refusal;
    spec_section_history_refusal_init(&refusal);
    int ok = 1;
    for (size_t k = 0; k < n && ok; k++) {
      long long i = 0;
      som_json_as_i64(som_json_array_at(which, k), &i);
      spec_section_history_refusal_free(&refusal);
      rs[k] = sh_report(reports, (size_t)i, &refusal);
      ok = rs[k] != NULL;
    }
    SpecSectionHistory h;
    memset(&h, 0, sizeof h);
    if (ok) {
      spec_section_history_refusal_free(&refusal);
      ok = spec_section_history(
          (const SpecChangeReport *const *)rs, n, som_json_str_or(c, "section"),
          cj_str_at(c, "chain"), cj_str_at(c, "document"), &h, &refusal);
    }
    if (ok) {
      cj_put(&o, "refused", som_strdup("null"));
      cj_put(&o, "result", spec_section_history_to_json(&h));
      cj_put(&o, "markdown", cj_opt_str(h.markdown));
    } else {
      cj_put(&o, "refused", spec_section_history_refusal_to_json(&refusal));
      cj_put(&o, "result", som_strdup("null"));
      cj_put(&o, "markdown", som_strdup("null"));
    }
    spec_section_history_free(&h);
    spec_section_history_refusal_free(&refusal);
    for (size_t k = 0; k < n; k++)
      sh_report_free(rs[k]);
    free(rs);
  } else {
    fprintf(stderr, "unknown case kind %s\n", kind);
    exit(3);
  }
  return cj_take(&o);
}

static char *section_history_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM section history \xe2\x80\x94 "
                   "corpus/section_history_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    const SomJson *e = expects[i];
    const char *kind = som_json_str_or(c, "kind");
    char *line =
        fmt("CASE\t%zu\t%s\t%s\n", i, kind, som_json_str_or(c, "name"));
    som_buf_puts(&b, line);
    free(line);
    if (strcmp(kind, "marks") == 0) {
      const SomJson *rows = som_json_get(e, "rows");
      for (size_t k = 0; k < som_json_array_len(rows); k++) {
        const SomJson *r = som_json_array_at(rows, k);
        som_buf_puts(&b, "ROW\t");
        rcya_esc(&b, som_json_as_str(som_json_array_at(r, 0)));
        som_buf_putc(&b, '\t');
        rcya_json(&b, som_json_array_at(r, 1));
        som_buf_putc(&b, '\t');
        rcya_json(&b, som_json_array_at(r, 2));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "read") == 0) {
      som_buf_puts(&b, "REFUSED\t");
      rcya_json(&b, som_json_get(e, "refused"));
      som_buf_putc(&b, '\n');
      const SomJson *r = som_json_get(e, "report");
      if (!cj_is_null(r)) {
        som_buf_puts(&b, "DATA\t");
        rcya_json(&b, som_json_get(r, "data"));
        som_buf_puts(&b, "\nSECTIONS\t");
        rcya_json(&b, som_json_get(r, "sections"));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "history") == 0) {
      som_buf_puts(&b, "REFUSED\t");
      rcya_json(&b, som_json_get(e, "refused"));
      som_buf_puts(&b, "\nRESULT\t");
      rcya_json(&b, som_json_get(e, "result"));
      som_buf_puts(&b, "\nMARKDOWN\t");
      const SomJson *md = som_json_get(e, "markdown");
      if (cj_is_null(md))
        som_buf_putc(&b, '-');
      else
        rcya_esc(&b, md->as.str);
      som_buf_putc(&b, '\n');
    }
  }
  return som_buf_take(&b);
}

static void test_section_history(Checker *c) {
  SomJson *data = read_json("section_history_cases.json");
  const SomJson *reports = som_json_get(data, "reports");
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = rcya_run_cases(c, cases, "sectionHistory",
                                      section_history_case, (void *)reports);
  SomStrList codes;
  som_strlist_init(&codes);
  for (size_t i = 0; i < n; i++) {
    const SomJson *r = som_json_get(
        som_json_get(som_json_array_at(cases, i), "expect"), "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT)
      rcya_add(&codes, rcya_s(r, "code"));
  }
  const char *all[] = {"reportInvalid", "notRound", "mixedReleases"};
  check(c, "sectionHistory.coverage.refusalCodes",
        rcya_same_set(&codes, all, 3), NULL);
  som_strlist_free(&codes);
  char *log = section_history_log(cases, outcomes);
  cj_check_log(c, "sectionHistory", "section_history", log,
               rcya_update("UPDATE_SECTION_HISTORY"));
  free(log);
  rcya_outcomes_free(outcomes, n);
  som_json_free(data);
}
