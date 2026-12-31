// The authorization cross-check of a project's specification: the operation
// registry, the role matrix, the screens and the use cases must agree. It
// reads a Solution Blueprint, or a document set, each list from the document
// that holds it: in Phase 3 the operations from the Information Model, the
// screens from the Experience Design Specification, the use cases from the
// Interaction Scenarios and the roles, entitlements and role matrix from the
// Security & Access Specification (a Phase 3 document holds a pair's section
// directly under its root); the Blueprint where no document of the set does.
//
// Ten checks, each answering one question:
//
//   A  every operation is reachable by some role, and every custom handler an
//      operation names is in the handler table of `INDM > SVOPR` (and back);
//   B  every screen action's operation is reachable by a role the screen admits;
//   C  every use-case step's operation is reachable by the step's actor — or
//      the step names another actor, or waits for an open question;
//   D  the step-up default list of `SUAP` and the operations' safeguards agree;
//   E  the four-eyes default list of `ROMA` and the safeguards agree;
//   F  each operation's callers name exactly the screens whose actions call
//      it (its controls' `callerScreens` references, else the screens its
//      callers text names) and every use case whose steps name it (its
//      controls' `callers` field, else the preamble's "Called by" line);
//   G  the role lists agree (warnings): the actors, the user categories and
//      the stakeholder register name the same people; the role definitions,
//      the role groups, the role matrix's columns and the role model's
//      `roleKeys` name the same roles;
//   H  the entitlements agree: every key the authorization requirements and
//      the role matrix's text name is an entitlement of the list (or a sub-key
//      of one), and the role matrix's key table names exactly the list;
//   I  every process role's title names an actor, a user category, a
//      stakeholder or a role (warnings);
//   J  every operation with an entitlement requirement has at least one
//      caller screen whose access requirement admits a holder of that
//      entitlement: a screen of another access kind, or one whose patterns
//      share a key path with the operation's (one covers the other).
//
// G, H and I report by document path. An input that holds none of the lists
// the checks read is reported as such ([CrossCheckReport.nothingToCheck]),
// never as a clean result.
//
// The role model the check reads the Blueprint with — which keys each role
// can hold, which roles a custom handler admits, which roles an actor acts
// in — is the project's `<spec-root>/checks/authorization_cross_check.yaml`,
// read by `spec_checks authorization`.
import 'package:yaml/yaml.dart';

import 'sbp_tree.dart';

/// The authorization requirement of an operation or screen.
class Access {
  /// Binds the requirement kind, its entitlement keys, its roles and its
  /// custom handler.
  Access(this.kind, this.keys, this.roles, this.handler);

  /// `public`, `authenticated`, `role`, `entitlement` or `custom`.
  final String kind;

  /// The entitlement key patterns of an `entitlement` requirement
  /// (`AZREQ-ENTL > patterns`), empty for the other kinds.
  final List<String> keys;

  /// The roles of a `role` requirement (`AZREQ-ROLE > roles`), empty for the
  /// other kinds.
  final List<String> roles;

  /// The handler name of a `custom` requirement (`AZREQ-CUST > handler`),
  /// `''` for the other kinds.
  final String handler;

  /// Reads an `AZREQ` section; a missing or non-mapping section gives an
  /// access of kind `''` that no role reaches.
  static Access of(Object? azreq) {
    if (azreq is! YamlMap) return Access('', const [], const [], '');
    final kind = field(azreq['content'], 'requirementKind');
    List<String> split(String text) => text
        .split(RegExp(r'[,\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final keys = split(field(child(azreq, 'AZREQ-ENTL'), 'patterns'));
    final roles = split(field(child(azreq, 'AZREQ-ROLE'), 'roles'));
    final handler = field(child(azreq, 'AZREQ-CUST'), 'handler');
    return Access(kind, keys, roles, handler);
  }

  /// The kind followed by its keys, else its roles, else its handler, as the
  /// findings quote it (e.g. `entitlement orders.read`).
  String describe() =>
      '$kind ${keys.isNotEmpty
              ? keys.join(', ')
              : roles.isNotEmpty
              ? roles.join(', ')
              : handler}'
          .trim();
}

/// A server operation of the operation registry (`INDM > SVOPR`).
class Operation {
  /// Binds the operation's name, access, "Called by" and "Safeguards" lines
  /// and its whole preamble.
  Operation(
    this.name,
    this.access,
    this.calledBy,
    this.safeguards,
    this.preamble, {
    this.callerScreens = const {},
  });

  /// The operation name (`operationName`).
  final String name;

  /// The operation's authorization requirement (its `AZREQ`).
  final Access access;

  /// Who calls the operation, whitespace collapsed: its controls' `callers`
  /// field (`SVOCT`) when filled, else the preamble's `**Called by:**` line,
  /// which says the same in prose; `''` when neither is there.
  final String calledBy;

  /// The screens its controls' `callerScreens` reference field names (`SCREN`
  /// ids without their `SCREN-ITEM-` stem); empty when the field is not
  /// filled, and the screens are then read from [calledBy].
  final Set<String> callerScreens;

