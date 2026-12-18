import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The Phase-4 extract generator (`codespecs_mapping.md` §1.1.1).
///
/// The four cases the surface exists to get right are the four this file is
/// organised around: a section routed to several areas appears in all of them,
/// a `@FollowUpKind` subtree appears in none, an unrouted section is a hard
/// error, and every scalar emitted occurs character-for-character in its source.
void main() {
  group('CodeSpecsExtractor', () {
    test('routes a multi-area section into every area it names', () {
      final extracts = _extractor().extractAll();
      final byCode = {for (final e in extracts) e.area.code: e};

      // `Order` carries @CodeSpecKind([form, viewState]) — the same value must
      // appear whole in both extracts, undeduplicated.
      final inForm = byCode['CE-FM']!.entries.where((e) => e.path == 'ORD/TTL');
      final inView = byCode['CE-ST']!.entries.where((e) => e.path == 'ORD/TTL');
      expect(inForm, hasLength(1));
      expect(inView, hasLength(1));
      expect(inForm.single.value, 'Place an order');
      expect(inView.single.value, 'Place an order');
      expect(inForm.single.routedBy, 'CodeSpecPart.form');
      expect(inView.single.routedBy, 'CodeSpecPart.viewState');
    });

    test('emits one extract per active area, empty ones included', () {
      final extracts = _extractor().extractAll();
      expect(extracts.map((e) => e.area.code), [
        'CE-FM',
        'CE-ST',
        'CE-TX',
        'CE-ER',
      ]);
      // CE-ER is in the catalogue but nothing in this document routes to it.
      // An area with no content still gets an extract: "no requirement stated"
      // is a finding the authoring agent must see, not a missing file.
      expect(extracts.last.entries, isEmpty);
    });

    test('excludes the whole subtree under a @FollowUpKind root', () {
      final extractor = _extractor();
      final everyValue = [
        for (final x in extractor.extractAll())
          ...x.entries.map((e) => e.value),
      ];
      // `Handover` is populated, and populated with text distinctive enough
      // that its absence cannot be an accident of an empty section.
      expect(everyValue, isNot(contains('Train the counter staff')));
      expect(everyValue, isNot(contains('operations')));

      final handover = extractor.routings().firstWhere(
        (r) => r.className == 'Handover',
      );
      expect(handover.verdict, CodeSpecsRoutingVerdict.feedsProcess);
      expect(handover.values, ['trn']);
    });

    test('lets a field-level @CodeSpecKind override its class', () {
      final byCode = {
        for (final e in _extractor().extractAll()) e.area.code: e,
      };
      // Order routes to form+viewState, but Order.helpText routes to text only.
      final text = byCode['CE-TX']!.entries.where((e) => e.path == 'ORD/HLP');
      expect(text, hasLength(1));
      expect(text.single.routedAt, 'Order.helpText');
      expect(
        byCode['CE-FM']!.entries.where((e) => e.path == 'ORD/HLP'),
        isEmpty,
      );
    });

    test(
      'descends through a @NoArtifact container but emits none of its own',
      () {
        final byCode = {
          for (final e in _extractor().extractAll()) e.area.code: e,
        };
        // `Registry` is @NoArtifact(container): its own summary is not emitted…
        expect([
          for (final x in byCode.values) ...x.entries.map((e) => e.path),
        ], isNot(contains('ORD/REG/SUM')));
        // …but the routed `Entry` below it is.
        expect(
          byCode['CE-FM']!.entries.map((e) => e.path),
          contains(startsWith('ORD/REG/ENT-')),
        );
      },
    );

    test('throws on a section carrying none of the three verdicts', () {
      final extractor = CodeSpecsExtractor(
        model: _model(unroutedRegistry: true),
        document: _document(),
        catalog: _catalog(),
      );
      expect(
        () => extractor.extractAll(),
        throwsA(
          isA<CodeSpecsExtractError>()
              .having((e) => e.className, 'className', 'Registry')
              .having((e) => e.message, 'message', contains('ROUTE-TOTAL')),
        ),
      );
      // The non-throwing diagnostic reports the same node instead.
      expect(
        extractor.routings().map((r) => r.verdict),
        contains(CodeSpecsRoutingVerdict.unrouted),
      );
    });

    test('carries resolvable provenance on every entry', () {
      final model = _model();
      final reflection = SpecReflection(model);
      for (final extract in _extractor().extractAll()) {
        for (final entry in extract.entries) {
          final cls = model.classNamed(entry.className);
          expect(cls, isNotNull, reason: '${entry.path}: unknown class');
          expect(
            cls!.fieldNamed(entry.fieldName),
            isNotNull,
            reason: '${entry.path}: unknown field ${entry.fieldName}',
          );
          expect(
            reflection.resolve(entry.path),
            isNotNull,
            reason: '${entry.path}: unresolvable path',
          );
          expect(entry.routedAt, isNotEmpty);
          expect(entry.routedBy, startsWith('CodeSpecPart.'));
        }
      }
    });

    test('every emitted value occurs verbatim in the source document', () {
      // The guard the contract rests on: the generator may copy and index, it
      // may not compose. Checking that each value *is* a value the document
      // stores — not merely a substring of one — is what makes "verbatim"
      // mean verbatim rather than "derived from".
      final document = _document();
      final json = document.toJson();
      final stored = <String>{
        ...(json['content'] as Map).values.cast<String>(),
        for (final section in (json['forms'] as Map).values)
          ...(section as Map).values.cast<String>(),
      };
      expect(stored, isNotEmpty);
      for (final extract in _extractor().extractAll()) {
        for (final entry in extract.entries) {
          expect(
            stored,
            contains(entry.value),
            reason: '${entry.path} was not copied from the document',
          );
        }
      }
    });

    test("carries the enclosing section instance's stored headline", () {
      // F10: a derived holder (a CE-LO layout class, a list-item form) needs a
      // name, and the sectionId fallback (`Scr01Sec1Layout`) is a codename.
      // The headline is source text, so C1 permits copying it — the entry
      // carries the headline of the *enclosing section instance*, which is
      // what names the holder its values feed.
      final document = _document();
      document.setHeadline('ORD', 'Coffee ordering');
      final entryPath = document.listItems('ORD/REG/ENT').single;
      document.setHeadline(entryPath, 'Standing order entry');
      final extractor = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      );
      final byPath = {
        for (final x in extractor.extractAll())
          for (final e in x.entries) e.path: e,
      };
      expect(byPath['ORD/TTL']!.headline, 'Coffee ordering');
      expect(byPath['$entryPath/LBL']!.headline, 'Standing order entry');
    });

    test("falls back to the class's @Headline default, else null", () {
      // Render precedence for the copy is the model's own (YRD3 > YRD4):
      // stored instance headline first, the `@Headline(text)` type default
      // second, and null when neither exists — never a name derivation, which
      // is exactly the composition C1 forbids.
      final extractor = CodeSpecsExtractor(
        model: _model(entryHeadline: 'Register entry'),
        document: _document(),
        catalog: _catalog(),
      );
      final entries = [for (final x in extractor.extractAll()) ...x.entries];
      final itemEntry = entries.firstWhere((e) => e.path.endsWith('/LBL'));
      expect(itemEntry.headline, 'Register entry');
      // No stored headline and no @Headline on Order: null, not a derivation.
      final rootEntry = entries.firstWhere((e) => e.path == 'ORD/TTL');
      expect(rootEntry.headline, isNull);
    });

    test('a stored headline wins over the @Headline type default', () {
      final document = _document();
      final entryPath = document.listItems('ORD/REG/ENT').single;
      document.setHeadline(entryPath, 'Weekly standing order');
      final extractor = CodeSpecsExtractor(
        model: _model(entryHeadline: 'Register entry'),
        document: document,
        catalog: _catalog(),
      );
      final itemEntry = [
        for (final x in extractor.extractAll()) ...x.entries,
      ].firstWhere((e) => e.path.endsWith('/LBL'));
      expect(itemEntry.headline, 'Weekly standing order');
    });

    test('carries the nearest stored units, own or inherited (SOM §11.2)', () {
      final document = _document();
      final entryPath = document.listItems('ORD/REG/ENT').single;
      document
        ..setUnits('ORD', 'app_client')
        ..setUnits('ORD/REG', 'app_server, app_shared')
        ..setUnits('ORD/HLP', 'app_shared');
      final extractor = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      );
      final byPath = {
        for (final x in extractor.extractAll())
          for (final e in x.entries) e.path: e,
      };
      // Inherited from the root.
      expect(byPath['ORD/TTL']!.units, ['app_client']);
      // The entry's own path wins over every ancestor.
      expect(byPath['ORD/HLP']!.units, ['app_shared']);
      // Through the list item from the nearest ancestor (`REG`, which routes
      // nothing itself), split at its commas and trimmed.
      expect(byPath['$entryPath/LBL']!.units, ['app_server', 'app_shared']);
    });

    test('an entry without units on its way carries none', () {
      final entries = [for (final x in _extractor().extractAll()) ...x.entries];
      expect(entries, isNotEmpty);
      expect(entries.every((e) => e.units.isEmpty), isTrue);
    });

    test('writes units only where set, and reads them back', () {
      final document = _document()
        ..setUnits('ORD/TTL', 'app_client,app_server');
      final extract = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractAll().firstWhere((x) => x.area.code == 'CE-FM');
      final yaml = extract.toYaml();
      expect(
        yaml,
        contains(
          '      routingNote: "the order capture screen"\n'
          '      units: ["app_client", "app_server"]\n'
          '      value: "Place an order"\n',
        ),
      );
      expect('units:'.allMatches(yaml), hasLength(1));
      expect(
        extract.toMarkdown(),
        contains(
          '- routed by: `CodeSpecPart.form` declared on `Order`\n'
          '- units: `app_client`, `app_server`\n',
        ),
      );
      final back = parseCodeSpecsExtractYaml(yaml);
      expect(back.entries.firstWhere((e) => e.path == 'ORD/TTL').units, [
        'app_client',
        'app_server',
      ]);
      expect(
        back.entries
            .where((e) => e.path != 'ORD/TTL')
            .every((e) => e.units.isEmpty),
        isTrue,
      );
      expect(back.toYaml(), yaml);
    });

    test("carries the enclosing list-item instance's stored section id", () {
      // The instance id is the document's stored `<!--[…]-->` id (AA1), so
      // C1 permits copying it. It names *which* instance of a repeated
      // section an entry came from — the trace the coarse token vocabulary
      // (`codespecs_derivation_contract.md` §2.5) cannot carry.
      final document = _document();
      final entryPath = document.listItems('ORD/REG/ENT').single;
      document.setItemSectionId(entryPath, 'ENT-SPEC');
      final extractor = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      );
      final byPath = {
        for (final x in extractor.extractAll())
          for (final e in x.entries) e.path: e,
      };
      // Beneath the id-carrying item: the stored id, copied.
      expect(byPath['$entryPath/LBL']!.instanceId, 'ENT-SPEC');
      // Outside any list item: null — the fixed sections' ids are static,
      // already in the path, and the document stores no instance id for them.
      expect(byPath['ORD/TTL']!.instanceId, isNull);
    });

    test('an id-less list item yields null, never the positional default', () {
      // The render-time default (`ENT-1`) is derived at serialization time,
      // never stored — composing it here would be the derivation C1 forbids.
      final byPath = {
        for (final x in _extractor().extractAll())
          for (final e in x.entries) e.path: e,
      };
      final itemEntry = byPath.entries
          .firstWhere((e) => e.key.endsWith('/LBL'))
          .value;
      expect(itemEntry.instanceId, isNull);
    });

    test("a scalar list item carries its own stored id", () {
      // A scalar item is itself an instance of its list: its own stored id is
      // the most precise enclosing-instance id its entry can carry.
      final document = _document();
      final t1 = document.addListItem('ORD/TAG', sectionId: 'TAG-URGENT');
      document.setContent(t1, 'urgent');
      final t2 = document.addListItem('ORD/TAG');
      document.setContent(t2, 'plain');
      final extractor = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      );
      final byPath = {
        for (final x in extractor.extractAll())
          for (final e in x.entries) e.path: e,
      };
      expect(byPath[t1]!.instanceId, 'TAG-URGENT');
      expect(byPath[t2]!.instanceId, isNull);
    });

    test('derives citable areas transitively from the slice graph', () {
      final catalog = _catalog();
      // CE-FM sits in slice 2, which cites slice 1 — so it reaches both areas
      // that live there, and the result is in catalogue order rather than
      // discovery order.
      expect(catalog.citableAreaCodes(catalog.byCode('CE-FM')!), [
        'CE-TX',
        'CE-ER',
      ]);
      // CE-ST is slice 5, which cites 2 and so reaches 1 transitively.
      expect(catalog.citableAreaCodes(catalog.byCode('CE-ST')!), [
        'CE-FM',
        'CE-TX',
        'CE-ER',
      ]);
      // Slice 1 cites no other slice, so CE-TX reaches only its own slice —
      // within-slice citation is legal, hence its slice-mate but nothing above.
      expect(catalog.citableAreaCodes(catalog.byCode('CE-TX')!), ['CE-ER']);
    });
  });

  group('CodeSpecsExtractor root scoping', () {
    // A Phase-4 run extracts from *one* specification document, so the walk has
    // exactly one root. Walking every `@Document` root unions fourteen
    // unrelated path spaces; naming a projection root that the document never
    // populates yields every area empty and says nothing. Both are reachable
    // only by getting the root wrong, so the root is resolved once, in the
    // constructor, and both accessors share it.

    test('walks the resolved root only, never the union of every root', () {
      final document = _document();
      document.setContent('LDG/NTE', 'Ledger note');
      final extractor = CodeSpecsExtractor(
        model: _twoRootModel(),
        document: document,
        catalog: _catalog(),
        rootType: 'Order',
      );
      final paths = [
        for (final x in extractor.extractAll()) ...x.entries.map((e) => e.path),
      ];
      expect(paths, isNot(contains('LDG/NTE')));
      expect(paths, contains('ORD/TTL'));
      expect(
        extractor.routings().map((r) => r.className),
        isNot(contains('Ledger')),
      );
    });

    test('reports the resolved root as the extract document root', () {
      final document = SpecDocument()..setContent('LDG/NTE', 'Ledger note');
      final extractor = CodeSpecsExtractor(
        model: _twoRootModel(),
        document: document,
        catalog: _catalog(),
      );
      expect(extractor.root.type, 'Ledger');
      expect(extractor.extractAll().first.documentRoot, 'LDG');
      expect(
        extractor.extractFor('CE-TX')!.entries.single.value,
        'Ledger note',
      );
    });

    test('defaults to the one populated root when none is named', () {
      final extractor = CodeSpecsExtractor(
        model: _twoRootModel(),
        document: _document(),
        catalog: _catalog(),
      );
      expect(extractor.root.type, 'Order');
    });

    test('accepts the root section id as well as its type name', () {
      final extractor = CodeSpecsExtractor(
        model: _twoRootModel(),
        document: _document(),
        catalog: _catalog(),
        rootType: 'ORD',
      );
      expect(extractor.root.type, 'Order');
    });

    test('rejects a named root the document never populates', () {
      // The `D13CodeSpecsProjection` failure: its path space is `CGP/…` while
      // the document's values sit under `SBP/…`, so every area comes out empty
      // and nothing complains. Here it complains.
      expect(
        () => CodeSpecsExtractor(
          model: _twoRootModel(),
          document: _document(),
          catalog: _catalog(),
          rootType: 'Ledger',
        ),
        throwsA(
          isA<CodeSpecsExtractError>()
              .having((e) => e.className, 'className', 'Ledger')
              .having((e) => e.path, 'path', 'LDG')
              .having((e) => e.message, 'message', contains('holds no value'))
              .having((e) => e.message, 'message', contains('Order')),
        ),
      );
    });

    test('rejects an ambiguous document, naming the roots it found', () {
      final document = _document()..setContent('LDG/NTE', 'Ledger note');
      expect(
        () => CodeSpecsExtractor(
          model: _twoRootModel(),
          document: document,
          catalog: _catalog(),
        ),
        throwsA(
          isA<CodeSpecsExtractError>()
              .having((e) => e.message, 'message', contains('Order, Ledger'))
              .having((e) => e.message, 'message', contains('rootType')),
        ),
      );
    });

    test('rejects a root type the model does not have', () {
      expect(
        () => CodeSpecsExtractor(
          model: _twoRootModel(),
          document: _document(),
          catalog: _catalog(),
          rootType: 'Nope',
        ),
        throwsA(
          isA<CodeSpecsExtractError>()
              .having((e) => e.message, 'message', contains('no document root'))
              .having((e) => e.message, 'message', contains('Order, Ledger')),
        ),
      );
    });

    test('resolves the single root of an unpopulated single-root model', () {
      // The walk is a property of the *model*, not of what happens to be
      // filled in: an empty document must still reach ROUTE-TOTAL rather than
      // failing earlier on root resolution.
      final extractor = CodeSpecsExtractor(
        model: _model(unroutedRegistry: true),
        document: SpecDocument(),
        catalog: _catalog(),
      );
      expect(extractor.root.type, 'Order');
      expect(
        () => extractor.extractAll(),
        throwsA(
          isA<CodeSpecsExtractError>().having(
            (e) => e.message,
            'message',
            contains('ROUTE-TOTAL'),
          ),
        ),
      );
    });

    test('rejects an unpopulated multi-root document', () {
      expect(
        () => CodeSpecsExtractor(
          model: _twoRootModel(),
          document: SpecDocument(),
          catalog: _catalog(),
        ),
        throwsA(
          isA<CodeSpecsExtractError>().having(
            (e) => e.message,
            'message',
            contains('no populated root'),
          ),
        ),
      );
    });
  });

  group('CodeSpecsExtract emission', () {
    test('YAML carries the area context and every entry', () {
      final yaml = _extractor().extractFor('CE-FM')!.toYaml();
      expect(yaml, contains('formatVersion: $kCodeSpecsExtractFormat'));
      expect(yaml, contains('code: "CE-FM"'));
      expect(yaml, contains('part: "CodeSpecPart.form"'));
      expect(yaml, contains('citableParts: ["CE-TX", "CE-ER"]'));
      expect(yaml, contains('value: "Place an order"'));
      expect(yaml, contains('routedAt: "Order"'));
      // The headline slot is always emitted, null when no source text exists.
      expect(yaml, contains('headline: null'));
      // Likewise the instanceId slot: fixed position, null when no enclosing
      // instance stores an id.
      expect(yaml, contains('instanceId: null'));
    });

    test('YAML and Markdown carry an instanceId when the instance has one', () {
      final document = _document();
      final entryPath = document.listItems('ORD/REG/ENT').single;
      document.setItemSectionId(entryPath, 'ENT-SPEC');
      final extract = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractFor('CE-FM')!;
      expect(extract.toYaml(), contains('instanceId: "ENT-SPEC"'));
      expect(extract.toMarkdown(), contains('- instanceId: `ENT-SPEC`'));
    });

    test('the Markdown view is lint-clean: a compact table, one newline at '
        'the end, `<` outside code spans escaped', () {
      final document = _document();
      document.setHeadline('ORD', 'Orders for <app> in `<app>_shared`');
      final md = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractFor('CE-FM')!.toMarkdown();
      expect(md, contains('| | |\n| --- | --- |\n'));
      expect(md, endsWith('```\n'));
      expect(md, isNot(endsWith('\n\n')));
      expect(md, contains(r'- headline: Orders for \<app> in `<app>_shared`'));
    });

    test('YAML and Markdown carry a headline when the instance has one', () {
      final document = _document();
      document.setHeadline('ORD', 'Coffee "to go" ordering');
      final extract = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractFor('CE-FM')!;
      expect(
        extract.toYaml(),
        contains(r'headline: "Coffee \"to go\" ordering"'),
      );
      expect(
        extract.toMarkdown(),
        contains('- headline: Coffee "to go" ordering'),
      );
    });

    test('YAML escapes a value that would otherwise break the document', () {
      final document = _document();
      document.setContent('ORD/TTL', 'a "quoted"\nline\\end');
      final extract = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractFor('CE-FM')!;
      expect(extract.toYaml(), contains(r'value: "a \"quoted\"\nline\\end"'));
    });

    test('Markdown fences a value containing its own fence', () {
      final document = _document();
      document.setContent('ORD/TTL', 'see ```dart\nx();\n``` above');
      final extract = CodeSpecsExtractor(
        model: _model(),
        document: document,
        catalog: _catalog(),
      ).extractFor('CE-FM')!;
      final md = extract.toMarkdown();
      expect(md, contains('```` text'));
      expect(md, contains('see ```dart'));
    });

    test('Markdown says so when an area has no content', () {
      final md = _extractor().extractFor('CE-ER')!.toMarkdown();
      expect(md, contains('## Entries (0)'));
      expect(md, contains('No section of this document is routed to'));
    });

    test('names the file after the area code', () {
      expect(_extractor().extractFor('CE-FM')!.fileStem, 'CE-FM.extract');
    });
  });

  group('the area catalogue reports a bad row locatably', () {
    // The catalogue is hand-authored input shared by all nine runtimes, and
    // this file's posture everywhere else is to fail loudly AND locatably.
    // These reads used to be bare casts — `(j['number'] as num)`,
    // `j['code'] as String` — so a typo produced an opaque TypeError naming
    // no row, leaving the author to find it by bisection.

    test('a slice missing its number names the slice', () {
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'slices': [
            {'title': 'Data and enums', 'project': 'shared'},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('"number"'), contains('Data and enums')),
          ),
        ),
      );
    });

    test('a non-numeric number is distinguished from a missing one', () {
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'slices': [
            {'number': '1', 'title': 'Data and enums'},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('Data and enums'), contains('String')),
          ),
        ),
      );
    });

    test('an area missing its code falls back to naming it by part', () {
      // The label is computed BEFORE the required-key checks precisely so a
      // row missing the key that would normally identify it is still named.
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'areas': [
            {'part': 'serverApi', 'canonicalId': 'ServerApi'},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('"code"'), contains('serverApi')),
          ),
        ),
      );
    });

    test('an area missing its part names it by code', () {
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'areas': [
            {'code': 'CE-API'},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('"part"'), contains('CE-API')),
          ),
        ),
      );
    });

    test('a row with nothing to name it by lists its keys', () {
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'areas': [
            {'active': true},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('[active]'),
          ),
        ),
      );
    });

    test('a non-numeric entry in an int list names the list and the row', () {
      expect(
        () => CodeSpecsAreaCatalog.fromJson({
          'areas': [
            {
              'code': 'CE-API',
              'part': 'serverApi',
              'slices': [3, 'four'],
            },
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('"slices"'), contains('CE-API'), contains('four')),
          ),
        ),
      );
    });

    test('a well-formed catalogue still loads unchanged', () {
      final cat = CodeSpecsAreaCatalog.fromJson({
        'source': 'codespecs_mapping.md §4.1',
        'slices': [
          {'number': 1, 'title': 'Data and enums', 'project': 'shared'},
        ],
        'areas': [
          {
            'code': 'CE-API',
            'canonicalId': 'ServerApi',
            'part': 'serverApi',
            'slices': [3],
            'authoringSteps': [2],
          },
        ],
      });
      expect(cat.slices.single.number, 1);
      expect(cat.areas.single.code, 'CE-API');
      expect(cat.areas.single.kindValue, 'CodeSpecPart.serverApi');
      expect(cat.areas.single.active, isTrue);
    });
  });
}

