// The release-checks tier of the conformance corpus (`tom_specs_model_rules.md`
// §2.7, the release document `PRM` and its checks; SOM §11.2 and SOM §12.3,
// the heading change ids `changes`): `tom_som_conformance/corpus/
// release_check_cases.json`, its model `release.meta.json`, its documents
// `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
// and the golden log `tom_som_conformance/golden/release/dart.log`.
//
// The Dart reference builds every file here (`UPDATE_CORPUS=1` or
// `UPDATE_RELEASE=1`) and, on every run, replays the committed cases and
// compares each outcome with the case's `expect` and the log with the golden
// byte for byte. The TypeScript runtime replays the same file and writes
// `golden/release/typescript.log`, which must equal the Dart log.
//
// A case's documents are corpus files, each named in the set by its file
// name; its `edits` are applied in order before the operation:
//
// | op | fields | does |
// | --- | --- | --- |
// | formField | document, path, field, value | setFormField ("" clears) |
// | content | document, path, value | setContent ("" clears) |
// | embedded | document, path, value | setEmbedded (the model, the bundled schemas) |
// | changes | document, path, value (list) | setChanges ([] clears) |
// | clear | document, path | removeValuesUnder |
// | removeItem | document, path | removeListItem |
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | categoryTable | — | kinds, categories, cells [[kind, category, condition or null]] |
// | read | documents, edits | release (SpecRelease.toJson, or null) |
// | checks | documents, edits, atGate | findings |
// | line | releases [{documents, edits}] | findings (releaseLineFindings) |
// | set | documents [{name, file}], assemble | refused {refusal, documents} or null |
// | changes | document, edits | yaml, markdown, changes {path: items}, again (YAML → Markdown → YAML equal) |
// | parseChanges | markdown | changes {path: items}, yaml |
// | validate | document, edits | errors [{path, code, message}] (the changesMalformed ones) |
//
// A finding is SpecReleaseFinding.toJson: code, severity, document, path,
// field, concerns, message.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The `$id` of the dependency changes' schema (bundled with the runtime):
/// the model's, 1.5, which carries the planning state the dependency update
/// writes, the later release that needs an entry (1.3), the todo id pattern
/// without a lookahead (1.4) and the deferred items that need an entry
/// (1.5).
const _depchSchema =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'dependency-change/1.5/dependency-change.schema.json';

/// The corpus files of the documents, relative to the corpus folder.
const releaseSbpFile = 'release/release.sbp.tomspecs.yaml';

/// The release document of the corpus.
const releasePrmFile = 'release/release.prm.tomspecs.yaml';

const _sbp = 'release.sbp.tomspecs.yaml';
const _prm = 'release.prm.tomspecs.yaml';

// ---------------------------------------------------------------------------
// The model
// ---------------------------------------------------------------------------

Map<String, Object?> _ff(
  String name, {
  String type = 'String',
  List<String>? enumValues,
  List<String>? refersTo,
  bool multiple = false,
  bool required = false,
}) => {
  'name': name,
  'label': name,
  'type': type,
  if (required) 'required': true,
  if (enumValues != null) 'enumValues': enumValues,
  if (refersTo != null) 'refersTo': refersTo,
  if (multiple) 'multiple': true,
};

Map<String, Object?> _form(List<Map<String, Object?>> fields) => {
  'name': 'content',
  'kind': 'form',
  'formFields': fields,
};

Map<String, Object?> _list(String name, String id, String type) => {
  'name': name,
  'kind': 'list',
  'sectionId': '$id-LST',
  'sectionIdPattern': '$id-xxx',
  'elementType': type,
  'elementIsComplex': true,
};

Map<String, Object?> _complex(String name, String type) => {
  'name': name,
  'kind': 'complex',
  'type': type,
};

Map<String, Object?> _class(
  String name,
  String sectionId,
  List<Map<String, Object?>> fields, {
  String? document,
}) => {
  'name': name,
  'sectionId': sectionId,
  'annotations': [
    if (document != null)
      {
        'name': 'Document',
        'arguments': {'title': document},
      },
    {
      'name': 'SectionId',
      'arguments': {'id': sectionId},
    },
  ],
  'fields': [
    for (var i = 0; i < fields.length; i++)
      {...fields[i], 'serializationOrder': i},
  ],
};

