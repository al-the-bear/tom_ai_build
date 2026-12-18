// Imports the answers typed into a document's markdown
// rendition back into its YAML.
//
// The YAML is the document of record; the rendition is regenerated from it.
// An answer typed into the rendition is found with the SOM markdown codec
// (`SpecDocumentMarkdown.parse`, SOM § 11) and written into the YAML in place:
//
//   1. Refusal check — the edited markdown, with every answer region
//      neutralised, must equal the rendition of the current YAML neutralised
//      the same way. Anything else means the markdown is stale or carries
//      other edits. `allowOtherEdits` skips this check.
//   2. Changed values — the codec parses both the regenerated rendition and
//      the edited markdown; the values whose staged text differs are the
//      edits. Parsing both sides (rather than comparing the edited parse with
//      the document) cancels out the places where the codec does not
//      round-trip a document exactly. Changes to form
//      fields, lists, headlines or codeSpecs are refused in every mode.
//   3. Answers — a changed value that differs only in its answers yields one
//      answer per changed question. Each is written into the YAML value that
//      holds the question's block, found by its question id — `BQ-nn` or
//      `PR-nn`, unique in the document — with the runtime's `setAnswer`, which
//      replaces exactly the answer.
//   4. Other edits (only with `allowOtherEdits`) — a changed narrative value
//      replaces the YAML value it was parsed from, provided the codec staged
//      it at that value's own path with that value's own text.
//   5. Write-back and verification — only the body lines of the changed
//      `|2-` block scalars are replaced. The new text is decoded again and
//      must yield the old document with exactly the planned values changed.
//
// With a `section` (a document path or the anchor of its heading) the import
// takes everything edited inside that one section instead — narrative
// values, form fields (typed per the model), list items added, removed or
// reordered, headlines — and refuses any change outside it. Both renditions
// are parsed and applied to a copy of the document; the stores that differ
// are the edits. The new document is encoded whole and verified by decoding
// (the MD Browser's Edit with the holder, sauvoc8).
//
// What a question block and its answer are is read by the runtime's
// review-annotation API (`sbp_answers.dart`), not parsed here.
import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'sbp_answers.dart';
import 'sbp_validation.dart';
import 'sbp_yaml_locator.dart';
import 'sbp_yaml_writer.dart';

/// One answer taken from the markdown.
class ImportedAnswer {
  /// Records the answer to [questionId] written into the value at [location].
  const ImportedAnswer({
    required this.questionId,
    required this.location,
    required this.answer,
  });

  /// The question's id (`BQ-125`).
  final String questionId;

  /// The YAML value that holds the question block.
  final ValueLocation location;

  /// The new answer, trimmed; empty when the answer was cleared.
  final String answer;

  /// The report line: `BQ-nn  <section id path>  "<answer first line>"`.
  String get reportLine {
    final first = answer.isEmpty ? '(cleared)' : '"${firstLineOf(answer)}"';
    return '$questionId  ${location.idPath}  $first';
  }
}

/// A narrative value replaced as a whole (only with `allowOtherEdits`).
class ImportedValue {
  /// Records that the value at [location] is replaced.
  const ImportedValue(this.location);

  /// The replaced value's location.
  final ValueLocation location;

  /// The report line: `VALUE  <section id path>`.
  String get reportLine => 'VALUE  ${location.idPath}';
}

/// Thrown when the rewritten YAML does not decode to the planned document.
class ImportVerificationException implements Exception {
  /// Reports the verification failure [message].
  ImportVerificationException(this.message);

  /// What differs.
  final String message;

  @override
  String toString() => 'verification failed: $message';
}

/// The outcome of planning an import.
class ImportPlan {
  ImportPlan._({
    required this.refusals,
    required this.rejections,
    this.answers = const [],
    this.values = const [],
    this.newYaml,
    this.newDocument,
    this.sectionPath,
    this.sectionEdits = const [],
  });

  /// Why the import is refused; empty when it may proceed.
  final List<String> refusals;

