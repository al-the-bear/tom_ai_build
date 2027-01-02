/* spec_consolidate — the consolidation of a major. A port of the Dart
 * reference `release/spec_consolidate.dart`; see include/spec_consolidate.h.
 */
#include "spec_consolidate.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_release_folder.h"

const char *const SPEC_TAKEN_ITEM_STATUSES[] = {"taken", "specified",
                                                "realized", "delivered"};

static const char *const CODE_NAMES[] = {
    "deliveredWithoutRelease", "deliveredTwice", "notReleased", "baseMissing"};

static const char *const FEATURE_REGISTRY[] = {"FPE"};
static const char *const REQUIREMENT_REGISTRIES[] = {"FRE", "TERQ", "SECRQ",
                                                     "ORRQ"};
static const char *const STAGE_REGISTRY[] = {"STAGE"};

const char *
spec_consolidation_finding_code_name(SpecConsolidationFindingCode code) {
  return CODE_NAMES[code];
}

static char *fmt(const char *format, ...) __attribute__((format(printf, 1, 2)));

static char *fmt(const char *format, ...) {
  va_list ap;
  va_start(ap, format);
  int n = vsnprintf(NULL, 0, format, ap);
  va_end(ap);
  char *s = malloc((size_t)n + 1);
  va_start(ap, format);
  vsnprintf(s, (size_t)n + 1, format, ap);
  va_end(ap);
  return s;
}

static char *dup_opt(const char *s) { return s != NULL ? som_strdup(s) : NULL; }

static int eq(const char *a, const char *b) {
  if (a == NULL || b == NULL)
    return a == b;
  return strcmp(a, b) == 0;
}

static void add_unique(SomStrList *l, const char *s) {
  if (!som_strlist_contains(l, s))
    som_strlist_push_copy(l, s);
}

/* `^([0-9]+)\.([0-9]+)\.` */
char *spec_release_minor_line(const char *version) {
  if (version == NULL)
    return NULL;
  const char *p = version;
  const char *a = p;
  while (*p >= '0' && *p <= '9')
    p++;
  if (p == a || *p != '.')
    return NULL;
  const char *b = ++p;
  while (*p >= '0' && *p <= '9')
    p++;
  if (p == b || *p != '.')
    return NULL;
  return som_strdup_n(version, (size_t)(p - version));
}

/* The line of `v`, else `v` itself. Owned. */
static char *line_or(const char *v) {
  char *l = spec_release_minor_line(v);
  return l != NULL ? l : som_strdup(v);
}

static int same_line(const char *a, const char *b) {
  char *la = spec_release_minor_line(a), *lb = spec_release_minor_line(b);
  int r = eq(la, lb);
  free(la);
  free(lb);
  return r;
}

/* ---- the internal records -------------------------------------------------
 */

typedef struct {
  char *key, *release;
  const char *title, *status; /* borrowed from the release */
  char *replaces;
  const SpecChangeItem *own;
  SomStrList delivering, via_replay, replayed_by;
} Item;

typedef struct {
  Item **items;
  size_t len, cap;
} Items;

static Item *items_find(const Items *t, const char *key) {
  for (size_t i = 0; i < t->len; i++) {
    if (strcmp(t->items[i]->key, key) == 0)
      return t->items[i];
  }
  return NULL;
}

static Item *item_of(Items *t, const char *key) {
  Item *it = items_find(t, key);
  if (it != NULL)
    return it;
  it = calloc(1, sizeof(Item));
  it->key = som_strdup(key);
  const char *colon = strchr(key, ':');
  it->release = colon != NULL ? som_strdup_n(key, (size_t)(colon - key))
                              : som_strdup(key);
  som_strlist_init(&it->delivering);
  som_strlist_init(&it->via_replay);
  som_strlist_init(&it->replayed_by);
  if (t->len == t->cap) {
    t->cap = t->cap ? t->cap * 2 : 8;
    t->items = realloc(t->items, t->cap * sizeof(Item *));
  }
  t->items[t->len++] = it;
  return it;
}

static void items_free(Items *t) {
  for (size_t i = 0; i < t->len; i++) {
    Item *it = t->items[i];
    free(it->key);
    free(it->release);
    free(it->replaces);
    som_strlist_free(&it->delivering);
    som_strlist_free(&it->via_replay);
    som_strlist_free(&it->replayed_by);
    free(it);
  }
  free(t->items);
}

typedef struct {
  char *key;
  const char *version;
  int replay;
} Delivery;

typedef struct {
  SpecConsolidationFinding *items;
  size_t len, cap;
} Findings;