/// `release.meta.json`: the release document `PRM` with the model's member
/// names, classes and section ids, and a Solution Blueprint `SBP` cut down to
/// the registries the `PRM` refers into (features, requirements, stages,
/// shared sections, an interface list) and a criterion carrying an `origin`.
Map<String, Object?> releaseMeta() {
  const text = {'name': 'content', 'kind': 'content', 'contentType': 'text'};
  final classes = [
    _class('D14ProductReleaseManagement', 'PRM', [
      text,
      _list('revisionHistory', 'RVENT-REVS', 'RevisionEntry'),
      _complex('release', 'ReleaseDefinition'),
      _list('changeSet', 'CHI-ITEM', 'ChangeItemEntry'),
      _list('providers', 'PRV-PROV', 'ProviderEntry'),
      _list('synchronizationPoints', 'SYNPOI-SYNC', 'SyncPointEntry'),
      _complex('dependencyChanges', 'DependencyChanges'),
      _complex('impactSet', 'ImpactSetReference'),
      _complex('deliveryRecord', 'DeliveryRecord'),
    ], document: 'Product and Release Management'),
    _class('RevisionEntry', 'RVENT', [
      _form([
        _ff('version', required: true),
        _ff('date', required: true),
        _ff('author', required: true),
        _ff('summary'),
      ]),
    ]),
    _class('ReleaseDefinition', 'REL', [
      _form([
        _ff('product', required: true),
        _ff('version', required: true),
        _ff('kind', type: 'ReleaseKind', enumValues: kReleaseKinds),
        _ff('line'),
        _ff(
          'path',
          type: 'ReleasePath',
          enumValues: ['initial', 'full', 'short', 'emergency'],
        ),
        _ff(
          'status',
          type: 'ReleaseStatus',
          enumValues: ['planned', 'inWork', 'released', 'withdrawn'],
        ),
        _ff('base'),
        _ff('plannedStart'),
        _ff('actualStart'),
        _ff('plannedRelease'),
        _ff('actualRelease'),
        _ff('tag'),
        _ff('nextReview'),
      ]),
      _list('takenIn', 'TAKREL-TAKE', 'TakenInRelease'),
      _list('replays', 'REPREL-REPL', 'ReplayedRelease'),
      _list('owedReplays', 'OWEREP-OWED', 'OwedReplay'),
    ]),
    _class('TakenInRelease', 'TAKREL', [
      _form([
        _ff('version', required: true),
        _ff('date'),
        _ff('changeItems', multiple: true),
        _ff('how'),
        _ff('reason'),
        _ff('amendment'),
      ]),
    ]),
    _class('ReplayedRelease', 'REPREL', [
      _form([_ff('version', required: true)]),
    ]),
    _class('OwedReplay', 'OWEREP', [
      _form([_ff('version', required: true), _ff('date')]),
    ]),
    _class('ChangeItemEntry', 'CHI', [
      _form([
        _ff(
          'category',
          type: 'ChangeCategory',
          enumValues: kChangeCategories,
          required: true,
        ),
        _ff('todo'),
        _ff(
          'source',
          type: 'ChangeSource',
          enumValues: ['request', 'issue', 'feature', 'stage', 'team'],
        ),
        _ff('features', refersTo: ['FPE.@sectionId'], multiple: true),
        _ff(
          'requirements',
          refersTo: [
            'FRE.@sectionId',
            'TERQ.@sectionId',
            'SECRQ.@sectionId',
            'ORRQ.@sectionId',
          ],
          multiple: true,
        ),
        _ff('stages', refersTo: ['STAGE.@sectionId'], multiple: true),
        _ff(
          'status',
          type: 'ChangeItemStatus',
          enumValues: [
            'proposed',
            'taken',
            'specified',
            'realized',
            'delivered',
            'dropped',
            'moved',
          ],
          required: true,
        ),
        _ff('statusReason'),
        _ff('replaces'),
        _ff('intendedEffect'),
        _ff('exclusions'),
        _ff('userVisibleOutcome'),
      ]),
      _complex('defectDetail', 'DefectDetail'),
    ]),
    _class('DefectDetail', 'DEFDET', [
      _form([
        _ff(
          'rootCause',
          type: 'DefectRootCause',
          enumValues: [
            'f1TestNotDerived',
            'f2TestWrong',
            'f3SpecificationImplicit',
            'f4TestTypeMissing',
            'f5ProviderBehavesOtherwise',
          ],
        ),
        _ff('clarifications'),
        _ff('regressionTests'),
        _ff('escapeNote'),
      ]),
      _list('evidence', 'EVIRUN-RUNS', 'EvidenceRun'),
      _list('sameGapElsewhere', 'GAPCLO-GAPS', 'GapClosure'),
    ]),
    _class('EvidenceRun', 'EVIRUN', [
      _form([
        _ff(
          'side',
          type: 'EvidenceSide',
          enumValues: ['base', 'release'],
          required: true,
        ),
        _ff('commit', required: true),
        _ff('date'),
        _ff(
          'result',
          type: 'EvidenceResult',
          enumValues: ['fail', 'pass'],
          required: true,
        ),
        _ff('path'),
      ]),
    ]),
    _class('GapClosure', 'GAPCLO', [
      _form([
        _ff('place', required: true),
        _ff('closedBy', refersTo: ['CHI.@sectionId']),
      ]),
    ]),
    _class('ProviderEntry', 'PRV', [
      _form([
        _ff(
          'kind',
          type: 'ProviderKind',
          enumValues: [
            'internalTomSpecs',
            'internalOther',
            'openSource',
            'externalInfluenceable',
            'externalProduct',
          ],
          required: true,
        ),
        _ff('quest'),
        _ff('repository'),
        _ff('forkOrOrganisation'),
        _ff('specRoot'),
        _ff('flow'),
      ]),
    ]),
    _class('SyncPointEntry', 'SYNPOI', [
      _form([
        _ff('partnerProduct', refersTo: ['PRV.@sectionId'], required: true),
        _ff('partnerRelease'),
        _ff(
          'position',
          type: 'SyncPosition',
          enumValues: ['beforePhase4', 'beforeRelease'],
          required: true,
        ),
        _ff(
          'state',
          type: 'SyncPointState',
          enumValues: ['open', 'differences', 'agreed', 'decided'],
          required: true,
        ),
        _ff('agreedDate'),
        _ff('decision'),
      ]),
      {
        'name': 'sharedSections',
        'kind': 'form',
        'sectionId': 'SYNPOI-SHAR-REF',
        'annotations': [
          {
            'name': 'SectionId',
            'arguments': {'id': 'SYNPOI-SHAR-REF'},
          },
          {
            'name': 'Reference',
            'arguments': {'description': 'Shared Sections'},
          },
        ],
        'formFields': [
          _ff('refs', refersTo: ['SHSEC.@sectionId'], multiple: true),
        ],
      },
    ]),
    _class('DependencyChanges', 'DEPCH', [
      {
        'name': 'content',
        'kind': 'content',
        'annotations': [
          {
            'name': 'ContentType',
            'arguments': {
              'type': 'Embedded',
              'description': 'The dependency changes of this release.',
              'mediaType':
                  'application/vnd.tom.tomspecs.dependency-changes+yaml',
              'schema': _depchSchema,
              'shape': 'list',
              'itemKey': 'id',
            },
          },
        ],
        'contentType': 'Embedded',
        'embedded': {
          'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
          'schema': _depchSchema,
          'shape': 'list',
          'itemKey': 'id',
        },
      },
    ]),
    _class('ImpactSetReference', 'IMPSET', [
      _form([_ff('path')]),
    ]),
    _class('DeliveryRecord', 'DLR', [
      _form([
        _ff('stagesDelivered', refersTo: ['STAGE.@sectionId'], multiple: true),
        _ff('changeReport'),
      ]),
      _list('items', 'DELITE-ITEM', 'DeliveredItem'),
      _list('switchedOff', 'SWOFEA-SWIT', 'SwitchedOffFeature'),
      _list('featureStatus', 'FEDLST-FEAT', 'FeatureDeliveryStatus'),
    ]),
    _class('DeliveredItem', 'DELITE', [
      _form([
        _ff('changeItem', refersTo: ['CHI.@sectionId'], required: true),
        _ff('delivered', type: 'bool', required: true),
        _ff('released', type: 'bool'),
        _ff('acceptancePassed', type: 'bool'),
        _ff('dependenciesInProduction', type: 'bool'),
        _ff('enabledForUsers', type: 'bool'),
        _ff('documentationUpdated', type: 'bool'),
      ]),
    ]),
    _class('SwitchedOffFeature', 'SWOFEA', [
      _form([
        _ff('feature', refersTo: ['FPE.@sectionId'], required: true),
        _ff('dependency'),
      ]),
    ]),
    _class('FeatureDeliveryStatus', 'FEDLST', [
      _form([
        _ff('feature', refersTo: ['FPE.@sectionId'], required: true),
        _ff('status', required: true),
      ]),
    ]),
    // The Blueprint, cut down.
    _class('D00SolutionBlueprint', 'SBP', [
      text,
      {
        'name': 'scopeNote',
        'kind': 'content',
        'sectionId': 'SCOPE',
        'contentType': 'text',
      },
      _complex('requirements', 'Requirements'),
      _list('features', 'FPE-ITEM', 'FeaturePriorityEntry'),
      _list('stages', 'STAGE-STAG', 'StageEntry'),
      _list('sharedSections', 'SHSEC-SHAR', 'SharedSectionEntry'),
      _list('externalInterfaces', 'EXTINT-ITEM', 'ExternalInterfaceEntry'),
    ], document: 'Solution Blueprint'),
    _class('Requirements', 'REQS', [
      _list('functionalRequirements', 'FRE-REQU', 'FunctionalRequirementEntry'),
      _list('technicalRequirements', 'TERQ-REQU', 'TechnicalRequirementEntry'),
      _list('securityRequirements', 'SECRQ-REQU', 'SecurityRequirementEntry'),
      _list(
        'organizationalRequirements',
        'ORRQ-REQU',
        'OrganizationalRequirementEntry',
      ),
    ]),
    _class('FunctionalRequirementEntry', 'FRE', [
      _form([_ff('statement'), _ff('description')]),
      _list('acceptanceCriteria', 'FACRIT-CRIT', 'FacetCriterionEntry'),
    ]),
    _class('FacetCriterionEntry', 'FACRIT', [
      _form([_ff('given'), _ff('when'), _ff('then'), _ff('origin')]),
    ]),
    _class('TechnicalRequirementEntry', 'TERQ', [
      _form([_ff('statement')]),
    ]),
    _class('SecurityRequirementEntry', 'SECRQ', [
      _form([_ff('statement')]),
    ]),
    _class('OrganizationalRequirementEntry', 'ORRQ', [
      _form([_ff('statement')]),
    ]),
    _class('FeaturePriorityEntry', 'FPE', [
      _form([_ff('name')]),
    ]),
    _class('StageEntry', 'STAGE', [
      _form([_ff('name')]),
    ]),
    _class('SharedSectionEntry', 'SHSEC', [
      _form([
        _ff('localSection'),
        _ff('partnerProduct'),
        _ff('partnerSection'),
        _ff('relation'),
        _ff('role'),
        _ff('agreedVersion'),
      ]),
    ]),
    _class('ExternalInterfaceEntry', 'EXTINT', [
      _form([_ff('name'), _ff('provider'), _ff('description')]),
    ]),
  ];
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'release-1.0',
    'generatedAt': '2026-12-08T08:00:00.000000Z',
    'classCount': classes.length,
    'rootCount': 2,
    'roots': [
      {
        'type': 'D00SolutionBlueprint',
        'title': 'Solution Blueprint',
        'sectionId': 'SBP',
        'description':
            'The release-checks fixture: a Solution Blueprint cut down to '
            'the registries the release document refers into.',
      },
      {
        'type': 'D14ProductReleaseManagement',
        'title': 'Product and Release Management',
        'sectionId': 'PRM',
        'description':
            'The release-checks fixture: the release document with the '
            "model's members, classes and section ids.",
      },
    ],
    'classes': {for (final c in classes) c['name'] as String: c},
  };
}