  /// The codec's rejections of the edited markdown.
  final List<SpecMarkdownRejection> rejections;

  /// The answers to import, in document order.
  final List<ImportedAnswer> answers;

  /// The narrative values replaced as a whole.
  final List<ImportedValue> values;

  /// The rewritten YAML text, or `null` when nothing changes or the import is
  /// refused.
  final String? newYaml;

  /// The rewritten YAML, decoded and verified.
  final SpecDocument? newDocument;

  /// With a section: its document path.
  final String? sectionPath;

  /// With a section: each value it changes, as `<store> <path>` (`forms`,
  /// `lists`, `content`, `headlines`, …), in store and path order.
  final List<String> sectionEdits;

  /// Whether the import is refused.
  bool get isRefused => refusals.isNotEmpty;

  /// Whether there is anything to write.
  bool get hasChanges => newYaml != null;
}

/// Plans the import of a markdown rendition's answers into a Blueprint YAML.
class AnswerImporter {
  /// Binds the importer to the current [yamlText], its decoded [document] and
  /// the [rendition] of that document.
  AnswerImporter({
    required this.type,
    required this.yamlText,
    required this.document,
    required this.rendition,
    this.allowOtherEdits = false,
    this.section,
    this.changes,
  });

  /// Decodes [yamlText] and renders it, then binds an importer to both.
  ///
  /// [render] writes the rendition the edited one is compared with; by
  /// default the document alone ([SpecRootDefinition.render]). A rendition
  /// written with its document set links the other documents (SOM §11.11),
  /// so a caller that wrote it that way renders it that way here too.
  factory AnswerImporter.forYaml(
    SpecRootDefinition type,
    String yamlText, {
    bool allowOtherEdits = false,
    String Function(SpecDocument document)? render,
    String? section,
    SpecChangeContext? changes,
  }) {
    final doc = type.decode(yamlText);
    return AnswerImporter(
      type: type,
      yamlText: yamlText,
      document: doc,
      rendition: (render ?? type.render)(doc),
      allowOtherEdits: allowOtherEdits,
      section: section,
      changes: changes,
    );
  }

  /// The document's model, root, metadata tree and schema.
  final SpecRootDefinition type;

  /// The current YAML text.
  final String yamlText;

  /// The current YAML, decoded.
  final SpecDocument document;

  /// The rendition of [document].
  final String rendition;

  /// Whether narrative edits other than answers are imported too.
  final bool allowOtherEdits;

  /// The one section whose edits are imported — every kind of value inside
  /// it, nothing outside: a document path, or the anchor of its heading in
  /// the rendition (`<a id="…">`). `null`: answers (and, with
  /// [allowOtherEdits], narrative values) of the whole document.
  final String? section;

  /// A release in work (SOM §11.9.3, *Release change marks*): the edits the
  /// import takes — a narrative value replaced, a section's edits — are
  /// written as release change marks of its change items
  /// ([SpecChangeWriter.adopt]), and the YAML is then written whole (its
  /// layout not kept). A value whose edit is only in its annotation blocks
  /// (an answer) is written plain. Null: plain, as without a release.
  final SpecChangeContext? changes;

  /// How many differing lines a refusal shows per side.
  static const int diffContext = 6;

  /// Plans the import of [editedMarkdown].
  ///
  /// Throws [ImportVerificationException] when the rewritten YAML does not
  /// decode to the planned document.
  ImportPlan plan(String editedMarkdown) {
    final textRefusals = allowOtherEdits || section != null
        ? const <String>[]
        : compareNeutralised(rendition, editedMarkdown);
    final codec = SpecDocumentMarkdown(type.model, document);
    final edited = codec.parse(editedMarkdown);
    if (section != null) {
      return _inRelease(
        _SectionPlanner(this, codec.parse(rendition), edited).run(),
      );
    }
    if (textRefusals.isNotEmpty) {
      return ImportPlan._(
        refusals: textRefusals,
        rejections: edited.rejections,
      );
    }
    return _inRelease(_Planner(this, codec.parse(rendition), edited).run());
  }

