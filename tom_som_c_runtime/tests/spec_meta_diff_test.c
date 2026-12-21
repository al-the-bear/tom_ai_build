/* Meta-tree diff tests: som_meta_node_diff reports a form field that differs
 * only in one of its flags (`code`, `url`, `multiParagraph`), so the
 * generated-tree
 * == bridge-tree agreement cannot pass over a lost flag.
 *
 * Two trees are built by the bridge from one inline model, then one flag of
 * one form field is changed in the second. Exit status is the number of
 * failed checks (0 = green).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_meta.h"
#include "spec_meta_bridge.h"
#include "spec_meta_diff.h"
#include "spec_model.h"

static int g_checks = 0;
static int g_failures = 0;

static void check(const char *name, int cond, const char *detail) {
  ++g_checks;
  if (cond)
    return;
  ++g_failures;
  fprintf(stderr, "FAIL %s%s%s\n", name, detail != NULL ? ": " : "",
          detail != NULL ? detail : "");
}

static const char *kModel =
    "{\"roots\":[{\"type\":\"DiffDoc\",\"title\":\"Diff Doc\","
    "\"sectionId\":\"DIF\"}],"
    "\"classes\":{\"DiffDoc\":{\"name\":\"DiffDoc\",\"sectionId\":\"DIF\","
    "\"annotations\":[{\"name\":\"Document\"},"
    "{\"name\":\"SectionId\",\"arguments\":{\"id\":\"DIF\"}}],"
    "\"fields\":[{\"name\":\"control\",\"kind\":\"form\","
    "\"sectionId\":\"DIF-CTL\",\"formFields\":["
    "{\"name\":\"notes\",\"type\":\"String\",\"multiParagraph\":true},"
    "{\"name\":\"pattern\",\"type\":\"String\",\"code\":true},"
    "{\"name\":\"site\",\"type\":\"String\",\"url\":true}]},"
    "{\"name\":\"stages\",\"kind\":\"content\",\"type\":\"String\","
    "\"contentType\":\"Embedded\",\"annotations\":[{\"name\":\"ContentType\","
    "\"arguments\":{\"type\":\"Embedded\",\"description\":\"The stages.\","
    "\"mediaType\":\"application/yaml\",\"schema\":\"stages.schema.json\","
    "\"shape\":\"list\",\"itemKey\":\"id\"}}]},"
    "{\"name\":\"notes\",\"kind\":\"content\",\"type\":\"String\","
    "\"contentType\":\"text\",\"annotations\":[{\"name\":\"ContentType\","
    "\"arguments\":{\"type\":\"text\",\"description\":\"Notes.\"}}]}]}}}";

static SomMetaTree *build(SpecModel *model) {
  char *err = NULL;
  SomMetaTree *t = som_build_meta_tree(model, "DiffDoc", &err);
  if (t == NULL) {
    fprintf(stderr, "fatal: som_build_meta_tree: %s\n", err ? err : "?");
    exit(2);
  }
  return t;
}

static SomFormFieldMeta *field(SomMetaTree *t, const char *name) {
  SomMetaNode *n = som_meta_tree_by_id(t, "DIF-CTL");
  if (n == NULL || n->form == NULL)
    return NULL;
  return (SomFormFieldMeta *)som_form_meta_field_named(n->form, name);
}

int main(void) {
  char *err = NULL;
  SpecModel *model = spec_model_from_json_str(kModel, &err);
  if (model == NULL) {
    fprintf(stderr, "fatal: model: %s\n", err ? err : "?");
    return 2;
  }

  SomMetaTree *a = build(model);
  SomMetaTree *b = build(model);
  SomFormFieldMeta *notes = field(b, "notes");
  SomFormFieldMeta *pattern = field(b, "pattern");
  SomFormFieldMeta *site = field(b, "site");
  check("MD0: the model reads multiParagraph into the form-field meta",
        notes != NULL && notes->multi_paragraph == 1 && notes->code == 0, NULL);
  check("MD0: the model reads code into the form-field meta",
        pattern != NULL && pattern->code == 1 && pattern->multi_paragraph == 0,
        NULL);
  check("MD0: the model reads url into the form-field meta",
        site != NULL && site->url == 1 && site->code == 0 && notes != NULL &&
            notes->url == 0,
        NULL);

  char *same = som_meta_node_diff(a->root, b->root);
  check("MD1: two trees of one model agree", same[0] == '\0', same);
  free(same);

  if (notes != NULL)
    notes->multi_paragraph = 0;
  char *d1 = som_meta_node_diff(a->root, b->root);
  check("MD2: a form field differing only in multiParagraph is reported",
        strstr(d1, "form field notes differs") != NULL, d1);
  free(d1);
  if (notes != NULL)
    notes->multi_paragraph = 1;

  if (pattern != NULL)
    pattern->code = 0;
  char *d2 = som_meta_node_diff(a->root, b->root);
  check("MD3: a form field differing only in code is reported",
        strstr(d2, "form field pattern differs") != NULL, d2);
  free(d2);
  if (pattern != NULL)
    pattern->code = 1;

  if (site != NULL)
    site->url = 0;
  char *d5 = som_meta_node_diff(a->root, b->root);
  check("MD4: a form field differing only in url is reported",
        strstr(d5, "form field site differs") != NULL, d5);
  free(d5);
  if (site != NULL)
    site->url = 1;

  /* Embedded content (SOM §11.3): the bridge carries the four arguments. */
  SomMetaNode *stages = som_meta_tree_by_path(b, "DIF/stages");
  SomContentTypeMeta *ct = stages != NULL ? stages->content_type : NULL;
  check("EC1: an Embedded @ContentType carries its four arguments",
        ct != NULL && som_content_type_is_embedded(ct) &&
            strcmp(ct->description, "The stages.") == 0 &&
            ct->media_type != NULL &&
            strcmp(ct->media_type, "application/yaml") == 0 &&
            ct->schema != NULL &&
            strcmp(ct->schema, "stages.schema.json") == 0 &&
            ct->shape != NULL && strcmp(ct->shape, "list") == 0 &&
            ct->item_key != NULL && strcmp(ct->item_key, "id") == 0,
        NULL);
  SomMetaNode *plain = som_meta_tree_by_path(b, "DIF/notes");
  SomContentTypeMeta *pct = plain != NULL ? plain->content_type : NULL;
  check("EC2: a plain @ContentType leaves the four arguments NULL",
        pct != NULL && !som_content_type_is_embedded(pct) &&
            pct->media_type == NULL && pct->schema == NULL &&
            pct->shape == NULL && pct->item_key == NULL,
        NULL);
  if (ct != NULL) {
    free(ct->shape);
    ct->shape = som_strdup("map");
    char *d3 = som_meta_node_diff(a->root, b->root);
    check("EC3: a content type differing only in shape is reported",
          strstr(d3, "contentType.shape") != NULL, d3);
    free(d3);
    free(ct->item_key);
    ct->item_key = NULL;
    free(ct->shape);
    ct->shape = som_strdup("list");
    char *d4 = som_meta_node_diff(a->root, b->root);
    check("EC4: a content type missing its itemKey is reported",
          strstr(d4, "contentType.itemKey") != NULL, d4);
    free(d4);
  }

  som_meta_tree_free(a);
  som_meta_tree_free(b);
  spec_model_free(model);

  if (g_failures == 0) {
    printf("spec_meta_diff_test: %d checks passed\n", g_checks);
  } else {
    fprintf(stderr, "spec_meta_diff_test: %d/%d checks FAILED\n", g_failures,
            g_checks);
  }
  return g_failures;
}
