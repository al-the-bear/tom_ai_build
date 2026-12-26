/// The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside
/// a value*).
///
/// [specNormalizeValueMarkdown] writes a value's Markdown in the form the
/// workspace's Markdown lint accepts, without changing what it says: compact
/// tables, `*` emphasis, same-document references as `[ID]`, bold lines as
/// lead-ins, `{name}` placeholders, autolinked URLs, single blank lines and
/// two-space list nesting. Fenced code, code spans, blockquotes (which hold
/// the review notation's comment, question and conflict blocks), the inline
/// review marks and their tokens, the reading notation's fences, attributes
/// and citation shapes, and the divs the codec writes (`refs`, `records`,
/// `rejected`) pass through as written. The result is a
/// fixed point: normalizing it again changes nothing.
library;

import 'spec_document.dart';
import 'spec_embedded.dart';
import 'spec_markdown_table.dart';
import 'spec_model.dart';
import 'spec_reflection.dart';

/// [text] in the canonical form of value Markdown (SOM §11.3).
///
/// ```dart
/// specNormalizeValueMarkdown('_Extrapolated — see x_notes.md._');
/// // '*Extrapolated — see x_notes.md.*'
/// ```
String specNormalizeValueMarkdown(String text) {
  final lines = text.split('\n');
  final kinds = _classify(lines);
  final inline = _normalizeInline(lines, kinds);
  return _normalizeBlocks(inline.$1, inline.$2).join('\n');
}

/// Whether the value at [path] (a form's [field], when given) holds Markdown
/// the canonical form applies to (SOM §11.3, *Markdown inside a value*): the
/// text of a content leaf, a section's own body or a form's preamble, unless
/// it is an embedded member (rule 7); or a form field of type `String` that
/// is no `code`, `url`, enum or reference field. A headline (the reserved field
/// `@headline`), a typed scalar, an enum value, a scalar list item and a path
/// [reflection] does not resolve are not.
bool specValueIsMarkdown(
  SpecReflection reflection,
  String path, [
  String? field,
]) {
  if (field == '@headline') return false;
  final r = reflection.resolve(path);
  if (r == null) return false;
  if (field == null) {
    return r.kind != SpecNodeKind.scalar &&
        r.kind != SpecNodeKind.enumValue &&
        r.kind != SpecNodeKind.listItemScalar &&
        SpecEmbeddedContent.ofField(r.field) == null;
  }
  if (r.kind != SpecNodeKind.form) return false;
  for (final f in r.field?.formFields ?? const <FormFieldSpec>[]) {
    if (f.name != field) continue;
    return !f.code &&
        !f.url &&
        f.enumValues.isEmpty &&
        f.refersTo.isEmpty &&
        f.type.replaceAll('?', '') == 'String';
  }
  return false;
}

/// Whether the value at [path] / [field] is a URL field (`Field.url`): stored
/// bare and never normalized as Markdown (SOM §11.3); [specUrlAutolink] writes
/// it, [specNormalizeUrlValue] reads it.
bool specValueIsUrl(SpecReflection reflection, String path, String field) {
  final r = reflection.resolve(path);
  if (r == null || r.kind != SpecNodeKind.form) return false;
  for (final f in r.field?.formFields ?? const <FormFieldSpec>[]) {
    if (f.name == field) return f.url;
  }
  return false;
}

/// One absolute URL (`http`, `https`, `ftp`) and nothing else.
final RegExp _oneUrl = RegExp(r'^(?:https?|ftp)://[^\s<>`…{}]+$');

/// One absolute URL as an autolink.
final RegExp _oneAutolink = RegExp(r'^<((?:https?|ftp)://[^\s<>`]+)>$');

/// A URL field's value as a rendition writes it (SOM §11.4): a value that is
/// one absolute URL as the autolink `<url>`, any other value as it is.
String specUrlAutolink(String value) =>
    _oneUrl.hasMatch(value) ? '<$value>' : value;

