/* Idiomatic-C++ port of the C `spec_validator` module. */
#include "spec_validator.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <optional>
#include <set>

#include "som_util.hpp"
#include "spec_change_items.hpp"
#include "spec_change_marks.hpp"
#include "spec_embedded.hpp"
#include "spec_generation_units.hpp"
#include "spec_links_validator.hpp"
#include "spec_paths.hpp"
#include "spec_place.hpp"
#include "spec_prose_references_internal.hpp"
#include "spec_reference_aliases_internal.hpp"
#include "spec_reference_declarations_internal.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"
#include "spec_typed_values.hpp"

namespace som {
namespace {

/* Returns `s` with leading/trailing whitespace removed. */
std::string trimmed(const std::string& s) {
  std::size_t b = s.find_first_not_of(" \t\r\n");
  if (b == std::string::npos) {
    return "";
  }
  std::size_t e = s.find_last_not_of(" \t\r\n");
  return s.substr(b, e - b + 1);
}

/* A form field's value as the instance tier reads it: a typed value (an enum,
 * `int`, `double`, `num`, `bool`) or a reference (`refersTo`) holding inline
 * marks reads as its old value (SOM §11.9.3); any other value as stored. */
std::string typedValue(const std::string& raw, const FormFieldSpec& spec) {
  if (somIsTypedField(spec.type, spec.enumValues) || !spec.refersTo.empty()) {
    return somTypedReading(raw);
  }
  return raw;
}

const SpecAnnotation*
annotationNamed(const std::vector<SpecAnnotation>& annotations,
                const std::string& name) {
  for (const SpecAnnotation& a : annotations) {
    if (a.name == name) {
      return &a;
    }
  }
  return nullptr;
}

/* The constant part of a qualified `EnumType.constant` `@Case` token (or the
 * whole string when it is not qualified). */
std::string caseConstant(const std::string& token) {
  std::size_t dot = token.find('.');
  return dot == std::string::npos ? token : token.substr(dot + 1);
}

/* Every section-instance path present in `doc`: each stored value path plus all
   of its ancestor prefixes. A container's own discriminator form lives at
   `<container>/<form>`, so the container path is always a prefix of a populated
   path. */
std::set<std::string> documentSectionPaths(const SpecDocument& doc) {
  std::set<std::string> paths;
  auto addPrefixes = [&](const std::string& full) {
    std::size_t from = 0;
    while (true) {
      std::size_t slash = full.find('/', from);
      if (slash == std::string::npos) {
        paths.insert(full);
        return;
      }
      paths.insert(full.substr(0, slash));
      from = slash + 1;
    }
  };
  for (const std::string& p : doc.contentPaths())
    addPrefixes(p);
  for (const std::string& p : doc.formPaths())
    addPrefixes(p);
  for (const std::string& p : doc.listPaths())
    addPrefixes(p);
  for (const std::string& p : doc.headlinePaths())
    addPrefixes(p);
  return paths;
}

/* Instance-tier `@OneOf`/`@Case` check (csmb6): for every `@OneOf` container
   instance present in `doc`, verify the populated case subsections match the
   chosen discriminator value. */
std::vector<SpecValidationError>
validateOneOfInstances(const SpecReflection& refl, const SpecDocument& doc) {
  std::vector<SpecValidationError> errors;

  for (const std::string& path : documentSectionPaths(doc)) {
    auto res = refl.resolve(path);
    if (!res.has_value() || res->targetClass == nullptr) {
      continue;
    }
    const SpecClass& cls = *res->targetClass;
    const SpecAnnotation* oneOf = annotationNamed(cls.annotations, "OneOf");
    if (oneOf == nullptr) {
      continue;
    }
    const std::string* discriminatorPtr =
        jsonAsStr(oneOf->argument("discriminator"));
    if (discriminatorPtr == nullptr || discriminatorPtr->empty()) {
      continue;
    }
    const std::string& discriminator = *discriminatorPtr;

    // Read the chosen discriminator value from the container's own @Form.
    const SpecField* formHolder = nullptr;
    for (const SpecField& f : cls.fields) {
      if (f.kind != kSpecFieldKindForm) {
        continue;
      }
      for (const FormFieldSpec& ff : f.formFields) {
        if (ff.name == discriminator) {
          formHolder = &f;
          break;
        }
      }
      if (formHolder != nullptr) {
        break;
      }
    }
    if (formHolder == nullptr) {
      continue; // static tier flagged the mismatch
    }
    // The discriminator is an enum: under review it reads as its old value.
    std::string chosen = somTypedReading(doc.formField(
        path + "/" + SpecReflection::fieldSegment(*formHolder), discriminator));
    if (chosen.empty()) {
      continue; // no case chosen yet
    }

    // Inspect each case-bound subsection: present + not-selected → mismatch.
    std::vector<std::string> presentForChosen;
    for (const SpecField& f : cls.fields) {
      std::set<std::string> caseConstants;
      for (const SpecAnnotation& a : f.annotations) {
        if (a.name != "Case") {
          continue;
        }
        const std::string* value = jsonAsStr(a.argument("value"));
        if (value != nullptr) {
          caseConstants.insert(caseConstant(*value));
        }
      }
      if (caseConstants.empty()) {
        continue; // common subsection — always allowed
      }
      std::string childPath = path + "/" + SpecReflection::fieldSegment(f);
      if (!doc.hasValuesUnder(childPath)) {
        continue;
      }
      if (caseConstants.count(chosen) != 0) {
        presentForChosen.push_back(f.name);
      } else {
        std::string cases;
        for (const std::string& c : caseConstants) {
          if (!cases.empty())
            cases += ", ";
          cases += c;
        }
        errors.push_back({childPath, kSpecValidationCodeOneOfCaseMismatch,
                          "subsection \"" + f.name +
                              "\" is present but the chosen " + discriminator +
                              "=\"" + chosen +
                              "\" does not select it (cases: " + cases + ")"});
      }
    }
    if (presentForChosen.size() > 1) {
      std::sort(presentForChosen.begin(), presentForChosen.end());
      std::string joined;
      for (const std::string& n : presentForChosen) {
        if (!joined.empty())
          joined += ", ";
        joined += n;
      }
      errors.push_back({path, kSpecValidationCodeOneOfCaseMismatch,
                        "chosen " + discriminator + "=\"" + chosen +
                            "\" selects more than one populated subsection (" +
                            joined +
                            ") — at most one case subsection may be present"});
    }
  }
  return errors;
}

/* A resolved form section: its path, the class it sits on (which carries the
   `@SectionId` a registry key is written against) and the form field itself. */
struct FormInstance {
  std::string path;
  const SpecClass* cls;
  const SpecField* field;
};

/* The section id part of a registry key written `<SECTIONID>.<slot>`. A key
   with no dot is malformed — the static tier reports it — and is treated whole
   here so it simply fails to match any section id. */
std::string registrySectionId(const std::string& target) {
  std::size_t dot = target.find('.');
  return dot == std::string::npos || dot == 0 ? target : target.substr(0, dot);
}

/* The registry section ids that are **in scope** for `doc` (csre2): the
   `@SectionId` of every class reachable from a document root the document
   actually uses. Anything outside this set is absent from the document by
   construction — precisely the case the dangling-reference check must not call
   an error. A document spanning several roots contributes the union. */
std::set<std::string> registryScope(const SpecReflection& refl,
                                    const SpecDocument& doc) {
  std::set<std::string> ids;
  for (const std::string& type : specDocumentRootTypes(refl, doc)) {
    for (const std::string& name : refl.reachableClassNames(type)) {
      const SpecClass* cls = refl.model().classNamed(name);
      if (cls != nullptr && !cls->sectionId.empty()) {
        ids.insert(cls->sectionId);
      }
    }
  }
  return ids;
}

/* Every form instance in `doc` with its field and the class it sits on, in path
   order — the shape both the reference and the count check sweep. A form
   resolution names the form *field*, not a class — the section id a registry
   key is written against belongs to the class the form sits on, so the owner is
   resolved from the parent path. */
std::vector<FormInstance> resolvedForms(const SpecReflection& refl,
                                        const SpecDocument& doc) {
  std::vector<FormInstance> forms;
  std::vector<std::string> formPaths = doc.formPaths();
  std::sort(formPaths.begin(), formPaths.end());
  for (const std::string& path : formPaths) {
    auto res = refl.resolve(path);
    if (!res.has_value() || res->field == nullptr ||
        res->kind != kSpecNodeKindForm) {
      continue;
    }
    std::size_t slash = path.rfind('/');
    if (slash == std::string::npos || slash == 0) {
      continue;
    }
    auto owner = refl.resolve(path.substr(0, slash));
    if (!owner.has_value() || owner->targetClass == nullptr) {
      continue;
    }
    forms.push_back({path, owner->targetClass, res->field});
  }
  return forms;
}

/* What `doc` declares for the reference check (SpecReferenceDeclarations),
   `forms` its resolved forms. 1. Declare: every form instance contributes
   `<SECTIONID>.<formField>`. */
SpecReferenceDeclarations
referenceDeclarations(const SpecReflection& refl, const SpecDocument& doc,
                      const std::vector<FormInstance>& forms) {
  std::map<std::string, std::set<std::string>> declared;
  // The headlines of the entries of each `@sectionId` registry: id ->
  // headline.
  std::map<std::string, std::map<std::string, std::string>> headlines;
  for (const FormInstance& form : forms) {
    if (form.cls->sectionId.empty()) {
      continue;
    }
    for (const FormFieldSpec& ff : form.field->formFields) {
      std::string value =
          trimmed(typedValue(doc.formField(form.path, ff.name), ff));
      if (value.empty()) {
        continue;
      }
      declared[form.cls->sectionId + "." + ff.name].insert(value);
    }
  }

  // 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
  // The key is the *element class's* section id, not the `-LST` container's: a
  // target names the entry, so `FRE.@sectionId` reads as "an id of some
  // functional-requirement entry". That half is what makes a registry keeping
  // its id nowhere but the section id referenceable at all.
  std::vector<std::string> listPaths = doc.listPaths();
  std::sort(listPaths.begin(), listPaths.end());
  for (const std::string& listPath : listPaths) {
    auto listRes = refl.resolve(listPath);
    std::string pattern;
    std::string stem;
    if (listRes.has_value() && listRes->field != nullptr) {
      pattern = listRes->field->sectionIdPattern;
      stem = listRes->field->name;
    } else {
      std::size_t slash = listPath.rfind('/');
      stem = slash == std::string::npos ? listPath : listPath.substr(slash + 1);
    }
    std::vector<std::string> items = doc.listItems(listPath);
    for (std::size_t i = 0; i < items.size(); i++) {
      auto itemRes = refl.resolve(items[i]);
      if (!itemRes.has_value() || itemRes->targetClass == nullptr ||
          itemRes->targetClass->sectionId.empty()) {
        continue;
      }
      const std::string key =
          itemRes->targetClass->sectionId + "." + kSectionIdSlot;
      const std::string id =
          effectiveListItemSectionId(doc.itemSectionIdOpt(items[i]), pattern,
                                     static_cast<long long>(i) + 1, stem);
      declared[key].insert(id);
      const std::string* headline = doc.headlineOpt(items[i]);
      headlines[key][id] =
          applyInlineMarksText(headline != nullptr ? *headline : "", false);
    }
  }
  return {std::move(declared), std::move(headlines)};
}

/* Instance-tier cross-registry reference check (csrb3): every id written into a
   `refersTo` form field must be declared by some entry of one of its target
   registries *in this document*. Two sweeps over the document's form sections
   (declare, then resolve), so it costs one extra walk rather than a resolve per
   reference. An empty value is not a dangling reference — it means "not filled
   in yet", the schema-completeness concern this validator leaves to its
   caller. */
std::vector<SpecValidationError>
validateReferenceInstances(const SpecReflection& refl,
                           const SpecDocument& doc) {
  std::vector<SpecValidationError> errors;
  const std::set<std::string> scope = registryScope(refl, doc);

  // Resolve every form path once; both sweeps read the same resolutions.
  const std::vector<FormInstance> forms = resolvedForms(refl, doc);

  // 1. Declare (and 1b, the per-item section ids).
  const SpecReferenceDeclarations decl =
      referenceDeclarations(refl, doc, forms);
  const std::map<std::string, std::set<std::string>>& declared = decl.declared;
  const std::map<std::string, std::map<std::string, std::string>>& headlines =
      decl.headlines;

  // The aliases of a field's `@sectionId` registries (rule 8): computed over
  // the union of its targets, so a name two of them carry names neither.
  std::map<std::string, std::map<std::string, std::string>> aliasCache;
  auto aliasesOf = [&](const std::vector<std::string>& targets)
      -> const std::map<std::string, std::string>& {
    std::string key;
    for (const std::string& t : targets)
      key += (key.empty() ? "" : ",") + t;
    auto hit = aliasCache.find(key);
    if (hit != aliasCache.end())
      return hit->second;
    std::map<std::string, std::string> all;
    for (const std::string& t : targets) {
      auto h = headlines.find(t);
      if (h == headlines.end())
        continue;
      for (const auto& [id, headline] : h->second)
        all[id] = headline;
    }
    return aliasCache.emplace(key, specReferenceAliases(all)).first->second;
  };

  // 2. Resolve.
  for (const FormInstance& form : forms) {
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (ff.refersTo.empty()) {
        continue;
      }
      std::string value =
          trimmed(typedValue(doc.formField(form.path, ff.name), ff));
      if (value.empty()) {
        continue;
      }

      // One id, unless the field says it holds several. Decidable without the
      // registries, so it is checked before the scope test below.
      if (!ff.multiple) {
        std::vector<std::string> ids;
        std::size_t mfrom = 0;
        while (true) {
          std::size_t comma = value.find(',', mfrom);
          std::string id = trimmed(comma == std::string::npos
                                       ? value.substr(mfrom)
                                       : value.substr(mfrom, comma - mfrom));
          if (!id.empty())
            ids.push_back(id);
          if (comma == std::string::npos)
            break;
          mfrom = comma + 1;
        }
        if (ids.size() > 1) {
          std::string joined;
          for (const std::string& id : ids) {
            if (!joined.empty())
              joined += ", ";
            joined += id;
          }
          errors.push_back({form.path, kSpecValidationCodeMultipleReferences,
                            "form field \"" + ff.name + "\" holds " +
                                std::to_string(ids.size()) + " references (" +
                                joined + ") but takes one"});
        }
      }

      // Every target must be in scope, not merely one of them: a disjunction
      // says the id may come from any of the listed registries, so one absent
      // registry is enough to make "no registry declares it" unsound — the id
      // could legitimately be declared by the one this document cannot see.
      bool allInScope = true;
      for (const std::string& t : ff.refersTo) {
        if (scope.count(registrySectionId(t)) == 0) {
          allInScope = false;
          break;
        }
      }
      if (!allInScope) {
        continue;
      }

      // A value naming several ids writes them comma-separated, so each segment
      // resolves independently; a value is valid when it resolves in **any**
      // listed registry.
      std::size_t from = 0;
      while (true) {
        std::size_t comma = value.find(',', from);
        std::string id = trimmed(comma == std::string::npos
                                     ? value.substr(from)
                                     : value.substr(from, comma - from));
        if (!id.empty()) {
          bool resolves = false;
          for (const std::string& target : ff.refersTo) {
            auto it = declared.find(target);
            if (it != declared.end() && it->second.count(id) != 0) {
              resolves = true;
              break;
            }
          }
          if (!resolves)
            resolves = aliasesOf(ff.refersTo).count(id) != 0;
          if (!resolves) {
            std::string targets;
            for (const std::string& t : ff.refersTo) {
              if (!targets.empty())
                targets += ", ";
              targets += t;
            }
            errors.push_back(
                {form.path, kSpecValidationCodeDanglingReference,
                 "form field \"" + ff.name + "\" references \"" + id +
                     "\", which no entry of " +
                     (ff.refersTo.size() == 1 ? "registry " : "registries ") +
                     targets + " declares"});
          }
        }
        if (comma == std::string::npos) {
          break;
        }
        from = comma + 1;
      }
    }
  }
  return errors;
}

using EntriesById = std::map<std::string, std::vector<std::string>>;
using ValuesByItem =
    std::map<std::string, std::map<std::string, std::set<std::string>>>;

/* Every `countOf` target read as a SpecPlaceFilter; unset when one is no
   filter or names entries the document's root cannot reach (`scope`), which
   makes the count undecidable. */
std::optional<std::vector<SpecPlaceFilter>>
countFilters(const std::vector<std::string>& countOf,
             const std::set<std::string>& scope) {
  std::vector<SpecPlaceFilter> out;
  for (const std::string& t : countOf) {
    std::optional<SpecPlaceFilter> f = SpecPlaceFilter::tryParseCount(t);
    if (!f || scope.count(registrySectionId(f->sectionId)) == 0) {
      return std::nullopt;
    }
    out.push_back(std::move(*f));
  }
  return out;
}

/* The entries one `countOf` filter selects beneath `owner` (a `./` filter),
   beneath its parent (a `../` filter) or in the whole document. `X.f=a|b`
   counts the entries whose `f` holds one of the alternatives. */
long long countFilterEntries(const SpecPlaceFilter& target,
                             const std::string& owner,
                             const EntriesById& entriesById,
                             const ValuesByItem& valuesByItem) {
  auto it = entriesById.find(target.sectionId);
  if (it == entriesById.end())
    return 0;
  const std::optional<std::string> within = target.within(owner);
  const std::string prefix = within.value_or(std::string()) + "/";
  long long n = 0;
  for (const std::string& item : it->second) {
    if (within && item.rfind(prefix, 0) != 0)
      continue;
    if (!target.field.empty()) {
      std::vector<std::string> stored;
      auto byItem = valuesByItem.find(item);
      if (byItem != valuesByItem.end()) {
        auto byField = byItem->second.find(target.field);
        if (byField != byItem->second.end()) {
          stored.assign(byField->second.begin(), byField->second.end());
        }
      }
      if (!target.matches(stored))
        continue;
    }
    n++;
  }
  return n;
}

/* Whether `s` is a non-empty run of ASCII digits (`^[0-9]+$`). */
bool allDigits(const std::string& s) {
  return !s.empty() && std::all_of(s.begin(), s.end(),
                                   [](char c) { return c >= '0' && c <= '9'; });
}

/* Whether the digit string `digits` names the number `n`. Compared as decimal
   text (leading zeros stripped), so a stated value too large for any integer
   type is simply unequal rather than overflowing. */
bool digitsEqual(const std::string& digits, long long n) {
  std::size_t first = digits.find_first_not_of('0');
  std::string stripped =
      first == std::string::npos ? "0" : digits.substr(first);
  return stripped == std::to_string(n);
}

/* Instance-tier stated-count check (vsctsa43): every non-empty value of a
   `countOf` form field must be a whole number equal to the number of entries
   the document holds.

   An **entry** is a list item whose element class carries `@SectionId(X)`. A
   target `X` counts every such entry; `X.f=v` counts only the entries one of
   whose own forms — a form member of the entry, at `<item>/<member>` — holds
   `v` in form field `f`. The count is the sum over the targets. As with the
   reference check, a target whose section id the document's root cannot reach
   makes the field undecidable here, so it is skipped rather than reported, and
   an empty value is completeness, not a count. */
std::vector<SpecValidationError>
validateCountInstances(const SpecReflection& refl, const SpecDocument& doc) {
  const std::vector<FormInstance> forms = resolvedForms(refl, doc);
  bool any = std::any_of(forms.begin(), forms.end(), [](const FormInstance& f) {
    return std::any_of(
        f.field->formFields.begin(), f.field->formFields.end(),
        [](const FormFieldSpec& ff) { return !ff.countOf.empty(); });
  });
  if (!any) {
    return {};
  }
  const std::set<std::string> scope = registryScope(refl, doc);

  // Every entry, by its class's section id, with the form values its own form
  // members hold.
  EntriesById entriesById;
  std::vector<std::string> listPaths = doc.listPaths();
  std::sort(listPaths.begin(), listPaths.end());
  for (const std::string& listPath : listPaths) {
    for (const std::string& item : doc.listItems(listPath)) {
      auto res = refl.resolve(item);
      if (!res.has_value() || res->targetClass == nullptr ||
          res->targetClass->sectionId.empty()) {
        continue;
      }
      entriesById[res->targetClass->sectionId].push_back(item);
    }
  }
  ValuesByItem valuesByItem;
  for (const std::string& path : doc.formPaths()) {
    std::size_t slash = path.rfind('/');
    if (slash == std::string::npos || slash == 0) {
      continue;
    }
    auto res = refl.resolve(path);
    if (!res.has_value() || res->field == nullptr) {
      continue;
    }
    const std::string owner = path.substr(0, slash);
    for (const FormFieldSpec& ff : res->field->formFields) {
      std::string v = trimmed(typedValue(doc.formField(path, ff.name), ff));
      if (v.empty()) {
        continue;
      }
      valuesByItem[owner][ff.name].insert(v);
    }
  }

  std::vector<SpecValidationError> errors;
  for (const FormInstance& form : forms) {
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (ff.countOf.empty()) {
        continue;
      }
      const std::string stated =
          trimmed(typedValue(doc.formField(form.path, ff.name), ff));
      if (stated.empty()) {
        continue;
      }
      // A target that is no filter, or whose entries the root cannot reach,
      // makes the count undecidable here: skipped, never reported.
      const std::optional<std::vector<SpecPlaceFilter>> filters =
          countFilters(ff.countOf, scope);
      if (!filters) {
        continue;
      }
      const std::size_t lastSlash = form.path.rfind('/');
      const std::string owner = lastSlash == std::string::npos
                                    ? std::string()
                                    : form.path.substr(0, lastSlash);
      long long counted = 0;
      std::string targets;
      for (const SpecPlaceFilter& t : *filters) {
        counted += countFilterEntries(t, owner, entriesById, valuesByItem);
      }
      for (const std::string& t : ff.countOf) {
        if (!targets.empty())
          targets += " + ";
        targets += t;
      }
      if (!allDigits(stated)) {
        errors.push_back({form.path, kSpecValidationCodeCountMismatch,
                          "form field \"" + ff.name + "\" states \"" + stated +
                              "\", which is not a whole number — it counts " +
                              targets + ", of which the document holds " +
                              std::to_string(counted)});
      } else if (!digitsEqual(stated, counted)) {
        errors.push_back({form.path, kSpecValidationCodeCountMismatch,
                          "form field \"" + ff.name + "\" states " + stated +
                              ", but the document holds " +
                              std::to_string(counted) + " (counting " +
                              targets + ")"});
      }
    }
  }
  return errors;
}

