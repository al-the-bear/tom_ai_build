/// `tomspecs :spec-usage` (spchk8): the registry entries nothing reaches,
/// per kind by path, on the shared Meridian sample with one thing added per
/// case, and the reviewed exceptions of `usage_exceptions.yaml`.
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
const _scope = 'SBP/introductionAndScope';
const _systems = '$_scope/systemDescription/systemContext/externalSystems';
const _interfaces = '$_scope/systemBoundaries/externalInterfaces';
const _fr1 = '$_scope/requirements/functionalRequirements/FRE-REQU-LST-1';
const _screens =
    'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screens/'
    'screenInventory';
const _routes =
    'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screenFlow/'
    'screenRouteMap';
const _idm = 'SBP/informationAndDataModel';
const _ops = '$_idm/serverOperationRegistry';
const _functions = '$_idm/functionModel';
const _actors =
    'SBP/targetOperatingModelConcept/processStepsAndActorInteractions/'
    'actorOverview';
const _tests =
    'SBP/qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/'
    'userAcceptanceTesting';

final _tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');

SpecDocument _load() =>
    SpecDocumentYaml.decode(File(_meridian).readAsStringSync(), _tree).document;

List<String> _report(
  SpecDocument doc, {
  List<UsageException> exceptions = const [],
}) => [
  for (final w in checkUsage(somSpecModel, {
    'm': doc,
  }, exceptions: exceptions).warnings)
    '${w.code} ${w.path}',
];

/// Adds an item with section id [id] to the list [list] below [parent].
String _add(SpecDocument doc, String parent, String list, String id) =>
    doc.addListItem('$parent/$list', sectionId: id);

