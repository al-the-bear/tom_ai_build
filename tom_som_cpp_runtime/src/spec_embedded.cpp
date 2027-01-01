/* spec_embedded — see include/spec_embedded.hpp. A port of the DocSpecs side
 * of the Dart reference `spec_embedded.dart` (SpecEmbeddedContent.fromDocSpecs,
 * findEmbeddedYamlBlock, parseEmbeddedYaml, checkEmbeddedYaml,
 * checkEmbeddedValue), with this runtime's own YAML 1.2 reader. */
#include "spec_embedded.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cmath>
#include <cstdlib>
#include <limits>
#include <map>
#include <memory>

#include "som_util.hpp"
#include "spec_document_yaml.hpp"
#include "spec_embedded_internal.hpp"
#include "spec_meta.hpp"
#include "spec_model.hpp"

namespace som {

namespace {

std::string trimWs(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && std::isspace(static_cast<unsigned char>(s[a])) != 0)
    a++;
  while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1])) != 0)
    b--;
  return s.substr(a, b - a);
}

bool isWs(char c) { return c == ' ' || c == '\t'; }

/* `'$v'` of a typed YAML value, as Dart's string interpolation prints it. */
std::string interpolate(const JsonRef& v) { return embeddedKeyString(v); }

/* ===========================================================================
 * The YAML reader
 * ========================================================================= */

/* A reader error: its message and its 1-based line. */
struct YamlReadError {
  std::string message;
  int line;
};

using detail::YNode;
using detail::YNodeP;

/* The context a block node stands in. */
enum class Ctx { Top, MapValue, SeqItem };

/* The node properties (anchor, tag) written before a node. */
struct Props {
  std::string anchor;
  std::string tag;
  bool any() const { return !anchor.empty() || !tag.empty(); }
};

JsonPtr makeStr(const std::string& s) {
  auto v = std::make_shared<Json>(JsonType::Str);
  v->str = s;
  return v;
}

bool allDigitsIn(const std::string& s, std::size_t from, const char* set) {
  if (from >= s.size())
    return false;
  for (std::size_t i = from; i < s.size(); i++) {
    if (std::string(set).find(s[i]) == std::string::npos)
      return false;
  }
  return true;
}

/* `[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?` */
bool isCoreFloat(const std::string& s) {
  std::size_t i = 0;
  if (i < s.size() && (s[i] == '-' || s[i] == '+'))
    i++;
  std::size_t intDigits = 0;
  while (i < s.size() && std::isdigit(static_cast<unsigned char>(s[i])) != 0) {
    i++;
    intDigits++;
  }
  if (intDigits == 0) {
    if (i >= s.size() || s[i] != '.')
      return false;
    i++;
    std::size_t frac = 0;
    while (i < s.size() &&
           std::isdigit(static_cast<unsigned char>(s[i])) != 0) {
      i++;
      frac++;
    }
    if (frac == 0)
      return false;
  } else if (i < s.size() && s[i] == '.') {
    i++;
    while (i < s.size() && std::isdigit(static_cast<unsigned char>(s[i])) != 0)
      i++;
  }
  if (i < s.size() && (s[i] == 'e' || s[i] == 'E')) {
    i++;
    if (i < s.size() && (s[i] == '-' || s[i] == '+'))
      i++;
    std::size_t exp = 0;
    while (i < s.size() &&
           std::isdigit(static_cast<unsigned char>(s[i])) != 0) {
      i++;
      exp++;
    }
    if (exp == 0)
      return false;
  }
  return i == s.size();
}

/* A plain scalar typed by the YAML 1.2 core schema. */
JsonPtr resolvePlain(const std::string& s) {
  if (s.empty() || s == "~" || s == "null" || s == "Null" || s == "NULL")
    return std::make_shared<Json>(JsonType::Null);
  if (s == "true" || s == "True" || s == "TRUE" || s == "false" ||
      s == "False" || s == "FALSE") {
    auto v = std::make_shared<Json>(JsonType::Bool);
    v->boolean = s[0] == 't' || s[0] == 'T';
    return v;
  }
  auto intOf = [](long long n) {
    auto v = std::make_shared<Json>(JsonType::Int);
    v->integer = n;
    return v;
  };
  auto floatOf = [](double d) {
    auto v = std::make_shared<Json>(JsonType::Float);
    v->real = d;
    return v;
  };
  std::size_t sign = (s[0] == '-' || s[0] == '+') ? 1 : 0;
  if (allDigitsIn(s, sign, "0123456789")) {
    errno = 0;
    char* end = nullptr;
    long long n = std::strtoll(s.c_str(), &end, 10);
    if (errno == 0 && end != nullptr && *end == '\0')
      return intOf(n);
    return floatOf(std::strtod(s.c_str(), nullptr));
  }
  if (s.size() > 2 && s[0] == '0' && s[1] == 'x' &&
      allDigitsIn(s, 2, "0123456789abcdefABCDEF")) {
    errno = 0;
    unsigned long long n = std::strtoull(s.c_str() + 2, nullptr, 16);
    if (errno == 0 && n <= static_cast<unsigned long long>(
                               std::numeric_limits<long long>::max()))
      return intOf(static_cast<long long>(n));
    return makeStr(s);
  }
  if (s.size() > 2 && s[0] == '0' && s[1] == 'o' &&
      allDigitsIn(s, 2, "01234567")) {
    errno = 0;
    unsigned long long n = std::strtoull(s.c_str() + 2, nullptr, 8);
    if (errno == 0 && n <= static_cast<unsigned long long>(
                               std::numeric_limits<long long>::max()))
      return intOf(static_cast<long long>(n));
    return makeStr(s);
  }
  std::string rest = s.substr(sign);
  if (rest == ".inf" || rest == ".Inf" || rest == ".INF")
    return floatOf(s[0] == '-' ? -INFINITY : INFINITY);
  if (s == ".nan" || s == ".NaN" || s == ".NAN")
    return floatOf(NAN);
  if (isCoreFloat(s))
    return floatOf(std::strtod(s.c_str(), nullptr));
  return makeStr(s);
}

