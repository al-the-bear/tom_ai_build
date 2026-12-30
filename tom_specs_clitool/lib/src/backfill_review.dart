/// What `tomspecs :spec-backfill` hands the reader beside the values it
/// carried into the Blueprint: the self-references the carried text now makes,
/// and the sections above the changed places that may need rereading.
///
/// **Self-references.** A Phase 3 document cites the Blueprint by its file
/// (`` (`tom_uam.sbp.tomspecs.md`, *Business Goals*, `INSC > GOALS`) ``) or
/// names it in prose ("the Blueprint", "Blueprint: FRE-REQU-…"). Carried into
/// the Blueprint, both read as references to the document they stand in. The
/// citation form is rewritten, since it has one right answer: the file element
/// `` `<file>`, `` before the rest of a citation is dropped, and the citation
/// names a place of the same document. Every other mention is listed for the
/// reader to reword: changing prose is a person's decision.
///
/// **Upper levels to reread.** A summary or scope text above a place the run
/// changed may no longer say what the lower level does now; whether it does is
/// judgement, not a count. Each place the run wrote names the nearest section
/// above it that holds text of its own, once, unless the run wrote that text
/// itself.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// One value of the Blueprint that names the Blueprint after a backfill.
class BackfillSelfReference {
  /// The value's path.
  final String path;

  /// Its form field; null for a content value.
  final String? field;

  /// `fileName` (the Blueprint's file, outside a citation the run rewrote) or
  /// `blueprint` (the word "Blueprint").
  final String kind;

  /// The line holding the first such mention, trimmed.
  final String excerpt;

  /// All parts are known where it is made.
  const BackfillSelfReference(this.path, this.field, this.kind, this.excerpt);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    if (field != null) 'field': field,
    'kind': kind,
    'excerpt': excerpt,
  };
}

/// What the review found and did.
class BackfillReview {
  /// The citations rewritten: (path, field) → how many in that value.
  final List<({String path, String? field, int count})> rewritten;

  /// The mentions left for the reader.
  final List<BackfillSelfReference> selfReferences;

  /// The sections to reread, in the order of the changes that name them.
  final List<String> reread;

  /// All parts.
  const BackfillReview(this.rewritten, this.selfReferences, this.reread);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'rewritten': [
      for (final r in rewritten)
        {
          'path': r.path,
          if (r.field != null) 'field': r.field,
          'count': r.count,
        },
    ],
    'selfReferences': [for (final s in selfReferences) s.toJson()],
    'reread': reread,
  };
}

/// The names a document's file goes by in a citation: its YAML name, its
/// rendition's, and the older `<stem>.md`, from the set name [name]
/// (`tom_uam.sbp.tomspecs.yaml`).
List<String> documentFileNames(String name) {
  var stem = name;
  for (final suffix in const [
    '.tomspecs.yaml',
    '.tomspecs.md',
    '.yaml',
    '.md',
  ]) {
    if (stem.endsWith(suffix)) {
      stem = stem.substring(0, stem.length - suffix.length);
      break;
    }
  }
  return ['$stem.tomspecs.md', '$stem.tomspecs.yaml', '$stem.md'];
}

final _blueprintWord = RegExp(r'\bBlueprint\b');

/// Reviews the values [result] wrote into [result.blueprint], whose file the
/// set names [blueprintName]: rewrites the citation form of a self-reference
/// in place, lists the other mentions and the sections to reread.
BackfillReview reviewBackfill(SpecBackfillResult result, String blueprintName) {
  final bp = result.blueprint;
  final files = documentFileNames(blueprintName);
  final citation = RegExp('`(?:${files.map(RegExp.escape).join('|')})`, ');

  // The values the run wrote: a value change, and every value of an element
  // it added.
  final values = <({String path, String? field})>[];
  final seen = <String>{};
  void add(String path, String? field) {
    if (seen.add('$path#${field ?? ''}')) {
      values.add((path: path, field: field));
    }
  }

  for (final c in result.changes) {
    if (c.kind == 'value') {
      add(c.path, c.field);
    } else if (c.kind == 'elementAdded') {
      final below = '${c.path}/';
      for (final p in bp.contentPaths) {
        if (p == c.path || p.startsWith(below)) add(p, null);
      }
      for (final p in bp.formPaths) {
        if (p == c.path || p.startsWith(below)) {
          for (final f in bp.formFieldNames(p)) {
            add(p, f);
          }
        }
      }
    }
  }

  final rewritten = <({String path, String? field, int count})>[];
  final mentions = <BackfillSelfReference>[];
  for (final v in values) {
    if (v.field == kSpecHeadlineField) continue;
    final text = v.field == null
        ? bp.content(v.path)
        : bp.formField(v.path, v.field!);
    if (text == null || text.isEmpty) continue;
    final count = citation.allMatches(text).length;
    var now = text;
    if (count > 0) {
      now = text.replaceAll(citation, '');
      if (v.field == null) {
        bp.setContent(v.path, now);
      } else {
        bp.setFormField(v.path, v.field!, now);
      }
      rewritten.add((path: v.path, field: v.field, count: count));
    }
    String? line(bool Function(String) hit) {
      for (final l in now.split('\n')) {
        if (hit(l)) return l.trim();
      }
      return null;
    }

    final file = line((l) => files.any(l.contains));
    if (file != null) {
      mentions.add(BackfillSelfReference(v.path, v.field, 'fileName', file));
    } else if (line(_blueprintWord.hasMatch) case final word?) {
      mentions.add(BackfillSelfReference(v.path, v.field, 'blueprint', word));
    }
  }

  // The sections to reread: the nearest section above a written place that
  // holds its own text, unless the run wrote that text.
  final written = {
    for (final c in result.changes)
      if (c.kind == 'value' || c.kind == 'elementAdded') c.path,
  };
  String? ownText(String section) {
    for (final p in [section, '$section/content']) {
      final t = bp.content(p);
      if (t != null && t.trim().isNotEmpty) return p;
    }
    return null;
  }

  final reread = <String>[];
  for (final c in result.changes) {
    if (c.kind != 'value' &&
        c.kind != 'elementAdded' &&
        c.kind != 'elementRemoved') {
      continue;
    }
    var at = c.path;
    while (at.contains('/')) {
      at = at.substring(0, at.lastIndexOf('/'));
      if (!at.contains('/')) break; // the document root is no summary
      final p = ownText(at);
      // The changed value's own section is no level above it.
      if (p == null || p == c.path) continue;
      if (!written.contains(p) && !reread.contains(at)) reread.add(at);
      break;
    }
  }
  return BackfillReview(rewritten, mentions, reread);
}