/* Whether `s` reads as `^-?[0-9]+(\.[0-9]+)?$`. */
bool isNumberText(const std::string& s) {
  std::size_t i = 0;
  if (i < s.size() && s[i] == '-')
    i++;
  std::size_t start = i;
  while (i < s.size() && s[i] >= '0' && s[i] <= '9')
    i++;
  if (i == start)
    return false;
  if (i < s.size() && s[i] == '.') {
    i++;
    std::size_t frac = i;
    while (i < s.size() && s[i] >= '0' && s[i] <= '9')
      i++;
    if (i == frac)
      return false;
  }
  return i == s.size();
}

double pow10Int(int exponent) {
  double v = 1.0;
  for (int i = 0; i < (exponent < 0 ? -exponent : exponent); i++)
    v *= 10.0;
  return exponent < 0 ? 1.0 / v : v;
}

/* `v` as a whole number when it is one, else the shortest text that reads
   back as the same double. */
std::string formatNumber(double v) {
  if (v > -9e18 && v < 9e18 &&
      static_cast<double>(static_cast<long long>(v)) == v) {
    return std::to_string(static_cast<long long>(v));
  }
  char buf[64];
  for (int prec = 1; prec <= 17; prec++) {
    std::snprintf(buf, sizeof(buf), "%.*g", prec, v);
    if (std::strtod(buf, nullptr) == v)
      return buf;
  }
  std::snprintf(buf, sizeof(buf), "%.17g", v);
  return buf;
}