/// A URL field's value in its stored form (SOM §11.3): an autolink `<url>`
/// that is the whole value is read as the bare URL; any other value stays as
/// it is. A fixed point, and the inverse of [specUrlAutolink].
String specNormalizeUrlValue(String value) {
  final m = _oneAutolink.firstMatch(value.trim());
  return m == null ? value : m.group(1)!;
}

/// The canonical form of the value at [path] / [field]: a Markdown value
/// ([specValueIsMarkdown]) normalized, a URL field's value
/// ([specValueIsUrl]) in its stored form, any other value as it is.
String specCanonicalValue(
  SpecReflection reflection,
  String path,
  String? field,
  String value,
) {
  if (specValueIsMarkdown(reflection, path, field)) {
    return specNormalizeValueMarkdown(value);
  }
  if (field != null && specValueIsUrl(reflection, path, field)) {
    return specNormalizeUrlValue(value);
  }
  return value;
}

/// A copy of [doc] with every Markdown value ([specValueIsMarkdown]) in its
/// canonical form and every URL field's value ([specValueIsUrl]) in its
/// stored form: what reading the document's rendition stages (SOM §11.7),
/// so `parse(render(doc))` equals it.
SpecDocument specCanonicalValues(SpecModel model, SpecDocument doc) {
  final out = SpecDocument()..loadJson(doc.toJson());
  final reflection = SpecReflection(model);
  for (final path in out.contentPaths.toList()) {
    if (!specValueIsMarkdown(reflection, path)) continue;
    final v = out.content(path) ?? '';
    final c = specNormalizeValueMarkdown(v);
    if (c != v) out.setContent(path, c);
  }
  for (final path in out.formPaths.toList()) {
    for (final field in out.formFieldNames(path).toList()) {
      final v = out.formField(path, field) ?? '';
      final c = specCanonicalValue(reflection, path, field, v);
      if (c != v) out.setFormField(path, field, c);
    }
  }
  return out;
}

/// [markdown] (a rendition) with every bare same-document reference `[ID]`
/// in its prose written as a link to the heading's anchor (SOM §11.3,
/// *Markdown inside a value*): `[ID](#ID)`, or `[ID](#A/B/ID)` for the one
/// qualified anchor ending in `/ID`; [anchorOf] answers the anchor, null for
/// none, and the reference then stays `[ID]`. What the normalizer never
/// touches is left as written, so the parser's normalization reads every
/// link written here back as `[ID]`.
String specLinkValueReferences(
  String markdown,
  String? Function(String id) anchorOf,
) {
  final lines = markdown.split('\n');
  final kinds = _classify(lines);
  final out = <String>[];
  var i = 0;
  while (i < lines.length) {
    if (kinds[i] != _Line.prose) {
      out.add(lines[i++]);
      continue;
    }
    var j = i;
    while (j < lines.length && kinds[j] == _Line.prose) {
      j++;
    }
    final text = lines.sublist(i, j).join('\n');
    out.add(text.contains('[') ? _linkReferences(text, anchorOf) : text);
    i = j;
  }
  return out.join('\n');
}

/// A bare reference: `[ID]` not followed by a link destination, a second
/// bracket, span attributes or a definition's colon, and no image.
final _bareReference = RegExp(
  r'(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\](?![(\[{:])',
);

String _linkReferences(String text, String? Function(String id) anchorOf) {
  final m = _maskLiterals(text);
  final s = m.$1.replaceAllMapped(_bareReference, (x) {
    final id = x.group(1)!;
    final anchor = anchorOf(id);
    return anchor == null ? x.group(0)! : '[$id](#$anchor)';
  });
  return m.$2.restore(s);
}

