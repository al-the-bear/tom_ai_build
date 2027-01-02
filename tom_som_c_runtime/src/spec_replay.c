/* spec_replay — a replay and the debt recorded before it. A port of the Dart
 * reference `release/spec_replay.dart`; see the header for the contract. */
#include "spec_replay.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_marks.h"
#include "spec_take_in.h"
#include "spec_take_in_internal.h"

static char *fmt(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  int n = vsnprintf(NULL, 0, f, ap);
  va_end(ap);
  char *out = malloc((size_t)(n < 0 ? 0 : n) + 1);
  va_start(ap, f);
  vsnprintf(out, (size_t)(n < 0 ? 0 : n) + 1, f, ap);
  va_end(ap);
  return out;
}

static char *dup_or_null(const char *s) { return s ? som_strdup(s) : NULL; }

static void put_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(s);
  som_buf_puts(b, e);
  free(e);
}

/* ---- refusals ------------------------------------------------------------ */

static const char *const REFUSAL_NAMES[] = {
    "prmInvalid",      "notReleased",         "productMismatch",
    "alreadyTakenIn",  "wrongDirection",      "unknownItem",
    "nothingToReplay", "kindRefusesCategory", "notInWork"};

const char *spec_replay_refusal_code_name(SpecReplayRefusalCode code) {
  return REFUSAL_NAMES[code];
}

void spec_replay_refusal_init(SpecReplayRefusal *r) {
  r->code = SPEC_REPLAY_PRM_INVALID;
  r->concerns = NULL;
  r->message = NULL;
}

void spec_replay_refusal_free(SpecReplayRefusal *r) {
  free(r->concerns);
  free(r->message);
  r->concerns = NULL;
  r->message = NULL;
}

char *spec_replay_refusal_to_json(const SpecReplayRefusal *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"code\":");
  put_str(&b, REFUSAL_NAMES[r->code]);
  som_buf_puts(&b, ",\"concerns\":");
  put_str(&b, r->concerns);
  som_buf_puts(&b, ",\"message\":");
  put_str(&b, r->message ? r->message : "");
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

static void refuse(SpecReplayRefusal *r, SpecReplayRefusalCode code,
                   char *owned_message, const char *concerns) {
  if (r == NULL) {
    free(owned_message);
    return;
  }
  spec_replay_refusal_free(r);
  r->code = code;
  r->message = owned_message;
  r->concerns = dup_or_null(concerns);
}

/* ---- results ------------------------------------------------------------- */

void spec_replay_result_free(SpecReplayResult *r) {
  spec_release_folder_free(&r->folder);
  free(r->replayed);
  for (size_t i = 0; i < r->items_len; i++) {
    free(r->items[i].item);
    free(r->items[i].replaces);
    free(r->items[i].title);
    free(r->items[i].category);
  }
  free(r->items);
  r->replayed = NULL;
  r->items = NULL;
  r->items_len = 0;
}

char *spec_replay_result_to_json(const SpecReplayResult *r) {
  SomBuf b;
  som_buf_init(&b);
  char *folder = spec_release_folder_to_json(&r->folder);
  som_buf_puts(&b, "{\"folder\":");
  som_buf_puts(&b, folder);
  free(folder);
  som_buf_puts(&b, ",\"replayed\":");
  put_str(&b, r->replayed);
  som_buf_puts(&b, ",\"items\":[");
  for (size_t i = 0; i < r->items_len; i++) {
    const SpecReplayedItem *x = &r->items[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, "{\"item\":");
    put_str(&b, x->item);
    som_buf_puts(&b, ",\"replaces\":");
    put_str(&b, x->replaces);
    som_buf_puts(&b, ",\"title\":");
    put_str(&b, x->title);
    som_buf_puts(&b, ",\"category\":");
    put_str(&b, x->category);
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "]}");
  return som_buf_take(&b);
}