  /// [plan] with its document written as release change marks ([changes]):
  /// the planned document adopted onto the current one by the release's
  /// write path, the annotation blocks of every value (the answers) taken
  /// over plainly first, so that only the edits of the text are marked. The
  /// YAML is written whole and verified by decoding.
  ImportPlan _inRelease(ImportPlan plan) {
    final context = changes;
    final planned = plan.newDocument;
    if (context == null || planned == null || plan.isRefused) return plan;
    final view = SpecDocument()..loadJson(document.toJson());
    final target = SpecDocument()..loadJson(document.toJson());
    // The blocks of [now] as [then] has them, or null to leave it.
    String? answered(String now, String then) {
      if (now == then || now.isEmpty) return null;
      final blocks = replaceAnnotationBlocksText(now, then);
      return blocks == null || blocks == now ? null : blocks;
    }

    for (final p in planned.contentPaths) {
      final a = answered(document.content(p) ?? '', planned.content(p) ?? '');
      if (a == null) continue;
      view.setContent(p, a);
      target.setContent(p, a);
    }
    for (final p in planned.formPaths) {
      for (final f in planned.formFieldNames(p)) {
        final a = answered(
          document.formField(p, f) ?? '',
          planned.formField(p, f) ?? '',
        );
        if (a == null) continue;
        view.setFormField(p, f, a);
        target.setFormField(p, f, a);
      }
    }
    SpecChangeWriter(
      target,
      context,
      model: type.model,
    ).adopt(planned, view: view);
    target.modelVersion = document.modelVersion;
    final contents = SpecDocumentYaml.decode(yamlText, type.tree);
    final newYaml = SpecDocumentYaml.encode(
      document: target,
      tree: type.tree,
      modelVersion: contents.modelVersion,
      review: contents.review,
    );
    final decoded = type.decode(newYaml);
    if (jsonEncode(decoded.toJson()) != jsonEncode(target.toJson())) {
      throw ImportVerificationException(
        _Planner._firstDifference(target.toJson(), decoded.toJson()),
      );
    }
    return ImportPlan._(
      refusals: plan.refusals,
      rejections: plan.rejections,
      answers: plan.answers,
      values: plan.values,
      newYaml: newYaml,
      newDocument: decoded,
      sectionPath: plan.sectionPath,
      sectionEdits: plan.sectionEdits,
    );
  }
}

/// The refusal lines for [edited] against [generated], both neutralised;
/// empty when they are equal.
List<String> compareNeutralised(String generated, String edited) {
  final refusals = _compareNeutralisedAsWritten(generated, edited);
  // A markdown that differs from the rendition only in the form of its
  // values is no edit (SOM §11.3, *Markdown inside a value*): both sides are
  // compared again in their canonical form. A refusal names the lines as
  // written.
  if (refusals.isEmpty ||
      _compareNeutralisedAsWritten(
        specNormalizeValueMarkdown(generated),
        specNormalizeValueMarkdown(edited),
      ).isEmpty) {
    return const [];
  }
  return refusals;
}

List<String> _compareNeutralisedAsWritten(String generated, String edited) {
  final a = neutralise(generated);
  final b = neutralise(edited);
  var start = 0;
  while (start < a.length &&
      start < b.length &&
      a[start].text == b[start].text) {
    start++;
  }
  if (start == a.length && start == b.length) return const [];
  var suffix = 0;
  while (suffix < a.length - start &&
      suffix < b.length - start &&
      a[a.length - 1 - suffix].text == b[b.length - 1 - suffix].text) {
    suffix++;
  }
  return [
    'the markdown differs from the rendition of the current YAML in more '
        'than its answers (answers neutralised on both sides):',
    ..._diffSide('rendition', a.sublist(start, a.length - suffix)),
    ..._diffSide('markdown ', b.sublist(start, b.length - suffix)),
  ];
}

