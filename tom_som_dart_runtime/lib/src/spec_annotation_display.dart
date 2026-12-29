/// What the annotations on a spec node *say* when they are put on screen —
/// which markers a row carries, what each one is labelled, what it explains,
/// and when it must be suppressed.
///
/// This is the semantic half of rendering the model, deliberately separated
/// from the visual half. Two Flutter surfaces show the same class graph — the
/// spec **editor** in a dark Forge shell and the object-model **reviewer** in a
/// light standalone window — and they must not disagree about *what a marker
/// means* while remaining free to disagree about what it looks like. Everything
/// here is theme-free: a chip names a [SpecChipRole], and each app maps roles to
/// its own palette.
///
/// The rules that must hold in both surfaces, and therefore live here rather
/// than in either app:
///
///   * a node tagged for a follow-up process must not also be marked
///     "not yet mapped to CodeSpecs" ([kindChips]);
///   * `@CodeSpecKind` is three-state — mapped, mapped to nothing, undeclared —
///     and all three are rendered ([codeSpecKindChips]);
///   * `@FollowUpKind` has no "undeclared" marker ([followUpKindChips]);
///   * a node carrying the `@NoArtifact` verdict is likewise already
///     classified, so it too suppresses "not yet mapped" ([noArtifactChips]);
///   * on a row that merges a field with the class it instantiates, the
///     field's annotation wins ([SpecRowExtras.of]);
///   * a closed choice reports its coverage against the discriminator's full
///     value set ([oneOfChips]).
///
/// Pure Dart, no Flutter dependency.
library;

import 'spec_model.dart';

/// Structural-path segment standing in for "any element of this list".
///
/// All visual instances of a list element share this one segment so a review
/// decision targets the *structure*, not a particular rendered instance. Shared
/// because both surfaces key their review state by structural path: an app that
/// spelled this segment differently would silently orphan every entry the other
/// one recorded.
const String kListItemSegment = '§item';

/// Structural-path segment for a list section's own intro content.
///
/// In TomSpecs every list *is* a document section, so besides its repeated
/// items it always carries an introductory content paragraph. This segment
/// keys that paragraph, distinct from the list and its items.
const String kSectionContentSegment = '§content';

/// Structural-path segment for the closed-choice group a class declares.
///
/// The group carries its own path so the *closure decision* — is this case set
/// complete, and is closing it right here? — is addressable in its own right,
/// without hijacking the entry of one of the alternatives (which keep their
/// ordinary field paths).
const String kOneOfSegment = '§oneof';

/// Badge text for a `@CodeSpecsProjection` root (`codespecs_mapping.md` §8.4).
const String kProjectionLabel = 'projection';

/// Why a projection is shallow.
///
/// A projection re-references subtrees authored elsewhere rather than
/// specifying anything itself, which is why the validator exempts it from the
/// detail-count check. Stating that where the model is read turns the exemption
/// from tribal knowledge into something visible on screen.
const String kProjectionExplanation =
    'CodeSpecs projection — this root re-references sections authored '
    'elsewhere, so shallow nodes are correct by construction and the '
    'detail-count check does not apply.';

/// Marker on a node whose `@Unused` annotation says it carries no authored
/// content — the section is a structural container only.
const String kUnusedChipLabel = 'unused';

/// Marker opening a node's provenance panel (`@Reference` /
/// `@StandardReferences`). Collapsed by default: over two thousand fields carry
/// standards, and inlining them would bury the structure.
const String kReferencesChipLabel = 'refs';

/// Marker on a form field declared `Field(..., multiParagraph: true)`: its
/// values hold paragraphs or blocks, so the markdown renderer writes them as a
/// `Field:` paragraph and never as a row of the form table.
const String kMultiParagraphChipLabel = '¶ paragraphs';

/// Label of the switch revealing `@SerializationOrder` ordinals.
const String kSerializationOrderToggleLabel = 'Show serialization order';

