// Every form in the Blueprint holds the fields the model marks required, and
// its int, bool and enum fields hold values of their type; and the ISO/IEC
// 25010 cross-map (`I25CV`) has exactly one entry per characteristic.
//
// The validator's tiers do not enforce required fields of forms declared on a
// section's `content` member, so this check walks the model metadata
// (`spec_model.meta.json`) over the Blueprint itself. It can be retired once
// the validator reports those fields.
import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../spec_review_annotations.dart';

/// The check's result: how many forms it read and what they lack.
class RequiredFieldsReport {
  /// The number of forms the walk checked.
  int forms = 0;

  /// The required fields that are absent or empty, as `<form path>: <field>`.
  final List<String> missing = [];

  /// The int, bool and enum fields whose value does not read as their type,
  /// as `<form path>: <field> = <value>`.
  final List<String> badTypes = [];

  /// The ISO/IEC 25010 cross-maps (`I25CV`) whose characteristics do not
  /// each have exactly one entry: `<list path>: <characteristic> has no
  /// entry` or `<list path>: <characteristic> has <n> entries (<ids>)`.
  final List<String> iso25010 = [];

  /// Whether nothing was found.
  bool get isClean => missing.isEmpty && badTypes.isEmpty && iso25010.isEmpty;
}

/// The model classes of the ISO/IEC 25010 cross-map and its entries: the
/// cross-map is authored, not derived, so that every characteristic has its
/// entry is a process check (`tom_specs_clitool/doc/process_checks.md`).
const _iso25010Coverage = 'Iso25010Coverage';
const _iso25010List = 'characteristics';
const _iso25010Field = 'characteristic';

String _norm(String key) {
  final space = key.indexOf(' ');
  return space < 0 ? key : key.substring(space + 1);
}

/// Checks [blueprintYaml] against the model classes of [metaJson], starting
/// at the root class [rootClass] — by default the class the document's root
/// key names (`QAP D10QualityAcceptancePlan`), else the Solution Blueprint.
///
/// Besides the forms, every ISO/IEC 25010 cross-map the walk reaches
/// (`Iso25010Coverage`, in the Blueprint's quality model) must hold exactly
/// one entry per value of its `characteristic` enum, read with pending marks
/// accepted: a characteristic without an entry, or with two, is reported in
/// [RequiredFieldsReport.iso25010].
RequiredFieldsReport checkRequiredFields(
  String blueprintYaml,
  String metaJson, {
  String? rootClass,
}) {
  final classes =
      (jsonDecode(metaJson) as Map<String, dynamic>)['classes']
          as Map<String, dynamic>;
  final report = RequiredFieldsReport();
  final root = ((loadYaml(blueprintYaml) as YamlMap)['document'] as YamlMap)
      .entries
      .first;
  final doc = root.value;
  final rootKey = '${root.key}'.split(' ');
  final cls =
      rootClass ??
      (rootKey.length > 1 && classes.containsKey(rootKey[1])
          ? rootKey[1]
          : 'D00SolutionBlueprint');
  final rootId = rootKey.first;
  final crossMaps = <(String, YamlMap)>[];

  void checkForm(String path, List<dynamic> formFields, Object? value) {
    report.forms++;
    for (final f in formFields.cast<Map<String, dynamic>>()) {
      final name = f['name'] as String;
      final present = value is YamlMap && value.containsKey(name);
      final v = present ? value[name] : null;
      if (f['required'] == true && (!present || v == null || v == '')) {
        report.missing.add('$path: $name');
      }
      if (!present) continue;
      // A value under review is typed as it reads with its marks accepted
      // and with them rejected, as the instance tier reads it; a state in
      // which it is empty is not set, not a bad value.
      final states = {
        for (final accept in const [true, false])
          applyInlineMarksText('$v', accept: accept).trim(),
      }..remove('');
      final enumValues = f['enumValues'] as List?;
      for (final text in states) {
        final bad =
            (f['type'] == 'int' && !RegExp(r'^-?\d+$').hasMatch(text)) ||
            (f['type'] == 'bool' && text != 'true' && text != 'false') ||
            (enumValues != null &&
                enumValues.isNotEmpty &&
                !enumValues.contains(text));
        if (bad) {
          report.badTypes.add('$path: $name = $v');
          break;
        }
      }
    }
  }

  void walk(String cls, Object? node, String path) {
    if (node is! YamlMap) return;
    if (cls == _iso25010Coverage) crossMaps.add((path, node));
    final byField = {for (final e in node.entries) _norm('${e.key}'): e.value};
    for (final f
        in ((classes[cls] as Map<String, dynamic>)['fields'] as List)
            .cast<Map<String, dynamic>>()) {
      final name = f['name'] as String;
      if (!byField.containsKey(name)) continue;
      final v = byField[name];
      switch (f['kind']) {
        case 'form':
          checkForm('$path/$name', f['formFields'] as List, v);
        case 'complex':
          walk(f['type'] as String, v, '$path/$name');
        case 'list':
          if (f['elementIsComplex'] == true && v is YamlMap) {
            v.forEach(
              (k, item) => walk(f['elementType'] as String, item, '$path/$k'),
            );
          }
      }
    }
  }

  walk(cls, doc, rootId);
  for (final (path, node) in crossMaps) {
    _checkIso25010(classes, path, node, report);
  }
  return report;
}

/// One cross-map at [path]: every value of the entries' `characteristic`
/// enum named by exactly one entry.
void _checkIso25010(
  Map<String, dynamic> classes,
  String path,
  YamlMap node,
  RequiredFieldsReport report,
) {
  final list =
      ((classes[_iso25010Coverage] as Map<String, dynamic>)['fields'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((f) => f['name'] == _iso25010List);
  final entryClass = classes[list['elementType']] as Map<String, dynamic>;
  final enumValues = [
    for (final f in (entryClass['fields'] as List).cast<Map<String, dynamic>>())
      if (f['kind'] == 'form')
        for (final ff in (f['formFields'] as List).cast<Map<String, dynamic>>())
          if (ff['name'] == _iso25010Field) ...(ff['enumValues'] as List),
  ].cast<String>();
  final items = {
    for (final e in node.entries)
      if (_norm('${e.key}') == _iso25010List)
        ...?(e.value as YamlMap?)?.map((k, v) => MapEntry('$k', v)),
  };
  final byValue = <String, List<String>>{};
  items.forEach((id, item) {
    final form = item is YamlMap
        ? item.entries
              .where((e) => _norm('${e.key}') == 'content')
              .map((e) => e.value)
              .firstOrNull
        : null;
    final raw = form is YamlMap ? form[_iso25010Field] : null;
    if (raw == null) return;
    final value = applyInlineMarksText('$raw', accept: true).trim();
    if (value.isNotEmpty) (byValue[value] ??= []).add(id);
  });
  final listPath = '$path/$_iso25010List';
  for (final v in enumValues) {
    final ids = byValue[v] ?? const <String>[];
    if (ids.isEmpty) {
      report.iso25010.add('$listPath: $v has no entry');
    } else if (ids.length > 1) {
      report.iso25010.add(
        '$listPath: $v has ${ids.length} entries (${ids.join(', ')})',
      );
    }
  }
}
