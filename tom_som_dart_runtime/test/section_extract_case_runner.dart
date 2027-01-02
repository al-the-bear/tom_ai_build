// The section-extract tier of the conformance corpus (SOM §12.9;
// `tom_specs_model_rules.md` §9.7.1; tom_specs rcyfin2):
// `corpus/section_extract_cases.json`, its model `section_extract.meta.json`
// and its integration specification
// `section_extract/section_extract.iis.tomspecs.yaml`, beside the release
// tier's Blueprint `release/release.sbp.tomspecs.yaml`.
//
// A case: `name`; `documents` (the set, corpus files), `document` (the
// file holding the section), `path`, `set` (whether the other documents are
// passed); `expect`: `referenced` (the entries of the section's own
// document), `external` (the ids no document holds), `fragments` (per other
// document holding referenced entries: `name`, `rootType`, `referenced`),
// and `markdown`: the extract rendered with the SOM renderer — `document`
// (the section's own, of the document's root) and `fragments` (each
// fragment by name, of its root).
//
// The Dart runner is the reference that builds the model, the document and
// the case file (`UPDATE_CORPUS=1`, or `UPDATE_SECTION_EXTRACT=1` for this
// tier alone); every runtime replays it.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'dep_check_case_runner.dart';
import 'release_case_runner.dart';

/// The corpus files of the tier, relative to the corpus folder.
const sectionExtractMetaFile = 'section_extract.meta.json';

/// The integration specification of the tier.
const sectionExtractIisFile =
    'section_extract/section_extract.iis.tomspecs.yaml';

const _iisRoot = 'D07IntegrationInterfaceSpecification';
const _list = 'IIS/externalInterfaces/EIE-INTE-LST';

/// `section_extract.meta.json`: the dependency check's model, an external
/// interface carrying a `uses` form (`EIE-USES`) whose fields refer to the
/// Blueprint's features (`FPE`), to the interfaces of the same document
/// (`EIE`) and to error codes (`ERR`, a register no document of the tier
/// holds).
Map<String, Object?> sectionExtractMeta() {
  final meta = depCheckMeta();
  final classes = Map<String, Object?>.of(
    meta['classes'] as Map<String, Object?>,
  );
  final entry = Map<String, Object?>.of(
    classes['IisExternalInterfaceEntry'] as Map<String, Object?>,
  );
  final fields = [
    for (final f in (entry['fields'] as List).cast<Map<String, Object?>>())
      {...f}..remove('serializationOrder'),
    {
      'name': 'uses',
      'kind': 'form',
      'sectionId': 'EIE-USES',
      'formFields': [
        {
          'name': 'features',
          'label': 'features',
          'type': 'String',
          'refersTo': ['FPE.@sectionId'],
          'multiple': true,
        },
        {
          'name': 'interfaces',
          'label': 'interfaces',
          'type': 'String',
          'refersTo': ['EIE.@sectionId'],
          'multiple': true,
        },
        {
          'name': 'errors',
          'label': 'errors',
          'type': 'String',
          'refersTo': ['ERR.@sectionId'],
          'multiple': true,
        },
      ],
    },
  ];
  entry['fields'] = [
    for (var i = 0; i < fields.length; i++)
      {...fields[i], 'serializationOrder': i},
  ];
  classes['IisExternalInterfaceEntry'] = entry;
  // As in the model: the integration specification is based on the
  // Blueprint, which makes the Blueprint the set's `blueprintRoot` (looked
  // in last for an entry).
  final iis = Map<String, Object?>.of(
    classes[_iisRoot] as Map<String, Object?>,
  );
  iis['annotations'] = [
    for (final a in (iis['annotations'] as List).cast<Map<String, Object?>>())
      a['name'] == 'Document'
          ? {
              ...a,
              'arguments': {
                ...(a['arguments'] as Map<String, Object?>),
                'basedOn': ['D00SolutionBlueprint'],
              },
            }
          : a,
  ];
  classes[_iisRoot] = iis;
  return {
    ...meta,
    'modelVersionLabel': 'section-extract-1.0',
    'classes': classes,
  };
}