/// Every annotation name a spec-model surface accounts for, and where it
/// surfaces.
///
/// This is the contract behind the coverage test both apps run: an annotation
/// the model starts emitting must be given a rendering — or a deliberate
/// decision to suppress it — before it can be added here, so no structural
/// statement can slip into the model unseen. It is shared so the two surfaces
/// cannot answer that question differently.
const Set<String> kRenderedAnnotations = {
  // Identity and headline.
  'Document', // the document root list
  'SectionId', // badge on the row
  'SectionIdPattern', // second badge, beside the section id
  'Headline', // quoted secondary label
  // Shape.
  'Form', // the form panel under the row
  'ContentType', // the row's type label
  'Min', // the row's type label
  'ContentHelp', // the row's doc line
  // Hand-offs and taxonomies.
  'MapsTo', // `maps→` chip
  'DetailedIn', // `detail→` chip
  // Links between places (`tom_specs_model_rules.md` §9.7), see [linkChips].
  'SyncedWith', // `sync→` chip
  'SummaryOf', // `summary→` chip
  'SameAs', // `copy ←` chip
  'DerivedFrom', // `derived ←` chip
  'ExtractsLinks', // `extracts` chip, one per use
  'CodeSpecKind', // part chips
  'FollowUpKind', // process chips
  'NoArtifact', // the "feeds nothing" verdict chip
  'CodeSpecsProjection', // projection chip
  'TestBasis', // `test basis` chip on the class row, see [linkChips]
  'TestFacet', // `test facet` chip on the class row, see [linkChips]
  // Closed choices.
  'OneOf', // the choice group node
  'Case', // `case:` chips on the alternatives
  // Markers, notes and provenance.
  'Unused', // struck-through label + `unused` chip
  'Comment', // inline `←` note
  'Reference', // references panel
  'StandardReferences', // references panel
  'SerializationOrder', // `#n` badge, behind the toggle
  // A `Field` qualifier, not an annotation: it reaches the meta as the form
  // field's `multiParagraph` key and shows as a chip in the form panel.
  'multiParagraph', // `¶ paragraphs` chip on the form field
};

/// The kind of statement a chip makes, so an app can colour it without knowing
/// which annotation produced it.
///
/// Roles rather than colours because the two surfaces have opposite
/// backgrounds: a value that reads as "attention" on the reviewer's light
/// canvas is illegible on the editor's dark one. Naming the *statement* lets
/// each pick its own value while keeping the meanings aligned.
enum SpecChipRole {
  /// `@Case` — which alternative of a closed choice this row is.
  caseValue,

  /// `@CodeSpecKind` naming one or more CodeSpecs parts.
  codeSpecMapped,

  /// `@CodeSpecKind` present but empty — recorded as mapping to no part.
  codeSpecNone,

  /// No `@CodeSpecKind` at all — the open question a structural review looks
  /// for.
  codeSpecUnmapped,

  /// `@FollowUpKind` naming one or more downstream processes.
  followUpMapped,

  /// `@FollowUpKind` present but empty.
  followUpNone,

  /// `@NoArtifact` — the recorded decision that this section produces nothing
  /// downstream.
  noArtifact,

  /// The root of a `@CodeSpecsProjection` document.
  projection,

  /// `@Unused` — a structural container with no authored content.
  unused,

  /// The affordance opening the provenance panel.
  references,

  /// A closed choice whose every discriminator value is covered.
  choiceComplete,

  /// A closed choice with discriminator values left over.
  choiceIncomplete,

  /// The specific values a closed choice leaves uncovered.
  choiceUncovered,

  /// A closed choice whose discriminator field cannot be resolved.
  choiceBroken,

  /// A hand-off marker naming another document: `@MapsTo` and `@DetailedIn`
  /// (clickable in both apps on a class row), `@SyncedWith`.
  handoff,

  /// Structural notes the tree itself makes (recursion, cut points).
  structural,
}

/// One rendered marker: what it says, what kind of statement it is, and the
/// detail too long to fit on it.
class SpecChip {
  /// The text on the chip.
  final String label;

  /// What kind of statement the chip makes — the app's key into its palette.
  final SpecChipRole role;

  /// Detail that does not fit on the chip, shown on hover. Carries the
  /// annotation's own `note` where it has one, which is the only place the
  /// author's explanation of a mapping can surface.
  final String? tooltip;

  /// [label] and [role] are positional and required: a chip that said nothing
  /// or claimed no role would still be rendered, just uncoloured and
  /// unexplainable. [tooltip] is named and optional because plenty of chips
  /// are self-explanatory — but where an annotation carries a `note`, this is
  /// the only place the author's own words reach the reader, so drop it only
  /// when there genuinely is none.
  ///
  /// Const so both apps can hold the fixed chips (see [projectionChip],
  /// [unusedChip], [referencesChip]) as compile-time constants and compare
  /// them by identity.
  const SpecChip(this.label, this.role, {this.tooltip});

  @override
  String toString() => 'SpecChip($label, $role)';
}

