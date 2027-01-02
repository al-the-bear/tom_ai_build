/* The release-report tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MRK-REP), included by
 * tests/conformance.c: `release_report_cases.json` — spec_release_report,
 * the round reports in order, the base-to-release report, the completeness
 * check and the index — replayed as the Dart reference
 * (`release_report_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), every refusal code covered,
 * the log `golden/release_report/c.log` against the committed file and byte
 * for byte against `dart.log`. `UPDATE_RELEASE_REPORT=1` (or
 * `UPDATE_CORPUS=1`) rewrites `c.log`.
 *
 * Uses the helpers of conformance_diff.h (RcyA). */

#include "spec_release_report.h"

typedef struct {
  CmCtx ctx;
  const SomJson *reports;
} RrCtx;

static char *release_report_case(const SomJson *c, void *vctx) {
  RrCtx *rr = vctx;
  CmCtx *ctx = &rr->ctx;
  const SomJson *which = som_json_get(c, "rounds");
  size_t n = som_json_array_len(which);
  SpecNamedReport *rounds = calloc(n + 1, sizeof *rounds);
  for (size_t i = 0; i < n; i++) {
    long long k = 0;
    som_json_as_i64(som_json_array_at(which, i), &k);
    const SomJson *r = som_json_array_at(rr->reports, (size_t)k);
    rounds[i].name = som_json_str_or(r, "name");
    rounds[i].text = som_json_str_or(r, "text");
  }
  const SomJson *base = som_json_get(c, "base");
  int has_base = !cj_is_null(base);
  RcyaDocs base_docs, release;
  memset(&base_docs, 0, sizeof base_docs);
  if (has_base)
    rcya_docs(ctx, base, &base_docs);
  rcya_docs(ctx, som_json_get(c, "release"), &release);
  SpecReleaseArtefactPart artefacts[2] = {
      {"extracts", 0, "no --extracts given"},
      {"ir", 1, "1 file(s), +3 -1 lines"}};
  SomStrList not_covered;
  cj_str_list(som_json_get(c, "notCovered"), &not_covered);
  SpecReleaseReport r;
  SpecReleaseReportRefusal refusal;
  int ok = spec_release_report(
      ctx->rel.model, rounds, n, base_docs.named, base_docs.len, has_base,
      release.named, release.len, "tom_uam", "1.1.0", cj_str_at(c, "kind"),
      cj_str_at(c, "baseVersion"), artefacts, 2, &not_covered, ctx->schemas, &r,
      &refusal);
  CjOut o;
  cj_obj(&o);
  if (ok) {
    cj_put(&o, "refused", som_strdup("null"));
    cj_put(&o, "result", spec_release_report_to_json(&r));
    cj_put(&o, "files", cj_strs(&r.round_files));
    cj_put(&o, "baseToRelease", cj_str(r.base_to_release.report));
    cj_put(&o, "index", cj_str(r.index));
    spec_release_report_free(&r);
  } else {
    CjOut ref;
    cj_obj(&ref);
    cj_put(&ref, "code", cj_str(refusal.code));
    cj_put(&ref, "message", cj_str(refusal.message));
    cj_put(&o, "refused", cj_take(&ref));
    cj_put(&o, "result", som_strdup("null"));
    cj_put(&o, "files", som_strdup("null"));
    cj_put(&o, "baseToRelease", som_strdup("null"));
    cj_put(&o, "index", som_strdup("null"));
  }
  spec_release_report_refusal_free(&refusal);
  som_strlist_free(&not_covered);
  if (has_base)
    rcya_docs_free(&base_docs);
  rcya_docs_free(&release);
  free(rounds);
  return cj_take(&o);
}

static char *release_report_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM release report \xe2\x80\x94 "
                   "corpus/release_report_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    char *line = fmt("CASE\t%zu\t%s\n", i,
                     som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_puts(&b, line);
    free(line);
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT) {
      som_buf_puts(&b, "REFUSED\t");
      som_buf_puts(&b, rcya_s(r, "code"));
      som_buf_putc(&b, '\t');
      rcya_esc(&b, rcya_s(r, "message"));
      som_buf_putc(&b, '\n');
      continue;
    }
    som_buf_puts(&b, "RESULT\t");
    rcya_json(&b, som_json_get(e, "result"));
    som_buf_puts(&b, "\nFILES\t");
    const SomJson *files = som_json_get(e, "files");
    for (size_t k = 0; k < som_json_array_len(files); k++) {
      if (k > 0)
        som_buf_putc(&b, ',');
      cj_dart_into(&b, som_json_array_at(files, k));
    }
    som_buf_puts(&b, "\nBASE-TO-RELEASE\t");
    rcya_esc(&b, rcya_s(e, "baseToRelease"));
    som_buf_puts(&b, "\nINDEX\t");
    rcya_esc(&b, rcya_s(e, "index"));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_release_report(Checker *c) {
  SomJson *data = read_json("release_report_cases.json");
  SomJson *reports_file = read_json(som_json_str_or(data, "reports"));
  RrCtx rr;
  rcya_ctx(&rr.ctx, data);
  rr.reports = som_json_get(reports_file, "reports");
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes =
      rcya_run_cases(c, cases, "releaseReport", release_report_case, &rr);
  SomStrList codes;
  som_strlist_init(&codes);
  for (size_t i = 0; i < n; i++) {
    const SomJson *r = som_json_get(
        som_json_get(som_json_array_at(cases, i), "expect"), "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT)
      rcya_add(&codes, rcya_s(r, "code"));
  }
  const char *all[] = {"notRound", "reportInvalid", "fromDocuments",
                       "toDocuments"};
  check(c, "releaseReport.coverage.refusalCodes", rcya_same_set(&codes, all, 4),
        NULL);
  som_strlist_free(&codes);
  /* Every written report passes its schema with the clitool's schemas. */
  char *clitool = rcya_clitool_schemas();
  for (size_t i = 0; clitool != NULL && i < n; i++) {
    const SomJson *e = som_json_get(som_json_array_at(cases, i), "expect");
    const char *index = cj_str_at(e, "index");
    if (index == NULL)
      continue;
    const char *cname = som_json_str_or(som_json_array_at(cases, i), "name");
    const char *b2r = rcya_s(e, "baseToRelease");
    int planning = strncmp(b2r, "<!-- docspec: change-report/1.2 -->", 35) == 0;
    int counted =
        som_json_get(som_json_get(som_json_get(e, "result"), "baseToRelease"),
                     "planningWrites") != NULL;
    char name[1100];
    snprintf(name, sizeof name, "releaseReport.%s.planningVersion", cname);
    check(c, name, planning == counted, NULL);
    const char *what[] = {"baseToRelease@1.0", "baseToRelease@1.1",
                          "baseToRelease@1.2", "index@1.1", "index@1.2"};
    const char *version[] = {"1.0", "1.1", "1.2", "1.1", "1.2"};
    for (int k = planning ? 2 : 0; k < 5; k++) {
      snprintf(name, sizeof name, "releaseReport.%s.%s", cname, what[k]);
      rcya_check_report(c, clitool, name, version[k], k < 3 ? b2r : index);
    }
  }
  free(clitool);

  char *log = release_report_log(cases, outcomes);
  cj_check_log(c, "releaseReport", "release_report", log,
               rcya_update("UPDATE_RELEASE_REPORT"));
  free(log);
  rcya_outcomes_free(outcomes, n);
  rcya_ctx_free(&rr.ctx);
  som_json_free(reports_file);
  som_json_free(data);
}
