/// The recurrence guard for **nine-language enumerations** (SOM §19).
///
/// ## The rule it enforces
///
/// A shared corpus table is what makes the eight ports *prove* they implement a
/// check: a committed case expecting a result a runtime does not produce fails
/// that runtime's own conformance runner. The corollary is the dangerous part —
/// a constant with **no** case is not weakly covered, it is **invisible**, and
/// the harness will report nine-way parity about a question none of the nine
/// was asked.
///
/// So a nine-language enumeration is only safe when *adding a constant is
/// itself the act that demands its corpus case*. That is achieved by deriving
/// the covered set from `<Enum>.values` rather than from a second hand-kept
/// list.
///
/// ## Why this file exists rather than a third hand-written guard
///
/// The rule was first written for `SpecValidationCode` (csrf3) after
/// `danglingReference` and `oneOfCaseMismatch` stayed Dart-only for two rounds.
/// It was then copied for `DocSpecsViolationRule`, whose eleven rules had gone
/// unexercised for exactly the same reason — the copy was made *after* the gap
/// had already cost a round. Copying a guard does not scale, and it cannot see
/// the enum nobody thought to copy it for.
///
/// This file is therefore the single mechanism, in two halves:
///
///   * **Realisation** — every registered enum's constants must be exercised by
///     its corpus table (ECG2), and every token a table exercises must name a
///     real constant (ECG5).
///   * **Totality** — *every* enum declared in `lib/` must be either registered
///     or explicitly exempt with a reason (ECG1). This is the half that turns
///     "remember to register your enum" from a convention into a mechanical
///     check: a new enum fails the default `dart test` run until someone has
///     said, in the table below, what its relationship to the corpus is.
///
/// Adding a third guarded enumeration is one entry in [_guarded].
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

// ---------------------------------------------------------------------------
// The mechanism
// ---------------------------------------------------------------------------

/// One enum whose constants must each be exercised by a committed corpus table.
class CorpusGuardedEnum {
  const CorpusGuardedEnum({
    required this.enumName,
    required this.declared,
    required this.corpusFile,
    required this.exercised,
    required this.why,
    this.waived = const {},
    this.moreCorpora = const {},
  });

  /// The Dart enum's name, as written in `lib/` — the key totality matches on.
  final String enumName;

  /// Constant name → the token the corpus writes for it.
  ///
  /// Almost always the identity, so most registrations use [_wire] with no
  /// aliases. The exception is [SpecFieldKind.enumValue], whose wire spelling
  /// is `enum` because the Dart constant cannot be.
  final Map<String, String> declared;

  /// The corpus file, relative to `tom_som_conformance/corpus/`.
  final String corpusFile;

  /// Every token [corpusFile] exercises, extracted from its decoded JSON.
  ///
  /// An extractor rather than a declarative `listKey`/`memberKey` pair because
  /// the tables genuinely differ in shape: a list of cases each holding a list
  /// of errors, a list of cases each holding one scalar kind, a map of classes
  /// each holding a list of fields. A function covers all three; a schema for
  /// them would be a worse description of the same thing.
  ///
  /// It is deliberately **per-enum-per-file** and never a global token scan:
  /// `malformedHeading` is a constant of *both* [DocSpecsViolationRule] and
  /// [SpecMarkdownRejectReason], in different tiers with different validators,
  /// so a scan for the bare token would credit one enum with the other's
  /// coverage.
  final Set<String> Function(dynamic corpus) exercised;

  /// Constants knowingly unexercised, mapped to the todo that closes the gap.
  ///
  /// A waiver is a **tracked exception, not a suppression**: it names one
  /// constant (never a whole enum), it carries the id of the work that removes
  /// it, and ECG3 fails the moment the constant becomes exercised — so it
  /// cannot outlive its cause.
  final Map<String, String> waived;

  /// Further tables the same enum is exercised by, each with its own
  /// extractor (the tables differ in shape): `SpecValidationCode` is reported
  /// by the instance tier (`validation_cases.json`) and by the link checks
  /// (`link_validation_cases.json`).
  final Map<String, Set<String> Function(dynamic corpus)> moreCorpora;

  /// What a missing case would let through. Quoted in the failure message,
  /// because the person reading that message is deciding whether to write the
  /// case or widen the waiver, and needs the stakes in front of them.
  final String why;
}

/// Why an enum declared in `lib/` is not diffed against a corpus table.
enum ExemptionReason {
  /// Spelled twice in the runtime; pinned constant-for-constant against a
  /// registered twin by ECG4, so the twin's coverage carries it.
  mirrors,

  /// Declared in all nine runtimes but no corpus table exists yet. The named
  /// todo creates one; closing it moves the entry into [_guarded].
  noCorpusYet,

  /// The surface it belongs to is Dart-only today — no port implements it, so
  /// there is nothing for a shared table to hold nine languages to. The named
  /// todo is the one that ports the surface.
  dartOnly,

  /// App display semantics, deliberately outside the SOM contract. No port
  /// should ever implement it, so it will never be corpus-guarded.
  presentation,

  /// Part of the process-check library (`spec_checks.dart`), Dart-only by
  /// decision: a project's gate checks run once, through `tom_specs_clitool`'s
  /// `tomspecs :spec-*` commands, and need one implementation, so no port will carry
  /// it (tom_specs `tstool1_akiq-spec-process-tooling-out-of-tom-uam`).
  processCheck,

  /// Private to its library: never serialized, never returned across the API
  /// boundary, so no corpus token could name one of its constants even in
  /// principle. What such an enum drives is behaviour, and the behaviour is
  /// guarded by the table of the surface that uses it — the entry must say
  /// which. Adding a constant to one is an internal refactor, not a change to
  /// the nine-language vocabulary.
  internal;

