/// `tomspecs :spec-authorization` checks G, H and I (spchk7): the role lists,
/// the entitlements and the process roles agree, each reported by document
/// path, on a small Blueprint with one thing changed per case.
@TestOn('vm')
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';

const _config = '''
platformOnlyKeys: []
roleKeys:
  admin: [app.users, app.audit]
  auditor: [app.audit]
handlerRoles: {}
actorRoles: {}
otherActorOperations: []
pendingQuestions: []
''';

const _authz = 'SBP/securityAndAccessModel/accessControl/authorization';
const _roma = 'SBP/securityAndAccessModel/accessControl/roleMatrix';
const _process =
    'SBP/targetOperatingModelConcept/organizationAndProcess/'
    'businessProcessDescriptions/processCatalog/BPREN-PROC-LST-1';

/// The Blueprint: two people (actor, user category, stakeholder each), two
/// roles in one group and the matrix, two entitlements, one operation and a
/// process with two roles. [patch] replaces one text of it.
String _blueprint([Map<String, String> patch = const {}]) {
  var y = '''
document:
  SBP D00SolutionBlueprint:
    INSC introductionAndScope:
      SYDSC systemDescription:
        UCE-USER-LST userCategories:
          UCE-USER-ADMIN: {headline: Administrator}
          UCE-USER-AUDITOR: {headline: Auditor}
    STKG stakeholdersAndGovernance:
      STKRE-STAK-LST stakeholderRegister:
        STKRE-STAK-ADMIN: {headline: Administrator}
        STKRE-STAK-AUDITOR: {headline: Auditor}
    TOMC targetOperatingModelConcept:
      PSAAI processStepsAndActorInteractions:
        ACOV actorOverview:
          ACEN-ACTO-LST actors:
            ACEN-ACTO-ADMIN:
              headline: Administrator
              ACID identification: {actorKind: human}
            ACEN-ACTO-AUDITOR:
              headline: Auditor
              ACID identification: {actorKind: human}
            ACEN-ACTO-MAIL:
              headline: Mail service
              ACID identification: {actorKind: externalSystem}
      OAPC organizationAndProcess:
        BPDSC businessProcessDescriptions:
          PRCAT processCatalog:
            BPREN-PROC-LST processes:
              BPREN-PROC-REVIEW:
                PRRO roles:
                  PCROL-ROLE-LST roles:
                    PCROL-ROLE-1: {headline: Administrators}
                    PCROL-ROLE-2: {headline: Lead auditor}
    INDM interfaceDesignAndModel:
      SVOPR serverOperations:
        SVOPE-OPER-LST operations:
          SVOPE-OPER-1:
            content: {operationName: listUsers, content: "- **Called by:** none"}
            AZREQ authorization:
              content: {requirementKind: entitlement}
              AZREQ-ENTL entitlement: {patterns: app.users.listUsers}
    SAAM securityAndAccessModel:
      ACCM accessControl:
        USAU authorization:
          AZRO-ROLE-LST roleDefinitions:
            AZRO-ROLE-ADMIN: {content: {roleName: admin}}
            AZRO-ROLE-AUDITOR: {content: {roleName: auditor}}
          AZGR-GROU-LST groups:
            AZGR-GROU-ALL:
              ROLREF-CONT-LST containedRoles:
                ROLREF-CONT-ADMIN: {content: {roleName: admin}}
                ROLREF-CONT-AUDITOR: {content: {roleName: auditor}}
          ENT-ENTI-LST entitlements:
            ENT-ENTI-USERS: {content: {entitlementName: app.users}}
            ENT-ENTI-AUDIT: {content: {entitlementName: app.audit}}
        ROMA roleMatrix:
          content: |-
            | Entitlements | admin | auditor |
            | --- | --- | --- |
            | app.users | yes | — |
            | app.audit | yes | yes |

            A key covers its sub-keys: `app.users.listUsers`.
''';
  patch.forEach((from, to) {
    expect(from.allMatches(y).length, 1, reason: 'expected once: $from');
    y = y.replaceFirst(from, to);
  });
  return y;
}

CrossCheckReport _check([Map<String, String> patch = const {}]) =>
    crossCheckAuthorization(_blueprint(patch), _config);

