/* spec_derive_fields — deriveFields (see the header). */
#include "spec_derive_fields.hpp"

#include <algorithm>
#include <map>
#include <unordered_set>

#include "som_json.hpp"
#include "spec_change_marks.hpp"
#include "spec_document_set.hpp"
#include "spec_document_set_internal.hpp"
#include "spec_links_validator.hpp"
#include "spec_list_order_internal.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"

namespace som {

using namespace setdetail;

const char* specDeriveChangeKindName(SpecDeriveChangeKind kind) {
  switch (kind) {
  case SpecDeriveChangeKind::Value:
    return "value";
  case SpecDeriveChangeKind::RowAdded:
    return "rowAdded";
  case SpecDeriveChangeKind::RowRemoved:
    return "rowRemoved";
  }
  return "";
}

std::string SpecDeriveChange::toJson() const {
  std::string b = "{\"step\":" + std::to_string(step) +
                  ",\"kind\":" + jsonEncodeStr(specDeriveChangeKindName(kind)) +
                  ",\"path\":" + jsonEncodeStr(path) +
                  ",\"old\":" + jsonEncodeStr(oldValue) +
                  ",\"new\":" + jsonEncodeStr(newValue);
  if (!field.empty())
    b += ",\"field\":" + jsonEncodeStr(field);
  return b + "}";
}

std::string SpecDeriveResult::toJson(const SpecDocument& given) const {
  std::string b = "{\"changes\":[";
  for (std::size_t i = 0; i < changes.size(); i++) {
    if (i > 0)
      b += ",";
    b += changes[i].toJson();
  }
  b += "],\"unresolved\":" + specValidationErrorsJson(unresolved) +
       ",\"document\":" + specDocumentStoresJson(written(given)) + "}";
  return b;
}

namespace {

bool readProposedOf(const SpecDeriveOptions& options) {
  return options.readProposed.value_or(options.marked);
}

class Deriver {
public:
  Deriver(const SpecModel& model, const SpecDeriveOptions& options)
      : model_(model), refl_(model), options_(options) {
    if (options.baseline != nullptr && !options.proposeUnbackedRows) {
      SpecLinkValidator b(model, *options.baseline, readProposedOf(options));
      b.run();
      baselineValues_ = std::move(b.derivedValues);
    }
  }

  std::vector<SpecDeriveChange> changes;
  std::vector<SpecValidationError> unresolved;

  void run(SpecDocument& doc) {
    const bool marked = readProposedOf(options_);
    // Step 1: link ends and rows. Removals first, so a row removed and a row
    // added for the same id do not cancel out.
    std::vector<SpecValidationError> last;
    {
      SpecLinkValidator v(model_, doc, marked, options_.proposeUnbackedRows);
      if (baselineValues_)
        v.baselineValues = &*baselineValues_;
      v.run();
      const std::vector<SpecLinkFix> fixes = v.fixes;
      for (const SpecLinkFix& f : fixes) {
        if (f.step == 1 && f.kind == kSpecLinkFixRemoveRow) {
          if (!inScope(f.path))
            continue;
          removeRow(doc, 1, f.path, f.empty);
        }
      }
      for (const SpecLinkFix& f : fixes) {
        if (f.step == 1 && f.kind != kSpecLinkFixRemoveRow)
          apply(doc, f, v);
      }
      last = v.errors;
    }
    // A row step 1 added may need rows of its own — the other end of a
    // symmetric row proposed for an unbacked derived id: the additions again
    // until nothing moves. Removals are not repeated: a row whose values are
    // proposed for deletion reads as empty and must stay for the review.
    for (int round = 0; round < 4; round++) {
      const std::size_t before = changes.size();
      SpecLinkValidator v(model_, doc, marked, options_.proposeUnbackedRows);
      if (baselineValues_)
        v.baselineValues = &*baselineValues_;
      v.run();
      const std::vector<SpecLinkFix> fixes = v.fixes;
      for (const SpecLinkFix& f : fixes) {
        if (f.step == 1 && f.kind != kSpecLinkFixRemoveRow)
          apply(doc, f, v);
      }
      if (changes.size() == before)
        break;
    }

    // Step 2: derived values and lists, then (reading them) the repeats and
    // the copies; again until nothing moves, which DERIVE-ACYCLIC bounds.
    for (int round = 0; round < 4; round++) {
      const std::size_t before = changes.size();
      {
        SpecLinkValidator v(model_, doc, marked, options_.proposeUnbackedRows);
        if (baselineValues_)
          v.baselineValues = &*baselineValues_;
        v.run();
        const std::vector<SpecLinkFix> fixes = v.fixes;
        for (const SpecLinkFix& f : fixes) {
          if (f.step == 2 && f.kind != kSpecLinkFixCopy)
            apply(doc, f, v);
        }
      }
      {
        SpecLinkValidator v(model_, doc, marked, options_.proposeUnbackedRows);
        if (baselineValues_)
          v.baselineValues = &*baselineValues_;
        v.run();
        last = v.errors;
        const std::vector<SpecLinkFix> fixes = v.fixes;
        for (const SpecLinkFix& f : fixes) {
          if (f.kind == kSpecLinkFixCopy)
            apply(doc, f, v);
        }
      }
      if (changes.size() == before)
        break;
    }
    for (const SpecValidationError& e : last) {
      if (e.code == kSpecValidationCodeDerivedLookupMiss ||
          (!options_.proposeUnbackedRows &&
           e.code == kSpecValidationCodeDerivedValueUnbacked &&
           inScope(e.path))) {
        addUnresolved(e);
      }
    }

    // Step 3: counts, products, ranks.
    for (const SpecDerivedNumber& n : specDerivedNumbers(model_, doc, marked)) {
      if (!inScope(n.path))
        continue;
      write(doc, 3, n.path, n.field, n.value);
    }
  }

