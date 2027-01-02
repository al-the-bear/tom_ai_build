// Generates the bundled JSON Schemas of the embedded sections (SOM §11.3
// rule 7) into the runtimes, from ONE source: the published files of the
// public `tom_binaries` repository, `schemas/<id>/<version>/<id>.schema.json`.
//
// Writes, each holding every schema's text verbatim, keyed by its `$id`:
//
//   * tom_som_dart_runtime/lib/src/spec_bundled_schemas.g.dart
//   * tom_som_typescript_runtime/src/spec_bundled_schemas.ts
//   * tom_som_javascript_runtime/tom_som_runtime/spec_bundled_schemas.js
//   * tom_som_python_runtime/tom_som_runtime/spec_bundled_schemas.py
//   * tom_som_java_runtime/src/tom_som_runtime/SpecBundledSchemas.java
//   * tom_som_cpp_runtime/src/spec_bundled_schemas.cpp
//   * tom_som_c_runtime/src/spec_bundled_schemas.c
//   * tom_som_go_runtime/spec_bundled_schemas.go
//   * tom_som_rust_runtime/src/spec_bundled_schemas.rs
//
// The runtimes of the other languages carry their own copies (each its
// runtime's literal form); a new schema version is bundled there as well.
//
// The Dart runtime's `test/spec_bundled_schemas_test.dart` checks each bundled
// text byte for byte against the published file.
//
// Run (from tom_som_conformance):
//   dart run tool/bundle_embedded_schemas.dart [schemas-dir]
// schemas-dir defaults to ../../../tom_binaries/schemas (the tom_binaries
// clone beside tom_ai in the agent container).
// Exit: 0 written, 2 a published file is missing or names another `$id`.
import 'dart:convert';
import 'dart:io';

/// The schemas the runtimes bundle, as (id, version): the dependency changes
/// of a release (`DEPCH`) and the todo schemas it references.
const List<(String, String)> _bundled = [
  ('change-report', '1.0'),
  ('change-report', '1.1'),
  ('dependency-change', '1.0'),
  ('dependency-change', '1.1'),
  ('dependency-change', '1.2'),
  ('dependency-change', '1.3'),
  ('dependency-change', '1.4'),
  ('dependency-change', '1.5'),
  ('todo', '1.0'),
  ('todo', '1.1'),
  ('todo', '1.2'),
  ('todo', '1.3'),
  ('todo', '1.4'),
  ('todo', '1.5'),
];

/// The `$id` prefix of every published schema.
const _idBase =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas';

void main(List<String> args) {
  exit(_run(args));
}

int _run(List<String> args) {
  final here = File.fromUri(Platform.script).parent.parent.path;
  final schemasDir = args.isNotEmpty
      ? args.first
      : '$here/../../../tom_binaries/schemas';
  final texts = <String, String>{};
  for (final (id, version) in _bundled) {
    final file = File('$schemasDir/$id/$version/$id.schema.json');
    if (!file.existsSync()) {
      stderr.writeln('bundle_embedded_schemas: missing ${file.path}');
      return 2;
    }
    final text = file.readAsStringSync();
    final expected = '$_idBase/$id/$version/$id.schema.json';
    final decoded = jsonDecode(text);
    if (decoded is! Map || decoded[r'$id'] != expected) {
      stderr.writeln(
        'bundle_embedded_schemas: ${file.path} does not declare '
        '\$id $expected',
      );
      return 2;
    }
    texts[expected] = text;
  }
  final dart = File(
    '$here/../tom_som_dart_runtime/lib/src/spec_bundled_schemas.g.dart',
  );
  final ts = File(
    '$here/../tom_som_typescript_runtime/src/spec_bundled_schemas.ts',
  );
  final js = File(
    '$here/../tom_som_javascript_runtime/tom_som_runtime/'
    'spec_bundled_schemas.js',
  );
  final py = File(
    '$here/../tom_som_python_runtime/tom_som_runtime/spec_bundled_schemas.py',
  );
  final java = File(
    '$here/../tom_som_java_runtime/src/tom_som_runtime/'
    'SpecBundledSchemas.java',
  );
  final cpp = File('$here/../tom_som_cpp_runtime/src/spec_bundled_schemas.cpp');
  final c = File('$here/../tom_som_c_runtime/src/spec_bundled_schemas.c');
  final go = File('$here/../tom_som_go_runtime/spec_bundled_schemas.go');
  final rust = File(
    '$here/../tom_som_rust_runtime/src/spec_bundled_schemas.rs',
  );
  dart.writeAsStringSync(_dartSource(texts));
  java.writeAsStringSync(_javaSource(texts));
  cpp.writeAsStringSync(_cppSource(texts));
  c.writeAsStringSync(_cSource(texts));
  go.writeAsStringSync(_goSource(texts));
  rust.writeAsStringSync(_rustSource(texts));
  ts.writeAsStringSync(_tsSource(texts));
  js.writeAsStringSync(_jsSource(texts));
  py.writeAsStringSync(_pySource(texts));
  stdout.writeln(
    'bundle_embedded_schemas: ${texts.length} schema(s) written to '
    '${dart.path}, ${ts.path}, ${js.path}, ${py.path}, ${java.path}, '
    '${cpp.path}, ${c.path}, ${go.path} and ${rust.path}',
  );
  return 0;
}