  /// The text of the preamble's `**Safeguards:**` line, whitespace collapsed;
  /// `''` when the line is missing.
  final String safeguards;

  /// The operation's prose preamble (its `content` field) as written.
  final String preamble;
}

/// A screen of the screen inventory (`XID > XCS > SCRDZ > SCRINV`).
class Screen {
  /// Binds the screen's name, access and actions.
  Screen(this.name, this.access, this.actions);

  /// The screen id, the list item id without its `SCREN-ITEM-` prefix.
  final String name;

  /// The screen's authorization requirement (its `AZREQ`).
  final Access access;

  /// Action id -> the operations its description names.
  final Map<String, Set<String>> actions;
}

/// A use-case step (main success scenario or extension) that names a server
/// operation.
class Step {
  /// Binds the step's operation, its actor text and its list item id.
  Step(this.operation, this.actorText, this.id);

  /// The operation the step names (`serverOperation`).
  final String operation;

  /// The step's actor action and system response (an extension step's
  /// action and response), joined by ` // `.
  final String actorText;

  /// The step's list item id.
  final String id;
}

/// A use case of the use-case catalogue (`TOMC > PSAAI > INCA`).
class UseCase {
  /// Binds the use case's name, primary actor, named operations and steps.
  UseCase(this.name, this.actor, this.operations, this.steps);

  /// The use case id, the list item id without its `INEN-INTE-` prefix.
  final String name;

  /// The primary actor (`INID > primaryActor`).
  final String actor;

  /// Every operation named by a `serverOperation` anywhere in the use case.
  final Set<String> operations;

  /// The steps that name an operation, main scenario first, then extensions.
  final List<Step> steps;
}

/// The check's result: findings per check, warnings per check, and the two
/// informational lists.
class CrossCheckReport {
  /// The findings of each check, keyed by its name in [checks].
  final Map<String, List<String>> findings = {
    for (final c in checks) c: <String>[],
  };

  /// The warnings of each warning check, keyed by its name in
  /// [warningChecks]; they leave the exit code alone.
  final Map<String, List<String>> warnings = {
    for (final c in warningChecks) c: <String>[],
  };

  /// The use-case steps check C let pass because another actor than the
  /// primary one performs them (informational).
  final List<String> otherActor = [];

  /// The use-case steps check C let pass because they wait for an open
  /// question of the role model (informational).
  final List<String> pending = [];

  /// The number of operations in the operation registry.
  int operations = 0;

  /// The number of screens in the screen inventory.
  int screens = 0;

  /// The number of use cases in the use-case catalogue.
  int useCases = 0;

  /// The lists the input held, each with the document it was read from
  /// (`operations` -> `IFM`), in the order the check reads them; empty when
  /// the input holds none of them.
  final Map<String, String> sources = {};

  /// Whether the input holds none of the lists the checks read (operations,
  /// screens, use cases, roles, entitlements, the role matrix): the checks
  /// then compare nothing, and a clean result would read like a pass.
  bool get nothingToCheck => sources.isEmpty;

  /// The names of the checks that report findings, in report order.
  static const checks = [
    'A operations reachable',
    'B screen actions',
    'C use cases',
    'D step-up',
    'E four-eyes',
    'F called by',
    'H entitlements',
    'J screen access',
  ];

  /// The names of the checks that report warnings, in report order.
  static const warningChecks = ['G role lists', 'I process roles'];

  /// The number of findings over all checks.
  int get total => findings.values.fold(0, (n, l) => n + l.length);

  /// The number of warnings over all warning checks.
  int get warningTotal => warnings.values.fold(0, (n, l) => n + l.length);
}

/// The role model of a project's
/// `<spec-root>/checks/authorization_cross_check.yaml`.
class RoleModel {
  /// Binds the expanded role keys, handler roles and actor roles, the
  /// operations other actors perform and the pending questions.
  RoleModel(
    this.roleKeys,
    this.handlerRoles,
    this.actorRoles,
    this.otherActorOperations,
    this.pendingQuestions, {
    this.notEntitlements = const {},
  });

  /// The entitlement keys each role holds (`roleKeys`), with
  /// `platformOnlyKeys` and `tenantKeys` expanded.
  final Map<String, Set<String>> roleKeys;

  /// The roles each custom authorization handler admits (`handlerRoles`).
  final Map<String, Set<String>> handlerRoles;

  /// The roles each use-case actor acts in (`actorRoles`).
  final Map<String, Set<String>> actorRoles;

  /// The operations check C accepts from any actor (`otherActorOperations`).
  final Set<String> otherActorOperations;

  /// The open question ids (`BQ-<n>`) a use-case step may wait for
  /// (`pendingQuestions`).
  final List<String> pendingQuestions;

  /// The keys a text names as what is no key (a rejected design, a
  /// counter-example), which check H passes (`notEntitlements`, optional).
  final Set<String> notEntitlements;

