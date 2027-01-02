// The release-change-marks tier of the conformance corpus (SOM §11.9.3
// *Release change marks*, SOM §11.9.5, SOM §11.9.6 *Release change marks*,
// SOM §11.2 `changes`): two case files the Dart reference builds and the
// TypeScript runtime replays, byte for byte:
//
// - `tom_som_conformance/corpus/release_mark_cases.json` — the notation read:
//   the change-item token parsed, listed, validated, never decided in a
//   review; golden log `golden/release_marks/dart.log`;
// - `tom_som_conformance/corpus/change_write_cases.json` — the write path
//   (`SpecChangeWriter`, `changeMarkText`, `specChangeMode`) and the writers
//   on it; golden log `golden/change_write/dart.log`.
//
// Both use the model `change_marks.meta.json` (the release fixture's model,
// `release.meta.json`, with a typed requirement form and an embedded task
// register), the documents `change_marks/change_marks.sbp.tomspecs.yaml` and
// `release/release.prm.tomspecs.yaml`, and the schema folder
// `change_schemas/` (the task register's schema, whose prose fields declare
// `contentMediaType: text/markdown`). The token cases are not in
// `change_mark_cases.json`; all nine runtimes replay these two as well (the
// parity table of this package's `conformance:` section).
//
// The Dart reference writes every file here (`UPDATE_CORPUS=1` or
// `UPDATE_CHANGE_MARKS=1`) and, on every run, replays the committed cases.
//
// A case's document is a corpus file; its `edits` are applied in order
// first, plainly (`SpecDocument` setters):
//
// | op | fields |
// | --- | --- |
// | content | path, value ("" clears) |
// | formField | path, field, value |
// | headline | path, value |
// | changes | path, value (list) |
// | embedded | path, value (setEmbedded with the corpus schemas) |
// | removeItem | path (removeListItem) |
//
// `release_mark_cases.json` case kinds (each: `name`, `kind`, inputs,
// `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | text | value, op (acceptAll, rejectAll, applyAccept, applyReject, applyAcceptSkip, strip, acceptRelease, rejectRelease, releaseClean, removeBlocks), | text, hasReleaseChanges |
// | list | document, edits | marks, annotations, counts |
// | roundTrip | document, edits | yaml, markdown, again |
// | validate | document, edits | errors [{path, code, message}] |
// | decide | document, edits, context? (a release in work: the annotations write through a SpecChangeWriter), op (acceptAll, rejectAll, removeAll, decideMarks + decisions, applyMark + path/field/index/accept) | report or error, diff |
// | propose | document, edits, path, field, text, author, at | text or error, marks |
//
// `change_write_cases.json` case kinds:
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | text | current, text, changeItems, author, at | the SpecChangeMarkedText |
// | mode | prmEdits, allowReleased | mode, or refused |
// | writer | document, edits, prm? {edits, allowReleased}, context, ops | writer (marked / plain / refused), outcomes, diff |
// | editor | document, edits, context, ops (SpecEditor) | outcomes, diff |
// | annotations | document, edits, context, ops (setMarked, markAgainst) | outcomes, diff |
// | adopt | document, edits, context, viewOps, renamed | diff |
// | renameId | edits {document → edits}, context, from, to | changes, diffs |
//
// A `diff` lists every store entry of the document that the case changed,
// `[key, before, after]` in key order (`content|<path>`,
// `forms|<path>|<field>`, `headlines|<path>`, `lists|<path>` — the items and
// their ids —, `codeSpecs|<path>`, `units|<path>`, `changes|<path>`), a
// missing entry `null`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';
import 'strip_case_runner.dart';

/// The corpus file of the Blueprint the cases write into.
const changeMarksSbpFile = 'change_marks/change_marks.sbp.tomspecs.yaml';

/// The schema folder of the task register.
const changeSchemasDir = 'change_schemas';

/// The task register's schema, below [changeSchemasDir].
const changeTodoSchemaFile = 'changetodo/1.0/changetodo.schema.json';

/// Its `$id`.
const changeTodoSchemaId =
    'https://example.org/tom-som-conformance/changetodo/1.0/'
    'changetodo.schema.json';

const _at = '2026-12-05T10:00+01:00';
const _at2 = '2026-12-06T09:30+01:00';
const _author = 'agent_spec_author';
const _tasks = 'SBP/tasks/content';
const _fre = 'SBP/requirements/FRE-REQU-LST';
const _fre1 = '$_fre-1';
const _fre2 = '$_fre-2';

// ---------------------------------------------------------------------------
// The model, the schema and the document
// ---------------------------------------------------------------------------

/// `change_marks.meta.json`: the release fixture's model with a priority
/// (enum) and an effort (int) on the functional requirement's form, and an
/// embedded task register (`SBP/tasks`, schema [changeTodoSchemaId]).
Map<String, Object?> changeMarksMeta() {
  final meta = jsonDecode(jsonEncode(releaseMeta())) as Map<String, dynamic>;
  final classes = meta['classes'] as Map<String, dynamic>;
  final fre = classes['FunctionalRequirementEntry'] as Map<String, dynamic>;
  final form = (fre['fields'] as List).first as Map<String, dynamic>;
  (form['formFields'] as List).addAll([
    {
      'name': 'priority',
      'label': 'priority',
      'type': 'Priority',
      'enumValues': ['high', 'medium', 'low'],
    },
    {'name': 'effort', 'label': 'effort', 'type': 'int'},
  ]);
  final sbp = classes['D00SolutionBlueprint'] as Map<String, dynamic>;
  final fields = sbp['fields'] as List;
  fields.add({
    'name': 'tasks',
    'kind': 'complex',
    'type': 'TaskRegister',
    'serializationOrder': fields.length,
  });
  const embedded = {
    'mediaType': 'application/vnd.tom.conformance.tasks+yaml',
    'schema': changeTodoSchemaId,
    'shape': 'list',
    'itemKey': 'id',
  };
  classes['TaskRegister'] = {
    'name': 'TaskRegister',
    'sectionId': 'TASKS',
    'annotations': [
      {
        'name': 'SectionId',
        'arguments': {'id': 'TASKS'},
      },
    ],
    'fields': [
      {
        'name': 'content',
        'kind': 'content',
        'annotations': [
          {
            'name': 'ContentType',
            'arguments': {
              'type': 'Embedded',
              'description': 'The tasks of the release.',
              ...embedded,
            },
          },
        ],
        'contentType': 'Embedded',
        'embedded': embedded,
        'serializationOrder': 0,
      },
    ],
  };
  meta['classCount'] = classes.length;
  meta['modelVersionLabel'] = 'change-marks-1.0';
  return meta;
}