void appendUtf8(std::string& out, unsigned long cp) {
  if (cp < 0x80) {
    out.push_back(static_cast<char>(cp));
  } else if (cp < 0x800) {
    out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else if (cp < 0x10000) {
    out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else {
    out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  }
}

/* A YAML 1.2 reader of one document into YNodes. Lines are kept without
 * their line break; the cursor is (line, column). */
class Reader {
public:
  explicit Reader(const std::string& text) : text_(text) {
    std::size_t from = 0;
    for (;;) {
      std::size_t nl = text.find('\n', from);
      std::string line = text.substr(
          from, nl == std::string::npos ? std::string::npos : nl - from);
      if (!line.empty() && line.back() == '\r')
        line.pop_back();
      lines_.push_back(line);
      starts_.push_back(from);
      if (nl == std::string::npos)
        break;
      from = nl + 1;
    }
  }

  /* The spans (start, end offsets) of every scalar read. */
  std::vector<std::pair<std::size_t, std::size_t>> scalarSpans;

  YNodeP document() {
    if (!seekContent(0))
      return emptyAt(1);
    while (col_ == 0 && L()[0] == '%') {
      if (!seekContent(li_ + 1))
        return emptyAt(1);
    }
    YNodeP root;
    if (docMarker("---")) {
      int markerLine = lineNo();
      col_ = 3;
      skipWs();
      if (restIsEmpty()) {
        if (!seekContent(li_ + 1) || docMarker("---") || docMarker("..."))
          root = emptyAt(markerLine);
        else
          root = blockNode(-1, Ctx::Top, false);
      } else {
        root = blockNode(-1, Ctx::Top, true);
      }
    } else {
      root = blockNode(-1, Ctx::Top, false);
    }
    while (!eof()) {
      if (docMarker("...")) {
        col_ = 3;
        skipWs();
        if (!restIsEmpty())
          fail("unexpected text after the document end marker");
        if (!seekContent(li_ + 1))
          break;
        continue;
      }
      if (docMarker("---"))
        fail("only one document is expected");
      fail("unexpected content after the document's node");
    }
    return root;
  }

private:
  std::string text_;
  std::vector<std::string> lines_;
  std::vector<std::size_t> starts_;
  std::size_t li_ = 0;
  std::size_t col_ = 0;
  std::map<std::string, YNodeP> anchors_;
  int depth_ = 0;

  [[noreturn]] void fail(const std::string& message) {
    throw YamlReadError{message, lineNo()};
  }
  [[noreturn]] void failAt(const std::string& message, int line) {
    throw YamlReadError{message, line};
  }

  bool eof() const { return li_ >= lines_.size(); }
  const std::string& L() const {
    static const std::string empty;
    return eof() ? empty : lines_[li_];
  }
  char ch(std::size_t ahead = 0) const {
    const std::string& l = L();
    return col_ + ahead < l.size() ? l[col_ + ahead] : '\0';
  }
  int lineNo() const {
    return static_cast<int>(eof() ? lines_.size() : li_ + 1);
  }
  std::size_t offset() const {
    return eof() ? starts_.back() + lines_.back().size() : starts_[li_] + col_;
  }
  static bool wsOrEnd(char c) { return c == '\0' || isWs(c); }
  static bool flowIndicator(char c) {
    return c == ',' || c == '[' || c == ']' || c == '{' || c == '}';
  }

  void skipWs() {
    while (isWs(ch()))
      col_++;
  }
  /* Whether the rest of the line (after blanks) is empty or a comment. */
  bool restIsEmpty() {
    skipWs();
    return ch() == '\0' || (ch() == '#' && (col_ == 0 || isWs(L()[col_ - 1])));
  }
  bool contentLine(std::size_t i) const {
    const std::string& l = lines_[i];
    std::size_t k = 0;
    while (k < l.size() && isWs(l[k]))
      k++;
    return k < l.size() && l[k] != '#';
  }
  /* Moves to the first content line at or after `from`, at its indentation;
   * false at the end of the text. */
  bool seekContent(std::size_t from) {
    li_ = from;
    while (li_ < lines_.size() && !contentLine(li_))
      li_++;
    if (eof()) {
      col_ = 0;
      return false;
    }
    const std::string& l = L();
    col_ = 0;
    while (col_ < l.size() && l[col_] == ' ')
      col_++;
    if (col_ < l.size() && l[col_] == '\t')
      fail("a tab character is not allowed in indentation");
    return true;
  }
  /* The rest of the line must be blank or a comment; then to the next content
   * line. */
  void endLine() {
    if (!restIsEmpty())
      fail("unexpected text after the value");
    seekContent(li_ + 1);
  }
  bool docMarker(const char* marker) const {
    if (eof() || col_ != 0)
      return false;
    const std::string& l = L();
    return l.compare(0, 3, marker) == 0 && (l.size() == 3 || isWs(l[3]));
  }
  bool seqIndicator() const { return ch() == '-' && wsOrEnd(ch(1)); }

  YNodeP emptyAt(int line) {
    auto n = std::make_shared<YNode>();
    n->line = line;
    n->scalar = std::make_shared<Json>(JsonType::Null);
    return n;
  }

  struct DepthGuard {
    Reader& r;
    explicit DepthGuard(Reader& reader) : r(reader) {
      if (++r.depth_ > 400)
        r.fail("the YAML is nested too deeply");
    }
    ~DepthGuard() { r.depth_--; }
  };

  Props readProps(bool flow) {
    Props p;
    for (;;) {
      skipWs();
      char c = ch();
      if (c != '&' && c != '!')
        break;
      std::size_t start = col_++;
      while (ch() != '\0' && !isWs(ch()) && !(flow && flowIndicator(ch())))
        col_++;
      std::string token = L().substr(start, col_ - start);
      if (c == '&') {
        if (token.size() < 2)
          fail("an anchor needs a name");
        p.anchor = token.substr(1);
      } else {
        p.tag = token;
      }
    }
    return p;
  }

  /* `node` with its properties: a `!!str` (or `!`) scalar as the string
   * written, an anchor registered, and a node with properties starting at
   * them (`line`, when not 0), as the reference reader spans it. */
  YNodeP applyProps(YNodeP node, const Props& p, int line = 0) {
    if (p.any() && line > 0 && node->line != line) {
      auto copy = std::make_shared<YNode>(*node);
      copy->line = line;
      node = copy;
    }
    if (p.tag == "!!str" || p.tag == "!") {
      if (node->kind == YNode::Kind::Scalar &&
          node->scalar->type != JsonType::Str) {
        auto copy = std::make_shared<YNode>(*node);
        copy->scalar = makeStr(node->source);
        node = copy;
      }
    }
    if (!p.anchor.empty())
      anchors_[p.anchor] = node;
    return node;
  }

  /* A block node after an indicator (`inl`: on the indicator's line) or at the
   * start of a content line. The cursor ends at the next content line, at its
   * indentation, or at the end of the text. */
  YNodeP blockNode(int parentIndent, Ctx ctx, bool inl) {
    DepthGuard guard(*this);
    int here = lineNo();
    Props props = readProps(false);
    if (restIsEmpty()) {
      if (!seekContent(li_ + 1))
        return applyProps(emptyAt(here), props);
      int n = static_cast<int>(col_);
      if (n > parentIndent && !docMarker("---") && !docMarker("..."))
        return applyProps(nodeAt(parentIndent, ctx, false), props, here);
      if (n == parentIndent && ctx == Ctx::MapValue && seqIndicator())
        return applyProps(blockSeq(n), props, here);
      return applyProps(emptyAt(here), props);
    }
    return applyProps(nodeAt(parentIndent, ctx, inl), props, here);
  }

  YNodeP nodeAt(int parentIndent, Ctx ctx, bool inl) {
    int c = static_cast<int>(col_);
    char h = ch();
    if (h == '-' && wsOrEnd(ch(1))) {
      if (inl && ctx == Ctx::MapValue)
        fail("a block sequence entry is not allowed here");
      return blockSeq(c);
    }
    if (h == '?' && wsOrEnd(ch(1))) {
      if (inl && ctx == Ctx::MapValue)
        fail("a mapping value is not allowed here");
      return blockMap(c, nullptr);
    }
    if (h == ':' && wsOrEnd(ch(1)))
      fail("a mapping key is missing");
    if (h == '|' || h == '>')
      return blockScalar(parentIndent);
    std::size_t keyLine = li_;
    bool plain = false;
    YNodeP cand = keyCandidate(&plain);
    skipWs();
    if (li_ == keyLine && ch() == ':' && wsOrEnd(ch(1))) {
      if (inl && ctx == Ctx::MapValue)
        fail("a mapping value is not allowed here");
      return blockMap(c, cand);
    }
    if (plain)
      plainContinue(*cand, parentIndent);
    endLine();
    return cand;
  }

  /* A node that may be an implicit key: an alias, a quoted scalar, a flow
   * collection, or the first line of a plain scalar (`*plain`). */
  YNodeP keyCandidate(bool* plain) {
    char h = ch();
    *plain = false;
    if (h == '*')
      return alias(false);
    if (h == '"')
      return doubleQuoted();
    if (h == '\'')
      return singleQuoted();
    if (h == '[' || h == '{')
      return flowCollection();
    if (h == '@' || h == '`')
      fail(std::string("the reserved indicator ") + h +
           " cannot start a plain scalar");
    if (h == '%' && col_ == 0)
      fail("a directive is not allowed here");
    if (h == '}' || h == ']' || h == ',')
      fail(std::string("unexpected ") + h);
    if (h == '#')
      fail("unexpected comment");
    *plain = true;
    return plainBlock();
  }

  YNodeP alias(bool flow) {
    int line = lineNo();
    std::size_t start = ++col_;
    while (ch() != '\0' && !isWs(ch()) && !(flow && flowIndicator(ch())))
      col_++;
    std::string name = L().substr(start, col_ - start);
    auto it = anchors_.find(name);
    if (name.empty() || it == anchors_.end())
      failAt("undefined alias *" + name, line);
    return it->second;
  }

  /* The first line of a plain scalar in block context. */
  YNodeP plainBlock() {
    const std::string& l = L();
    std::size_t start = col_;
    std::size_t last = start;
    while (col_ < l.size()) {
      char c = l[col_];
      if (c == ':' && (col_ + 1 >= l.size() || isWs(l[col_ + 1])))
        break;
      if (c == '#' && col_ > start && isWs(l[col_ - 1]))
        break;
      if (!isWs(c))
        last = col_ + 1;
      col_++;
    }
    col_ = last;
    auto n = std::make_shared<YNode>();
    n->line = lineNo();
    n->source = l.substr(start, last - start);
    n->scalar = resolvePlain(n->source);
    scalarSpans.emplace_back(starts_[li_] + start, starts_[li_] + last);
    return n;
  }

  /* The continuation lines of a plain scalar `n` (more indented than
   * `parentIndent`), folded into it. */
  void plainContinue(YNode& n, int parentIndent) {
    skipWs();
    if (ch() != '\0')
      return; // a comment ends the scalar
    std::string value = n.source;
    std::size_t spanStart = scalarSpans.back().first;
    std::size_t spanEnd = scalarSpans.back().second;
    bool continued = false;
    int blank = 0;
    std::size_t j = li_ + 1;
    while (j < lines_.size()) {
      const std::string& l = lines_[j];
      std::size_t k = 0;
      while (k < l.size() && isWs(l[k]))
        k++;
      if (k >= l.size()) {
        blank++;
        j++;
        continue;
      }
      std::size_t indent = 0;
      while (indent < l.size() && l[indent] == ' ')
        indent++;
      if (static_cast<int>(indent) <= parentIndent || l[k] == '#')
        break;
      if (indent == 0 &&
          (l.compare(0, 3, "---") == 0 || l.compare(0, 3, "...") == 0) &&
          (l.size() == 3 || isWs(l[3])))
        break;
      li_ = j;
      col_ = k;
      std::size_t segStart = col_;
      std::size_t last = segStart;
      bool comment = false;
      while (col_ < l.size()) {
        char c = l[col_];
        if (c == ':' && (col_ + 1 >= l.size() || isWs(l[col_ + 1])))
          fail("a mapping value is not allowed here");
        if (c == '#' && isWs(l[col_ - 1])) {
          comment = true;
          break;
        }
        if (!isWs(c))
          last = col_ + 1;
        col_++;
      }
      value += blank == 0 ? std::string(" ") : std::string(blank, '\n');
      value += l.substr(segStart, last - segStart);
      spanEnd = starts_[j] + last;
      continued = true;
      blank = 0;
      col_ = last;
      j++;
      if (comment)
        break;
    }
    if (!continued)
      return;
    n.source = value;
    n.scalar = resolvePlain(value);
    scalarSpans.back() = {spanStart, spanEnd};
  }

  /* Folds the line break inside a quoted scalar: the cursor is at the end of
   * a line; moves to the next non-blank line's first non-blank character. */
  void foldQuotedBreak(std::string& out, std::size_t protectedLen, bool escaped,
                       int startLine) {
    while (out.size() > protectedLen && isWs(out.back()))
      out.pop_back();
    std::size_t j = li_ + 1;
    int empties = 0;
    while (j < lines_.size()) {
      const std::string& l = lines_[j];
      std::size_t k = 0;
      while (k < l.size() && isWs(l[k]))
        k++;
      if (k < l.size())
        break;
      empties++;
      j++;
    }
    if (j >= lines_.size()) {
      li_ = lines_.size();
      failAt("a quoted scalar opened on line " + std::to_string(startLine) +
                 " is never closed",
             static_cast<int>(lines_.size()));
    }
    if (empties > 0)
      out += std::string(static_cast<std::size_t>(empties), '\n');
    else if (!escaped)
      out += " ";
    li_ = j;
    col_ = 0;
    while (isWs(ch()))
      col_++;
  }

  YNodeP doubleQuoted() {
    int line = lineNo();
    std::size_t start = offset();
    col_++;
    std::string out;
    std::size_t protectedLen = 0;
    for (;;) {
      const std::string& l = L();
      if (col_ >= l.size()) {
        foldQuotedBreak(out, protectedLen, false, line);
        continue;
      }
      char c = l[col_];
      if (c == '"') {
        col_++;
        break;
      }
      if (c != '\\') {
        out.push_back(c);
        col_++;
        continue;
      }
      if (col_ + 1 >= l.size()) {
        col_ = l.size();
        foldQuotedBreak(out, out.size(), true, line);
        protectedLen = out.size();
        continue;
      }
      char e = l[col_ + 1];
      col_ += 2;
      auto hex = [&](std::size_t digits) {
        if (col_ + digits > l.size())
          fail("an escape sequence is cut short");
        unsigned long cp = 0;
        for (std::size_t k = 0; k < digits; k++) {
          char d = l[col_ + k];
          int v = std::isxdigit(static_cast<unsigned char>(d)) == 0
                      ? -1
                      : (std::isdigit(static_cast<unsigned char>(d)) != 0
                             ? d - '0'
                             : (std::tolower(static_cast<unsigned char>(d)) -
                                'a' + 10));
          if (v < 0)
            fail("an escape sequence holds a character that is no hex digit");
          cp = cp * 16 + static_cast<unsigned long>(v);
        }
        col_ += digits;
        appendUtf8(out, cp);
      };
      switch (e) {
      case '0':
        out.push_back('\0');
        break;
      case 'a':
        out.push_back('\a');
        break;
      case 'b':
        out.push_back('\b');
        break;
      case 't':
      case '\t':
        out.push_back('\t');
        break;
      case 'n':
        out.push_back('\n');
        break;
      case 'v':
        out.push_back('\v');
        break;
      case 'f':
        out.push_back('\f');
        break;
      case 'r':
        out.push_back('\r');
        break;
      case 'e':
        out.push_back('\x1b');
        break;
      case ' ':
        out.push_back(' ');
        break;
      case '"':
        out.push_back('"');
        break;
      case '/':
        out.push_back('/');
        break;
      case '\\':
        out.push_back('\\');
        break;
      case 'N':
        appendUtf8(out, 0x85);
        break;
      case '_':
        appendUtf8(out, 0xA0);
        break;
      case 'L':
        appendUtf8(out, 0x2028);
        break;
      case 'P':
        appendUtf8(out, 0x2029);
        break;
      case 'x':
        hex(2);
        break;
      case 'u':
        hex(4);
        break;
      case 'U':
        hex(8);
        break;
      default:
        fail(std::string("unknown escape sequence \\") + e);
      }
      protectedLen = out.size();
    }
    return quotedNode(line, start, out);
  }

  YNodeP singleQuoted() {
    int line = lineNo();
    std::size_t start = offset();
    col_++;
    std::string out;
    for (;;) {
      const std::string& l = L();
      if (col_ >= l.size()) {
        foldQuotedBreak(out, 0, false, line);
        continue;
      }
      char c = l[col_];
      if (c == '\'') {
        if (col_ + 1 < l.size() && l[col_ + 1] == '\'') {
          out.push_back('\'');
          col_ += 2;
          continue;
        }
        col_++;
        break;
      }
      out.push_back(c);
      col_++;
    }
    return quotedNode(line, start, out);
  }

  YNodeP quotedNode(int line, std::size_t start, const std::string& value) {
    auto n = std::make_shared<YNode>();
    n->line = line;
    n->scalar = makeStr(value);
    std::size_t end = offset();
    scalarSpans.emplace_back(start, end);
    n->source = sourceText(start, end);
    return n;
  }

  std::string sourceText(std::size_t start, std::size_t end) const {
    if (start >= text_.size() || end <= start)
      return std::string();
    return trimWs(text_.substr(start, end - start));
  }

  YNodeP blockScalar(int parentIndent) {
    int line = lineNo();
    std::size_t start = offset();
    char style = ch();
    col_++;
    int explicitIndent = 0;
    char chomp = 'c';
    for (int k = 0; k < 2; k++) {
      char c = ch();
      if (c >= '1' && c <= '9' && explicitIndent == 0) {
        explicitIndent = c - '0';
        col_++;
      } else if ((c == '+' || c == '-') && chomp == 'c') {
        chomp = c;
        col_++;
      }
    }
    if (!wsOrEnd(ch()) || !restIsEmpty())
      fail("unexpected text after a block scalar indicator");
    int base = parentIndent < 0 ? 0 : parentIndent;
    int contentIndent = -1;
    std::size_t j = li_ + 1;
    if (explicitIndent > 0) {
      contentIndent = base + explicitIndent;
    } else {
      for (std::size_t k = j; k < lines_.size(); k++) {
        const std::string& l = lines_[k];
        std::size_t sp = 0;
        while (sp < l.size() && l[sp] == ' ')
          sp++;
        if (sp == l.size())
          continue;
        contentIndent = static_cast<int>(sp) > parentIndent
                            ? static_cast<int>(sp)
                            : parentIndent + 1;
        break;
      }
      if (contentIndent < 0)
        contentIndent = parentIndent + 1;
    }
    std::vector<std::string> body;
    std::size_t endOffset = starts_[li_] + L().size();
    std::size_t limit = lines_.size();
    if (limit > 1 && lines_.back().empty())
      limit--; // the end of a text ending in a line break: no line
    while (j < limit) {
      const std::string& l = lines_[j];
      std::size_t sp = 0;
      while (sp < l.size() && l[sp] == ' ')
        sp++;
      if (sp == l.size()) {
        body.push_back(static_cast<int>(sp) > contentIndent
                           ? l.substr(static_cast<std::size_t>(contentIndent))
                           : std::string());
        j++;
        continue;
      }
      if (static_cast<int>(sp) < contentIndent)
        break;
      body.push_back(l.substr(static_cast<std::size_t>(contentIndent)));
      endOffset = starts_[j] + l.size();
      j++;
    }
    std::size_t contentEnd = body.size();
    while (contentEnd > 0 && body[contentEnd - 1].empty())
      contentEnd--;
    std::size_t trailing = body.size() - contentEnd;
    std::string text;
    if (style == '|') {
      for (std::size_t k = 0; k < contentEnd; k++) {
        if (k > 0)
          text += "\n";
        text += body[k];
      }
    } else {
      bool first = true;
      bool prevMore = false;
      std::size_t pendingEmpty = 0;
      for (std::size_t k = 0; k < contentEnd; k++) {
        const std::string& l = body[k];
        if (l.empty()) {
          pendingEmpty++;
          continue;
        }
        bool more = isWs(l[0]);
        if (first) {
          text += std::string(pendingEmpty, '\n');
          first = false;
        } else if (pendingEmpty == 0) {
          text += (more || prevMore) ? "\n" : " ";
        } else {
          text += ((more || prevMore) ? std::string("\n") : std::string()) +
                  std::string(pendingEmpty, '\n');
        }
        text += l;
        pendingEmpty = 0;
        prevMore = more;
      }
    }
    if (contentEnd == 0) {
      text = chomp == '+' ? std::string(trailing, '\n') : std::string();
    } else if (chomp == 'c') {
      text += "\n";
    } else if (chomp == '+') {
      text += "\n" + std::string(trailing, '\n');
    }
    auto n = std::make_shared<YNode>();
    n->line = line;
    n->scalar = makeStr(text);
    n->source = text;
    scalarSpans.emplace_back(start, endOffset);
    seekContent(j);
    return n;
  }

  void addEntry(YNode& map, const YNodeP& key, const YNodeP& value) {
    if (key->kind == YNode::Kind::Scalar) {
      for (const auto& e : map.entries) {
        if (e.first->kind != YNode::Kind::Scalar)
          continue;
        const Json& a = *e.first->scalar;
        const Json& b = *key->scalar;
        bool same;
        if ((a.type == JsonType::Int || a.type == JsonType::Float) &&
            (b.type == JsonType::Int || b.type == JsonType::Float)) {
          double x =
              a.type == JsonType::Int ? static_cast<double>(a.integer) : a.real;
          double y =
              b.type == JsonType::Int ? static_cast<double>(b.integer) : b.real;
          same = x == y;
        } else {
          same = a.type == b.type && a.str == b.str && a.boolean == b.boolean;
        }
        if (same)
          failAt("duplicate mapping key " + key->source, key->line);
      }
    }
    map.entries.emplace_back(key, value);
  }

  bool explicitKey() const { return ch() == '?' && wsOrEnd(ch(1)); }

  /* A block mapping at indentation `m`. `firstKey` is its first implicit key,
   * the cursor at its `:`; null when the cursor is at an explicit key's `?`. */
  YNodeP blockMap(int m, YNodeP firstKey) {
    DepthGuard guard(*this);
    auto node = std::make_shared<YNode>();
    node->kind = YNode::Kind::Map;
    node->line = firstKey != nullptr ? firstKey->line : lineNo();
    YNodeP key = std::move(firstKey);
    for (;;) {
      YNodeP value;
      if (key == nullptr) {
        // `? key` then, at the same indentation, `: value` (or no value).
        int keyLine = lineNo();
        col_++; // the '?'
        key = blockNode(m, Ctx::SeqItem, true);
        if (!eof() && static_cast<int>(col_) == m && ch() == ':' &&
            wsOrEnd(ch(1))) {
          col_++;
          value = blockNode(m, Ctx::SeqItem, true);
        } else {
          value = emptyAt(keyLine);
        }
      } else {
        col_++; // the ':'
        value = blockNode(m, Ctx::MapValue, true);
      }
      addEntry(*node, key, value);
      if (eof() || docMarker("---") || docMarker("..."))
        break;
      int n = static_cast<int>(col_);
      if (n < m)
        break;
      if (n > m)
        fail("bad indentation of a mapping entry");
      if (seqIndicator())
        fail("a block sequence entry is not allowed here");
      if (explicitKey()) {
        key = nullptr;
        continue;
      }
      std::size_t keyLine = li_;
      bool plain = false;
      key = keyCandidate(&plain);
      skipWs();
      if (!(li_ == keyLine && ch() == ':' && wsOrEnd(ch(1))))
        failAt("could not find the expected ':'",
               static_cast<int>(keyLine + 1));
    }
    return node;
  }

  YNodeP blockSeq(int s) {
    DepthGuard guard(*this);
    auto node = std::make_shared<YNode>();
    node->kind = YNode::Kind::Seq;
    node->line = lineNo();
    for (;;) {
      col_++; // the '-'
      node->items.push_back(blockNode(s, Ctx::SeqItem, true));
      if (eof() || docMarker("---") || docMarker("..."))
        break;
      int n = static_cast<int>(col_);
      if (n < s)
        break;
      if (n > s)
        fail("bad indentation of a sequence entry");
      if (!seqIndicator())
        break;
    }
    return node;
  }

  /* ---- flow context ---- */

  /* Skips blanks, line breaks and comments inside a flow collection. */
  void flowSkip(int openLine) {
    for (;;) {
      skipWs();
      if (ch() != '\0' && !(ch() == '#' && (col_ == 0 || isWs(L()[col_ - 1]))))
        return;
      li_++;
      col_ = 0;
      if (eof()) {
        failAt("a flow collection opened on line " + std::to_string(openLine) +
                   " is never closed",
               static_cast<int>(lines_.size()));
      }
    }
  }

  YNodeP flowCollection() {
    DepthGuard guard(*this);
    int line = lineNo();
    std::size_t start = offset();
    char open = ch();
    char close = open == '[' ? ']' : '}';
    col_++;
    auto node = std::make_shared<YNode>();
    node->kind = open == '[' ? YNode::Kind::Seq : YNode::Kind::Map;
    node->line = line;
    for (;;) {
      flowSkip(line);
      if (ch() == close) {
        col_++;
        break;
      }
      if (open == '[') {
        YNodeP item = flowNode(line);
        flowSkip(line);
        if (ch() == ':' && (wsOrEnd(ch(1)) || flowIndicator(ch(1)))) {
          col_++;
          flowSkip(line);
          YNodeP value = (ch() == ',' || ch() == close) ? emptyAt(lineNo())
                                                        : flowNode(line);
          auto pair = std::make_shared<YNode>();
          pair->kind = YNode::Kind::Map;
          pair->line = item->line;
          addEntry(*pair, item, value);
          node->items.push_back(pair);
        } else {
          node->items.push_back(item);
        }
      } else {
        YNodeP key = ch() == ':' ? emptyAt(lineNo()) : flowNode(line);
        flowSkip(line);
        YNodeP value;
        if (ch() == ':') {
          col_++;
          flowSkip(line);
          value = (ch() == ',' || ch() == close) ? emptyAt(lineNo())
                                                 : flowNode(line);
        } else {
          value = emptyAt(lineNo());
        }
        addEntry(*node, key, value);
      }
      flowSkip(line);
      if (ch() == ',') {
        col_++;
        continue;
      }
      if (ch() == close) {
        col_++;
        break;
      }
      fail(std::string("expected ',' or '") + close + "'");
    }
    node->source = sourceText(start, offset());
    return node;
  }

  YNodeP flowNode(int openLine) {
    int propsLine = lineNo();
    Props props = readProps(true);
    flowSkip(openLine);
    char h = ch();
    YNodeP n;
    if (h == '[' || h == '{') {
      n = flowCollection();
    } else if (h == '"') {
      n = doubleQuoted();
    } else if (h == '\'') {
      n = singleQuoted();
    } else if (h == '*') {
      n = alias(true);
    } else {
      const std::string& l = L();
      std::size_t start = col_;
      std::size_t last = start;
      while (col_ < l.size()) {
        char c = l[col_];
        if (flowIndicator(c))
          break;
        if (c == ':' && (col_ + 1 >= l.size() || isWs(l[col_ + 1]) ||
                         flowIndicator(l[col_ + 1])))
          break;
        if (c == '#' && col_ > start && isWs(l[col_ - 1]))
          break;
        if (!isWs(c))
          last = col_ + 1;
        col_++;
      }
      if (last == start)
        fail(std::string("unexpected '") + (h == '\0' ? ' ' : h) + "'");
      col_ = last;
      n = std::make_shared<YNode>();
      n->line = lineNo();
      n->source = l.substr(start, last - start);
      n->scalar = resolvePlain(n->source);
      scalarSpans.emplace_back(starts_[li_] + start, starts_[li_] + last);
    }
    return applyProps(n, props, propsLine);
  }
};

std::string escapePointer(const std::string& key) {
  return specJsonPointerEscape(key);
}

/* Converts a read node into the JSON data model (Dart's `convert`). */
JsonPtr convertNode(const YNodeP& node, const std::string& pointer,
                    SpecEmbeddedParse& out,
                    std::map<std::string, std::size_t>& lineIndex) {
  auto it = lineIndex.find(pointer);
  if (it == lineIndex.end()) {
    lineIndex[pointer] = out.lines.size();
    out.lines.emplace_back(pointer, node->line);
  } else {
    out.lines[it->second].second = node->line;
  }
  if (node->kind == YNode::Kind::Map) {
    auto obj = std::make_shared<Json>(JsonType::Object);
    for (const auto& e : node->entries) {
      const YNodeP& key = e.first;
      if (key->kind != YNode::Kind::Scalar ||
          key->scalar->type != JsonType::Str) {
        out.errors.emplace_back("map key " + key->source + " is not a string",
                                key->line);
        continue;
      }
      obj->object.emplace_back(
          key->scalar->str,
          convertNode(e.second, pointer + "/" + escapePointer(key->scalar->str),
                      out, lineIndex));
    }
    return obj;
  }
  if (node->kind == YNode::Kind::Seq) {
    auto arr = std::make_shared<Json>(JsonType::Array);
    for (std::size_t i = 0; i < node->items.size(); i++)
      arr->array.push_back(convertNode(
          node->items[i], pointer + "/" + std::to_string(i), out, lineIndex));
    return arr;
  }
  return node->scalar;
}

/* The 1-based line of the first comment in `content`: a `#` at the start of a
 * line or after a space or tab that lies inside no scalar. */
std::optional<int> firstCommentLine(
    const std::string& content,
    const std::vector<std::pair<std::size_t, std::size_t>>& spans) {
  std::size_t offset = 0;
  int line = 0;
  std::size_t from = 0;
  for (;;) {
    std::size_t nl = content.find('\n', from);
    std::string text = content.substr(
        from, nl == std::string::npos ? std::string::npos : nl - from);
    for (std::size_t c = 0; c < text.size(); c++) {
      if (text[c] != '#')
        continue;
      if (c > 0 && text[c - 1] != ' ' && text[c - 1] != '\t')
        continue;
      std::size_t at = offset + c;
      bool inside = false;
      for (const auto& s : spans) {
        if (at >= s.first && at < s.second) {
          inside = true;
          break;
        }
      }
      if (!inside)
        return line + 1;
    }
    if (nl == std::string::npos)
      break;
    offset += text.size() + 1;
    from = nl + 1;
    line++;
  }
  return std::nullopt;
}

std::string jsonTypeArticle(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  switch (v->type) {
  case JsonType::Null:
    return "null";
  case JsonType::Array:
    return "a list";
  case JsonType::Object:
    return "a map";
  case JsonType::Str:
    return "a string";
  case JsonType::Bool:
    return "a boolean";
  case JsonType::Int:
  case JsonType::Float:
    return "a number";
  }
  return "a value";
}

std::string optLine(const std::optional<int>& l) {
  return l.has_value() ? std::to_string(*l) : std::string("?");
}

} // namespace

/* ===========================================================================
 * SpecEmbeddedContent
 * ========================================================================= */

const std::vector<std::string>& SpecEmbeddedContent::shapes() {
  static const std::vector<std::string> s = {"list", "map", "value"};
  return s;
}

const std::vector<std::string>& SpecEmbeddedContent::docSpecsKeys() {
  static const std::vector<std::string> k = {"media-type", "schema", "shape",
                                             "item-key"};
  return k;
}

std::optional<SpecEmbeddedContent>
SpecEmbeddedContent::fromDocSpecs(const std::string& typeName,
                                  const YamlValue& yaml, std::string* err) {
  auto fail = [&](const std::string& message) {
    if (err != nullptr)
      *err = "Section type '" + typeName + "': content: " + message;
    return std::nullopt;
  };
  JsonPtr typed = specYamlTypedReview(yaml);
  std::vector<std::string> unknown;
  if (typed != nullptr && typed->type == JsonType::Object) {
    for (const auto& kv : typed->object) {
      bool known = false;
      for (const auto& k : docSpecsKeys())
        known = known || k == kv.first;
      if (!known)
        unknown.push_back(kv.first);
    }
  }
  if (!unknown.empty()) {
    std::string list;
    for (std::size_t i = 0; i < unknown.size(); i++)
      list += (i > 0 ? ", " : "") + ("'" + unknown[i] + "'");
    std::string known;
    for (std::size_t i = 0; i < docSpecsKeys().size(); i++)
      known += (i > 0 ? ", " : "") + docSpecsKeys()[i];
    return fail(std::string("unknown key") + (unknown.size() == 1 ? "" : "s") +
                " " + list + " (known: " + known + ")");
  }
  auto get = [&](const std::string& key) -> JsonRef {
    if (typed == nullptr || typed->type != JsonType::Object)
      return nullptr;
    for (const auto& kv : typed->object) {
      if (kv.first == key)
        return kv.second;
    }
    return nullptr;
  };
  auto absent = [](const JsonRef& v) {
    return v == nullptr || v->type == JsonType::Null;
  };
  SpecEmbeddedContent c;
  for (const char* key : {"media-type", "schema"}) {
    JsonRef v = get(key);
    if (v == nullptr || v->type != JsonType::Str || trimWs(v->str).empty())
      return fail(std::string("'") + key +
                  "' is required and must be a string");
    (std::string(key) == "schema" ? c.schema : c.mediaType) = trimWs(v->str);
  }
  JsonRef shape = get("shape");
  if (!absent(shape)) {
    bool ok = false;
    if (shape->type == JsonType::Str) {
      for (const auto& s : shapes())
        ok = ok || s == shape->str;
    }
    if (!ok)
      return fail("shape '" + interpolate(shape) +
                  "' is not one of list, map, value");
    c.shape = shape->str;
  }
  JsonRef itemKey = get("item-key");
  if (!absent(itemKey)) {
    if (itemKey->type != JsonType::Str || trimWs(itemKey->str).empty())
      return fail("'item-key' must be a string");
    if (c.shape != "list")
      return fail("'item-key' is allowed only with 'shape: list'");
    c.itemKey = trimWs(itemKey->str);
  }
  return c;
}

/* ===========================================================================
 * The fenced block
 * ========================================================================= */

SpecEmbeddedBlock findEmbeddedYamlBlock(const std::vector<std::string>& lines,
                                        int firstLine) {
  // An opening fence: up to three spaces, three or more ` or ~, the language.
  auto opening = [](const std::string& l, std::string* fence,
                    std::string* language) {
    std::size_t i = 0;
    while (i < l.size() && i < 3 && l[i] == ' ')
      i++;
    if (i >= l.size() || (l[i] != '`' && l[i] != '~'))
      return false;
    char f = l[i];
    std::size_t start = i;
    while (i < l.size() && l[i] == f)
      i++;
    if (i - start < 3)
      return false;
    *fence = l.substr(start, i - start);
    while (i < l.size() && std::isspace(static_cast<unsigned char>(l[i])) != 0)
      i++;
    std::size_t langStart = i;
    while (i < l.size() &&
           std::isspace(static_cast<unsigned char>(l[i])) == 0 && l[i] != '`')
      i++;
    language->clear();
    for (std::size_t k = langStart; k < i; k++)
      language->push_back(
          static_cast<char>(std::tolower(static_cast<unsigned char>(l[k]))));
    return true;
  };
  auto closing = [](const std::string& l, const std::string& fence) {
    std::size_t i = 0;
    while (i < l.size() && i < 3 && l[i] == ' ')
      i++;
    std::size_t start = i;
    while (i < l.size() && l[i] == fence[0])
      i++;
    if (i - start < fence.size())
      return false;
    while (i < l.size() && std::isspace(static_cast<unsigned char>(l[i])) != 0)
      i++;
    return i == l.size();
  };
  struct Found {
    std::size_t start, end;
    std::string language;
  };
  std::vector<Found> blocks;
  bool outside = false;
  std::size_t i = 0;
  while (i < lines.size()) {
    std::string fence, language;
    if (!opening(lines[i], &fence, &language)) {
      if (!trimWs(lines[i]).empty())
        outside = true;
      i++;
      continue;
    }
    std::size_t end = i + 1;
    while (end < lines.size() && !closing(lines[end], fence))
      end++;
    if (end >= lines.size()) {
      SpecEmbeddedBlock b;
      b.problem = "the fenced block opened on line " +
                  std::to_string(firstLine + static_cast<int>(i)) +
                  " is never closed";
      return b;
    }
    blocks.push_back(Found{i, end, language});
    i = end + 1;
  }
  std::vector<Found> yamlBlocks;
  for (const auto& b : blocks) {
    if (b.language == "yaml")
      yamlBlocks.push_back(b);
  }
  SpecEmbeddedBlock out;
  if (yamlBlocks.empty()) {
    out.problem = "the section holds no fenced yaml block";
    return out;
  }
  if (yamlBlocks.size() > 1) {
    out.problem = "the section holds " + std::to_string(yamlBlocks.size()) +
                  " fenced yaml blocks; it must hold exactly one";
    return out;
  }
  if (blocks.size() > 1 || outside) {
    out.problem = "the section holds text beside its fenced yaml block; it "
                  "must hold the block alone";
    return out;
  }
  const Found& f = yamlBlocks.front();
  for (std::size_t k = f.start + 1; k < f.end; k++) {
    if (k > f.start + 1)
      out.content += "\n";
    out.content += lines[k];
  }
  out.contentLine = firstLine + static_cast<int>(f.start) + 1;
  return out;
}

/* ===========================================================================
 * Parsing
 * ========================================================================= */

std::optional<int> SpecEmbeddedParse::lineOf(const std::string& pointer) const {
  std::string current = pointer;
  for (;;) {
    for (const auto& l : lines) {
      if (l.first == current)
        return l.second;
    }
    if (current.empty())
      return std::nullopt;
    current = current.substr(0, current.rfind('/'));
  }
}

SpecEmbeddedParse parseEmbeddedYaml(const std::string& text) {
  SpecEmbeddedParse out;
  YNodeP root;
  std::vector<std::pair<std::size_t, std::size_t>> spans;
  try {
    Reader reader(text);
    root = reader.document();
    spans = reader.scalarSpans;
  } catch (const YamlReadError& e) {
    out.errors.emplace_back(std::string(kSpecEmbeddedParserPrefix) + e.message,
                            e.line);
    return out;
  }
  std::map<std::string, std::size_t> lineIndex;
  JsonPtr value = convertNode(root, "", out, lineIndex);
  if (!out.errors.empty())
    return out;
  out.value = value;
  out.commentLine = firstCommentLine(text, spans);
  return out;
}

/* ===========================================================================
 * Checking
 * ========================================================================= */

std::vector<SpecEmbeddedFinding>
checkEmbeddedYaml(const std::string& text, const SpecEmbeddedContent& content,
                  const SpecSchemaResolver& resolver,
                  const std::string& sectionId, int firstLine) {
  auto doc =
      [firstLine](const std::optional<int>& yamlLine) -> std::optional<int> {
    if (!yamlLine.has_value())
      return std::nullopt;
    return firstLine + *yamlLine - 1;
  };
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  std::vector<SpecEmbeddedFinding> findings;
  if (!parsed.ok()) {
    for (const auto& e : parsed.errors)
      findings.push_back(
          SpecEmbeddedFinding{kSpecEmbeddedParse, e.first, doc(e.second)});
    return findings;
  }
  if (parsed.commentLine.has_value()) {
    findings.push_back(SpecEmbeddedFinding{
        kSpecEmbeddedComments,
        "the YAML block holds comments, which a canonical write drops; a "
        "remark belongs in a notes field",
        doc(parsed.commentLine)});
  }
  for (auto& f : checkEmbeddedValue(parsed.value, content, resolver, sectionId,
                                    [&](const std::string& pointer) {
                                      return doc(parsed.lineOf(pointer));
                                    }))
    findings.push_back(std::move(f));
  return findings;
}

std::vector<SpecEmbeddedFinding> checkEmbeddedValue(
    const JsonRef& value, const SpecEmbeddedContent& content,
    const SpecSchemaResolver& resolver, const std::string& sectionId,
    const std::function<std::optional<int>(const std::string&)>& lineOf) {
  auto line = [&](const std::string& pointer) -> std::optional<int> {
    return lineOf ? lineOf(pointer) : std::nullopt;
  };
  std::vector<SpecEmbeddedFinding> findings;
  JsonType vt = value == nullptr ? JsonType::Null : value->type;

  bool fits = content.shape == "list"  ? vt == JsonType::Array
              : content.shape == "map" ? vt == JsonType::Object
                                       : true;
  if (!fits) {
    findings.push_back(SpecEmbeddedFinding{
        kSpecEmbeddedSchema,
        "$: the value must be a " + content.shape +
            " (shape: " + content.shape + "), not " + jsonTypeArticle(value),
        line("")});
  }

  if (!content.itemKey.empty() && vt == JsonType::Array) {
    std::vector<std::pair<std::string, std::optional<int>>> seen;
    for (std::size_t i = 0; i < value->array.size(); i++) {
      const JsonPtr& entry = value->array[i];
      std::optional<int> entryLine = line("/" + std::to_string(i));
      const JsonPtr* keyValue = nullptr;
      if (entry != nullptr && entry->type == JsonType::Object) {
        for (const auto& kv : entry->object) {
          if (kv.first == content.itemKey) {
            keyValue = &kv.second;
            break;
          }
        }
      }
      if (keyValue == nullptr) {
        findings.push_back(SpecEmbeddedFinding{
            kSpecEmbeddedDuplicateKey,
            "$[" + std::to_string(i) + "]: the entry has no " + content.itemKey,
            entryLine});
        continue;
      }
      std::string key = interpolate(*keyValue);
      const std::pair<std::string, std::optional<int>>* first = nullptr;
      for (const auto& s : seen) {
        if (s.first == key) {
          first = &s;
          break;
        }
      }
      if (first != nullptr) {
        std::string lines = !first->second.has_value() && !entryLine.has_value()
                                ? std::string()
                                : " (lines " + optLine(first->second) +
                                      " and " + optLine(entryLine) + ")";
        findings.push_back(SpecEmbeddedFinding{
            kSpecEmbeddedDuplicateKey,
            SpecEmbeddedContent::entryAddress(sectionId, key) + ": " +
                content.itemKey + " " + key + " repeats" + lines,
            entryLine});
      } else {
        seen.emplace_back(key, entryLine);
      }
    }
  }

  const std::string& name = content.schema;
  if (name.empty()) {
    findings.push_back(SpecEmbeddedFinding{kSpecEmbeddedSchemaNotFound,
                                           "the member names no schema",
                                           std::nullopt});
    return findings;
  }
  SpecResolvedSchemaRef root = resolver.resolve(name);
  if (root == nullptr) {
    findings.push_back(SpecEmbeddedFinding{
        kSpecEmbeddedSchemaNotFound,
        "the schema " + name + " is neither a readable path nor a known $id",
        std::nullopt});
    return findings;
  }
  SpecJsonSchemaChecker checker(resolver);
  std::optional<std::string> missing = checker.missingReference(*root, name);
  if (missing.has_value()) {
    findings.push_back(SpecEmbeddedFinding{kSpecEmbeddedSchemaNotFound,
                                           *missing, std::nullopt});
    return findings;
  }
  JsonRef instance = value != nullptr
                         ? value
                         : JsonRef(std::make_shared<Json>(JsonType::Null));
  SpecJsonSchemaResult result = checker.check(instance, *root, name);
  for (const auto& u : result.unsupported)
    findings.push_back(SpecEmbeddedFinding{kSpecEmbeddedSchemaUnsupported,
                                           u.message(), std::nullopt});
  for (const auto& e : result.errors)
    findings.push_back(SpecEmbeddedFinding{
        kSpecEmbeddedSchema, e.path + ": " + e.message, line(e.pointer)});
  return findings;
}

/* ===========================================================================
 * The full reader, for the codec
 * ========================================================================= */

namespace detail {

YNodeP readFullYaml(const std::string& text) {
  try {
    Reader reader(text);
    return reader.document();
  } catch (const YamlReadError& e) {
    throw std::runtime_error(e.message + " (line " + std::to_string(e.line) +
                             ")");
  }
}

JsonPtr embeddedValueOfYamlNode(const YNodeP& node) {
  if (node->kind == YNode::Kind::Map) {
    auto obj = std::make_shared<Json>(JsonType::Object);
    for (const auto& e : node->entries) {
      if (e.first->kind != YNode::Kind::Scalar ||
          e.first->scalar->type != JsonType::Str)
        throw std::invalid_argument("a map key is not a string");
      obj->object.emplace_back(e.first->scalar->str,
                               embeddedValueOfYamlNode(e.second));
    }
    return obj;
  }
  if (node->kind == YNode::Kind::Seq) {
    auto arr = std::make_shared<Json>(JsonType::Array);
    for (const auto& item : node->items)
      arr->array.push_back(embeddedValueOfYamlNode(item));
    return arr;
  }
  return node->scalar;
}

} // namespace detail

/* ===========================================================================
 * The definition of a model member
 * ========================================================================= */

namespace {

std::string nonEmptyArgument(const SpecAnnotation* annotation,
                             const std::string& name) {
  if (annotation == nullptr)
    return "";
  const std::string* v = jsonAsStr(annotation->argument(name));
  return v == nullptr ? "" : *v;
}

} // namespace

std::optional<SpecEmbeddedContent>
SpecEmbeddedContent::ofField(const SpecField* field) {
  if (field == nullptr)
    return std::nullopt;
  std::vector<const SpecAnnotation*> all =
      field->annotationsNamed("ContentType");
  const SpecAnnotation* annotation = all.empty() ? nullptr : all.front();
  std::string type = field->contentType;
  if (type.empty())
    type = nonEmptyArgument(annotation, "type");
  if (type != "Embedded")
    return std::nullopt;
  SpecEmbeddedContent c;
  c.mediaType = nonEmptyArgument(annotation, "mediaType");
  c.schema = nonEmptyArgument(annotation, "schema");
  std::string shape = nonEmptyArgument(annotation, "shape");
  c.shape = shape.empty() ? "value" : shape;
  c.itemKey = nonEmptyArgument(annotation, "itemKey");
  return c;
}

std::optional<SpecEmbeddedContent>
SpecEmbeddedContent::ofMeta(const std::optional<SomContentTypeMeta>& meta) {
  if (!meta || !meta->isEmbedded())
    return std::nullopt;
  SpecEmbeddedContent c;
  c.mediaType = meta->mediaType.value_or("");
  c.schema = meta->schema.value_or("");
  c.shape = meta->shape.value_or("value");
  if (c.shape.empty())
    c.shape = "value";
  c.itemKey = meta->itemKey.value_or("");
  return c;
}

std::vector<SpecEmbeddedFinding>
checkEmbeddedStored(const std::string& text, const SpecEmbeddedContent& content,
                    const SpecSchemaResolver& resolver,
                    const std::string& sectionId) {
  if (trimWs(text).empty())
    return {SpecEmbeddedFinding{kSpecEmbeddedMissing,
                                "the member holds no value", std::nullopt}};
  if (isEmbeddedRenditionText(text)) {
    std::vector<std::string> lines;
    std::size_t from = 0;
    for (;;) {
      std::size_t nl = text.find('\n', from);
      lines.push_back(text.substr(
          from, nl == std::string::npos ? std::string::npos : nl - from));
      if (nl == std::string::npos)
        break;
      from = nl + 1;
    }
    SpecEmbeddedBlock block = findEmbeddedYamlBlock(lines);
    if (!block.ok())
      return {SpecEmbeddedFinding{kSpecEmbeddedMissing, block.problem,
                                  std::nullopt}};
    return checkEmbeddedYaml(block.content, content, resolver, sectionId,
                             block.contentLine);
  }
  return checkEmbeddedYaml(text, content, resolver, sectionId, 1);
}

} // namespace som