// --- fixture ----------------------------------------------------------------

CodeSpecsExtractor _extractor() => CodeSpecsExtractor(
  model: _model(),
  document: _document(),
  catalog: _catalog(),
);

SpecAnnotation _kind(List<String> kinds, {String? note}) => SpecAnnotation(
  name: 'CodeSpecKind',
  arguments: {
    'kinds': [for (final k in kinds) 'CodeSpecPart.$k'],
    if (note != null) 'note': note,
  },
);

/// A four-class model: a routed root, a follow-up subtree, a container and a
/// routed list element.
SpecModel _model({
  bool unroutedRegistry = false,
  String? entryHeadline,
}) => SpecModel(
  roots: [SpecRoot(type: 'Order', title: 'Order', sectionId: 'ORD')],
  classes: {
    'Order': SpecClass(
      name: 'Order',
      sectionId: 'ORD',
      annotations: [
        const SpecAnnotation(name: 'Document', arguments: {'title': 'Order'}),
        _kind(['form', 'viewState'], note: 'the order capture screen'),
      ],
      fields: [
        SpecField(name: 'title', kind: SpecFieldKind.content, sectionId: 'TTL'),
        SpecField(
          name: 'helpText',
          kind: SpecFieldKind.content,
          sectionId: 'HLP',
          annotations: [
            _kind(['text']),
          ],
        ),
        SpecField(
          name: 'shape',
          kind: SpecFieldKind.form,
          sectionId: 'SHP',
          formFields: [
            FormFieldSpec(name: 'width', label: 'Width', type: 'String'),
            FormFieldSpec(name: 'height', label: 'Height', type: 'String'),
          ],
        ),
        SpecField(
          name: 'tags',
          kind: SpecFieldKind.list,
          sectionId: 'TAG',
          elementType: 'String',
        ),
        SpecField(
          name: 'registry',
          kind: SpecFieldKind.complex,
          sectionId: 'REG',
          type: 'Registry',
        ),
        SpecField(
          name: 'handover',
          kind: SpecFieldKind.complex,
          sectionId: 'HND',
          type: 'Handover',
        ),
      ],
    ),
    'Registry': SpecClass(
      name: 'Registry',
      sectionId: 'REG',
      annotations: unroutedRegistry
          ? const []
          : [
              const SpecAnnotation(
                name: 'NoArtifact',
                arguments: {'reason': 'NoArtifactReason.container'},
              ),
            ],
      fields: [
        SpecField(
          name: 'summary',
          kind: SpecFieldKind.content,
          sectionId: 'SUM',
        ),
        SpecField(
          name: 'entries',
          kind: SpecFieldKind.list,
          sectionId: 'ENT',
          elementType: 'Entry',
          elementIsComplex: true,
        ),
      ],
    ),
    'Entry': SpecClass(
      name: 'Entry',
      sectionId: 'ENT',
      headline: entryHeadline,
      annotations: [
        _kind(['form']),
      ],
      fields: [
        SpecField(name: 'label', kind: SpecFieldKind.content, sectionId: 'LBL'),
      ],
    ),
    'Handover': SpecClass(
      name: 'Handover',
      sectionId: 'HND',
      annotations: [
        const SpecAnnotation(
          name: 'FollowUpKind',
          arguments: {
            'processes': ['FollowUpProcess.trn'],
            'note': 'delivered as counter training, not as code',
          },
        ),
      ],
      fields: [
        SpecField(name: 'plan', kind: SpecFieldKind.content, sectionId: 'PLN'),
        SpecField(name: 'owner', kind: SpecFieldKind.content, sectionId: 'OWN'),
      ],
    ),
  },
);