/// The task register's schema: a list of tasks, each with an `id`, a plain
/// `title`, a prose `description` and a prose `rationale` inside `details`
/// (`contentMediaType: text/markdown`), a `status` and a `due` date.
Map<String, Object?> changeTodoSchema() => {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  r'$id': changeTodoSchemaId,
  'title': 'Change-marks conformance: the task register',
  'type': 'array',
  'items': {
    'type': 'object',
    'required': ['id', 'title'],
    'properties': {
      'id': {'type': 'string', 'pattern': r'^T-[0-9]+$'},
      'title': {'type': 'string'},
      'description': {'type': 'string', 'contentMediaType': 'text/markdown'},
      'status': {
        'enum': ['open', 'done'],
      },
      'due': {'type': 'string', 'format': 'date'},
      'details': {
        'type': 'object',
        'properties': {
          'rationale': {'type': 'string', 'contentMediaType': 'text/markdown'},
          'owner': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    },
    'additionalProperties': false,
  },
};

/// The tasks of the base Blueprint.
const List<Map<String, Object?>> changeMarksTasks = [
  {
    'id': 'T-1',
    'title': 'Export audit',
    'description': 'Write the export to the audit log.',
    'status': 'open',
    'due': '2027-03-01',
    'details': {'rationale': 'Auditors ask for it.', 'owner': 'platform'},
  },
  {
    'id': 'T-2',
    'title': 'Expiry job',
    'description': 'Run the expiry job every hour.',
    'status': 'open',
    'due': '2027-03-15',
  },
];

/// The base Blueprint: the release fixture's, with a priority and an effort
/// on its first requirement, a headline on it, and the task register.
SpecDocument changeMarksBlueprint(SpecModel model, SpecSchemaResolver schemas) {
  final d = releaseBlueprint();
  d.setFormField('$_fre1/content', 'priority', 'high');
  d.setFormField('$_fre1/content', 'effort', '8');
  d.setHeadline(_fre1, 'Tenant export');
  d.setContent(
    'SBP/SCOPE',
    'The release covers the export.\n\nSessions expire after 30 minutes of '
        'inactivity.',
  );
  d.setEmbedded(_tasks, changeMarksTasks, model: model, schemas: schemas);
  return d;
}

const _enc = JsonEncoder.withIndent('  ');

/// [json] as the corpus writes it.
String changeMarksJsonFile(Object? json) => '${_enc.convert(json)}\n';

/// The corpus files of the tier besides the cases, by path below the
/// corpus folder: the model, the schema, the Blueprint. [corpusDir] is
/// where the schema is read from while the Blueprint is written.
Map<String, String> changeMarksCorpusFiles(String corpusDir) {
  final meta = changeMarksMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  final schemaText = changeMarksJsonFile(changeTodoSchema());
  final dir = Directory('$corpusDir/$changeSchemasDir/changetodo/1.0')
    ..createSync(recursive: true);
  File('${dir.path}/changetodo.schema.json').writeAsStringSync(schemaText);
  final schemas = SpecSchemaResolver(
    overrideDirs: ['$corpusDir/$changeSchemasDir'],
  );
  return {
    'change_marks.meta.json': changeMarksJsonFile(meta),
    '$changeSchemasDir/$changeTodoSchemaFile': schemaText,
    changeMarksSbpFile: SpecDocumentYaml.encode(
      document: changeMarksBlueprint(model, schemas),
      tree: buildSomMetaTree(model, rootType: 'D00SolutionBlueprint'),
    ),
  };
}

// ---------------------------------------------------------------------------
// Replaying
// ---------------------------------------------------------------------------

/// What every case is replayed with.
class ChangeMarksContext {
  /// The corpus folder.
  final String corpusDir;

  /// The model of `change_marks.meta.json`.
  final SpecModel model;

  /// The schemas: the corpus's [changeSchemasDir] first.
  final SpecSchemaResolver schemas;

  /// Creates a context.
  ChangeMarksContext(this.corpusDir, this.model)
    : schemas = SpecSchemaResolver(
        overrideDirs: ['$corpusDir/$changeSchemasDir'],
      );

  final Map<String, SomMetaTree> _trees = {};

  /// The tree of [rootType].
  SomMetaTree tree(String rootType) => _trees.putIfAbsent(
    rootType,
    () => buildSomMetaTree(model, rootType: rootType),
  );

  /// The root type of a document's YAML [text].
  String rootOf(String text) => model.roots
      .firstWhere(
        (r) => RegExp(
          '^\\s*${RegExp.escape(r.sectionId ?? '')} '
          '${RegExp.escape(r.type)}:',
          multiLine: true,
        ).hasMatch(text),
      )
      .type;

  /// The document of the corpus file [file] with [edits] applied.
  SpecDocument load(String file, [List? edits]) {
    final text = File('$corpusDir/$file').readAsStringSync();
    final doc = SpecDocument.fromYaml(text, tree(rootOf(text)));
    doc.embeddedBinding = null;
    for (final e in (edits ?? const []).cast<Map>()) {
      final path = e['path'] as String;
      switch (e['op']) {
        case 'content':
          doc.setContent(path, e['value'] as String);
        case 'formField':
          doc.setFormField(path, e['field'] as String, e['value'] as String);
        case 'headline':
          doc.setHeadline(path, e['value'] as String);
        case 'changes':
          doc.setChanges(path, (e['value'] as List).cast<String>());
        case 'embedded':
          doc.setEmbedded(path, e['value'], model: model, schemas: schemas);
        case 'removeItem':
          doc.removeListItem(path);
        default:
          throw ArgumentError('unknown edit ${e['op']}');
      }
    }
    return doc;
  }
}

/// The store entries of [doc], flattened (see the file comment).
Map<String, String> changeMarksStores(SpecDocument doc) {
  final out = <String, String>{};
  for (final p in doc.contentPaths) {
    out['content|$p'] = doc.content(p)!;
  }
  for (final p in doc.formPaths) {
    for (final f in doc.formFieldNames(p)) {
      out['forms|$p|$f'] = doc.formField(p, f)!;
    }
  }
  for (final p in doc.headlinePaths) {
    out['headlines|$p'] = doc.headline(p)!;
  }
  for (final p in doc.listPaths) {
    out['lists|$p'] = [
      for (final i in doc.listItems(p))
        doc.itemSectionId(i) == null ? i : '$i=${doc.itemSectionId(i)}',
    ].join(',');
  }
  for (final p in doc.codeSpecPaths) {
    out['codeSpecs|$p'] = doc.codeSpec(p)!;
  }
  for (final p in doc.unitsPaths) {
    out['units|$p'] = doc.units(p)!;
  }
  for (final p in doc.changesPaths) {
    out['changes|$p'] = doc.changes(p)!.join(',');
  }
  return out;
}

/// The entries [after] changed against [before], `[key, before, after]`,
/// in key order.
List<List<String?>> changeMarksDiff(
  Map<String, String> before,
  SpecDocument after,
) {
  final now = changeMarksStores(after);
  return [
    for (final k in ({...before.keys, ...now.keys}.toList()..sort()))
      if (before[k] != now[k]) [k, before[k], now[k]],
  ];
}

Map<String, Object?> _refusal(Object e) => switch (e) {
  SpecChangeRefusal() => {'refused': e.toJson()},
  SpecReviewAnnotationError() => {'error': e.message},
  SpecEmbeddedException() => {'error': '${e.code.name}: ${e.message}'},
  ArgumentError() => {'error': '${e.message}'},
  _ => throw e,
};

const _validationCodes = {
  'annotationMalformed',
  'changeTokenWithoutMark',
  'changeTokenMalformed',
  'changeItemInvalid',
  'changesMalformed',
  'embeddedSchema',
  'embeddedParse',
};

/// The outcome of case [c] of `release_mark_cases.json`, as its `expect`.
Map<String, Object?> runReleaseMarkCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  SpecDocument doc() => ctx.load(c['document'] as String, c['edits'] as List?);
  switch (c['kind']) {
    case 'text':
      final v = c['value'] as String;
      final text = switch (c['op']) {
        'acceptAll' => decideAllMarksText(v, accept: true),
        'rejectAll' => decideAllMarksText(v, accept: false),
        'applyAccept' => applyInlineMarksText(v, accept: true),
        'applyReject' => applyInlineMarksText(v, accept: false),
        'applyAcceptSkip' => applyInlineMarksText(
          v,
          accept: true,
          skipReleaseChanges: true,
        ),
        'strip' => stripAnnotationsText(v),
        'acceptRelease' => acceptReleaseChangesText(v),
        'rejectRelease' => rejectReleaseChangesText(v),
        'releaseClean' => releaseCleanText(v),
        'removeBlocks' => removeAnnotationBlocksText(v),
        _ => throw ArgumentError('unknown op ${c['op']}'),
      };
      return {'text': text, 'hasReleaseChanges': hasReleaseChangeMarks(v)};
    case 'list':
      final api = SpecReviewAnnotations(doc(), qualifier: 'SBP');
      return {
        'marks': [for (final m in api.listMarks()) m.toJson(team: true)],
        'annotations': [
          for (final a in api.list())
            if (a.kind == SpecReviewAnnotationKind.mark) a.toJson(team: true),
        ],
        'counts': api.counts().toJson(),
      };
    case 'roundTrip':
      final d = doc();
      final tree = ctx.tree('D00SolutionBlueprint');
      final yaml = SpecDocumentYaml.encode(document: d, tree: tree);
      final markdown = d.toMarkdown(
        ctx.model,
        rootType: 'D00SolutionBlueprint',
      );
      final back = SpecDocument.fromMarkdown(markdown, ctx.model).document;
      final again = SpecDocumentYaml.encode(document: back, tree: tree);
      return {'yaml': yaml, 'markdown': markdown, 'again': again == yaml};
    case 'validate':
      final d = doc()..embeddedBinding = SpecEmbeddedBinding(ctx.model);
      return {
        'errors': [
          for (final e in validateDocument(ctx.model, d, schemas: ctx.schemas))
            if (_validationCodes.contains(e.code.name))
              {'path': e.path, 'code': e.code.name, 'message': e.message},
        ],
      };
    case 'decide':
      final d = doc();
      final before = changeMarksStores(d);
      final context = c['context'] as Map?;
      final api = SpecReviewAnnotations(
        d,
        changeWriter: context == null
            ? null
            : SpecChangeWriter(
                d,
                _context(context),
                model: ctx.model,
                schemas: ctx.schemas,
              ),
      );
      Map<String, Object?> outcome;
      try {
        final report = switch (c['op']) {
          'acceptAll' => api.acceptAllMarks(path: c['path'] as String?),
          'rejectAll' => api.rejectAllMarks(path: c['path'] as String?),
          'removeAll' => api.removeAllAnnotations(),
          'decideMarks' => api.decideMarks({
            for (final MapEntry(:key, :value)
                in (c['decisions'] as Map).entries)
              key as String: SpecMarkDecision.values.byName(value as String),
          }, revision: api.revision()),
          'applyMark' => () {
            api.applyMark(
              path: c['path'] as String,
              field: c['field'] as String?,
              index: c['index'] as int,
              accept: c['accept'] as bool,
            );
            return const SpecMarkReport();
          }(),
          _ => throw ArgumentError('unknown op ${c['op']}'),
        };
        outcome = {'report': report.toJson(team: true)};
      } on Object catch (e) {
        outcome = _refusal(e);
      }
      return {...outcome, 'diff': changeMarksDiff(before, d)};
    case 'propose':
      final d = doc();
      final api = SpecReviewAnnotations(d);
      Map<String, Object?> outcome;
      try {
        outcome = {
          'result': api
              .setMarked(
                path: c['path'] as String,
                field: c['field'] as String?,
                text: c['text'] as String,
                author: c['author'] as String?,
                at: c['at'] as String?,
              )
              .toJson(),
        };
      } on Object catch (e) {
        outcome = _refusal(e);
      }
      return {
        ...outcome,
        'marks': [for (final m in api.listMarks()) m.toJson(team: true)],
      };
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

SpecChangeContext _context(Map c) => SpecChangeContext(
  (c['changeItems'] as List).cast<String>(),
  author: c['author'] as String?,
  at: c['at'] as String?,
);

/// Applies the writer [op] with [w] (null: the document plainly) to [d].
Map<String, Object?> _writerOp(
  Map op,
  SpecDocument d,
  SpecChangeWriter? w,
  ChangeMarksContext ctx,
) {
  final path = op['path'] as String?;
  try {
    switch (op['op']) {
      case 'setContent':
        if (w == null) {
          d.setContent(path!, op['text'] as String);
          return {'plain': d.content(path) ?? ''};
        }
        return {'result': w.setContent(path!, op['text'] as String).toJson()};
      case 'setFormField':
        if (w == null) {
          d.setFormField(path!, op['field'] as String, op['text'] as String);
          return {'plain': d.formField(path, op['field'] as String) ?? ''};
        }
        return {
          'result': w
              .setFormField(path!, op['field'] as String, op['text'] as String)
              .toJson(),
        };
      case 'setHeadline':
        if (w == null) {
          d.setHeadline(path!, op['text'] as String);
          return {'plain': d.headline(path) ?? ''};
        }
        return {'result': w.setHeadline(path!, op['text'] as String).toJson()};
      case 'markAgainst':
        return {
          'result': w!
              .markAgainst(
                path!,
                op['field'] as String?,
                op['earlier'] as String,
              )
              .toJson(),
        };
      case 'addListItem':
        final id = op['sectionId'] as String?;
        return {
          'path': w == null
              ? d.addListItem(path!, sectionId: id)
              : w.addListItem(path!, sectionId: id),
        };
      case 'removeListItem':
        return {
          'ok': w == null ? d.removeListItem(path!) : w.removeListItem(path!),
        };
      case 'moveListItem':
        final move = w == null
            ? d.moveListItem(
                ctx.model,
                path!,
                op['toIndex'] as int,
                toList: op['toList'] as String?,
              )
            : w.moveListItem(
                ctx.model,
                path!,
                op['toIndex'] as int,
                toList: op['toList'] as String?,
              );
        return {'path': move.path};
      case 'setItemSectionId':
        if (w == null) {
          d.setItemSectionId(path!, op['sectionId'] as String);
        } else {
          w.setItemSectionId(path!, op['sectionId'] as String);
        }
        return {'ok': true};
      case 'clearSection':
        if (w == null) {
          d.removeValuesUnder(path!);
        } else {
          w.clearSection(path!);
        }
        return {'ok': true};
      case 'setEmbedded':
        if (w == null) {
          d.setEmbedded(
            path!,
            op['value'],
            model: ctx.model,
            schemas: ctx.schemas,
          );
        } else {
          w.setEmbedded(path!, op['value']);
        }
        return {'text': d.content(path) ?? ''};
    }
  } on Object catch (e) {
    return _refusal(e);
  }
  throw ArgumentError('unknown op ${op['op']}');
}

/// The outcome of case [c] of `change_write_cases.json`, as its `expect`.
Map<String, Object?> runChangeWriteCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  switch (c['kind']) {
    case 'text':
      return changeMarkText(
        c['current'] as String,
        c['text'] as String,
        changeItems: (c['changeItems'] as List).cast<String>(),
        author: c['author'] as String?,
        changedAt: c['at'] as String?,
      ).toJson();
    case 'mode':
      final prm = ctx.load(releasePrmFile, c['prmEdits'] as List);
      try {
        return {
          'mode': specChangeMode(
            specReleaseOfPrm(ctx.model, prm),
            allowReleased: c['allowReleased'] == true,
          ).name,
        };
      } on SpecChangeRefusal catch (e) {
        return {'refused': e.toJson()};
      }
    case 'writer':
      final d = ctx.load(c['document'] as String, c['edits'] as List?);
      final before = changeMarksStores(d);
      SpecChangeWriter? w;
      String state;
      try {
        final prm = c['prm'] as Map?;
        final ctxJson = c['context'] as Map?;
        if (prm == null) {
          w = SpecChangeWriter(
            d,
            _context(ctxJson!),
            model: ctx.model,
            schemas: ctx.schemas,
          );
        } else {
          w = SpecChangeWriter.forRelease(
            d,
            specReleaseOfPrm(
              ctx.model,
              ctx.load(releasePrmFile, prm['edits'] as List),
            ),
            ctxJson == null ? null : _context(ctxJson),
            allowReleased: prm['allowReleased'] == true,
            model: ctx.model,
            schemas: ctx.schemas,
          );
        }
        state = w == null ? 'plain' : 'marked';
      } on SpecChangeRefusal catch (e) {
        return {
          'writer': 'refused',
          'refused': e.toJson(),
          'outcomes': const [],
          'diff': const [],
        };
      }
      return {
        'writer': state,
        'outcomes': [
          for (final op in (c['ops'] as List).cast<Map>())
            _writerOp(op, d, w, ctx),
        ],
        'diff': changeMarksDiff(before, d),
      };
    case 'editor':
      final d = ctx.load(c['document'] as String, c['edits'] as List?);
      final before = changeMarksStores(d);
      final editor = SpecEditor.forModel(
        d,
        ctx.model,
        schemas: ctx.schemas,
        changes: SpecChangeWriter(
          d,
          _context(c['context'] as Map),
          model: ctx.model,
          schemas: ctx.schemas,
        ),
      );
      final outcomes = <Map<String, Object?>>[];
      for (final op in (c['ops'] as List).cast<Map>()) {
        final path = op['path'] as String;
        try {
          switch (op['op']) {
            case 'setValue':
              editor.setValue(path, op['value']);
              outcomes.add({'ok': true});
            case 'setFormValue':
              editor.setFormValue(path, op['field'] as String, op['value']);
              outcomes.add({'ok': true});
            case 'setHeadline':
              editor.setHeadline(path, op['value'] as String?);
              outcomes.add({'ok': true});
            case 'addListItem':
              outcomes.add({
                'path': editor.addListItem(
                  path,
                  sectionId: op['sectionId'] as String?,
                ),
              });
            case 'removeListItem':
              outcomes.add({'ok': editor.removeListItem(path)});
            case 'moveListItem':
              outcomes.add({
                'path': editor
                    .moveListItem(
                      path,
                      op['toIndex'] as int,
                      toList: op['toList'] as String?,
                    )
                    .path,
              });
            case 'clearSection':
              editor.clearSection(path);
              outcomes.add({'ok': true});
            default:
              throw ArgumentError('unknown op ${op['op']}');
          }
        } on SpecChangeRefusal catch (e) {
          outcomes.add({'refused': e.toJson()});
        }
      }
      return {'outcomes': outcomes, 'diff': changeMarksDiff(before, d)};
    case 'annotations':
      final d = ctx.load(c['document'] as String, c['edits'] as List?);
      final before = changeMarksStores(d);
      final api = SpecReviewAnnotations(
        d,
        changeWriter: SpecChangeWriter(
          d,
          _context(c['context'] as Map),
          model: ctx.model,
          schemas: ctx.schemas,
        ),
      );
      final outcomes = <Map<String, Object?>>[];
      for (final op in (c['ops'] as List).cast<Map>()) {
        try {
          final r = op['op'] == 'setMarked'
              ? api.setMarked(
                  path: op['path'] as String,
                  field: op['field'] as String?,
                  text: op['text'] as String,
                )
              : api.markAgainst(
                  path: op['path'] as String,
                  field: op['field'] as String?,
                  earlier: op['earlier'] as String,
                );
          outcomes.add({'result': r.toJson()});
        } on SpecChangeRefusal catch (e) {
          outcomes.add({'refused': e.toJson()});
        }
      }
      return {'outcomes': outcomes, 'diff': changeMarksDiff(before, d)};
    case 'adopt':
      final d = ctx.load(c['document'] as String, c['edits'] as List?);
      final before = changeMarksStores(d);
      final view = SpecChangeWriter.releaseView(d, model: ctx.model);
      final after = SpecDocument()..loadJson(view.toJson());
      for (final op in (c['viewOps'] as List).cast<Map>()) {
        _writerOp(op, after, null, ctx);
      }
      Map<String, Object?> outcome = const {};
      try {
        SpecChangeWriter(
          d,
          _context(c['context'] as Map),
          model: ctx.model,
          schemas: ctx.schemas,
        ).adopt(
          after,
          view: view,
          renamed: (c['renamed'] as Map? ?? const {}).cast<String, String>(),
        );
      } on SpecChangeRefusal catch (e) {
        outcome = {'refused': e.toJson()};
      }
      return {...outcome, 'diff': changeMarksDiff(before, d)};
    case 'stripMerge':
      // A readable rendition of the document (the switches of the case),
      // edited with `readableEdits` and merged back: with `context` as a
      // release in work (the merged values release change marks), without
      // one plainly (the initial development).
      final d = ctx.load(c['document'] as String, c['edits'] as List?);
      final before = changeMarksStores(d);
      final readable = SpecDocumentStrip.strip(
        d,
        stripCaseOptions(c),
        model: ctx.model,
      ).readable!;
      final ctxJson = c['context'] as Map?;
      final r = SpecStripMerge.merge(
        d,
        applyCaseEdits(readable, c['readableEdits'] as List?),
        model: ctx.model,
        changes: ctxJson == null ? null : _context(ctxJson),
      );
      return {
        'exitCode': r.exitCode,
        'report': r.report,
        'diff': changeMarksDiff(before, r.document ?? d),
      };
    case 'renameId':
      final edits = (c['edits'] as Map? ?? const {}).cast<String, Object?>();
      final docs = {
        for (final f in [changeMarksSbpFile, releasePrmFile])
          f.split('/').last: ctx.load(f, edits[f.split('/').last] as List?),
      };
      final before = {
        for (final e in docs.entries) e.key: changeMarksStores(e.value),
      };
      final set = SpecDocumentSet(ctx.model, docs);
      final changes = renameId(
        set,
        c['from'] as String,
        c['to'] as String,
        changes: _context(c['context'] as Map),
      );
      return {
        'changes': [for (final x in changes) x.toJson()],
        'diffs': {
          for (final e in docs.entries)
            e.key: changeMarksDiff(before[e.key]!, e.value),
        },
      };
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _c(String name, String kind, Map<String, Object?> rest) =>
    {'name': name, 'kind': kind, ...rest};

Map<String, Object?> _content(String path, String value) => {
  'op': 'content',
  'path': path,
  'value': value,
};

Map<String, Object?> _form(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

/// A scope note holding release change marks of two items, a proposal on
/// the release's text and a change comment on a release change mark.
const _markedScope =
    'The release covers the export{++ and the import ++}'
    '{@$_author $_at}{#CHI-ITEM-1}.\n\n'
    'Sessions expire after {~~ 30 ~> 15 ~~}{@$_author $_at}{#CHI-ITEM-3}'
    '{>> [~~ 30 ~> 15 ~~] why shorter? <<} minutes of inactivity'
    '{++ on shared devices ++}{@alice}.';

final _scopeEdit = _content('SBP/SCOPE', _markedScope);

/// The `release_mark_cases.json` inputs, in order.
List<Map<String, Object?>> releaseMarkCaseInputs() {
  const v =
      'After {~~ 30 ~> 15 ~~}{@$_author $_at}{#CHI-ITEM-3} minutes'
      '{++ on kiosks ++}{@alice}, the session {-- quietly --}{#CHI-ITEM-1,'
      '1.4.1:CHI-ITEM-2} ends.';
  Map<String, Object?> text(String name, String op, [String value = v]) =>
      _c(name, 'text', {'value': value, 'op': op});
  return [
    // The notation read and decided on one text.
    text('accept all leaves the release change marks', 'acceptAll'),
    text('reject all leaves the release change marks', 'rejectAll'),
    text(
      'a reading accepts every mark, release change marks too',
      'applyAccept',
    ),
    text(
      'a reading rejects every mark, release change marks too',
      'applyReject',
    ),
    text(
      'accepting as a decision skips the release change marks',
      'applyAcceptSkip',
    ),
    text('the strip treats a release change mark like a review mark', 'strip'),
    text('the release text: its change marks accepted', 'acceptRelease'),
    text('the round original: its change marks rejected', 'rejectRelease'),
    text('the clean release text: proposals rejected', 'releaseClean'),
    text(
      'a value without release change marks has none',
      'acceptRelease',
      'After {~~ 30 ~> 15 ~~}{@alice} minutes.',
    ),
    text(
      'the reading notation\'s id is no token',
      'acceptRelease',
      '::: {#n1}\nA note.\n:::',
    ),
    text(
      'a removal of blocks keeps the marks',
      'removeBlocks',
      'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes.\n\n'
          '> ⬆️ **C-1** (alice): why?\n\nMore.',
    ),
    // Listed.
    _c('listed: kind change with its items, proposals as marks', 'list', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
    }),
    _c(
      'listed: a release change mark in a typed value and a headline',
      'list',
      {
        'document': changeMarksSbpFile,
        'edits': [
          _form(
            '$_fre1/content',
            'priority',
            '{~~ high ~> low ~~}{#CHI-ITEM-4}',
          ),
          {
            'op': 'headline',
            'path': _fre1,
            'value': 'Tenant {~~ export ~> exports ~~}{#CHI-ITEM-4}',
          },
        ],
      },
    ),
    _c('listed: a release change mark in an embedded prose field', 'list', {
      'document': changeMarksSbpFile,
      'edits': [
        {
          'op': 'embedded',
          'path': _tasks,
          'value': [
            {
              ...changeMarksTasks[0],
              'description':
                  'Write the export to the {~~ audit ~> security ~~}'
                  '{#CHI-ITEM-2} log.',
            },
            changeMarksTasks[1],
          ],
        },
      ],
    }),
    // Round trips.
    _c(
      'round trip: marks with and without attribution, two items, a '
          'qualified item, heading change ids',
      'roundTrip',
      {
        'document': changeMarksSbpFile,
        'edits': [
          _scopeEdit,
          _form(
            '$_fre2/content',
            'statement',
            'Delegation {++ and its renewal ++}{#CHI-ITEM-1,1.4.1:CHI-ITEM-2} '
                'expiry',
          ),
          {
            'op': 'changes',
            'path': 'SBP/SCOPE',
            'value': ['CHI-ITEM-1', 'CHI-ITEM-3'],
          },
          {
            'op': 'changes',
            'path': _fre2,
            'value': ['CHI-ITEM-1', '1.4.1:CHI-ITEM-2'],
          },
        ],
      },
    ),
    _c(
      'round trip: a release change mark inside an embedded prose field',
      'roundTrip',
      {
        'document': changeMarksSbpFile,
        'edits': [
          {
            'op': 'embedded',
            'path': _tasks,
            'value': [
              {
                ...changeMarksTasks[0],
                'description':
                    'Write the export to the {~~ audit ~> security ~~}'
                    '{@$_author $_at}{#CHI-ITEM-2} log.',
              },
              changeMarksTasks[1],
            ],
          },
          {
            'op': 'changes',
            'path': 'SBP/tasks',
            'value': ['CHI-ITEM-2'],
          },
        ],
      },
    ),
    // Findings.
    _c(
      'findings: a token without a mark, malformed tokens, an item of '
          'neither form, a malformed heading value',
      'validate',
      {
        'document': changeMarksSbpFile,
        'edits': [
          _content(
            'SBP/SCOPE',
            'One {#CHI-ITEM-1} stray, one after a comment {>> hm <<}'
                '{#CHI-ITEM-2}, one empty {++ a ++}{#}, one spaced '
                '{-- b --}{#CHI-ITEM-1, CHI-ITEM-2}, one item empty '
                '{~~ c ~> d ~~}{#CHI-ITEM-1,}, one invalid {++ e ++}'
                '{#CI-3,1.4:CHI-ITEM-2}, one unclosed {++ f ++}{#CHI-ITEM-1\n'
                'and the notation\'s id {#n1} is none.',
          ),
          {
            'op': 'changes',
            'path': _fre1,
            'value': ['CHI-ITEM-1', 'CHI-ITEM-1'],
          },
        ],
      },
    ),
    _c(
      'findings: a mark in a non-prose embedded value is checked as written',
      'validate',
      {
        'document': changeMarksSbpFile,
        'edits': [
          _content(
            _tasks,
            '- id: T-1\n'
            '  title: Export audit\n'
            '  due: "{~~ 2027-03-01 ~> 2027-04-01 ~~}{#CHI-ITEM-2}"\n',
          ),
        ],
      },
    ),
    _c('findings: none for well-formed release change marks', 'validate', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
    }),
    // Not decided in a review.
    _c(
      'accept all leaves the release change marks, reports them skipped',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'op': 'acceptAll',
      },
    ),
    _c(
      'reject all leaves the release change marks, reports them skipped',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'op': 'rejectAll',
      },
    ),
    _c('an explicit decision on a release change mark is refused', 'decide', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
      'op': 'decideMarks',
      'decisions': {'M-2': 'accept'},
    }),
    _c('leave on a release change mark is no decision', 'decide', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
      'op': 'decideMarks',
      'decisions': {'M-2': 'leave', 'M-4': 'reject'},
    }),
    _c(
      'a proposal beside a release change mark is decided on its own',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'op': 'decideMarks',
        'decisions': {'M-4': 'accept'},
      },
    ),
    _c('applying a release change mark by index is refused', 'decide', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
      'op': 'applyMark',
      'path': 'SBP/SCOPE',
      'index': 0,
      'accept': true,
    }),
    _c(
      'remove all at the round\'s end keeps the release\'s changes',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'op': 'removeAll',
      },
    ),
    // Deciding in a release in work: the annotations write through a change
    // writer, so an accepted proposal becomes a release change mark.
    _c(
      'in a release in work an accepted proposal becomes a release change mark',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': {
          'changeItems': ['CHI-ITEM-3'],
          'author': 'agent_spec_author',
          'at': '2026-12-05T10:00+01:00',
        },
        'op': 'decideMarks',
        'decisions': {'M-4': 'accept'},
      },
    ),
    _c(
      'in a release in work a rejected proposal is removed plainly',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': {
          'changeItems': ['CHI-ITEM-3'],
          'author': 'agent_spec_author',
          'at': '2026-12-05T10:00+01:00',
        },
        'op': 'decideMarks',
        'decisions': {'M-4': 'reject'},
      },
    ),
    _c(
      'in a release in work accept all writes the proposals as release '
          'change marks',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': {
          'changeItems': ['CHI-ITEM-3'],
          'author': 'agent_spec_author',
          'at': '2026-12-05T10:00+01:00',
        },
        'op': 'acceptAll',
      },
    ),
    _c(
      'in a release in work remove all keeps the release change marks',
      'decide',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': {
          'changeItems': ['CHI-ITEM-3'],
          'author': 'agent_spec_author',
          'at': '2026-12-05T10:00+01:00',
        },
        'op': 'removeAll',
      },
    ),
    // A reviewer's proposal on the release's text.
    _c('a proposal on the release text stays a mark of its own', 'propose', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
      'path': 'SBP/SCOPE',
      'text':
          'The release covers the export and the import.\n\nSessions expire '
          'after 15 minutes of user inactivity.',
      'author': 'bob',
      'at': _at2,
    }),
    _c('a proposal touching a release change mark is refused', 'propose', {
      'document': changeMarksSbpFile,
      'edits': [_scopeEdit],
      'path': 'SBP/SCOPE',
      'text':
          'The release covers the export and the import.\n\nSessions expire '
          'after 20 minutes of inactivity.',
      'author': 'bob',
      'at': _at2,
    }),
  ];
}

