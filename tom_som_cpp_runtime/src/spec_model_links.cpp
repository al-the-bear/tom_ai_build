#include "spec_model_links.hpp"

#include <cmath>

#include "som_util.hpp"
#include "spec_model.hpp"
#include "spec_typed_values.hpp"

namespace som {

/* ---- ordered string -> string pairs -------------------------------------- */

const std::string* specStringPairValue(const SpecStringPairs& pairs,
                                       const std::string& key) {
  for (auto it = pairs.rbegin(); it != pairs.rend(); ++it) {
    if (it->first == key)
      return &it->second;
  }
  return nullptr;
}

void specStringPairsPut(SpecStringPairs& pairs, const std::string& key,
                        const std::string& value) {
  for (SpecStringPair& p : pairs) {
    if (p.first == key) {
      p.second = value;
      return;
    }
  }
  pairs.emplace_back(key, value);
}

std::string specStringPairsToJson(const SpecStringPairs& pairs) {
  std::string out = "{";
  for (std::size_t i = 0; i < pairs.size(); i++) {
    if (i > 0)
      out += ",";
    out += jsonEncodeStr(pairs[i].first) + ":" + jsonEncodeStr(pairs[i].second);
  }
  return out + "}";
}

namespace {

/* A JSON value encoded as JSON text (a string quoted). */
std::string linkJsonEncoded(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  switch (v->type) {
  case JsonType::Str:
    return jsonEncodeStr(v->str);
  case JsonType::Array: {
    std::string out = "[";
    for (std::size_t i = 0; i < v->array.size(); i++) {
      if (i > 0)
        out += ",";
      out += linkJsonEncoded(v->array[i]);
    }
    return out + "]";
  }
  case JsonType::Object: {
    std::string out = "{";
    for (std::size_t i = 0; i < v->object.size(); i++) {
      if (i > 0)
        out += ",";
      out += jsonEncodeStr(v->object[i].first) + ":" +
             linkJsonEncoded(v->object[i].second);
    }
    return out + "}";
  }
  default:
    return specLinkJsonText(v);
  }
}

std::string jsonStrList(const std::vector<std::string>& items) {
  std::string out = "[";
  for (std::size_t i = 0; i < items.size(); i++) {
    if (i > 0)
      out += ",";
    out += jsonEncodeStr(items[i]);
  }
  return out + "]";
}

/* One argument object as the readers see it, in source order. */
class LinkArguments {
public:
  explicit LinkArguments(const JsonRef& args) : args_(args) {}

  JsonRef get(const std::string& key) const { return jsonGet(args_, key); }

  /* A string argument with a default when absent (or null). */
  std::string str(const std::string& key, const std::string& fallback) const {
    JsonRef v = get(key);
    if (v == nullptr || v->type == JsonType::Null)
      return fallback;
    return specLinkJsonText(v);
  }

  /* An optional string argument: the string, unset for anything else. */
  std::optional<std::string> optString(const std::string& key) const {
    const std::string* s = jsonAsStr(get(key));
    return s != nullptr ? std::optional<std::string>(*s) : std::nullopt;
  }

  /* A JSON list read as strings, nulls dropped; anything else as empty. */
  std::vector<std::string> stringList(const std::string& key) const {
    std::vector<std::string> out;
    JsonRef v = get(key);
    if (v == nullptr || v->type != JsonType::Array)
      return out;
    for (const JsonPtr& e : v->array) {
      if (e == nullptr || e->type == JsonType::Null)
        continue;
      out.push_back(specLinkJsonText(e));
    }
    return out;
  }

  /* A JSON object read as string -> string, in the order the meta writes it
   * (a repeated key keeps its first position and its last value); anything
   * else as empty. */
  SpecStringPairs stringPairs(const std::string& key) const {
    SpecStringPairs out;
    JsonRef v = get(key);
    if (v == nullptr || v->type != JsonType::Object)
      return out;
    for (const auto& m : v->object) {
      specStringPairsPut(out, m.first, specLinkJsonText(m.second));
    }
    return out;
  }