/// The lines of [text], each with its line break, so the concatenation of the
/// literals is the text byte for byte.
List<String> _pieces(String text) {
  final pieces = <String>[];
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0a) {
      pieces.add(text.substring(start, i + 1));
      start = i + 1;
    }
  }
  if (start < text.length) pieces.add(text.substring(start));
  return pieces;
}

String _dartSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln('/// The JSON Schemas bundled with the runtime, by `\$id`: the')
    ..writeln(
      '/// text of each published file, byte for byte (SOM §11.3 rule 7).',
    )
    ..writeln('const Map<String, String> specBundledJsonSchemas = {');
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('  ${_dartLiteral(id)}:');
    final pieces = _pieces(text);
    for (var i = 0; i < pieces.length; i++) {
      b.writeln(
        '      ${_dartLiteral(pieces[i])}${i == pieces.length - 1 ? ',' : ''}',
      );
    }
  }
  b.writeln('};');
  return b.toString();
}

String _tsSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln('/**')
    ..writeln(' * The JSON Schemas bundled with the runtime, by `\$id`: the')
    ..writeln(
      ' * text of each published file, byte for byte (SOM §11.3 rule 7).',
    )
    ..writeln(' */')
    ..writeln(
      'export const specBundledJsonSchemas: Readonly<Record<string, string>> '
      '= {',
    );
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('  ${jsonEncode(id)}:');
    final pieces = _pieces(text);
    for (var i = 0; i < pieces.length; i++) {
      b.writeln(
        '    ${jsonEncode(pieces[i])}${i == pieces.length - 1 ? ',' : ' +'}',
      );
    }
  }
  b.writeln('};');
  return b.toString();
}

String _jsSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln("'use strict';")
    ..writeln()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln('/**')
    ..writeln(' * The JSON Schemas bundled with the runtime, by `\$id`: the')
    ..writeln(
      ' * text of each published file, byte for byte (SOM §11.3 rule 7).',
    )
    ..writeln(' */')
    ..writeln('const specBundledJsonSchemas = Object.freeze({');
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('  ${jsonEncode(id)}:');
    final pieces = _pieces(text);
    for (var i = 0; i < pieces.length; i++) {
      b.writeln(
        '    ${jsonEncode(pieces[i])}${i == pieces.length - 1 ? ',' : ' +'}',
      );
    }
  }
  b
    ..writeln('});')
    ..writeln()
    ..writeln('module.exports = { specBundledJsonSchemas };');
  return b.toString();
}

String _pySource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '"""The JSON Schemas bundled with the runtime, by ``\$id``: the text of each',
    )
    ..writeln('published file, byte for byte (SOM §11.3 rule 7).')
    ..writeln()
    ..writeln(
      'GENERATED by ``tom_som_conformance/tool/bundle_embedded_schemas.dart`` '
      'from',
    )
    ..writeln(
      '``tom_binaries/schemas/<id>/<version>/<id>.schema.json``. Do not edit '
      'by hand:',
    )
    ..writeln('change the published schema and run the generator.')
    ..writeln('"""')
    ..writeln()
    ..writeln('SPEC_BUNDLED_JSON_SCHEMAS: dict[str, str] = {');
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('    ${jsonEncode(id)}: (');
    for (final piece in _pieces(text)) {
      b.writeln('        ${jsonEncode(piece)}');
    }
    b.writeln('    ),');
  }
  b.writeln('}');
  return b.toString();
}