static void finding(Findings *f, SpecConsolidationFindingCode code,
                    const SpecRelease *r, char *message, const char *concerns) {
  if (f->len == f->cap) {
    f->cap = f->cap ? f->cap * 2 : 8;
    f->items = realloc(f->items, f->cap * sizeof(SpecConsolidationFinding));
  }
  SpecConsolidationFinding *x = &f->items[f->len++];
  x->code = code;
  x->release = spec_release_label(r);
  x->document = som_strdup(r->prm_name);
  x->concerns = dup_opt(concerns);
  x->message = message;
}

/* A feature's deliveries: per version, whether only through replays. */
typedef struct {
  char *feature;
  SomStrList versions;
  int *replay_only;
} FeatureBy;

static char *ref_text(const SpecChangeItemRef *r) {
  return r->version != NULL ? fmt("%s:%s", r->version, r->id)
                            : som_strdup(r->id);
}

static long long item_number(const char *key) {
  size_t n = strlen(key), i = n;
  while (i > 0 && key[i - 1] >= '0' && key[i - 1] <= '9')
    i--;
  return i == n ? 0 : atoll(key + i);
}

static int key_version_cmp(const char *a, const char *b) {
  char *va = som_strdup(a), *vb = som_strdup(b);
  char *ca = strchr(va, ':'), *cb = strchr(vb, ':');
  if (ca != NULL)
    *ca = '\0';
  if (cb != NULL)
    *cb = '\0';
  int c = spec_compare_release_versions(va, vb);
  free(va);
  free(vb);
  return c;
}

static int item_key_cmp(const char *a, const char *b) {
  int c = key_version_cmp(a, b);
  if (c != 0)
    return c;
  long long na = item_number(a), nb = item_number(b);
  return na < nb ? -1 : (na > nb ? 1 : 0);
}