  /// Whether this exemption describes a **gap** (which must name the todo that
  /// ends it) rather than a **decision** (which is the permanent right answer).
  ///
  /// Declared on the reason rather than listed at the check site so that adding
  /// a reason forces the question to be answered here, once, next to the
  /// reason's own description.
  bool get isTemporary => switch (this) {
    ExemptionReason.noCorpusYet || ExemptionReason.dartOnly => true,
    ExemptionReason.mirrors ||
    ExemptionReason.presentation ||
    ExemptionReason.processCheck ||
    ExemptionReason.internal => false,
  };
}

/// One enum deliberately left out of [_guarded].
class ExemptEnum {
  const ExemptEnum({
    required this.enumName,
    required this.reason,
    required this.note,
    this.names,
    this.mirrorNames,
  });

  final String enumName;
  final ExemptionReason reason;

  /// Why this disposition is the right one — and, whenever the reason is
  /// [ExemptionReason.isTemporary], the id of the todo that ends it.
  final String note;

  /// This enum's own constant names. Required for [ExemptionReason.mirrors].
  final List<String>? names;

  /// The registered twin's constant names. Required for
  /// [ExemptionReason.mirrors]; ECG4 asserts the two lists are equal, which is
  /// what makes "mirrors" a mechanical claim rather than a remembered one.
  final List<String>? mirrorNames;
}

/// The `SpecValidationCode`s `embedded_cases.json` exercises: the findings of
/// its `check` and `setEmbedded` cases and the errors of its `validate` cases.
Set<String> _embeddedCodes(dynamic corpus) => {
  for (final k
      in ((corpus as Map<String, dynamic>)['cases'] as List)
          .cast<Map<String, dynamic>>())
    for (final f in [
      ...((k['expect'] as Map)['findings'] as List? ?? const []),
      ...((k['expect'] as Map)['errors'] as List? ?? const []).whereType<Map>(),
    ])
      (f as Map)['code'] as String,
};

