/// How a reader shows the reading notation's elements: the kind table of the
/// reading modes, a reader's choices, and the mode an element is shown in.
///
/// The notation ([scanNotation]) marks secondary prose by kind; a reader
/// shows each kind in one of its modes (DocSpecs *Reading Notation*, RN-5):
///
/// - `shown` — the text as prose, the markers hidden;
/// - `collapsed` — a block as one line naming its kind, opened on request;
/// - `compact` — a reference list or record table in its compact form;
/// - `marker` — a span as a small marker, its text on hover;
/// - `dimmed` — a span's text in a muted colour.
///
/// The kind and mode names are the MD Browser's, so a reader's choices mean
/// the same in every reader. The first mode of a kind is its default; an
/// unknown kind is always `shown`.
library;

import 'spec_notation.dart';

/// A mode a reader shows a notation element in.
enum NotationReadingMode {
  /// The text as prose, the markers hidden.
  shown,

  /// A block as one line naming its kind; opened on request.
  collapsed,

  /// A reference list or record table in its compact form.
  compact,

  /// A span as a small marker, its text on hover.
  marker,

  /// A span's text in a muted colour.
  dimmed;

  /// The mode named [name], or null.
  static NotationReadingMode? byName(String? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return null;
  }
}

/// The modes a kind offers for a block (a div) and for a span or citation;
/// the first of each list is the kind's default.
class NotationKindReading {
  /// A kind offering [blockModes] and [spanModes].
  const NotationKindReading({
    required this.blockModes,
    required this.spanModes,
  });

  /// The modes of a div of the kind, the default first.
  final List<NotationReadingMode> blockModes;

  /// The modes of a span or citation of the kind, the default first.
  final List<NotationReadingMode> spanModes;

  /// The modes for a span ([span] true) or a block.
  List<NotationReadingMode> modes({required bool span}) =>
      span ? spanModes : blockModes;

  /// The fullest of the modes: `shown` when offered, else the only form the
  /// kind has.
  NotationReadingMode fullest({required bool span}) {
    final list = modes(span: span);
    return list.contains(NotationReadingMode.shown)
        ? NotationReadingMode.shown
        : list.first;
  }
}

const _secondary = NotationKindReading(
  blockModes: [NotationReadingMode.collapsed, NotationReadingMode.shown],
  spanModes: [
    NotationReadingMode.marker,
    NotationReadingMode.dimmed,
    NotationReadingMode.shown,
  ],
);

const _compact = NotationKindReading(
  blockModes: [NotationReadingMode.compact],
  spanModes: [NotationReadingMode.compact],
);

/// The kind table: the modes of every registered kind
/// ([registeredNotationKinds]); a kind not in it is always `shown`.
const Map<String, NotationKindReading> notationKindReadings = {
  'provenance': _secondary,
  'trace': _secondary,
  'editorial': _secondary,
  'aside': _secondary,
  'linked': NotationKindReading(
    blockModes: [NotationReadingMode.shown, NotationReadingMode.collapsed],
    spanModes: [NotationReadingMode.shown, NotationReadingMode.dimmed],
  ),
  'derived': NotationKindReading(
    blockModes: [NotationReadingMode.shown, NotationReadingMode.collapsed],
    spanModes: [NotationReadingMode.shown, NotationReadingMode.dimmed],
  ),
  'refs': _compact,
  'records': _compact,
  'rejected': NotationKindReading(
    blockModes: [NotationReadingMode.collapsed, NotationReadingMode.shown],
    spanModes: [NotationReadingMode.marker, NotationReadingMode.shown],
  ),
};

/// A reader's choice for one kind: the block mode and the span mode, each
/// null for the kind's default.
class NotationReadingChoice {
  /// A choice of [block] and [span] modes.
  const NotationReadingChoice({this.block, this.span});

  /// The mode of the kind's divs, or null for the default.
  final NotationReadingMode? block;

