/// Scrubbing a JSON file: parsed, its strings under the free-text keys
/// given the same shape, every other string and every key with its
/// identities replaced, and written again with the original indentation and
/// final newline (key order kept).
library;

import 'dart:convert';

import 'identities.dart';
import 'shape.dart';

/// Scrubs the JSON [text] (see the library comment).
String scrubJson(
  String text,
  Set<String> freeTextKeys,
  Identities identities, {
  Set<String> freeTextMappings = const {},
}) {
  final data = jsonDecode(text);
  final scrubbed = _walk(data, null, freeTextKeys, freeTextMappings, identities);
  final indent = RegExp(r'\n([ \t]+)\S').firstMatch(text)?[1];
  final encoder = indent == null ? const JsonEncoder() : JsonEncoder.withIndent(indent);
  final newline = text.endsWith('\r\n') ? '\r\n' : (text.endsWith('\n') ? '\n' : '');
  final body = encoder.convert(scrubbed);
  return text.contains('\r\n') ? '${body.replaceAll('\n', '\r\n')}$newline' : '$body$newline';
}

/// [value] scrubbed: a string of a free-text key, or anywhere below a key of [freeTextMappings] ([free]), gets the
/// same shape; every other string its identities replaced.
Object? _walk(
  Object? value,
  String? key,
  Set<String> freeTextKeys,
  Set<String> freeTextMappings,
  Identities identities, {
  bool free = false,
}) {
  final below = free || (key != null && freeTextMappings.contains(key));
  if (value is Map) {
    return {
      for (final e in value.entries)
        identities.apply('${e.key}'): _walk(
          e.value,
          '${e.key}',
          freeTextKeys,
          freeTextMappings,
          identities,
          free: below,
        ),
    };
  }
  if (value is List) {
    return [for (final v in value) _walk(v, key, freeTextKeys, freeTextMappings, identities, free: free)];
  }
  if (value is String) {
    return below || (key != null && freeTextKeys.contains(key)) ? shapeText(value) : identities.apply(value);
  }
  return value;
}
