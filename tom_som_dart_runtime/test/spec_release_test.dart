// The release document `PRM` read with its Blueprint and checked
// (`tom_specs_model_rules.md` §2.7), and the heading change ids (SOM §11.2
// `changes`, SOM §12.3 rule 6). The fixtures in `test/fixtures/release/` are
// copies of the conformance corpus's (`release.meta.json`,
// `release/release.{sbp,prm}.tomspecs.yaml`), held equal by
// `tom_som_conformance/tool/check_corpus_copies.dart`; the conformance tier
// `release_check_cases.json` replays the same checks case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _sbpName = 'release.sbp.tomspecs.yaml';
const _prmName = 'release.prm.tomspecs.yaml';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

SpecDocument _sbp() => _load(_sbpName, 'D00SolutionBlueprint');
SpecDocument _prm() => _load(_prmName, 'D14ProductReleaseManagement');

/// The set of the fixtures, after [edit] changed them.
SpecDocumentSet _set({
  void Function(SpecDocument sbp, SpecDocument prm)? edit,
  bool blueprint = true,
}) {
  final sbp = _sbp(), prm = _prm();
  edit?.call(sbp, prm);
  return SpecDocumentSet.fromFragments(_model, {
    if (blueprint) _sbpName: sbp,
    _prmName: prm,
  });
}

List<String> _codes(
  SpecDocumentSet set, {
  bool atGate = false,
  bool infos = false,
}) => [
  for (final f in releaseChecks(set, atGate: atGate))
    if (infos || !f.isInfo) f.code.name,
];

const _rel = 'PRM/release/content';
const _chi = 'PRM/CHI-ITEM-LST';
const _defect = '$_chi-2/defectDetail';
const _crit = 'SBP/requirements/FRE-REQU-LST-2/FACRIT-CRIT-LST-1';
const _delite = 'PRM/deliveryRecord/DELITE-ITEM-LST-1/content';