void spec_owe_replay_result_free(SpecOweReplayResult *r) {
  if (r->prm != NULL) {
    spec_document_free(r->prm);
    free(r->prm);
  }
  free(r->version);
  free(r->entry);
  memset(r, 0, sizeof *r);
}

char *spec_owe_replay_result_to_json(const SpecOweReplayResult *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"version\":");
  put_str(&b, r->version);
  som_buf_puts(&b, ",\"entry\":");
  put_str(&b, r->entry);
  som_buf_puts(&b, ",\"alreadyOwed\":");
  som_buf_puts(&b, r->already_owed ? "true" : "false");
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

char *spec_owed_replay_to_json(const SpecOwedReplay *o) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"path\":");
  put_str(&b, o->path);
  som_buf_puts(&b, ",\"id\":");
  put_str(&b, o->id);
  som_buf_puts(&b, ",\"version\":");
  put_str(&b, o->version);
  som_buf_puts(&b, ",\"date\":");
  put_str(&b, o->date);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

char *spec_owed_replay_state_to_json(const SpecOwedReplayState *s) {
  SomBuf b;
  som_buf_init(&b);
  char *owed = spec_owed_replay_to_json(s->owed);
  som_buf_puts(&b, "{\"owed\":");
  som_buf_puts(&b, owed);
  free(owed);
  som_buf_puts(&b, ",\"settled\":");
  som_buf_puts(&b, s->settled_by.len > 0 ? "true" : "false");
  som_buf_puts(&b, ",\"settledBy\":[");
  for (size_t i = 0; i < s->settled_by.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    put_str(&b, s->settled_by.items[i]);
  }
  som_buf_puts(&b, "]}");
  return som_buf_take(&b);
}

/* ---- the checks ---------------------------------------------------------- */

/* The release of `prm`, or a `prmInvalid` refusal naming `what` (heap; NULL
 * then). */
static SpecRelease *release_of(const SpecModel *model, const SpecDocument *prm,
                               const char *what, SpecReplayRefusal *err) {
  SpecRelease *r = spec_release_of_prm(model, prm);
  if (r == NULL || r->release.version == NULL ||
      r->release.version[0] == '\0') {
    if (r != NULL) {
      spec_release_free(r);
      free(r);
    }
    refuse(err, SPEC_REPLAY_PRM_INVALID,
           fmt("%s has no release document (PRM) with a version", what), NULL);
    return NULL;
  }
  return r;
}

static void release_drop(SpecRelease *r) {
  if (r != NULL) {
    spec_release_free(r);
    free(r);
  }
}

static char *label_of(const SpecRelease *r) { return spec_release_label(r); }

/* The checks of a release `from` received by `into` by replay. */
static int check_receives(const SpecRelease *from, const SpecRelease *into,
                          const char *what, SpecReplayRefusal *err) {
  const char *version = from->release.version;
  char *fl = label_of(from), *il = label_of(into);
  int ok = 0;
  if (from->release.status == NULL ||
      strcmp(from->release.status, "released") != 0) {
    refuse(
        err, SPEC_REPLAY_NOT_RELEASED,
        fmt("the replayed release %s is %s, not released", fl,
            from->release.status ? from->release.status : "without a status"),
        version);
  } else if ((from->release.product == NULL) !=
                 (into->release.product == NULL) ||
             (from->release.product != NULL &&
              strcmp(from->release.product, into->release.product) != 0)) {
    refuse(err, SPEC_REPLAY_PRODUCT_MISMATCH,
           fmt("%s and %s are releases of different products", fl, il),
           from->release.product);
  } else {
    int taken = 0;
    for (size_t i = 0; i < into->release.taken_in_len; i++) {
      if (into->release.taken_in[i].version != NULL &&
          strcmp(into->release.taken_in[i].version, version) == 0)
        taken = 1;
    }
    if (taken) {
      refuse(err, SPEC_REPLAY_ALREADY_TAKEN_IN,
             fmt("%s took %s in already", il, version), version);
    } else if (!spec_take_in_flows_forward(&from->release, &into->release)) {
      refuse(err, SPEC_REPLAY_WRONG_DIRECTION,
             fmt("results flow forward only: %s %s does not flow into %s %s "
                 "(%s)",
                 from->release.kind ? from->release.kind : "a release", version,
                 into->release.kind ? into->release.kind : "release",
                 into->release.version ? into->release.version : "null", what),
             version);
    } else {
      ok = 1;
    }
  }
  free(fl);
  free(il);
  return ok;
}