SpecModel _model() => SpecModel.fromJson(
  jsonDecode(jsonEncode(sectionExtractMeta())) as Map<String, dynamic>,
);

/// The integration specification: the dependency check's three interfaces;
/// the first uses a feature of the Blueprint, the second interface of its
/// own document and an error code no document holds.
SpecDocument sectionExtractIis() {
  final d = depCheckIis();
  final first = d.listItems(_list).first;
  d
    ..setFormField('$first/EIE-USES', 'features', 'FPE-ITEM-1')
    ..setFormField('$first/EIE-USES', 'interfaces', 'EIE-INTE-2')
    ..setFormField('$first/EIE-USES', 'errors', 'ERR-EXPORT-LIMIT');
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> sectionExtractCorpusFiles() {
  final meta = sectionExtractMeta();
  return {
    sectionExtractMetaFile: releaseJsonFile(meta),
    sectionExtractIisFile: SpecDocumentYaml.encode(
      document: sectionExtractIis(),
      tree: buildSomMetaTree(_model(), rootType: _iisRoot),
    ),
  };
}

const _both = [releaseSbpFile, sectionExtractIisFile];

/// Every case of the tier, in order.
List<Map<String, Object?>> sectionExtractCaseInputs() => [
  // The interface with its three references: its own document's interface,
  // the Blueprint's feature in a fragment, the error code external.
  {
    'name': 'across-documents',
    'documents': _both,
    'document': sectionExtractIisFile,
    'path': '$_list-1',
    'set': true,
  },
  // Without the set: the feature is external too.
  {
    'name': 'without-the-set',
    'documents': _both,
    'document': sectionExtractIisFile,
    'path': '$_list-1',
    'set': false,
  },
  // An interface that names nothing: no entry, no fragment.
  {
    'name': 'nothing-referenced',
    'documents': _both,
    'document': sectionExtractIisFile,
    'path': '$_list-3',
    'set': true,
  },
];

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runSectionExtractCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  final files = (c['documents'] as List).cast<String>();
  final set = ctx.set(files, const []);
  final name = (c['document'] as String).split('/').last;
  final doc = set[name]!;
  final x = sectionExtract(
    ctx.model,
    doc,
    c['path'] as String,
    set: c['set'] == true ? set : null,
  );
  return {
    'referenced': x.referenced,
    'external': x.external,
    'fragments': [
      for (final f in x.fragments)
        {'name': f.name, 'rootType': f.rootType, 'referenced': f.referenced},
    ],
    'markdown': {
      'document': x.document.toMarkdown(ctx.model, rootType: set.rootOf(name)),
      'fragments': {
        for (final f in x.fragments)
          f.name: f.document.toMarkdown(ctx.model, rootType: f.rootType),
      },
    },
  };
}

/// The case file: the tier's description, model and cases with their
/// `expect`.
Map<String, Object?> buildSectionExtractCases(String corpusDir) {
  final ctx = ReleaseCaseContext(corpusDir, _model());
  return {
    'description':
        'SOM section extracts (SOM §12.9; tom_specs_model_rules.md §9.7.1; '
        'tom_specs rcyfin2): sectionExtract of the section at `path` of '
        '`document` keeps the section and, one level deep, the entries its '
        'reference fields name. An id the document holds no entry of is '
        'looked up in the other documents of the set when `set` is true '
        '(the Blueprint last): each document that holds one becomes a '
        'fragment of its own, only those entries kept in their model '
        'places; `external` lists the ids no document holds. `markdown` is '
        'the extract rendered with the SOM renderer: the section\'s own '
        'document of its root, and each fragment of its root.',
    'model': sectionExtractMetaFile,
    'cases': [
      for (final c in sectionExtractCaseInputs())
        {
          ...c,
          'expect': runSectionExtractCase(
            jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
            ctx,
          ),
        },
    ],
  };
}

/// A context for replaying the tier's cases.
ReleaseCaseContext sectionExtractContext(String corpusDir) =>
    ReleaseCaseContext(corpusDir, _model());