  /* A list argument's object entries (anything else skipped). */
  std::vector<JsonRef> objects(const std::string& key) const {
    std::vector<JsonRef> out;
    JsonRef v = get(key);
    if (v == nullptr || v->type != JsonType::Array)
      return out;
    for (const JsonPtr& e : v->array) {
      if (e != nullptr && e->type == JsonType::Object)
        out.push_back(e);
    }
    return out;
  }

private:
  JsonRef args_;
};

void addOpt(std::string& out, const char* key,
            const std::optional<std::string>& v) {
  if (v)
    out += std::string(",") + jsonEncodeStr(key) + ":" + jsonEncodeStr(*v);
}

} // namespace

std::string specLinkJsonText(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  switch (v->type) {
  case JsonType::Null:
    return "null";
  case JsonType::Str:
    return v->str;
  case JsonType::Bool:
    return v->boolean ? "true" : "false";
  case JsonType::Int:
    return formatI64(v->integer);
  case JsonType::Float:
    if (std::isfinite(v->real) && v->real == std::floor(v->real) &&
        v->real > -1e15 && v->real < 1e15) {
      return formatI64(static_cast<long long>(v->real));
    }
    return somFormatDouble(v->real);
  case JsonType::Array:
  case JsonType::Object:
    return linkJsonEncoded(v);
  }
  return "null";
}

/* ---- the link values ----------------------------------------------------- */

SpecListRelation SpecListRelation::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecListRelation r;
  r.place = a.str("place", "");
  r.relation = specStripEnumPrefix(a.str("relation", "equal"));
  r.where = a.optString("where");
  return r;
}

std::string SpecListRelation::toJson() const {
  std::string out = "{\"place\":" + jsonEncodeStr(place) +
                    ",\"relation\":" + jsonEncodeStr(relation);
  addOpt(out, "where", where);
  return out + "}";
}

SpecSync SpecSync::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecSync s;
  s.document = a.str("document", "");
  s.detailOnly = a.stringList("detailOnly");
  s.heldHere = a.stringList("heldHere");
  for (const JsonRef& r : a.objects("relations")) {
    s.relations.push_back(SpecListRelation::fromArguments(r));
  }
  s.note = a.optString("note");
  return s;
}

std::string SpecSync::toJson() const {
  std::string out = "{\"document\":" + jsonEncodeStr(document) +
                    ",\"detailOnly\":" + jsonStrList(detailOnly) +
                    ",\"heldHere\":" + jsonStrList(heldHere) +
                    ",\"relations\":[";
  for (std::size_t i = 0; i < relations.size(); i++) {
    if (i > 0)
      out += ",";
    out += relations[i].toJson();
  }
  out += "]";
  addOpt(out, "note", note);
  return out + "}";
}

SpecSummaryOf SpecSummaryOf::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecSummaryOf s;
  s.detail = a.str("detail", "");
  s.document = a.optString("document");
  s.match = a.optString("match");
  s.relation = specStripEnumPrefix(a.str("relation", "subset"));
  s.repeats = a.stringPairs("repeats");
  s.note = a.optString("note");
  return s;
}

std::string SpecSummaryOf::toJson() const {
  std::string out = "{\"detail\":" + jsonEncodeStr(detail);
  addOpt(out, "document", document);
  addOpt(out, "match", match);
  out += ",\"relation\":" + jsonEncodeStr(relation) +
         ",\"repeats\":" + specStringPairsToJson(repeats);
  addOpt(out, "note", note);
  return out + "}";
}

SpecDerivation SpecDerivation::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecDerivation d;
  d.kind = specStripEnumPrefix(a.str("kind", "copy"));
  d.source = a.str("source", "");
  d.where = a.optString("where");
  d.take = a.stringList("take");
  d.key = a.optString("key");
  d.by = a.optString("by");
  d.map = a.stringPairs("map");
  d.newest = a.optString("newest");
  d.note = a.optString("note");
  return d;
}

std::string SpecDerivation::toJson() const {
  std::string out = "{\"kind\":" + jsonEncodeStr(kind) +
                    ",\"source\":" + jsonEncodeStr(source);
  addOpt(out, "where", where);
  out += ",\"take\":" + jsonStrList(take);
  addOpt(out, "key", key);
  addOpt(out, "by", by);
  out += ",\"map\":" + specStringPairsToJson(map);
  addOpt(out, "newest", newest);
  addOpt(out, "note", note);
  return out + "}";
}