/* `kind` capitalised (`release` for none). Owned. */
static char *capitalised(const char *kind) {
  const char *k = kind == NULL || kind[0] == '\0' ? "release" : kind;
  char *out = som_strdup(k);
  if (out[0] >= 'a' && out[0] <= 'z')
    out[0] = (char)(out[0] - 'a' + 'A');
  return out;
}

static int left_status(const char *status) {
  return status != NULL &&
         (strcmp(status, "dropped") == 0 || strcmp(status, "moved") == 0);
}

/* ---- replay -------------------------------------------------------------- */

int spec_replay(const SpecModel *model, const SpecReplayRequest *request,
                SpecReplayResult *out, SpecReplayRefusal *refusal,
                SpecReleaseFolderRefusal *folder_refusal, int *which) {
  memset(out, 0, sizeof *out);
  *which = 0;
  SpecRelease *from =
      release_of(model, request->items, "the replayed release", refusal);
  if (from == NULL)
    return 0;
  SpecRelease *into = release_of(model, request->onto->prm,
                                 "the release replayed onto", refusal);
  if (into == NULL) {
    release_drop(from);
    return 0;
  }
  int ok = check_receives(from, into, "replayed onto", refusal);
  if (ok && (into->release.status == NULL ||
             strcmp(into->release.status, "released") != 0)) {
    char *il = label_of(into);
    refuse(
        refusal, SPEC_REPLAY_NOT_RELEASED,
        fmt("the release replayed onto %s is %s, not released; a replay is "
            "set up on a released release",
            il,
            into->release.status ? into->release.status : "without a status"),
        into->release.version);
    free(il);
    ok = 0;
  }
  const char *from_version = from->release.version;
  const SpecChangeItem **chosen =
      calloc(from->change_items_len + 1, sizeof *chosen);
  size_t chosen_len = 0;
  if (ok && request->select == NULL) {
    for (size_t i = 0; i < from->change_items_len; i++)
      if (!left_status(from->change_items[i].status))
        chosen[chosen_len++] = &from->change_items[i];
  } else if (ok) {
    size_t cap = request->select->len;
    free(chosen);
    chosen = calloc(cap + 1, sizeof *chosen);
    for (size_t s = 0; ok && s < request->select->len; s++) {
      const char *id = request->select->items[s];
      const SpecChangeItem *item = NULL;
      int known = 0;
      for (size_t i = 0; i < from->change_items_len; i++) {
        if (strcmp(from->change_items[i].id, id) != 0)
          continue;
        known = 1;
        if (item == NULL && !left_status(from->change_items[i].status))
          item = &from->change_items[i];
      }
      if (item == NULL) {
        char *fl = label_of(from);
        refuse(refusal, SPEC_REPLAY_UNKNOWN_ITEM,
               fmt("%s is no item %s delivered%s", id, fl,
                   known ? " (dropped or moved)" : ""),
               id);
        free(fl);
        ok = 0;
        break;
      }
      int dup = 0;
      for (size_t k = 0; k < chosen_len; k++)
        dup = dup || chosen[k] == item;
      if (!dup)
        chosen[chosen_len++] = item;
    }
  }
  if (ok && chosen_len == 0) {
    char *fl = label_of(from);
    refuse(refusal, SPEC_REPLAY_NOTHING_TO_REPLAY,
           fmt("%s has no item to replay", fl), from_version);
    free(fl);
    ok = 0;
  }
  for (size_t i = 0; ok && i < chosen_len; i++) {
    const char *cat = chosen[i]->category ? chosen[i]->category : "";
    if (spec_release_category_condition("patch", cat) == NULL) {
      char *concerns = fmt("%s:%s", from_version, chosen[i]->id);
      refuse(refusal, SPEC_REPLAY_KIND_REFUSES_CATEGORY,
             fmt("a patch release takes no %s item: %s is planned by hand",
                 chosen[i]->category ? chosen[i]->category : "uncategorised",
                 concerns),
             concerns);
      free(concerns);
      ok = 0;
    }
  }
  if (ok) {
    char *line = request->line != NULL ? som_strdup(request->line)
                                       : dup_or_null(into->release.line);
    SpecReleaseFolderRequest fr;
    memset(&fr, 0, sizeof fr);
    fr.product = into->release.product;
    fr.version = request->version;
    fr.kind = "patch";
    fr.line = line;
    fr.base = request->onto;
    fr.releases = request->releases;
    fr.releases_len = request->releases_len;
    fr.prm_name = request->prm_name;
    fr.schemas = request->schemas;
    fr.date = request->date;
    fr.author = request->author;
    if (!spec_create_release_folder(model, &fr, &out->folder, folder_refusal)) {
      *which = 1;
      ok = 0;
    }
    free(line);
  }
  if (ok) {
    SpecDocument *prm = out->folder.prm;
    SpecRelease *fresh = spec_release_of_prm(model, prm);
    long long n = 0;
    for (size_t i = 0; fresh != NULL && i < fresh->change_items_len; i++) {
      const char *id = fresh->change_items[i].id;
      if (strncmp(id, "CHI-ITEM-", 9) == 0 && id[9] >= '1' && id[9] <= '9' &&
          som_is_all_digits(id + 9)) {
        long long v = atoll(id + 9);
        if (v > n)
          n = v;
      }
    }
    char *change_set = som_strdup(
        fresh && fresh->change_set_path ? fresh->change_set_path : "");
    release_drop(fresh);
    out->items = calloc(chosen_len + 1, sizeof *out->items);
    for (size_t i = 0; i < chosen_len; i++) {
      const SpecChangeItem *it = chosen[i];
      char *id = fmt("CHI-ITEM-%lld", ++n);
      char *path = spec_document_add_list_item_with_section_id(prm, change_set,
                                                               id, NULL);
      char *form = fmt("%s/content", path);
      if (it->title != NULL)
        spec_document_set_headline(prm, path, it->title);
      const char *fields[4] = {"category", "features", "requirements",
                               "stages"};
      char *item_form = fmt("%s/content", it->path);
      for (int f = 0; f < 4; f++) {
        const char *v =
            spec_document_form_field(request->items, item_form, fields[f]);
        if (v != NULL && v[0] != '\0')
          spec_document_set_form_field(prm, form, fields[f], v);
      }
      free(item_form);
      char *replaces = fmt("%s:%s", from_version, it->id);
      spec_document_set_form_field(prm, form, "status", "proposed");
      spec_document_set_form_field(prm, form, "replaces", replaces);
      SpecReplayedItem x = {id, replaces, dup_or_null(it->title),
                            dup_or_null(it->category)};
      out->items[out->items_len++] = x;
      free(form);
      free(path);
    }
    free(change_set);
    char *kind = capitalised(from->release.kind);
    char *headline = fmt("%s %s replayed", kind, from_version);
    const char *keys[1] = {"version"};
    const char *vals[1] = {from_version};
    free(spec_ti_add_release_entry(model, prm, "replays", headline, keys, vals,
                                   1));
    free(headline);
    free(kind);
    out->replayed = som_strdup(from_version);
  }
  free(chosen);
  release_drop(from);
  release_drop(into);
  return ok;
}

