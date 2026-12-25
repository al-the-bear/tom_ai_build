// The Blueprint's upper-level lists held to the lower levels they sum up:
// each requirement in scope once, every handler declared and named, every
// caller screen holding the action that calls its operation.
//
// Three lists cannot be derived item by item: their items group or select what
// the lower levels hold, and carry prose no source gives. So they are checked,
// and nothing is written:
//
// - the in-scope items (`SIE-INSC-LST`): every requirement (`FRE`, `TERQ`,
//   `SECRQ`, `ORRQ`) is named by exactly one in-scope item's
//   `relatedRequirements`;
// - the access handler registry (`AZHAN-HAND-LST`): every handler a custom
//   authorization requirement names (`AZREQ-CUST.handler`,
//   `AZLVL-CUST.handler`) is declared, and every declared handler is named;
// - the screen actions (`SCRAC`): an operation whose controls name a screen
//   among its caller screens (`SVOCT.callerScreens`) is named by an action of
//   that screen (`SCRAC.operations`), and the other way round.
//
// The fourth list of the finding, the operations that ask step-up
// (`SUAP > SUOPE-OPER-LST`), is derived from the operations' controls and
// reported item by item by the link checks (`derivedItemMissing`).
//
// It reads the decoded document: the rules are about items and the ids their
// form fields hold.
import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_list_order.dart';
import '../spec_reflection.dart';

/// One broken rule, with the id it concerns.
class BlueprintCoverageFinding {
  /// Binds the broken rule, the id it concerns and the message.
  const BlueprintCoverageFinding(this.rule, this.id, this.message);

  /// `scopeUnassigned`, `scopeAssignedTwice`, `handlerUndeclared`,
  /// `handlerUnused`, `actionMissing` or `callerScreenMissing`.
  final String rule;

  /// The id the finding concerns: the requirement, the handler, or the
  /// operation.
  final String id;

  /// What is wrong, phrased to follow the id.
  final String message;

  /// The finding as JSON: `rule`, `id`, `message`.
  Map<String, String> toJson() => {'rule': rule, 'id': id, 'message': message};

  @override
  String toString() => '$rule [$id] — $message';
}

/// The figures the check found, for the summary line, and its findings.
class BlueprintCoverageReport {
  /// Binds the figures and the findings.
  BlueprintCoverageReport({
    required this.requirements,
    required this.inScopeItems,
    required this.handlers,
    required this.operations,
    required this.screenActions,
    required this.findings,
  });

  /// The requirements (`FRE`, `TERQ`, `SECRQ`, `ORRQ` items).
  final int requirements;

  /// The in-scope items (`SIE-INSC-LST`).
  final int inScopeItems;

  /// The declared access handlers (`AZHAN`).
  final int handlers;

  /// The server operations (`SVOPE`).
  final int operations;

  /// The screen actions (`SCRAC`).
  final int screenActions;

  /// Every broken rule, grouped by rule in the order the check runs them.
  final List<BlueprintCoverageFinding> findings;

  /// The report as JSON.
  Map<String, Object> toJson() => {
    'requirements': requirements,
    'inScopeItems': inScopeItems,
    'handlers': handlers,
    'operations': operations,
    'screenActions': screenActions,
    'findings': [for (final f in findings) f.toJson()],
  };
}