/// [text] with what the normalizer never touches inline masked: code spans,
/// escapes, review marks and tokens, citation shapes, span attributes,
/// link destinations, autolinks and allowed HTML.
(String, _Masks) _maskLiterals(String text) {
  final m = _Masks();
  var s = _maskCodeSpans(text, m);
  s = m.maskAll(s, _escape);
  for (final re in _reviewMarks) {
    s = m.maskAll(s, re);
  }
  s = m.maskAll(s, _citation);
  s = m.maskAll(s, _spanAttributes);
  s = m.maskAll(s, _linkDestination);
  s = m.maskAll(s, _autolink);
  s = m.maskAll(s, _allowedHtml);
  return (s, m);
}

/// What a line of a value is, for the normalizer.
enum _Line {
  /// Text the normalizer writes canonically.
  prose,

  /// A fence line or a line inside fenced code: kept as written.
  code,

  /// A blockquote line: kept as written.
  quote,

  /// A reading-notation div fence (`:::`): kept as written.
  div,
}

final _fenceOpen = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
final _divFence = RegExp(r'^ {0,3}:{3,}');
final _quoteLine = RegExp(r'^ {0,3}>');

/// The opening fence of a div the codec writes itself (SOM §11.3 rule 6):
/// the list bodies `refs` and `records` and an import's `rejected` blocks.
final _codecDivOpen = RegExp(
  r'^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|'
  r'(?:refs|records|rejected))\s*$',
);
final _divClose = RegExp(r'^ {0,3}:{3,}\s*$');

List<_Line> _classify(List<String> lines) {
  final kinds = <_Line>[];
  String? fence;
  // Inside a div the codec writes (its fences included): kept as written,
  // the depth of the divs open in it.
  var codecDiv = 0;
  for (final line in lines) {
    if (codecDiv > 0) {
      kinds.add(_Line.div);
      if (_divClose.hasMatch(line)) {
        codecDiv--;
      } else if (_divFence.hasMatch(line)) {
        codecDiv++;
      }
      continue;
    }
    if (fence == null && _codecDivOpen.hasMatch(line)) {
      kinds.add(_Line.div);
      codecDiv = 1;
      continue;
    }
    if (fence != null) {
      kinds.add(_Line.code);
      final close = RegExp(r'^ {0,3}(`{3,}|~{3,})\s*$').firstMatch(line);
      if (close != null &&
          close.group(1)![0] == fence[0] &&
          close.group(1)!.length >= fence.length) {
        fence = null;
      }
      continue;
    }
    final open = _fenceOpen.firstMatch(line);
    if (open != null &&
        !(open.group(1)![0] == '`' && open.group(2)!.contains('`'))) {
      fence = open.group(1);
      kinds.add(_Line.code);
    } else if (_quoteLine.hasMatch(line)) {
      kinds.add(_Line.quote);
    } else if (_divFence.hasMatch(line)) {
      kinds.add(_Line.div);
    } else {
      kinds.add(_Line.prose);
    }
  }
  return kinds;
}

// ---------------------------------------------------------------------------
// Inline: each run of prose lines, its literal parts masked.
// ---------------------------------------------------------------------------

/// A masked part: `\uE000<n>\uE001`.
final _placeholder = RegExp('\uE000(\\d+)\uE001');

class _Masks {
  final parts = <String>[];

  String mask(String s) {
    parts.add(s);
    return '\uE000${parts.length - 1}\uE001';
  }

  String maskAll(String s, RegExp re) =>
      s.replaceAllMapped(re, (m) => mask(m.group(0)!));

  String restore(String s) {
    var out = s;
    while (_placeholder.hasMatch(out)) {
      out = out.replaceAllMapped(
        _placeholder,
        (m) => parts[int.parse(m.group(1)!)],
      );
    }
    return out;
  }
}