// ---------------------------------------------------------------------------
// The documents
// ---------------------------------------------------------------------------

/// The dependency changes of the base `PRM`: DEP-1 available (its one
/// filed todo completed), needed by CHI-ITEM-1's feature.
const List<Map<String, Object?>> releaseBaseDependencyChanges = [
  {
    'id': 'DEP-1',
    'title': 'Tenant export API in tom_core',
    'description': 'The export endpoint the tenant export calls.',
    'status': 'in-progress',
    'due': '2027-03-15',
    'item_types': ['dependency-change'],
    'spec': {
      'provider': 'PRV-PROV-1',
      'form': 'candidate',
      'interface': 'SBP/EXTINT-ITEM-LST-1',
      'neededBy': {
        'changeItems': ['CHI-ITEM-1'],
        'features': ['FPE-ITEM-1'],
        'stages': ['STAGE-STAG-2'],
        'byContract': 'phase4',
      },
      'changeItems': ['tom_uam@1.1.0#CHI-ITEM-1'],
      'generated': [
        {
          'todo': 'tom_core/cand_algs-tenant-export',
          'flow': 'candidate@tom_core',
          'status': 'completed',
        },
      ],
    },
  },
];

/// Builds the base Blueprint: every registry the base `PRM` names, the
/// heading change ids of its specified and delivered items, and the
/// clarification of its defect.
SpecDocument releaseBlueprint() {
  final d = SpecDocument();
  d.setContent('SBP/content', 'The Tom UAM Solution Blueprint, cut down.');
  // Every item stores its id, as a written document does: the pattern's
  // id of its position (`FRE-REQU-LST` → `FRE-REQU-<n>`).
  String item(String list, Map<String, String> fields, {String? headline}) {
    final stem = list.split('/').last.replaceFirst(RegExp(r'-LST$'), '');
    final p = d.addListItem(
      list,
      sectionId: '$stem-${d.listItemCount(list) + 1}',
    );
    fields.forEach((k, v) => d.setFormField('$p/content', k, v));
    if (headline != null) d.setHeadline(p, headline);
    return p;
  }

  const reqs = 'SBP/requirements';
  final fre1 = item('$reqs/FRE-REQU-LST', {
    'statement': 'Tenant export',
    'description': 'A tenant administrator exports the tenant.',
  });
  final fre2 = item('$reqs/FRE-REQU-LST', {
    'statement': 'Delegation expiry',
    'description': 'A delegation ends at the end of its validity window.',
  });
  final crit = item('$fre2/FACRIT-CRIT-LST', {
    'given': 'a delegation valid until 2027-03-01 in a tenant in UTC+2',
    'when': 'the clock reaches 2027-03-01T00:00+02:00',
    'then': 'the delegate loses access',
    'origin': '1.1.0:CHI-ITEM-2',
  });
  final terq = item('$reqs/TERQ-REQU-LST', {'statement': 'Signed archives'});
  item('$reqs/SECRQ-REQU-LST', {'statement': 'Export is audited'});
  item('$reqs/ORRQ-REQU-LST', {'statement': 'Review deadlines'});
  item('SBP/FPE-ITEM-LST', {'name': 'Tenant export'});
  item('SBP/FPE-ITEM-LST', {'name': 'Invoice export'});
  item('SBP/STAGE-STAG-LST', {'name': 'Stage 1'});
  item('SBP/STAGE-STAG-LST', {'name': 'Stage 2'});
  item('SBP/SHSEC-SHAR-LST', {
    'localSection': 'SBP/EXTINT-ITEM-LST-1',
    'partnerProduct': 'tom_core',
    'relation': 'equal',
  });
  item('SBP/EXTINT-ITEM-LST', {
    'name': 'Tenant export API',
    'provider': 'tom_core',
  });
  d.setChanges(fre1, ['CHI-ITEM-1']);
  d.setChanges(crit, ['CHI-ITEM-2']);
  d.setChanges(terq, ['CHI-ITEM-5', '1.0.1:CHI-ITEM-4']);
  return d;
}