/* Instance-tier derived-value check (uamtc10): a `productOf` field must hold
   the product of its operands, and a `rankOf` field must rank the instances of
   its form by their score, highest first.

   **Operands.** A plain operand is a field of the same form; `F.x` is field
   `x` of the form `F` beside it, at `<owner>/F` where `<owner>` is the section
   holding this form. A numeric operand contributes its number, an enum operand
   its 1-based position among the enum's values. When the value or any operand
   is empty — or an operand is unreadable, which other checks report — the
   product is undecidable and is skipped; a stated value that is no number is
   reported regardless.

   **Precision.** The stated number is held to the precision it is written in:
   `2.8` matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.

   **Ranks.** Over every instance of the same form whose rank and score are
   both filled, the ranks must be the whole numbers 1 to n, each once, and an
   instance may not rank below one that scores lower. Equal scores take their
   ranks in any order. Each offending instance is reported once.

   The phase's findings, products and ranks together, are stable-sorted by
   form path. */
std::vector<SpecValidationError>
validateDerivedValues(const SpecReflection& refl, const SpecDocument& doc) {
  const std::vector<FormInstance> forms = resolvedForms(refl, doc);
  bool any = std::any_of(forms.begin(), forms.end(), [](const FormInstance& f) {
    return std::any_of(f.field->formFields.begin(), f.field->formFields.end(),
                       [](const FormFieldSpec& ff) {
                         return !ff.productOf.empty() || ff.rankOf.has_value();
                       });
  });
  if (!any) {
    return {};
  }

  // The number a filled form field contributes, or unset when it is empty or
  // unreadable.
  auto numberOf = [&](const std::string& formPath,
                      const FormFieldSpec& spec) -> std::optional<double> {
    const std::string v =
        trimmed(typedValue(doc.formField(formPath, spec.name), spec));
    if (v.empty())
      return std::nullopt;
    if (!spec.enumValues.empty()) {
      auto it = std::find(spec.enumValues.begin(), spec.enumValues.end(), v);
      if (it == spec.enumValues.end())
        return std::nullopt;
      return static_cast<double>(it - spec.enumValues.begin() + 1);
    }
    if (!isNumberText(v))
      return std::nullopt;
    return std::strtod(v.c_str(), nullptr);
  };

  // The spec of field `name` of the form at `path`, or null.
  auto specAt = [&](const std::string& path,
                    const std::string& name) -> const FormFieldSpec* {
    auto res = refl.resolve(path);
    if (!res.has_value() || res->kind != kSpecNodeKindForm ||
        res->field == nullptr) {
      return nullptr;
    }
    for (const FormFieldSpec& ff : res->field->formFields) {
      if (ff.name == name)
        return &ff;
    }
    return nullptr;
  };

  struct Ranked {
    std::string path;
    std::string name;
    std::string stated;
    double score;
  };
  std::vector<std::string> groupKeys;
  std::map<std::string, std::vector<Ranked>> ranked;

  std::vector<SpecValidationError> errors;
  for (const FormInstance& form : forms) {
    const std::size_t slash = form.path.rfind('/');
    const std::string owner =
        slash == std::string::npos ? std::string() : form.path.substr(0, slash);
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (!ff.productOf.empty()) {
        const std::string stated =
            trimmed(typedValue(doc.formField(form.path, ff.name), ff));
        if (!stated.empty()) {
          std::optional<double> product = 1.0;
          for (const std::string& operand : ff.productOf) {
            const std::size_t dot = operand.find('.');
            const std::string path = dot == std::string::npos
                                         ? form.path
                                         : owner + "/" + operand.substr(0, dot);
            const std::string name =
                dot == std::string::npos ? operand : operand.substr(dot + 1);
            const FormFieldSpec* spec = specAt(path, name);
            std::optional<double> n =
                spec == nullptr ? std::nullopt : numberOf(path, *spec);
            if (!n.has_value()) {
              product.reset();
              break;
            }
            *product *= *n;
          }
          std::string operands;
          for (const std::string& operand : ff.productOf) {
            if (!operands.empty())
              operands += " \xC3\x97 ";
            operands += operand;
          }
          if (!isNumberText(stated)) {
            errors.push_back(
                {form.path, kSpecValidationCodeDerivedValueMismatch,
                 "form field \"" + ff.name + "\" states \"" + stated +
                     "\", which is not a number \xE2\x80\x94 it is "
                     "the product " +
                     operands});
          } else if (product.has_value()) {
            const std::size_t sdot = stated.find('.');
            const int decimals =
                sdot == std::string::npos
                    ? 0
                    : static_cast<int>(stated.size() - sdot - 1);
            const double tolerance = 0.5 * pow10Int(-decimals) + 1e-9;
            double diff = std::strtod(stated.c_str(), nullptr) - *product;
            if (diff < 0)
              diff = -diff;
            if (diff > tolerance) {
              errors.push_back({form.path,
                                kSpecValidationCodeDerivedValueMismatch,
                                "form field \"" + ff.name + "\" states " +
                                    stated + ", but " + operands + " gives " +
                                    formatNumber(*product)});
            }
          }
        }
      }
      if (ff.rankOf.has_value()) {
        const std::string stated =
            trimmed(typedValue(doc.formField(form.path, ff.name), ff));
        const FormFieldSpec* scoreSpec = specAt(form.path, *ff.rankOf);
        std::optional<double> score = scoreSpec == nullptr
                                          ? std::nullopt
                                          : numberOf(form.path, *scoreSpec);
        if (!stated.empty() && score.has_value()) {
          const std::string key = (form.cls != nullptr ? form.cls->name : "") +
                                  "#" + form.field->name + "#" + ff.name;
          if (ranked.find(key) == ranked.end())
            groupKeys.push_back(key);
          ranked[key].push_back({form.path, ff.name, stated, *score});
        }
      }
    }
  }

  for (const std::string& key : groupKeys) {
    const std::vector<Ranked>& group = ranked[key];
    const long long n = static_cast<long long>(group.size());
    std::vector<std::optional<long long>> rankAt(group.size());
    std::map<long long, int> seen;
    for (std::size_t i = 0; i < group.size(); i++) {
      if (!allDigits(group[i].stated))
        continue;
      // A rank too long for any integer type is out of 1..n anyway.
      long long r = group[i].stated.size() > 18
                        ? n + 1
                        : std::strtoll(group[i].stated.c_str(), nullptr, 10);
      rankAt[i] = r;
      seen[r]++;
    }
    for (std::size_t i = 0; i < group.size(); i++) {
      const Ranked& e = group[i];
      std::string problem;
      if (!rankAt[i].has_value()) {
        problem = "states \"" + e.stated + "\", which is not a whole number";
      } else {
        const long long r = *rankAt[i];
        if (r < 1 || r > n || seen[r] > 1) {
          problem = "states rank " + std::to_string(r) + ", but the " +
                    std::to_string(n) + " ranked entries take the ranks 1 to " +
                    std::to_string(n) + ", each once";
        } else {
          for (std::size_t o = 0; o < group.size(); o++) {
            if (rankAt[o].has_value() && group[o].score < e.score &&
                *rankAt[o] < r) {
              problem = "ranks " + std::to_string(r) + " with score " +
                        formatNumber(e.score) + ", below an entry ranked " +
                        std::to_string(*rankAt[o]) + " with the lower score " +
                        formatNumber(group[o].score);
              break;
            }
          }
        }
      }
      if (!problem.empty()) {
        errors.push_back({e.path, kSpecValidationCodeDerivedValueMismatch,
                          "form field \"" + e.name + "\" " + problem});
      }
    }
  }

  // Like every phase's group, the findings are ordered by path; the sort is
  // stable, so a path's own findings keep the order they were found in.
  std::stable_sort(
      errors.begin(), errors.end(),
      [](const SpecValidationError& a, const SpecValidationError& b) {
        return a.path < b.path;
      });
  return errors;
}