namespace {

/* `s` without leading and trailing ASCII whitespace (Dart's `trim`). */
std::string versionTrim(const std::string& s) {
  const char* ws = " \t\n\r\f\v";
  const std::size_t b = s.find_first_not_of(ws);
  if (b == std::string::npos)
    return std::string();
  return s.substr(b, s.find_last_not_of(ws) - b + 1);
}

/* The parts of a version, split at `.`, `-` and `+`. */
std::vector<std::string> versionParts(const std::string& s) {
  std::vector<std::string> out(1);
  for (char c : s) {
    if (c == '.' || c == '-' || c == '+')
      out.emplace_back();
    else
      out.back() += c;
  }
  return out;
}

/* A part as an integer (digits only, at least one; saturating). */
bool versionInt(const std::string& p, unsigned long long& out) {
  if (p.empty())
    return false;
  unsigned long long n = 0;
  for (char c : p) {
    if (c < '0' || c > '9')
      return false;
    const auto d = static_cast<unsigned long long>(c - '0');
    n = n > (~0ULL - d) / 10 ? ~0ULL : n * 10 + d;
  }
  out = n;
  return true;
}

} // namespace

int specCompareVersions(const std::string& a, const std::string& b) {
  const std::string x = versionTrim(a), y = versionTrim(b);
  if (x.empty() || y.empty())
    return (x.empty() ? 0 : 1) - (y.empty() ? 0 : 1);
  const std::vector<std::string> pa = versionParts(x), pb = versionParts(y);
  for (std::size_t i = 0; i < pa.size() && i < pb.size(); i++) {
    unsigned long long na = 0, nb = 0;
    int c;
    if (versionInt(pa[i], na) && versionInt(pb[i], nb)) {
      c = na < nb ? -1 : na > nb ? 1 : 0;
    } else {
      const int r = pa[i].compare(pb[i]);
      c = r < 0 ? -1 : r > 0 ? 1 : 0;
    }
    if (c != 0)
      return c;
  }
  return pa.size() < pb.size() ? -1 : pa.size() > pb.size() ? 1 : 0;
}

SpecInverseOf SpecInverseOf::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecInverseOf i;
  i.fields = a.stringList("fields");
  i.where = a.optString("where");
  return i;
}

bool SpecInverseOf::symmetric() const {
  return fields.size() == 1 && fields[0] == "@self";
}

std::string SpecInverseOf::toJson() const {
  std::string out = "{\"fields\":" + jsonStrList(fields);
  addOpt(out, "where", where);
  return out + "}";
}

SpecExtractsLinks SpecExtractsLinks::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecExtractsLinks e;
  e.from = a.stringList("from");
  e.ref = a.str("ref", "");
  e.set = a.stringPairs("set");
  e.mode = specStripEnumPrefix(a.str("mode", "generate"));
  e.note = a.optString("note");
  return e;
}

std::string SpecExtractsLinks::toJson() const {
  std::string out = "{\"from\":" + jsonStrList(from) +
                    ",\"ref\":" + jsonEncodeStr(ref) +
                    ",\"set\":" + specStringPairsToJson(set) +
                    ",\"mode\":" + jsonEncodeStr(mode);
  addOpt(out, "note", note);
  return out + "}";
}

SpecSameAs SpecSameAs::fromArguments(const JsonRef& args) {
  LinkArguments a(args);
  SpecSameAs s;
  s.holder = a.optString("holder");
  s.note = a.optString("note");
  return s;
}

std::string SpecSameAs::toJson() const {
  std::string out;
  if (holder)
    out += "," + jsonEncodeStr("holder") + ":" + jsonEncodeStr(*holder);
  addOpt(out, "note", note);
  if (!out.empty())
    out[0] = '{';
  else
    out = "{";
  return out + "}";
}

/* ---- the accessors on classes and fields (spec_model.hpp) --------------- */

