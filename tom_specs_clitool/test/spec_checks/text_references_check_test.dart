/// `tomspecs :spec-text-references` (spchk2): the identifiers a text writes as
/// code, the use-case extensions it names and the REST shapes in operations
/// that are not REST, resolved against the document set, on the shared
/// Meridian sample with texts added.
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
const _amend =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST-1';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

final _camel = RegExp(r'^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$');
final _config = TextReferencesConfig(
  kinds: {
    'operation': [_camel],
    'member': [_camel],
    'messageKey': [RegExp(r'^op\.')],
  },
);

List<String> _warnings(SpecDocument doc, {TextReferencesConfig? config}) => [
  for (final w in checkTextReferences(somSpecModel, {
    'meridian': doc,
  }, config: config ?? _config).warnings)
    '${w.code} ${w.path}${w.field == null ? '' : ' ${w.field}'} ${w.id}',
];

void main() {
  test('TXR-1: the Meridian sample names nothing that does not resolve', () {
    expect(_warnings(_load()), isEmpty);
  });

  test('TXR-2: each kind of identifier resolves, or is a warning by path', () {
    final doc = _load()
      ..setFormField(
        '$_amend/content',
        'purpose',
        'Calls `fetchOrderWorkList`, not `fetchNothing`; reads `Order.status` '
            'and `OrderStatus.confirmed`, not `Order.colour` or '
            '`OrderStatus.lost`; cites `FRE-REQU-ORDER-CAPTURE`, not '
            '`FRE-REQU-NONE`; its key is `op.order.amendLine`, not '
            '`op.order.gone`. UC-01 extension 2a holds, UC-01 extension 9z '
            'and UC-99 extension 1a do not. A plain `id` and `a b` are no '
            'identifiers.',
      );
    const at = '$_amend/content purpose';
    expect(_warnings(doc), [
      'unknownIdentifier $at fetchNothing',
      'unknownAttribute $at Order.colour',
      'unknownEnumValue $at OrderStatus.lost',
      'unknownSectionId $at FRE-REQU-NONE',
      'unknownIdentifier $at op.order.gone',
      'unknownExtension $at UC-01 extension 9z',
      'unknownUseCase $at UC-99',
    ]);
  });

  test('TXR-3: without a pattern a kind is not read; exceptions are quiet', () {
    final doc = _load()
      ..setFormField('$_amend/content', 'purpose', '`fetchNothing` and `gone`');
    expect(_warnings(doc, config: TextReferencesConfig()), isEmpty);
    expect(
      _warnings(
        doc,
        config: TextReferencesConfig(
          kinds: _config.kinds,
          exceptions: {'fetchNothing'},
        ),
      ),
      isEmpty,
    );
    expect(
      _warnings(
        doc,
        config: TextReferencesConfig(
          kinds: _config.kinds,
          ignore: [RegExp(r'^fetch')],
        ),
      ),
      isEmpty,
    );
  });

  test('TXR-4: REST shapes in an operation that is not REST', () {
    const text =
        'Mirrors GET /orders/{id}, answers application/problem+json and '
        'uses content negotiation.';
    final doc = _load()..setFormField('$_amend/content', 'purpose', text);
    const at = '$_amend/content purpose';
    expect(_warnings(doc), [
      'restShape $at GET /orders/{id}',
      'restShape $at application/problem+json',
      'restShape $at content negotiation',
    ]);
    // The operation states REST: the same text is no warning.
    doc.setFormField('$_amend/SVOCT', 'apiStyle', 'rest');
    expect(_warnings(doc), isEmpty);
  });

  test('TXR-5: an unknown kind in the pattern file is refused', () {
    expect(
      () => TextReferencesConfig.parse('kinds:\n  colour: [x]\n'),
      throwsFormatException,
    );
    final c = TextReferencesConfig.parse(
      'kinds:\n  operation: ["^[a-z]+[A-Z]"]\nexceptions: [a]\n'
      'ignore: ["^b"]\n',
    );
    expect(c.kinds.keys, ['operation']);
    expect(c.exceptions, {'a'});
    expect([c.quiet('a'), c.quiet('bc'), c.quiet('c')], [true, true, false]);
  });

  test('TXR-6: the command reports by document path, as JSON too', () async {
    final out = _Sink();
    final code = runSpecChecks([
      'text-references',
      '--json',
      _meridian,
    ], out: out);
    expect(code, 0);
    final report = jsonDecode(out.text) as Map<String, dynamic>;
    expect(report['format'], 'spec-text-references');
    expect(report['warnings'], isEmpty);
    expect((report['counts'] as Map).keys, textReferenceCodes);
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