/* A stored comma-joined `units` value (SOM §11.2) as its unit ids: split at
   the commas, each trimmed, empty pieces dropped. */
std::vector<std::string> splitUnits(const std::string& units) {
  std::vector<std::string> out;
  std::size_t start = 0;
  while (start <= units.size()) {
    std::size_t comma = units.find(',', start);
    if (comma == std::string::npos)
      comma = units.size();
    const std::string id = trimmed(units.substr(start, comma - start));
    if (!id.empty())
      out.push_back(id);
    start = comma + 1;
  }
  return out;
}

/* `CE-` followed by one or more capital letters — the area-code shape. */
bool isUnitAreaCode(const std::string& area) {
  if (area.size() < 4 || area.compare(0, 3, "CE-") != 0)
    return false;
  for (std::size_t i = 3; i < area.size(); i++) {
    if (area[i] < 'A' || area[i] > 'Z')
      return false;
  }
  return true;
}

/* Whether the section `res` resolves to routes anything to CodeSpecs — the
   `unitsUnrouted` test.

   A class *routes* when it carries `@CodeSpecKind` or declares a field that
   carries one (a field-level override routes that field's values). A class
   node (root, section, complex, complex list item) routes when any class
   reachable from its class (SpecReflection::reachableClassNames, itself
   included) routes. Any other node (a content, scalar or enum leaf, a form, a
   list, a scalar list item) routes when its field carries `@CodeSpecKind`,
   when the class declaring it — the class at the parent path — carries one,
   or when it is a list of complex items some class reachable from whose
   element class routes. */
bool routesToCodeSpecs(const SpecReflection& refl, const SpecResolution& res) {
  const SpecModel& model = refl.model();
  auto routes = [&](const std::string& name) {
    const SpecClass* cls = model.classNamed(name);
    if (cls == nullptr)
      return false;
    if (specCodeSpecKind(cls->annotations).has_value())
      return true;
    for (const SpecField& f : cls->fields) {
      if (specCodeSpecKind(f.annotations).has_value())
        return true;
    }
    return false;
  };
  auto reachRoutes = [&](const std::string& type) {
    for (const std::string& name : refl.reachableClassNames(type)) {
      if (routes(name))
        return true;
    }
    return false;
  };

  if (res.targetClass != nullptr)
    return reachRoutes(res.targetClass->name);
  const SpecField* field = res.field;
  if (field == nullptr)
    return false;
  if (specCodeSpecKind(field->annotations).has_value())
    return true;
  const std::size_t slash = res.path.rfind('/');
  if (slash != std::string::npos && slash > 0) {
    std::optional<SpecResolution> parent =
        refl.resolve(res.path.substr(0, slash));
    if (parent.has_value() && parent->targetClass != nullptr &&
        specCodeSpecKind(parent->targetClass->annotations).has_value()) {
      return true;
    }
  }
  return field->kind == kSpecFieldKindList && field->elementIsComplex &&
         !field->elementType.empty() && reachRoutes(field->elementType);
}

/* Instance-tier generation-unit check (SOM §11.2, phase 8).

   A **generation-unit entry** is a list item whose class carries
   `@NoArtifact(generation)` and declares a form field `unitId`; a **mapping**
   is a list item whose class carries `@NoArtifact(generation)` and declares a
   form field `area`; an **emitter** is such a list item declaring a form
   field `emitter`. All three are recognised by these facts, never by class
   name. Entries and mappings are visited in sorted list-path order, each
   list's items in their stored order — that order decides which of two
   entries declaring one `unitId` is "the second". An entry or mapping whose
   form holds no value at all is absence (an item just added), not a finding.

   Findings, all at the list item's path for the register and at the section's
   path for `units`: `duplicateUnitId`, `unitBuildsNothing`,
   `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying
   `units` one `unknownUnit` per undeclared id (in the order written) and
   `unitsUnrouted`. The group is sorted by path, stably, like every phase's. */
std::vector<SpecValidationError>
validateGenerationUnits(const SpecReflection& refl, const SpecDocument& doc) {
  std::vector<SpecValidationError> errors;
  std::set<std::string> declared;
  for (const std::string& listPath : doc.listPaths()) {
    for (const std::string& item : doc.listItems(listPath)) {
      std::optional<SpecResolution> res = refl.resolve(item);
      const SpecClass* cls = res.has_value() ? res->targetClass : nullptr;
      if (cls == nullptr)
        continue;
      std::optional<NoArtifactLink> noArtifact =
          specNoArtifact(cls->annotations);
      if (!noArtifact.has_value() || noArtifact->reason != "generation") {
        continue;
      }

      if (const SpecField* unitForm = specFormDeclaring(*cls, "unitId")) {
        const std::string formPath =
            specPathJoin(item, SpecReflection::fieldSegment(*unitForm));
        auto value = [&](const std::string& f) {
          return trimmed(doc.formField(formPath, f));
        };
        if (!doc.formFieldNames(formPath).empty()) {
          const std::string id = value("unitId");
          if (!id.empty() && !declared.insert(id).second) {
            errors.push_back(
                {item, kSpecValidationCodeDuplicateUnitId,
                 "generation unit \"" + id + "\" is declared twice"});
          }
          if (value("deploymentTarget").empty() && value("component").empty()) {
            errors.push_back({item, kSpecValidationCodeUnitBuildsNothing,
                              "generation unit \"" + id +
                                  "\" builds neither a deploymentTarget "
                                  "nor a component"});
          }
        }
      }

      if (const SpecField* areaForm = specFormDeclaring(*cls, "area")) {
        const std::string formPath =
            specPathJoin(item, SpecReflection::fieldSegment(*areaForm));
        const std::string area = trimmed(doc.formField(formPath, "area"));
        if (!area.empty() && !isUnitAreaCode(area)) {
          errors.push_back({item, kSpecValidationCodeUnitAreaMalformed,
                            "mapping area \"" + area +
                                "\" is not an area code (CE-\xe2\x80\xa6)"});
        }
      }

      if (const SpecField* emitterForm = specFormDeclaring(*cls, "emitter")) {
        const std::string formPath =
            specPathJoin(item, SpecReflection::fieldSegment(*emitterForm));
        const std::string emitter = trimmed(doc.formField(formPath, "emitter"));
        if (!emitter.empty() && !specIsStandardEmitter(emitter)) {
          std::string known;
          for (const char* e : kSpecStandardEmitters) {
            if (!known.empty())
              known += ", ";
            known += e;
          }
          errors.push_back({item, kSpecValidationCodeUnitEmitterUnknown,
                            "emitter \"" + emitter +
                                "\" is no standard emitter (" + known + ")"});
        }
      }
    }
  }

  for (const std::string& path : doc.unitsPaths()) {
    for (const std::string& id : splitUnits(doc.units(path))) {
      if (declared.count(id) == 0) {
        errors.push_back(
            {path, kSpecValidationCodeUnknownUnit,
             "units names \"" + id + "\", which no generation unit declares"});
      }
    }
    std::optional<SpecResolution> res = refl.resolve(path);
    if (res.has_value() && !routesToCodeSpecs(refl, *res)) {
      errors.push_back(
          {path, kSpecValidationCodeUnitsUnrouted,
           "units is set on a section that routes nothing to CodeSpecs"});
    }
  }

  std::stable_sort(
      errors.begin(), errors.end(),
      [](const SpecValidationError& a, const SpecValidationError& b) {
        return a.path < b.path;
      });
  return errors;
}

/* `^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$`: section-id shaped. */
bool sectionIdShaped(const std::string& id) {
  if (id.empty() || id[0] < 'A' || id[0] > 'Z')
    return false;
  bool afterHyphen = false;
  for (std::size_t i = 1; i < id.size(); i++) {
    const char c = id[i];
    if (c == '-') {
      if (afterHyphen)
        return false;
      afterHyphen = true;
    } else if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) {
      afterHyphen = false;
    } else {
      return false;
    }
  }
  return !afterHyphen;
}