/// Builds the base `PRM`: a minor release in work that passes every check,
/// at a gate too.
SpecDocument releasePrm(SpecModel model) {
  final d = SpecDocument();
  d.setContent('PRM/content', 'Tom UAM 1.1.0, a minor release of line 1.x.');
  const rel = 'PRM/release/content';
  for (final MapEntry(:key, :value) in {
    'product': 'tom_uam',
    'version': '1.1.0',
    'kind': 'minor',
    'line': '1.x',
    'path': 'full',
    'status': 'inWork',
    'base': '1.0.0',
    'plannedStart': '2027-02-01',
    'plannedRelease': '2027-04-30',
  }.entries) {
    d.setFormField(rel, key, value);
  }
  String item(
    String list,
    Map<String, String> fields, {
    String? headline,
    String? id,
  }) {
    final stem = list.split('/').last.replaceFirst(RegExp(r'-LST$'), '');
    final p = d.addListItem(
      list,
      sectionId: id ?? '$stem-${d.listItemCount(list) + 1}',
    );
    fields.forEach((k, v) => d.setFormField('$p/content', k, v));
    if (headline != null) d.setHeadline(p, headline);
    return p;
  }

  item('PRM/release/TAKREL-TAKE-LST', {
    'version': '1.0.1',
    'date': '2027-02-20',
  }, headline: 'Patch 1.0.1 taken in');
  item('PRM/release/REPREL-REPL-LST', {'version': '1.0.2'});

  const chi = 'PRM/CHI-ITEM-LST';
  item(chi, {
    'category': 'cFeature',
    'source': 'stage',
    'features': 'FPE-ITEM-1',
    'requirements': 'FRE-REQU-1, SECRQ-REQU-1',
    'stages': 'STAGE-STAG-2',
    'status': 'specified',
    'intendedEffect': 'A tenant administrator exports the tenant.',
  }, headline: 'Tenant export');
  final defectItem = item(chi, {
    'category': 'fDefect',
    'source': 'issue',
    'requirements': 'FRE-REQU-2',
    'status': 'realized',
  }, headline: 'Delegations expire in the tenant time zone');
  final defect = '$defectItem/defectDetail';
  for (final MapEntry(:key, :value) in {
    'rootCause': 'f3SpecificationImplicit',
    'clarifications': 'FACRIT-CRIT-1',
    'regressionTests': 'UAM-412-1, UAM-412-2',
    'escapeNote': 'The requirement named no time zone; access reviews too.',
  }.entries) {
    d.setFormField('$defect/content', key, value);
  }
  item('$defect/EVIRUN-RUNS-LST', {
    'side': 'base',
    'commit': '4f2a9c1',
    'result': 'fail',
  });
  item('$defect/EVIRUN-RUNS-LST', {
    'side': 'release',
    'commit': '9b07e33',
    'result': 'pass',
  });
  item('$defect/GAPCLO-GAPS-LST', {
    'place': 'SBP/requirements/ORRQ-REQU-LST-1',
    'closedBy': 'CHI-ITEM-3',
  });
  item(chi, {
    'category': 'dFix',
    'source': 'team',
    'requirements': 'ORRQ-REQU-1',
    'status': 'taken',
  }, headline: 'Review deadlines in the tenant time zone');
  item(chi, {
    'category': 'aRequest',
    'source': 'request',
    'status': 'moved',
    'statusReason': 'Its dependency is not agreed; moved to 1.2.0.',
  }, headline: 'Group sync for Forge');
  item(chi, {
    'category': 'bInternal',
    'source': 'team',
    'requirements': 'TERQ-REQU-1',
    'status': 'delivered',
  }, headline: 'Signed archives');
  item(chi, {
    'category': 'dFix',
    'source': 'team',
    'replaces': '1.0.2:CHI-ITEM-1',
    'status': 'proposed',
  }, headline: 'Replayed lockout fix');

  item('PRM/PRV-PROV-LST', {
    'kind': 'internalTomSpecs',
    'quest': 'tom_core',
    'flow': 'candidate',
  }, headline: 'Tom Core');
  final sync = item('PRM/SYNPOI-SYNC-LST', {
    'partnerProduct': 'PRV-PROV-1',
    'partnerRelease': '2.3.0',
    'position': 'beforePhase4',
    'state': 'open',
  });
  d.setFormField('$sync/SYNPOI-SHAR-REF', 'refs', 'SHSEC-SHAR-1');
  d.setEmbedded(
    'PRM/dependencyChanges/content',
    releaseBaseDependencyChanges,
    model: model,
  );
  d.setFormField('PRM/impactSet/content', 'path', 'impact/impact_set.yaml');
  const dlr = 'PRM/deliveryRecord';
  item('$dlr/DELITE-ITEM-LST', {
    'changeItem': 'CHI-ITEM-5',
    'delivered': 'true',
    'released': 'true',
    'acceptancePassed': 'true',
    'dependenciesInProduction': 'true',
    'enabledForUsers': 'true',
    'documentationUpdated': 'true',
  });
  item('$dlr/SWOFEA-SWIT-LST', {
    'feature': 'FPE-ITEM-2',
    'dependency': 'Billing: the invoice export interface',
  });
  item('$dlr/FEDLST-FEAT-LST', {
    'feature': 'FPE-ITEM-1',
    'status': 'InDevelopment',
  });
  return d;
}