String _javaSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln('package tom_som_runtime;')
    ..writeln()
    ..writeln('import java.util.Collections;')
    ..writeln('import java.util.LinkedHashMap;')
    ..writeln('import java.util.Map;')
    ..writeln()
    ..writeln('/**')
    ..writeln(
      ' * The JSON Schemas bundled with the runtime, by {@code \$id}: the '
      'text of each',
    )
    ..writeln(
      ' * published file, byte for byte (SOM §11.3 rule 7) — the copies of '
      'the Dart',
    )
    ..writeln(
      ' * {@code specBundledJsonSchemas}. Each text is one method joining its '
      'lines, so',
    )
    ..writeln(' * no class-file constant exceeds its size limit.')
    ..writeln(' */')
    ..writeln('public final class SpecBundledSchemas {')
    ..writeln('  private SpecBundledSchemas() {}')
    ..writeln()
    ..writeln(
      '  /** The bundled copies, {@code \$id} → JSON text, in the Dart '
      'order. */',
    )
    ..writeln('  public static final Map<String, String> SCHEMAS;')
    ..writeln()
    ..writeln('  static {')
    ..writeln('    Map<String, String> m = new LinkedHashMap<>();');
  final ids = texts.keys.toList();
  for (var i = 0; i < ids.length; i++) {
    b.writeln('    m.put(${_javaLiteral(ids[i])}, schema$i());');
  }
  b
    ..writeln('    SCHEMAS = Collections.unmodifiableMap(m);')
    ..writeln('  }');
  for (var i = 0; i < ids.length; i++) {
    b
      ..writeln()
      ..writeln('  private static String schema$i() {')
      ..writeln('    return String.join(')
      ..writeln('        "",')
      ..writeln('        new String[] {');
    final pieces = _pieces(texts[ids[i]]!);
    for (var j = 0; j < pieces.length; j++) {
      b.writeln(
        '          ${_javaLiteral(pieces[j])}'
        '${j == pieces.length - 1 ? '' : ','}',
      );
    }
    b
      ..writeln('        });')
      ..writeln('  }');
  }
  b.writeln('}');
  return b.toString();
}

String _cppSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln('#include "spec_json_schema.hpp"')
    ..writeln()
    ..writeln('namespace som {')
    ..writeln()
    ..writeln('namespace {')
    ..writeln();
  final ids = texts.keys.toList();
  for (var i = 0; i < ids.length; i++) {
    b
      ..writeln('std::string schema$i() {')
      ..writeln('  static const char* const pieces[] = {');
    for (final piece in _pieces(texts[ids[i]]!)) {
      b.writeln('      ${_cppLiteral(piece)},');
    }
    b
      ..writeln('  };')
      ..writeln('  std::string out;')
      ..writeln('  for (const char* p : pieces)')
      ..writeln('    out += p;')
      ..writeln('  return out;')
      ..writeln('}')
      ..writeln();
  }
  b
    ..writeln('} // namespace')
    ..writeln()
    ..writeln(
      'const std::vector<std::pair<std::string, std::string>>& '
      'specBundledJsonSchemaList() {',
    )
    ..writeln(
      '  static const std::vector<std::pair<std::string, std::string>> '
      'list = {',
    );
  for (var i = 0; i < ids.length; i++) {
    b.writeln('      {${_cppLiteral(ids[i])}, schema$i()},');
  }
  b
    ..writeln('  };')
    ..writeln('  return list;')
    ..writeln('}')
    ..writeln()
    ..writeln('} // namespace som');
  return b.toString();
}

String _cSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '/* GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln(' * tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      ' * Do not edit by hand: change the published schema and run the '
      'generator. */',
    )
    ..writeln()
    ..writeln('#include "spec_json_schema.h"')
    ..writeln()
    ..writeln('#include <stddef.h>')
    ..writeln();
  final ids = texts.keys.toList();
  for (var i = 0; i < ids.length; i++) {
    b.writeln('static const char *const schema${i}_pieces[] = {');
    for (final piece in _pieces(texts[ids[i]]!)) {
      b.writeln('    ${_cppLiteral(piece)},');
    }
    b
      ..writeln('    NULL,')
      ..writeln('};')
      ..writeln();
  }
  b..writeln('static const char *const bundled_ids[] = {');
  for (var i = 0; i < ids.length; i++) {
    b.writeln('    ${_cppLiteral(ids[i])},');
  }
  b
    ..writeln('};')
    ..writeln()
    ..writeln('static const char *const *const bundled_pieces[] = {');
  for (var i = 0; i < ids.length; i++) {
    b.writeln('    schema${i}_pieces,');
  }
  b
    ..writeln('};')
    ..writeln()
    ..writeln('size_t spec_bundled_json_schema_count(void) {')
    ..writeln('  return sizeof bundled_ids / sizeof bundled_ids[0];')
    ..writeln('}')
    ..writeln()
    ..writeln('const char *spec_bundled_json_schema_id(size_t i) {')
    ..writeln(
      '  return i < spec_bundled_json_schema_count() ? bundled_ids[i] : NULL;',
    )
    ..writeln('}')
    ..writeln()
    ..writeln('const char *const *spec_bundled_json_schema_pieces(size_t i) {')
    ..writeln(
      '  return i < spec_bundled_json_schema_count() ? bundled_pieces[i] '
      ': NULL;',
    )
    ..writeln('}');
  return b.toString();
}