  /* Puts each `@SameAs` copy's lists in its holder's order and numbers the
   * document's lists positionally, when it changed anything or a copy's
   * order differs; answers the item paths renamed. */
  std::map<std::string, std::string> renumber(SpecDocument& doc) {
    std::map<std::string, std::vector<std::string>> orders;
    auto isItem = [&](const std::string& path) {
      const std::size_t dash = path.rfind('-');
      if (dash == std::string::npos || dash == 0)
        return false;
      return contains(doc.listItems(path.substr(0, dash)), path);
    };
    SpecLinkValidator v(model_, doc, readProposedOf(options_));
    v.run();
    for (const auto& pair : v.sameAsPairs()) {
      const std::string& copy = pair.first;
      const std::string& holder = pair.second;
      // A copy's list -> its holder's list, matching items by id on the way.
      auto holderOf =
          [&](const std::string& copyList) -> std::optional<std::string> {
        std::string c = copy;
        std::string h = holder;
        for (const std::string& seg :
             splitOn(copyList.substr(copy.size() + 1), '/')) {
          c += "/" + seg;
          if (!isItem(c)) {
            h += "/" + seg;
            continue;
          }
          const std::string id = specItemId(refl_, doc, c);
          const std::string list = h + "/" + seg.substr(0, seg.rfind('-'));
          std::optional<std::string> match;
          for (const std::string& i : doc.listItems(list)) {
            if (specItemId(refl_, doc, i) == id) {
              match = i;
              break;
            }
          }
          if (!match)
            return std::nullopt;
          h = *match;
        }
        return h;
      };
      for (const std::string& list : doc.listPaths()) {
        if (!startsWith(list, copy + "/"))
          continue;
        const std::optional<std::string> theirs = holderOf(list);
        if (!theirs)
          continue;
        std::map<std::string, std::size_t> rank;
        const std::vector<std::string> holderItems = doc.listItems(*theirs);
        for (std::size_t i = 0; i < holderItems.size(); i++) {
          rank[specItemId(refl_, doc, holderItems[i])] = i;
        }
        const std::vector<std::string> items = doc.listItems(list);
        std::vector<std::pair<std::size_t, std::string>> ranked;
        for (const std::string& item : items) {
          auto r = rank.find(specItemId(refl_, doc, item));
          ranked.emplace_back(r == rank.end() ? rank.size() : r->second, item);
        }
        std::stable_sort(ranked.begin(), ranked.end(),
                         [](const std::pair<std::size_t, std::string>& a,
                            const std::pair<std::size_t, std::string>& b) {
                           return a.first < b.first;
                         });
        std::vector<std::string> order;
        for (const auto& r : ranked)
          order.push_back(r.second);
        if (order != items)
          orders[list] = std::move(order);
      }
    }
    if (changes.empty() && orders.empty())
      return {};
    return specRenumberLists(model_, doc, orders);
  }

private:
  void addUnresolved(const SpecValidationError& e) {
    if (unresolvedKeys_.insert(e.code + " " + e.path + " " + e.message)
            .second) {
      unresolved.push_back(e);
    }
  }