final _escape = RegExp(r'\\[!-/:-@\[-`{-~]');
final _reviewMarks = [
  RegExp(r'\{\+\+[\s\S]*?\+\+\}'),
  RegExp(r'\{--[\s\S]*?--\}'),
  RegExp(r'\{~~[\s\S]*?~~\}'),
  RegExp(r'\{==[\s\S]*?==\}'),
  RegExp(r'\{>>[\s\S]*?<<\}'),
  RegExp(r'\{[@#][^}\n]*\}'),
];
final _citation = RegExp(r'\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)');
final _spanAttributes = RegExp(r'\]\{[^}\n]*\}');
final _sameDocumentLink = RegExp(r'\[([^\[\]\n]+)\]\(#([^()\s]+)\)');
final _linkDestination = RegExp(r'\]\([^)\n]*\)');
final _autolink = RegExp(
  r'<(?:[A-Za-z][A-Za-z0-9+.\-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>',
);
final _allowedHtml = RegExp(
  r'<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:\s[^<>]*)?/?>',
  caseSensitive: false,
);
final _placeholderTag = RegExp(
  r'(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.\-]*(?: [A-Za-z0-9_.\-]+)*)>',
  unicode: true,
);

/// The marks of a schematic URL: an ellipsis or a `{placeholder}`.
final _schematicUrl = RegExp(r'[…{}]');
final _bareUrl = RegExp(
  r'(?<![\w/:.@\-])(?:https?|ftp)://[^\s<>\uE000\uE001]+',
);
final _strong = RegExp(
  r'(?<![\p{L}\p{N}_])__(?![\s_])([^\n]*?[^\s_])__(?![\p{L}\p{N}_])',
  unicode: true,
);
final _emphasis = RegExp(
  r'(?<![\p{L}\p{N}_])_(?![\s_])([^\n]*?[^\s_])_(?![\p{L}\p{N}_])',
  unicode: true,
);

(List<String>, List<_Line>) _normalizeInline(
  List<String> lines,
  List<_Line> kinds,
) {
  final out = <String>[];
  var i = 0;
  while (i < lines.length) {
    if (kinds[i] != _Line.prose) {
      out.add(lines[i++]);
      continue;
    }
    var j = i;
    while (j < lines.length && kinds[j] == _Line.prose) {
      j++;
    }
    out.addAll(_inline(lines.sublist(i, j).join('\n')).split('\n'));
    i = j;
  }
  return (out, kinds);
}

String _inline(String text) {
  final m = _Masks();
  var s = _maskCodeSpans(text, m);
  s = m.maskAll(s, _escape);
  for (final re in _reviewMarks) {
    s = m.maskAll(s, re);
  }
  s = m.maskAll(s, _citation);
  s = m.maskAll(s, _spanAttributes);
  // A reference to a section of this document is its id in brackets.
  s = s.replaceAllMapped(_sameDocumentLink, (x) {
    final id = x.group(1)!, anchor = x.group(2)!;
    return anchor.split('/').last == id ? '[$id]' : x.group(0)!;
  });
  s = m.maskAll(s, _linkDestination);
  s = m.maskAll(s, _autolink);
  s = m.maskAll(s, _allowedHtml);
  s = s.replaceAllMapped(_placeholderTag, (x) => '{${x.group(1)}}');
  s = s.replaceAllMapped(_bareUrl, (x) {
    final (url, rest) = _trimUrl(x.group(0)!);
    // A schematic URL (`https://…/t/{slug}`) names no address: an autolink
    // would link to nothing, so it is left for the author (a code span).
    if (_schematicUrl.hasMatch(url)) return x.group(0)!;
    return '${m.mask('<$url>')}$rest';
  });
  s = s.replaceAllMapped(
    _strong,
    (x) => x.group(1)!.contains('*') ? x.group(0)! : '**${x.group(1)}**',
  );
  s = s.replaceAllMapped(
    _emphasis,
    (x) => x.group(1)!.contains('*') ? x.group(0)! : '*${x.group(1)}*',
  );
  return m.restore(s);
}