/// The values of [field] over the findings of `release_check_cases.json`'s
/// `checks` and `line` cases.
Set<String> Function(dynamic) _releaseFindingField(String field) =>
    (corpus) => {
      for (final k
          in ((corpus as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['kind'] == 'checks' || k['kind'] == 'line')
          for (final f in ((k['expect'] as Map)['findings'] as List))
            (f as Map)[field] as String,
    };

/// Builds a `constant name → corpus token` map from an enum's values, applying
/// [aliases] where the wire spelling differs from the Dart constant.
Map<String, String> _wire(
  List<Enum> values, [
  Map<Enum, String> aliases = const {},
]) => {for (final v in values) v.name: aliases[v] ?? v.name};

// ---------------------------------------------------------------------------
// The registry
// ---------------------------------------------------------------------------

/// Every `code` of a `refused` entry anywhere in [json].
/// The changes of the `compare` cases of `round_end_cases.json`.
Iterable<Map> _roundEndChanges(Object? corpus) sync* {
  for (final k
      in ((corpus as Map<String, dynamic>)['cases'] as List)
          .cast<Map<String, dynamic>>()) {
    final cmp = (k['expect'] as Map)['comparison'];
    if (cmp is Map) yield* (cmp['changes'] as List).cast<Map>();
  }
}

Set<String> _refusedCodes(Object? json) => switch (json) {
  Map() => {
    if (json['refused'] case final Map r) r['code'] as String,
    for (final v in json.values) ..._refusedCodes(v),
  },
  List() => {for (final v in json) ..._refusedCodes(v)},
  _ => const {},
};

/// Every enum diffed against a corpus table. **Adding one is one entry.**
final List<CorpusGuardedEnum> _guarded = [
  CorpusGuardedEnum(
    enumName: 'SpecChangeRefusalCode',
    declared: _wire(SpecChangeRefusalCode.values),
    corpusFile: 'change_write_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why:
        'the write path of a release (SOM §11.9.3): a released folder, no '
        'change item, an invalid item and a proposal in the way each refuse '
        'a write in a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReleaseFolderRefusalCode',
    declared: _wire(SpecReleaseFolderRefusalCode.values),
    corpusFile: 'release_folder_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why:
        'a release folder from its base (`tom_specs_release_cycles.md` '
        '§RCY-FLD-CRE): every refusal of createReleaseFolder has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecRoundEndRefusalCode',
    declared: _wire(SpecRoundEndRefusalCode.values),
    corpusFile: 'round_end_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why:
        'the end of a review round (`tom_specs_release_cycles.md` '
        '§RCY-MRK-RND): every refusal of roundEnd has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDiffChangeKind',
    declared: _wire(SpecDiffChangeKind.values),
    corpusFile: 'diff_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final d
            in (((k['expect'] as Map)['result'] as Map?)?['documents']
                    as List?) ??
                const [])
          for (final ch in (d as Map)['changes'] as List)
            '${(ch as Map)['kind']}',
    },
    why:
        'the semantic diff of two specification versions (RC-T1): every '
        'change kind has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDiffMarks',
    declared: _wire(SpecDiffMarks.values),
    corpusFile: 'diff_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        '${k['marks']}',
    },
    why:
        'the semantic diff reads inline marks accepted, rejected or as '
        'written: every mode has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDiffRefusalCode',
    declared: _wire(SpecDiffRefusalCode.values),
    corpusFile: 'diff_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why: 'the semantic diff: every refusal of specDiff has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecImpactVerdictKind',
    declared: _wire(SpecImpactVerdictKind.values),
    corpusFile: 'impact_set_cases.json',
    // The verdicts given, without those the case reports as invalid.
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final m in RegExp(
          r'verdict: (\w+)',
        ).allMatches(k['verdicts'] as String))
          if (!_invalidVerdicts(k).contains(m.group(1))) m.group(1)!,
    },
    why:
        'the impact set (RC-T4): every verdict of the change analyst is '
        'given in a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecImpactFindingCode',
    declared: _wire(SpecImpactFindingCode.values),
    corpusFile: 'impact_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final f
            in (((k['expect'] as Map)['result'] as Map?)?['findings']
                    as List?) ??
                const [])
          '${(f as Map)['code']}',
    },
    why: 'the impact set: every finding on the verdicts has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecTakeInRefusalCode',
    declared: _wire(SpecTakeInRefusalCode.values),
    corpusFile: 'take_in_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why: 'the take-in: every refusal has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReplayRefusalCode',
    declared: _wire(SpecReplayRefusalCode.values),
    corpusFile: 'replay_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if ((k['expect'] as Map)['refused'] case final Map r)
          if (r['source'] == 'replay') r['code'] as String,
    },
    why: 'the replay: every refusal of replay and oweReplay has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecSyncVerdict',
    declared: _wire(SpecSyncVerdict.values),
    corpusFile: 'sync_check_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final s in ((k['expect'] as Map)['sections'] as List).cast<Map>())
          s['verdict'] as String,
    },
    why: 'the cross-product check: every verdict has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecConsolidationFindingCode',
    declared: _wire(SpecConsolidationFindingCode.values),
    corpusFile: 'consolidate_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final f in ((k['expect'] as Map)['findings'] as List).cast<Map>())
          f['code'] as String,
    },
    why: 'the consolidation: every finding has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDepProposalKind',
    declared: _wire(SpecDepProposalKind.values),
    corpusFile: 'dep_update_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final p
            in (((k['expect'] as Map)['plan'] as Map?)?['proposals'] as List? ??
                    const [])
                .cast<Map>())
          p['kind'] as String,
    },
    why: 'the dependency update: every proposal kind has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDepCheckCode',
    declared: _wire(SpecDepCheckCode.values),
    corpusFile: 'dep_check_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final f in ((k['expect'] as Map)['findings'] as List).cast<Map>())
          f['code'] as String,
    },
    why: 'the dependency double check: every finding code has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReleaseViewLater',
    declared: _wire(SpecReleaseViewLater.values),
    corpusFile: 'release_views_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['kind'] == 'view') k['later'] as String,
    },
    why: 'the release view: marked and omitted each have a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReleaseViewState',
    declared: _wire(SpecReleaseViewState.values),
    corpusFile: 'release_views_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['kind'] == 'view')
          for (final i in ((k['expect'] as Map)['items'] as List).cast<Map>())
            i['state'] as String,
    },
    why: 'the release view: every item state has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecTraceState',
    declared: _wire(SpecTraceState.values),
    corpusFile: 'release_views_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['kind'] == 'trace')
          for (final v in ((k['expect'] as Map)['strip'] as Map).values)
            v as String,
    },
    why: 'the trace strip: every state has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecMajorBaselineRefusalCode',
    declared: _wire(SpecMajorBaselineRefusalCode.values),
    corpusFile: 'major_baseline_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if ((k['expect'] as Map)['refused'] case final Map r)
          r['code'] as String,
    },
    why: 'the history reset at a major: every refusal has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecBaselineStatus',
    declared: _wire(SpecBaselineStatus.values),
    corpusFile: 'major_baseline_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final d
            in ((k['expect'] as Map)['documents'] as List? ?? const [])
                .cast<Map>())
          d['status'] as String,
    },
    why: 'the history reset at a major: every document status has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecClarificationFindingCode',
    declared: _wire(SpecClarificationFindingCode.values),
    corpusFile: 'clarification_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if ((k['expect'] as Map)['check'] case final Map r)
          for (final f in (r['findings'] as List).cast<Map>())
            f['code'] as String,
    },
    why: 'the clarification merge check: every finding has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecClarificationOutcome',
    declared: _wire(SpecClarificationOutcome.values),
    corpusFile: 'clarification_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if ((k['expect'] as Map)['check'] case final Map r)
          for (final o in (r['clarifications'] as List).cast<Map>())
            o['outcome'] as String,
    },
    why: 'the clarification merge check: every outcome has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecChangeSetRefusalCode',
    declared: _wire(SpecChangeSetRefusalCode.values),
    corpusFile: 'change_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final o
            in (((k['expect'] as Map)['result'] as Map?)?['ops'] as List?) ??
                const [])
          if ((o as Map)['refused'] case final Map r) '${r['code']}',
    },
    why: 'the change set: every refusal of an operation has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecImpactSetRefusalCode',
    declared: _wire(SpecImpactSetRefusalCode.values),
    corpusFile: 'impact_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why: 'the impact set: every refusal of its readers has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecSectionHistoryRefusalCode',
    declared: _wire(SpecSectionHistoryRefusalCode.values),
    corpusFile: 'section_history_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        ..._refusedCodes(k['expect']),
    },
    why:
        'a section\'s history from a release\'s round reports '
        '(`tom_specs_release_cycles.md` §RCY-MRK-HIS): every refusal of '
        'SpecChangeReport.read and sectionHistory has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecVersionChangeKind',
    declared: _wire(SpecVersionChangeKind.values),
    corpusFile: 'round_end_cases.json',
    exercised: (c) => {for (final ch in _roundEndChanges(c)) '${ch['kind']}'},
    why:
        'two versions of a document compared (`compareSpecVersions`, '
        '`tom_specs_release_cycles.md` §RCY-MRK-RND): a value, an item or an '
        'order added, removed or changed each has a case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecVersionValueKind',
    declared: _wire(SpecVersionValueKind.values),
    corpusFile: 'round_end_cases.json',
    exercised: (c) => {for (final ch in _roundEndChanges(c)) '${ch['what']}'},
    why:
        'every kind of value compareSpecVersions compares — content, form '
        'field, headline, codeSpec, units, item, section id, order — has a '
        'case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecCompareView',
    declared: _wire(SpecCompareView.values),
    corpusFile: 'round_end_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['view'] case final String v) v,
    },
    why:
        'the views compareSpecVersions reads a value through: the release '
        'view (marks accepted, proposals and annotation blocks no change) and '
        'the raw text each have a compare case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecChangeMode',
    declared: _wire(SpecChangeMode.values),
    corpusFile: 'change_write_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        if (k['kind'] == 'mode' && (k['expect'] as Map)['mode'] != null)
          (k['expect'] as Map)['mode'] as String,
    },
    why:
        'whether a release marks its writes (specChangeMode): a release in '
        'work marks, the initial development and a release without a change '
        'set write plain',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReleaseFindingCode',
    declared: _wire(SpecReleaseFindingCode.values),
    corpusFile: 'release_check_cases.json',
    exercised: _releaseFindingField('code'),
    why:
        'the release checks of the PRM (`tom_specs_model_rules.md` §2.7): '
        'every finding code is produced by a checks or line case',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReleaseSeverity',
    declared: _wire(SpecReleaseSeverity.values),
    corpusFile: 'release_check_cases.json',
    exercised: _releaseFindingField('severity'),
    why:
        'a release finding is a finding or an info entry; a port that '
        'weighs one wrong lets an invalid PRM pass',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecImpactRowKind',
    // The walk writes a row's kind by its JSON spelling.
    declared: {for (final v in SpecImpactRowKind.values) v.name: v.value},
    corpusFile: 'impact_walk_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final w
            in ((k['expect'] as Map)['walk'] as List)
                .cast<Map<String, dynamic>>())
          for (final r in (w['rows'] as List).cast<Map<String, dynamic>>())
            r['kind'] as String,
    },
    why:
        'the impact walk of the change mode: every row kind (root, complex, '
        'section, list, item, template) appears in a walked table',
  ),
  CorpusGuardedEnum(
    enumName: 'CodeSpecsGateCheck',
    // The report labels checks as `codespecs_prompt.md` §4 names them.
    declared: {for (final v in CodeSpecsGateCheck.values) v.name: v.label},
    corpusFile: 'codespecs_gate_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final r
            in ((k['expect'] as Map)['results'] as List)
                .cast<Map<String, dynamic>>())
          r['check'] as String,
    },
    why:
        'A port that reports a check under the wrong label tells a reader '
        'a different check failed.',
  ),
  CorpusGuardedEnum(
    enumName: 'CodeSpecsGateVerdict',
    // The record spells verdicts as `codespecs_prompt.md` §6.2 words.
    declared: {for (final v in CodeSpecsGateVerdict.values) v.name: v.word},
    corpusFile: 'codespecs_record_cases.json',
    exercised: (c) => {
      for (final g
          in ((c as Map<String, dynamic>)['gateRecords'] as List)
              .cast<Map<String, dynamic>>())
        for (final v
            in ((g['expect'] as Map)['verdicts'] as List)
                .cast<Map<String, dynamic>>())
          v['verdict'] as String,
    },
    why:
        'A gate record a port misspells a verdict in scopes every area '
        'wrong, and the scope is what decides which checks run.',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecReviewAnnotationKind',
    declared: _wire(SpecReviewAnnotationKind.values),
    // The team table lists all four kinds; `annotation_cases.json` predates
    // the conflict block and holds none.
    corpusFile: 'team_annotation_cases.json',
    exercised: (c) =>
        _listedAnnotations(c).map((a) => a['kind'] as String).toSet(),
    why:
        'SOM §11.9, §11.9.8: every annotation kind, the conflict block '
        'included, is listed by a list operation',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecVote',
    declared: _wire(SpecVote.values),
    corpusFile: 'team_annotation_cases.json',
    exercised: (c) => {
      for (final a in _listedAnnotations(c))
        for (final v in (a['votes'] as List? ?? const []).cast<Map>())
          v['vote'] as String,
    },
    why: 'SOM §11.9.8: an attribution token records both kinds of vote',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecMarkKind',
    declared: _wire(SpecMarkKind.values),
    corpusFile: 'annotation_cases.json',
    exercised: (c) => {
      for (final a in _listedAnnotations(c))
        if (a['markKind'] != null) a['markKind'] as String,
    },
    why: 'SOM §11.9.3: each of the five CriticMarkup marks is listed',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecMarkDecision',
    declared: _wire(SpecMarkDecision.values),
    corpusFile: 'inline_mark_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final op in (k['ops'] as List).cast<Map<String, dynamic>>())
          if (op['op'] == 'decideMarks')
            for (final d in (op['decisions'] as Map).values) d as String,
    },
    why: 'SOM §11.9.3: a mixed decision set holds accept, reject and leave',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecAnswerKind',
    declared: _wire(SpecAnswerKind.values),
    corpusFile: 'answer_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final x in ((k['expect'] as Map)['extracts'] as List))
          for (final e in ((x as Map)['entries'] as List))
            (e as Map)['kind'] as String,
    },
    why: 'SOM §11.9.7: answered, open, comment and mark entries are extracted',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecValidationCode',
    declared: _wire(SpecValidationCode.values),
    corpusFile: 'validation_cases.json',
    exercised: (c) => {
      for (final k in (c as List).cast<Map<String, dynamic>>())
        for (final e in (k['errors'] as List).cast<Map<String, dynamic>>())
          e['code'] as String,
    },
    moreCorpora: {
      'derive_cases.json': (c) => {
        for (final k
            in ((c as Map<String, dynamic>)['cases'] as List)
                .cast<Map<String, dynamic>>())
          for (final u
              in (((k['expect'] as Map)['first'] as Map)['unresolved'] as List))
            (u as Map)['code'] as String,
      },
      'embedded_cases.json': _embeddedCodes,
      // The change-item token's findings (SOM §11.9.5).
      'release_mark_cases.json': (c) => {
        for (final k
            in ((c as Map<String, dynamic>)['cases'] as List)
                .cast<Map<String, dynamic>>())
          if (k['kind'] == 'validate')
            for (final e in ((k['expect'] as Map)['errors'] as List))
              (e as Map)['code'] as String,
      },
      // The heading change ids' `changesMalformed` (SOM §11.9.5).
      'release_check_cases.json': (c) => {
        for (final k
            in ((c as Map<String, dynamic>)['cases'] as List)
                .cast<Map<String, dynamic>>())
          if (k['kind'] == 'validate')
            for (final e in ((k['expect'] as Map)['errors'] as List))
              (e as Map)['code'] as String,
      },
      'link_validation_cases.json': (c) => {
        for (final k
            in ((c as Map<String, dynamic>)['cases'] as List)
                .cast<Map<String, dynamic>>())
          for (final e in [
            ...(k['errors'] as List),
            ...(k['documentErrors'] as List),
          ])
            (e as Map)['code'] as String,
      },
    },
    why:
        'an instance-tier check that eight runtimes need not implement, while '
        'the harness reports nine-way parity',
  ),
  CorpusGuardedEnum(
    enumName: 'DocSpecsViolationRule',
    declared: _wire(DocSpecsViolationRule.values),
    corpusFile: 'docspecs_cases.json',
    exercised: (c) => {
      for (final k in (c as List).cast<Map<String, dynamic>>())
        for (final v in (k['violations'] as List).cast<Map<String, dynamic>>())
          v['rule'] as String,
    },
    // The embedded YAML rules (SOM §11.3 rule 7) are exercised by
    // `embedded_cases.json`, which the Dart and TypeScript runtimes replay.
    moreCorpora: {
      'embedded_cases.json': (c) => {
        for (final k
            in ((c as Map<String, dynamic>)['cases'] as List)
                .cast<Map<String, dynamic>>())
          if (k['kind'] == 'docspecs')
            for (final v in ((k['expect'] as Map)['violations'] as List))
              (v as Map)['rule'] as String,
      },
    },
    // The reading notation's nine rules have a case each
    // (`notation_docspecs_cases.dart`), the reading view's rules theirs
    // (`readingView: true`); all nine runners run every case.
    why:
        'a SOM §14 DocSpecs rule that eight runtimes need not implement — the '
        'exact gap that let all eleven rules go unexercised until tscomp8',
  ),
  CorpusGuardedEnum(
    enumName: 'NotationFindingCode',
    declared: _wire(NotationFindingCode.values),
    corpusFile: 'notation_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final f in (k['findings'] as List).cast<Map<String, dynamic>>())
          f['code'] as String,
    },
    why:
        'a reading-notation finding (DocSpecs specification RN-10) a runtime '
        'is never asked to report',
  ),
  CorpusGuardedEnum(
    enumName: 'NotationSeverity',
    declared: _wire(NotationSeverity.values),
    corpusFile: 'notation_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final f in (k['findings'] as List).cast<Map<String, dynamic>>())
          f['severity'] as String,
    },
    why: 'RN-10: the warning (an unknown kind) beside the errors',
  ),
  CorpusGuardedEnum(
    enumName: 'NotationElementType',
    declared: _wire(NotationElementType.values),
    corpusFile: 'notation_cases.json',
    exercised: (c) {
      final types = <String>{};
      void walk(List<dynamic> elements) {
        for (final e in elements.cast<Map<String, dynamic>>()) {
          types.add(e['type'] as String);
          walk(e['children'] as List);
        }
      }

      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        walk(k['elements'] as List);
      }
      return types;
    },
    why: 'RN-1 to RN-3: divs, spans and citation shapes are all scanned',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecFieldKind',
    // The meta writes `enum`; the Dart constant cannot be spelled that way.
    declared: _wire(SpecFieldKind.values, {SpecFieldKind.enumValue: 'enum'}),
    corpusFile: 'model.meta.json',
    exercised: (c) => {
      for (final cls in ((c as Map<String, dynamic>)['classes'] as Map).values)
        for (final f
            in (((cls as Map)['fields'] as List?) ?? const [])
                .cast<Map<String, dynamic>>())
          if (f['kind'] != null) f['kind'] as String,
    },
    why:
        'a SOM §7.1 field kind no port is ever asked to classify, so eight '
        'decoders could disagree about it undetected',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecStateFilter',
    declared: _wire(SpecStateFilter.values),
    corpusFile: 'query_cases.json',
    // The dimension is optional, so most cases omit it; only the cases that
    // set it count as exercising a constant.
    exercised: (c) => {
      for (final k in (c as List).cast<Map<String, dynamic>>())
        if ((k['query'] as Map)['state'] != null)
          (k['query'] as Map)['state'] as String,
    },
    why:
        'a value-presence filter eight query engines could implement '
        'backwards — `empty` and `nonEmpty` are each other\'s negation, so a '
        'port that swaps them passes every query that omits the dimension',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecCreationCode',
    declared: _wire(SpecCreationCode.values),
    corpusFile: 'node_creation_cases.json',
    exercised: (c) => {
      for (final k in (c as List).cast<Map<String, dynamic>>())
        if (k['code'] != null) k['code'] as String,
    },
    why:
        'a structural rule the creation gate must refuse on — an unexercised '
        'code is a port that silently *accepts* the add, corrupting the '
        'document rather than merely reporting the wrong reason',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecNodeKind',
    declared: _wire(SpecNodeKind.values),
    corpusFile: 'reflection_cases.json',
    exercised: (c) => {
      for (final k in (c as List).cast<Map<String, dynamic>>())
        if (k['kind'] != null) k['kind'] as String,
    },
    why:
        'a resolution outcome no port is ever asked to produce, so eight path '
        'resolvers could disagree about it undetected',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecPlaceKind',
    declared: _wire(SpecPlaceKind.values),
    corpusFile: 'link_reader_cases.json',
    exercised: (c) => {
      for (final group in ['places', 'filters'])
        for (final k
            in (((c as Map<String, dynamic>)['textCases'] as Map)[group]
                    as List)
                .cast<Map<String, dynamic>>())
          if ((k['expect'] as Map)['resolved'] case final Map r)
            r['kind'] as String,
    },
    why:
        'what a link place names — a field, a heading, a list, a registry id '
        '— decides where every link operation reads and writes, so nine place '
        'resolvers must agree on it',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecPlaceProblem',
    declared: _wire(SpecPlaceProblem.values),
    corpusFile: 'link_reader_cases.json',
    exercised: (c) => {
      for (final group in ['places', 'filters'])
        for (final k
            in (((c as Map<String, dynamic>)['textCases'] as Map)[group]
                    as List)
                .cast<Map<String, dynamic>>())
          if ((k['expect'] as Map)['problem'] case final String p) p,
    },
    why:
        'a place that does not resolve is a model error a port must refuse '
        'for the same reason, never resolve to something else',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecSyncCode',
    declared: _wire(SpecSyncCode.values),
    corpusFile: 'document_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['reports'] as List)
              .cast<Map<String, dynamic>>())
        for (final f
            in ((k['expect'] as Map)['findings'] as List)
                .cast<Map<String, dynamic>>())
          f['code'] as String,
    },
    why:
        'a finding of the document set one port reports and another does '
        'not would let a Blueprint drift from its documents unseen',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecSyncResolution',
    declared: _wire(SpecSyncResolution.values),
    corpusFile: 'document_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['reports'] as List)
              .cast<Map<String, dynamic>>())
        for (final f
            in ((k['expect'] as Map)['findings'] as List)
                .cast<Map<String, dynamic>>())
          f['resolution'] as String,
    },
    why:
        'the resolution decides which operation may write a finding away; a '
        'port that resolves an agent finding by backfill overwrites a '
        'decision',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecSyncHolder',
    declared: _wire(SpecSyncHolder.values),
    corpusFile: 'document_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['reports'] as List)
              .cast<Map<String, dynamic>>())
        for (final f
            in ((k['expect'] as Map)['findings'] as List)
                .cast<Map<String, dynamic>>())
          f['holder'] as String,
    },
    why:
        'which document holds a shared value decides the direction backfill writes',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecDocumentSetRefusal',
    declared: _wire(SpecDocumentSetRefusal.values),
    corpusFile: 'document_set_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['construction'] as List)
              .cast<Map<String, dynamic>>())
        if ((k['expect'] as Map)['refused'] case final Map r)
          r['refusal'] as String,
    },
    why:
        'a set a port builds where another refuses it validates documents '
        'that are no set',
  ),
  CorpusGuardedEnum(
    enumName: 'SomEditability',
    declared: _wire(SomEditability.values),
    corpusFile: 'editability_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        k['editability'] as String,
    },
    why:
        'the SOM §4.2/§21 verdict on whether a document may be edited at all — a '
        'port that classifies `readOnlyCrossMajor` as `editable` corrupts a '
        'document it was supposed to refuse, and `somEditabilityFor` is the '
        'single definition the throwing check switches on, so a wrong '
        'classification is also a wrong refusal',
  ),
  CorpusGuardedEnum(
    enumName: 'SpecMarkdownRejectReason',
    declared: _wire(SpecMarkdownRejectReason.values),
    corpusFile: 'markdown_import_cases.json',
    exercised: (c) => {
      for (final k
          in ((c as Map<String, dynamic>)['cases'] as List)
              .cast<Map<String, dynamic>>())
        for (final r in (k['rejections'] as List).cast<Map<String, dynamic>>())
          r['reason'] as String,
    },
    why:
        'a SOM §11.7 import rejection no port is ever asked to report — and the '
        'failure that hides behind an unexercised reason is the one the '
        'protocol exists to prevent: a port that *drops* the unplaceable block '
        'instead of reporting it looks identical to one that never met it',
  ),
  CorpusGuardedEnum(
    enumName: 'CodeSpecsRoutingVerdict',
    declared: _wire(CodeSpecsRoutingVerdict.values),
    corpusFile: 'codespecs_extract_cases.json',
    // Three tables, because the vocabulary is genuinely split across them: the
    // verdicts an ordinary section can carry are the `routings` rows;
    // `unrouted` is by construction never a row — a section that reaches it is
    // the ROUTE-TOTAL failure, so its only home is an error case; and
    // `documentRoot` belongs to the walk *root*, so it is produced only where a
    // case walks a bare `@Document` root, which is `rootCases`.
    exercised: (c) => {
      for (final r
          in ((c as Map<String, dynamic>)['routings'] as List)
              .cast<Map<String, dynamic>>())
        r['verdict'] as String,
      for (final e in (c['errorCases'] as List).cast<Map<String, dynamic>>())
        if ((e['expect'] as Map<String, dynamic>)['routingVerdict']
            case final String v)
          v,
      for (final r in (c['rootCases'] as List).cast<Map<String, dynamic>>())
        ...?((r['expect'] as Map<String, dynamic>)['routingVerdicts'] as List?)
            ?.cast<String>(),
    },
    why:
        'the codespecs_mapping.md §8.3 routing verdict that decides whether a section reaches the '
        'Phase-4 extract at all — and the two failures it hides are opposite '
        'and both silent: a port that misreads `feedsProcess` as `feedsCode` '
        'puts follow-up prose in front of the authoring agent as if it were '
        'specification, while one that never produces `unrouted` accepts a '
        'section no verdict covers, quietly dropping it instead of failing '
        'ROUTE-TOTAL',
  ),
];

