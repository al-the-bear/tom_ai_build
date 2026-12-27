// Reading the Blueprint's YAML as a plain tree, for the checks that look at
// ids and text rather than at the decoded model.
//
// Keys are `<ID> <fieldName>` for sections and bare ids for list items;
// [child] finds a key by its id alone, as the checks name sections by id.
//
// Text is read as it stands once reviewed: [field] and [textOf] accept every
// inline review mark and drop comment and question blocks (the runtime's
// `stripAnnotationsText`, SOM §11.9), so a name a round struck out with
// `{--…--}` or `{~~old~>new~~}` no longer counts.
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show stripAnnotationsText;
import 'package:yaml/yaml.dart';

/// The document root's single entry, `SBP D00SolutionBlueprint`.
YamlMap sbpRoot(String yamlText) {
  final doc = (loadYaml(yamlText) as YamlMap)['document'] as YamlMap;
  return doc.values.first as YamlMap;
}

/// The child of [node] whose key is [id] or starts with `[id] `, or `null`.
Object? child(Object? node, String id) {
  if (node is! YamlMap) return null;
  for (final entry in node.entries) {
    final key = '${entry.key}';
    if (key == id || key.split(' ').first == id) return entry.value;
  }
  return null;
}

/// [child] along [path].
Object? at(Object? node, List<String> path) {
  var current = node;
  for (final id in path) {
    current = child(current, id);
    if (current == null) return null;
  }
  return current;
}

/// The entries of a list section (or any mapping), keyed by their key.
Map<String, Object?> entriesOf(Object? node) => node is YamlMap
    ? {for (final e in node.entries) '${e.key}': e.value}
    : const <String, Object?>{};

/// A scalar as trimmed text; a mapping's values joined by blank lines, the way
/// a section's prose and its sub-sections read; `''` for null.
String textOf(Object? node) {
  if (node == null) return '';
  if (node is YamlMap) {
    return node.values.map(textOf).join('\n\n');
  }
  return reviewed('$node');
}

/// [text] with every inline review mark accepted and every comment and
/// question block removed; text without annotations is returned unchanged.
String reviewed(String text) =>
    _annotated.hasMatch(text) ? stripAnnotationsText(text) : text;

final _annotated = RegExp(r'\{(\+\+|--|~~|==|>>)|^\s*>', multiLine: true);

/// A field of a mapping as trimmed text.
String field(Object? node, String name) => node is YamlMap && node[name] != null
    ? reviewed('${node[name]}').trim()
    : '';

/// A node of the tree with its document path: the root `SBP`, a section by
/// its field name, a list item as `<list section id>-<position>` beside its
/// list's parent, as the SOM paths read (`SBP/securityAndAccessModel/
/// accessControl/authorization/ENT-ENTI-LST-3`).
class SbpNode {
  /// Binds [node] to its document [path].
  const SbpNode(this.node, this.path);

  /// The document root `SBP D00SolutionBlueprint` of [yamlText].
  factory SbpNode.root(String yamlText) => SbpNode(sbpRoot(yamlText), 'SBP');

  /// The YAML node.
  final Object? node;

  /// Its document path.
  final String path;

  /// The child section or list whose key is [id] or starts with `[id] `;
  /// null when there is none. A section adds its field name to the path; a
  /// list keeps its parent's, its items carry its id.
  SbpNode? child(String id) {
    final n = node;
    if (n is! YamlMap) return null;
    for (final entry in n.entries) {
      final key = '${entry.key}';
      final parts = key.split(' ');
      if (parts.first != id) continue;
      final isList = RegExp(r'-[A-Z]+-LST$').hasMatch(id);
      return SbpNode(
        entry.value,
        isList || parts.length < 2 ? path : '$path/${parts[1]}',
      );
    }
    return null;
  }

  /// [child] along [ids].
  SbpNode? at(List<String> ids) {
    SbpNode? current = this;
    for (final id in ids) {
      current = current!.child(id);
      if (current == null) return null;
    }
    return current;
  }

  /// The items of the list [listId] below this node, each with its path
  /// (`<listId>-<position>`), in document order; empty when there is none.
  List<SbpNode> items(String listId) {
    final list = child(listId);
    if (list == null || list.node is! YamlMap) return const [];
    var i = 0;
    return [
      for (final e in (list.node as YamlMap).entries)
        SbpNode(e.value, '${list.path}/$listId-${++i}'),
    ];
  }
}