/// Masks every code span (CommonMark: a backtick run closed by the next run
/// of the same length); an unclosed run and an escaped backtick stay text.
String _maskCodeSpans(String s, _Masks m) {
  final b = StringBuffer();
  var i = 0;
  while (i < s.length) {
    // A backslash escape outside a code span: an escaped backtick opens none.
    if (s[i] == r'\' && i + 1 < s.length) {
      b.write(s.substring(i, i + 2));
      i += 2;
      continue;
    }
    if (s[i] != '`') {
      b.write(s[i++]);
      continue;
    }
    var n = i;
    while (n < s.length && s[n] == '`') {
      n++;
    }
    final run = n - i;
    var k = n, close = -1;
    while (k < s.length) {
      if (s[k] != '`') {
        k++;
        continue;
      }
      var e = k;
      while (e < s.length && s[e] == '`') {
        e++;
      }
      if (e - k == run) {
        close = e;
        break;
      }
      k = e;
    }
    if (close < 0) {
      b.write(s.substring(i, n));
      i = n;
    } else {
      b.write(m.mask(s.substring(i, close)));
      i = close;
    }
  }
  return b.toString();
}

/// A bare URL without the punctuation that ends its sentence (GFM's
/// autolink rule): trailing `.,:;!?'"*_` and a `)` the URL does not open.
(String, String) _trimUrl(String url) {
  var end = url.length;
  while (end > 0) {
    final c = url[end - 1];
    if ('.,:;!?\'"*_'.contains(c)) {
      end--;
    } else if (c == ')' &&
        ')'.allMatches(url.substring(0, end)).length >
            '('.allMatches(url.substring(0, end)).length) {
      end--;
    } else {
      break;
    }
  }
  return (url.substring(0, end), url.substring(end));
}

// ---------------------------------------------------------------------------
// Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
// ---------------------------------------------------------------------------

final _delimiterRow = RegExp(
  r'^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$',
);
final _boldLine = RegExp(r'^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$');
final _listItem = RegExp(r'^( *)([-*+]|\d{1,9}[.)])( +|$)');
final _bulletItem = RegExp(r'^( *)[-*+] +\S');

List<String> _normalizeBlocks(List<String> lines, List<_Line> kinds) {
  var ls = [for (var i = 0; i < lines.length; i++) (lines[i], kinds[i])];
  ls = _tables(ls);
  ls = _leadIns(ls);
  ls = _lists(ls);
  return _blankLines(ls);
}

bool _isBlank((String, _Line) l) => l.$2 == _Line.prose && l.$1.trim().isEmpty;

/// Splits a table row on its unescaped pipes, the outer ones dropped.
List<String> _cells(String row) {
  var r = row.trim();
  if (r.startsWith('|')) r = r.substring(1);
  if (r.endsWith('|') && !r.endsWith(r'\|')) {
    r = r.substring(0, r.length - 1);
  }
  final cells = <String>[];
  final b = StringBuffer();
  for (var i = 0; i < r.length; i++) {
    if (r[i] == r'\' && i + 1 < r.length) {
      b
        ..write(r[i])
        ..write(r[i + 1]);
      i++;
    } else if (r[i] == '|') {
      cells.add(b.toString().trim());
      b.clear();
    } else {
      b.write(r[i]);
    }
  }
  cells.add(b.toString().trim());
  return cells;
}

String _delimiterCell(String c) {
  final left = c.startsWith(':'), right = c.endsWith(':');
  return '${left ? ':' : ''}---${right ? ':' : ''}';
}

bool _hasPipe(String s) => RegExp(r'(?<!\\)\|').hasMatch(s);