/* ---- owing a replay ------------------------------------------------------ */

int spec_owe_replay(const SpecModel *model, const SpecDocument *release,
                    const SpecDocument *items, const char *date,
                    SpecOweReplayResult *out, SpecReplayRefusal *refusal) {
  memset(out, 0, sizeof *out);
  SpecRelease *from = release_of(model, items, "the replayed release", refusal);
  if (from == NULL)
    return 0;
  SpecRelease *into =
      release_of(model, release, "the release in work", refusal);
  if (into == NULL) {
    release_drop(from);
    return 0;
  }
  int ok = 1;
  const char *status = into->release.status;
  if (status != NULL &&
      (strcmp(status, "released") == 0 || strcmp(status, "withdrawn") == 0)) {
    char *il = label_of(into);
    refuse(
        refusal, SPEC_REPLAY_NOT_IN_WORK,
        fmt("%s is %s; nothing is written into a released folder", il, status),
        into->release.version);
    free(il);
    ok = 0;
  }
  ok = ok && check_receives(from, into, "owing the replay", refusal);
  if (ok) {
    const char *version = from->release.version;
    out->version = som_strdup(version);
    for (size_t i = 0; i < into->release.owed_replays_len; i++) {
      const SpecOwedReplay *o = &into->release.owed_replays[i];
      if (o->version != NULL && strcmp(o->version, version) == 0) {
        out->entry = som_strdup(o->id);
        out->already_owed = 1;
        break;
      }
    }
    if (!out->already_owed) {
      out->prm = malloc(sizeof(SpecDocument));
      spec_document_init(out->prm);
      DocumentJson j;
      spec_document_to_json(release, &j);
      spec_document_load_json(out->prm, &j);
      document_json_free(&j);
      spec_document_set_embedded_binding(
          out->prm, spec_document_embedded_binding(release));
      char *kind = capitalised(from->release.kind);
      for (char *c = kind; *c; c++)
        if (*c >= 'A' && *c <= 'Z')
          *c = (char)(*c - 'A' + 'a');
      char *headline = fmt("Replay of %s %s owed", kind, version);
      const char *keys[2] = {"version", "date"};
      const char *vals[2] = {version, date};
      char *path = spec_ti_add_release_entry(model, out->prm, "owedReplays",
                                             headline, keys, vals, 2);
      const char *id =
          path == NULL ? NULL : spec_document_item_section_id(out->prm, path);
      if (id != NULL) {
        out->entry = som_strdup(id);
      } else if (path != NULL) {
        const char *slash = strrchr(path, '/');
        out->entry = som_strdup(slash ? slash + 1 : path);
      }
      free(path);
      free(headline);
      free(kind);
    }
  }
  release_drop(from);
  release_drop(into);
  if (!ok)
    spec_owe_replay_result_free(out);
  return ok;
}

