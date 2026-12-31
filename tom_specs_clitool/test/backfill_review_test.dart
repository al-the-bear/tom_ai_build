/// The review `:spec-backfill` runs over what it carried into the Blueprint
/// (backfill_review.dart): the citation form of a self-reference rewritten,
/// the other mentions listed, the sections above the changed places listed
/// for rereading. Tom UAM's findings F6 and F14 (tom_specs
/// uamdep100_34_alßi-dep-32-change), on a fixture Blueprint.
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_specs_clitool/src/backfill_review.dart';

const _name = 'shop.sbp.tomspecs.yaml';

SpecBackfillResult _result(SpecDocument bp, List<SpecBackfillChange> changes) =>
    SpecBackfillResult(blueprint: bp, changes: changes, left: const []);

SpecBackfillChange _value(String path, {String? field}) =>
    SpecBackfillChange(pair: 'FR', kind: 'value', path: path, field: field);

void main() {
  test('BFR-1: the file names a citation of the Blueprint goes by', () {
    expect(documentFileNames(_name), [
      'shop.sbp.tomspecs.md',
      'shop.sbp.tomspecs.yaml',
      'shop.sbp.md',
    ]);
    expect(documentFileNames('shop.sbp.md').first, 'shop.sbp.tomspecs.md');
  });

  test('BFR-2: a citation by file loses its file element; the value is '
      'written, the count reported', () {
    final bp = SpecDocument()
      ..setContent(
        'SBP/requirements/FRE-LST-1/FRED/content',
        'From the goals (`shop.sbp.tomspecs.md`, *Business Goals*, '
            '`INSC > GOALS`) and the register (`shop.sbp.md`, `ACDP > ACRG`).',
      )
      ..setFormField(
        'SBP/requirements/FRE-LST-1/FRES',
        'source',
        'see (`shop.sbp.tomspecs.yaml`, `INSC > RO`)',
      );
    final review = reviewBackfill(
      _result(bp, [
        _value('SBP/requirements/FRE-LST-1/FRED/content'),
        _value('SBP/requirements/FRE-LST-1/FRES', field: 'source'),
      ]),
      _name,
    );
    expect(
      bp.content('SBP/requirements/FRE-LST-1/FRED/content'),
      'From the goals (*Business Goals*, `INSC > GOALS`) and the register '
      '(`ACDP > ACRG`).',
    );
    expect(
      bp.formField('SBP/requirements/FRE-LST-1/FRES', 'source'),
      'see (`INSC > RO`)',
    );
    expect([for (final r in review.rewritten) r.count], [2, 1]);
    expect(review.selfReferences, isEmpty);
  });

  test('BFR-3: every other mention of the Blueprint is listed, not changed '
      '(the prose word, a file outside a citation)', () {
    const prose = 'Blueprint: FRE-REQU-EXPORT (as the Blueprint states).';
    const bare = 'Taken from revision 0.16 (shop.sbp.tomspecs.md).';
    final bp = SpecDocument()
      ..setContent('SBP/requirements/FRE-LST-1/FRED/content', prose)
      ..setContent('SBP/requirements/FRE-LST-2/FRED/content', bare)
      ..setContent('SBP/requirements/FRE-LST-3/FRED/content', 'Plain text.');
    final review = reviewBackfill(
      _result(bp, [
        _value('SBP/requirements/FRE-LST-1/FRED/content'),
        _value('SBP/requirements/FRE-LST-2/FRED/content'),
        _value('SBP/requirements/FRE-LST-3/FRED/content'),
      ]),
      _name,
    );
    expect(bp.content('SBP/requirements/FRE-LST-1/FRED/content'), prose);
    expect(bp.content('SBP/requirements/FRE-LST-2/FRED/content'), bare);
    expect(
      [for (final m in review.selfReferences) (m.path, m.kind)],
      [
        ('SBP/requirements/FRE-LST-1/FRED/content', 'blueprint'),
        ('SBP/requirements/FRE-LST-2/FRED/content', 'fileName'),
      ],
    );
    expect(review.rewritten, isEmpty);
  });

  test('BFR-4: the values of an added element are reviewed too', () {
    final bp = SpecDocument()
      ..setContent(
        'SBP/requirements/FRE-LST-4/FRED/content',
        'per (`shop.sbp.tomspecs.md`, `INSC`)',
      );
    final review = reviewBackfill(
      _result(bp, [
        const SpecBackfillChange(
          pair: 'FR',
          kind: 'elementAdded',
          path: 'SBP/requirements/FRE-LST-4',
          newValue: 'FRE-REQU-NEW',
        ),
      ]),
      _name,
    );
    expect(
      bp.content('SBP/requirements/FRE-LST-4/FRED/content'),
      'per (`INSC`)',
    );
    expect(
      review.rewritten.single.path,
      'SBP/requirements/FRE-LST-4/FRED/content',
    );
  });

  test('BFR-5: the nearest section above a written place that holds its own '
      'text is listed once; one the run wrote itself is not', () {
    final bp = SpecDocument()
      ..setContent('SBP/model/content', 'How this model is organized: ...')
      ..setContent('SBP/model/entities/ENT-LST-1/ENTD/content', 'Tenant.')
      ..setContent('SBP/model/entities/ENT-LST-2/ENTD/content', 'User.')
      ..setContent('SBP/scope/content', 'In scope: the export.')
      ..setContent('SBP/scope/items/content', 'Export, import.');
    final review = reviewBackfill(
      _result(bp, [
        _value('SBP/model/entities/ENT-LST-1/ENTD/content'),
        _value('SBP/model/entities/ENT-LST-2/ENTD/content'),
        // The run wrote the scope's own text: it needs no rereading.
        _value('SBP/scope/items/content'),
        _value('SBP/scope/content'),
        const SpecBackfillChange(
          pair: '',
          kind: 'revision',
          path: 'SBP/RVENT-REVS-LST-2',
        ),
      ]),
      _name,
    );
    expect(review.reread, ['SBP/model']);
    expect(review.toJson()['reread'], ['SBP/model']);
  });
}