/// Checks the upper-level lists of the Blueprint [doc] (over [model]) against
/// the lower levels they sum up. A list the document does not hold gives no
/// finding.
BlueprintCoverageReport checkBlueprintCoverage(
  SpecModel model,
  SpecDocument doc,
) {
  final refl = SpecReflection(model);
  // The items of every list whose element class has [classId], by the
  // container's id (`<classId>-<FIELD>-LST`).
  List<String> itemsOf(String classId, {String? container}) => [
    for (final list in doc.listPaths)
      if (_containerId(list) case final id?
          when id.split('-').first == classId &&
              (container == null || id == container))
        ...doc.listItems(list),
  ];
  String idOf(String item) => specItemId(refl, doc, item);
  String form(String path, String field) =>
      (doc.formField(path, field) ?? '').trim();
  List<String> ids(String value) => [
    for (final s in value.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  final findings = <BlueprintCoverageFinding>[];

  // 1. Every requirement in exactly one in-scope item.
  final requirements = [
    for (final c in const ['FRE', 'TERQ', 'SECRQ', 'ORRQ'])
      for (final item in itemsOf(c)) idOf(item),
  ];
  final inScope = itemsOf('SIE', container: 'SIE-INSC-LST');
  if (inScope.isNotEmpty) {
    final owners = <String, List<String>>{};
    for (final item in inScope) {
      for (final r in ids(
        form('$item/content', 'relatedRequirements'),
      ).toSet()) {
        owners.putIfAbsent(r, () => []).add(idOf(item));
      }
    }
    for (final r in requirements) {
      final of = owners[r] ?? const <String>[];
      if (of.isEmpty) {
        findings.add(
          BlueprintCoverageFinding(
            'scopeUnassigned',
            r,
            'is named by no in-scope item (SIE-INSC-LST relatedRequirements)',
          ),
        );
      } else if (of.length > 1) {
        findings.add(
          BlueprintCoverageFinding(
            'scopeAssignedTwice',
            r,
            'is named by the in-scope items ${of.join(', ')}',
          ),
        );
      }
    }
  }

  // 2. The handler registry and the handlers named.
  final declared = <String>{
    for (final item in itemsOf('AZHAN')) form('$item/content', 'handlerName'),
  }..remove('');
  final named = <String, List<String>>{};
  for (final p in doc.formPaths) {
    final last = p.split('/').last;
    if (last != 'AZREQ-CUST' && last != 'AZLVL-CUST') continue;
    final h = form(p, 'handler');
    if (h.isEmpty) continue;
    named.putIfAbsent(h, () => []).add(p);
  }
  if (declared.isNotEmpty || named.isNotEmpty) {
    for (final e in named.entries) {
      if (declared.contains(e.key)) continue;
      findings.add(
        BlueprintCoverageFinding(
          'handlerUndeclared',
          e.key,
          'is named at ${e.value.length} place(s) (${e.value.first}) but the '
              'access handler registry (AZHAN-HAND-LST) does not declare it',
        ),
      );
    }
    for (final h in declared.toList()..sort()) {
      if (named.containsKey(h)) continue;
      findings.add(
        BlueprintCoverageFinding(
          'handlerUnused',
          h,
          'is declared in the access handler registry, but no custom '
              'authorization requirement names it',
        ),
      );
    }
  }

  // 3. Operations and the screen actions that call them.
  final operations = itemsOf('SVOPE');
  final screens = itemsOf('SCREN');
  final actions = itemsOf('SCRAC');
  // Screen id → the operations its actions name.
  final called = <String, Set<String>>{};
  for (final action in actions) {
    final screen = screens
        .where((s) => action.startsWith('$s/'))
        .fold<String?>(
          null,
          (best, s) => best == null || s.length > best.length ? s : best,
        );
    if (screen == null) continue;
    called
        .putIfAbsent(idOf(screen), () => {})
        .addAll(ids(form('$action/content', 'operations')));
  }
  // Operation name → the screens its controls name.
  final callers = <String, Set<String>>{};
  for (final op in operations) {
    final name = form('$op/content', 'operationName');
    if (name.isEmpty) continue;
    callers[name] = ids(form('$op/SVOCT', 'callerScreens')).toSet();
  }
  for (final e in callers.entries) {
    for (final screen in e.value.toList()..sort()) {
      if (called[screen]?.contains(e.key) ?? false) continue;
      findings.add(
        BlueprintCoverageFinding(
          'actionMissing',
          e.key,
          'names $screen among its caller screens, but no action of $screen '
              'names it (SCRAC.operations)',
        ),
      );
    }
  }
  for (final e in called.entries) {
    for (final op in e.value.toList()..sort()) {
      final screensOf = callers[op];
      if (screensOf == null || screensOf.contains(e.key)) continue;
      findings.add(
        BlueprintCoverageFinding(
          'callerScreenMissing',
          op,
          'is called by an action of ${e.key}, but its caller screens '
              '(SVOCT.callerScreens) do not name ${e.key}',
        ),
      );
    }
  }

  return BlueprintCoverageReport(
    requirements: requirements.length,
    inScopeItems: inScope.length,
    handlers: declared.length,
    operations: operations.length,
    screenActions: actions.length,
    findings: findings,
  );
}

/// The container id a list path ends in (`…/SVOPE-OPER-LST` → `SVOPE-OPER-LST`).
String? _containerId(String list) {
  final last = list.split('/').last;
  return last.endsWith('-LST') ? last : null;
}
