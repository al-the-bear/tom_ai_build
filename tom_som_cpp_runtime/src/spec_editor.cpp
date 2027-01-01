#include "spec_editor.hpp"

#include "spec_change_marks.hpp"
#include "spec_embedded.hpp"

#include <stdexcept>

#include "spec_section_id.hpp"
#include "spec_value_markdown.hpp"

namespace som {

namespace {

/* Strips a trailing `?` from a declared type name (`int?` -> `int`). */
std::string scalarBase(const std::string& typeName) {
  return somScalarBase(typeName);
}

/* Throws std::invalid_argument when `raw` is text a `typeName` field cannot
 * read — the typed read would otherwise answer null, indistinguishable from an
 * unset field. `what` names the value (the leaf path, or `form field "x"`). */
void requireReadable(const std::string& typeName, const std::string& raw,
                     const std::string& path, const std::string& what) {
  if (somTypedTextReadable(typeName, raw)) {
    return;
  }
  throw std::invalid_argument(path + ": " + what + " holds \"" + raw +
                              "\", which is not readable as " +
                              somScalarBase(typeName));
}

/* Parses stored text per the declared scalar base type; an unrecognised base is
 * the string passthrough. */
SomValue parseScalar(const std::string& raw, const std::string& base) {
  if (base == "int") {
    std::optional<long long> v = somParseInt(raw);
    return v.has_value() ? SomValue::ofInt(*v) : SomValue::null();
  }
  if (base == "double") {
    std::optional<double> v = somParseDouble(raw);
    return v.has_value() ? SomValue::ofDouble(*v) : SomValue::null();
  }
  if (base == "num") {
    return somParseNum(raw);
  }
  if (base == "bool") {
    std::optional<bool> v = somParseBool(raw);
    return v.has_value() ? SomValue::ofBool(*v) : SomValue::null();
  }
  return SomValue::ofString(raw);
}

/* The value as an enum constant name: null passes through as "no name", a
 * string is the name, anything else is a type error at `where` of `path`. */
std::optional<std::string> stringOrNull(const SomValue& v,
                                        const std::string& path,
                                        const std::string& where) {
  if (v.isNull()) {
    return std::nullopt;
  }
  if (v.isString()) {
    return v.stringValue();
  }
  throw std::invalid_argument(where + ": expected a string for this field of " +
                              path + ", got " + v.debug());
}

} // namespace

/* ---- resolution --------------------------------------------------------- */

SpecResolution SpecEditor::resolve(const std::string& path) const {
  std::optional<SpecResolution> r = reflection_.resolve(path);
  if (!r.has_value()) {
    throw std::invalid_argument("path \"" + path +
                                "\" does not resolve against the model");
  }
  return *r;
}

SpecResolution SpecEditor::valueLeaf(const std::string& path) const {
  SpecResolution r = resolve(path);
  if (!r.isValueLeaf()) {
    throw std::invalid_argument("path \"" + path + "\" is a " + r.kind +
                                " node, not a value leaf");
  }
  return r;
}

/* ---- value leaves ------------------------------------------------------- */

SomValue SpecEditor::value(const std::string& path) const {
  SpecResolution r = valueLeaf(path);
  const std::string* raw = document_.contentOpt(path);
  if (raw == nullptr || raw->empty()) {
    return SomValue::null();
  }
  if (r.kind == kSpecNodeKindEnumValue) {
    static const std::vector<std::string> kNoValues;
    std::optional<std::string> name = somParseEnumName(
        *raw, r.field != nullptr ? r.field->enumValues : kNoValues);
    return name.has_value() ? SomValue::ofString(*name) : SomValue::null();
  }
  const std::string type = r.field != nullptr ? r.field->type : std::string();
  requireReadable(type, *raw, path, path);
  return parseScalar(*raw, scalarBase(type));
}

void SpecEditor::setValue(const std::string& path, const SomValue& v) {
  SpecResolution r = valueLeaf(path);
  // An embedded member (SOM §11.3 rule 7) given its YAML text: read first,
  // then written as setEmbeddedValue writes a value.
  if (r.kind == kSpecNodeKindContent && v.isString() &&
      !v.stringValue().empty() &&
      SpecEmbeddedContent::ofField(r.field).has_value()) {
    SpecEmbeddedParse parsed = parseEmbeddedYaml(v.stringValue());
    if (!parsed.ok()) {
      std::vector<SpecEmbeddedFinding> findings;
      for (const auto& e : parsed.errors)
        findings.push_back({kSpecEmbeddedParse, e.first, e.second});
      throw SpecEmbeddedException(kSpecEmbeddedParse, path,
                                  parsed.errors.front().first, findings);
    }
    setEmbeddedValue(path, parsed.value);
    return;
  }
  const std::string formatted = format(v, r.kind, r.field, path);
  // A Markdown value is stored in its canonical form (SOM §11.3, *Markdown
  // inside a value*).
  const std::string text = specValueIsMarkdown(reflection_, path)
                               ? specNormalizeValueMarkdown(formatted)
                               : formatted;
  if (changes_ != nullptr) {
    changes_->setContent(path, text);
  } else {
    document_.setContent(path, text);
  }
}

void SpecEditor::setEmbeddedValue(const std::string& path,
                                  const JsonRef& value) {
  SpecResolution r = valueLeaf(path);
  if (r.kind != kSpecNodeKindContent ||
      !SpecEmbeddedContent::ofField(r.field).has_value())
    throw std::invalid_argument(path + ": is no embedded member");
  if (changes_ != nullptr) {
    changes_->setEmbedded(path, value);
    return;
  }
  specSetEmbedded(document_, path, value, reflection_.model(), schemas_);
}

SpecListItemMove
SpecEditor::moveListItem(const std::string& itemPath, long long toIndex,
                         const std::optional<std::string>& toList) {
  if (changes_ != nullptr)
    return changes_->moveListItem(reflection_.model(), itemPath, toIndex,
                                  toList);
  return document_.moveListItem(reflection_.model(), itemPath, toIndex,
                                toList);
}

/* ---- headlines (YRD3) --------------------------------------------------- */

std::optional<std::string> SpecEditor::headline(const std::string& path) const {
  resolve(path);
  const std::string* stored = document_.headlineOpt(path);
  if (stored == nullptr) {
    return std::nullopt;
  }
  return *stored;
}

void SpecEditor::setHeadline(const std::string& path,
                             const std::string& value) {
  resolve(path);
  if (changes_ != nullptr) {
    changes_->setHeadline(path, value);
  } else {
    document_.setHeadline(path, value);
  }
}

/* ---- typed form fields -------------------------------------------------- */

FormFieldSpec SpecEditor::formFieldSpec(const std::string& path,
                                        const std::string& field) const {
  SpecResolution r = resolve(path);
  if (r.kind != kSpecNodeKindForm) {
    throw std::invalid_argument("path \"" + path + "\" is a " + r.kind +
                                " node, not a @Form section");
  }
  if (r.field != nullptr) {
    for (const FormFieldSpec& ff : r.field->formFields) {
      if (ff.name == field) {
        return ff;
      }
    }
  }
  throw std::invalid_argument("\"" + field + "\" is not a form field of " +
                              path);
}

std::vector<FormFieldSpec>
SpecEditor::formFields(const std::string& path) const {
  SpecResolution r = resolve(path);
  if (r.kind != kSpecNodeKindForm) {
    throw std::invalid_argument("path \"" + path + "\" is a " + r.kind +
                                " node, not a @Form section");
  }
  if (r.field == nullptr) {
    return {};
  }
  return r.field->formFields;
}

SomValue SpecEditor::formValue(const std::string& path,
                               const std::string& field) const {
  FormFieldSpec ff = formFieldSpec(path, field);
  const std::string* raw = document_.formFieldOpt(path, field);
  if (raw == nullptr || raw->empty()) {
    return SomValue::null();
  }
  if (!ff.enumValues.empty()) {
    std::optional<std::string> name = somParseEnumName(*raw, ff.enumValues);
    return name.has_value() ? SomValue::ofString(*name) : SomValue::null();
  }
  requireReadable(ff.type, *raw, path, "form field \"" + field + "\"");
  return parseScalar(*raw, scalarBase(ff.type));
}

void SpecEditor::setFormValue(const std::string& path, const std::string& field,
                              const SomValue& v) {
  FormFieldSpec ff = formFieldSpec(path, field);
  if (ff.deprecated.has_value() && !v.isNull() &&
      !(v.isString() && v.stringValue().empty())) {
    throw std::invalid_argument("form field \"" + field + "\" of " + path +
                                " is deprecated: " + *ff.deprecated);
  }
  std::string stored;
  if (!ff.enumValues.empty()) {
    stored = somFormatEnumName(stringOrNull(v, path, field), ff.enumValues);
  } else {
    stored = format(v, kSpecNodeKindScalar, nullptr, path, ff.type, field);
  }
  stored = specCanonicalValue(reflection_, path, field, stored);
  if (changes_ != nullptr) {
    changes_->setFormField(path, field, stored);
  } else {
    document_.setFormField(path, field, stored);
  }
}

/* ---- structural operations ---------------------------------------------- */

std::string SpecEditor::addListItem(const std::string& listPath,
                                    const std::string& sectionId,
                                    std::optional<long long> month,
                                    std::optional<long long> day) {
  SpecResolution r = resolve(listPath);
  if (r.kind != kSpecNodeKindList) {
    throw std::invalid_argument("path \"" + listPath + "\" is a " + r.kind +
                                " node, not a list");
  }
  std::string id = sectionId;
  const std::string pattern =
      r.field != nullptr ? r.field->sectionIdPattern : std::string();
  if (id.empty() && !pattern.empty()) {
    std::pair<long long, long long> today = specTodayMonthDay();
    id = specGenerateListItemSectionId(pattern, month.value_or(today.first),
                                       day.value_or(today.second),
                                       document_.listItemSectionIds(listPath));
  }
  if (changes_ != nullptr) {
    return changes_->addListItem(listPath, id.empty()
                                               ? std::nullopt
                                               : std::optional<std::string>(id));
  }
  if (id.empty()) {
    return document_.addListItem(listPath);
  }
  return document_.addListItemWithSectionId(listPath, id);
}

bool SpecEditor::removeListItem(const std::string& itemPath) {
  if (changes_ != nullptr)
    return changes_->removeListItem(itemPath);
  return document_.removeListItem(itemPath);
}

void SpecEditor::clearSection(const std::string& path) {
  resolve(path);
  if (changes_ != nullptr) {
    changes_->clearSection(path);
    return;
  }
  document_.removeValuesUnder(path);
}

/* ---- conversion --------------------------------------------------------- */

std::string SpecEditor::format(const SomValue& v, const std::string& kind,
                               const SpecField* field, const std::string& path,
                               const std::string& typeName,
                               const std::string& where) const {
  if (v.isNull()) {
    return std::string();
  }
  if (kind == kSpecNodeKindEnumValue) {
    static const std::vector<std::string> kNoValues;
    return somFormatEnumName(
        stringOrNull(v, path, where.empty() ? path : where),
        field != nullptr ? field->enumValues : kNoValues);
  }
  const std::string base = scalarBase(
      !typeName.empty() ? typeName
                        : (field != nullptr ? field->type : std::string()));
  if (base == "int") {
    if (v.isInt()) {
      return somFormatInt(v.intValue());
    }
  } else if (base == "double") {
    if (v.isDouble()) {
      return somFormatDouble(v.doubleValue());
    }
    if (v.isInt()) {
      return somFormatDouble(static_cast<double>(v.intValue()));
    }
  } else if (base == "num") {
    if (v.isNum()) {
      return somFormatNum(v);
    }
  } else if (base == "bool") {
    if (v.isBool()) {
      return somFormatBool(v.boolValue());
    }
  }
  /* A string is authoritative for every declared type that can read it: the
   * store holds plain text, so writing "12" into an int leaf stores exactly
   * that, while "lots" is refused. */
  if (v.isString()) {
    if (!somTypedTextReadable(base, v.stringValue())) {
      throw std::invalid_argument((where.empty() ? path : where) + ": \"" +
                                  v.stringValue() + "\" cannot be read as " +
                                  base);
    }
    return v.stringValue();
  }
  throw std::invalid_argument((where.empty() ? path : where) + ": " +
                              v.debug() + " is the wrong value type for a " +
                              (base.empty() ? "String" : base) + " field");
}

} // namespace som