  void pushRow(long long step, SpecDeriveChangeKind kind,
               const std::string& path, std::size_t at) {
    SpecDeriveChange c;
    c.step = step;
    c.kind = kind;
    c.path = path;
    changes.insert(changes.begin() + static_cast<std::ptrdiff_t>(at),
                   std::move(c));
  }

  /* Writes `value` at `path` / `field`: plainly, or marked against the value
   * there (compared from its original, so a change already proposed is not
   * proposed again). */
  void write(SpecDocument& doc, long long step, const std::string& path,
             const std::string& field, const std::string& value) {
    const std::string current = specSetGetValue(doc, path, field);
    if (!options_.marked) {
      const std::string reading = readProposedOf(options_)
                                      ? applyInlineMarksText(current, true)
                                      : current;
      if (trimmed(reading) == trimmed(value))
        return;
      specSetSetValue(doc, path, field, value);
    } else {
      if (trimmed(applyInlineMarksText(current, true)) == trimmed(value))
        return;
      const std::string original = applyInlineMarksText(current, false);
      if (!markChangeText(original, value).exact) {
        const std::string what = field.empty() ? std::string("the content")
                                               : "form field \"" + field + "\"";
        addUnresolved(
            {path, kSpecValidationCodeUnmarkable,
             what + " would become \"" + value +
                 "\", a change that cannot be marked exactly; it is left "
                 "for the agent"});
        return;
      }
      SpecReviewAnnotations ra(doc);
      ra.setMarked(
          path,
          field.empty() ? std::nullopt : std::optional<std::string>(field),
          value,
          options_.author.empty() ? std::nullopt
                                  : std::optional<std::string>(options_.author),
          options_.at.empty() ? std::nullopt
                              : std::optional<std::string>(options_.at));
    }
    const std::string now = specSetGetValue(doc, path, field);
    if (now != current) {
      SpecDeriveChange c;
      c.step = step;
      c.kind = SpecDeriveChangeKind::Value;
      c.path = path;
      c.field = field;
      c.oldValue = current;
      c.newValue = now;
      changes.push_back(std::move(c));
    }
  }

  /* Adds a row to `lst`, then writes `values` (`<rel>#<field>` -> value) in
   * their order beneath it. */
  /* The id a row added to `lst` stores: the list's generated id
   * (`<prefix><two-letter date><n>`, dated the options' `at`, else today),
   * which no position can mean — an anonymous item would take the positional
   * id `<prefix><position>`, which a sibling may store already and which a
   * later insert moves; unset for a list without a section-id pattern. */
  std::optional<std::string> newRowId(const SpecDocument& doc,
                                      const std::string& lst) {
    const std::optional<SpecResolution> r = refl_.resolve(lst);
    if (!r || r->field == nullptr || r->field->sectionIdPattern.empty()) {
      return std::nullopt;
    }
    std::pair<long long, long long> md = specTodayMonthDay();
    const std::string& at = options_.at;
    bool dated = at.size() >= 10;
    for (int i = 0; dated && i < 10; i++) {
      const char ch = at[static_cast<std::size_t>(i)];
      dated = (i == 4 || i == 7) ? ch == '-' : (ch >= '0' && ch <= '9');
    }
    if (dated) {
      const long long m = (at[5] - '0') * 10 + (at[6] - '0');
      const long long d = (at[8] - '0') * 10 + (at[9] - '0');
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31)
        md = {m, d};
    }
    std::vector<std::string> ids;
    for (const std::string& i : doc.listItems(lst))
      ids.push_back(specItemId(refl_, doc, i));
    return specGenerateListItemSectionId(r->field->sectionIdPattern, md.first,
                                         md.second, ids);
  }

  /* The required fields of a row it added that no source gives: listed in
   * `unresolved` (`missingRequiredField`), so the agent fills them rather
   * than the row failing the required-fields check unexplained. */
  void reportRequiredGaps(const SpecDocument& doc, const std::string& item) {
    std::vector<std::string> forms = doc.formPaths();
    std::sort(forms.begin(), forms.end());
    for (const std::string& form : forms) {
      if (!startsWith(form, item + "/"))
        continue;
      const std::optional<SpecResolution> r = refl_.resolve(form);
      if (!r || r->field == nullptr)
        continue;
      for (const FormFieldSpec& ff : r->field->formFields) {
        if (!ff.required)
          continue;
        if (!trimmed(doc.formField(form, ff.name)).empty())
          continue;
        addUnresolved(
            SpecValidationError{form, kSpecValidationCodeMissingRequiredField,
                                "form field \"" + ff.name +
                                    "\" is required, but no source gives it "
                                    "for the row deriveFields "
                                    "added: fill it"});
      }
    }
  }