List<(String, _Line)> _tables(List<(String, _Line)> ls) {
  final out = <(String, _Line)>[];
  var i = 0;
  while (i < ls.length) {
    final (line, kind) = ls[i];
    final isTable =
        kind == _Line.prose &&
        _hasPipe(line) &&
        i + 1 < ls.length &&
        ls[i + 1].$2 == _Line.prose &&
        _hasPipe(ls[i + 1].$1) &&
        _delimiterRow.hasMatch(ls[i + 1].$1) &&
        _cells(line).length == _cells(ls[i + 1].$1).length;
    if (!isTable) {
      out.add(ls[i++]);
      continue;
    }
    if (out.isNotEmpty && !_isBlank(out.last)) out.add(('', _Line.prose));
    out
      ..add((specMarkdownTableRow(_cells(line)), _Line.prose))
      ..add((
        specMarkdownTableRow(_cells(ls[i + 1].$1).map(_delimiterCell).toList()),
        _Line.prose,
      ));
    var j = i + 2;
    while (j < ls.length &&
        ls[j].$2 == _Line.prose &&
        ls[j].$1.trim().isNotEmpty &&
        _hasPipe(ls[j].$1)) {
      out.add((specMarkdownTableRow(_cells(ls[j].$1)), _Line.prose));
      j++;
    }
    if (j < ls.length && !_isBlank(ls[j])) out.add(('', _Line.prose));
    i = j;
  }
  return out;
}

/// Whether [l] can follow a bold line as the paragraph it heads.
bool _isParagraphLine((String, _Line) l) =>
    l.$2 == _Line.prose &&
    l.$1.trim().isNotEmpty &&
    !l.$1.startsWith(' ') &&
    !l.$1.startsWith('**') &&
    !l.$1.startsWith('|') &&
    !l.$1.startsWith(r'\#') &&
    !l.$1.startsWith('<') &&
    !_listItem.hasMatch(l.$1);

List<(String, _Line)> _leadIns(List<(String, _Line)> ls) {
  final out = <(String, _Line)>[];
  var i = 0;
  while (i < ls.length) {
    final (line, kind) = ls[i];
    final bold = kind == _Line.prose ? _boldLine.firstMatch(line) : null;
    final startsBlock = out.isEmpty || _isBlank(out.last);
    if (bold != null && startsBlock) {
      var j = i + 1;
      if (j < ls.length && _isBlank(ls[j])) j++;
      if (j < ls.length && _isParagraphLine(ls[j])) {
        final label = bold.group(1)!;
        final stop = '.:!?'.contains(label[label.length - 1]) ? '' : '.';
        out.add(('**$label$stop** ${ls[j].$1}', _Line.prose));
        i = j + 1;
        continue;
      }
    }
    out.add(ls[i++]);
  }
  return out;
}

/// Bullet lists nested by three or four spaces are written with two-space
/// nesting, where that keeps the structure: every line of the list a bullet
/// item, every indent a multiple of the unit, no level skipped.
List<(String, _Line)> _lists(List<(String, _Line)> ls) {
  final out = [...ls];
  var i = 0;
  while (i < out.length) {
    if (out[i].$2 != _Line.prose || !_bulletItem.hasMatch(out[i].$1)) {
      i++;
      continue;
    }
    var j = i;
    while (j < out.length &&
        out[j].$2 == _Line.prose &&
        out[j].$1.trim().isNotEmpty) {
      j++;
    }
    final block = out.sublist(i, j);
    final indents = <int>[];
    var safe = true;
    for (final (line, _) in block) {
      final m = _bulletItem.firstMatch(line);
      if (m == null) {
        safe = false;
        break;
      }
      indents.add(m.group(1)!.length);
    }
    final nonZero = indents.where((n) => n > 0);
    final unit = nonZero.isEmpty ? 0 : nonZero.reduce((a, b) => a < b ? a : b);
    // Four spaces under a two-column bullet still nest; more would read as
    // indented code, so only a unit of three or four is rewritten.
    if (safe && unit > 2 && unit <= 4 && indents.first == 0) {
      var level = 0;
      for (final n in indents) {
        if (n % unit != 0 || n ~/ unit > level + 1) safe = false;
        level = n ~/ unit;
      }
      if (safe) {
        for (var k = 0; k < block.length; k++) {
          final level = indents[k] ~/ unit;
          out[i + k] = (
            '${'  ' * level}${block[k].$1.substring(indents[k])}',
            _Line.prose,
          );
        }
      }
    }
    i = j;
  }
  return out;
}