/// The corpus files the builder writes besides the cases: the model and the
/// two documents, by path below the corpus folder.
Map<String, String> releaseCorpusFiles() {
  final meta = releaseMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  String yaml(SpecDocument d, String rootType) => SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(model, rootType: rootType),
  );
  return {
    'release.meta.json': releaseJsonFile(meta),
    releaseSbpFile: yaml(releaseBlueprint(), 'D00SolutionBlueprint'),
    releasePrmFile: yaml(releasePrm(model), 'D14ProductReleaseManagement'),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _set(
  String document,
  String path,
  String field,
  String value,
) => {
  'op': 'formField',
  'document': document,
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _rel(String field, String value) =>
    _set(_prm, 'PRM/release/content', field, value);

Map<String, Object?> _chi(int n, String field, String value) =>
    _set(_prm, 'PRM/CHI-ITEM-LST-$n/content', field, value);

Map<String, Object?> _changes(String document, String path, List<String> v) => {
  'op': 'changes',
  'document': document,
  'path': path,
  'value': v,
};

Map<String, Object?> _deps(List<Map<String, Object?>> value) => {
  'op': 'embedded',
  'document': _prm,
  'path': 'PRM/dependencyChanges/content',
  'value': value,
};

/// The base dependency change with [spec] merged into its `spec` and [top]
/// into the entry.
Map<String, Object?> _dep({
  Map<String, Object?> spec = const {},
  Map<String, Object?> top = const {},
}) {
  final base =
      jsonDecode(jsonEncode(releaseBaseDependencyChanges.first))
          as Map<String, dynamic>;
  return {
    ...base,
    ...top,
    'spec': {...(base['spec'] as Map<String, dynamic>), ...spec},
  };
}

const _both = [releaseSbpFile, releasePrmFile];

/// A release of a `line` case: the base `PRM` at [version], its document
/// named `<name>.prm.tomspecs.yaml` ([name] defaults to the version), with
/// [edits] (made on [_prm], the name of the base `PRM` file) applied after.
Map<String, Object?> _release(
  String version,
  List<Map<String, Object?>> edits, {
  String? name,
}) => {
  'name': '${name ?? version}.prm.tomspecs.yaml',
  'documents': [releasePrmFile],
  'edits': [_rel('version', version), ...edits],
};

/// Every case's inputs, in order.
List<Map<String, Object?>> releaseCaseInputs() {
  Map<String, Object?> c(String name, String kind, Map<String, Object?> rest) =>
      {'name': name, 'kind': kind, ...rest};
  Map<String, Object?> checks(
    String name,
    List<Map<String, Object?>> edits, {
    bool atGate = false,
    List<String> documents = _both,
  }) => c(name, 'checks', {
    'documents': documents,
    'edits': edits,
    'atGate': atGate,
  });
  const fre1 = 'SBP/requirements/FRE-REQU-LST-1';
  const crit = 'SBP/requirements/FRE-REQU-LST-2/FACRIT-CRIT-LST-1';
  const defect = 'PRM/CHI-ITEM-LST-2/defectDetail';
  const delite = 'PRM/deliveryRecord/DELITE-ITEM-LST-1/content';

  return [
    c('category-table', 'categoryTable', {}),

    // --- read ----------------------------------------------------------
    c('read-base', 'read', {'documents': _both, 'edits': []}),
    c('read-planning-state', 'read', {
      'documents': _both,
      'edits': [
        _deps([
          _dep(
            spec: {
              'state': 'accepted',
              'plannedAvailability': '2027-03-15',
              'providerRelease': 'tom_core@2.3.0',
              'providerReleaseStatus': 'inWork',
            },
          ),
        ]),
      ],
    }),
    c('read-no-prm', 'read', {
      'documents': [releaseSbpFile],
      'edits': [],
    }),

    // --- the base passes ------------------------------------------------
    checks('pass-base', []),
    checks('pass-base-at-gate', [], atGate: true),
    checks('pass-no-prm', [], documents: [releaseSbpFile]),

    // --- 1. references --------------------------------------------------
    checks('ref-feature-requirement-stage', [
      _chi(1, 'features', 'FPE-ITEM-1, FPE-ITEM-9'),
      _chi(1, 'requirements', 'FRE-REQU-1, TERQ-REQU-7'),
      _chi(1, 'stages', 'STAGE-STAG-3'),
    ]),
    checks('ref-provider-and-shared-section', [
      _set(
        _prm,
        'PRM/SYNPOI-SYNC-LST-1/content',
        'partnerProduct',
        'PRV-PROV-5',
      ),
      _set(
        _prm,
        'PRM/SYNPOI-SYNC-LST-1/SYNPOI-SHAR-REF',
        'refs',
        'SHSEC-SHAR-1, SHSEC-SHAR-2',
      ),
    ]),
    checks('ref-dependency-change', [
      _deps([
        _dep(
          spec: {
            'provider': 'PRV-PROV-2',
            'interface': 'SBP/EXTINT-ITEM-LST-4',
            'neededBy': {
              'changeItems': ['CHI-ITEM-1', 'CHI-ITEM-9'],
              'features': ['FPE-ITEM-7'],
              'stages': ['STAGE-STAG-9'],
            },
            'changeItems': [
              'tom_uam@1.1.0#CHI-ITEM-8',
              'tom_uam@1.0.1#CHI-ITEM-8',
            ],
          },
        ),
        _dep(
          top: {'id': 'DEP-2'},
          spec: {'interface': 'IIS/externalInterfaces/INTE-LST-1'},
        ),
      ]),
    ]),
    // `neededBy.release`: a later release's change items are not this
    // release's (CHI-ITEM-9 is not reported); another product, or a version
    // that is no release version, is.
    checks('ref-dependency-change-needed-by-release', [
      _deps([
        _dep(
          spec: {
            'neededBy': {
              'changeItems': ['CHI-ITEM-9'],
              'release': '1.2.0',
            },
          },
        ),
        _dep(
          top: {'id': 'DEP-2'},
          spec: {
            'neededBy': {
              'features': ['FPE-ITEM-1'],
              'release': 'tom_core@2.0.0',
            },
          },
        ),
        _dep(
          top: {'id': 'DEP-3'},
          spec: {
            'neededBy': {
              'features': ['FPE-ITEM-1'],
              'release': '1.2',
            },
          },
        ),
      ]),
    ]),
    checks('ref-replaces', [
      _chi(6, 'replaces', '1.0.3:CHI-ITEM-1'),
      _chi(3, 'replaces', 'CHI-ITEM-1'),
    ]),
    checks('ref-base-format', [
      _rel('base', '1.0'),
      _set(_prm, 'PRM/release/TAKREL-TAKE-LST-1/content', 'version', 'v1.0.1'),
    ]),
    checks('ref-base-missing', [_rel('base', '')]),
    checks('ref-items-of-the-change-set', [
      _set(_prm, delite, 'changeItem', 'CHI-ITEM-9'),
      _set(_prm, '$defect/GAPCLO-GAPS-LST-1/content', 'closedBy', 'CHI-ITEM-8'),
    ]),
    checks('ref-delivery-features-and-stages', [
      _set(
        _prm,
        'PRM/deliveryRecord/content',
        'stagesDelivered',
        'STAGE-STAG-1, STAGE-STAG-4',
      ),
      _set(
        _prm,
        'PRM/deliveryRecord/SWOFEA-SWIT-LST-1/content',
        'feature',
        'FPE-ITEM-6',
      ),
      _set(
        _prm,
        'PRM/deliveryRecord/FEDLST-FEAT-LST-1/content',
        'feature',
        'FPE-ITEM-5',
      ),
    ]),
    checks('ref-no-blueprint', [], documents: [releasePrmFile]),

    // --- 2. categories --------------------------------------------------
    checks('category-patch', [_rel('kind', 'patch')]),
    checks('category-emergency', [_rel('kind', 'emergency')]),
    checks('category-initial', [_rel('kind', 'initial'), _rel('base', '')]),
    checks('category-major', [_rel('kind', 'major')]),
    checks('category-unknown-kind', [_rel('kind', 'hotfix')]),
    checks('category-missing', [_chi(3, 'category', '')]),

    // --- 3. blocked features --------------------------------------------
    checks('blocked-feature', [
      _deps([
        _dep(
          top: {'due': '2027-06-01'},
          spec: {
            'generated': [
              {
                'todo': 'tom_core/cand_algs-tenant-export',
                'status': 'in-progress',
              },
            ],
          },
        ),
      ]),
    ]),
    checks('blocked-feature-no-todo-no-due', [
      _deps([
        {
          ..._dep(spec: {'generated': []}),
        }..remove('due'),
      ]),
    ]),
    checks('pass-blocked-feature-due-in-time', [
      _deps([
        _dep(
          top: {'due': '2027-04-30'},
          spec: {
            'generated': [
              {
                'todo': 'tom_core/cand_algs-tenant-export',
                'status': 'in-progress',
              },
            ],
          },
        ),
      ]),
    ]),

    // --- 4. heading change ids ------------------------------------------
    checks('unnamed-change', [
      _changes(_sbp, 'SBP/FPE-ITEM-LST-2', ['CHI-ITEM-9']),
      _changes(_sbp, 'SBP/STAGE-STAG-LST', ['1.0.5:CHI-ITEM-1', 'CHI-ITEM-3']),
      _changes(_prm, 'PRM/content', ['CHI-ITEM-12']),
    ]),
    checks('unchanged-item', [
      _changes(_sbp, fre1, []),
      _changes(_sbp, crit, []),
    ]),
    checks('pass-unchanged-code-only-defect', [
      _changes(_sbp, crit, []),
      _set(_prm, '$defect/content', 'rootCause', 'f1TestNotDerived'),
    ]),
    checks('pass-changes-malformed-left-to-the-instance-tier', [
      _changes(_sbp, 'SBP/STAGE-STAG-LST-1', ['CHI-ITEM-1', '', 'CI-3']),
    ]),

    // --- 5. defect details ----------------------------------------------
    checks('defect-incomplete', [
      _set(_prm, '$defect/content', 'rootCause', ''),
      _set(_prm, '$defect/content', 'escapeNote', ''),
      {
        'op': 'removeItem',
        'document': _prm,
        'path': '$defect/EVIRUN-RUNS-LST-1',
      },
    ]),
    checks('defect-incomplete-at-gate', [
      _set(_prm, '$defect/content', 'rootCause', ''),
      _set(_prm, '$defect/content', 'escapeNote', ''),
      {
        'op': 'removeItem',
        'document': _prm,
        'path': '$defect/EVIRUN-RUNS-LST-1',
      },
    ], atGate: true),
    checks('defect-without-detail-at-gate', [
      {'op': 'clear', 'document': _prm, 'path': defect},
      _set(_prm, 'PRM/CHI-ITEM-LST-2/content', 'status', 'taken'),
    ], atGate: true),
    checks('clarification-origin-not-a-defect', [
      _set(_sbp, '$crit/content', 'origin', '1.1.0:CHI-ITEM-3'),
    ]),
    checks('clarification-origin-unknown-item', [
      _set(_sbp, '$crit/content', 'origin', '1.1.0:CHI-ITEM-9'),
    ]),
    checks('pass-clarification-origin-of-another-release', [
      _set(_sbp, '$crit/content', 'origin', '1.0.9:CHI-ITEM-3'),
    ]),

    // --- 7. delivery -----------------------------------------------------
    checks('delivery-condition', [
      _set(_prm, delite, 'documentationUpdated', 'false'),
      _set(_prm, delite, 'enabledForUsers', ''),
    ]),
    checks('delivery-no-entry', [
      {
        'op': 'removeItem',
        'document': _prm,
        'path': 'PRM/deliveryRecord/DELITE-ITEM-LST-1',
      },
    ]),
    checks('delivery-entry-not-delivered', [
      _set(_prm, delite, 'delivered', 'false'),
    ]),
    checks('delivery-released-without-report', [_rel('status', 'released')]),
    checks('delivery-released-without-record', [
      _rel('status', 'released'),
      {'op': 'clear', 'document': _prm, 'path': 'PRM/deliveryRecord'},
      _chi(5, 'status', 'realized'),
    ]),
    checks('pass-delivery-released', [
      _rel('status', 'released'),
      _set(
        _prm,
        'PRM/deliveryRecord/content',
        'changeReport',
        'change_report/tom_uam-1.1.0.md',
      ),
    ]),

    // --- 6. version, base, lines ----------------------------------------
    c('line', 'line', {
      'releases': [
        _release('1.0.0', [
          _rel('status', 'released'),
          _rel('base', ''),
          _rel('kind', 'initial'),
        ]),
        _release('1.1.0', []),
        _release('1.2.0', [_rel('base', '1.1.0')]),
        _release('1.1.0', [_rel('status', 'planned')], name: '1.1.0-b'),
        _release('1.0.3', [_rel('kind', 'emergency'), _rel('base', '1.0.7')]),
        _release('2.0.0', [
          _rel('kind', 'major'),
          _rel('line', '2.x'),
          _rel('base', '1.0.0'),
        ]),
      ],
    }),
    c('pass-line', 'line', {
      'releases': [
        _release('1.0.0', [
          _rel('status', 'released'),
          _rel('base', ''),
          _rel('kind', 'initial'),
        ]),
        _release('1.1.0', []),
        _release('1.0.1', [_rel('kind', 'emergency')]),
      ],
    }),

    // --- two PRM documents ----------------------------------------------
    c('set-two-prm', 'set', {
      'documents': [
        {'name': 'a.prm.tomspecs.yaml', 'file': releasePrmFile},
        {'name': 'b.prm.tomspecs.yaml', 'file': releasePrmFile},
      ],
      'assemble': false,
    }),
    c('set-two-prm-fragments', 'set', {
      'documents': [
        {'name': _sbp, 'file': releaseSbpFile},
        {'name': 'a.prm.tomspecs.yaml', 'file': releasePrmFile},
        {'name': 'b.prm.tomspecs.yaml', 'file': releasePrmFile},
      ],
      'assemble': true,
    }),
    c('set-one-prm', 'set', {
      'documents': [
        {'name': _sbp, 'file': releaseSbpFile},
        {'name': _prm, 'file': releasePrmFile},
      ],
      'assemble': true,
    }),

    // --- heading change ids: the codecs ---------------------------------
    c('changes-round-trip', 'changes', {
      'document': releaseSbpFile,
      'edits': [
        _changes(_sbp, 'SBP', ['CHI-ITEM-1']),
        {
          'op': 'content',
          'document': _sbp,
          'path': 'SBP/SCOPE',
          'value': 'Tenant export and the delegation expiry.',
        },
        _changes(_sbp, 'SBP/SCOPE', ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4']),
        _changes(_sbp, 'SBP/requirements/FRE-REQU-LST', ['CHI-ITEM-1']),
      ],
    }),
    c('changes-round-trip-unusual-items', 'changes', {
      'document': releaseSbpFile,
      'edits': [
        _changes(_sbp, 'SBP/FPE-ITEM-LST-1', ['CHI-ITEM-1', '', 'CI-3']),
      ],
    }),
    c('changes-parse-quoting', 'parseChanges', {
      'markdown':
          '<!-- docspec: solution-blueprint/1.0 -->\n'
          '# <!--[SBP] changes="CHI-ITEM-1,1.4.1:CHI-ITEM-2"--> Solution Blueprint\n'
          '\n'
          '## <!--[REQS] codeSpec="CsReq" units="server" changes=\'CHI-ITEM-3\'--> Requirements\n'
          '\n'
          '### <!--[FRE-REQU-LST] changes=CHI-ITEM-4--> Functional Requirements\n'
          '\n'
          '#### <!--[FRE-REQU-1] changes="CHI-ITEM-5, CHI-ITEM-6"--> Tenant export\n'
          '\n'
          '- **title:** Tenant export\n',
    }),
    c('changes-validate', 'validate', {
      'document': releaseSbpFile,
      'edits': [
        _changes(_sbp, 'SBP', ['CHI-ITEM-1', '']),
        _changes(_sbp, 'SBP/content', ['CHI-ITEM-2', 'CHI-ITEM-2']),
        _changes(_sbp, 'SBP/requirements', ['CHI-ITEM-3', 'CHI-ITEM 4']),
        _changes(_sbp, 'SBP/FPE-ITEM-LST-1', ['CI-3']),
        _changes(_sbp, 'SBP/FPE-ITEM-LST-2', ['1.4:CHI-ITEM-2']),
        _changes(_sbp, 'SBP/STAGE-STAG-LST-1', [
          '1.4.1:CHI-ITEM-2',
          'CHI-ITEM-10',
        ]),
      ],
    }),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// What every case of the corpus is replayed with.
class ReleaseCaseContext {
  /// The corpus folder (document paths are relative to it).
  final String corpusDir;

  /// The model of `release.meta.json`.
  final SpecModel model;

  /// Creates a context.
  ReleaseCaseContext(this.corpusDir, this.model);

  final Map<String, SomMetaTree> _trees = {};

  /// The document of the corpus file [file], read from YAML.
  SpecDocument load(String file) {
    final text = File('$corpusDir/$file').readAsStringSync();
    final root = model.roots.firstWhere(
      (r) => RegExp(
        '^\\s*${RegExp.escape(r.sectionId ?? '')} '
        '${RegExp.escape(r.type)}:',
        multiLine: true,
      ).hasMatch(text),
    );
    return SpecDocument.fromYaml(
      text,
      _trees.putIfAbsent(
        root.type,
        () => buildSomMetaTree(model, rootType: root.type),
      ),
    );
  }

  /// The tree of [rootType].
  SomMetaTree tree(String rootType) => _trees.putIfAbsent(
    rootType,
    () => buildSomMetaTree(model, rootType: rootType),
  );

  /// The documents of [files], each named by its file name, with [edits]
  /// applied.
  ///
  /// [name], given for one file, renames its document in the set after the
  /// edits.
  Map<String, SpecDocument> documents(
    List<String> files,
    List edits, {
    String? name,
  }) {
    final docs = {for (final f in files) f.split('/').last: load(f)};
    for (final e in edits.cast<Map>()) {
      final d = docs[e['document']]!;
      final path = e['path'] as String;
      switch (e['op']) {
        case 'formField':
          d.setFormField(path, e['field'] as String, e['value'] as String);
        case 'content':
          d.setContent(path, e['value'] as String);
        case 'embedded':
          d.setEmbedded(path, e['value'], model: model);
        case 'changes':
          d.setChanges(path, (e['value'] as List).cast<String>());
        case 'clear':
          d.removeValuesUnder(path);
        case 'removeItem':
          d.removeListItem(path);
        default:
          throw ArgumentError('unknown edit ${e['op']}');
      }
    }
    if (name != null) return {name: docs.values.single};
    return docs;
  }

  /// The set of [files] with [edits] applied ([name]: see [documents]).
  SpecDocumentSet set(List<String> files, List edits, {String? name}) =>
      SpecDocumentSet.fromFragments(model, documents(files, edits, name: name));
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runReleaseCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  List<String> files(Object? v) => (v as List).cast<String>();
  switch (c['kind']) {
    case 'categoryTable':
      return {
        'kinds': kReleaseKinds,
        'categories': kChangeCategories,
        'cells': [
          for (final k in kReleaseKinds)
            for (final g in kChangeCategories)
              [k, g, releaseCategoryCondition(k, g)],
        ],
      };
    case 'read':
      final set = ctx.set(files(c['documents']), c['edits'] as List);
      return {'release': SpecRelease.read(set)?.toJson()};
    case 'checks':
      final set = ctx.set(files(c['documents']), c['edits'] as List);
      return {
        'findings': [
          for (final f in releaseChecks(set, atGate: c['atGate'] == true))
            f.toJson(),
        ],
      };
    case 'line':
      final releases = [
        for (final r in (c['releases'] as List).cast<Map>())
          SpecRelease.read(
            ctx.set(
              files(r['documents']),
              r['edits'] as List,
              name: r['name'] as String?,
            ),
          )!,
      ];
      return {
        'findings': [for (final f in releaseLineFindings(releases)) f.toJson()],
      };
    case 'set':
      final docs = {
        for (final d in (c['documents'] as List).cast<Map>())
          d['name'] as String: ctx.load(d['file'] as String),
      };
      try {
        if (c['assemble'] == true) {
          SpecDocumentSet.fromFragments(ctx.model, docs);
        } else {
          SpecDocumentSet(ctx.model, docs);
        }
        return {'refused': null};
      } on SpecDocumentSetError catch (e) {
        return {'refused': e.toJson()};
      }
    case 'changes':
      final file = c['document'] as String;
      final doc = ctx.documents([file], c['edits'] as List).values.single;
      final root = ctx.model.roots.firstWhere(
        (r) => doc.hasValuesUnder(r.sectionId!),
      );
      final yaml = SpecDocumentYaml.encode(
        document: doc,
        tree: ctx.tree(root.type),
      );
      final markdown = doc.toMarkdown(ctx.model, rootType: root.type);
      final fromMd = SpecDocument.fromMarkdown(markdown, ctx.model).document;
      final again = SpecDocumentYaml.encode(
        document: fromMd,
        tree: ctx.tree(root.type),
      );
      return {
        'yaml': yaml,
        'markdown': markdown,
        'changes': _changesOf(doc),
        'again': again == yaml,
      };
    case 'parseChanges':
      final doc = SpecDocument.fromMarkdown(
        c['markdown'] as String,
        ctx.model,
      ).document;
      return {
        'changes': _changesOf(doc),
        'yaml': SpecDocumentYaml.encode(
          document: doc,
          tree: ctx.tree('D00SolutionBlueprint'),
        ),
      };
    case 'validate':
      final doc = ctx
          .documents([c['document'] as String], c['edits'] as List)
          .values
          .single;
      return {
        'errors': [
          for (final e in validateDocument(ctx.model, doc))
            if (e.code == SpecValidationCode.changesMalformed)
              {'path': e.path, 'code': e.code.name, 'message': e.message},
        ],
      };
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

Map<String, List<String>> _changesOf(SpecDocument doc) => {
  for (final p in doc.changesPaths.toList()..sort()) p: doc.changes(p)!,
};

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const releaseLogFormat = 1;

/// [s] with `\`, line feed, carriage return and tab escaped.
String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line and the
/// lines of its outcome; every line ends with a line feed. Fields are
/// separated by a tab; text is escaped (`\\`, `\n`, `\r`, `\t`); a missing
/// value is `-`; a JSON value is compact JSON, keys in their order. No line
/// holds a number other than a case index or a count.
String releaseLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM release checks — corpus/release_check_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$releaseLogFormat');
  void findings(List list) {
    for (final f in list.cast<Map>()) {
      b.writeln(
        'F\t${f['code']}\t${f['severity']}\t${_opt(f['document'])}\t'
        '${_opt(f['path'])}\t${_opt(f['field'])}\t${_opt(f['concerns'])}\t'
        '${_opt(f['message'])}',
      );
    }
    b.writeln('COUNT\t${list.length}');
  }

  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    switch (c['kind']) {
      case 'categoryTable':
        for (final cell in (e['cells'] as List).cast<List>()) {
          b.writeln('CELL\t${cell[0]}\t${cell[1]}\t${_opt(cell[2])}');
        }
      case 'read':
        b.writeln('RELEASE\t${jsonEncode(e['release'])}');
      case 'checks':
      case 'line':
        findings(e['findings'] as List);
      case 'set':
        final r = e['refused'] as Map?;
        b.writeln(
          r == null
              ? 'REFUSED\t-'
              : 'REFUSED\t${r['refusal']}\t${(r['documents'] as List).join(',')}',
        );
      case 'changes':
        for (final MapEntry(:key, :value) in (e['changes'] as Map).entries) {
          b.writeln('CHANGES\t$key\t${_esc((value as List).join(','))}');
        }
        b
          ..writeln('YAML\t${_esc(e['yaml'] as String)}')
          ..writeln('MARKDOWN\t${_esc(e['markdown'] as String)}')
          ..writeln('AGAIN\t${e['again']}');
      case 'parseChanges':
        for (final MapEntry(:key, :value) in (e['changes'] as Map).entries) {
          b.writeln('CHANGES\t$key\t${_esc((value as List).join(','))}');
        }
        b.writeln('YAML\t${_esc(e['yaml'] as String)}');
      case 'validate':
        for (final f in (e['errors'] as List).cast<Map>()) {
          b.writeln('E\t${f['path']}\t${f['code']}\t${_opt(f['message'])}');
        }
    }
  }
  return b.toString();
}

/// The file `release_check_cases.json`: the inputs of every case with the
/// outcome the reference replays them to, as `expect`.
Map<String, Object?> buildReleaseCases(ReleaseCaseContext ctx) {
  final inputs = releaseCaseInputs();
  return {
    'description':
        'The release document PRM read with its Solution Blueprint and '
        'checked (tom_specs_model_rules.md §2.7; tom_specs_release_cycles.md '
        '§RCY-PRM-CHK, §RCY-MOD-KND), and the heading change ids (SOM §11.2 '
        '`changes`, SOM §12.3 rule 6, SOM §11.9.5 `changesMalformed`). Model: '
        'release.meta.json; document files are relative to this folder. '
        'Replayed by the Dart and TypeScript runtimes; their logs are '
        'golden/release/<language>.log.',
    'model': 'release.meta.json',
    'categoryTable': {
      for (final k in kReleaseKinds) k: kReleaseCategoryTable[k],
    },
    'cases': [
      for (final c in inputs)
        {
          ...c,
          'expect': jsonDecode(
            jsonEncode(
              runReleaseCase(
                jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
                ctx,
              ),
            ),
          ),
        },
    ],
  };
}

const _enc = JsonEncoder.withIndent('  ');

/// [json] as the corpus writes it.
String releaseJsonFile(Object? json) => '${_enc.convert(json)}\n';
