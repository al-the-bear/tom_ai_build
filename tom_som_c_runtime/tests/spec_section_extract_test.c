/* spec_section_extract_in_set across the documents of a set (SOM §12.9) and
 * spec_extract_body_documents. Reads the section-extract tier's model and
 * documents from `../tom_som_conformance/corpus/` (run from the package
 * root). */
#include "set_test_support.h"

#define CORPUS "../tom_som_conformance/corpus/"
#define IIS_NAME "section_extract.iis.tomspecs.yaml"
#define PRM_NAME "release.prm.tomspecs.yaml"
#define SBP_NAME "release.sbp.tomspecs.yaml"
#define SECTION "IIS/externalInterfaces/EIE-INTE-LST-1"

static int list_is(const SomStrList *l, const char *const *want, size_t n) {
  if (l->len != n)
    return 0;
  for (size_t i = 0; i < n; i++)
    if (strcmp(l->items[i], want[i]) != 0)
      return 0;
  return 1;
}

static SpecModel *load_model(void) {
  char *text = read_file(CORPUS "section_extract.meta.json");
  char *err = NULL;
  SpecModel *m = spec_model_from_json_str(text, &err);
  free(text);
  if (m == NULL) {
    fprintf(stderr, "fatal: model: %s\n", err != NULL ? err : "");
    exit(2);
  }
  return m;
}

static void load_set(const SpecModel *model, SpecDocumentSet *s) {
  const char *files[3] = {CORPUS "release/" SBP_NAME,
                          CORPUS "release/" PRM_NAME,
                          CORPUS "section_extract/" IIS_NAME};
  SpecDocumentSetLoadError err;
  spec_document_set_load_error_init(&err);
  if (!spec_document_set_load(model, files, 3, s, &err)) {
    fprintf(stderr, "fatal: set: %s\n", err.message != NULL ? err.message : "");
    exit(2);
  }
  spec_document_set_load_error_free(&err);
}

static void test_the_blueprint_gives_an_entry(const SpecModel *model) {
  SpecDocumentSet s;
  load_set(model, &s);
  const SpecDocument *iis = spec_document_set_get(&s, IIS_NAME);
  SpecSectionExtract x;
  spec_section_extract_in_set(model, iis, SECTION, &s, &x);
  static const char *const referenced[] = {
      "IIS/externalInterfaces/EIE-INTE-LST-2"};
  static const char *const external[] = {"ERR-EXPORT-LIMIT"};
  static const char *const fpe[] = {"SBP/FPE-ITEM-LST-1"};
  check("blueprint.referenced", list_is(&x.referenced, referenced, 1), NULL);
  check("blueprint.external", list_is(&x.external, external, 1), NULL);
  check("blueprint.one fragment", x.fragments_len == 1, NULL);
  if (x.fragments_len == 1) {
    const SpecExtractFragment *f = &x.fragments[0];
    check("blueprint.fragment name", strcmp(f->name, SBP_NAME) == 0, f->name);
    check("blueprint.fragment root",
          strcmp(f->root_type, "D00SolutionBlueprint") == 0, f->root_type);
    check("blueprint.fragment referenced", list_is(&f->referenced, fpe, 1),
          NULL);
    check("blueprint.fragment keeps the entry",
          spec_document_has_values_under(f->document, "SBP/FPE-ITEM-LST-1"),
          NULL);
  }
  spec_section_extract_free(&x);

  /* Without the set the feature is external too, and no fragment. */
  spec_section_extract(model, iis, SECTION, &x);
  static const char *const both[] = {"FPE-ITEM-1", "ERR-EXPORT-LIMIT"};
  check("no set.external", list_is(&x.external, both, 2), NULL);
  check("no set.no fragment", x.fragments_len == 0, NULL);
  spec_section_extract_free(&x);
  spec_document_set_free(&s);
}

/* An id another document holds as well as the Blueprint is taken from the
 * other document: the Blueprint is looked in last. */
static void test_the_blueprint_last(const SpecModel *model) {
  SpecDocumentSet s;
  load_set(model, &s);
  SpecDocument *prm = spec_document_set_get_mut(&s, PRM_NAME);
  SomStrList lists;
  spec_document_list_paths(prm, &lists);
  const char *item = NULL;
  for (size_t l = 0; l < lists.len && item == NULL; l++) {
    const SomStrList *items = spec_document_list_items(prm, lists.items[l]);
    if (items != NULL && items->len > 0)
      item = items->items[0];
  }
  check("last.a PRM item", item != NULL, NULL);
  char *at = som_strdup(item != NULL ? item : "");
  som_strlist_free(&lists);
  check("last.renamed",
        spec_document_set_item_section_id(prm, at, "FPE-ITEM-1", NULL), at);

  const SpecDocument *iis = spec_document_set_get(&s, IIS_NAME);
  SpecSectionExtract x;
  spec_section_extract_in_set(model, iis, SECTION, &s, &x);
  static const char *const external[] = {"ERR-EXPORT-LIMIT"};
  check("last.external", list_is(&x.external, external, 1), NULL);
  check("last.one fragment", x.fragments_len == 1, NULL);
  if (x.fragments_len == 1) {
    const char *const want[] = {at};
    check("last.from the PRM", strcmp(x.fragments[0].name, PRM_NAME) == 0,
          x.fragments[0].name);
    check("last.its entry", list_is(&x.fragments[0].referenced, want, 1), NULL);
  }
  spec_section_extract_free(&x);
  free(at);
  spec_document_set_free(&s);
}

static void test_body_documents(void) {
  SomStrList parts;
  spec_extract_body_documents("a: 1\n", &parts);
  static const char *const one[] = {"a: 1\n"};
  check("body.one document", list_is(&parts, one, 1), NULL);
  som_strlist_free(&parts);

  spec_extract_body_documents("a: 1\n---\nb: 2\n---\n  \n---\nc: 3", &parts);
  static const char *const three[] = {"a: 1\n", "b: 2\n", "c: 3"};
  check("body.split, blank dropped", list_is(&parts, three, 3), NULL);
  som_strlist_free(&parts);

  spec_extract_body_documents("---\nb: 2\n---", &parts);
  static const char *const first_blank[] = {"", "b: 2\n"};
  check("body.first kept blank", list_is(&parts, first_blank, 2), NULL);
  som_strlist_free(&parts);

  spec_extract_body_documents("a: '---'\n ---\n----\n", &parts);
  static const char *const none[] = {"a: '---'\n ---\n----\n"};
  check("body.--- alone only", list_is(&parts, none, 1), NULL);
  som_strlist_free(&parts);
}

int main(void) {
  SpecModel *model = load_model();
  test_the_blueprint_gives_an_entry(model);
  test_the_blueprint_last(model);
  test_body_documents();
  spec_model_free(model);
  return report_done("spec_section_extract_test");
}