List<String> _diffSide(String label, List<NeutralLine> lines) => [
  if (lines.isEmpty) '  $label: (no lines)',
  for (final l in lines.take(AnswerImporter.diffContext))
    '  $label line ${l.lineNo}: ${l.text}',
  if (lines.length > AnswerImporter.diffContext)
    '  $label ... ${lines.length - AnswerImporter.diffContext} more line(s)',
];

/// One answer that changed between the two parses.
class _AnswerChange {
  const _AnswerChange(this.questionId, this.before, this.after, this.at);

  final String questionId;

  /// The answer in the rendition and in the edited markdown, trimmed.
  final String before;
  final String after;

  /// The change time the edited markdown's label carries, or null.
  final String? at;
}

class _Planner {
  _Planner(this.importer, this.base, this.edited);

  final AnswerImporter importer;
  final SpecMarkdownResult base;
  final SpecMarkdownResult edited;

  final List<String> refusals = [];
  final List<_AnswerChange> answerChanges = [];
  final Map<String, String> wholeValues = {};
  late final Map<String, ValueLocation> locations = locateValues(
    importer.yamlText,
    importer.type.tree,
  );

  ImportPlan run() {
    _checkRejections();
    _checkStructure();
    _collectContentChanges();
    if (refusals.isNotEmpty) return _refused();
    final newValues = <String, String>{};
    final answers = _applyAnswers(newValues);
    final values = _applyWholeValues(newValues);
    if (refusals.isNotEmpty) return _refused();
    if (newValues.isEmpty) {
      return ImportPlan._(refusals: const [], rejections: edited.rejections);
    }
    final newYaml = _rewrite(newValues);
    return ImportPlan._(
      refusals: const [],
      rejections: edited.rejections,
      answers: answers,
      values: values,
      newYaml: newYaml,
      newDocument: _verify(newYaml, newValues),
    );
  }

  ImportPlan _refused() =>
      ImportPlan._(refusals: refusals, rejections: edited.rejections);

  // ---------------------------------------------------------------------------
  // Finding the changes
  // ---------------------------------------------------------------------------

  void _checkRejections() {
    if (edited.rejections.length > base.rejections.length) {
      refusals.add(
        'the codec rejected ${edited.rejections.length} block(s) of the '
        'markdown (listed above); fix them before importing',
      );
    }
  }

  void _checkStructure() {
    _compareStore('form field', base.forms, edited.forms);
    _compareStore('list', base.lists, edited.lists);
    _compareStore('headline', base.headlines, edited.headlines);
    _compareStore('codeSpec', base.codeSpecs, edited.codeSpecs);
    for (final key in edited.content.keys) {
      if (!base.content.containsKey(key)) {
        refusals.add(
          'new value at `$key` (only existing values can be edited)',
        );
      }
    }
    for (final key in base.content.keys) {
      if (!edited.content.containsKey(key)) {
        refusals.add('value removed at `$key`');
      }
    }
  }

  void _compareStore(
    String what,
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) {
    final keys = {...before.keys, ...after.keys};
    for (final key in keys) {
      if (jsonEncode(before[key]) != jsonEncode(after[key])) {
        refusals.add(
          '$what changed at `$key` (only narrative text is imported)',
        );
      }
    }
  }

  void _collectContentChanges() {
    for (final entry in edited.content.entries) {
      final before = base.content[entry.key];
      if (before == null || before == entry.value) continue;
      if (_isAnswerOnly(before, entry.value)) {
        _collectAnswers(before, entry.value);
      } else if (importer.allowOtherEdits) {
        _collectWholeValue(entry.key, before, entry.value);
      } else {
        refusals.add('`${entry.key}` changed outside its answers');
      }
    }
  }

  bool _isAnswerOnly(String before, String after) =>
      questionsIn(before).isNotEmpty &&
      neutralisedText(before) == neutralisedText(after);