/// Single blank lines, none at the start or the end; a prose line of white
/// space alone is blank.
List<String> _blankLines(List<(String, _Line)> ls) {
  final out = <String>[];
  var blank = false;
  for (final l in ls) {
    if (_isBlank(l)) {
      blank = out.isNotEmpty;
      continue;
    }
    if (blank) out.add('');
    blank = false;
    out.add(l.$1);
  }
  return out;
}

/// The section ids the prose of a stored value names, for the instance tier's
/// prose-reference check (`danglingProseReference`, SOM §9) and the document
/// set's (`crossProseReferenceDangling`). Read from the prose lines only, with
/// what the normalizer never touches masked: fenced code, blockquotes, code
/// spans, review marks, citations and divs the codec writes name nothing.
class SpecProseReferences {
  /// The three kinds of id, each in the order the value names them.
  const SpecProseReferences(this.sameDocument, this.bare, this.links);

  /// The ids of bare references `[ID]`: a section of the same document.
  final List<String> sameDocument;

  /// Section-id shaped words written without brackets (`INEN-INTE-UC-12`):
  /// upper-case segments joined by hyphens, two segments at least.
  final List<String> bare;

  /// The links into another document, `[ID](<file>#<anchor>)`: (id, file).
  final List<(String, String)> links;
}

/// The section ids [value]'s prose names (see [SpecProseReferences]).
SpecProseReferences specProseReferences(String value) {
  final same = <String>[];
  final bare = <String>[];
  final links = <(String, String)>[];
  final lines = value.split('\n');
  final kinds = _classify(lines);
  var i = 0;
  while (i < lines.length) {
    if (kinds[i] != _Line.prose) {
      i++;
      continue;
    }
    var j = i;
    while (j < lines.length && kinds[j] == _Line.prose) {
      j++;
    }
    final m = _maskLiterals(lines.sublist(i, j).join('\n'));
    final s = m.$1;
    for (final x in _bareReference.allMatches(s)) {
      same.add(x.group(1)!);
    }
    for (final x in _maskedLink.allMatches(s)) {
      final dest = m.$2.parts[int.parse(x.group(2)!)];
      // `](<file>#<anchor>)`: a file before the hash names another document.
      final d = RegExp(r'^\]\(([^#()\s]+)#([^()\s]+)\)$').firstMatch(dest);
      if (d != null) links.add((x.group(1)!, d.group(1)!));
    }
    for (final x in _bareSectionId.allMatches(s)) {
      bare.add(x.group(1)!);
    }
    i = j;
  }
  return SpecProseReferences(same, bare, links);
}

/// A link whose destination [_maskLiterals] masked: `[text` and the mask.
final _maskedLink = RegExp('\\[([A-Za-z0-9][A-Za-z0-9_.\\-]*)(\\d+)');

/// A section-id shaped word outside brackets: upper-case letters and digits
/// in two segments at least, joined by single hyphens. A word after a `:` is
/// qualified (`1.0.2:CHI-ITEM-7`, another release's item) and not read.
final _bareSectionId = RegExp(
  r'(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])',
);

/// The code spans of [value]'s prose lines, their contents without the
/// backticks and trimmed, in order (`tomspecs :spec-text-references`): the
/// identifiers a text writes as code. Fenced code, blockquotes and the divs
/// the codec writes are not read.
List<String> specProseCodeSpans(String value) {
  final out = <String>[];
  final lines = value.split('\n');
  final kinds = _classify(lines);
  var i = 0;
  while (i < lines.length) {
    if (kinds[i] != _Line.prose) {
      i++;
      continue;
    }
    var j = i;
    while (j < lines.length && kinds[j] == _Line.prose) {
      j++;
    }
    final m = _Masks();
    _maskCodeSpans(lines.sublist(i, j).join('\n'), m);
    for (final part in m.parts) {
      if (!part.startsWith('`')) continue;
      final body = part.replaceAll(RegExp(r'^`+|`+$'), '').trim();
      if (body.isNotEmpty) out.add(body);
    }
    i = j;
  }
  return out;
}