/// The marker a `@CodeSpecsProjection` document root carries.
const SpecChip projectionChip = SpecChip(
  kProjectionLabel,
  SpecChipRole.projection,
  tooltip: kProjectionExplanation,
);

/// The marker an `@Unused` node carries beside its struck-through label.
const SpecChip unusedChip = SpecChip(
  kUnusedChipLabel,
  SpecChipRole.unused,
  tooltip:
      'No section text expected — this section is a structural '
      'container only',
);

/// The affordance that opens a node's provenance panel.
const SpecChip referencesChip = SpecChip(
  kReferencesChipLabel,
  SpecChipRole.references,
  tooltip: 'Show the standards this section derives from',
);

/// The chip on a form field whose values hold paragraphs or blocks
/// (`Field.multiParagraph`).
const SpecChip multiParagraphChip = SpecChip(
  kMultiParagraphChipLabel,
  SpecChipRole.structural,
  tooltip:
      'multiParagraph — the markdown rendition writes this field as a '
      '`Field:` paragraph, never as a row of the form table',
);

/// The chips a form field carries in a form panel.
List<SpecChip> formFieldChips(FormFieldSpec field) => [
  if (field.multiParagraph) multiParagraphChip,
];

/// The chips stating where a node's subject matter is headed.
///
/// The model routes that subject matter three ways (`codespecs_mapping.md`
/// §8.3): subtrees realised as CodeSpecs code, tagged `@CodeSpecKind`
/// (codespecs_mapping.md §9.1); subtrees that feed a downstream *process* —
/// documentation, training, migration, … — tagged `@FollowUpKind`; and sections
/// that deliberately feed nothing, tagged `@NoArtifact`. All three are produced
/// by one function because they interact: a node carrying either of the latter
/// two **has** been classified, so it must not also carry the "not yet mapped"
/// marker, which would state the opposite and send a reviewer chasing a
/// CodeSpecs mapping that by construction cannot exist.
///
/// [noArtifact] is a required positional rather than an optional one so a
/// surface cannot quietly stop rendering the third verdict — the omission would
/// otherwise compile, and show 24 decided sections as open questions.
List<SpecChip> kindChips(
  KindLink? codeSpec,
  KindLink? followUp,
  NoArtifactLink? noArtifact,
) => [
  ...followUpKindChips(followUp),
  ...noArtifactChips(noArtifact),
  ...codeSpecKindChips(
    codeSpec,
    suppressUnmapped: followUp != null || noArtifact != null,
  ),
];

/// The `@CodeSpecKind` chips for [link].
///
/// Three-state — mapped, explicitly mapped to nothing, or undeclared. All three
/// are rendered because the third is the open question a structural reviewer is
/// looking for; leaving it blank would hide it among the mapped ones. Pass
/// [suppressUnmapped] when the node is already classified by another taxonomy,
/// so the undeclared marker would be a false statement rather than an open
/// question.
List<SpecChip> codeSpecKindChips(
  KindLink? link, {
  bool suppressUnmapped = false,
}) {
  if (link == null) {
    if (suppressUnmapped) return const [];
    return const [
      SpecChip(
        'cs?',
        SpecChipRole.codeSpecUnmapped,
        tooltip: 'No @CodeSpecKind — not yet mapped to a CodeSpecs part',
      ),
    ];
  }
  if (link.kinds.isEmpty) {
    return const [
      SpecChip(
        'cs:none',
        SpecChipRole.codeSpecNone,
        tooltip:
            '@CodeSpecKind with no kinds — recorded as mapping to no '
            'CodeSpecs part',
      ),
    ];
  }
  return [
    for (final kind in link.kinds)
      SpecChip('cs:$kind', SpecChipRole.codeSpecMapped, tooltip: link.note),
  ];
}

/// The `@FollowUpKind` process chips for [link].
///
/// There is no "not declared" chip here: the absence of a follow-up tag is not
/// an open question — the overwhelming majority of the model is CodeSpecs-bound
/// — so a marker on every node would be noise, unlike its `cs?` counterpart.
List<SpecChip> followUpKindChips(KindLink? link) {
  if (link == null) return const [];
  if (link.kinds.isEmpty) {
    return const [
      SpecChip(
        'fu:none',
        SpecChipRole.followUpNone,
        tooltip:
            '@FollowUpKind with no processes — recorded as feeding no '
            'follow-up process',
      ),
    ];
  }
  return [
    for (final process in link.kinds)
      SpecChip(
        'fu:$process',
        SpecChipRole.followUpMapped,
        tooltip:
            link.note ??
            'Follow-up process — this subtree becomes $process work, '
                'not CodeSpecs code',
      ),
  ];
}