void main() {
  test('US-1: the Meridian sample has no lead', () {
    expect(_report(_load()), isEmpty);
  });

  test('US-2: an external system no interface names', () {
    final doc = _load();
    final s = _add(doc, _systems, 'EXSYCO-SYST-LST', 'EXSYCO-SYST-MAIL');
    expect(_report(doc), ['externalSystemUnused $s']);
    final i = _add(doc, _interfaces, 'EIE-INTE-LST', 'EIE-INTE-MAIL');
    doc.setFormField('$i/EIE-IDEN', 'externalSystem', 'EXSYCO-SYST-MAIL');
    expect(_report(doc), isNot(contains('externalSystemUnused $s')));
  });

  test('US-3: an interface the architecture and quality model never '
      'mention', () {
    final doc = _load();
    final i = _add(doc, _interfaces, 'EIE-INTE-LST', 'EIE-INTE-MAIL');
    doc.setHeadline(i, 'Mail relay');
    final w = checkUsage(somSpecModel, {'m': doc}).warnings.single;
    expect('${w.code} ${w.path}', 'interfaceUnmentioned $i');
    expect(
      w.message,
      'the interface EIE-INTE-MAIL is not mentioned by the architecture '
      '(SOAT) or the quality model (QACM)',
    );
    // By id in the architecture, by its title in the quality model.
    doc.setContent(
      'SBP/solutionArchitectureAndTechnology/content',
      '${doc.content('SBP/solutionArchitectureAndTechnology/content')}\n\n'
          'Mails leave through `EIE-INTE-MAIL`.',
    );
    expect(
      checkUsage(somSpecModel, {'m': doc}).warnings.single.message,
      endsWith('not mentioned by the quality model (QACM)'),
    );
    doc.setContent(
      'SBP/qualityAndAcceptanceModel/content',
      '${doc.content('SBP/qualityAndAcceptanceModel/content')}\n\n'
          'The mail relay is load-tested.',
    );
    expect(_report(doc), isEmpty);
  });

  test('US-4: a screen nothing navigates to', () {
    final doc = _load();
    final s = _add(doc, _screens, 'SCREN-ITEM-LST', 'SCREN-ITEM-ARCHIVE');
    expect(_report(doc), ['screenUnreached $s']);
    // A route of it that a transition targets reaches it.
    final r = _add(doc, _routes, 'SCRTEN-ROUT-LST', 'SCRTEN-ROUT-ARCHIVE');
    doc
      ..setFormField('$r/content', 'routeId', 'archive')
      ..setFormField('$r/content', 'screenId', 'SCREN-ITEM-ARCHIVE');
    expect(_report(doc), ['screenUnreached $s']);
    final t = _add(doc, _routes, 'SCTREN-TRAN-LST', 'SCTREN-TRAN-ARCHIVE');
    doc.setFormField('$t/content', 'targetRouteId', 'archive');
    expect(_report(doc), isEmpty);
  });

  test("US-5: a screen another screen's text names by its key is reached", () {
    final doc = _load();
    _add(doc, _screens, 'SCREN-ITEM-LST', 'SCREN-ITEM-ARCHIVE');
    final first = doc.listItems('$_screens/SCREN-ITEM-LST').first;
    doc.setFormField('$first/content', 'purpose', 'Links to `ARCHIVE`.');
    expect(_report(doc), isEmpty);
  });

  test('US-6: an operation no use-case step performs and no requirement '
      'names', () {
    final doc = _load();
    final o = _add(doc, _ops, 'SVOPE-OPER-LST', 'SVOPE-OPER-ARCHIVE-ORDER');
    doc.setFormField('$o/content', 'operationName', 'archiveOrder');
    expect(_report(doc), ['operationUnused $o']);
    doc.setContent(
      '$_fr1/content',
      '${doc.content('$_fr1/content') ?? ''}\n\nOld orders: `archiveOrder`.',
    );
    expect(_report(doc), isEmpty);
  });

  test('US-7: a rule no text names, and two rules with one title', () {
    final doc = _load();
    final a = _add(doc, _functions, 'BIRU-BUSI-LST', 'BIRU-BUSI-HOLD');
    doc.setHeadline(a, 'BR-1 — Held orders wait for review');
    expect(_report(doc), ['ruleUnnamed $a']);
    // Its number named in a requirement reaches it.
    doc.setContent(
      '$_fr1/content',
      '${doc.content('$_fr1/content') ?? ''}\n\nSee BR-1.',
    );
    expect(_report(doc), isEmpty);
    final b = _add(doc, _functions, 'BIRU-BUSI-LST', 'BIRU-BUSI-HOLD-AGAIN');
    doc.setHeadline(b, 'BR-2 — Held orders wait for review');
    expect(
      _report(doc),
      ['ruleUnnamed $b', 'ruleTitleDuplicate $b']..sort(
        (x, y) => usageWarningCodes
            .indexOf(x.split(' ').first)
            .compareTo(usageWarningCodes.indexOf(y.split(' ').first)),
      ),
    );
  });

  test('US-8: an acceptance criterion no test scenario cites', () {
    final doc = _load();
    final number = doc.headline(_fr1)!.trim().split(' ').first;
    final criteria = doc.listItems('$_fr1/acceptanceCriteria/ACE-CRIT-LST');
    expect(criteria.length, greaterThan(1));
    final t = _add(doc, _tests, 'TSSC-TEST-LST', 'TSSC-TEST-CAPTURE');
    doc.setFormField(
      '$t/TESCID',
      'description',
      'Covers $number AC-1 to AC-${criteria.length - 1}.',
    );
    List<String> fr1(SpecDocument d) => [
      for (final w in _report(d))
        if (w.contains('$_fr1/')) w,
    ];
    expect(fr1(doc), ['criterionUncited ${criteria.last}']);
    doc.setFormField(
      '$t/TESCID',
      'description',
      'Covers $number AC-1 to AC-${criteria.length}.',
    );
    expect(fr1(doc), isEmpty);
  });

  test('US-9: the citations of a text', () {
    expect(
      criterionCitations(
        'FR-1 AC-1, AC-3 and AC-5; TR-2 AC-2 to AC-4; FR-9 `ACE-CRIT-7`',
      ),
      {
        'FR-1 AC-1',
        'FR-1 AC-3',
        'FR-1 AC-5',
        'TR-2 AC-2',
        'TR-2 AC-3',
        'TR-2 AC-4',
        'FR-9 AC-7',
      },
    );
  });

  test('US-10: an entity without a function-to-data row, business object or '
      'glossary entry, and an actor without a glossary entry', () {
    final doc = _load();
    final row = _add(doc, _functions, 'FNDMX-MATR-LST', 'FNDMX-MATR-1');
    doc.setFormField('$row/content', 'entityName', 'Order');
    final bo = _add(
      doc,
      '$_idm/businessObjectModel',
      'BJOEN-OBJE-LST',
      'BJOEN-OBJE-ORDER',
    );
    doc.setHeadline(bo, 'Order with its lines (OrderLine)');
    final g = _add(
      doc,
      'SBP/glossaryAndAbbreviations',
      'GLENT-ENTR-LST',
      'GLENT-ENTR-ORDER',
    );
    doc.setFormField('$g/content', 'term', 'Order line');
    final r = checkUsage(somSpecModel, {'m': doc});
    final entity = [
      for (final w in r.warnings)
        if (w.code.startsWith('entity')) '${w.code} ${w.name}',
    ];
    // Order has all three (the term "Order line" names it as a whole word);
    // OrderLine a business object and an entry (as words); Customer and
    // Product none.
    expect(
      entity..sort(),
      [
        'entityWithoutFunctionRow Customer',
        'entityWithoutFunctionRow OrderLine',
        'entityWithoutFunctionRow Product',
        'entityWithoutBusinessObject Customer',
        'entityWithoutBusinessObject Product',
        'entityWithoutGlossaryEntry Customer',
        'entityWithoutGlossaryEntry Product',
      ]..sort(),
    );
    final actors = [
      for (final w in r.warnings)
        if (w.code == 'actorWithoutGlossaryEntry') w.path,
    ];
    expect(actors, hasLength(doc.listItems('$_actors/ACEN-ACTO-LST').length));
    // The actor ACT-01 Order Clerk, named without its number.
    doc.setFormField('$g/content', 'term', 'Order line; order clerks');
    expect(
      checkUsage(somSpecModel, {'m': doc}).warnings
          .where((w) => w.code == 'actorWithoutGlossaryEntry')
          .map((w) => w.path),
      isNot(contains('$_actors/ACEN-ACTO-LST-1')),
    );
  });

  test('US-13: a glossary term names an entity\'s name as words read alike: '
      'hyphens and punctuation as word breaks, case and runs of spaces '
      'ignored; a headline and a term are never read as one phrase', () {
    final doc = _load();
    final g = _add(
      doc,
      'SBP/glossaryAndAbbreviations',
      'GLENT-ENTR-LST',
      'GLENT-ENTR-ORDER',
    );
    List<String> unnamed() => [
      for (final w in checkUsage(somSpecModel, {'m': doc}).warnings)
        if (w.code == 'entityWithoutGlossaryEntry') w.name,
    ]..sort();
    // Before the reading alike, `Order-line` named Order but not OrderLine.
    doc.setFormField('$g/content', 'term', 'Order-line');
    expect(unnamed(), ['Customer', 'Product']);
    doc.setFormField('$g/content', 'term', 'ORDER  —  lines');
    expect(unnamed(), ['Customer', 'Product']);
    // The headline "Order" and the term "Line" do not make "order line".
    doc.setHeadline(g, 'Order');
    doc.setFormField('$g/content', 'term', 'Line');
    expect(unnamed(), ['Customer', 'OrderLine', 'Product']);
  });

  test('US-14: a glossary term names an actor read alike: `Order-clerk` '
      'names the actor ACT-01 Order Clerk', () {
    final doc = _load();
    final first = '$_actors/ACEN-ACTO-LST-1';
    expect(doc.headline(first), contains('Order Clerk'));
    final g = _add(
      doc,
      'SBP/glossaryAndAbbreviations',
      'GLENT-ENTR-LST',
      'GLENT-ENTR-CLERK',
    );
    List<String> unnamed() => [
      for (final w in checkUsage(somSpecModel, {'m': doc}).warnings)
        if (w.code == 'actorWithoutGlossaryEntry') w.path,
    ];
    doc.setFormField('$g/content', 'term', 'Clerk-order');
    expect(unnamed(), contains(first));
    doc.setFormField('$g/content', 'term', 'Order-clerk');
    expect(unnamed(), isNot(contains(first)));
  });

  test('US-11: a reviewed exception keeps a lead quiet; an unused one is '
      'reported', () {
    final doc = _load();
    final s = _add(doc, _systems, 'EXSYCO-SYST-LST', 'EXSYCO-SYST-MAIL');
    final exceptions = UsageException.parse('''
exceptions:
  - code: externalSystemUnused
    entry: EXSYCO-SYST-MAIL
    reason: reached by a mail link, outside the interfaces
  - code: screenUnreached
    entry: SCREN-ITEM-GONE
    reason: renamed since
''');
    final r = checkUsage(somSpecModel, {'m': doc}, exceptions: exceptions);
    expect(r.warnings, isEmpty);
    expect([for (final w in r.quieted) w.path], [s]);
    expect([for (final x in r.unused) x.entry], ['SCREN-ITEM-GONE']);
    expect(
      () => UsageException.parse(
        'exceptions: [{code: screenUnreached, entry: X}]',
      ),
      throwsFormatException,
    );
    expect(
      () => UsageException.parse(
        'exceptions: [{code: nope, entry: X, reason: y}]',
      ),
      throwsFormatException,
    );
  });

  test('US-12: the command reads checks/usage_exceptions.yaml and prints '
      'JSON', () {
    final root = Directory.systemTemp.createTempSync('spec_usage_');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/documents').createSync();
    Directory('${root.path}/checks').createSync();
    final doc = _load();
    _add(doc, _systems, 'EXSYCO-SYST-LST', 'EXSYCO-SYST-MAIL');
    final path = '${root.path}/documents/m.tomspecs.yaml';
    File(path)
        .writeAsStringSync(SpecDocumentYaml.encode(document: doc, tree: _tree));
    final out = _Sink();
    expect(runSpecChecks(['usage', '--json', path], out: out), 0);
    var report = jsonDecode(out.text) as Map<String, dynamic>;
    expect(report['format'], 'spec-usage');
    expect(report['counts']['externalSystemUnused'], 1);
    File('${root.path}/checks/usage_exceptions.yaml').writeAsStringSync('''
exceptions:
  - {code: externalSystemUnused, entry: EXSYCO-SYST-MAIL, reason: reviewed}
''');
    final again = _Sink();
    expect(runSpecChecks(['usage', '--json', path], out: again), 0);
    report = jsonDecode(again.text) as Map<String, dynamic>;
    expect(report['warnings'], isEmpty);
    expect(report['quieted'], 1);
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