/// Every enum in `lib/` deliberately **not** in [_guarded], with why.
///
/// Totality (ECG1) requires an entry here for anything absent from the registry
/// above, so the list doubles as the standing answer to "which parts of the
/// runtime vocabulary are outside the shared corpus, and on whose authority".
final List<ExemptEnum> _exempt = [
  ExemptEnum(
    enumName: 'CoverageClass',
    reason: ExemptionReason.processCheck,
    note:
        'The Project Idea coverage classes (covered / via / excluded / '
        'uncovered) of spec_checks.dart; pinned by tom_specs_clitool\'s '
        'test/spec_checks/project_idea_coverage_test.dart.',
  ),
  ExemptEnum(
    enumName: 'SecondaryKind',
    reason: ExemptionReason.processCheck,
    note:
        'The four patterns of the marker tool in spec_checks.dart '
        '(provenance, trace, editorial, references); a Dart-only process '
        'check, pinned by tom_specs_clitool\'s '
        'test/spec_checks/mark_secondary_test.dart.',
  ),
  ExemptEnum(
    enumName: 'ValueRole',
    reason: ExemptionReason.processCheck,
    note:
        'Whether a YAML value the layout-keeping rewrite of spec_checks.dart '
        'located is narrative (where question blocks live) or a leaf; what it '
        'drives is guarded by tom_specs_clitool\'s answer-import tests '
        '(test/spec_checks/import_sbp_answers_test.dart).',
  ),
  ExemptEnum(
    enumName: '_AtomKind',
    reason: ExemptionReason.internal,
    note:
        'The portable pattern matcher\'s atom taxonomy (literal / any / '
        'anchor / class), private to spec_text_pattern.dart. A pattern is '
        'compiled and matched entirely within the library; only the resulting '
        'spans leave it, and those are what query_cases.json pins across all '
        'nine runtimes. A port is free to represent atoms differently — a C '
        'tagged union, a Rust enum with payload — so long as the spans agree.',
  ),
  ExemptEnum(
    enumName: '_Line',
    reason: ExemptionReason.internal,
    note:
        'What a line of a value is for spec_value_markdown.dart\'s normalizer '
        '(prose, fenced code, blockquote, div fence), private to the library. '
        'Only the normalized text leaves it, and that is what '
        'value_markdown_cases.json pins across the runtimes.',
  ),
  ExemptEnum(
    enumName: '_Repeat',
    reason: ExemptionReason.internal,
    note:
        'The same matcher\'s quantifier taxonomy, private for the same '
        'reason and pinned by the same spans in query_cases.json.',
  ),
  ExemptEnum(
    enumName: '_Shape',
    reason: ExemptionReason.internal,
    note:
        'The shape of a position in spec_place.dart\'s subtree walk (section, '
        'list, form, content), private to the library. Only the public '
        'SpecPlaceKind a resolution answers leaves it, and that is what '
        'link_reader_cases.json pins.',
  ),
  ExemptEnum(
    enumName: 'SomMetaKind',
    reason: ExemptionReason.mirrors,
    names: SomMetaKind.values.map((v) => v.name).toList(),
    mirrorNames: SpecFieldKind.values.map((v) => v.name).toList(),
    note:
        'The metadata tree\'s spelling of the same SOM §7.1 kind vocabulary as '
        'SpecFieldKind, which is registered. The tree is built from the model '
        'rather than serialized, so there is no token in the corpus to diff '
        'against; ECG4 pins the two enums constant-for-constant instead, which '
        'is the stronger statement — a constant added to either alone fails.',
  ),
  ExemptEnum(
    enumName: 'SpecChipRole',
    reason: ExemptionReason.presentation,
    note:
        'The display semantics the editor and the reviewer share so they '
        'cannot disagree about what a marker means. It lives here to be '
        'inherited by two Flutter apps, not because it is part of the '
        'nine-language contract, and is already pinned against the shipped '
        'model asset by kRenderedAnnotations. No port will implement it.',
  ),
  ExemptEnum(
    enumName: 'NotationReadingMode',
    reason: ExemptionReason.presentation,
    note:
        'How a reader shows a reading-notation element (shown, collapsed, '
        'compact, marker, dimmed): the MD Browser\'s and the TomSpecs '
        'editor\'s display modes, kept here so the Flutter readers share one '
        'kind table. The notation itself (NotationElementType, '
        'NotationFindingCode) is guarded; how it is shown is no part of the '
        'nine-language contract, and spec_notation_reading_test pins it.',
  ),
];