const _ctx3 = {
  'changeItems': ['CHI-ITEM-3'],
  'author': _author,
  'at': _at,
};
const _ctx7 = {
  'changeItems': ['CHI-ITEM-7'],
  'at': _at2,
};

Map<String, Object?> _rel(String field, String value) =>
    _form('PRM/release/content', field, value);

/// The `change_write_cases.json` inputs, in order.
List<Map<String, Object?>> changeWriteCaseInputs() {
  const s = 'Sessions expire after 30 minutes of inactivity.';
  final first = changeMarkText(
    s,
    'Sessions expire after 15 minutes of inactivity.',
    changeItems: ['CHI-ITEM-3'],
    author: _author,
    changedAt: _at,
  ).text;
  Map<String, Object?> text(
    String name,
    String current,
    String to, {
    List<String> items = const ['CHI-ITEM-7'],
    String? author,
    String? at = _at2,
  }) => _c(name, 'text', {
    'current': current,
    'text': to,
    'changeItems': items,
    'author': author,
    'at': at,
  });
  return [
    // The text level.
    text(
      'a first edit: marked with its items and attribution',
      s,
      'Sessions expire after 15 minutes of inactivity.',
      items: ['CHI-ITEM-3'],
      author: _author,
      at: _at,
    ),
    text('no change: the value as written', first, first),
    text(
      'no change: the clean text of the release',
      first,
      'Sessions expire after 15 minutes of inactivity.',
    ),
    text(
      'a second edit in the same round updates its mark, never nests one',
      first,
      'Sessions expire after 10 minutes of inactivity.',
      items: ['CHI-ITEM-3'],
    ),
    text(
      'two items on one sentence: one mark naming both',
      first,
      'Sessions expire after 15 min of inactivity.',
    ),
    text(
      'an edit far from a release change mark leaves it as written',
      'Sessions expire after {~~ 30 ~> 15 ~~}{@$_author $_at}{#CHI-ITEM-3} '
          'minutes. Tokens are rotated by the gateway every hour of the day.',
      'Sessions expire after 15 minutes. Tokens are rotated by the gateway '
          'every day of the week.',
    ),
    text(
      'an edit in another paragraph keeps a release change mark as written, '
          'with its own items',
      'The release covers the export{++ and the import ++}'
          '{@$_author $_at}{#CHI-ITEM-1}.\n\n$first',
      'The release covers the export and the import.\n\nSessions expire '
          'after 20 minutes of inactivity.',
    ),
    text(
      'an edit beside a mark on its line keeps that mark as written, with '
          'its own items',
      'The release covers the export{++ and the import ++}{#CHI-ITEM-1}. '
          'Sessions expire after 30 minutes.',
      'The release covers the export and the import. Sessions expire after '
          '20 minutes.',
      items: ['CHI-ITEM-3'],
      at: null,
    ),
    text(
      'an edit of a mark\'s own text on its line marks it again',
      'The release covers the export{++ and the import ++}{#CHI-ITEM-1}. '
          'Sessions expire after 30 minutes.',
      'The release covers the export and the upload. Sessions expire after '
          '30 minutes.',
      items: ['CHI-ITEM-3'],
      at: null,
    ),
    text('an edit undone: the round original again', first, s),
    text(
      'an insertion into an empty value',
      '',
      'A new note.',
      items: ['CHI-ITEM-1', '1.4.1:CHI-ITEM-2'],
    ),
    text('a value cleared: a deletion', 'An old note.', ''),
    text(
      'a typed value: one substitution',
      '{~~ high ~> medium ~~}{#CHI-ITEM-3}',
      'low',
    ),
    text(
      'lines added and removed',
      'First line.\nSecond line.\nThird line.',
      'First line.\nThird line.\nFourth line.',
    ),
    text(
      'the writer\'s marks are read clean: proposals rejected',
      'After 30 minutes{++ on kiosks ++}{@alice}.',
      'Before 30 minutes{++ on kiosks ++}.',
    ),
    text(
      'a review proposal stays a separate mark',
      '$first{++ (kiosks) ++}{@alice}',
      'Users: sessions expire after 15 minutes of inactivity.',
    ),
    text(
      'an edit touching a proposal is refused, naming it',
      'Sessions expire after 30 minutes{++ on kiosks ++}{@alice} of '
          'inactivity.',
      'Sessions expire after 30 min of inactivity.',
    ),
    text(
      'without author and time: the change-item token alone',
      s,
      'Sessions end after 30 minutes of inactivity.',
      at: null,
    ),
    // When it marks.
    _c('mode: an in-work minor release marks', 'mode', {'prmEdits': const []}),
    _c('mode: the initial development writes plain', 'mode', {
      'prmEdits': [_rel('kind', 'initial')],
    }),
    _c('mode: a planned release writes plain', 'mode', {
      'prmEdits': [_rel('status', 'planned')],
    }),
    _c('mode: a release without a change set writes plain', 'mode', {
      'prmEdits': [
        for (var i = 1; i <= 6; i++)
          {'op': 'removeItem', 'path': 'PRM/CHI-ITEM-LST-$i'},
      ],
    }),
    _c('mode: a released release is refused', 'mode', {
      'prmEdits': [_rel('status', 'released')],
    }),
    _c('mode: a withdrawn release is refused', 'mode', {
      'prmEdits': [_rel('status', 'withdrawn')],
    }),
    _c('mode: a released release with allowReleased writes plain', 'mode', {
      'prmEdits': [_rel('status', 'released')],
      'allowReleased': true,
    }),
    // The writer.
    _c(
      'writer: values, a typed value, a headline; heading ids on the '
          'section and no parent',
      'writer',
      {
        'document': changeMarksSbpFile,
        'context': _ctx3,
        'ops': [
          {
            'op': 'setContent',
            'path': 'SBP/SCOPE',
            'text':
                'The release covers the export.\n\nSessions expire after 15 '
                'minutes of inactivity.',
          },
          {
            'op': 'setFormField',
            'path': '$_fre1/content',
            'field': 'description',
            'text': 'A tenant administrator exports the whole tenant.',
          },
          {
            'op': 'setFormField',
            'path': '$_fre1/content',
            'field': 'priority',
            'text': 'medium',
          },
          {'op': 'setHeadline', 'path': _fre1, 'text': 'Tenant exports'},
          {
            'op': 'setContent',
            'path': 'SBP/content',
            'text': 'The Tom UAM Solution Blueprint, cut down.',
          },
        ],
      },
    ),
    _c(
      'writer: a second item on a value changed before; ids accumulate',
      'writer',
      {
        'document': changeMarksSbpFile,
        'edits': [
          _form(
            '$_fre1/content',
            'description',
            'A tenant administrator exports the {++ whole ++}'
                '{@$_author $_at}{#CHI-ITEM-3} tenant.',
          ),
          {
            'op': 'changes',
            'path': _fre1,
            'value': ['CHI-ITEM-3'],
          },
        ],
        'context': _ctx7,
        'ops': [
          {
            'op': 'setFormField',
            'path': '$_fre1/content',
            'field': 'description',
            'text': 'A tenant administrator exports the whole tenant at once.',
          },
          {
            'op': 'setFormField',
            'path': '$_fre1/content',
            'field': 'statement',
            'text': 'Tenant export and import',
          },
        ],
      },
    ),
    _c(
      'writer: structure — an item added (its values plain), one removed, '
          'one moved, one renamed, a section cleared',
      'writer',
      {
        'document': changeMarksSbpFile,
        'context': _ctx3,
        'ops': [
          {'op': 'addListItem', 'path': _fre, 'sectionId': 'FRE-REQU-3'},
          {
            'op': 'setFormField',
            'path': '$_fre-3/content',
            'field': 'statement',
            'text': 'Tenant import',
          },
          {'op': 'removeListItem', 'path': 'SBP/STAGE-STAG-LST-2'},
          {'op': 'moveListItem', 'path': 'SBP/FPE-ITEM-LST-2', 'toIndex': 0},
          {
            'op': 'setItemSectionId',
            'path': 'SBP/requirements/TERQ-REQU-LST-1',
            'sectionId': 'TERQ-REQU-ARCHIVES',
          },
          {'op': 'clearSection', 'path': '$_fre2/FACRIT-CRIT-LST-1'},
        ],
      },
    ),
    _c(
      'writer: an embedded entry — its description marked, its due '
          'recorded on the heading only, a new entry plain',
      'writer',
      {
        'document': changeMarksSbpFile,
        'context': _ctx3,
        'ops': [
          {
            'op': 'setEmbedded',
            'path': _tasks,
            'value': [
              {
                ...changeMarksTasks[0],
                'description': 'Write the export to the security log.',
                'due': '2027-04-01',
                'details': {
                  'rationale': 'Auditors and the security team ask for it.',
                  'owner': 'security',
                },
              },
              changeMarksTasks[1],
              {'id': 'T-3', 'title': 'Import', 'description': 'Read a file.'},
            ],
          },
        ],
      },
    ),
    _c('writer: an embedded entry changed in a key only', 'writer', {
      'document': changeMarksSbpFile,
      'context': _ctx3,
      'ops': [
        {
          'op': 'setEmbedded',
          'path': _tasks,
          'value': [
            changeMarksTasks[0],
            {...changeMarksTasks[1], 'status': 'done'},
          ],
        },
      ],
    }),
    _c(
      'writer: a write touching a proposal is refused, nothing written',
      'writer',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': _ctx7,
        'ops': [
          {
            'op': 'setContent',
            'path': 'SBP/SCOPE',
            'text':
                'The release covers the export and the import.\n\nSessions '
                'expire after 15 minutes of inactivity at kiosks.',
          },
        ],
      },
    ),
    _c('writer: no change items is refused', 'writer', {
      'document': changeMarksSbpFile,
      'context': {'changeItems': <String>[]},
      'ops': const [],
    }),
    _c('writer: an item of neither form is refused', 'writer', {
      'document': changeMarksSbpFile,
      'context': {
        'changeItems': ['CI-3'],
      },
      'ops': const [],
    }),
    _c('writer: an in-work minor PRM marks', 'writer', {
      'document': changeMarksSbpFile,
      'prm': {'edits': const []},
      'context': _ctx3,
      'ops': [
        {'op': 'setHeadline', 'path': _fre2, 'text': 'Delegation expiry'},
      ],
    }),
    _c('writer: an in-work PRM without change items is refused', 'writer', {
      'document': changeMarksSbpFile,
      'prm': {'edits': const []},
      'ops': const [],
    }),
    _c('writer: an initial PRM writes plain', 'writer', {
      'document': changeMarksSbpFile,
      'prm': {
        'edits': [_rel('kind', 'initial')],
      },
      'context': _ctx3,
      'ops': [
        {'op': 'setHeadline', 'path': _fre2, 'text': 'Delegation expiry'},
      ],
    }),
    _c('writer: a PRM without a change set writes plain', 'writer', {
      'document': changeMarksSbpFile,
      'prm': {
        'edits': [
          for (var i = 1; i <= 6; i++)
            {'op': 'removeItem', 'path': 'PRM/CHI-ITEM-LST-$i'},
        ],
      },
      'context': _ctx3,
      'ops': [
        {'op': 'setHeadline', 'path': _fre2, 'text': 'Delegation expiry'},
      ],
    }),
    _c('writer: a released PRM is refused', 'writer', {
      'document': changeMarksSbpFile,
      'prm': {
        'edits': [_rel('status', 'released')],
      },
      'context': _ctx3,
      'ops': const [],
    }),
    _c(
      'writer: markAgainst marks a written value against its original',
      'writer',
      {
        'document': changeMarksSbpFile,
        'context': _ctx3,
        'ops': [
          {
            'op': 'markAgainst',
            'path': '$_fre2/content',
            'field': 'statement',
            'earlier': 'Delegation timeout',
          },
        ],
      },
    ),
    // The editor.
    _c('editor: typed values, a headline, structure', 'editor', {
      'document': changeMarksSbpFile,
      'context': _ctx3,
      'ops': [
        {
          'op': 'setFormValue',
          'path': '$_fre1/content',
          'field': 'effort',
          'value': 13,
        },
        {
          'op': 'setFormValue',
          'path': '$_fre1/content',
          'field': 'priority',
          'value': 'low',
        },
        {'op': 'setValue', 'path': 'SBP/SCOPE', 'value': 'Scope.'},
        {'op': 'setHeadline', 'path': _fre1, 'value': 'Tenant exports'},
        {
          'op': 'addListItem',
          'path': 'SBP/STAGE-STAG-LST',
          'sectionId': 'STAGE-STAG-3',
        },
        {'op': 'removeListItem', 'path': 'SBP/EXTINT-ITEM-LST-1'},
        {'op': 'moveListItem', 'path': '$_fre2', 'toIndex': 0},
        {'op': 'clearSection', 'path': 'SBP/SHSEC-SHAR-LST-1'},
      ],
    }),
    // The review operations' marked writes.
    _c(
      'annotations: setMarked and markAgainst write release change marks',
      'annotations',
      {
        'document': changeMarksSbpFile,
        'context': _ctx3,
        'ops': [
          {
            'op': 'setMarked',
            'path': 'SBP/SCOPE',
            'text':
                'The release covers the export and the import.\n\nSessions '
                'expire after 30 minutes of inactivity.',
          },
          {
            'op': 'markAgainst',
            'path': '$_fre2/content',
            'field': 'statement',
            'earlier': 'Delegation timeout',
          },
        ],
      },
    ),
    // A whole document taken from a plain operation.
    _c(
      'adopt: a changed value beside a proposal, a cleared one, an added '
          'and a removed item, a renamed id',
      'adopt',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': _ctx7,
        'viewOps': [
          {
            'op': 'setContent',
            'path': 'SBP/SCOPE',
            'text':
                'The release covers the export, the import and the purge.\n\n'
                'Sessions expire after 15{>> [~~ 30 ~> 15 ~~] why shorter? <<} '
                'minutes of inactivity{++ on shared devices ++}{@alice}.',
          },
          {
            'op': 'setFormField',
            'path': '$_fre2/content',
            'field': 'description',
            'text': '',
          },
          {'op': 'addListItem', 'path': 'SBP/FPE-ITEM-LST'},
          {
            'op': 'setFormField',
            'path': 'SBP/FPE-ITEM-LST-3/content',
            'field': 'name',
            'text': 'Import',
          },
          {'op': 'removeListItem', 'path': 'SBP/STAGE-STAG-LST-1'},
          {
            'op': 'setItemSectionId',
            'path': 'SBP/requirements/ORRQ-REQU-LST-1',
            'sectionId': 'ORRQ-REQU-DEADLINES',
          },
        ],
      },
    ),
    _c(
      'adopt: an operation touching a proposal is refused, nothing '
          'written',
      'adopt',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'context': _ctx7,
        'viewOps': [
          {
            'op': 'setHeadline',
            'path': _fre1,
            'text': 'Tenant export and import',
          },
          {
            'op': 'setContent',
            'path': 'SBP/SCOPE',
            'text':
                'The release covers the export and the import.\n\nSessions '
                'expire after 15 minutes of inactivity on any device.',
          },
        ],
      },
    ),
    _c('adopt: an operation that renumbered a list', 'adopt', {
      'document': changeMarksSbpFile,
      'context': _ctx7,
      'viewOps': [
        {'op': 'removeListItem', 'path': 'SBP/FPE-ITEM-LST-1'},
        {'op': 'moveListItem', 'path': 'SBP/FPE-ITEM-LST-2', 'toIndex': 0},
        {
          'op': 'setFormField',
          'path': 'SBP/FPE-ITEM-LST-1/content',
          'field': 'name',
          'text': 'Invoice exports',
        },
      ],
      'renamed': {'SBP/FPE-ITEM-LST-2': 'SBP/FPE-ITEM-LST-1'},
    }),
    _c('adopt: an embedded value changed by an operation', 'adopt', {
      'document': changeMarksSbpFile,
      'context': _ctx7,
      'viewOps': [
        {
          'op': 'setEmbedded',
          'path': _tasks,
          'value': [
            {...changeMarksTasks[0], 'description': 'Write the export.'},
            changeMarksTasks[1],
          ],
        },
      ],
    }),
    // The strip merge: a readable rendition edited and merged back.
    _c(
      'stripMerge: in a release in work the merged values are release '
          'change marks; the section gets the items',
      'stripMerge',
      {
        'document': changeMarksSbpFile,
        'drop': ['comments'],
        'readableEdits': [
          ['expire after 30 minutes', 'expire after 15 minutes'],
          ['exports the tenant.', 'exports the whole tenant.'],
        ],
        'context': _ctx3,
      },
    ),
    _c(
      'stripMerge: a second item on a value changed before; the items of '
          'its marks are kept',
      'stripMerge',
      {
        'document': changeMarksSbpFile,
        'edits': [_scopeEdit],
        'drop': ['comments'],
        'readableEdits': [
          [
            'covers the export and the import',
            'covers the export, the import and the purge',
          ],
        ],
        'context': _ctx7,
      },
    ),
    _c('stripMerge: the initial development merges plainly', 'stripMerge', {
      'document': changeMarksSbpFile,
      'drop': ['comments'],
      'readableEdits': [
        ['expire after 30 minutes', 'expire after 15 minutes'],
      ],
    }),
    _c(
      'stripMerge: a write with an invalid change item is refused, nothing '
          'written',
      'stripMerge',
      {
        'document': changeMarksSbpFile,
        'drop': ['comments'],
        'readableEdits': [
          ['expire after 30 minutes', 'expire after 15 minutes'],
        ],
        'context': {
          'changeItems': ['CI-3'],
        },
      },
    ),
    // renameId.
    _c(
      'renameId: the renamed item keeps its ids and gets the items; the '
          'values naming it are marked',
      'renameId',
      {
        'edits': {
          'change_marks.sbp.tomspecs.yaml': [
            {
              'op': 'changes',
              'path': _fre2,
              'value': ['CHI-ITEM-2'],
            },
          ],
        },
        'context': _ctx7,
        'from': 'FRE-REQU-2',
        'to': 'FRE-REQU-EXPIRY',
      },
    ),
  ];
}