/// [_model] plus a second `@Document` root, so "which root does the walk
/// start from" has an answer that can be wrong.
SpecModel _twoRootModel() => SpecModel(
  roots: [
    SpecRoot(type: 'Order', title: 'Order', sectionId: 'ORD'),
    SpecRoot(type: 'Ledger', title: 'Ledger', sectionId: 'LDG'),
  ],
  classes: {
    ..._model().classes,
    'Ledger': SpecClass(
      name: 'Ledger',
      sectionId: 'LDG',
      annotations: [
        const SpecAnnotation(name: 'Document', arguments: {'title': 'Ledger'}),
        _kind(['text']),
      ],
      fields: [
        SpecField(name: 'note', kind: SpecFieldKind.content, sectionId: 'NTE'),
      ],
    ),
  },
);

SpecDocument _document() {
  final d = SpecDocument();
  d.setContent('ORD/TTL', 'Place an order');
  d.setContent('ORD/HLP', 'Pick a size, then confirm.');
  d.setFormField('ORD/SHP', 'width', '640');
  d.setFormField('ORD/SHP', 'height', '480');
  d.setContent('ORD/REG/SUM', 'Every order kind we know about.');
  final entry = d.addListItem('ORD/REG/ENT');
  d.setContent('$entry/LBL', 'Standing order');
  // Populated on purpose: its absence from every extract is the assertion.
  d.setContent('ORD/HND/PLN', 'Train the counter staff');
  d.setContent('ORD/HND/OWN', 'operations');
  return d;
}