// ---------------------------------------------------------------------------
// The guard
// ---------------------------------------------------------------------------

void main() {
  final corpusDir = Directory(
    '${Directory.current.path}/../tom_som_conformance/corpus',
  );

  dynamic corpus(String name) =>
      jsonDecode(File('${corpusDir.path}/$name').readAsStringSync());

  // Every token a guarded enum's tables exercise, its main table and the
  // further ones together.
  Set<String> exercisedBy(CorpusGuardedEnum g) => {
    ...g.exercised(corpus(g.corpusFile)),
    for (final e in g.moreCorpora.entries) ...e.value(corpus(e.key)),
  };

  test('ECG1: every enum in lib/ is corpus-guarded or explicitly exempt '
      '[2026-08-09]', () {
    // Deliberately a source parse rather than reflection, for the reason the
    // structural-accessor guard states: the point is to notice when someone
    // **adds** an enum, and a source parse sees the declaration whether or not
    // this test — or anything else — ever references it.
    final declared = <String, String>{};
    for (final f
        in Directory('${Directory.current.path}/lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      for (final m in RegExp(
        r'^enum\s+(\w+)\s*\{',
        multiLine: true,
      ).allMatches(f.readAsStringSync())) {
        declared[m.group(1)!] = f.path.split('/lib/').last;
      }
    }
    expect(
      declared,
      isNotEmpty,
      reason:
          'the source parse found no enums at all — it has stopped '
          'matching the declarations it is supposed to police',
    );

    final accounted = {
      ..._guarded.map((g) => g.enumName),
      ..._exempt.map((e) => e.enumName),
    };

    final unaccounted = declared.keys.where((n) => !accounted.contains(n));
    expect(
      unaccounted,
      isEmpty,
      reason:
          'these enums are declared in lib/ and neither guarded nor '
          'exempt: ${unaccounted.map((n) => '$n (${declared[n]})').join(', ')}'
          ' — a nine-language enumeration with no corpus table is invisible, '
          'not merely untested, so say which it is: add a CorpusGuardedEnum '
          'entry, or an ExemptEnum entry naming the reason and the todo',
    );

    final stale = accounted.where((n) => !declared.containsKey(n));
    expect(
      stale,
      isEmpty,
      reason:
          'the table accounts for ${stale.join(', ')}, which lib/ no '
          'longer declares — remove the entry rather than leaving a rule '
          'about a vocabulary that is gone',
    );
  });

  group('ECG2: every guarded constant has a corpus case [2026-08-09]', () {
    for (final g in _guarded) {
      test(g.enumName, () {
        final exercised = exercisedBy(g);
        final uncovered = g.declared.entries
            .where((e) => !exercised.contains(e.value))
            .where((e) => !g.waived.containsKey(e.key))
            .map((e) => e.key)
            .toList();
        expect(
          uncovered,
          isEmpty,
          reason:
              '${g.corpusFile} exercises no case producing '
              '${uncovered.join(', ')}. Add one — and implement it in all '
              'nine runtimes — rather than shipping ${g.why}.',
        );
      });
    }
  });

  group('ECG3: no waiver outlives its cause [2026-08-09]', () {
    // A waiver names the todo that ends it. With no waiver this group emits
    // no tests, which is the goal state.
    for (final g in _guarded.where((g) => g.waived.isNotEmpty)) {
      test(g.enumName, () {
        final exercised = exercisedBy(g);
        final stale = g.waived.keys.where(
          (n) => exercised.contains(g.declared[n]),
        );
        expect(
          stale,
          isEmpty,
          reason:
              '${g.enumName}.${stale.join(', ')} is waived but '
              '${g.corpusFile} now exercises it — delete the waiver, and '
              'close the todo it names',
        );

        final unknown = g.waived.keys.where((n) => !g.declared.containsKey(n));
        expect(
          unknown,
          isEmpty,
          reason:
              '${g.enumName} waives ${unknown.join(', ')}, which is not '
              'one of its constants — a waiver that names nothing silently '
              'protects nothing',
        );
      });
    }
  });

  test('ECG4: a mirrored enum matches its twin constant-for-constant '
      '[2026-08-09]', () {
    final mirrors = _exempt
        .where((e) => e.reason == ExemptionReason.mirrors)
        .toList();
    expect(
      mirrors,
      isNotEmpty,
      reason:
          'the mirrors reason is unused — drop it from ExemptionReason '
          'rather than leaving an unexercised exemption kind available',
    );
    for (final e in mirrors) {
      expect(e.names, isNotNull, reason: '${e.enumName} declares no names');
      expect(
        e.names,
        e.mirrorNames,
        reason:
            '${e.enumName} claims to mirror a registered enum but their '
            'constants differ — either restore the correspondence, or drop '
            'the mirrors exemption and give ${e.enumName} a corpus table of '
            'its own, because the twin\'s coverage no longer carries it',
      );
    }
  });

  group('ECG5: every corpus token names a real constant [2026-08-09]', () {
    for (final g in _guarded) {
      test(g.enumName, () {
        // The reverse direction, and the reason it earns its place: an
        // extractor that reads the wrong key would return tokens that are not
        // constants, and ECG2 alone would report that as *missing coverage* —
        // pointing at the enum instead of at the extractor.
        final tokens = g.declared.values.toSet();
        final unknown = exercisedBy(g).where((t) => !tokens.contains(t));
        expect(
          unknown,
          isEmpty,
          reason:
              '${g.corpusFile} exercises ${unknown.join(', ')}, which '
              '${g.enumName} does not declare — either the extractor is '
              'reading the wrong key, or the corpus expects a constant the '
              'reference runtime has dropped',
        );
      });
    }
  });

  test('ECG6: every exemption states its reason and its exit [2026-08-09]', () {
    for (final e in _exempt) {
      expect(e.note.trim(), isNotEmpty, reason: '${e.enumName} has no note');
      if (!e.reason.isTemporary) continue;
      // Every temporary exemption is temporary *by reference*: it names the
      // todo that ends it, so the list cannot quietly become permanent.
      expect(
        e.note,
        matches(RegExp(r'\b[a-z0-9][a-z0-9_]*\d+_[a-zäñöüß]{4}-[a-z0-9-]+')),
        reason:
            '${e.enumName} is exempt as ${e.reason.name}, which is a '
            'temporary state, but its note names no todo that ends it',
      );
    }
  });
}

/// Every annotation a list operation of `annotation_cases.json` returns.
Iterable<Map<String, dynamic>> _listedAnnotations(dynamic corpus) sync* {
  for (final c
      in ((corpus as Map<String, dynamic>)['cases'] as List)
          .cast<Map<String, dynamic>>()) {
    final ops = (c['ops'] as List).cast<Map<String, dynamic>>();
    final results = ((c['expect'] as Map)['results'] as List);
    for (var i = 0; i < ops.length; i++) {
      if (ops[i]['op'] != 'list') continue;
      yield* (results[i] as List).cast<Map<String, dynamic>>();
    }
  }
}

/// The verdict values an impact-set case reports as `invalidVerdict`.
Set<String> _invalidVerdicts(Map<String, dynamic> k) => {
  for (final f
      in (((k['expect'] as Map)['result'] as Map?)?['findings'] as List?) ??
          const [])
    if ((f as Map)['code'] == 'invalidVerdict')
      ?RegExp(r'^"(\w+)"').firstMatch(f['message'] as String)?.group(1),
};
