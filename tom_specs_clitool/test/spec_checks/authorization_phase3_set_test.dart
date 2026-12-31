/// `tomspecs :spec-authorization` over a Phase-3 document set (tom_specs
/// specauthz1): each list is read from the document that holds it —
/// operations from the Information Model, screens from the Experience Design
/// Specification, use cases from the Interaction Scenarios, roles,
/// entitlements and the role matrix from the Security & Access Specification,
/// the Blueprint where no document of the set holds one —; check J finds an
/// operation no caller screen admits a holder of; an input holding none of
/// the lists is reported (`nothingToCheck`, exit 2), never clean.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';

const _config = '''
platformOnlyKeys: []
roleKeys:
  admin: [app.users, app.webhooks, app.settings]
  clerk: [app.settings]
handlerRoles: {}
actorRoles:
  Administrator: [admin]
otherActorOperations: []
pendingQuestions: []
''';

/// The Information Model: two operations, each called by one screen.
String _ifm({String webhookScreens = 'SCREN-ITEM-SETTINGS'}) =>
    '''
document:
  IFM D03InformationModel:
    SVOPR serverOperationRegistry:
      SVOPE-OPER-LST operations:
        SVOPE-OPER-1:
          content: {operationName: listUsers}
          AZREQ authorization:
            content: {requirementKind: entitlement}
            AZREQ-ENTL entitlement: {patterns: app.users.listUsers}
          SVOCT controls: {callers: "UC-1", callerScreens: SCREN-ITEM-USERS}
        SVOPE-OPER-2:
          content: {operationName: saveWebhook}
          AZREQ authorization:
            content: {requirementKind: entitlement}
            AZREQ-ENTL entitlement: {patterns: app.webhooks.save}
          SVOCT controls: {callers: "-", callerScreens: "$webhookScreens"}
''';

/// The Experience Design Specification: the screens, their access and the
/// actions calling the operations; [settings] is the settings screen's
/// pattern.
String _xds({
  String settings = 'app.settings',
  String settingsKind = 'entitlement',
  String settingsAction = 'Saves a webhook (saveWebhook).',
}) =>
    '''
document:
  XDS D09ExperienceDesignSpecification:
    SCRDZ screens:
      SCRINV screenInventory:
        SCREN-ITEM-LST items:
          SCREN-ITEM-USERS:
            AZREQ authorization:
              content: {requirementKind: entitlement}
              AZREQ-ENTL entitlement: {patterns: app.users}
            SCAC actions:
              SCRAC-ITEM-LST items:
                SCRAC-ITEM-LIST:
                  content: {description: "Lists the users (listUsers)."}
          SCREN-ITEM-SETTINGS:
            AZREQ authorization:
              content: {requirementKind: $settingsKind}
              AZREQ-ENTL entitlement: {patterns: "$settings"}
            SCAC actions:
              SCRAC-ITEM-LST items:
                SCRAC-ITEM-SAVE:
                  content: {description: "$settingsAction"}
''';

const _isc = '''
document:
  ISC D04InteractionScenarios:
    INCA interactionCatalog:
      INEN-INTE-LST interactions:
        INEN-INTE-UC-1:
          INID identification: {primaryActor: Administrator}
          MASUSC mainSuccessScenario:
            MNSST-STEP-LST steps:
              MNSST-STEP-1:
                content: {actorAction: "Opens the user list", systemResponse: "Shows it", serverOperation: listUsers}
''';

const _sas = '''
document:
  SAS D05SecurityAccessSpecification:
    USAU userAuthorization:
      AZRO-ROLE-LST roleDefinitions:
        AZRO-ROLE-ADMIN: {content: {roleName: admin}}
        AZRO-ROLE-CLERK: {content: {roleName: clerk}}
      ENT-ENTI-LST entitlements:
        ENT-ENTI-USERS: {content: {entitlementName: app.users}}
        ENT-ENTI-WEBHOOKS: {content: {entitlementName: app.webhooks}}
        ENT-ENTI-SETTINGS: {content: {entitlementName: app.settings}}
    ROMA roleMatrix:
      content: |-
        | Entitlements | admin | clerk |
        | --- | --- | --- |
        | app.users | yes | — |
        | app.webhooks | yes | — |
        | app.settings | yes | yes |
''';

/// A Blueprint holding an operation registry of its own (one operation): a
/// set with the Information Model reads the operations from there.
const _sbp = '''
document:
  SBP D00SolutionBlueprint:
    INDM interfaceDesignAndModel:
      SVOPR serverOperations:
        SVOPE-OPER-LST operations:
          SVOPE-OPER-1:
            content: {operationName: blueprintOnly}
            AZREQ authorization:
              content: {requirementKind: public}
''';

/// A Phase 3 document holding none of the lists the check reads.
const _cla = '''
document:
  CLA D01CurrentLandscapeAssessment:
    CUBUPR currentBusinessProcesses:
      content: The processes as they are.
''';

CrossCheckReport _check(List<String> docs) =>
    crossCheckAuthorizationSet(docs, _config);