// ---------------------------------------------------------------------------
// The golden logs
// ---------------------------------------------------------------------------

/// The log format version of both logs.
const changeMarksLogFormat = 1;

/// [s] with `\`, line feed, carriage return and tab escaped.
String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// One value of an expect as a log field: text escaped, `-` for null,
/// `true` / `false`, an integer in decimal, anything else compact JSON.
String _field(Object? v) => switch (v) {
  null => '-',
  String() => _esc(v),
  bool() || int() => '$v',
  _ => jsonEncode(v),
};

/// The log of [cases] (of the file [file]): a header, then per case a
/// `CASE` line (`CASE`, index, kind, name) and one line per key of its
/// `expect`, in order: the key, a tab, the value ([_field]). A `diff` is
/// written one `DIFF` line per entry (key, before, after), a list of
/// `outcomes` one `OUTCOME` line per entry (compact JSON). Every line ends
/// with a line feed; no line holds a number other than an index, a count or
/// a value of the case.
String changeMarksLog(String file, List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM release change marks — corpus/$file.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$changeMarksLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    b.writeln('CASE\t$i\t${c['kind']}\t${_esc(c['name'] as String)}');
    final e = (c['expect'] as Map).cast<String, Object?>();
    for (final MapEntry(:key, :value) in e.entries) {
      if (key == 'diff') {
        for (final d in (value as List).cast<List>()) {
          b.writeln('DIFF\t${_field(d[0])}\t${_field(d[1])}\t${_field(d[2])}');
        }
        b.writeln('DIFFS\t${value.length}');
      } else if (key == 'outcomes') {
        for (final o in value as List) {
          b.writeln('OUTCOME\t${jsonEncode(o)}');
        }
      } else if (key == 'diffs') {
        for (final MapEntry(key: doc, value: list) in (value as Map).entries) {
          for (final d in (list as List).cast<List>()) {
            b.writeln(
              'DIFF\t$doc\t${_field(d[0])}\t${_field(d[1])}\t${_field(d[2])}',
            );
          }
        }
      } else {
        b.writeln('$key\t${_field(value)}');
      }
    }
  }
  return b.toString();
}

