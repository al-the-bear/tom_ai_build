/// The list items the set checks read: each item of a document by its
/// class's section id, with its effective section id and its headline.
library;

import '../spec_document.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_section_id.dart';

/// A list item of a document.
class CheckItem {
  /// The item at [path], its effective section [id] and its [headline].
  const CheckItem(this.path, this.id, this.headline);

  /// Its document path.
  final String path;

  /// Its effective section id (stored, else from the list's pattern).
  final String id;

  /// Its headline with inline marks rejected, trimmed; `''` when none.
  final String headline;
}

/// The list items of [doc] by their class's section id, in document order.
Map<String, List<CheckItem>> checkItems(SpecReflection refl, SpecDocument doc) {
  final out = <String, List<CheckItem>>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    final res = refl.resolve(listPath);
    final items = doc.listItems(listPath);
    for (var i = 0; i < items.length; i++) {
      final sid = refl.resolve(items[i])?.targetClass?.sectionId;
      if (sid == null) continue;
      out
          .putIfAbsent(sid, () => [])
          .add(
            CheckItem(
              items[i],
              effectiveListItemSectionId(
                storedId: doc.itemSectionId(items[i]),
                pattern: res?.field?.sectionIdPattern,
                position: i + 1,
                fallbackStem: res?.field?.name ?? listPath.split('/').last,
              ),
              applyInlineMarksText(
                doc.headline(items[i]) ?? '',
                accept: false,
              ).trim(),
            ),
          );
    }
  }
  return out;
}