/* Phase 12: the section ids a value's prose names (`danglingProseReference`,
   `tom_specs_model_rules.md` §6.2.8). A same-document reference `[ID]` must
   name a section of the document: a section the document's roots reach in the
   model (its fixed section id) or a list item it holds (its effective id). A
   candidate is section-id shaped, its first segment a section id of the model
   (an `[x]` or `[1]` names no section). A bare id counts only when it starts
   with the item-id stem of a list whose entries the document can hold
   (`INEN-INTE-` of `INEN-INTE-xxx`); one of a registry out of scope is another
   document's, resolved in the set (`crossProseReferenceDangling`). Read:
   content leaves and form preambles holding prose, and the text form fields
   that are no reference, enum, code, URL or stated value; embedded members are
   not prose. */
std::vector<SpecValidationError>
validateProseReferences(const SpecReflection& refl, const SpecDocument& doc) {
  std::vector<SpecValidationError> errors;
  const std::set<std::string> roots = specDocumentRootTypes(refl, doc);
  if (roots.empty())
    return errors;
  const SpecSectionIdNames names = specSectionIdNames(refl, roots);
  std::set<std::string> known = names.fixed;
  for (const std::string& id : specItemSectionIds(refl, doc))
    known.insert(id);

  for (const SpecProseValue& v : specProseValues(refl, doc)) {
    if (v.text.find('-') == std::string::npos &&
        v.text.find('[') == std::string::npos)
      continue;
    const std::string where =
        v.field ? "form field \"" + *v.field + "\"" : "the text";
    const SpecProseReferences refs = specProseReferences(v.text);
    std::set<std::string> seen;
    for (const std::string& id : refs.sameDocument) {
      if (!names.isModelId(id) || known.count(id) != 0 ||
          !seen.insert(id).second)
        continue;
      errors.push_back({v.path, kSpecValidationCodeDanglingProseReference,
                        where + " names [" + id +
                            "], which names no section of the document"});
    }
    for (const std::string& id : refs.bare) {
      if (!names.inScopeStem(id) || known.count(id) != 0 ||
          !seen.insert(id).second)
        continue;
      errors.push_back({v.path, kSpecValidationCodeDanglingProseReference,
                        where + " names " + id +
                            ", which names no section of the document"});
    }
  }
  return errors;
}

/* The first form field of `cls` whose form holds a field `name`; null when
   none. */
const SpecField* formWith(const SpecClass& cls, const std::string& name) {
  for (const SpecField& f : cls.fields) {
    if (f.kind != kSpecFieldKindForm)
      continue;
    for (const FormFieldSpec& ff : f.formFields) {
      if (ff.name == name)
        return &f;
    }
  }
  return nullptr;
}

/* `^(\d+)([a-z]+)$` over `word`: the length of its number, or 0 when it is no
   label. */
std::size_t labelNumberLength(const std::string& word) {
  std::size_t n = 0;
  while (n < word.size() && word[n] >= '0' && word[n] <= '9')
    n++;
  if (n == 0)
    return 0;
  std::size_t k = n;
  while (k < word.size() && word[k] >= 'a' && word[k] <= 'z')
    k++;
  return k > n && k == word.size() ? n : 0;
}

/* Phase 13: the shape of a use case (SOM §9). Recognised by the model's facts,
   never by class name: an **extension** is a list item whose class has a form
   field `branchPoint` referring to `S.@sectionId`, and may hold a `returnKind`
   (`resumeAtStep` resumes) and, in a member form, a `resumeStep`; a **step**
   is a list item of class `S` holding the form field `stepNumber`; a **use
   case** is the nearest list item above a step list. Steps and extensions are
   read in path order, the use cases' steps in list order. */
std::vector<SpecValidationError> validateUseCases(const SpecReflection& refl,
                                                  const SpecDocument& doc) {
  // Every list item, with its class (in path order).
  std::vector<std::pair<std::string, const SpecClass*>> itemClasses;
  std::map<std::string, const SpecClass*> itemClass;
  std::map<std::string, std::string> listOf;
  const std::vector<std::string> listPaths = doc.listPaths();
  for (const std::string& listPath : listPaths) {
    for (const std::string& item : doc.listItems(listPath)) {
      const std::optional<SpecResolution> res = refl.resolve(item);
      if (res && res->targetClass != nullptr) {
        itemClasses.emplace_back(item, res->targetClass);
        itemClass[item] = res->targetClass;
      }
      listOf[item] = listPath;
    }
  }
  auto nearestItem =
      [&](const std::string& path) -> std::optional<std::string> {
    std::string p = path;
    while (true) {
      const std::size_t slash = p.rfind('/');
      if (slash == std::string::npos)
        return std::nullopt;
      p = p.substr(0, slash);
      if (listOf.count(p) != 0)
        return p;
    }
  };
  auto classOf = [&](const std::string& item) -> const SpecClass* {
    const auto it = itemClass.find(item);
    return it == itemClass.end() ? nullptr : it->second;
  };

  // The step classes the model's `branchPoint` fields name, and the extension
  // classes holding them.
  const std::string suffix = std::string(".") + kSectionIdSlot;
  std::set<std::string> stepClasses;
  std::set<std::string> extensionClasses;
  for (const SpecClass* c : refl.model().classesInOrder()) {
    const SpecField* branch = formWith(*c, "branchPoint");
    if (branch == nullptr)
      continue;
    std::vector<std::string> targets;
    for (const FormFieldSpec& ff : branch->formFields) {
      if (ff.name != "branchPoint")
        continue;
      for (const std::string& t : ff.refersTo) {
        if (t.size() >= suffix.size() &&
            t.compare(t.size() - suffix.size(), suffix.size(), suffix) == 0)
          targets.push_back(t.substr(0, t.size() - suffix.size()));
      }
      break;
    }
    if (targets.empty() || c->sectionId.empty())
      continue;
    stepClasses.insert(targets.begin(), targets.end());
    extensionClasses.insert(c->sectionId);
  }
  std::vector<std::string> extensions;
  for (const auto& [item, cls] : itemClasses) {
    if (!cls->sectionId.empty() && extensionClasses.count(cls->sectionId) != 0)
      extensions.push_back(item);
  }
  std::vector<SpecValidationError> errors;
  if (stepClasses.empty())
    return errors;

  // The steps, by use case (in list order), with their effective ids.
  std::map<std::string, std::vector<std::string>> steps;
  std::map<std::string, std::string> stepId;
  std::map<std::string, std::string> stepOwner;
  for (const std::string& listPath : listPaths) {
    const std::vector<std::string> items = doc.listItems(listPath);
    const std::optional<SpecResolution> res = refl.resolve(listPath);
    std::string pattern;
    std::string stem;
    if (res && res->field != nullptr) {
      pattern = res->field->sectionIdPattern;
      stem = res->field->name;
    } else {
      const std::size_t slash = listPath.rfind('/');
      stem = slash == std::string::npos ? listPath : listPath.substr(slash + 1);
    }
    for (std::size_t i = 0; i < items.size(); i++) {
      const SpecClass* cls = classOf(items[i]);
      if (cls == nullptr || cls->sectionId.empty() ||
          stepClasses.count(cls->sectionId) == 0 ||
          formWith(*cls, "stepNumber") == nullptr)
        continue;
      const std::optional<std::string> owner = nearestItem(items[i]);
      if (!owner)
        continue;
      steps[*owner].push_back(items[i]);
      stepOwner[items[i]] = *owner;
      stepId[items[i]] =
          effectiveListItemSectionId(doc.itemSectionIdOpt(items[i]), pattern,
                                     static_cast<long long>(i) + 1, stem);
    }
  }

  auto formPath = [&](const std::string& item, const std::string& field) {
    const SpecField* f = formWith(*classOf(item), field);
    return specPathJoin(item, SpecReflection::fieldSegment(*f));
  };
  auto value = [&](const std::string& item, const std::string& field) {
    const SpecClass* cls = classOf(item);
    const SpecField* f = cls == nullptr ? nullptr : formWith(*cls, field);
    if (f == nullptr)
      return std::string();
    return trimmed(applyInlineMarksText(
        doc.formField(specPathJoin(item, SpecReflection::fieldSegment(*f)),
                      field),
        false));
  };

  // 1. The step numbers of each use case run 1 … n (std::map: sorted keys).
  for (const auto& [owner, list] : steps) {
    std::vector<std::string> numbers;
    for (const std::string& s : list)
      numbers.push_back(value(s, "stepNumber"));
    for (std::size_t i = 0; i < list.size(); i++) {
      if (numbers[i] == std::to_string(i + 1))
        continue;
      std::string all;
      for (std::size_t k = 0; k < numbers.size(); k++) {
        if (k > 0)
          all += ", ";
        all += numbers[k].empty() ? "?" : numbers[k];
      }
      errors.push_back({formPath(list[i], "stepNumber"),
                        kSpecValidationCodeUseCaseStepNumbering,
                        "step " + std::to_string(i + 1) +
                            " of the use case is numbered \"" + numbers[i] +
                            "\"; the steps are numbered " + all + ", not 1 … " +
                            std::to_string(list.size())});
      break;
    }
  }

  // 2–4. Each extension's label, branch and resume steps, and return.
  std::map<std::string, std::map<std::string, std::string>> labels;
  for (const std::string& ext : extensions) {
    const std::optional<std::string> owner = nearestItem(ext);
    const std::vector<std::string>* ownSteps = nullptr;
    if (owner) {
      const auto it = steps.find(*owner);
      if (it != steps.end())
        ownSteps = &it->second;
    }
    auto resolve = [&](const std::string& id) -> const std::string* {
      if (ownSteps == nullptr)
        return nullptr;
      for (const std::string& s : *ownSteps) {
        if (stepId[s] == id)
          return &s;
      }
      return nullptr;
    };
    auto elsewhere = [&](const std::string& id) {
      for (const auto& [s, sid] : stepId) {
        if (sid == id && (!owner || stepOwner[s] != *owner))
          return true;
      }
      return false;
    };

    const std::string branch = value(ext, "branchPoint");
    const std::string* branchStep = branch.empty() ? nullptr : resolve(branch);
    std::vector<std::pair<std::string, std::string>> targets; // kind, field
    if (!branch.empty())
      targets.emplace_back("branch", "branchPoint");
    const SpecField* resumeForm = formWith(*classOf(ext), "resumeStep");
    const std::string resume =
        resumeForm == nullptr ? std::string() : value(ext, "resumeStep");
    if (!resume.empty())
      targets.emplace_back("resume", "resumeStep");
    for (const auto& [kind, field] : targets) {
      const std::string& id = kind == "branch" ? branch : resume;
      if (resolve(id) == nullptr && elsewhere(id)) {
        errors.push_back({formPath(ext, field),
                          kSpecValidationCodeExtensionTargetForeign,
                          "the " + kind + " step " + id +
                              " is a step of another use case, not of this "
                              "one"});
      }
    }

    // The label names the branch step's number, once per use case.
    const std::string headline =
        trimmed(applyInlineMarksText(doc.headline(ext), false));
    std::size_t end = 0;
    while (end < headline.size() &&
           !std::isspace(static_cast<unsigned char>(headline[end])))
      end++;
    const std::string word = headline.substr(0, end);
    const std::size_t numberLength = labelNumberLength(word);
    if (numberLength > 0) {
      const std::string number = word.substr(0, numberLength);
      std::map<std::string, std::string>& seen = labels[owner ? *owner : ""];
      const auto first = seen.find(word);
      if (first != seen.end()) {
        errors.push_back(
            {ext, kSpecValidationCodeExtensionLabelMismatch,
             "the label " + word + " is used by " + first->second + " too"});
      } else {
        seen[word] = ext;
      }
      if (branchStep != nullptr) {
        const std::string stated = value(*branchStep, "stepNumber");
        if (!stated.empty() && stated != number) {
          errors.push_back({ext, kSpecValidationCodeExtensionLabelMismatch,
                            "the label " + word + " names step " + number +
                                ", but the branch step " + branch +
                                " is step " + stated});
        }
      }
    }

    // A resuming extension names its resume step; no other one does.
    const std::string returnKind = value(ext, "returnKind");
    if (resumeForm == nullptr || returnKind.empty())
      continue;
    const bool resumes = returnKind == "resumeAtStep";
    if (resumes && resume.empty()) {
      errors.push_back(
          {formPath(ext, "resumeStep"), kSpecValidationCodeResumeStepMissing,
           "the extension resumes at a step but names no resume step"});
    } else if (!resumes && !resume.empty()) {
      errors.push_back({formPath(ext, "resumeStep"),
                        kSpecValidationCodeResumeStepMissing,
                        "the extension does not resume (" + returnKind +
                            ") but names the resume step " + resume});
    }
  }
  return errors;
}

} // namespace