  /// The role names, in the order of `roleKeys`.
  List<String> get roles => roleKeys.keys.toList();

  /// Reads the config, expanding `platformOnlyKeys`, `tenantKeys` and `allBut:`
  /// against the keys the Blueprint uses ([allKeys]).
  static RoleModel parse(String configYaml, Set<String> allKeys) {
    final cfg = loadYaml(configYaml) as YamlMap;
    final platformOnly = {
      for (final k in cfg['platformOnlyKeys'] as YamlList) '$k',
    };
    final tenant = allKeys.difference(platformOnly);
    final roleKeys = <String, Set<String>>{};
    (cfg['roleKeys'] as YamlMap).forEach((role, keys) {
      final set = <String>{};
      for (final k in keys as YamlList) {
        if (k == 'platformOnlyKeys') {
          set.addAll(platformOnly);
        } else if (k == 'tenantKeys') {
          set.addAll(tenant);
        } else {
          set.add('$k');
        }
      }
      roleKeys['$role'] = set;
    });
    final roles = roleKeys.keys.toSet();
    Set<String> roleSet(Object? v) => v is YamlMap
        ? roles.difference({for (final r in v['allBut'] as YamlList) '$r'})
        : {for (final r in v as YamlList) '$r'};
    final handlers = <String, Set<String>>{};
    (cfg['handlerRoles'] as YamlMap).forEach(
      (h, v) => handlers['$h'] = roleSet(v),
    );
    final actors = <String, Set<String>>{};
    (cfg['actorRoles'] as YamlMap).forEach((a, v) => actors['$a'] = roleSet(v));
    return RoleModel(
      roleKeys,
      handlers,
      actors,
      {for (final o in cfg['otherActorOperations'] as YamlList) '$o'},
      [for (final q in cfg['pendingQuestions'] as YamlList) '$q'],
      notEntitlements: {
        for (final k in (cfg['notEntitlements'] as YamlList?) ?? const []) '$k',
      },
    );
  }

  /// The roles an access requirement admits.
  Set<String> reach(Access access) {
    switch (access.kind) {
      case 'public':
        return roles.toSet();
      case 'authenticated':
        return roles.toSet()..remove('operations');
      case 'role':
        return access.roles.toSet();
      case 'entitlement':
        // A key covers every key below it (a rule such as FR-26): for example
        // a role holding `orders` reaches an operation that requires
        // `orders.read`.
        bool covers(String held, String required) =>
            required == held || required.startsWith('$held.');
        return {
          for (final r in roles)
            if (access.keys.any((k) => roleKeys[r]!.any((h) => covers(h, k))))
              r,
        };
      case 'custom':
        return handlerRoles[access.handler] ?? <String>{};
    }
    return <String>{};
  }
}

final RegExp _word = RegExp(r'\b([a-z]\w+)\b');
final RegExp _backticked = RegExp(r'`(\w+)`');

String _line(String preamble, String label) {
  final m = RegExp(
    r'- \*\*' + label + r':\*\*(.*?)(?=\n- \*\*|\n\n|$)',
    dotAll: true,
  ).firstMatch(preamble);
  return m == null ? '' : m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
}

void _serverOperations(Object? node, Set<String> into) {
  if (node is YamlMap) {
    node.forEach((k, v) {
      if (k == 'serverOperation' &&
          v is String &&
          RegExp(r'^\w+$').hasMatch(v)) {
        into.add(v);
      }
      _serverOperations(v, into);
    });
  } else if (node is YamlList) {
    for (final v in node) {
      _serverOperations(v, into);
    }
  }
}

/// The documents the check reads, each section looked up in the document
/// that holds it.
class _Documents {
  _Documents(Iterable<String> yamlTexts)
    : _roots = [for (final t in yamlTexts) _root(t)]
        ..sort((a, b) => (a.path == 'SBP' ? 1 : 0) - (b.path == 'SBP' ? 1 : 0));

  /// The roots, the Phase 3 documents' before the Blueprint's.
  final List<SbpNode> _roots;

  static SbpNode _root(String yamlText) {
    final doc = (loadYaml(yamlText) as YamlMap)['document'] as YamlMap;
    final entry = doc.entries.first;
    return SbpNode(entry.value, '${entry.key}'.split(' ').first);
  }

  /// The section at the Blueprint path [sbpPath]: a Phase 3 document holds a
  /// pair's section directly under its root, so a tail of the path is looked
  /// up there (the longest first), and the whole path in the Blueprint; null
  /// when no document holds it.
  SbpNode? at(List<String> sbpPath) {
    for (final r in _roots) {
      if (r.path == 'SBP') {
        final n = r.at(sbpPath);
        if (n != null) return n;
        continue;
      }
      for (var i = 0; i < sbpPath.length; i++) {
        final n = r.at(sbpPath.sublist(i));
        if (n != null) return n;
      }
    }
    return null;
  }