  void addRow(SpecDocument& doc, long long step, const std::string& lst,
              const SpecStringPairs& values) {
    const std::string item = specSetAddItem(doc, lst, newRowId(doc, lst));
    pushRow(step, SpecDeriveChangeKind::RowAdded, item, changes.size());
    for (const SpecStringPair& kv : values) {
      const std::size_t h = kv.first.find('#');
      const std::string rel =
          h == std::string::npos ? kv.first : kv.first.substr(0, h);
      const std::string field =
          h == std::string::npos ? "" : kv.first.substr(h + 1);
      write(doc, step, item + "/" + rel, field, kv.second);
    }
    reportRequiredGaps(doc, item);
  }

  void removeRow(SpecDocument& doc, long long step, const std::string& row,
                 bool empty) {
    if (!options_.marked || empty) {
      if (!doc.removeListItem(row))
        return;
      pushRow(step, SpecDeriveChangeKind::RowRemoved, row, changes.size());
      return;
    }
    // Under review: every value of the row is proposed for deletion; once
    // accepted, the empty row goes with the next run.
    const std::size_t before = changes.size();
    for (const std::string& p : doc.contentPaths()) {
      if (underPath(p, row))
        write(doc, step, p, "", "");
    }
    for (const std::string& p : doc.formPaths()) {
      if (!underPath(p, row))
        continue;
      for (const std::string& f : doc.formFieldNames(p))
        write(doc, step, p, f, "");
    }
    if (changes.size() > before) {
      pushRow(step, SpecDeriveChangeKind::RowRemoved, row, before);
    }
  }

  /* Whether `path` is at or below one of the scope's paths (no scope: every
   * path). */
  bool inScope(const std::string& path) const {
    if (!options_.scope)
      return true;
    for (const std::string& s : *options_.scope) {
      if (path == s || startsWith(path, s + "/"))
        return true;
    }
    return false;
  }

  void apply(SpecDocument& doc, const SpecLinkFix& f, SpecLinkValidator& v) {
    if (!inScope(f.path))
      return;
    if (f.kind == kSpecLinkFixSet) {
      write(doc, f.step, f.path, f.field, f.value);
    } else if (f.kind == kSpecLinkFixAppend) {
      std::vector<std::string> ids = specLinkIds(v.formValue(f.path, f.field));
      if (contains(ids, f.value))
        return;
      ids.push_back(f.value);
      write(doc, f.step, f.path, f.field, join(ids, ", "));
    } else if (f.kind == kSpecLinkFixAddRow) {
      SpecStringPairs values;
      for (const std::string& k : f.orderedValueKeys()) {
        auto it = f.values.find(k);
        values.emplace_back(k,
                            it == f.values.end() ? std::string() : it->second);
      }
      addRow(doc, f.step, f.path, values);
    } else if (f.kind == kSpecLinkFixRemoveRow) {
      removeRow(doc, f.step, f.path, f.empty);
    } else if (f.kind == kSpecLinkFixList) {
      applyList(doc, f, v);
    } else if (f.kind == kSpecLinkFixCopy) {
      applyCopy(doc, f.path, f.holder, v);
    }
  }