std::vector<const SpecAnnotation*>
specAnnotationsNamed(const std::vector<SpecAnnotation>& annotations,
                     const std::string& name) {
  std::vector<const SpecAnnotation*> out;
  for (const SpecAnnotation& a : annotations) {
    if (a.name == name)
      out.push_back(&a);
  }
  return out;
}

std::optional<SpecSync>
specSyncedWith(const std::vector<SpecAnnotation>& annotations) {
  const SpecAnnotation* a = specAnnotationNamed(annotations, "SyncedWith");
  if (a == nullptr)
    return std::nullopt;
  return SpecSync::fromArguments(a->arguments);
}

std::optional<SpecSummaryOf>
specSummaryOf(const std::vector<SpecAnnotation>& annotations) {
  const SpecAnnotation* a = specAnnotationNamed(annotations, "SummaryOf");
  if (a == nullptr)
    return std::nullopt;
  return SpecSummaryOf::fromArguments(a->arguments);
}

std::optional<SpecDerivation>
specDerivedFrom(const std::vector<SpecAnnotation>& annotations) {
  const SpecAnnotation* a = specAnnotationNamed(annotations, "DerivedFrom");
  if (a == nullptr)
    return std::nullopt;
  return SpecDerivation::fromArguments(a->arguments);
}

std::vector<SpecExtractsLinks>
specExtractsLinks(const std::vector<SpecAnnotation>& annotations) {
  std::vector<SpecExtractsLinks> out;
  for (const SpecAnnotation* a :
       specAnnotationsNamed(annotations, "ExtractsLinks")) {
    out.push_back(SpecExtractsLinks::fromArguments(a->arguments));
  }
  return out;
}

std::optional<SpecSameAs>
specSameAs(const std::vector<SpecAnnotation>& annotations) {
  const SpecAnnotation* a = specAnnotationNamed(annotations, "SameAs");
  if (a == nullptr)
    return std::nullopt;
  return SpecSameAs::fromArguments(a->arguments);
}

void specFormFieldLinksFromJson(const JsonRef& ff, FormFieldSpec& out) {
  JsonRef d = jsonGet(ff, "derivedFrom");
  if (d != nullptr && d->type == JsonType::Object) {
    out.derivedFrom = SpecDerivation::fromArguments(d);
  }
  JsonRef i = jsonGet(ff, "inverseOf");
  if (i != nullptr && i->type == JsonType::Object) {
    out.inverseOf = SpecInverseOf::fromArguments(i);
  }
  JsonRef s = jsonGet(ff, "summaryOf");
  if (s != nullptr && s->type == JsonType::Object) {
    out.summaryOf = SpecSummaryOf::fromArguments(s);
  }
}

std::vector<const SpecAnnotation*>
SpecField::annotationsNamed(const std::string& name) const {
  return specAnnotationsNamed(annotations, name);
}
std::optional<SpecSync> SpecField::syncedWith() const {
  return specSyncedWith(annotations);
}
std::optional<SpecSummaryOf> SpecField::summaryOf() const {
  return specSummaryOf(annotations);
}
std::optional<SpecDerivation> SpecField::derivedFrom() const {
  return specDerivedFrom(annotations);
}
std::vector<SpecExtractsLinks> SpecField::extractsLinks() const {
  return specExtractsLinks(annotations);
}
std::optional<SpecSameAs> SpecField::sameAs() const {
  return specSameAs(annotations);
}

std::vector<const SpecAnnotation*>
SpecClass::annotationsNamed(const std::string& name) const {
  return specAnnotationsNamed(annotations, name);
}
std::optional<SpecSync> SpecClass::syncedWith() const {
  return specSyncedWith(annotations);
}
std::optional<SpecSummaryOf> SpecClass::summaryOf() const {
  return specSummaryOf(annotations);
}
std::optional<SpecDerivation> SpecClass::derivedFrom() const {
  return specDerivedFrom(annotations);
}
std::vector<SpecExtractsLinks> SpecClass::extractsLinks() const {
  return specExtractsLinks(annotations);
}
std::optional<SpecSameAs> SpecClass::sameAs() const {
  return specSameAs(annotations);
}
bool SpecClass::isCodeSpecsProjection() const {
  return specHasAnnotation(annotations, "CodeSpecsProjection");
}

} // namespace som