/* ---- owed replay states -------------------------------------------------- */

void spec_owed_replay_states(const SpecRelease *release,
                             const SpecRelease *const *product,
                             size_t product_len, SpecOwedReplayState **out,
                             size_t *out_len) {
  size_t n = release->release.owed_replays_len;
  *out = calloc(n + 1, sizeof **out);
  *out_len = n;
  const char *mine = release->release.product;
  for (size_t i = 0; i < n; i++) {
    const SpecOwedReplay *o = &release->release.owed_replays[i];
    SpecOwedReplayState *s = &(*out)[i];
    s->owed = o;
    som_strlist_init(&s->settled_by);
    for (size_t p = 0; p < product_len; p++) {
      const SpecRelease *r = product[p];
      const char *theirs = r->release.product;
      if (!(mine == NULL ? theirs == NULL
                         : theirs != NULL && strcmp(mine, theirs) == 0))
        continue;
      int names = 0;
      for (size_t k = 0; k < r->release.replays_len && !names; k++) {
        const char *v = r->release.replays[k].version;
        names = o->version == NULL ? v == NULL
                                   : v != NULL && strcmp(v, o->version) == 0;
      }
      if (names)
        som_strlist_push_copy(&s->settled_by, r->prm_name);
    }
  }
}

void spec_owed_replay_states_free(SpecOwedReplayState *states, size_t len) {
  for (size_t i = 0; i < len; i++)
    som_strlist_free(&states[i].settled_by);
  free(states);
}