  /* Makes the list hold one element per wanted tuple: elements matching no
   * tuple removed, tuples matching no element added. */
  void applyList(SpecDocument& doc, const SpecLinkFix& f,
                 SpecLinkValidator& v) {
    const std::vector<std::string> places = f.orderedTupleKeys();
    auto key = [&](const std::map<std::string, std::string>& t) {
      std::vector<std::string> parts;
      for (const std::string& p : places) {
        auto it = t.find(p);
        parts.push_back(it == t.end() ? std::string() : it->second);
      }
      return join(parts, " | ");
    };
    auto removeFirst = [](std::vector<std::string>& list,
                          const std::string& k) {
      auto it = std::find(list.begin(), list.end(), k);
      if (it == list.end())
        return false;
      list.erase(it);
      return true;
    };
    std::vector<std::string> wanted;
    for (const auto& t : f.tuples)
      wanted.push_back(key(t));
    std::vector<std::string> keep;
    const std::string probe = f.path + "-0";
    const std::vector<std::string> elements = doc.listItems(f.path);
    std::vector<std::string> elementKeys;
    for (const std::string& el : elements) {
      std::map<std::string, std::string> t;
      for (const std::string& p : places)
        t[p] = v.placeValue(p, el);
      elementKeys.push_back(key(t));
    }
    // The target place of each tuple place, relative to a new row; unset when
    // it does not resolve.
    std::vector<std::optional<std::string>> rels;
    for (const std::string& p : places) {
      const std::optional<SpecPlaceResolution> r = v.at(p, probe);
      if (!r) {
        rels.emplace_back(std::nullopt);
        continue;
      }
      const std::string rel =
          r->path.size() > probe.size() ? r->path.substr(probe.size() + 1) : "";
      rels.emplace_back(r->field().empty() ? rel : rel + "#" + r->field());
    }
    for (std::size_t e = 0; e < elements.size(); e++) {
      if (removeFirst(wanted, elementKeys[e])) {
        keep.push_back(elementKeys[e]);
      } else {
        removeRow(doc, 2, elements[e], false);
      }
    }
    for (const auto& t : f.tuples) {
      if (removeFirst(keep, key(t)))
        continue;
      SpecStringPairs values;
      for (std::size_t p = 0; p < places.size(); p++) {
        if (!rels[p])
          continue;
        auto it = t.find(places[p]);
        specStringPairsPut(values, *rels[p],
                           it == t.end() ? std::string() : it->second);
      }
      addRow(doc, 2, f.path, values);
    }
  }

  /* The effective id of `item`; the items the copy adds are recorded in the
   * checker's ids. */
  std::string copyItemId(SpecLinkValidator& v, const SpecDocument& doc,
                         const std::string& item) {
    auto it = v.itemIds.find(item);
    if (it != v.itemIds.end())
      return it->second;
    std::string id = specSetEffectiveItemId(refl_, doc, item);
    v.itemIds[item] = id;
    return id;
  }

  /* The path `rel` stands for in the copy at `copyPath`; `create` adds the
   * elements it names that are missing. Unset when it is not there. */
  std::optional<std::string> pathIn(SpecLinkValidator& v, SpecDocument& doc,
                                    const std::string& copyPath,
                                    const std::string& rel, bool create) {
    std::string cur = copyPath;
    if (rel.empty())
      return cur;
    for (const std::string& seg : splitOn(rel, '/')) {
      const std::size_t bracket = seg.find('[');
      if (bracket == std::string::npos) {
        cur += "/" + seg;
        continue;
      }
      const std::string lst = cur + "/" + seg.substr(0, bracket);
      const std::string id = seg.substr(bracket + 1, seg.size() - bracket - 2);
      std::optional<std::string> found;
      for (const std::string& i : doc.listItems(lst)) {
        if (copyItemId(v, doc, i) == id) {
          found = i;
          break;
        }
      }
      if (found) {
        cur = *found;
      } else if (!create) {
        return std::nullopt;
      } else {
        cur = specSetAddItem(doc, lst, id);
        v.itemIds[cur] = id;
        pushRow(2, SpecDeriveChangeKind::RowAdded, cur, changes.size());
      }
    }
    return cur;
  }

  /* A value key split into its relative path and field; false for an item key
   * or a malformed one. */
  static bool splitKey(const std::string& key, std::string& rel,
                       std::string& field) {
    if (key.size() < 2)
      return false;
    const std::string body = key.substr(2);
    switch (key[0]) {
    case 'f': {
      const std::size_t hash = body.find('#');
      if (hash == std::string::npos)
        return false;
      rel = body.substr(0, hash);
      field = body.substr(hash + 1);
      return true;
    }
    case 'c':
      rel = body;
      field = "";
      return true;
    case 'h':
      rel = body;
      field = kSpecHeadlineField;
      return true;
    default:
      return false;
    }
  }