String _goSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '// GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('// tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '// Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln('package somruntime')
    ..writeln()
    ..writeln(
      '// SpecBundledJsonSchemaIDs are the `\$id`s of the JSON Schemas '
      'bundled with',
    )
    ..writeln('// the runtime, in the Dart order.')
    ..writeln('var SpecBundledJsonSchemaIDs = []string{');
  for (final id in texts.keys) {
    b.writeln('\t${jsonEncode(id)},');
  }
  b
    ..writeln('}')
    ..writeln()
    ..writeln(
      '// SpecBundledJsonSchemas are the JSON Schemas bundled with the '
      'runtime, by',
    )
    ..writeln(
      '// `\$id`: the text of each published file, byte for byte '
      '(SOM §11.3 rule 7).',
    )
    ..writeln('var SpecBundledJsonSchemas = map[string]string{');
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('\t${jsonEncode(id)}: "" +');
    final pieces = _pieces(text);
    for (var i = 0; i < pieces.length; i++) {
      b.writeln(
        '\t\t${jsonEncode(pieces[i])}${i == pieces.length - 1 ? ',' : ' +'}',
      );
    }
  }
  b.writeln('}');
  return b.toString();
}

String _rustSource(Map<String, String> texts) {
  final b = StringBuffer()
    ..writeln(
      '//! GENERATED by tom_som_conformance/tool/bundle_embedded_schemas.dart '
      'from',
    )
    ..writeln('//! tom_binaries/schemas/<id>/<version>/<id>.schema.json.')
    ..writeln(
      '//! Do not edit by hand: change the published schema and run the '
      'generator.',
    )
    ..writeln()
    ..writeln(
      '/// The `\$id`s of the JSON Schemas bundled with the runtime, in the '
      'Dart',
    )
    ..writeln('/// order.')
    ..writeln('#[rustfmt::skip]')
    ..writeln(
      'pub const SPEC_BUNDLED_JSON_SCHEMA_IDS: [&str; ${texts.length}] = [',
    );
  for (final id in texts.keys) {
    b.writeln('    ${jsonEncode(id)},');
  }
  b
    ..writeln('];')
    ..writeln()
    ..writeln(
      '/// The JSON Schemas bundled with the runtime, as (`\$id`, text): the '
      'text of',
    )
    ..writeln('/// each published file, byte for byte (SOM §11.3 rule 7).')
    ..writeln('#[rustfmt::skip]')
    ..writeln(
      'pub const SPEC_BUNDLED_JSON_SCHEMAS: [(&str, &str); ${texts.length}] = [',
    );
  for (final MapEntry(key: id, value: text) in texts.entries) {
    b.writeln('    (${jsonEncode(id)}, ${_rustRawLiteral(text)}),');
  }
  b.writeln('];');
  return b.toString();
}

/// A Rust raw string literal of [s]: `r#"…"#` with one `#` more than the
/// longest run of `#` after a `"` in [s], so the text is kept byte for byte.
String _rustRawLiteral(String s) {
  var longest = 0;
  for (final m in RegExp('"(#*)').allMatches(s)) {
    if (m.group(1)!.length > longest) longest = m.group(1)!.length;
  }
  final hashes = '#' * (longest + 1);
  return 'r$hashes"$s"$hashes';
}

/// A C++ string literal of [s], its UTF-8 bytes: printable ASCII as it is
/// (`"` and `\` escaped), every other byte a three-digit octal escape, so the
/// source is ASCII and no escape runs into the next character.
String _cppLiteral(String s) {
  final b = StringBuffer('"');
  for (final byte in utf8.encode(s)) {
    if (byte == 0x22 || byte == 0x5c) {
      b.write('\\${String.fromCharCode(byte)}');
    } else if (byte >= 0x20 && byte < 0x7f && byte != 0x3f) {
      b.writeCharCode(byte);
    } else {
      b.write('\\${byte.toRadixString(8).padLeft(3, '0')}');
    }
  }
  b.write('"');
  return b.toString();
}

/// A Java string literal of [s]: JSON's escaping, every character outside
/// ASCII written as a `\u` escape so the source is ASCII.
String _javaLiteral(String s) {
  final json = jsonEncode(s);
  final b = StringBuffer();
  for (final unit in json.codeUnits) {
    if (unit < 0x80) {
      b.writeCharCode(unit);
    } else {
      b.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
    }
  }
  return b.toString();
}

/// A Dart string literal of [s]: JSON's escaping (valid in Dart), with `$`
/// escaped too.
String _dartLiteral(String s) => jsonEncode(s).replaceAll(r'$', r'\$');