  /// The answers that differ between [before] and [after]. Both neutralise to
  /// the same text, so they hold the same questions in the same order.
  void _collectAnswers(String before, String after) {
    final old = questionsIn(before);
    final now = questionsIn(after);
    for (var i = 0; i < old.length; i++) {
      if (old[i].answer == now[i].answer) continue;
      answerChanges.add(
        _AnswerChange(
          old[i].id!,
          old[i].answer,
          now[i].answer,
          now[i].answerChangedAt,
        ),
      );
    }
  }

  void _collectWholeValue(String path, String before, String after) {
    final location = _sourceOf(path, before);
    if (location == null) {
      refusals.add(
        '`$path` changed, but the codec merges it from several YAML values; '
        'edit it in the YAML',
      );
    } else if (location.role != ValueRole.narrative) {
      refusals.add('`${location.idPath}` is not narrative text');
    } else {
      wholeValues[location.path] = after;
    }
  }

  /// The YAML value the codec parsed [path] from: the value at that path, or
  /// — for a form preamble the codec stages at the form's owner — at
  /// `<path>/content`; `null` when neither holds exactly [parsed].
  ValueLocation? _sourceOf(String path, String parsed) {
    for (final candidate in [path, '$path/content']) {
      final loc = locations[candidate];
      // The rendition stages a Markdown value canonically (SOM §11.3,
      // *Markdown inside a value*); the YAML holds it as written.
      if (loc != null &&
          (loc.value == parsed ||
              specNormalizeValueMarkdown(loc.value) == parsed)) {
        return loc;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Applying the changes
  // ---------------------------------------------------------------------------

  List<ImportedAnswer> _applyAnswers(Map<String, String> newValues) {
    final owners = _questionOwners();
    final answers = <ImportedAnswer>[];
    for (final change in answerChanges) {
      final owner = owners[change.questionId];
      if (owner == null) {
        refusals.add(
          '${change.questionId}: no single narrative value in the '
          'YAML holds this question',
        );
        continue;
      }
      final current = newValues[owner.path] ?? owner.value;
      final held = [
        for (final q in questionsIn(current))
          if (q.id == change.questionId) q,
      ];
      if (held.length != 1 || held.single.answer != change.before) {
        refusals.add(
          '${change.questionId}: its answer in the YAML differs '
          'from the rendition',
        );
        continue;
      }
      newValues[owner.path] = withAnswer(
        current,
        change.questionId,
        change.after,
        at: change.at,
      );
      answers.add(
        ImportedAnswer(
          questionId: change.questionId,
          location: owner,
          answer: change.after,
        ),
      );
    }
    answers.sort((a, b) => a.location.keyLine.compareTo(b.location.keyLine));
    return answers;
  }

  /// Question id → the narrative value holding its block; questions found in
  /// more than one value are left out.
  Map<String, ValueLocation> _questionOwners() {
    final narrative = {
      for (final loc in locations.values)
        if (loc.role == ValueRole.narrative) loc.path: loc.value,
    };
    final owners = <String, ValueLocation>{};
    final duplicated = <String>{};
    for (final q in questionsInValues(narrative)) {
      final id = q.id!;
      if (owners.containsKey(id) && owners[id]!.path != q.path) {
        duplicated.add(id);
      }
      owners[id] = locations[q.path]!;
    }
    duplicated.forEach(owners.remove);
    return owners;
  }

  List<ImportedValue> _applyWholeValues(Map<String, String> newValues) {
    final values = <ImportedValue>[];
    for (final entry in wholeValues.entries) {
      if (newValues.containsKey(entry.key)) {
        refusals.add(
          '`${entry.key}` is changed both as an answer and as a '
          'whole value',
        );
        continue;
      }
      newValues[entry.key] = entry.value;
      values.add(ImportedValue(locations[entry.key]!));
    }
    return values;
  }

  // ---------------------------------------------------------------------------
  // Write-back and verification
  // ---------------------------------------------------------------------------

  String _rewrite(Map<String, String> newValues) => rewriteValues(
    importer.yamlText,
    [for (final e in newValues.entries) ValueEdit(locations[e.key]!, e.value)],
  );

  SpecDocument _verify(String newYaml, Map<String, String> newValues) {
    final SpecDocument decoded;
    try {
      decoded = importer.type.decode(newYaml);
    } on SpecYamlFormatException catch (e) {
      throw ImportVerificationException(
        'the rewritten YAML does not decode: $e',
      );
    }
    final expected = SpecDocument()
      ..loadJson(importer.document.toJson())
      ..modelVersion = importer.document.modelVersion;
    newValues.forEach(expected.setContent);
    final want = expected.toJson();
    final got = decoded.toJson();
    if (jsonEncode(want) != jsonEncode(got)) {
      throw ImportVerificationException(_firstDifference(want, got));
    }
    return decoded;
  }

  static String _firstDifference(
    Map<String, Object?> want,
    Map<String, Object?> got,
  ) {
    for (final store in {...want.keys, ...got.keys}) {
      final a = (want[store] as Map<Object?, Object?>?) ?? const {};
      final b = (got[store] as Map<Object?, Object?>?) ?? const {};
      for (final key in {...a.keys, ...b.keys}) {
        if (jsonEncode(a[key]) != jsonEncode(b[key])) {
          return 'the rewritten YAML decodes to a different $store value at '
              '`$key`';
        }
      }
    }
    return 'the rewritten YAML decodes to a different document';
  }
}

/// The import of one section's edits ([AnswerImporter.section]).
class _SectionPlanner {
  _SectionPlanner(this.importer, this.base, this.edited);

  final AnswerImporter importer;
  final SpecMarkdownResult base;
  final SpecMarkdownResult edited;

  ImportPlan run() {
    final refusals = <String>[];
    if (edited.rejections.length > base.rejections.length) {
      return ImportPlan._(
        refusals: [
          'the codec rejected ${edited.rejections.length} block(s) of the '
              'markdown (listed above); fix them before importing',
        ],
        rejections: edited.rejections,
      );
    }
    final section = _resolve(importer.section!);
    if (section == null) {
      return ImportPlan._(
        refusals: [
          'no section `${importer.section}` in the document (a document path '
              'or the anchor of a heading of its rendition)',
        ],
        rejections: edited.rejections,
      );
    }
    // Both parses applied to the document: the values that differ are the
    // edits, and the places where the codec does not round-trip the document
    // exactly (a wrapped line of a table cell) cancel out. Items are compared
    // by their section id, not their position, so an item added or moved does
    // not count as a change of every item after it.
    Map<String, Object?> applied(SpecMarkdownResult r) =>
        (SpecDocument()
              ..loadJson(importer.document.toJson())
              ..applyMarkdownResult(r, allowRejections: true))
            .toJson();
    final original = importer.document.toJson();
    final before = applied(base);
    final after = applied(edited);
    final ixOriginal = _ItemIndex(original);
    final ixBefore = _ItemIndex(before);
    final ixAfter = _ItemIndex(after);
    final canonSection = ixOriginal.canon(section);
    bool inside(String key) =>
        key == canonSection ||
        key.startsWith('$canonSection/') ||
        key.startsWith('$canonSection-') ||
        key.startsWith('$canonSection@');

    // The new document, canonical: the original with the edits applied.
    final next = <String, Map<String, Object?>>{
      for (final MapEntry(:key, :value) in original.entries)
        if (value is Map)
          key: {
            for (final e in value.entries)
              ixOriginal.canon(e.key as String): key == 'lists'
                  ? ixOriginal.canonList(e.value as Map)
                  : jsonDecode(jsonEncode(e.value)),
          },
    };
    final edits = <String>[];
    void outside(String what, String key) =>
        refusals.add('$what changed at `$key`, outside the section `$section`');

    for (final store in ({...before.keys, ...after.keys}.toList()..sort())) {
      final b = ixBefore.canonStore(before[store]);
      final a = ixAfter.canonStore(after[store]);
      final target = next.putIfAbsent(store, () => {});
      for (final key in ({...b.keys, ...a.keys}.toList()..sort())) {
        final was = b[key], now = a[key];
        switch (store) {
          case 'lists':
            final wasItems = was == null
                ? null
                : ixBefore.canonList(was as Map)['items'];
            final nowItems = now == null
                ? null
                : ixAfter.canonList(now as Map)['items'];
            if (jsonEncode(wasItems) == jsonEncode(nowItems)) continue;
            if (!inside(key)) {
              outside(store, key);
              continue;
            }
            if (now == null) {
              target.remove(key);
            } else {
              target[key] = ixAfter.canonList(now as Map);
            }
            edits.add('$store $key');
          case 'forms':
            final wasFields = (was as Map?) ?? const {};
            final nowFields = (now as Map?) ?? const {};
            for (final field in {...wasFields.keys, ...nowFields.keys}) {
              final v = nowFields[field];
              if (jsonEncode(wasFields[field]) == jsonEncode(v)) continue;
              if (!inside(key)) {
                outside('form field `$field`', key);
                continue;
              }
              final fields = (target[key] ??= <String, Object?>{}) as Map;
              if (v == null) {
                fields.remove(field);
                if (fields.isEmpty) target.remove(key);
              } else {
                fields[field] = v;
              }
              edits.add('$store $key $field');
            }
          case 'headlines':
            // The title the reader sees: the stored headline, else the
            // default, which for an item names its position.
            if (_shownTitle(before, ixBefore, key) ==
                _shownTitle(after, ixAfter, key)) {
              continue;
            }
            if (!inside(key)) {
              outside(store, key);
              continue;
            }
            if (now == null) {
              target.remove(key);
            } else {
              target[key] = now;
            }
            edits.add('$store $key');
          default:
            if (jsonEncode(was) == jsonEncode(now)) continue;
            if (!inside(key)) {
              outside(store, key);
              continue;
            }
            if (now == null) {
              target.remove(key);
            } else {
              target[key] = jsonDecode(jsonEncode(now));
            }
            edits.add('$store $key');
        }
      }
    }
    if (refusals.isNotEmpty) {
      return ImportPlan._(
        refusals: refusals,
        rejections: edited.rejections,
        sectionPath: section,
      );
    }
    if (edits.isEmpty) {
      return ImportPlan._(
        refusals: const [],
        rejections: edited.rejections,
        sectionPath: section,
      );
    }
    final positional = <String, Object?>{
      for (final MapEntry(:key, :value) in next.entries)
        if (value.isNotEmpty)
          key: {
            for (final e in value.entries)
              ixAfter.decanon(e.key): key == 'lists'
                  ? ixAfter.decanonList(e.value as Map)
                  : e.value,
          },
    };
    final document = SpecDocument()
      ..loadJson(positional)
      ..modelVersion = importer.document.modelVersion;
    final tree = importer.type.tree;
    final contents = SpecDocumentYaml.decode(importer.yamlText, tree);
    final newYaml = SpecDocumentYaml.encode(
      document: document,
      tree: tree,
      modelVersion: contents.modelVersion,
      review: contents.review,
    );
    final SpecDocument decoded;
    try {
      decoded = importer.type.decode(newYaml);
    } on SpecYamlFormatException catch (e) {
      throw ImportVerificationException(
        'the rewritten YAML does not decode: $e',
      );
    }
    if (jsonEncode(decoded.toJson()) != jsonEncode(document.toJson())) {
      throw ImportVerificationException(
        _Planner._firstDifference(document.toJson(), decoded.toJson()),
      );
    }
    return ImportPlan._(
      refusals: const [],
      rejections: edited.rejections,
      newYaml: newYaml,
      newDocument: decoded,
      sectionPath: section,
      sectionEdits: edits,
    );
  }

  /// The title the rendition shows at canonical [key] of [json]: its stored
  /// headline, else — for a list item — the default `<stem> <position>`;
  /// null for a section without a stored headline (its title is its own).
  String? _shownTitle(Map<String, Object?> json, _ItemIndex ix, String key) {
    final path = ix.decanon(key);
    final stored = (json['headlines'] as Map?)?[path];
    if (stored != null) return stored as String;
    final list = ix.listOf[path];
    if (list == null) return null;
    final node = importer.type.tree.byPath(list);
    if (node == null) return null;
    return '${SpecDocumentMarkdown.itemStemOf(node)} ${ix.position[path]}';
  }

  /// The document path [section] names: a path of the document as given, or
  /// the path of the heading whose anchor (`<a id="…">`) it is.
  String? _resolve(String section) {
    final type = importer.type;
    final root = type.model.roots.firstWhere((r) => r.type == type.rootType);
    final map = SpecDocumentMarkdown(
      type.model,
      importer.document,
    ).exportRootWithMap(root);
    final paths = map.headingPaths.values.toSet();
    if (paths.contains(section)) return section;
    final lines = map.markdown.split('\n');
    final tag = '<a id="$section"></a>';
    for (final MapEntry(key: line, value: path) in map.headingPaths.entries) {
      if (lines[line - 1].contains(tag)) return path;
    }
    return null;
  }
}

/// The items of a document's lists ([SpecDocument.toJson] form) keyed by
/// identity: a positional item path (`<list>-<n>`) has a canonical form
/// `<canonical list>@<section id>`, so two documents holding the same items
/// in another order address each by the same key. An item without a stored
/// id keeps its position.
class _ItemIndex {
  _ItemIndex(Map<String, Object?> json) {
    final lists = (json['lists'] as Map?) ?? const {};
    // Outer lists first: a nested list's path holds its outer item's path.
    final keys = lists.keys.cast<String>().toList()
      ..sort((a, b) => a.length.compareTo(b.length));
    for (final listPath in keys) {
      final entry = lists[listPath] as Map;
      final ids = (entry['ids'] as Map?) ?? const {};
      final listCanon = canon(listPath);
      final items = (entry['items'] as List).cast<String>();
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final id = ids[item];
        final c = id == null
            ? '$listCanon${item.substring(listPath.length)}'
            : '$listCanon@$id';
        _toCanon[item] = c;
        _fromCanon[c] = item;
        listOf[item] = listPath;
        position[item] = i + 1;
      }
    }
  }

  final Map<String, String> _toCanon = {};
  final Map<String, String> _fromCanon = {};

  /// Item path → its list's path, and its 1-based position there.
  final Map<String, String> listOf = {};
  final Map<String, int> position = {};

  String canon(String key) => _replacePrefix(key, _toCanon);

  String decanon(String key) => _replacePrefix(key, _fromCanon);

  /// [store] with every key canonical.
  Map<String, Object?> canonStore(Object? store) => {
    if (store is Map)
      for (final e in store.entries) canon(e.key as String): e.value,
  };

  /// A `lists` entry (`seq`, `items`, `ids`) with its item paths canonical.
  Map<String, Object?> canonList(Map entry) => _mapList(entry, canon);

  /// A canonical `lists` entry back in positional form.
  Map<String, Object?> decanonList(Map entry) => _mapList(entry, decanon);

  static Map<String, Object?> _mapList(Map entry, String Function(String) f) {
    final ids = entry['ids'] as Map?;
    return {
      'seq': entry['seq'],
      'items': [for (final i in (entry['items'] as List).cast<String>()) f(i)],
      if (ids != null)
        'ids': {for (final e in ids.entries) f(e.key as String): e.value},
    };
  }

  /// [key] with its longest prefix found in [map] (the whole key, or a part
  /// ending before a `/` or `-`) replaced.
  static String _replacePrefix(String key, Map<String, String> map) {
    final whole = map[key];
    if (whole != null) return whole;
    for (var i = key.length - 1; i > 0; i--) {
      final c = key[i];
      if (c != '/' && c != '-') continue;
      final hit = map[key.substring(0, i)];
      if (hit != null) return '$hit${key.substring(i)}';
    }
    return key;
  }
}