/// A case file: the inputs of every case with the outcome the reference
/// replays them to, as `expect`.
Map<String, Object?> buildChangeMarksCases(
  String description,
  List<Map<String, Object?>> inputs,
  Map<String, Object?> Function(Map<String, dynamic>) run,
) => {
  'description': description,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'documents': [changeMarksSbpFile, releasePrmFile],
  'cases': [
    for (final c in inputs)
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(run(jsonDecode(jsonEncode(c)) as Map<String, dynamic>)),
        ),
      },
  ],
};

/// The description of `release_mark_cases.json`.
const releaseMarkCasesDescription =
    'Release change marks read (SOM §11.9.3 Release change marks, SOM '
    '§11.9.5, SOM §11.9.6 Release change marks): the change-item token '
    'parsed, listed as kind change, validated, never decided in a review, a '
    'proposal kept beside one. Model change_marks.meta.json, documents and '
    'the schema folder relative to this folder. Replayed by all nine '
    'runtimes; their logs are golden/release_marks/<language>.log.';

/// The description of `change_write_cases.json`.
const changeWriteCasesDescription =
    'The write path of a release in work (SOM §11.9.3 Release change marks, '
    'SOM §11.2 changes): changeMarkText, specChangeMode, SpecChangeWriter '
    'and the writers on it (SpecEditor, SpecReviewAnnotations, adopt, '
    'renameId) and the strip merge of a readable rendition (stripMerge). '
    'Model change_marks.meta.json, documents and the schema '
    'folder relative to this folder. Replayed by all nine runtimes; their '
    'logs are golden/change_write/<language>.log.';