/* Stable insertion sort of `l` by `cmp`. */
static void sort_strs(SomStrList *l, int (*cmp)(const char *, const char *)) {
  for (size_t i = 1; i < l->len; i++) {
    char *x = l->items[i];
    size_t j = i;
    while (j > 0 && cmp(l->items[j - 1], x) > 0) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

static int str_in(const char *s, const char *const *list, size_t n) {
  if (s == NULL)
    return 0;
  for (size_t i = 0; i < n; i++) {
    if (strcmp(s, list[i]) == 0)
      return 1;
  }
  return 0;
}

static int strs_has(const SpecStrs *l, const char *s) {
  for (size_t i = 0; i < l->len; i++) {
    if (eq(l->items[i], s))
      return 1;
  }
  return 0;
}

/* The ids `declared` holds for `registries`, appended in their order. */
static void declared_of(const SomStrList *declared, const char *const *regs,
                        size_t n, SomStrList *out) {
  for (size_t g = 0; g < n; g++) {
    size_t rl = strlen(regs[g]);
    for (size_t i = 0; i < declared->len; i++) {
      const char *e = declared->items[i];
      if (strncmp(e, regs[g], rl) == 0 && e[rl] == '\x1f')
        add_unique(out, e + rl + 1);
    }
  }
}

static void named(SomStrList *into, const SpecStrs *ids) {
  for (size_t i = 0; i < ids->len; i++)
    add_unique(into, ids->items[i]);
}

/* The versions of `versions` that `set` holds, in version order. */
static void ordered(const SomStrList *versions, const SomStrList *set,
                    SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < versions->len; i++) {
    if (som_strlist_contains(set, versions->items[i]))
      som_strlist_push_copy(out, versions->items[i]);
  }
}

static const SpecRelease *release_of(const SpecRelease **released, size_t n,
                                     const char *version) {
  for (size_t i = 0; i < n; i++) {
    if (eq(released[i]->release.version, version))
      return released[i];
  }
  return NULL;
}

/* The findings for `deliveredTwice` of `what` over `vs` by line. */
static void twice(Findings *f, const SpecRelease **released, size_t nr,
                  const SomStrList *vs, const char *what,
                  const char *concerns) {
  SomStrList lines;
  som_strlist_init(&lines);
  for (size_t i = 0; i < vs->len; i++) {
    char *l = line_or(vs->items[i]);
    add_unique(&lines, l);
    free(l);
  }
  for (size_t li = 0; li < lines.len; li++) {
    SomStrList in;
    som_strlist_init(&in);
    for (size_t i = 0; i < vs->len; i++) {
      char *l = line_or(vs->items[i]);
      if (strcmp(l, lines.items[li]) == 0)
        som_strlist_push_copy(&in, vs->items[i]);
      free(l);
    }
    if (in.len >= 2) {
      const SpecRelease *r = release_of(released, nr, in.items[1]);
      char *joined = som_strlist_join(&in, " and ");
      finding(f, SPEC_CONSOLIDATION_DELIVERED_TWICE, r,
              fmt("%s is delivered by %s, two releases of line %s", what,
                  joined, lines.items[li]),
              concerns);
      free(joined);
    }
    som_strlist_free(&in);
  }
  som_strlist_free(&lines);
}

static int finding_cmp(const SpecConsolidationFinding *a,
                       const SpecConsolidationFinding *b) {
  if (a->code != b->code)
    return a->code < b->code ? -1 : 1;
  int d = strcmp(a->release, b->release);
  if (d != 0)
    return d;
  return strcmp(a->concerns != NULL ? a->concerns : "",
                b->concerns != NULL ? b->concerns : "");
}

static void entry_init(SpecConsolidatedEntry *e, const char *id,
                       const SomStrList *ins, int planned) {
  e->id = som_strdup(id);
  e->delivered_by = ins->len > 0 ? som_strdup(ins->items[0]) : NULL;
  som_strlist_copy(&e->delivered_in, ins);
  som_strlist_init(&e->switched_off_in);
  e->planned = planned;
}

void spec_consolidate(const SpecRelease *const *releases, size_t len,
                      SpecConsolidation *out) {
  memset(out, 0, sizeof *out);
  som_strlist_init(&out->releases);
  som_strlist_init(&out->left_out);
  som_strlist_init(&out->not_stages);
  Findings findings = {NULL, 0, 0};
  const SpecRelease **released = calloc(len + 1, sizeof(SpecRelease *));
  size_t nr = 0;
  for (size_t i = 0; i < len; i++) {
    const SpecRelease *r = releases[i];
    if (eq(r->release.status, "released")) {
      released[nr++] = r;
      continue;
    }
    som_strlist_push_copy(&out->left_out, r->prm_name);
    char *label = spec_release_label(r);
    finding(
        &findings, SPEC_CONSOLIDATION_NOT_RELEASED, r,
        fmt("%s is %s, not released: its content is left out", label,
            r->release.status != NULL ? r->release.status : "without a status"),
        r->release.version);
    for (size_t k = 0; k < r->delivery_record.items_len; k++) {
      const SpecDeliveredItem *d = &r->delivery_record.items[k];
      if (d->delivered != 1)
        continue;
      const char *what = d->change_item != NULL ? d->change_item : d->id;
      finding(&findings, SPEC_CONSOLIDATION_DELIVERED_WITHOUT_RELEASE, r,
              fmt("the delivery record of %s names %s delivered, but the "
                  "release is not released",
                  label, what),
              what);
    }
    free(label);
  }
  /* Stable sort by version. */
  for (size_t i = 1; i < nr; i++) {
    const SpecRelease *x = released[i];
    size_t j = i;
    while (j > 0 &&
           spec_compare_release_versions(released[j - 1]->release.version,
                                         x->release.version) > 0) {
      released[j] = released[j - 1];
      j--;
    }
    released[j] = x;
  }
  SomStrList *versions = &out->releases;
  for (size_t i = 0; i < nr; i++)
    som_strlist_push_copy(versions, released[i]->release.version);

  /* baseMissing: every release after the major's first needs its base. */
  for (size_t i = 1; i < nr; i++) {
    const SpecRelease *r = released[i];
    const char *base = r->release.base;
    int found = 0;
    if (base != NULL && base[0] != '\0') {
      for (size_t k = 0; k < len && !found; k++)
        found = eq(releases[k]->release.version, base);
    }
    if (found)
      continue;
    char *label = spec_release_label(r);
    finding(&findings, SPEC_CONSOLIDATION_BASE_MISSING, r,
            fmt("the base %s of %s is not among the releases given, and %s is "
                "not the major's first",
                base == NULL || base[0] == '\0' ? "(none)" : base, label,
                label),
            base);
    free(label);
  }

  /* The change items, at their original release. */
  Items items = {NULL, 0, 0};
  for (size_t ri = 0; ri < nr; ri++) {
    const SpecRelease *r = released[ri];
    const char *v = r->release.version;
    for (size_t k = 0; k < r->change_items_len; k++) {
      const SpecChangeItem *i = &r->change_items[k];
      char *key = fmt("%s:%s", v, i->id);
      Item *it = item_of(&items, key);
      free(key);
      it->title = i->title;
      it->status = i->status;
      it->own = i;
      SpecChangeItemRef rep;
      if (spec_change_item_ref_parse(i->replaces != NULL ? i->replaces : "",
                                     &rep)) {
        if (rep.version != NULL) {
          char *t = ref_text(&rep);
          free(it->replaces);
          it->replaces = som_strdup(t);
          Item *orig = item_of(&items, t);
          add_unique(&orig->replayed_by, it->key);
          free(t);
        }
        spec_change_item_ref_free(&rep);
      }
    }
  }
  /* Deliveries. */
  Delivery *deliveries = NULL;
  size_t nd = 0, cd = 0;
  for (size_t ri = 0; ri < nr; ri++) {
    const SpecRelease *r = released[ri];
    const char *v = r->release.version;
    for (size_t k = 0; k < r->delivery_record.items_len; k++) {
      const SpecDeliveredItem *d = &r->delivery_record.items[k];
      if (d->delivered != 1)
        continue;
      SpecChangeItemRef ref;
      if (!spec_change_item_ref_parse(
              d->change_item != NULL ? d->change_item : "", &ref))
        continue;
      char *key =
          ref.version == NULL ? fmt("%s:%s", v, ref.id) : ref_text(&ref);
      Item *it = item_of(&items, key);
      if (ref.version != NULL &&
          som_strlist_contains(&it->delivering, ref.version) &&
          !same_line(ref.version, v)) {
        free(key);
        spec_change_item_ref_free(&ref);
        continue;
      }
      add_unique(&it->delivering, v);
      if (nd == cd) {
        cd = cd ? cd * 2 : 8;
        deliveries = realloc(deliveries, cd * sizeof(Delivery));
      }
      deliveries[nd].key = key;
      deliveries[nd].version = v;
      deliveries[nd].replay = it->replaces != NULL;
      nd++;
      if (it->replaces != NULL) {
        Item *orig = item_of(&items, it->replaces);
        add_unique(&orig->delivering, v);
        add_unique(&orig->via_replay, v);
      }
      spec_change_item_ref_free(&ref);
    }
  }
  /* deliveredTwice for items. */
  for (size_t x = 0; x < items.len; x++) {
    Item *it = items.items[x];
    SomStrList vs;
    som_strlist_init(&vs);
    for (size_t k = 0; k < it->delivering.len; k++) {
      if (!som_strlist_contains(&it->via_replay, it->delivering.items[k]))
        som_strlist_push_copy(&vs, it->delivering.items[k]);
    }
    twice(&findings, released, nr, &vs, it->key, it->key);
    som_strlist_free(&vs);
  }

  /* Features, requirements, stages. */
  const SpecRelease *newest = nr == 0 ? NULL : released[nr - 1];
  SomStrList declared;
  som_strlist_init(&declared);
  const SpecDocument *bp =
      newest != NULL ? spec_release_blueprint(newest) : NULL;
  if (bp != NULL) {
    som_strlist_free(&declared);
    spec_release_registry_ids(newest->set->model, &bp, 1, &declared);
  }
  SomStrList feature_ids, requirement_ids, stage_ids;
  som_strlist_init(&feature_ids);
  som_strlist_init(&requirement_ids);
  som_strlist_init(&stage_ids);
  declared_of(&declared, FEATURE_REGISTRY, 1, &feature_ids);
  declared_of(&declared, REQUIREMENT_REGISTRIES, 4, &requirement_ids);
  declared_of(&declared, STAGE_REGISTRY, 1, &stage_ids);
  for (size_t ri = 0; ri < nr; ri++) {
    for (size_t k = 0; k < released[ri]->change_items_len; k++) {
      const SpecChangeItem *i = &released[ri]->change_items[k];
      named(&feature_ids, &i->features);
      named(&requirement_ids, &i->requirements);
      named(&stage_ids, &i->stages);
    }
  }

  FeatureBy *feature_by = NULL;
  size_t nf = 0;
  /* requirement / stage → versions, as parallel lists */
  SomStrList req_keys, stage_keys;
  som_strlist_init(&req_keys);
  som_strlist_init(&stage_keys);
  SomStrList *req_vs = NULL, *stage_vs = NULL;
  for (size_t ri = 0; ri < nr; ri++) {
    const SpecRelease *r = released[ri];
    const char *v = r->release.version;
    const SpecDeliveryRecord *dr = &r->delivery_record;
    for (int pass = 0; pass < 2; pass++) {
      size_t count = pass == 0 ? nd : dr->feature_status_len;
      for (size_t k = 0; k < count; k++) {
        const char *fs[64];
        size_t fsn = 0;
        int replay = 0;
        const SpecChangeItem *own = NULL;
        if (pass == 0) {
          if (strcmp(deliveries[k].version, v) != 0)
            continue;
          Item *it = items_find(&items, deliveries[k].key);
          own = it != NULL ? it->own : NULL;
          if (own == NULL)
            continue;
          replay = deliveries[k].replay;
        } else {
          const SpecFeatureStatus *s = &dr->feature_status[k];
          if (s->feature == NULL || !eq(s->status, "Delivered"))
            continue;
          fs[fsn++] = s->feature;
        }
        const SpecStrs *feats = own != NULL ? &own->features : NULL;
        size_t total = feats != NULL ? feats->len : fsn;
        for (size_t q = 0; q < total; q++) {
          const char *f = feats != NULL ? feats->items[q] : fs[q];
          int off = 0;
          for (size_t s = 0; s < dr->switched_off_len && !off; s++)
            off = eq(dr->switched_off[s].feature, f);
          if (off)
            continue;
          FeatureBy *by = NULL;
          for (size_t z = 0; z < nf && by == NULL; z++) {
            if (strcmp(feature_by[z].feature, f) == 0)
              by = &feature_by[z];
          }
          if (by == NULL) {
            feature_by = realloc(feature_by, (nf + 1) * sizeof(FeatureBy));
            by = &feature_by[nf++];
            by->feature = som_strdup(f);
            som_strlist_init(&by->versions);
            by->replay_only = NULL;
          }
          size_t at = by->versions.len;
          for (size_t z = 0; z < by->versions.len; z++) {
            if (strcmp(by->versions.items[z], v) == 0)
              at = z;
          }
          if (at == by->versions.len) {
            som_strlist_push_copy(&by->versions, v);
            by->replay_only =
                realloc(by->replay_only, by->versions.len * sizeof(int));
            by->replay_only[at] = 1;
          }
          by->replay_only[at] = by->replay_only[at] && (pass == 0 && replay);
        }
        if (pass == 0) {
          for (size_t q = 0; q < own->requirements.len; q++) {
            const char *rq = own->requirements.items[q];
            size_t z = 0;
            while (z < req_keys.len && strcmp(req_keys.items[z], rq) != 0)
              z++;
            if (z == req_keys.len) {
              som_strlist_push_copy(&req_keys, rq);
              req_vs = realloc(req_vs, req_keys.len * sizeof(SomStrList));
              som_strlist_init(&req_vs[z]);
            }
            add_unique(&req_vs[z], v);
          }
        }
      }
    }
    for (size_t q = 0; q < dr->stages_delivered.len; q++) {
      const char *s = dr->stages_delivered.items[q];
      size_t z = 0;
      while (z < stage_keys.len && strcmp(stage_keys.items[z], s) != 0)
        z++;
      if (z == stage_keys.len) {
        som_strlist_push_copy(&stage_keys, s);
        stage_vs = realloc(stage_vs, stage_keys.len * sizeof(SomStrList));
        som_strlist_init(&stage_vs[z]);
      }
      add_unique(&stage_vs[z], v);
    }
  }
  /* deliveredTwice for features. */
  for (size_t z = 0; z < nf; z++) {
    SomStrList vs;
    som_strlist_init(&vs);
    for (size_t i = 0; i < versions->len; i++) {
      for (size_t q = 0; q < feature_by[z].versions.len; q++) {
        if (strcmp(feature_by[z].versions.items[q], versions->items[i]) == 0 &&
            !feature_by[z].replay_only[q])
          som_strlist_push_copy(&vs, versions->items[i]);
      }
    }
    char *what = fmt("feature %s", feature_by[z].feature);
    twice(&findings, released, nr, &vs, what, feature_by[z].feature);
    free(what);
    som_strlist_free(&vs);
  }

  SomStrList feature_decl;
  som_strlist_init(&feature_decl);
  declared_of(&declared, FEATURE_REGISTRY, 1, &feature_decl);
  out->features_len = feature_ids.len;
  out->features = calloc(feature_ids.len + 1, sizeof(SpecConsolidatedEntry));
  for (size_t x = 0; x < feature_ids.len; x++) {
    const char *f = feature_ids.items[x];
    SomStrList keys, ins;
    som_strlist_init(&keys);
    for (size_t z = 0; z < nf; z++) {
      if (strcmp(feature_by[z].feature, f) == 0)
        som_strlist_copy(&keys, &feature_by[z].versions);
    }
    ordered(versions, &keys, &ins);
    int planned = som_strlist_contains(&feature_decl, f);
    for (size_t ri = 0; ri < nr && !planned; ri++) {
      for (size_t k = 0; k < released[ri]->change_items_len && !planned; k++)
        planned = strs_has(&released[ri]->change_items[k].features, f);
    }
    SpecConsolidatedEntry *e = &out->features[x];
    entry_init(e, f, &ins, planned);
    for (size_t ri = 0; ri < nr; ri++) {
      const SpecDeliveryRecord *dr = &released[ri]->delivery_record;
      for (size_t s = 0; s < dr->switched_off_len; s++) {
        if (eq(dr->switched_off[s].feature, f)) {
          add_unique(&e->switched_off_in, released[ri]->release.version);
          break;
        }
      }
    }
    som_strlist_free(&keys);
    som_strlist_free(&ins);
  }
  out->requirements_len = requirement_ids.len;
  out->requirements =
      calloc(requirement_ids.len + 1, sizeof(SpecConsolidatedEntry));
  for (size_t x = 0; x < requirement_ids.len; x++) {
    const char *q = requirement_ids.items[x];
    SomStrList empty, ins;
    som_strlist_init(&empty);
    const SomStrList *keys = &empty;
    for (size_t z = 0; z < req_keys.len; z++) {
      if (strcmp(req_keys.items[z], q) == 0)
        keys = &req_vs[z];
    }
    ordered(versions, keys, &ins);
    entry_init(&out->requirements[x], q, &ins, 1);
    som_strlist_free(&ins);
  }
  for (size_t ri = 0; ri < nr; ri++)
    named(&stage_ids, &released[ri]->delivery_record.stages_delivered);
  SomStrList stage_planned;
  som_strlist_init(&stage_planned);
  declared_of(&declared, STAGE_REGISTRY, 1, &stage_planned);
  for (size_t ri = 0; ri < nr; ri++) {
    for (size_t k = 0; k < released[ri]->change_items_len; k++)
      named(&stage_planned, &released[ri]->change_items[k].stages);
  }
  out->stages_len = stage_ids.len;
  out->stages = calloc(stage_ids.len + 1, sizeof(SpecConsolidatedEntry));
  for (size_t x = 0; x < stage_ids.len; x++) {
    const char *s = stage_ids.items[x];
    SomStrList empty, ins;
    som_strlist_init(&empty);
    const SomStrList *keys = &empty;
    for (size_t z = 0; z < stage_keys.len; z++) {
      if (strcmp(stage_keys.items[z], s) == 0)
        keys = &stage_vs[z];
    }
    ordered(versions, keys, &ins);
    entry_init(&out->stages[x], s, &ins,
               som_strlist_contains(&stage_planned, s));
    som_strlist_free(&ins);
  }

  /* The items, in release order then by their number. */
  SomStrList keys;
  som_strlist_init(&keys);
  for (size_t x = 0; x < items.len; x++)
    som_strlist_push_copy(&keys, items.items[x]->key);
  sort_strs(&keys, item_key_cmp);
  out->items_len = keys.len;
  out->items = calloc(keys.len + 1, sizeof(SpecConsolidatedItem));
  for (size_t x = 0; x < keys.len; x++) {
    Item *it = items_find(&items, keys.items[x]);
    SpecConsolidatedItem *o = &out->items[x];
    SomStrList ins;
    ordered(versions, &it->delivering, &ins);
    for (size_t k = 0; k < it->delivering.len; k++) {
      if (!som_strlist_contains(versions, it->delivering.items[k]))
        som_strlist_push_copy(&ins, it->delivering.items[k]);
    }
    som_strlist_init(&o->lines);
    for (size_t k = 0; k < ins.len; k++) {
      char *l = spec_release_minor_line(ins.items[k]);
      if (l != NULL)
        add_unique(&o->lines, l);
      free(l);
    }
    o->item = som_strdup(it->key);
    o->release = som_strdup(it->release);
    o->title = dup_opt(it->title);
    o->status = dup_opt(it->status);
    o->replaces = dup_opt(it->replaces);
    o->delivered = ins.len > 0;
    o->delivered_in = ins;
    som_strlist_copy(&o->replayed_by, &it->replayed_by);
    sort_strs(&o->replayed_by, key_version_cmp);
  }
  som_strlist_free(&keys);

  /* What was planned and not delivered. */
  for (size_t ri = 0; ri < nr; ri++) {
    const SpecRelease *r = released[ri];
    const char *v = r->release.version;
    for (size_t k = 0; k < r->change_items_len; k++) {
      const SpecChangeItem *i = &r->change_items[k];
      if (!str_in(i->status, SPEC_TAKEN_ITEM_STATUSES,
                  SPEC_TAKEN_ITEM_STATUSES_COUNT))
        continue;
      char *key = fmt("%s:%s", v, i->id);
      Item *it = items_find(&items, key);
      if (it != NULL && som_strlist_contains(&it->delivering, v)) {
        free(key);
        continue;
      }
      int recorded = 0;
      for (size_t d = 0; d < r->delivery_record.items_len && !recorded; d++) {
        const char *ci = r->delivery_record.items[d].change_item;
        recorded = eq(ci, i->id) || eq(ci, key);
      }
      out->not_items =
          realloc(out->not_items,
                  (out->not_items_len + 1) * sizeof(SpecNotDeliveredItem));
      SpecNotDeliveredItem *n = &out->not_items[out->not_items_len++];
      n->item = key;
      n->title = dup_opt(i->title);
      n->status = dup_opt(i->status);
      n->recorded = recorded;
    }
  }
  for (size_t x = 0; x < out->features_len; x++) {
    const SpecConsolidatedEntry *e = &out->features[x];
    if (e->delivered_by != NULL)
      continue;
    for (size_t ri = 0; ri < nr; ri++) {
      const SpecDeliveryRecord *dr = &released[ri]->delivery_record;
      for (size_t s = 0; s < dr->switched_off_len; s++) {
        if (!eq(dr->switched_off[s].feature, e->id))
          continue;
        out->not_switched_off =
            realloc(out->not_switched_off, (out->not_switched_off_len + 1) *
                                               sizeof(SpecNotDeliveredFeature));
        SpecNotDeliveredFeature *n =
            &out->not_switched_off[out->not_switched_off_len++];
        n->feature = som_strdup(e->id);
        n->release = dup_opt(released[ri]->release.version);
        n->dependency = dup_opt(dr->switched_off[s].dependency);
      }
    }
  }
  for (size_t x = 0; x < out->stages_len; x++) {
    if (out->stages[x].planned && out->stages[x].delivered_by == NULL)
      som_strlist_push_copy(&out->not_stages, out->stages[x].id);
  }

  if (newest != NULL) {
    for (size_t k = 0; k < newest->dependency_changes_len; k++) {
      const SpecDependencyChange *d = &newest->dependency_changes[k];
      if (str_in(d->status, SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES,
                 SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES_COUNT))
        continue;
      out->open_dependency_changes = realloc(
          out->open_dependency_changes, (out->open_dependency_changes_len + 1) *
                                            sizeof(SpecOpenDependencyChange));
      SpecOpenDependencyChange *o =
          &out->open_dependency_changes[out->open_dependency_changes_len++];
      o->release = dup_opt(newest->release.version);
      o->id = dup_opt(d->id);
      o->title = dup_opt(d->title);
      o->status = dup_opt(d->status);
      o->provider = dup_opt(d->provider);
    }
  }

  /* Stable sort of the findings. */
  for (size_t i = 1; i < findings.len; i++) {
    SpecConsolidationFinding x = findings.items[i];
    size_t j = i;
    while (j > 0 && finding_cmp(&findings.items[j - 1], &x) > 0) {
      findings.items[j] = findings.items[j - 1];
      j--;
    }
    findings.items[j] = x;
  }
  out->findings = findings.items;
  out->findings_len = findings.len;

  const SpecRelease *first =
      nr > 0 ? released[0] : (len > 0 ? releases[0] : NULL);
  out->product = first != NULL ? dup_opt(first->release.product) : NULL;
  if (versions->len > 0) {
    const char *v = versions->items[0];
    const char *p = v;
    while (*p >= '0' && *p <= '9')
      p++;
    if (p != v && *p == '.') {
      out->has_major = 1;
      out->major = atoll(v);
    }
  }

  som_strlist_free(&feature_decl);
  som_strlist_free(&stage_planned);
  som_strlist_free(&feature_ids);
  som_strlist_free(&requirement_ids);
  som_strlist_free(&stage_ids);
  for (size_t z = 0; z < nf; z++) {
    free(feature_by[z].feature);
    som_strlist_free(&feature_by[z].versions);
    free(feature_by[z].replay_only);
  }
  free(feature_by);
  for (size_t z = 0; z < req_keys.len; z++)
    som_strlist_free(&req_vs[z]);
  free(req_vs);
  som_strlist_free(&req_keys);
  for (size_t z = 0; z < stage_keys.len; z++)
    som_strlist_free(&stage_vs[z]);
  free(stage_vs);
  som_strlist_free(&stage_keys);
  som_strlist_free(&declared);
  for (size_t k = 0; k < nd; k++)
    free(deliveries[k].key);
  free(deliveries);
  items_free(&items);
  free(released);
}

static void entries_free(SpecConsolidatedEntry *e, size_t n) {
  for (size_t i = 0; i < n; i++) {
    free(e[i].id);
    free(e[i].delivered_by);
    som_strlist_free(&e[i].delivered_in);
    som_strlist_free(&e[i].switched_off_in);
  }
  free(e);
}

void spec_consolidation_free(SpecConsolidation *c) {
  free(c->product);
  som_strlist_free(&c->releases);
  som_strlist_free(&c->left_out);
  entries_free(c->features, c->features_len);
  entries_free(c->requirements, c->requirements_len);
  entries_free(c->stages, c->stages_len);
  for (size_t i = 0; i < c->items_len; i++) {
    SpecConsolidatedItem *x = &c->items[i];
    free(x->item);
    free(x->release);
    free(x->title);
    free(x->status);
    free(x->replaces);
    som_strlist_free(&x->delivered_in);
    som_strlist_free(&x->lines);
    som_strlist_free(&x->replayed_by);
  }
  free(c->items);
  for (size_t i = 0; i < c->not_items_len; i++) {
    free(c->not_items[i].item);
    free(c->not_items[i].title);
    free(c->not_items[i].status);
  }
  free(c->not_items);
  for (size_t i = 0; i < c->not_switched_off_len; i++) {
    free(c->not_switched_off[i].feature);
    free(c->not_switched_off[i].release);
    free(c->not_switched_off[i].dependency);
  }
  free(c->not_switched_off);
  som_strlist_free(&c->not_stages);
  for (size_t i = 0; i < c->open_dependency_changes_len; i++) {
    SpecOpenDependencyChange *o = &c->open_dependency_changes[i];
    free(o->release);
    free(o->id);
    free(o->title);
    free(o->status);
    free(o->provider);
  }
  free(c->open_dependency_changes);
  for (size_t i = 0; i < c->findings_len; i++) {
    SpecConsolidationFinding *f = &c->findings[i];
    free(f->release);
    free(f->document);
    free(f->concerns);
    free(f->message);
  }
  free(c->findings);
  memset(c, 0, sizeof *c);
}

/* ---- JSON -----------------------------------------------------------------
 */

static void key(SomBuf *b, int *first, const char *k) {
  if (!*first)
    som_buf_putc(b, ',');
  *first = 0;
  char *e = som_json_encode_str(k);
  som_buf_puts(b, e);
  free(e);
  som_buf_putc(b, ':');
}

static void str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(s);
  som_buf_puts(b, e);
  free(e);
}

