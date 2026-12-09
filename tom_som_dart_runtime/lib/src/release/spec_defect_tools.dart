/// The document side of the defect tools (`tom_specs_release_cycles.md`
/// §RCY-DEF-CLA, §RCY-DEF-RED): every criterion and example of a document
/// set, with its section id, the item it belongs to and its `origin` — a
/// criterion or example with an origin is a **clarification**.
///
/// The places counted are the examples-and-criteria facet (`FACRIT`,
/// `FAEXM`) and the places that count as it: a requirement's acceptance
/// criteria (`ACE`) and test cases (`RQTSC`), a business rule's examples
/// (`RULEXM`), an interface's test scenarios (`INTESC`). Joining them with the
/// tests (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is the
/// caller's.
library;

import '../spec_document.dart';
import 'spec_major_baseline.dart' show specItemIdOf;

/// The lists whose items are criteria or examples, by list section id, with
/// the kind each item is.
const Map<String, String> kCriterionLists = {
  'FACRIT-CRIT-LST': 'criterion',
  'FAEXM-EXAM-LST': 'example',
  'ACE-CRIT-LST': 'criterion',
  'RQTSC-TEST-LST': 'testCase',
  'RULEXM-EXAM-LST': 'example',
  'INTESC-TEST-LST': 'scenario',
};

/// One criterion or example.
class SpecCriterion {
  /// The document's name, the entry's path and section id.
  final String document, path, sectionId;

  /// What it is: `criterion`, `example`, `testCase` or `scenario`.
  final String kind;

  /// The item it belongs to (its path and id; the root's segment for an
  /// entry directly under the root).
  final String item, itemId;

  /// Its origin (`<version>:CHI-ITEM-<n>`), null when it has none.
  final String? origin;

  /// Creates an entry.
  const SpecCriterion({
    required this.document,
    required this.path,
    required this.sectionId,
    required this.kind,
    required this.item,
    required this.itemId,
    this.origin,
  });

  /// Whether it is a clarification: it carries an origin.
  bool get isClarification => origin != null;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'sectionId': sectionId,
    'kind': kind,
    'item': item,
    'itemId': itemId,
    'origin': origin,
  };
}

/// Paths compared segment by segment, a list item's number numerically.
int _byOrder(String a, String b) {
  final x = a.split('/'), y = b.split('/');
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] == y[i]) continue;
    final mx = RegExp(r'^(.*)-(\d+)$').firstMatch(x[i]);
    final my = RegExp(r'^(.*)-(\d+)$').firstMatch(y[i]);
    if (mx != null && my != null && mx.group(1) == my.group(1)) {
      return int.parse(mx.group(2)!).compareTo(int.parse(my.group(2)!));
    }
    return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

/// Every criterion and example of [documents] (by name), by document name
/// then document order: each item of a list [kCriterionLists] names, with
/// the nearest list item above it as its item and the `origin` its form
/// holds.
List<SpecCriterion> specCriteria(Map<String, SpecDocument> documents) {
  final out = <SpecCriterion>[];
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final lists =
        doc.listPaths
            .where((l) => kCriterionLists.containsKey(l.split('/').last))
            .toList()
          ..sort(_byOrder);
    for (final list in lists) {
      final kind = kCriterionLists[list.split('/').last]!;
      final segments = list.split('/');
      var item = segments.first;
      for (var i = segments.length - 2; i > 0; i--) {
        if (RegExp(r'-\d+$').hasMatch(segments[i])) {
          item = segments.sublist(0, i + 1).join('/');
          break;
        }
      }
      for (final entry in doc.listItems(list)) {
        final origin = (doc.formField('$entry/content', 'origin') ?? '').trim();
        out.add(
          SpecCriterion(
            document: name,
            path: entry,
            sectionId: specItemIdOf(doc, entry),
            kind: kind,
            item: item,
            itemId: item.contains('/') ? specItemIdOf(doc, item) : item,
            origin: origin.isEmpty ? null : origin,
          ),
        );
      }
    }
  }
  return out;
}
