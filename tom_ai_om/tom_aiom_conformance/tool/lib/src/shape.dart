/// Free text replaced by text of the same shape: every letter by a letter of
/// the same case, every digit by a digit; spaces, line breaks, punctuation,
/// Markdown and quotes kept, so the length (in characters) and the layout
/// stay. Deterministic: the replacement is seeded by the text itself.
library;

const _lower = 'abcdefghijklmnopqrstuvwxyz';
const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _digits = '0123456789';

final _isLower = RegExp(r'\p{Ll}', unicode: true);
final _isUpper = RegExp(r'\p{Lu}|\p{Lt}', unicode: true);
final _isOtherLetter = RegExp(r'\p{Lo}|\p{Lm}', unicode: true);
final _isDigit = RegExp(r'\p{Nd}', unicode: true);

/// The 32-bit FNV-1a hash of [text]'s UTF-16 code units.
int fnv1a(String text) {
  var h = 0x811c9dc5;
  for (final c in text.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// A small deterministic generator (xorshift32), the same in every run.
class _Stream {
  _Stream(int seed) : _s = seed == 0 ? 0x9e3779b9 : seed;
  int _s;

  int next(int bound) {
    _s ^= (_s << 13) & 0xffffffff;
    _s ^= _s >> 17;
    _s ^= (_s << 5) & 0xffffffff;
    return _s % bound;
  }
}

/// [text] with its letters and digits replaced (see the library comment).
/// With [doubleQuoted], a backslash escape stays as written: the character
/// after `\` and, for `\x`, `\u` and `\U`, its hex digits.
String shapeText(String text, {bool doubleQuoted = false}) {
  final stream = _Stream(fnv1a(text));
  final out = StringBuffer();
  final chars = text.runes.toList();
  for (var i = 0; i < chars.length; i++) {
    final c = String.fromCharCode(chars[i]);
    if (doubleQuoted && c == r'\' && i + 1 < chars.length) {
      final next = String.fromCharCode(chars[i + 1]);
      final hex = switch (next) {
        'x' => 2,
        'u' => 4,
        'U' => 8,
        _ => 0,
      };
      final end = (i + 2 + hex).clamp(0, chars.length);
      out.write(String.fromCharCodes(chars.sublist(i, end)));
      i = end - 1;
      continue;
    }
    out.write(_replace(c, stream));
  }
  return out.toString();
}

String _replace(String c, _Stream stream) {
  if (_isLower.hasMatch(c)) return _lower[stream.next(26)];
  if (_isUpper.hasMatch(c)) return _upper[stream.next(26)];
  if (_isOtherLetter.hasMatch(c)) return _lower[stream.next(26)];
  if (_isDigit.hasMatch(c)) return _digits[stream.next(10)];
  return c;
}