/// The `@NoArtifact` verdict chip for [link].
///
/// One chip, never absent-marked: like `@FollowUpKind` there is no "undeclared"
/// state to render, because a section without the verdict is covered by one of
/// the other two — that is what `ROUTE-TOTAL` guarantees. The reason travels on
/// the chip rather than only in the tooltip, since `container`, `overview` and
/// `view` are read differently by a reviewer: a container is structural, an
/// overview is prose that may drift from what it summarises, and a view is
/// derived.
List<SpecChip> noArtifactChips(NoArtifactLink? link) {
  if (link == null) return const [];
  return [
    SpecChip(
      'na:${link.reason}',
      SpecChipRole.noArtifact,
      tooltip:
          link.note ??
          'No downstream artifact — recorded as ${link.reason}, not left '
              'unrouted',
    ),
  ];
}

/// One chip per discriminator value [field] is bound to by `@Case`.
///
/// One chip *per value* rather than one listing them all, matching the `cs:` /
/// `fu:` convention — and because `@Case` is repeatable, so a single chip would
/// have to invent a joining syntax for something the model states as a list.
List<SpecChip> caseChips(SpecField field) => [
  for (final value in field.caseValues)
    SpecChip(
      'case:$value',
      SpecChipRole.caseValue,
      tooltip: 'Applies when the discriminator is "$value"',
    ),
];

/// The chips a field row carries: which alternative of a closed choice it is,
/// then where its subtree is headed.
///
/// Case chips come first because they say *whether this row applies at all* —
/// a stronger statement about the row than its CodeSpecs/follow-up mapping, and
/// the one a reviewer scanning a choice group is reading for.
List<SpecChip> fieldChips(SpecField field) => [
  ...caseChips(field),
  ...kindChips(field.codeSpecKind, field.followUpKind, field.noArtifact),
  ...linkChips(field),
];

/// The chips of the links between places a node states
/// (`tom_specs_model_rules.md` §9.7): `sync→ <document>` for `@SyncedWith`,
/// `summary→ <list>` for `@SummaryOf`, `copy ← <holder>` for `@SameAs`,
/// `derived ← <source>` for `@DerivedFrom` and `extracts <field>` for each
/// `@ExtractsLinks`.
///
/// One chip per annotation, in source order — `@ExtractsLinks` is repeatable,
/// and two uses on one list (rows written, rows only reported) are two
/// statements. The chip names the other end of the link; the tooltip carries
/// the rest of the annotation (its places, relation, filter, mode), or the
/// author's `note` where there is one.
List<SpecChip> linkChips(AnnotatedSpecNode node) => [
  for (final a in node.annotations)
    if (_linkChip(a) case final chip?) chip,
];