/// Four areas over three slices, so `citableAreaCodes` has a graph to walk.
///
/// The `CE-*` codes, canonical ids and kind values are the real registry keys
/// (they are permanent, so inventing one here would put a key in circulation
/// that means nothing); the slice numbers and authoring steps are a cut-down
/// synthetic graph, not `codespecs_mapping.md` §4.4.3's.
CodeSpecsAreaCatalog _catalog() => const CodeSpecsAreaCatalog(
  source: 'codespecs_mapping.md §4.1 (test fixture)',
  slices: [
    CodeSpecsSlice(
      number: 1,
      title: 'Shared const catalogues',
      project: 'shared',
    ),
    CodeSpecsSlice(
      number: 2,
      title: 'Shared contract',
      project: 'shared',
      cites: [1],
    ),
    CodeSpecsSlice(
      number: 5,
      title: 'Client interaction core',
      project: 'client',
      cites: [2],
    ),
  ],
  areas: [
    CodeSpecsArea(
      code: 'CE-FM',
      canonicalId: 'Form',
      part: 'form',
      annotations: ['@CsForm'],
      builtOn: 'TomForm',
      attributeSurface: 'codespecs_mapping.md §5.7.2',
      slices: [2],
      authoringSteps: [4],
    ),
    CodeSpecsArea(
      code: 'CE-ST',
      canonicalId: 'ViewState',
      part: 'viewState',
      annotations: ['@CsViewModel'],
      builtOn: 'TomObservable',
      attributeSurface: 'codespecs_mapping.md §5.4',
      slices: [5],
      authoringSteps: [21],
    ),
    CodeSpecsArea(
      code: 'CE-TX',
      canonicalId: 'Text',
      part: 'text',
      annotations: ['@CsText'],
      builtOn: 'TomText',
      attributeSurface: 'codespecs_mapping.md §5.21',
      slices: [1],
      authoringSteps: [1],
    ),
    CodeSpecsArea(
      code: 'CE-ER',
      canonicalId: 'ErrorResult',
      part: 'errorResult',
      annotations: ['@CsError'],
      builtOn: '<app>_codespec_shared Result',
      attributeSurface: 'codespecs_mapping.md §7',
      slices: [1],
      authoringSteps: [2],
    ),
  ],
);