SpecReferenceDeclarations specReferenceDeclarations(const SpecReflection& refl,
                                                    const SpecDocument& doc) {
  return referenceDeclarations(refl, doc, resolvedForms(refl, doc));
}

std::vector<SpecReferenceValue> specReferenceValues(const SpecReflection& refl,
                                                    const SpecDocument& doc) {
  std::vector<SpecReferenceValue> out;
  for (const FormInstance& form : resolvedForms(refl, doc)) {
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (ff.refersTo.empty())
        continue;
      std::string value = typedValue(doc.formField(form.path, ff.name), ff);
      if (trimmed(value).empty())
        continue;
      out.push_back({form.path, &ff, std::move(value)});
    }
  }
  return out;
}

std::set<std::string> specRegistryScope(const SpecReflection& refl,
                                        const SpecDocument& doc) {
  return registryScope(refl, doc);
}

std::string specRegistrySectionId(const std::string& target) {
  return registrySectionId(target);
}

namespace {

/* Whether a value of `doc` (content, form field or headline) holds a release
 * change mark. */
bool holdsReleaseChangeMarks(const SpecDocument& doc) {
  for (const std::string& p : doc.contentPaths()) {
    if (hasReleaseChangeMarks(doc.content(p)))
      return true;
  }
  for (const std::string& p : doc.formPaths()) {
    for (const std::string& f : doc.formFieldNames(p)) {
      if (hasReleaseChangeMarks(doc.formField(p, f)))
        return true;
    }
  }
  for (const std::string& p : doc.headlinePaths()) {
    if (hasReleaseChangeMarks(doc.headline(p)))
      return true;
  }
  return false;
}

/* One `changesMalformed` per section whose heading change ids are not a list
 * of distinct change items, naming the first problem. */
std::vector<SpecValidationError> validateChanges(const SpecDocument& doc) {
  std::vector<SpecValidationError> out;
  for (const std::string& path : doc.changesPaths()) {
    std::vector<std::string> items = doc.changes(path).value_or(
        std::vector<std::string>());
    std::optional<std::string> problem = changesProblem(items);
    if (!problem)
      continue;
    out.push_back({path, kSpecValidationCodeChangesMalformed,
                   "heading change ids \"" + joinChanges(items) + "\": " +
                       *problem});
  }
  return out;
}

/* Phase 11: the findings of every filled embedded content leaf of `doc`. */
std::vector<SpecValidationError>
validateEmbedded(const SpecModel& model, const SpecReflection& refl,
                 const SpecDocument& doc, const SpecSchemaResolver* schemas) {
  std::vector<SpecValidationError> out;
  std::unique_ptr<SpecSchemaResolver> made;
  for (const std::string& path : doc.contentPaths()) {
    std::optional<SpecResolution> res = refl.resolve(path);
    if (!res || res->kind != kSpecNodeKindContent)
      continue;
    std::optional<SpecEmbeddedContent> def =
        SpecEmbeddedContent::ofField(res->field);
    if (!def)
      continue;
    if (schemas == nullptr) {
      if (!made)
        made = std::make_unique<SpecSchemaResolver>();
      schemas = made.get();
    }
    for (const SpecEmbeddedFinding& f :
         checkEmbeddedStored(doc.content(path), *def, *schemas,
                             specEmbeddedSectionId(model, doc, path))) {
      SpecValidationError e{path, f.code, f.message, f.line};
      out.push_back(std::move(e));
    }
  }
  return out;
}

} // namespace

std::vector<SpecValidationError> validateDocument(const SpecModel& model,
                                                  const SpecDocument& doc) {
  return validateDocument(model, doc, nullptr);
}