static void strs(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

static void entries(SomBuf *b, const SpecConsolidatedEntry *e, size_t n) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < n; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    som_buf_putc(b, '{');
    int f = 1;
    key(b, &f, "id");
    str(b, e[i].id);
    key(b, &f, "deliveredBy");
    str(b, e[i].delivered_by);
    key(b, &f, "deliveredIn");
    strs(b, &e[i].delivered_in);
    key(b, &f, "switchedOffIn");
    strs(b, &e[i].switched_off_in);
    key(b, &f, "planned");
    som_buf_puts(b, e[i].planned ? "true" : "false");
    som_buf_putc(b, '}');
  }
  som_buf_putc(b, ']');
}

char *spec_consolidation_to_json(const SpecConsolidation *c) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int f = 1;
  key(&b, &f, "product");
  str(&b, c->product);
  key(&b, &f, "major");
  if (c->has_major)
    som_buf_puti(&b, c->major);
  else
    som_buf_puts(&b, "null");
  key(&b, &f, "releases");
  strs(&b, &c->releases);
  key(&b, &f, "leftOut");
  strs(&b, &c->left_out);
  key(&b, &f, "features");
  entries(&b, c->features, c->features_len);
  key(&b, &f, "requirements");
  entries(&b, c->requirements, c->requirements_len);
  key(&b, &f, "stages");
  entries(&b, c->stages, c->stages_len);
  key(&b, &f, "items");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < c->items_len; i++) {
    const SpecConsolidatedItem *x = &c->items[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int g = 1;
    key(&b, &g, "item");
    str(&b, x->item);
    key(&b, &g, "release");
    str(&b, x->release);
    key(&b, &g, "title");
    str(&b, x->title);
    key(&b, &g, "status");
    str(&b, x->status);
    key(&b, &g, "replaces");
    str(&b, x->replaces);
    key(&b, &g, "delivered");
    som_buf_puts(&b, x->delivered ? "true" : "false");
    key(&b, &g, "deliveredIn");
    strs(&b, &x->delivered_in);
    key(&b, &g, "lines");
    strs(&b, &x->lines);
    key(&b, &g, "replayedBy");
    strs(&b, &x->replayed_by);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  key(&b, &f, "notDelivered");
  som_buf_putc(&b, '{');
  int g = 1;
  key(&b, &g, "items");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < c->not_items_len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int h = 1;
    key(&b, &h, "item");
    str(&b, c->not_items[i].item);
    key(&b, &h, "title");
    str(&b, c->not_items[i].title);
    key(&b, &h, "status");
    str(&b, c->not_items[i].status);
    key(&b, &h, "recorded");
    som_buf_puts(&b, c->not_items[i].recorded ? "true" : "false");
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  key(&b, &g, "switchedOff");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < c->not_switched_off_len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int h = 1;
    key(&b, &h, "feature");
    str(&b, c->not_switched_off[i].feature);
    key(&b, &h, "release");
    str(&b, c->not_switched_off[i].release);
    key(&b, &h, "dependency");
    str(&b, c->not_switched_off[i].dependency);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  key(&b, &g, "stages");
  strs(&b, &c->not_stages);
  som_buf_putc(&b, '}');
  key(&b, &f, "openDependencyChanges");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < c->open_dependency_changes_len; i++) {
    const SpecOpenDependencyChange *o = &c->open_dependency_changes[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int h = 1;
    key(&b, &h, "release");
    str(&b, o->release);
    key(&b, &h, "id");
    str(&b, o->id);
    key(&b, &h, "title");
    str(&b, o->title);
    key(&b, &h, "status");
    str(&b, o->status);
    key(&b, &h, "provider");
    str(&b, o->provider);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  key(&b, &f, "findings");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < c->findings_len; i++) {
    const SpecConsolidationFinding *x = &c->findings[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int h = 1;
    key(&b, &h, "code");
    str(&b, CODE_NAMES[x->code]);
    key(&b, &h, "release");
    str(&b, x->release);
    key(&b, &h, "document");
    str(&b, x->document);
    key(&b, &h, "concerns");
    str(&b, x->concerns);
    key(&b, &h, "message");
    str(&b, x->message);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}