  /// The mode of the kind's spans and citations, or null for the default.
  final NotationReadingMode? span;

  @override
  bool operator ==(Object other) =>
      other is NotationReadingChoice &&
      other.block == block &&
      other.span == span;

  @override
  int get hashCode => Object.hash(block, span);
}

/// A reader's reading modes: the choice per kind and the *show all marked
/// text* switch, which shows every kind in its fullest mode.
class NotationReadingModes {
  /// The modes with [choices] per kind and [showAll].
  const NotationReadingModes({this.choices = const {}, this.showAll = false});

  /// The modes read back from [toJson]'s map; unknown kinds and modes are
  /// dropped.
  factory NotationReadingModes.fromJson(Map<Object?, Object?>? json) {
    if (json == null) return const NotationReadingModes();
    final choices = <String, NotationReadingChoice>{};
    final kinds = json['kinds'];
    if (kinds is Map) {
      for (final entry in kinds.entries) {
        final kind = '${entry.key}';
        final value = entry.value;
        if (!notationKindReadings.containsKey(kind) || value is! Map) continue;
        choices[kind] = NotationReadingChoice(
          block: NotationReadingMode.byName(value['block'] as String?),
          span: NotationReadingMode.byName(value['span'] as String?),
        );
      }
    }
    return NotationReadingModes(
      choices: choices,
      showAll: json['showAll'] == true,
    );
  }

  /// The chosen modes by kind; a kind without an entry takes its defaults.
  final Map<String, NotationReadingChoice> choices;

  /// Whether every kind is shown in its fullest mode, whatever is chosen.
  final bool showAll;

  /// The mode of an element of [kind]: a span or citation ([span] true) or a
  /// div. The fullest mode under [showAll], else the chosen mode when the kind
  /// offers it, else the kind's default; an unknown or missing kind is
  /// `shown`.
  NotationReadingMode modeOf(String? kind, {required bool span}) {
    final reading = kind == null ? null : notationKindReadings[kind];
    if (reading == null) return NotationReadingMode.shown;
    if (showAll) return reading.fullest(span: span);
    final choice = choices[kind];
    final chosen = span ? choice?.span : choice?.block;
    final offered = reading.modes(span: span);
    return chosen != null && offered.contains(chosen) ? chosen : offered.first;
  }

  /// The mode of [element]: a div's block mode, a span's or citation's span
  /// mode.
  NotationReadingMode modeOfElement(NotationElement element) =>
      modeOf(element.kind, span: element.type != NotationElementType.div);

  /// These modes with [kind]'s [block] or [span] mode chosen (null: the
  /// default).
  NotationReadingModes withChoice(
    String kind, {
    NotationReadingMode? block,
    NotationReadingMode? span,
  }) {
    final current = choices[kind];
    return NotationReadingModes(
      choices: {
        ...choices,
        kind: NotationReadingChoice(
          block: block ?? current?.block,
          span: span ?? current?.span,
        ),
      },
      showAll: showAll,
    );
  }

  /// These modes with [showAll] set to [value].
  NotationReadingModes withShowAll(bool value) =>
      NotationReadingModes(choices: choices, showAll: value);

  /// The modes as a JSON / YAML map: `kinds` (`{kind: {block, span}}`, only
  /// the chosen modes) and `showAll`.
  Map<String, Object?> toJson() => {
    'kinds': {
      for (final entry in choices.entries)
        if (entry.value.block != null || entry.value.span != null)
          entry.key: {
            if (entry.value.block != null) 'block': entry.value.block!.name,
            if (entry.value.span != null) 'span': entry.value.span!.name,
          },
    },
    'showAll': showAll,
  };

  @override
  bool operator ==(Object other) {
    if (other is! NotationReadingModes || other.showAll != showAll) {
      return false;
    }
    if (other.choices.length != choices.length) return false;
    for (final entry in choices.entries) {
      if (other.choices[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    showAll,
    Object.hashAllUnordered(
      choices.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}
