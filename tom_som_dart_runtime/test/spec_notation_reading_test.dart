import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

void main() {
  group('notationKindReadings', () {
    test('covers every registered kind', () {
      expect(
        notationKindReadings.keys.toSet(),
        equals(registeredNotationKinds),
      );
    });

    test('a kind offers its default first', () {
      const modes = NotationReadingModes();
      expect(
        modes.modeOf('provenance', span: false),
        NotationReadingMode.collapsed,
      );
      expect(modes.modeOf('trace', span: true), NotationReadingMode.marker);
      expect(modes.modeOf('refs', span: false), NotationReadingMode.compact);
      expect(modes.modeOf('linked', span: true), NotationReadingMode.shown);
      expect(modes.modeOf('derived', span: false), NotationReadingMode.shown);
      expect(
        modes.modeOf('rejected', span: false),
        NotationReadingMode.collapsed,
      );
    });
  });

  group('NotationReadingModes.modeOf', () {
    test('an unknown or missing kind is shown', () {
      const modes = NotationReadingModes();
      expect(modes.modeOf('sidebar', span: true), NotationReadingMode.shown);
      expect(modes.modeOf(null, span: false), NotationReadingMode.shown);
    });

    test('a chosen mode the kind offers is taken', () {
      final modes = const NotationReadingModes().withChoice(
        'aside',
        span: NotationReadingMode.dimmed,
      );
      expect(modes.modeOf('aside', span: true), NotationReadingMode.dimmed);
      expect(modes.modeOf('aside', span: false), NotationReadingMode.collapsed);
    });

    test('a chosen mode the kind does not offer falls back to the default', () {
      final modes = const NotationReadingModes().withChoice(
        'refs',
        block: NotationReadingMode.collapsed,
      );
      expect(modes.modeOf('refs', span: false), NotationReadingMode.compact);
    });

    test('show all takes every kind to its fullest mode', () {
      final modes = const NotationReadingModes()
          .withChoice('trace', span: NotationReadingMode.dimmed)
          .withShowAll(true);
      expect(modes.modeOf('trace', span: true), NotationReadingMode.shown);
      expect(
        modes.modeOf('provenance', span: false),
        NotationReadingMode.shown,
      );
      expect(modes.modeOf('records', span: false), NotationReadingMode.compact);
    });

    test('an element takes its block or span mode', () {
      final scan = scanNotation(
        '::: {.aside}\nA note.\n:::\n\nText (-> FRE-1) and [x]{.aside}.',
      );
      const modes = NotationReadingModes();
      final kinds = [
        for (final e in scan.all) (e.type, modes.modeOfElement(e)),
      ];
      expect(kinds, [
        (NotationElementType.div, NotationReadingMode.collapsed),
        (NotationElementType.citation, NotationReadingMode.marker),
        (NotationElementType.span, NotationReadingMode.marker),
      ]);
    });
  });

  group('NotationReadingModes JSON', () {
    test('round-trips the choices and the switch', () {
      final modes = const NotationReadingModes()
          .withChoice('trace', span: NotationReadingMode.shown)
          .withChoice('provenance', block: NotationReadingMode.shown)
          .withShowAll(true);
      final back = NotationReadingModes.fromJson(modes.toJson());
      expect(back, equals(modes));
      expect(modes.toJson(), {
        'kinds': {
          'trace': {'span': 'shown'},
          'provenance': {'block': 'shown'},
        },
        'showAll': true,
      });
    });

    test('drops unknown kinds and modes', () {
      final back = NotationReadingModes.fromJson({
        'kinds': {
          'sidebar': {'block': 'shown'},
          'aside': {'span': 'sideways'},
        },
      });
      expect(back.choices.keys, ['aside']);
      expect(back.choices['aside'], const NotationReadingChoice());
      expect(NotationReadingModes.fromJson(null), const NotationReadingModes());
    });
  });
}