SpecChip? _linkChip(SpecAnnotation a) {
  String? text(String key) => a.argument(key) as String?;
  List<String> list(String key) =>
      (a.argument(key) as List?)?.whereType<String>().toList() ?? const [];
  String bare(String key) => _bareValue(a.argument(key));

  final note = text('note');
  switch (a.name) {
    // The two markers of the examples-and-criteria facet
    // (`tom_specs_model_rules.md` §5.10): not links, but class-row statements
    // that every app renders where it renders a class's link chips.
    case 'TestBasis':
      return const SpecChip(
        'test basis',
        SpecChipRole.structural,
        tooltip:
            'Tests are derived from this item kind: it carries the '
            'examples-and-criteria facet or a place that counts as it '
            '(§10.2 TEST-FACET)', // tom_specs_model_rules.md
      );
    case 'TestFacet':
      return const SpecChip(
        'test facet',
        SpecChipRole.structural,
        tooltip:
            'States behaviour precisely enough to derive a test: criteria, '
            'examples, test cases or test scenarios',
      );
    case 'SyncedWith':
      final doc = text('document') ?? '?';
      final relations = [
        for (final r in (a.argument('relations') as List?) ?? const [])
          if (r is Map) '${r['place']} ${_bareValue(r['relation'])}',
      ];
      return SpecChip(
        'sync→ $doc',
        SpecChipRole.handoff,
        tooltip:
            note ??
            [
              'Kept in sync with $doc: every value both documents hold agrees',
              if (list('detailOnly').isNotEmpty)
                'only $doc carries ${list('detailOnly').join(', ')}',
              if (list('heldHere').isNotEmpty)
                'held here: ${list('heldHere').join(', ')}',
              if (relations.isNotEmpty) relations.join(', '),
            ].join('; '),
      );
    case 'SummaryOf':
      final detail = text('detail') ?? '?';
      final doc = text('document');
      final match = text('match');
      return SpecChip(
        'summary→ $detail',
        SpecChipRole.structural,
        tooltip:
            note ??
            'Summarises $detail${doc == null ? '' : ' of $doc'}, '
                '${match == null ? 'matched by section id' : 'matched by $match'}'
                ' (${bare('relation').isEmpty ? 'subset' : bare('relation')})',
      );
    case 'SameAs':
      final holder = text('holder');
      return SpecChip(
        'copy ← ${holder ?? 'its holder'}',
        SpecChipRole.structural,
        tooltip:
            note ??
            'A copy of the section the document holds '
                '${holder == null ? 'at its one other position' : 'at $holder'}'
                '; edited there, never here',
      );
    case 'DerivedFrom':
      final source = text('source') ?? '?';
      final where = text('where');
      final take = list('take');
      return SpecChip(
        'derived ← $source',
        SpecChipRole.structural,
        tooltip:
            note ??
            [
              'Derived (${bare('kind')}) from $source',
              if (where != null) 'rows where $where',
              if (take.isNotEmpty) 'taking ${take.join(', ')}',
            ].join(', '),
      );
    case 'ExtractsLinks':
      final ref = text('ref') ?? '?';
      return SpecChip(
        'extracts $ref',
        SpecChipRole.structural,
        tooltip:
            note ??
            'Link rows for the ids named in ${list('from').join(', ')}, '
                'found ids written to $ref'
                '${bare('mode') == 'warn' ? ' — reported, not written' : ''}',
      );
  }
  return null;
}

String _bareValue(Object? v) {
  final s = v is String ? v : '';
  return s.substring(s.lastIndexOf('.') + 1);
}

/// The chips a closed-choice group header carries: how much of the
/// discriminator's value set the alternatives cover, which values they miss,
/// and whether the discriminator resolved at all.
List<SpecChip> oneOfChips(OneOfGroup group) {
  final total = group.discriminatorValues.length;
  final covered = group.coveredValues.length;
  final uncovered = group.uncoveredValues;
  return [
    if (total > 0)
      SpecChip(
        'covers $covered/$total',
        group.isComplete
            ? SpecChipRole.choiceComplete
            : SpecChipRole.choiceIncomplete,
        tooltip:
            '${group.discriminator} admits $total values; '
            '$covered have a subsection of their own',
      ),
    if (uncovered.isNotEmpty)
      SpecChip(
        'uncovered: ${uncovered.join(', ')}',
        SpecChipRole.choiceUncovered,
        // codespecs_mapping.md §8.2 makes this a warning, not an error — the
        // reviewer judges whether the gap is deliberate.
        tooltip:
            'These discriminator values carry only the common sections. '
            'Legal, but worth confirming it is intended.',
      ),
    if (group.discriminatorField == null)
      SpecChip(
        'discriminator not found',
        SpecChipRole.choiceBroken,
        tooltip:
            'No form field named "${group.discriminator}" on this '
            'class — the choice cannot be checked for completeness',
      ),
  ];
}

/// The annotations a row renders beside its structural label: the `@Unused`
/// marker, the `@Comment` note, the `@Headline` default, the
/// `@SectionIdPattern` badge, the provenance and the `@SerializationOrder`
/// ordinal.
///
/// Gathered into one value so a row widget does not have to know whether its
/// subject is a class, a field, or — at a complex subsection, where a tree
/// collapses the two into a single row — both. Synthetic rows (item banners,
/// injected content, a choice group) have no model node and use [none].
class SpecRowExtras {
  /// `@Unused` on either side of the row.
  final bool unused;

  /// The `@Comment` note.
  final String? comment;

  /// The `@Headline` default headline.
  final String? headline;

  /// The `@SectionIdPattern` each list item's id follows.
  ///
  /// Independent of the section id, never a fallback for it: a patterned list
  /// field carries both, so reading the pattern only when the id is missing
  /// hides every pattern in the model.
  final String? sectionIdPattern;

  /// The `@Reference` cross-link description.
  final String? reference;

  /// The `@StandardReferences` provenance block.
  final StandardReferences? standardReferences;

  /// The `@SerializationOrder` ordinal.
  final int? serializationOrder;