  /// The id of the document [node]'s path starts with.
  static String documentOf(SbpNode node) => node.path.split('/').first;
}

/// Runs the checks over the Blueprint in [yamlText] with the role model in
/// [configYaml].
CrossCheckReport crossCheckAuthorization(String yamlText, String configYaml) =>
    crossCheckAuthorizationSet([yamlText], configYaml);

/// Runs the checks over a document set ([yamlTexts]: a Blueprint, Phase 3
/// documents, or both) with the role model in [configYaml]; each list is read
/// from the document that holds it, a Phase 3 document before the Blueprint.
CrossCheckReport crossCheckAuthorizationSet(
  Iterable<String> yamlTexts,
  String configYaml,
) {
  final docs = _Documents(yamlTexts);
  Object? held(List<String> path) => docs.at(path)?.node;
  final report = CrossCheckReport();
  void source(String list, List<String> path) {
    final n = docs.at(path);
    if (n != null && entriesOf(n.node).isNotEmpty) {
      report.sources[list] = _Documents.documentOf(n);
    }
  }

  source('operations', ['INDM', 'SVOPR', 'SVOPE-OPER-LST']);
  source('screens', ['XID', 'XCS', 'SCRDZ', 'SCRINV', 'SCREN-ITEM-LST']);
  source('use cases', ['TOMC', 'PSAAI', 'INCA', 'INEN-INTE-LST']);
  source('roles', ['SAAM', 'ACCM', 'USAU', 'AZRO-ROLE-LST']);
  source('entitlements', ['SAAM', 'ACCM', 'USAU', 'ENT-ENTI-LST']);
  source('role matrix', ['SAAM', 'ACCM', 'ROMA']);
  if (report.nothingToCheck) return report;

  // --- the registries ------------------------------------------------------
  final ops = <String, Operation>{};
  entriesOf(held(['INDM', 'SVOPR', 'SVOPE-OPER-LST'])).forEach((_, v) {
    final content = child(v, 'content');
    final name = field(content, 'operationName');
    final pre = field(content, 'content');
    // The structured field is read; the prose line only where it is empty
    // (the scripted check `operation_preamble` holds the two to each other).
    final callers = field(
      child(v, 'SVOCT'),
      'callers',
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    ops[name] = Operation(
      name,
      Access.of(child(v, 'AZREQ')),
      callers.isNotEmpty ? callers : _line(pre, 'Called by'),
      _line(pre, 'Safeguards'),
      pre,
      callerScreens: {
        for (final id in field(child(v, 'SVOCT'), 'callerScreens').split(','))
          if (id.trim().isNotEmpty) id.trim().replaceFirst('SCREN-ITEM-', ''),
      },
    );
  });
  final opNames = ops.keys.toSet();

  final screens = <String, Screen>{};
  entriesOf(held(['XID', 'XCS', 'SCRDZ', 'SCRINV', 'SCREN-ITEM-LST'])).forEach((
    k,
    v,
  ) {
    final actions = <String, Set<String>>{};
    entriesOf(at(v, ['SCAC', 'SCRAC-ITEM-LST'])).forEach((ak, av) {
      final description = field(child(av, 'content'), 'description');
      actions[ak] = {
        for (final m in _word.allMatches(description))
          if (opNames.contains(m.group(1))) m.group(1)!,
      };
    });
    final name = k.replaceFirst('SCREN-ITEM-', '');
    screens[name] = Screen(name, Access.of(child(v, 'AZREQ')), actions);
  });

  final useCases = <String, UseCase>{};
  entriesOf(held(['TOMC', 'PSAAI', 'INCA', 'INEN-INTE-LST'])).forEach((k, v) {
    final all = <String>{};
    _serverOperations(v, all);
    final steps = <Step>[];
    entriesOf(at(v, ['MASUSC', 'MNSST-STEP-LST'])).forEach((sk, st) {
      final c = child(st, 'content');
      final op = field(c, 'serverOperation');
      if (op.isNotEmpty) {
        steps.add(
          Step(
            op,
            '${_raw(c, 'actorAction')} // ${_raw(c, 'systemResponse')}',
            sk,
          ),
        );
      }
    });
    entriesOf(at(v, ['USCAEX', 'EXTEN-EXTE-LST'])).forEach((_, ev) {
      entriesOf(child(ev, 'EXTST-STEP-LST')).forEach((sk, st) {
        final c = child(st, 'content');
        final op = field(c, 'serverOperation');
        if (op.isNotEmpty) {
          steps.add(
            Step(op, '${_raw(c, 'action')} // ${_raw(c, 'response')}', sk),
          );
        }
      });
    });
    final name = k.replaceFirst('INEN-INTE-', '');
    useCases[name] = UseCase(
      name,
      field(child(v, 'INID'), 'primaryActor'),
      all,
      steps,
    );
  });
  report
    ..operations = ops.length
    ..screens = screens.length
    ..useCases = useCases.length;

  final allKeys = <String>{
    for (final o in ops.values) ...o.access.keys,
    for (final s in screens.values) ...s.access.keys,
  };
  final model = RoleModel.parse(configYaml, allKeys);
  void finding(String check, String message) =>
      report.findings[check]!.add(message);

  // --- A operations --------------------------------------------------------
  final svopr = textOf(child(held(['INDM', 'SVOPR']), 'content'));
  final handlerTable = svopr.contains('**Custom authorization handlers')
      ? svopr
            .split('**Custom authorization handlers')[1]
            .split('**Operations per area')
            .first
      : '';
  final handlers = [
    for (final m in RegExp(
      r'^\| `(\w+)` \|',
      multiLine: true,
    ).allMatches(handlerTable))
      m.group(1)!,
  ];
  ops.forEach((name, o) {
    if (model.reach(o.access).isEmpty) {
      finding(
        'A operations reachable',
        '$name: no role reaches it (${o.access.describe()})',
      );
    }
    final h = o.access.handler;
    if (h.isNotEmpty && !handlers.contains(h)) {
      finding(
        'A operations reachable',
        '$name: handler $h not in the SVOPR handler table',
      );
    }
  });
  for (final h in handlers) {
    if (!ops.values.any((o) => o.access.handler == h)) {
      finding(
        'A operations reachable',
        'handler $h in the table but used by no operation',
      );
    }
  }

  // --- B screens -----------------------------------------------------------
  screens.forEach((s, screen) {
    final sr = model.reach(screen.access);
    screen.actions.forEach((a, actionOps) {
      for (final o in actionOps) {
        if (sr.intersection(model.reach(ops[o]!.access)).isEmpty) {
          finding(
            'B screen actions',
            '$s $a: $o (${ops[o]!.access.describe()}) not reachable by any role admitted to the screen (${screen.access.kind})',
          );
        }
      }
    });
  });

  // --- C use cases ---------------------------------------------------------
  // Only meaningful when questions are pending: an empty list would match
  // every `BQ-` citation.
  final pendingPattern = RegExp(
    r'BQ-(' +
        model.pendingQuestions.map((q) => q.substring(3)).join('|') +
        r')\b',
  );
  final otherPattern = RegExp(
    r'\b(administrator|approver|service desk|service-desk|agent|job|scheduler|former|owner of the tenant|platform)\b',
    caseSensitive: false,
  );
  final selfPattern = RegExp(
    r'^\s*The (application owner|user|end user|person)\b',
  );
  useCases.forEach((u, uc) {
    final actorRoles = model.actorRoles[uc.actor.trim()] ?? <String>{};
    for (final step in uc.steps) {
      final o = ops[step.operation];
      if (o == null) {
        finding(
          'C use cases',
          '$u: step names unknown operation ${step.operation}',
        );
        continue;
      }
      if (actorRoles.contains('system') ||
          actorRoles.intersection(model.reach(o.access)).isNotEmpty ||
          model.otherActorOperations.contains(step.operation)) {
        continue;
      }
      final act = step.actorText.split(' // ').first;
      final short = act.trim();
      if (model.pendingQuestions.isNotEmpty && pendingPattern.hasMatch(act)) {
        report.pending.add(
          '$u ${step.id}: ${step.operation} — waits for an open question: '
          '"${short.length > 90 ? short.substring(0, 90) : short}"',
        );
        continue;
      }
      if (otherPattern.hasMatch(act) && !selfPattern.hasMatch(act)) {
        report.otherActor.add(
          '$u ${step.id}: ${step.operation} — by another actor: '
          '"${short.length > 90 ? short.substring(0, 90) : short}"',
        );
        continue;
      }
      finding(
        'C use cases',
        '$u ${step.id} (${uc.actor}): ${step.operation} needs ${o.access.describe()} — '
            '"${short.length > 100 ? short.substring(0, 100) : short}"',
      );
    }
  });

  // --- D step-up -----------------------------------------------------------
  final suap = textOf(
    child(held(['SAAM', 'ACCM', 'IDAUT', 'AUTHEN', 'AUFL', 'SUAP']), 'content'),
  );
  final suapList = suap.contains('| Default step-up')
      ? suap.split('| Default step-up')[1].split('\n\n').first
      : '';
  final suapOps = {
    for (final m in _backticked.allMatches(suapList))
      if (ops.containsKey(m.group(1))) m.group(1)!,
  };
  for (final o in suapOps.toList()..sort()) {
    if (!('${ops[o]!.safeguards}${ops[o]!.preamble}').toLowerCase().contains(
      'step-up',
    )) {
      finding(
        'D step-up',
        '$o: in the SUAP default list but its preamble names no step-up',
      );
    }
  }
  ops.forEach((name, o) {
    if (RegExp('step-up', caseSensitive: false).hasMatch(o.safeguards) &&
        !suapOps.contains(name) &&
        !o.safeguards.contains('tenant lists')) {
      finding(
        'D step-up',
        '$name: safeguards name step-up but SUAP does not list it',
      );
    }
  });

  // --- E four-eyes ---------------------------------------------------------
  final roma = textOf(child(held(['SAAM', 'ACCM', 'ROMA']), 'content'));
  if (roma.contains('**Step-up and four-eyes by default.**')) {
    final para = roma
        .split('**Step-up and four-eyes by default.**')[1]
        .split('**Small installations.**')
        .first;
    final part = para.contains('Four-eyes, where the tenant has it on')
        ? para
              .split('Four-eyes, where the tenant has it on')[1]
              .split('Two platform administrators')
              .first
        : '';
    final feOps = {
      for (final m in _backticked.allMatches(part))
        if (ops.containsKey(m.group(1))) m.group(1)!,
    };
    for (final o in feOps.toList()..sort()) {
      if (!('${ops[o]!.safeguards}${ops[o]!.preamble}').toLowerCase().contains(
        'four-eyes',
      )) {
        finding(
          'E four-eyes',
          '$o: in the ROMA four-eyes default list but its preamble names no four-eyes',
        );
      }
    }
  }

  // --- F called by ---------------------------------------------------------
  ops.forEach((name, o) {
    final cb = o.calledBy;
    // The structured reference field names the screens; the text only where
    // the field is empty.
    final registeredScreens = o.callerScreens.isNotEmpty
        ? o.callerScreens
        : {
            for (final m in RegExp(r'`([A-Z][A-Z0-9\-]+)`').allMatches(cb))
              m.group(1)!,
          };
    final registeredUseCases = {
      for (final m in RegExp(r'UC-\d+').allMatches(cb)) m.group(0)!,
    };
    final actingScreens = {
      for (final e in screens.entries)
        if (e.value.actions.values.any((s) => s.contains(name))) e.key,
    };
    final namingUseCases = {
      for (final e in useCases.entries)
        if (e.value.operations.contains(name)) e.key,
    };
    for (final s
        in actingScreens.difference(registeredScreens).toList()..sort()) {
      finding('F called by', '$name: screen $s calls it, "Called by" lacks it');
    }
    for (final s
        in registeredScreens.difference(actingScreens).toList()..sort()) {
      if (screens.containsKey(s)) {
        finding(
          'F called by',
          '$name: "Called by" names $s, whose actions do not call it',
        );
      }
    }
    for (final u
        in namingUseCases.difference(registeredUseCases).toList()..sort()) {
      finding(
        'F called by',
        '$name: $u names it in a step, "Called by" lacks it',
      );
    }
    if (cb.isEmpty) finding('F called by', '$name: no "Called by" line');
    if (RegExp(r'sbpa\d+|no screen yet').hasMatch(cb)) {
      finding(
        'F called by',
        '$name: "Called by" still says ${cb.length > 80 ? cb.substring(0, 80) : cb}',
      );
    }
  });

  // --- J screen access ----------------------------------------------------
  ops.forEach((name, o) {
    if (o.access.kind != 'entitlement' || o.access.keys.isEmpty) return;
    final callers = <String>{
      ...o.callerScreens,
      for (final e in screens.entries)
        if (e.value.actions.values.any((s) => s.contains(name))) e.key,
    }.where(screens.containsKey).toList()..sort();
    if (callers.isEmpty) return;
    if (callers.any((s) => _admits(screens[s]!.access, o.access.keys))) return;
    finding(
      'J screen access',
      '$name (${o.access.describe()}): no caller screen admits a holder of '
          'its entitlement — ${[for (final s in callers) '$s (${screens[s]!.access.describe()})'].join(', ')}',
    );
  });

  _roleLists(docs, model, report);
  _entitlements(docs, model, report);
  return report;
}

/// Whether a screen with [access] admits a holder of one of the operation's
/// entitlement [keys]: an access of another kind leaves the key alone; an
/// entitlement access admits it when a pattern and a key share a key path
/// (equal, or one a sub-key of the other; a trailing `.*` or `*` is read as
/// the key it widens).
bool _admits(Access access, List<String> keys) {
  if (access.kind != 'entitlement') return true;
  String bare(String p) => p.replaceFirst(RegExp(r'\.?\*$'), '');
  bool related(String a, String b) =>
      a == b || a.startsWith('$b.') || b.startsWith('$a.');
  return access.keys.any((p) => keys.any((k) => related(bare(p), bare(k))));
}

/// A text field as written (not trimmed), `''` when absent — the step texts
/// are joined as the source holds them.
String _raw(Object? node, String name) =>
    node is YamlMap && node[name] != null ? '${node[name]}' : '';

/// A name as compared across the lists: lower case, whitespace collapsed.
String _norm(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// The name of a list item: its [formField] in [section] (its `content` when
/// null), else its headline.
String _nameOf(SbpNode item, String formField, {String section = 'content'}) {
  final v = field(child(item.node, section), formField);
  return v.isNotEmpty ? v : field(item.node, 'headline');
}

/// The roles a markdown table's header names after its first column: the
/// first table of [text]; empty when there is none.
List<String> _tableColumns(String text) {
  final header = RegExp(r'^\|(.+)\|\s*$', multiLine: true).firstMatch(text);
  if (header == null) return const [];
  final cells = header.group(1)!.split('|').map((c) => c.trim()).toList();
  return [
    for (final c in cells.skip(1))
      if (c.isNotEmpty) c.replaceAll('`', ''),
  ];
}

/// The first column's cells of the first markdown table of [text], below its
/// separator row.
List<String> _tableFirstColumn(String text) {
  final out = <String>[];
  var inTable = false, pastSeparator = false;
  for (final line in text.split('\n')) {
    final t = line.trim();
    if (!t.startsWith('|')) {
      if (inTable) break;
      continue;
    }
    inTable = true;
    if (RegExp(r'^\|[\s:|-]+\|$').hasMatch(t)) {
      pastSeparator = true;
      continue;
    }
    if (!pastSeparator) continue;
    out.add(t.substring(1).split('|').first.trim());
  }
  return out;
}

final RegExp _keyShape = RegExp(r'[a-z][a-z0-9-]*(?:\.[A-Za-z0-9-]+)+');

/// Checks G (role lists) and I (process roles), as warnings by path.
void _roleLists(_Documents root, RoleModel model, CrossCheckReport report) {
  void warn(String check, String message) =>
      report.warnings[check]!.add(message);
  const g = 'G role lists';

  // --- G people: actors, user categories, stakeholders --------------------
  final actors =
      root.at(['TOMC', 'PSAAI', 'ACOV'])?.items('ACEN-ACTO-LST') ??
      const <SbpNode>[];
  final categories =
      root.at(['INSC', 'SYDSC'])?.items('UCE-USER-LST') ?? const <SbpNode>[];
  final stakeholders =
      root.at(['STKG'])?.items('STKRE-STAK-LST') ?? const <SbpNode>[];
  bool isHuman(SbpNode a) {
    final kind = field(child(a.node, 'ACID'), 'actorKind');
    return kind.isEmpty || kind == 'human';
  }

  final humans = {
    for (final a in actors)
      if (isHuman(a)) _norm(field(a.node, 'headline')): a,
  };
  final categoryNames = {
    for (final c in categories) _norm(field(c.node, 'headline')): c,
  };
  final stakeholderNames = {
    for (final s in stakeholders) _norm(field(s.node, 'headline')),
  };
  if (categories.isNotEmpty) {
    humans.forEach((name, a) {
      if (!categoryNames.containsKey(name)) {
        warn(g, '${a.path}: the human actor "$name" is no user category');
      }
    });
  }
  if (actors.isNotEmpty) {
    categoryNames.forEach((name, c) {
      if (!humans.containsKey(name)) {
        warn(g, '${c.path}: the user category "$name" is no human actor');
      }
    });
  }
  if (stakeholders.isNotEmpty) {
    final people = {...humans, ...categoryNames};
    people.forEach((name, n) {
      if (!stakeholderNames.contains(name)) {
        warn(
          g,
          '${n.path}: "$name" is not in the stakeholder register '
          '(STKRE)',
        );
      }
    });
  }

  // --- G roles: definitions, groups, matrix columns, roleKeys -------------
  final authorization = root.at(['SAAM', 'ACCM', 'USAU']);
  final roles = {
    for (final r in authorization?.items('AZRO-ROLE-LST') ?? const <SbpNode>[])
      _nameOf(r, 'roleName'): r,
  };
  final roma = root.at(['SAAM', 'ACCM', 'ROMA']);
  final romaText = textOf(child(roma?.node, 'content'));
  if (roles.isNotEmpty) {
    final groups = authorization?.items('AZGR-GROU-LST') ?? const <SbpNode>[];
    final grouped = <String>{};
    for (final group in groups) {
      for (final ref in group.items('ROLREF-CONT-LST')) {
        final name = field(child(ref.node, 'content'), 'roleName');
        if (name.isEmpty) continue;
        grouped.add(name);
        if (!roles.containsKey(name)) {
          warn(g, '${ref.path}: the role group names $name, no defined role');
        }
      }
    }
    final columns = _tableColumns(romaText);
    for (final c in columns) {
      if (!roles.containsKey(c)) {
        warn(
          g,
          '${roma!.path}: the role matrix has a column $c, no defined role',
        );
      }
    }
    roles.forEach((name, r) {
      if (groups.isNotEmpty && !grouped.contains(name)) {
        warn(g, '${r.path}: the role $name is in no role group');
      }
      if (roma != null &&
          !columns.contains(name) &&
          !RegExp(
            '(?<![\\w-])${RegExp.escape(name)}(?![\\w-])',
          ).hasMatch(romaText)) {
        warn(
          g,
          '${r.path}: the role $name has no column in the role matrix and its '
          'text does not name it',
        );
      }
      if (!model.roleKeys.containsKey(name)) {
        warn(
          g,
          '${r.path}: the role $name is not in the role model\'s roleKeys',
        );
      }
    });
    for (final name in model.roles) {
      if (!roles.containsKey(name)) {
        warn(
          g,
          'checks/authorization_cross_check.yaml roleKeys: $name is no defined '
          'role (AZRO)',
        );
      }
    }
  }

  // --- I process roles -----------------------------------------------------
  final names = <String>{
    for (final a in actors) ..._alternatives(field(a.node, 'headline')),
    for (final c in categories) ..._alternatives(field(c.node, 'headline')),
    for (final s in stakeholders) ..._alternatives(field(s.node, 'headline')),
    for (final s in [
      ...root.at(['INSC', 'SYDSC', 'SYPUP', 'SAB'])?.items('STKNT-PRIM-LST') ??
          const <SbpNode>[],
      ...root.at(['INSC', 'SYDSC', 'SYPUP', 'SAB'])?.items('STKNT-SECO-LST') ??
          const <SbpNode>[],
    ])
      ..._alternatives(field(s.node, 'headline')),
    for (final r in roles.keys) _norm(r),
  }..remove('');
  final processes =
      root.at(['TOMC', 'OAPC', 'BPDSC', 'PRCAT'])?.items('BPREN-PROC-LST') ??
      const <SbpNode>[];
  for (final process in processes) {
    for (final role
        in process.child('PRRO')?.items('PCROL-ROLE-LST') ??
            const <SbpNode>[]) {
      final title = _norm(field(role.node, 'headline').replaceAll('`', ''));
      if (title.isEmpty) continue;
      final named = names.any(
        (n) =>
            title == n ||
            RegExp(
              '(?<![\\w-])${RegExp.escape(n)}s?(?![\\w-])',
            ).hasMatch(title),
      );
      if (!named) {
        warn(
          'I process roles',
          '${role.path}: the process role "$title" names no actor, user '
              'category, stakeholder or role',
        );
      }
    }
  }
}

/// The names a list title stands for: the whole title, and each part of a
/// `A / B` title.
Iterable<String> _alternatives(String title) => {
  _norm(title),
  for (final p in title.split(' / ')) _norm(p),
};

/// Check H (entitlements), as findings by path.
void _entitlements(_Documents root, RoleModel model, CrossCheckReport report) {
  const h = 'H entitlements';
  void finding(String message) => report.findings[h]!.add(message);
  final list =
      root.at(['SAAM', 'ACCM', 'USAU'])?.items('ENT-ENTI-LST') ??
      const <SbpNode>[];
  final listed = {for (final e in list) _nameOf(e, 'entitlementName'): e}
    ..remove('');
  if (listed.isEmpty) return;
  bool covered(String key) =>
      model.notEntitlements.contains(key) ||
      listed.containsKey(key) ||
      listed.keys.any((l) => key.startsWith('$l.'));

  // The keys the authorization requirements name.
  void requirement(SbpNode owner, String what) {
    final azreq = owner.child('AZREQ');
    if (azreq == null) return;
    final entl = azreq.child('AZREQ-ENTL');
    for (final k in Access.of(azreq.node).keys) {
      if (!covered(k)) {
        finding(
          '${entl?.path ?? azreq.path}: $what requires $k, which is no '
          'entitlement of the list nor a sub-key of one',
        );
      }
    }
  }

  for (final o
      in root.at(['INDM', 'SVOPR'])?.items('SVOPE-OPER-LST') ??
          const <SbpNode>[]) {
    requirement(
      o,
      'the operation ${field(child(o.node, 'content'), 'operationName')}',
    );
  }
  for (final s
      in root.at(['XID', 'XCS', 'SCRDZ', 'SCRINV'])?.items('SCREN-ITEM-LST') ??
          const <SbpNode>[]) {
    requirement(s, 'the screen ${field(s.node, 'headline')}');
  }

  // The role matrix: its text, and its key table.
  final roma = root.at(['SAAM', 'ACCM', 'ROMA']);
  if (roma == null) return;
  final text = textOf(child(roma.node, 'content'));
  final prefixes = {for (final l in listed.keys) l.split('.').first};
  final spans = <String>{
    for (final m in RegExp(r'`([^`\n]+)`').allMatches(text))
      if (RegExp('^${_keyShape.pattern}\$').hasMatch(m.group(1)!) &&
          prefixes.contains(m.group(1)!.split('.').first))
        m.group(1)!,
  };
  for (final k in spans.toList()..sort()) {
    if (!covered(k)) {
      finding(
        '${roma.path}: the role matrix names $k, which is no entitlement of '
        'the list nor a sub-key of one',
      );
    }
  }
  final table = <String>{
    for (final cell in _tableFirstColumn(text))
      for (final m in _keyShape.allMatches(cell.replaceAll('`', '')))
        m.group(0)!,
  };
  if (table.isEmpty) return;
  for (final k in table.toList()..sort()) {
    if (!listed.containsKey(k)) {
      finding(
        '${roma.path}: the role matrix\'s key table names $k, which the '
        'entitlement list does not hold',
      );
    }
  }
  listed.forEach((k, e) {
    if (!table.contains(k)) {
      finding(
        '${e.path}: the entitlement $k is not in the role matrix\'s key table',
      );
    }
  });
}