void main() {
  test('AZ-G1: the Blueprint agrees: no finding, no warning', () {
    final r = _check();
    expect(r.findings.values.expand((l) => l), isEmpty);
    expect(r.warnings.values.expand((l) => l), isEmpty);
    expect(r.total, 0);
  });

  test('AZ-G2: actors, user categories and stakeholders name the same '
      'people (warnings)', () {
    final r = _check({
      'UCE-USER-AUDITOR: {headline: Auditor}':
          'UCE-USER-AUDITOR: {headline: Inspector}',
    });
    expect(r.total, 0);
    expect(r.warnings['G role lists'], [
      'SBP/targetOperatingModelConcept/processStepsAndActorInteractions/'
          'actorOverview/ACEN-ACTO-LST-2: the human actor "auditor" is no '
          'user category',
      'SBP/introductionAndScope/systemDescription/UCE-USER-LST-2: the user '
          'category "inspector" is no human actor',
      'SBP/introductionAndScope/systemDescription/UCE-USER-LST-2: '
          '"inspector" is not in the stakeholder register (STKRE)',
    ]);
  });

  test('AZ-G3: role definitions, groups, matrix columns and roleKeys agree '
      '(warnings)', () {
    final r = crossCheckAuthorization(
      _blueprint({
        'ROLREF-CONT-AUDITOR: {content: {roleName: auditor}}':
            'ROLREF-CONT-AUDITOR: {content: {roleName: reviewer}}',
        '| Entitlements | admin | auditor |':
            '| Entitlements | admin | checker |',
      }).replaceFirst('A key covers', 'The key covers'),
      _config.replaceFirst('  auditor: [app.audit]\n', '  ops: [app.audit]\n'),
    );
    expect(r.total, 0);
    expect(r.warnings['G role lists'], [
      '$_authz/AZGR-GROU-LST-1/ROLREF-CONT-LST-2: the role group names '
          'reviewer, no defined role',
      '$_roma: the role matrix has a column checker, no defined role',
      '$_authz/AZRO-ROLE-LST-2: the role auditor is in no role group',
      '$_authz/AZRO-ROLE-LST-2: the role auditor has no column in the role '
          'matrix and its text does not name it',
      "$_authz/AZRO-ROLE-LST-2: the role auditor is not in the role model's "
          'roleKeys',
      'checks/authorization_cross_check.yaml roleKeys: ops is no defined role '
          '(AZRO)',
    ]);
  });

  test('AZ-H1: the keys the requirements and the matrix text name are '
      'entitlements (findings)', () {
    final r = _check({
      'patterns: app.users.listUsers': 'patterns: app.people.listUsers',
      '`app.users.listUsers`': '`app.users.listUsers`, `app.reports`',
    });
    expect(r.findings['H entitlements'], [
      'SBP/interfaceDesignAndModel/serverOperations/SVOPE-OPER-LST-1/'
          'authorization/entitlement: the operation listUsers requires '
          'app.people.listUsers, which is no entitlement of the list nor a '
          'sub-key of one',
      '$_roma: the role matrix names app.reports, which is no entitlement of '
          'the list nor a sub-key of one',
    ]);
    // No role holds the unlisted key either (check A).
    expect(r.findings['A operations reachable'], hasLength(1));
  });

  test("AZ-H2: the matrix's key table names exactly the entitlement list "
      '(findings)', () {
    final r = _check({
      '| app.audit | yes | yes |': '| app.audits | yes | yes |',
    });
    expect(r.findings['H entitlements'], [
      "$_roma: the role matrix's key table names app.audits, which the "
          'entitlement list does not hold',
      "$_authz/ENT-ENTI-LST-2: the entitlement app.audit is not in the role "
          "matrix's key table",
    ]);
  });

  test('AZ-H3: a key the role model lists as no key passes', () {
    final r = crossCheckAuthorization(
      _blueprint({'`app.users.listUsers`': '`app.read`'}),
      '${_config}notEntitlements: [app.read]\n',
    );
    expect(r.findings['H entitlements'], isEmpty);
  });

  test("AZ-I1: a process role's title names an actor, a user category, a "
      'stakeholder or a role (warnings)', () {
    final r = _check();
    // "Administrators" names the actor Administrator; "Lead auditor" names
    // the role auditor.
    expect(r.warnings['I process roles'], isEmpty);
    final changed = _check({
      'PCROL-ROLE-2: {headline: Lead auditor}':
          'PCROL-ROLE-2: {headline: Campaign owner}',
    });
    expect(changed.total, 0);
    expect(changed.warnings['I process roles'], [
      '$_process/roles/PCROL-ROLE-LST-2: the process role "campaign owner" '
          'names no actor, user category, stakeholder or role',
    ]);
  });
}