void main() {
  group('SpecRelease.read', () {
    test('reads every part of the PRM', () {
      final r = SpecRelease.read(_set())!;
      expect(r.prmName, _prmName);
      expect(r.blueprintName, _sbpName);
      expect(r.release.product, 'tom_uam');
      expect(r.release.version, '1.1.0');
      expect(r.release.kind, 'minor');
      expect(r.release.status, 'inWork');
      expect(r.release.base, '1.0.0');
      expect(r.release.plannedRelease, '2027-04-30');
      expect(r.release.takenIn.single.version, '1.0.1');
      expect(r.release.replays.single.version, '1.0.2');
      expect(r.label, 'tom_uam@1.1.0');

      expect(
        [for (final i in r.changeItems) i.id],
        [for (var n = 1; n <= 6; n++) 'CHI-ITEM-$n'],
      );
      final feature = r.item('CHI-ITEM-1')!;
      expect(feature.title, 'Tenant export');
      expect(feature.category, 'cFeature');
      expect(feature.requirements, ['FRE-REQU-1', 'SECRQ-REQU-1']);
      expect(feature.defect, isNull);
      final defect = r.item('CHI-ITEM-2')!.defect!;
      expect(defect.rootCause, 'f3SpecificationImplicit');
      expect(defect.regressionTests, ['UAM-412-1', 'UAM-412-2']);
      expect(
        [for (final e in defect.evidence) '${e.side}:${e.result}'],
        ['base:fail', 'release:pass'],
      );
      expect(defect.sameGapElsewhere.single.closedBy, 'CHI-ITEM-3');
      expect(r.item('CHI-ITEM-6')!.replaces, '1.0.2:CHI-ITEM-1');

      expect(r.providers.single.id, 'PRV-PROV-1');
      expect(r.providers.single.name, 'Tom Core');
      final sync = r.syncPoints.single;
      expect(sync.partnerProduct, 'PRV-PROV-1');
      expect(sync.sharedSections, ['SHSEC-SHAR-1']);

      final dep = r.dependencyChanges.single;
      expect(dep.id, 'DEP-1');
      expect(dep.address, 'PRM/dependencyChanges/content#DEP-1');
      expect(dep.provider, 'PRV-PROV-1');
      expect(dep.neededByFeatures, ['FPE-ITEM-1']);
      expect(dep.due, '2027-03-15');
      expect(dep.generated.single.status, 'completed');
      expect(r.dependencyChangesError, isNull);

      expect(r.impactSet, 'impact/impact_set.yaml');
      final dlr = r.deliveryRecord;
      expect(dlr.present, isTrue);
      expect(dlr.items.single.changeItem, 'CHI-ITEM-5');
      expect(dlr.items.single.conditions.values, everyElement(isTrue));
      expect(dlr.switchedOff.single.feature, 'FPE-ITEM-2');
      expect(dlr.featureStatus.single.status, 'InDevelopment');
    });

    test('a set without a PRM reads as null and checks nothing', () {
      final set = SpecDocumentSet.fromFragments(_model, {_sbpName: _sbp()});
      expect(SpecRelease.read(set), isNull);
      expect(releaseChecks(set), isEmpty);
    });

    test('a set with two PRM documents is refused', () {
      expect(
        () => SpecDocumentSet(_model, {'a.prm': _prm(), 'b.prm': _prm()}),
        throwsA(
          isA<SpecDocumentSetError>().having(
            (e) => e.refusal,
            'refusal',
            SpecDocumentSetRefusal.sameRoot,
          ),
        ),
      );
      expect(
        () => SpecDocumentSet.fromFragments(_model, {
          'a.prm': _prm(),
          'b.prm': _prm(),
        }),
        throwsA(
          isA<SpecDocumentSetError>().having(
            (e) => e.refusal,
            'refusal',
            SpecDocumentSetRefusal.overlap,
          ),
        ),
      );
    });
  });

  group('releaseChecks', () {
    test('the fixtures pass, before and at a gate', () {
      expect(releaseChecks(_set()), isEmpty);
      expect(releaseChecks(_set(), atGate: true), isEmpty);
    });

    test('1. prmReference: unresolved references', () {
      final codes = _codes(
        _set(
          edit: (_, p) => p
            ..setFormField('$_chi-1/content', 'features', 'FPE-ITEM-9')
            ..setFormField(_rel, 'base', '1.0'),
        ),
      );
      expect(codes, ['prmReference', 'prmReference']);
      expect(_codes(_set(edit: (_, p) => p.setFormField(_rel, 'base', ''))), [
        'prmReference',
      ]);
      final noBlueprint = releaseChecks(_set(blueprint: false));
      expect(
        noBlueprint
            .where((f) => f.code == SpecReleaseFindingCode.prmReference)
            .every((f) => f.isInfo),
        isTrue,
      );
    });

    test('2. prmCategory: the kind decides the categories', () {
      expect(
        _codes(_set(edit: (_, p) => p.setFormField(_rel, 'kind', 'patch'))),
        ['prmCategory', 'prmCategory'],
      );
      // An emergency takes D and F only when urgent: info, for a person.
      final emergency = releaseChecks(
        _set(edit: (_, p) => p.setFormField(_rel, 'kind', 'emergency')),
      );
      expect(
        [
          for (final f in emergency)
            if (f.isInfo) f.concerns,
        ],
        ['fDefect', 'dFix', 'dFix'],
      );
      expect(
        _codes(_set(edit: (_, p) => p.setFormField(_rel, 'kind', 'major'))),
        isEmpty,
      );
      expect(releaseCategoryCondition('minor', 'cFeature'), 'notBlocked');
      expect(releaseCategoryCondition('patch', 'bInternal'), isNull);
      expect(kReleaseCategoryTable['initial'], isEmpty);
    });

    test('3. prmBlockedFeature: a C feature waits for an unavailable '
        'dependency change', () {
      List<Map<String, Object?>> deps(String due, String status) => [
        {
          'id': 'DEP-1',
          'title': 'Tenant export API',
          'description': 'The export endpoint.',
          'status': 'in-progress',
          'due': due,
          'item_types': ['dependency-change'],
          'spec': {
            'provider': 'PRV-PROV-1',
            'form': 'candidate',
            'interface': 'SBP/EXTINT-ITEM-LST-1',
            'neededBy': {
              'features': ['FPE-ITEM-1'],
            },
            'generated': [
              {'todo': 'tom_core/cand_x', 'status': status},
            ],
          },
        },
      ];
      void dep(SpecDocument p, String due, String status) => p.setEmbedded(
        'PRM/dependencyChanges/content',
        deps(due, status),
        model: _model,
      );
      expect(
        _codes(_set(edit: (_, p) => dep(p, '2027-06-01', 'in-progress'))),
        ['prmBlockedFeature'],
      );
      expect(
        _codes(_set(edit: (_, p) => dep(p, '2027-04-30', 'in-progress'))),
        isEmpty,
      );
      expect(
        _codes(_set(edit: (_, p) => dep(p, '2027-06-01', 'completed'))),
        isEmpty,
      );
    });

    test('4. prmUnnamedChange / prmUnchangedItem: heading change ids', () {
      expect(
        _codes(
          _set(
            edit: (s, _) => s
              ..setChanges('SBP/FPE-ITEM-LST-1', ['CHI-ITEM-9'])
              ..setChanges('SBP/STAGE-STAG-LST-1', ['1.0.5:CHI-ITEM-1']),
          ),
        ),
        ['prmUnnamedChange', 'prmUnnamedChange'],
      );
      expect(
        _codes(
          _set(
            edit: (s, _) =>
                s.setChanges('SBP/requirements/FRE-REQU-LST-1', const []),
          ),
        ),
        ['prmUnchangedItem'],
      );
      // A defect of root cause F1 or F2 may change only code.
      expect(
        _codes(
          _set(
            edit: (s, p) {
              s.setChanges(_crit, const []);
              p.setFormField('$_defect/content', 'rootCause', 'f2TestWrong');
            },
          ),
        ),
        isEmpty,
      );
    });

    test('5. prmDefectDetail: info before a gate, a finding at one', () {
      void strip(SpecDocument _, SpecDocument p) =>
          p.setFormField('$_defect/content', 'escapeNote', '');
      final before = releaseChecks(_set(edit: strip));
      expect(before.single.code, SpecReleaseFindingCode.prmDefectDetail);
      expect(before.single.isInfo, isTrue);
      expect(before.single.field, 'escapeNote');
      final at = releaseChecks(_set(edit: strip), atGate: true);
      expect(at.single.isInfo, isFalse);
    });

    test('5. prmClarificationOrigin: an origin of this release names an F '
        'item', () {
      expect(
        _codes(
          _set(
            edit: (s, _) =>
                s.setFormField('$_crit/content', 'origin', '1.1.0:CHI-ITEM-3'),
          ),
        ),
        ['prmClarificationOrigin'],
      );
      expect(
        _codes(
          _set(
            edit: (s, _) =>
                s.setFormField('$_crit/content', 'origin', '1.0.9:CHI-ITEM-3'),
          ),
        ),
        isEmpty,
      );
    });

    test('7. prmDelivery: the five conditions and the change report', () {
      expect(
        _codes(
          _set(
            edit: (_, p) =>
                p.setFormField(_delite, 'documentationUpdated', 'false'),
          ),
        ),
        ['prmDelivery'],
      );
      expect(
        _codes(
          _set(edit: (_, p) => p.setFormField(_rel, 'status', 'released')),
        ),
        ['prmDelivery'],
      );
      expect(
        _codes(
          _set(
            edit: (_, p) => p
              ..setFormField(_rel, 'status', 'released')
              ..setFormField(
                'PRM/deliveryRecord/content',
                'changeReport',
                'change_report/r.md',
              ),
          ),
        ),
        isEmpty,
      );
    });

    test('the findings are sorted by code, then path', () {
      final findings = releaseChecks(
        _set(
          edit: (_, p) => p
            ..setFormField(_delite, 'released', 'false')
            ..setFormField(_rel, 'kind', 'patch')
            ..setFormField('$_chi-3/content', 'features', 'FPE-ITEM-9'),
        ),
      );
      expect(findings.map((f) => f.code.name), [
        'prmReference',
        'prmCategory',
        'prmCategory',
        'prmDelivery',
      ]);
    });
  });

  group('releaseLineFindings (check 6)', () {
    SpecRelease release(
      String name,
      String version, {
      String status = 'inWork',
      String kind = 'minor',
      String base = '1.0.0',
    }) {
      final p = _prm()
        ..setFormField(_rel, 'version', version)
        ..setFormField(_rel, 'status', status)
        ..setFormField(_rel, 'kind', kind)
        ..setFormField(_rel, 'base', base);
      return SpecRelease.read(
        SpecDocumentSet.fromFragments(_model, {name: p}),
      )!;
    }

    test('a version unique in the product, a released base, one release '
        'in work per line', () {
      final initial = release(
        'a',
        '1.0.0',
        status: 'released',
        kind: 'initial',
        base: '',
      );
      expect(
        releaseLineFindings([
          initial,
          release('b', '1.1.0'),
          release('c', '1.0.1', kind: 'emergency'),
        ]),
        isEmpty,
      );
      final findings = releaseLineFindings([
        initial,
        release('b', '1.1.0'),
        release('c', '1.1.0', status: 'planned'),
        release('d', '1.2.0', base: '1.1.0'),
        release('e', '1.0.2', kind: 'emergency', base: '1.0.9'),
      ]);
      expect(
        [for (final f in findings) '${f.document} ${f.code.name}'],
        ['c prmVersion', 'd prmBase', 'd prmLineInWork', 'e prmBase'],
      );
      expect(releaseLineOf(initial.release), '1.x');
    });
  });

  group('heading change ids (SOM §11.2, SOM §12.3 rule 6)', () {
    test('the store: read, cleared, snapshotted, restored, purged', () {
      final d = SpecDocument()
        ..setChanges('A/b', ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
      expect(d.changes('A/b'), ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
      expect(d.changes('A/c'), isNull);
      expect(d.hasValuesUnder('A'), isTrue);
      final json = d.toJson();
      expect(json['changes'], {
        'A/b': ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2'],
      });
      final copy = SpecDocument()..loadJson(jsonDecode(jsonEncode(json)));
      expect(copy.changes('A/b'), ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
      final state = d.captureState();
      d.setChanges('A/b', const []);
      expect(d.changes('A/b'), isNull);
      expect(d.isEmpty, isTrue);
      d.restoreState(state);
      expect(d.changes('A/b'), hasLength(2));
      d.removeValuesUnder('A');
      expect(d.changesPaths, isEmpty);
    });

    test('a list item move carries them; assembly carries them', () {
      final d = SpecDocument();
      final a = d.addListItem('SBP/FPE-ITEM-LST');
      d.addListItem('SBP/FPE-ITEM-LST');
      d.setFormField('$a/content', 'name', 'x');
      d.setChanges(a, ['CHI-ITEM-1']);
      d.moveListItem(_model, a, 1);
      expect(d.changes('SBP/FPE-ITEM-LST-2'), ['CHI-ITEM-1']);
      expect(d.changes('SBP/FPE-ITEM-LST-1'), isNull);

      final one = SpecDocument()
        ..setContent('SBP/content', 'x')
        ..setChanges('SBP', ['CHI-ITEM-1']);
      final two = SpecDocument()
        ..setContent('SBP/SCOPE', 'y')
        ..setChanges('SBP/SCOPE', ['CHI-ITEM-2']);
      final assembled = SpecDocument.assemble({'one': one, 'two': two});
      expect(assembled.ok, isTrue);
      expect(assembled.document!.changes('SBP'), ['CHI-ITEM-1']);
      expect(assembled.document!.changes('SBP/SCOPE'), ['CHI-ITEM-2']);
    });

    test('YAML → Markdown → YAML, byte for byte', () {
      final tree = buildSomMetaTree(_model, rootType: 'D00SolutionBlueprint');
      final d = _sbp()
        ..setChanges('SBP', ['CHI-ITEM-1'])
        ..setContent('SBP/SCOPE', 'Scope.')
        ..setChanges('SBP/SCOPE', ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4'])
        ..setChanges('SBP/requirements/FRE-REQU-LST', ['CHI-ITEM-1']);
      final yaml = SpecDocumentYaml.encode(document: d, tree: tree);
      expect(yaml, contains('    changes:\n      - CHI-ITEM-1\n'));
      expect(
        yaml,
        contains(
          '    SCOPE scopeNote:\n'
          '      changes:\n'
          '        - CHI-ITEM-2\n'
          '        - 1.0.1:CHI-ITEM-4\n'
          '      content: |2-\n',
        ),
      );
      final md = d.toMarkdown(_model, rootType: 'D00SolutionBlueprint');
      expect(md, contains('# <!--[SBP] changes="CHI-ITEM-1"-->'));
      expect(md, contains('<!--[FRE-REQU-1] changes="CHI-ITEM-1"-->'));
      final back = SpecDocument.fromMarkdown(md, _model);
      expect(back.result.rejections, isEmpty);
      expect(back.document.changes('SBP/SCOPE'), [
        'CHI-ITEM-2',
        '1.0.1:CHI-ITEM-4',
      ]);
      expect(
        SpecDocumentYaml.encode(document: back.document, tree: tree),
        yaml,
      );
      final decoded = SpecDocument.fromYaml(yaml, tree);
      expect(jsonEncode(decoded.toJson()), jsonEncode(d.toJson()));
    });

    test('the Markdown key reads every quoting, after codeSpec and units', () {
      expect(
        SpecDocumentMarkdown.changesOf(
          ' codeSpec="A" units="server" changes="CHI-ITEM-3,CHI-ITEM-7"',
        ),
        'CHI-ITEM-3,CHI-ITEM-7',
      );
      expect(
        SpecDocumentMarkdown.changesOf(" changes='CHI-ITEM-1'"),
        'CHI-ITEM-1',
      );
      expect(
        SpecDocumentMarkdown.changesOf(' changes=CHI-ITEM-2'),
        'CHI-ITEM-2',
      );
      expect(SpecDocumentMarkdown.changesOf(' codeSpec="changes=x"'), '');
    });

    test('a YAML scalar reads as the text of the list', () {
      final tree = buildSomMetaTree(_model, rootType: 'D00SolutionBlueprint');
      final d = SpecDocument.fromYaml(
        'version: 2\n'
        'document:\n'
        '  SBP D00SolutionBlueprint:\n'
        '    changes: CHI-ITEM-1,CHI-ITEM-2\n'
        '    content: x\n',
        tree,
      );
      expect(d.changes('SBP'), ['CHI-ITEM-1', 'CHI-ITEM-2']);
      expect(
        () => SpecDocument.fromYaml(
          'version: 2\n'
          'document:\n'
          '  SBP D00SolutionBlueprint:\n'
          '    changes: {a: b}\n',
          tree,
        ),
        throwsA(isA<SpecYamlFormatException>()),
      );
    });

    test('a model member named changes refuses to serialize them', () {
      final model = SpecModel.fromJson({
        'metaSchemaVersion': 1,
        'modelVersion': 1,
        'modelVersionLabel': 'guard-1.0',
        'generatedAt': '2026-12-08T08:00:00.000000Z',
        'classCount': 1,
        'rootCount': 1,
        'roots': [
          {'type': 'Guard', 'title': 'Guard', 'sectionId': 'GRD'},
        ],
        'classes': {
          'Guard': {
            'name': 'Guard',
            'sectionId': 'GRD',
            'annotations': [
              {
                'name': 'Document',
                'arguments': {'title': 'Guard'},
              },
            ],
            'fields': [
              {'name': 'changes', 'kind': 'content', 'contentType': 'text'},
            ],
          },
        },
      });
      final d = SpecDocument()
        ..setContent('GRD/changes', 'text')
        ..setChanges('GRD', ['CHI-ITEM-1']);
      expect(
        () => SpecDocumentYaml.encode(
          document: d,
          tree: buildSomMetaTree(model, rootType: 'Guard'),
        ),
        throwsA(isA<SpecYamlFormatException>()),
      );
    });

    test('changesMalformed: not a list of distinct change items', () {
      final d = _sbp()
        ..setChanges('SBP', ['CHI-ITEM-1', ''])
        ..setChanges('SBP/FPE-ITEM-LST-1', ['CI-3'])
        ..setChanges('SBP/FPE-ITEM-LST-2', ['CHI-ITEM-2', 'CHI-ITEM-2']);
      final errors = [
        for (final e in validateDocument(_model, d))
          if (e.code == SpecValidationCode.changesMalformed) e.path,
      ];
      expect(errors, ['SBP', 'SBP/FPE-ITEM-LST-1', 'SBP/FPE-ITEM-LST-2']);
      expect(changesProblem(['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']), isNull);
      expect(SpecChangeItemRef.parse('1.4.1:CHI-ITEM-2')!.version, '1.4.1');
      expect(SpecChangeItemRef.parse('CHI-ITEM-0'), isNull);
    });
  });
}