void main() {
  test('AZ-S1: each list is read from the Phase 3 document that holds it, '
      'and the checks run over them', () {
    final r = _check([
      _ifm(webhookScreens: 'SCREN-ITEM-USERS'),
      _xds(),
      _isc,
      _sas,
    ]);
    expect(r.sources, {
      'operations': 'IFM',
      'screens': 'XDS',
      'use cases': 'ISC',
      'roles': 'SAS',
      'entitlements': 'SAS',
      'role matrix': 'SAS',
    });
    expect([r.operations, r.screens, r.useCases], [2, 2, 1]);
    expect(r.nothingToCheck, isFalse);
  });

  test('AZ-S2: a Phase 3 document is read before the Blueprint; the '
      'Blueprint answers what no document of the set holds', () {
    final r = _check([_sbp, _ifm(), _xds()]);
    expect(r.sources['operations'], 'IFM');
    expect(r.operations, 2, reason: "the IFM's two, not the Blueprint's one");
    expect(_check([_sbp, _xds()]).sources['operations'], 'SBP');
  });

  test('AZ-S3: the checks compare across documents: an action calling an '
      'operation the screen\'s roles cannot reach is reported (B)', () {
    final r = _check([
      _ifm(),
      _xds().replaceFirst(
        '              content: {requirementKind: entitlement}\n'
            '              AZREQ-ENTL entitlement: {patterns: app.users}',
        '              content: {requirementKind: role}\n'
            '              AZREQ-ROLE role: {roles: clerk}',
      ),
      _sas,
    ]);
    expect(r.findings['B screen actions'], [
      contains('USERS SCRAC-ITEM-LIST: listUsers'),
    ]);
  });

  group('AZ-J: every entitlement operation has a caller screen admitting a '
      'holder of its entitlement', () {
    test('AZ-J1: a settings screen that keeps the webhooks right out is '
        'reported', () {
      final r = _check([_ifm(), _xds(), _sas]);
      expect(r.findings['J screen access'], [
        'saveWebhook (entitlement app.webhooks.save): no caller screen admits '
            'a holder of its entitlement — SETTINGS (entitlement app.settings)',
      ]);
    });

    test('AZ-J2: a pattern sharing the key path admits it, in either '
        'direction, a wildcard read as its key', () {
      for (final p in [
        'app.webhooks',
        'app.webhooks.save',
        'app.webhooks.save.retry',
        'app.webhooks.*',
        'app.settings, app.webhooks',
      ]) {
        expect(
          _check([_ifm(), _xds(settings: p), _sas]).findings['J screen access'],
          isEmpty,
          reason: p,
        );
      }
      expect(
        _check([_ifm(), _xds(settings: 'app.web'), _sas])
            .findings['J screen access'],
        hasLength(1),
        reason: 'app.web is no key path of app.webhooks',
      );
    });

    test('AZ-J3: a screen of another access kind admits every holder', () {
      expect(
        _check([_ifm(), _xds(settingsKind: 'authenticated'), _sas])
            .findings['J screen access'],
        isEmpty,
      );
    });

    test('AZ-J4: an operation no screen of the set calls is not reported '
        '(its callers are check F\'s)', () {
      expect(
        _check([
          _ifm(webhookScreens: 'SCREN-ITEM-ELSEWHERE'),
          _xds(settingsAction: 'Saves the settings.'),
          _sas,
        ]).findings['J screen access'],
        isEmpty,
      );
    });
  });

  group('AZ-E: an input holding none of the lists', () {
    test('AZ-E1: is reported as nothing to check, with no finding', () {
      final r = _check([_cla]);
      expect(r.nothingToCheck, isTrue);
      expect(r.sources, isEmpty);
      expect(r.total, 0);
    });

    late Directory tmp;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('azset_');
      Directory('${tmp.path}/checks').createSync();
      File('${tmp.path}/checks/authorization_cross_check.yaml')
          .writeAsStringSync(_config);
      Directory('${tmp.path}/documents').createSync();
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    (int, String, String) run(List<String> args) {
      final out = _Sink(), err = _Sink();
      final code = runSpecChecks(args, out: out, err: err);
      return (code, out.text, err.text);
    }

    String doc(String name, String yaml) {
      final f = File('${tmp.path}/documents/$name')..writeAsStringSync(yaml);
      return f.path;
    }

    test('AZ-E2: the command refuses it (exit 2, nothingToCheck), never '
        'clean', () {
      final (code, out, err) = run([
        'authorization',
        doc('x.cla.tomspecs.yaml', _cla),
      ]);
      expect(code, 2);
      expect(err, contains('nothingToCheck'));
      expect(out, isNot(contains('SUMMARY')));
    });

    test('AZ-E3: --spec-root reads its documents/ as the set; an empty '
        'documents/ is nothing to check', () {
      expect(run(['--spec-root', tmp.path, 'authorization']).$1, 2);
      doc('x.ifm.tomspecs.yaml', _ifm());
      doc('x.xds.tomspecs.yaml', _xds());
      doc('x.sas.tomspecs.yaml', _sas);
      final (code, out, _) = run(['--spec-root', tmp.path, 'authorization']);
      expect(code, 1, reason: 'J reports saveWebhook');
      expect(
        out,
        contains(
          'LISTS operations from IFM, screens from XDS, roles from SAS, '
          'entitlements from SAS, role matrix from SAS',
        ),
      );
      expect(out, contains('## J screen access: 1 finding(s)'));
    });
  });
}

/// An [IOSink] collecting what is written.
class _Sink implements IOSink {
  final _b = StringBuffer();
  String get text => '$_b';
  @override
  void write(Object? object) => _b.write(object);
  @override
  void writeln([Object? object = '']) => _b.writeln(object);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
