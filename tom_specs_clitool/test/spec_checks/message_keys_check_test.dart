/// `tomspecs :spec-message-keys` (spchk6): the message-key registry is
/// complete and every key has its default text, each rule reported by path,
/// on the shared Meridian sample with one thing changed per case.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';
const _idm = 'SBP/informationAndDataModel';
const _keys = '$_idm/messageKeyRegistry/MSGKE-MKEY-LST';
const _value = '$_idm/domainEnumRegistry/DMENE-ENUM-LST-1/DMEVA-VALU-LST-1';
const _code = '$_idm/errorCodeRegistry/ERCEN-CODE-LST-1';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

List<String> _report(SpecDocument doc) => [
  for (final f in checkMessageKeys(somSpecModel, {'m': doc}).findings)
    '${f.code} ${f.path}${f.field == null ? '' : ' ${f.field}'}',
];

void main() {
  test('MK-1: the Meridian sample is complete', () {
    expect(_report(_load()), isEmpty);
  });

  test('MK-2: no key is registered twice', () {
    final doc = _load();
    final first = doc.formField('$_keys-1/content', 'key')!;
    doc.setFormField('$_keys-2/content', 'key', first);
    expect(_report(doc), contains('messageKeyDuplicate $_keys-2/content key'));
  });

  test('MK-3: every key has its default copy', () {
    final doc = _load()..setFormField('$_keys-1/content', 'defaultCopy', '');
    expect(_report(doc), ['defaultCopyMissing $_keys-1/content defaultCopy']);
  });

  test("MK-4: the default copy's placeholders are the declared ones", () {
    final doc = _load()
      ..setFormField('$_keys-1/content', 'defaultCopy', 'Orders of {customer}')
      ..setFormField('$_keys-1/content', 'placeholders', '');
    expect(_report(doc), ['placeholderMismatch $_keys-1/content placeholders']);
    doc.setFormField('$_keys-1/content', 'placeholders', 'customer');
    expect(_report(doc), isEmpty);
    doc.setFormField('$_keys-1/content', 'placeholders', 'customer, count');
    expect(_report(doc), ['placeholderMismatch $_keys-1/content placeholders']);
  });

  test('MK-5: every enum value and error code carries a copy key', () {
    final doc = _load()
      ..setFormField('$_value/content', 'copyKey', '')
      ..setFormField('$_code/content', 'copyKey', '');
    expect(_report(doc), [
      'copyKeyMissing $_value/content copyKey',
      'copyKeyMissing $_code/content copyKey',
    ]);
  });

  test('MK-6: every key a field or a text names is registered', () {
    final doc = _load();
    final first = doc.formField('$_keys-1/content', 'key')!;
    final prefix = first.split('.').take(2).join('.');
    doc
      ..setFormField('$_value/content', 'copyKey', 'enum.orderChannel.fax')
      ..setFormField(
        '$_keys-1/content',
        'description',
        'Shown above `$prefix.gone` and `$first`; `other.thing.here` is no '
            'key of a prefix the registry uses.',
      );
    expect(_report(doc), [
      'messageKeyUnregistered $_value/content copyKey',
      'messageKeyUnregistered $_keys-1/content description',
    ]);
  });

  test('MK-7: the placeholders of a text', () {
    expect(
      messagePlaceholders(
        'Hi {name}, {count, plural, one {# day} '
        'other {# days}} left, {name}.',
      ),
      ['name', 'count'],
    );
    expect(messagePlaceholders('No placeholder.'), isEmpty);
  });

  test('MK-8: the command exits 0 on a complete registry and prints JSON', () {
    final out = _Sink();
    expect(runSpecChecks(['message-keys', '--json', _meridian], out: out), 0);
    final report = jsonDecode(out.text) as Map<String, dynamic>;
    expect(report['format'], 'spec-message-keys');
    expect(report['findings'], isEmpty);
    expect(report['keys'], greaterThan(10));
  });
}

/// An [IOSink] collecting what is written.
class _Sink implements IOSink {
  final _b = StringBuffer();
  String get text => _b.toString();
  @override
  Encoding encoding = utf8;
  @override
  void write(Object? object) => _b.write(object);
  @override
  void writeln([Object? object = '']) => _b.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _b.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _b.writeCharCode(charCode);
  @override
  void add(List<int> data) => _b.write(utf8.decode(data));
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> get done async {}
  @override
  Future<void> flush() async {}
}