  /// Every argument defaults to *annotation absent*, which is what makes
  /// [none] — a plain `const SpecRowExtras()` — the correct value for a
  /// synthetic row rather than a special case the row widget has to test for.
  /// [unused] defaults to `false` rather than being nullable because "not
  /// marked `@Unused`" and "no annotation" are the same statement, whereas
  /// every other field distinguishes an absent annotation (`null`) from one
  /// carrying an empty value. Prefer [SpecRowExtras.of], which applies the
  /// field-wins-over-class merge; this constructor applies no precedence at
  /// all.
  const SpecRowExtras({
    this.unused = false,
    this.comment,
    this.headline,
    this.sectionIdPattern,
    this.reference,
    this.standardReferences,
    this.serializationOrder,
  });

  /// The extras of a synthetic row that has no model node behind it.
  static const SpecRowExtras none = SpecRowExtras();

  /// Collects the extras of [field], of [cls], or of the merged pair.
  ///
  /// On a merged row the field's statement wins: it annotates *this* use of the
  /// type, while the class's annotation describes every use of it.
  factory SpecRowExtras.of({SpecField? field, SpecClass? cls}) => SpecRowExtras(
    unused: (field?.isUnused ?? false) || (cls?.isUnused ?? false),
    comment: field?.comment ?? cls?.comment,
    headline: field?.headline ?? cls?.headline,
    sectionIdPattern: field?.sectionIdPattern,
    reference: field?.reference ?? cls?.reference,
    standardReferences: field?.standardReferences ?? cls?.standardReferences,
    serializationOrder: field?.serializationOrder,
  );

  /// Whether the row has provenance to show behind the [referencesChip].
  bool get hasReferences => reference != null || standardReferences != null;
}

// ---------------------------------------------------------------------------
// Structural navigation, shared because it is a property of the model
// ---------------------------------------------------------------------------

/// Whether [cls] hands off to a *different* document — the rule both surfaces
/// cut their trees on.
///
/// A hand-off is a `@DetailedIn` (the detail lives in another document) or a
/// `@MapsTo` (the whole section maps onto another document) whose target root
/// is not [rootType]. Cutting at one shows the section and suppresses the
/// subsections beneath it, so the reader sees *that* the hand-off happens
/// without the tree descending into material another document owns.
///
/// The two switches are separate because the two markers answer different
/// questions — "where is the detail?" and "what does this become?" — and a
/// review usually wants one cut and not the other.
///
/// Lives here rather than in either app for the reason the library doc gives:
/// what a marker *means* must not differ between the two surfaces, even though
/// what it looks like may.
bool isHandoffAway(
  SpecClass cls,
  String rootType, {
  required bool cutAtDetails,
  required bool cutAtMaps,
}) {
  final detail = cls.detailedIn;
  if (cutAtDetails &&
      detail != null &&
      detail.isNotEmpty &&
      detail != rootType) {
    return true;
  }
  final maps = cls.mapsTo;
  return cutAtMaps && maps != null && maps.isNotEmpty && maps != rootType;
}

/// The shortest chain of class names from [rootType] to [targetType], following
/// `elementType` / `type` references — a breadth-first walk of the class graph.
///
/// Returns every class name on that path, both ends included, or the empty set
/// when the target is unreachable. Both surfaces use it to decide which nodes
/// to auto-expand when the user navigates to a type, so it is a property of the
/// **model** rather than of either tree: two apps computing "the path to this
/// class" differently would disagree about the document's own shape.
///
/// Shortest rather than any path, because the chain is shown to a reader as the
/// route to the target; a longer one that happens to arrive is not wrong so
/// much as unhelpful.
Set<String> pathToType(SpecModel model, String rootType, String targetType) {
  if (rootType == targetType) return {rootType};
  final parent = <String, String>{};
  final visited = <String>{rootType};
  final queue = <String>[rootType];
  while (queue.isNotEmpty) {
    final current = queue.removeAt(0);
    final cls = model.classNamed(current);
    if (cls == null) continue;
    for (final field in cls.fields) {
      for (final ref in [field.elementType, field.type]) {
        if (ref == null ||
            !model.classes.containsKey(ref) ||
            visited.contains(ref)) {
          continue;
        }
        visited.add(ref);
        parent[ref] = current;
        if (ref == targetType) {
          final path = <String>{targetType};
          var cur = targetType;
          while (parent.containsKey(cur)) {
            cur = parent[cur]!;
            path.add(cur);
          }
          return path;
        }
        queue.add(ref);
      }
    }
  }
  return const {};
}
