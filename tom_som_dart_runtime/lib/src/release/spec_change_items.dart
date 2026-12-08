/// The change items of a release as the documents name them: `CHI-ITEM-<n>`,
/// an item of the release's change set, or `<version>:CHI-ITEM-<n>`, an item
/// of a release taken in (SOM §11.2 `changes`, SOM §11.9.3 *Release change
/// marks*; `tom_specs_release_cycles.md` §RCY-MRK-HDG).
library;

/// A semantic version as a release is numbered: `major.minor.patch`, with an
/// optional pre-release and build part (`1.4.1`, `2.0.0-rc.1`).
const String kReleaseVersionSource =
    r'(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)'
    r'(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?';

/// A release version ([kReleaseVersionSource]), whole.
final RegExp kReleaseVersionPattern = RegExp('^$kReleaseVersionSource\$');

/// An item of the change set, `CHI-ITEM-<n>` (`n` from 1, no leading zero).
final RegExp kChangeItemIdPattern = RegExp(r'^CHI-ITEM-[1-9][0-9]*$');

/// A change item as a heading's change ids or an `origin` name it:
/// `CHI-ITEM-<n>`, or the qualified `<version>:CHI-ITEM-<n>`.
final RegExp kChangeItemPattern = RegExp(
  '^(?:($kReleaseVersionSource):)?(CHI-ITEM-[1-9][0-9]*)\$',
);

/// A change item read: its release version when qualified, and its id.
class SpecChangeItemRef {
  /// The version of the release taken in, or `null` for an item of this
  /// release's change set.
  final String? version;

  /// `CHI-ITEM-<n>`.
  final String id;

  /// Both parts.
  const SpecChangeItemRef(this.version, this.id);

  /// [text] read as a change item, or `null` when it is neither form.
  static SpecChangeItemRef? parse(String text) {
    final m = kChangeItemPattern.firstMatch(text);
    if (m == null) return null;
    return SpecChangeItemRef(m.group(1), m.group(2)!);
  }

  /// Whether it names an item of another release.
  bool get qualified => version != null;

  @override
  String toString() => version == null ? id : '$version:$id';
}

/// Why [items] — a heading's change ids, as written — are not a list of
/// distinct change items (SOM §11.9.5 `changesMalformed`), or `null` when
/// they are. The first problem in item order is named: an empty item, an
/// item holding a space, an item of neither form, an item named twice.
String? changesProblem(List<String> items) {
  final seen = <String>{};
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final n = i + 1;
    if (item.isEmpty) return 'item $n is empty';
    if (item.contains(' ') || item.contains('\t')) {
      return 'item $n ("$item") holds a space';
    }
    if (!kChangeItemPattern.hasMatch(item)) {
      return 'item $n ("$item") is neither CHI-ITEM-<n> nor '
          '<version>:CHI-ITEM-<n>';
    }
    if (!seen.add(item)) return 'item $n ("$item") is named twice';
  }
  return null;
}
