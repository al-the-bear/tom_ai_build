/// The typed form of a field whose value is one of several alternatives
/// (`@OneOf`, `@AnyOf`) or one of two classes chosen by a condition (`@When`
/// with `thenIs` / `elseIs`), named the same way by both emitters: a family
/// type `<Owner><Field>` (a sealed class family in Dart, a tagged union in
/// TypeScript) with one case per alternative, each with its `alternative`
/// name. For a list field the family types each element, for a map field
/// each value.
library;

import 'package:tom_om_generator_base/tom_om_generator_base.dart';

/// One alternative of a family.
class AltCase {
  /// The alternative [name] for [shape].
  const AltCase(this.name, this.shape);

  /// The alternative's name, lowerCamel and unique in its family (`pathRef`,
  /// `integer`, `last`, `itemKindList`): the `alternative` both languages
  /// report.
  final String name;

  /// What the alternative holds.
  final ShapeSpec shape;

  /// The Dart class of this case in the family [family].
  String dartClass(String family) => '$family${upperFirst(name)}';
}

/// A field's family of alternatives.
class AltFamily {
  /// The family [name] of [field] of [owner].
  const AltFamily(this.name, this.owner, this.field, this.cases, {this.kind, this.picker, this.pickerCases = const []});

  /// `<Owner><Field>` (`ItemDay`).
  final String name;

  /// The class holding the field.
  final ModelClass owner;

  /// The field.
  final ModelField field;

  /// The alternatives in declaration order; for a conditional choice the
  /// `thenIs` case, then the `elseIs` case (each when given).
  final List<AltCase> cases;

  /// Exclusive or overlapping alternatives; null for a conditional choice.
  final AlternativeKind? kind;

  /// The condition of a conditional choice (`@When` on the field).
  final WhenSpec? picker;

  /// For a conditional choice: the `thenIs` case and the `elseIs` case, each
  /// null when not given.
  final List<AltCase?> pickerCases;

  /// The alternatives' names, comma-separated, for messages.
  String get names => cases.map((c) => c.name).join(', ');
}

/// [s] with its first letter upper case.
String upperFirst(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// [s] with its first letter lower case.
String lowerFirst(String s) => s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

/// The family of [field] of [owner], or null when the field has no
/// alternatives and no conditional choice.
AltFamily? altFamilyOf(ModelClass owner, ModelField field) {
  final name = '${owner.name}${upperFirst(field.name)}';
  final alternatives = field.spec.alternatives;
  if (alternatives != null && field.spec.unionTypes == null) {
    return AltFamily(name, owner, field, _named(alternatives.shapes), kind: alternatives.kind);
  }
  final when = field.spec.when;
  if (when != null) {
    final shapes = [
      if (when.thenIs != null) ShapeSpec.type(when.thenIs!),
      if (when.elseIs != null) ShapeSpec.type(when.elseIs!),
    ];
    final cases = _named(shapes);
    return AltFamily(
      name,
      owner,
      field,
      cases,
      picker: when,
      pickerCases: [when.thenIs == null ? null : cases.first, when.elseIs == null ? null : cases.last],
    );
  }
  return null;
}

List<AltCase> _named(List<ShapeSpec> shapes) {
  final used = <String, int>{};
  return [
    for (final s in shapes)
      () {
        final base = _baseName(s);
        final n = (used[base] = (used[base] ?? 0) + 1);
        return AltCase(n == 1 ? base : '$base$n', s);
      }(),
  ];
}

String _baseName(ShapeSpec s) => switch (s.kind) {
  ShapeKind.type => lowerFirst(s.target ?? 'value'),
  ShapeKind.list => '${s.element == null ? 'value' : _baseName(s.element!)}List',
  ShapeKind.constant =>
    s.value is String && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(s.value! as String)
        ? lowerFirst(s.value! as String)
        : 'constant',
  _ => s.kind.name,
};