  /* Fills the copy at `copyPath` from its holder: every value and element
   * the holder has and the copy lacks. A value the copy holds already, and an
   * element only the copy holds, stay as they are. */
  void applyCopy(SpecDocument& doc, const std::string& copyPath,
                 const std::string& holder, SpecLinkValidator& v) {
    const std::map<std::string, SpecSubtreeValue> theirs = v.subtree(holder);
    const std::map<std::string, SpecSubtreeValue> mine = v.subtree(copyPath);
    // The copy is filled, never overwritten: a place it holds a value at, or
    // an element only it holds, may be the newer side (the Blueprint ahead of
    // its holder); the validator reports it (`sameAsMismatch`).
    for (const auto& kv : theirs) {
      if (startsWith(kv.first, "i:")) {
        pathIn(v, doc, copyPath, kv.first.substr(2), true);
        continue;
      }
      if (mine.count(kv.first) != 0)
        continue;
      std::string rel, field;
      if (!splitKey(kv.first, rel, field))
        continue;
      if (const std::optional<std::string> path =
              pathIn(v, doc, copyPath, rel, true)) {
        write(doc, 2, *path, field, kv.second.value);
      }
    }
  }

  const SpecModel& model_;
  SpecReflection refl_;
  SpecDeriveOptions options_;
  /* The derived values of the options' baseline, by `<path>#<field>`. */
  std::optional<std::map<std::string, std::string>> baselineValues_;
  std::unordered_set<std::string> unresolvedKeys_;
};

/* The result of a run: the lists renumbered, every path it reports carried
 * through the renames. */
SpecDeriveResult finish(Deriver& d, SpecDocument& doc) {
  SpecDeriveResult r;
  r.renamed = d.renumber(doc);
  r.changes = std::move(d.changes);
  r.unresolved = std::move(d.unresolved);
  if (!r.renamed.empty()) {
    for (SpecDeriveChange& c : r.changes)
      c.path = specRenamedPath(r.renamed, c.path);
    for (SpecValidationError& e : r.unresolved)
      e.path = specRenamedPath(r.renamed, e.path);
  }
  return r;
}

} // namespace

namespace {

/* deriveFields with SpecDeriveOptions::changes: the release write path. */
SpecDeriveResult deriveInRelease(const SpecModel& model, SpecDocument& target,
                                 const SpecDeriveOptions& options) {
  SpecChangeWriter writer(target, *options.changes, &model, nullptr);
  SpecDocument before = specReleaseView(target, &model, nullptr);
  SpecDocument view;
  view.loadJson(before.toJson());
  SpecDeriveOptions plain;
  plain.marked = false;
  plain.readProposed = true;
  plain.at = options.at;
  plain.proposeUnbackedRows = options.proposeUnbackedRows;
  plain.baseline = options.baseline;
  plain.scope = options.scope;
  SpecDeriveResult r = deriveFields(model, view, plain);
  // A place that follows the revision history (a lookup with `newest`, the
  // header's version, date and author) is written plain: the revision entry
  // it follows is the change of record.
  SpecLinkValidator lv(model, view, true);
  lv.run();
  for (const SpecDeriveChange& c : r.changes) {
    if (c.field.empty() || lv.historyPlaces.count(c.path + "#" + c.field) == 0)
      continue;
    const std::string v = view.formField(c.path, c.field);
    target.setFormField(c.path, c.field, v);
    before.setFormField(c.path, c.field, v);
  }
  if (!r.changes.empty() || !r.renamed.empty()) {
    std::vector<std::pair<std::string, std::string>> renamed(r.renamed.begin(),
                                                             r.renamed.end());
    writer.adopt(view, before, renamed);
  }
  SpecDeriveResult out;
  out.changes = std::move(r.changes);
  out.unresolved = std::move(r.unresolved);
  out.renamed = std::move(r.renamed);
  return out;
}

} // namespace

SpecDeriveResult deriveFields(const SpecModel& model, SpecDocument& doc,
                              const SpecDeriveOptions& options) {
  if (options.dryRun)
    return deriveFieldsDryRun(model, doc, options);
  if (options.changes != nullptr)
    return deriveInRelease(model, doc, options);
  Deriver d(model, options);
  d.run(doc);
  return finish(d, doc);
}

SpecDeriveResult deriveFieldsDryRun(const SpecModel& model,
                                    const SpecDocument& doc,
                                    const SpecDeriveOptions& options) {
  SpecDocument target;
  target.loadJson(doc.toJson());
  if (options.changes != nullptr) {
    SpecDeriveResult r = deriveInRelease(model, target, options);
    r.document = std::move(target);
    return r;
  }
  Deriver d(model, options);
  d.run(target);
  SpecDeriveResult r = finish(d, target);
  r.document = std::move(target);
  return r;
}

} // namespace som