std::vector<SpecValidationError>
validateDocument(const SpecModel& model, const SpecDocument& stored,
                 const SpecSchemaResolver* schemas) {
  // A document holding release change marks (SOM §11.9.3) is checked as the
  // release has it so far (its release view, the marks read accepted); the
  // embedded members, the review annotations and the heading change ids stay
  // on the document as stored.
  std::optional<SpecDocument> view;
  if (holdsReleaseChangeMarks(stored))
    view = specReleaseView(stored, model, schemas);
  const SpecDocument& doc = view ? *view : stored;
  std::vector<SpecValidationError> out;
  SpecReflection refl(model);

  auto push = [&](const std::string& path, const std::string& code,
                  const std::string& message) {
    out.push_back({path, code, message});
  };

  // 1. Content/scalar/enum leaves (contentPaths already byte-sorted).
  for (const std::string& path : doc.contentPaths()) {
    auto res = refl.resolve(path);
    if (!res.has_value()) {
      push(path, kSpecValidationCodeDanglingPath,
           "path does not resolve to any model node");
      continue;
    }
    // A form node is the one non-leaf that legitimately carries content: it is
    // the form's preamble, the free text before the first field line (SOM §11.4
    // rule 7), in the same slot a plain section's body uses.
    // A wrapper section (TextSection, ...) is the other: its class is not
    // exported, so it resolves to no class and its text is stored at its own
    // path, the way the YAML codec writes it.
    const bool isWrapperSection =
        res->kind == kSpecNodeKindSection && res->targetClass == nullptr;
    if (!res->isValueLeaf() && res->kind != kSpecNodeKindForm &&
        !isWrapperSection) {
      push(path, kSpecValidationCodeKindMismatch,
           "expected a value leaf but path resolves to " + res->kind);
      continue;
    }
    if (res->kind == kSpecNodeKindScalar) {
      const std::string type =
          res->field != nullptr ? res->field->type : std::string();
      const std::string value = doc.content(path);
      if (!somTypedTextReadable(type, value)) {
        push(path, kSpecValidationCodeValueTypeMismatch,
             "holds \"" + value + "\", which is not readable as " +
                 somScalarBase(type));
      }
    }
  }

  // 2. Form sections.
  for (const std::string& path : doc.formPaths()) {
    auto res = refl.resolve(path);
    if (!res.has_value()) {
      push(path, kSpecValidationCodeDanglingPath,
           "path does not resolve to any model node");
      continue;
    }
    if (res->field == nullptr || res->kind != kSpecNodeKindForm) {
      push(path, kSpecValidationCodeKindMismatch,
           "expected a form section but path resolves to " + res->kind);
      continue;
    }
    const SpecField* field = res->field;
    for (const std::string& name : doc.formFieldNames(path)) {
      const FormFieldSpec* spec = nullptr;
      for (const FormFieldSpec& ff : field->formFields) {
        if (ff.name == name) {
          spec = &ff;
          break;
        }
      }
      if (spec == nullptr) {
        push(path, kSpecValidationCodeUnknownFormField,
             "form field \"" + name + "\" is not declared on " + field->name);
        continue;
      }
      if (spec->enumValues.empty()) {
        const std::string text = typedValue(doc.formField(path, name), *spec);
        // A stated count (`countOf`) is checked by countMismatch, a derived
        // value (`productOf` / `rankOf`) by derivedValueMismatch, which already
        // report text that is no number; one finding is enough.
        if (spec->countOf.empty() && spec->productOf.empty() &&
            !spec->rankOf.has_value() &&
            !somTypedTextReadable(spec->type, text)) {
          push(path, kSpecValidationCodeValueTypeMismatch,
               "form field \"" + name + "\" holds \"" + text +
                   "\", which is not readable as " + somScalarBase(spec->type));
        }
        continue;
      }
      const std::string value = typedValue(doc.formField(path, name), *spec);
      // Absence is not a bad value.
      if (value.empty()) {
        continue;
      }
      bool known = false;
      for (const std::string& v : spec->enumValues) {
        if (v == value) {
          known = true;
          break;
        }
      }
      if (!known) {
        std::string allowed;
        for (std::size_t k = 0; k < spec->enumValues.size(); ++k) {
          if (k > 0) {
            allowed += ", ";
          }
          allowed += spec->enumValues[k];
        }
        push(path, kSpecValidationCodeEnumValueUnknown,
             "form field \"" + name + "\" holds \"" + value + "\", which " +
                 spec->type + " does not declare (" + allowed + ")");
      }
    }
    // A form the document holds must fill its required fields; the declared
    // order makes the findings for one form stable.
    std::string formName = field->name;
    const std::size_t slash = path.rfind('/');
    if (slash != std::string::npos && slash > 0) {
      auto owner = refl.resolve(path.substr(0, slash));
      if (owner.has_value() && owner->targetClass != nullptr) {
        formName = owner->targetClass->name + "." + field->name;
      }
    }
    for (const FormFieldSpec& ff : field->formFields) {
      if (!ff.required) {
        continue;
      }
      if (trimmed(typedValue(doc.formField(path, ff.name), ff)).empty()) {
        push(path, kSpecValidationCodeMissingRequiredField,
             "form field \"" + ff.name + "\" is required on " + formName +
                 " but empty");
      }
    }
  }

  // 3. Lists (container kind + @Min count on populated lists).
  for (const std::string& path : doc.listPaths()) {
    auto res = refl.resolve(path);
    if (!res.has_value()) {
      push(path, kSpecValidationCodeDanglingPath,
           "path does not resolve to any model node");
      continue;
    }
    if (res->field == nullptr || res->kind != kSpecNodeKindList) {
      push(path, kSpecValidationCodeKindMismatch,
           "expected a list but path resolves to " + res->kind);
      continue;
    }
    const SpecField* field = res->field;
    if (field->hasMin) {
      long long count = static_cast<long long>(doc.listItemCount(path));
      if (count < field->min) {
        push(path, kSpecValidationCodeMinItems,
             "list holds " + formatI64(count) +
                 " item(s) but requires at least " + formatI64(field->min));
      }
    }
  }

  // 4. @OneOf/@Case instances: a populated subsection the chosen discriminator
  // does not select. Only here can we see which case a document actually
  // wrote — the static tier can only check the annotations are well formed.
  for (SpecValidationError& e : validateOneOfInstances(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 5. `refersTo` references: an id no entry of its target registries declares
  // in this document. The static tier has checked the targets are resolvable;
  // only here can we see whether the id a document wrote is one it declares.
  for (SpecValidationError& e : validateReferenceInstances(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 6. Stated counts: a `countOf` form field states how many entries the
  // document holds; only the instance tier can count them.
  for (SpecValidationError& e : validateCountInstances(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 7. Derived values: a `productOf` field holds the product of its operands,
  // a `rankOf` field ranks the instances of its form by their score.
  for (SpecValidationError& e : validateDerivedValues(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
  // section names must be declared, a section carrying units must route
  // something, and the register itself must be well-formed.
  for (SpecValidationError& e : validateGenerationUnits(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
  // §9.7): phase 9 the derivations (@DerivedFrom, in dependency order),
  // phase 10 the links read against them (summaries, extracted links, inverse
  // ends, @SameAs copies). Phase 10 reads the values phase 9 derives and a
  // pending value is listed once for both, so the two report together, as
  // validateLinks returns them: sorted by path, then by code.
  for (SpecValidationError& e : validateLinks(model, doc)) {
    out.push_back(std::move(e));
  }

  // 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
  // leaf, in path order, parsed and checked against its schema as DocSpecs
  // checks it.
  for (SpecValidationError& e : validateEmbedded(model, refl, stored, schemas)) {
    out.push_back(std::move(e));
  }

  // 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
  // bare id of a registry the document reaches that names no section of it.
  for (SpecValidationError& e : validateProseReferences(refl, doc)) {
    out.push_back(std::move(e));
  }

  // 13. The shape of a use case: its step numbers, its extensions' labels,
  // branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
  // `extensionTargetForeign`, `resumeStepMissing`).
  for (SpecValidationError& e : validateUseCases(refl, doc)) {
    out.push_back(std::move(e));
  }

  // Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
  // comment blocks, question blocks and inline marks. Findings, never parse
  // rejections — the rest of the document still validates.
  for (SpecValidationError& e : validateReviewAnnotations(stored)) {
    out.push_back(std::move(e));
  }

  // And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
  // `changesMalformed`), in path order.
  for (SpecValidationError& e : validateChanges(stored)) {
    out.push_back(std::move(e));
  }

  return out;
}

int specValidationCodeIndex(const std::string& code) {
  int i = 0;
  for (const char* c : kSpecValidationAllCodes) {
    if (code == c)
      return i;
    i++;
  }
  return -1;
}

std::vector<SpecDerivedNumber> specDerivedNumbers(const SpecModel& model,
                                                  const SpecDocument& doc,
                                                  bool readProposed) {
  const SpecReflection refl(model);
  const std::vector<FormInstance> forms = resolvedForms(refl, doc);

  // The trimmed value, unset when the form holds no such field.
  auto read = [&](const std::string& path,
                  const std::string& name) -> std::optional<std::string> {
    const std::string* raw = doc.formFieldOpt(path, name);
    if (raw == nullptr)
      return std::nullopt;
    if (raw->find('{') == std::string::npos)
      return trimmed(*raw);
    return trimmed(applyInlineMarksText(*raw, readProposed));
  };

  std::vector<SpecDerivedNumber> out;

  // countOf.
  const std::set<std::string> scope = registryScope(refl, doc);
  EntriesById entriesById;
  std::vector<std::string> listPaths = doc.listPaths();
  std::sort(listPaths.begin(), listPaths.end());
  for (const std::string& listPath : listPaths) {
    for (const std::string& item : doc.listItems(listPath)) {
      auto res = refl.resolve(item);
      if (!res.has_value() || res->targetClass == nullptr ||
          res->targetClass->sectionId.empty()) {
        continue;
      }
      entriesById[res->targetClass->sectionId].push_back(item);
    }
  }
  ValuesByItem valuesByItem;
  for (const std::string& path : doc.formPaths()) {
    const std::size_t slash = path.rfind('/');
    if (slash == std::string::npos || slash == 0)
      continue;
    auto res = refl.resolve(path);
    if (!res.has_value() || res->field == nullptr)
      continue;
    for (const FormFieldSpec& ff : res->field->formFields) {
      const std::string v = read(path, ff.name).value_or("");
      if (v.empty())
        continue;
      valuesByItem[path.substr(0, slash)][ff.name].insert(v);
    }
  }
  auto ownerOf = [](const std::string& formPath) {
    const std::size_t slash = formPath.rfind('/');
    return slash == std::string::npos ? std::string()
                                      : formPath.substr(0, slash);
  };
  for (const FormInstance& form : forms) {
    const std::string owner = ownerOf(form.path);
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (ff.countOf.empty())
        continue;
      const std::optional<std::vector<SpecPlaceFilter>> targets =
          countFilters(ff.countOf, scope);
      if (!targets)
        continue;
      long long counted = 0;
      for (const SpecPlaceFilter& t : *targets) {
        counted += countFilterEntries(t, owner, entriesById, valuesByItem);
      }
      out.push_back({form.path, ff.name, std::to_string(counted)});
    }
  }

  // productOf, then rankOf over the products just derived.
  std::map<std::string, double> products;
  // The fraction digits each product carries: the sum of its operands', so a
  // product of decimals is written exactly (0.7 x 3 = 2.1, never
  // 2.0999999999999996).
  std::map<std::string, int> productDigits;
  auto specAt = [&](const std::string& path,
                    const std::string& name) -> const FormFieldSpec* {
    auto res = refl.resolve(path);
    if (!res.has_value() || res->kind != kSpecNodeKindForm ||
        res->field == nullptr) {
      return nullptr;
    }
    for (const FormFieldSpec& ff : res->field->formFields) {
      if (ff.name == name)
        return &ff;
    }
    return nullptr;
  };
  auto numberOf = [&](const std::string& path,
                      const FormFieldSpec& spec) -> std::optional<double> {
    auto derived = products.find(path + "#" + spec.name);
    if (derived != products.end())
      return derived->second;
    const std::string v = read(path, spec.name).value_or("");
    if (v.empty())
      return std::nullopt;
    if (!spec.enumValues.empty()) {
      auto it = std::find(spec.enumValues.begin(), spec.enumValues.end(), v);
      if (it == spec.enumValues.end())
        return std::nullopt;
      return static_cast<double>(it - spec.enumValues.begin() + 1);
    }
    if (!isNumberText(v))
      return std::nullopt;
    return std::strtod(v.c_str(), nullptr);
  };

  // The fraction digits of the operand `spec` at `path` (0 for an enum), as
  // a Dart string's length counts them.
  auto fractionDigitsOf = [&](const std::string& path,
                              const FormFieldSpec& spec) -> int {
    auto derived = productDigits.find(path + "#" + spec.name);
    if (derived != productDigits.end())
      return derived->second;
    if (!spec.enumValues.empty())
      return 0;
    const std::string v = read(path, spec.name).value_or("");
    const std::size_t dot = v.find('.');
    if (dot == std::string::npos)
      return 0;
    int n = 0;
    for (std::size_t i = dot + 1; i < v.size(); i++) {
      const unsigned char c = static_cast<unsigned char>(v[i]);
      if ((c & 0xC0) != 0x80)
        n += c >= 0xF0 ? 2 : 1;
    }
    return n;
  };

  for (const FormInstance& form : forms) {
    const std::string owner = ownerOf(form.path);
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (ff.productOf.empty())
        continue;
      std::optional<double> product = 1.0;
      int digits = 0;
      for (const std::string& operand : ff.productOf) {
        const std::size_t dot = operand.find('.');
        const std::string path = dot == std::string::npos
                                     ? form.path
                                     : owner + "/" + operand.substr(0, dot);
        const std::string name =
            dot == std::string::npos ? operand : operand.substr(dot + 1);
        const FormFieldSpec* spec = specAt(path, name);
        const std::optional<double> n =
            spec == nullptr ? std::nullopt : numberOf(path, *spec);
        if (!n) {
          product.reset();
          break;
        }
        *product *= *n;
        digits += fractionDigitsOf(path, *spec);
      }
      if (!product)
        continue;
      if (digits > 15)
        digits = 15;
      {
        char fixed[512];
        std::snprintf(fixed, sizeof(fixed), "%.*f", digits, *product);
        product = std::strtod(fixed, nullptr);
      }
      products[form.path + "#" + ff.name] = *product;
      productDigits[form.path + "#" + ff.name] = digits;
      // Written as the field's type writes it (`3.0` in a double).
      const std::string base = somScalarBase(ff.type);
      std::string text;
      if (base == "double") {
        text = somFormatDouble(*product);
      } else if (base == "int" && *product == std::round(*product)) {
        text = std::to_string(static_cast<long long>(std::round(*product)));
      } else {
        text = formatNumber(*product);
      }
      out.push_back({form.path, ff.name, text});
    }
  }

  struct RankEntry {
    std::string path;
    std::string name;
    double score;
    std::optional<long long> had;
  };
  std::vector<std::string> groupKeys;
  std::map<std::string, std::vector<RankEntry>> groups;
  for (const FormInstance& form : forms) {
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (!ff.rankOf)
        continue;
      const FormFieldSpec* scoreSpec = specAt(form.path, *ff.rankOf);
      const std::optional<double> score =
          scoreSpec == nullptr ? std::nullopt : numberOf(form.path, *scoreSpec);
      if (!score)
        continue;
      // The rank it holds, when it is a whole number (`^[+-]?[0-9]+$`).
      const std::string hadText = read(form.path, ff.name).value_or("");
      const std::optional<long long> had =
          hadText.empty() ? std::nullopt : parseI64(hadText);
      const std::string key = (form.cls != nullptr ? form.cls->name : "") +
                              "#" + form.field->name + "#" + ff.name;
      if (groups.find(key) == groups.end())
        groupKeys.push_back(key);
      groups[key].push_back({form.path, ff.name, *score, had});
    }
  }
  for (const std::string& key : groupKeys) {
    std::vector<RankEntry>& group = groups[key];
    // Highest score first; equal scores keep the order their ranks give (the
    // rule leaves it open), then path order.
    auto hadKey = [](const RankEntry& e) { return e.had.value_or(1LL << 30); };
    std::stable_sort(group.begin(), group.end(),
                     [&](const RankEntry& a, const RankEntry& b) {
                       if (a.score != b.score)
                         return a.score > b.score;
                       if (hadKey(a) != hadKey(b))
                         return hadKey(a) < hadKey(b);
                       return a.path < b.path;
                     });
    for (std::size_t i = 0; i < group.size(); i++) {
      out.push_back({group[i].path, group[i].name, std::to_string(i + 1)});
    }
  }
  return out;
}

std::vector<SpecDeprecatedField>
deprecatedFieldFindings(const SpecModel& model, const SpecDocument& doc) {
  const SpecReflection refl(model);
  std::vector<SpecDeprecatedField> out;
  for (const FormInstance& form : resolvedForms(refl, doc)) {
    for (const FormFieldSpec& ff : form.field->formFields) {
      if (!ff.deprecated.has_value())
        continue;
      const std::string* value = doc.formFieldOpt(form.path, ff.name);
      if (value == nullptr || value->empty())
        continue;
      out.push_back({form.path, ff.name, *value, *ff.deprecated});
    }
  }
  return out;
}

std::vector<SpecPreambleProse> preambleProseFindings(const SpecModel& model,
                                                     const SpecDocument& doc) {
  const SpecReflection refl(model);
  std::vector<SpecPreambleProse> out;
  std::vector<std::string> paths = doc.contentPaths();
  std::sort(paths.begin(), paths.end());
  for (const std::string& path : paths) {
    std::optional<SpecResolution> res = refl.resolve(path);
    if (!res.has_value() || res->kind != kSpecNodeKindForm)
      continue;
    std::string text = trimmed(stripAnnotationsText(doc.content(path)));
    if (text.empty())
      continue;
    out.push_back({path, text});
  }
  return out;
}

std::set<std::string> specDocumentRootTypes(const SpecReflection& refl,
                                            const SpecDocument& doc) {
  std::set<std::string> rootTypes;
  auto addRootOf = [&](const std::string& path) {
    std::size_t slash = path.find('/');
    std::string segment =
        slash == std::string::npos ? path : path.substr(0, slash);
    const SpecRoot* root = refl.rootForSegment(segment);
    if (root != nullptr) {
      rootTypes.insert(root->type);
    }
  };
  for (const std::string& p : doc.contentPaths())
    addRootOf(p);
  for (const std::string& p : doc.formPaths())
    addRootOf(p);
  for (const std::string& p : doc.listPaths())
    addRootOf(p);
  for (const std::string& p : doc.headlinePaths())
    addRootOf(p);
  return rootTypes;
}

bool specProseFormField(const FormFieldSpec& ff) {
  const std::string base = somScalarBase(ff.type);
  return ff.enumValues.empty() && ff.refersTo.empty() && !ff.code && !ff.url &&
         ff.countOf.empty() && ff.productOf.empty() && !ff.rankOf &&
         (base.empty() || base == "String");
}

std::vector<SpecProseValue> specProseValues(const SpecReflection& refl,
                                            const SpecDocument& doc) {
  std::vector<SpecProseValue> out;
  std::vector<std::string> contentPaths = doc.contentPaths();
  std::sort(contentPaths.begin(), contentPaths.end());
  for (const std::string& path : contentPaths) {
    const std::optional<SpecResolution> res = refl.resolve(path);
    if (!res)
      continue;
    const bool prose =
        res->kind == kSpecNodeKindContent || res->kind == kSpecNodeKindForm ||
        (res->kind == kSpecNodeKindSection && res->targetClass == nullptr);
    if (!prose || specProseFieldIsEmbedded(res->field))
      continue;
    const std::string text = doc.content(path);
    if (!text.empty())
      out.push_back({path, std::nullopt, text});
  }
  std::vector<std::string> formPaths = doc.formPaths();
  std::sort(formPaths.begin(), formPaths.end());
  for (const std::string& path : formPaths) {
    const std::optional<SpecResolution> res = refl.resolve(path);
    if (!res || res->kind != kSpecNodeKindForm || res->field == nullptr)
      continue;
    for (const FormFieldSpec& ff : res->field->formFields) {
      if (!specProseFormField(ff))
        continue;
      const std::string* value = doc.formFieldOpt(path, ff.name);
      if (value == nullptr || value->empty())
        continue;
      out.push_back({path, ff.name, *value});
    }
  }
  return out;
}

std::set<std::string> specItemSectionIds(const SpecReflection& refl,
                                         const SpecDocument& doc) {
  std::set<std::string> ids;
  for (const std::string& listPath : doc.listPaths()) {
    const std::optional<SpecResolution> listRes = refl.resolve(listPath);
    std::string pattern;
    std::string stem;
    if (listRes && listRes->field != nullptr) {
      pattern = listRes->field->sectionIdPattern;
      stem = listRes->field->name;
    } else {
      const std::size_t slash = listPath.rfind('/');
      stem = slash == std::string::npos ? listPath : listPath.substr(slash + 1);
    }
    const std::vector<std::string> items = doc.listItems(listPath);
    for (std::size_t i = 0; i < items.size(); i++) {
      ids.insert(
          effectiveListItemSectionId(doc.itemSectionIdOpt(items[i]), pattern,
                                     static_cast<long long>(i) + 1, stem));
    }
  }
  return ids;
}

bool SpecSectionIdNames::isModelId(const std::string& id) const {
  if (!sectionIdShaped(id))
    return false;
  const std::size_t dash = id.find('-');
  return modelIds.count(dash == std::string::npos ? id : id.substr(0, dash)) !=
             0 ||
         modelIds.count(id) != 0;
}

bool SpecSectionIdNames::inScopeStem(const std::string& id) const {
  for (const std::string& s : stems) {
    if (id.size() > s.size() && id.compare(0, s.size(), s) == 0)
      return true;
  }
  return false;
}

SpecSectionIdNames specSectionIdNames(const SpecReflection& refl,
                                      const std::set<std::string>& roots) {
  SpecSectionIdNames names;
  std::set<std::string> stems;
  for (const std::string& type : roots) {
    for (const std::string& name : refl.reachableClassNames(type)) {
      const SpecClass* c = refl.model().classNamed(name);
      if (c == nullptr)
        continue;
      if (!c->sectionId.empty())
        names.fixed.insert(c->sectionId);
      for (const SpecField& f : c->fields) {
        if (!f.sectionId.empty())
          names.fixed.insert(f.sectionId);
        const std::string& pattern = f.sectionIdPattern;
        if (pattern.size() > 3 &&
            pattern.compare(pattern.size() - 3, 3, "xxx") == 0)
          stems.insert(pattern.substr(0, pattern.size() - 3));
      }
    }
  }
  for (const SpecClass* c : refl.model().classesInOrder()) {
    if (!c->sectionId.empty())
      names.modelIds.insert(c->sectionId);
    for (const SpecField& f : c->fields) {
      if (!f.sectionId.empty())
        names.modelIds.insert(f.sectionId);
    }
  }
  names.stems.assign(stems.begin(), stems.end());
  return names;
}

} // namespace som
