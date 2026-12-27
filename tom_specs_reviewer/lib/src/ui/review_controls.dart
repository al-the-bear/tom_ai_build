import 'package:material_ui/material_ui.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show kProjectionExplanation;
import 'package:tom_specs_core/tom_specs_core.dart' show NoArtifactReason;

import '../model/review_store.dart';

/// Replacement subtitle for the "Add details" control inside a projection.
///
/// The control stays usable — disabling it would trap a value recorded in an
/// earlier session with no way to clear it — but it must not read as an
/// invitation.
const String kProjectionDetailSubtitle =
    'Detail belongs on the source section, not on this re-reference';

/// Headings of the four collapsible feedback sections of the review dialog.
///
/// The dialog carries far more judgements than fit on one screen, so the
/// axis-specific ones are grouped and collapsed. A section that already holds a
/// value opens expanded — a collapsed section hiding recorded feedback is the
/// one failure mode this layout must not have.
const String kStructureSectionLabel = 'Structure';

/// Heading of the section holding the annotation-level judgements — the ones
/// about what a section *declares*, as opposed to how it is shaped.
const String kAnnotationsSectionLabel = 'Annotations';

/// Heading of the CodeSpecs routing section: whether the section becomes code
/// at all, and as which parts.
const String kCodeSpecsSectionLabel = 'CodeSpecs mapping';

/// Note the trailing noun: the *destination* choice already offers a plain
/// "Follow-up", and two identical labels in one dialog would name two different
/// decisions.
const String kFollowUpSectionLabel = 'Follow-up mapping';

/// The third routing verdict gets its own group rather than a corner of the
/// CodeSpecs one. The tree states three verdicts, so the feedback vocabulary
/// has to know three: folding "produces nothing" into the CodeSpecs axis would
/// record "this should not be code" and "this should not exist downstream at
/// all" as the same finding, which is the distinction the reviewer opened the
/// dialog to make.
const String kNoArtifactSectionLabel = 'No-artifact verdict';

/// Label of the always-visible destination choice.
const String kDestinationLabel = 'Destination';

/// Labels of the three CodeSpecs-mapping judgements and the kind picker.
///
/// Named constants rather than inline literals so the tests assert the same
/// strings the dialog renders.
const String kCodeSpecKindMissingLabel = 'Should carry a kind (none declared)';

/// Records that the section *is* routed but to the wrong parts, or to too few.
///
/// Distinct from the missing case above: something was declared, so the finding
/// is a correction rather than an omission.
const String kCodeSpecKindWrongLabel = 'Declared kinds are wrong or incomplete';

/// Records the opposite verdict — the section should not become code at all.
///
/// Not the same as the no-artifact verdict, which says it should produce
/// nothing anywhere; this one leaves the follow-up axis open.
const String kNotCodeSpecsLabel = 'Not CodeSpecs — do not realise as code';

/// Label of the picker that carries the reviewer's proposed kinds.
///
/// A suggestion, not a decision: the reviewer names parts, and whoever fixes
/// the model decides.
const String kSuggestedKindsLabel = 'Suggested kinds';

/// Labels of the follow-up judgements and their picker.
const String kFollowUpKindMissingLabel =
    'Should carry a follow-up process (none declared)';

/// Records that the subtree is routed to follow-up but to the wrong processes.
const String kFollowUpKindWrongLabel =
    'Declared follow-up processes are wrong or incomplete';

/// Label of the picker carrying the reviewer's proposed processes.
///
/// Accepts a code outside `FollowUpProcess` on purpose — the taxonomy is
/// extensible, and `kUnknownFollowUpWarning` marks that case rather than
/// rejecting it.
const String kSuggestedFollowUpKindsLabel = 'Suggested follow-up processes';

/// Shown when a proposed follow-up code is outside `FollowUpProcess`.
///
/// Deliberately not an error: the taxonomy is extensible, so proposing an
/// unknown code is a legitimate finding. The reviewer just needs to see that
/// they are extending the vocabulary rather than picking from it.
const String kUnknownFollowUpWarning =
    'Proposes extending the taxonomy — code not in FollowUpProcess';

/// Labels of the three no-artifact judgements and their reason picker.
///
/// The first two are opposites — "should be unrouted" against "is unrouted and
/// should not be" — but stay independent flags rather than the
/// counterpart-clearing pair used for the `@Unused` verdict. That pair exists
/// because confirming it authorises a deletion; neither of these authorises
/// anything, so a reviewer who ticks both has recorded a muddle worth seeing
/// rather than a hazard worth silently resolving.
const String kNoArtifactMissingLabel =
    'Feeds nothing — should carry @NoArtifact';

/// The converse of the label above: `@NoArtifact` is declared and is wrong.
///
/// Deliberately an independent flag rather than clearing its counterpart — see
/// the group comment: neither verdict authorises anything, so a reviewer who
/// ticks both has recorded a muddle worth seeing.
const String kNoArtifactWrongLabel = 'Declared to feed nothing, but it does';

/// Accepts the verdict but disputes which of the three reasons applies.
const String kNoArtifactReasonWrongLabel = 'Declared reason is the wrong one';

/// Label of the picker carrying the reason the reviewer would have used.
const String kSuggestedNoArtifactReasonLabel = 'Suggested reason';

/// Labels of the closed-choice judgements (`@OneOf` / `@Case`).
const String kShouldBeOneOfLabel = 'These siblings are really alternatives';

/// Records that an existing `@OneOf` group does not cover every discriminator
/// constant — the case the static validator cannot always tell from a
/// deliberate `noCase` entry.
const String kCaseSetIncompleteLabel = 'The closed set is missing a case';

/// Labels of the annotation-level judgements.
const String kIdPatternWrongLabel = 'Section id / pattern is wrong or collides';

/// Records that a `@MapsTo` or `@DetailedIn` names the wrong document.
const String kHandoffWrongLabel = 'Handoff points at the wrong target';

/// Records that `@ContentType` declares a shape the section's body is not.
const String kContentTypeWrongLabel = 'Content type is wrong for this content';

/// Records that the cited standards are the wrong ones, or cite the wrong
/// clause.
const String kStandardRefWrongLabel = 'Standard references are wrong';

/// Records that the section traces to a public standard and says so nowhere.
///
/// Separate from the "wrong" flag because the repairs differ: one is an edit,
/// the other is research.
const String kStandardRefMissingLabel = 'Standard references are missing';

/// Confirms an `@Unused` marking — the node can be dropped.
///
/// One half of the only counterpart-clearing pair in the dialog. It clears
/// [kUnusedRejectedLabel]'s flag because confirming this authorises a
/// deletion, and two contradictory verdicts on a deletion is a hazard rather
/// than a finding.
const String kUnusedConfirmedLabel = 'Unused is correct — can be dropped';

/// Rejects an `@Unused` marking — the node must be kept. Clears its
/// counterpart, for the reason given above.
const String kUnusedRejectedLabel = 'Unused is wrong — must be kept';

/// Colour associated with each review scope, used for the indicator dot.
Color scopeColor(ReviewScope scope) {
  switch (scope) {
    case ReviewScope.none:
      return Colors.grey.shade400;
    case ReviewScope.onlyPd:
      return Colors.blue.shade600;
    case ReviewScope.global:
      return Colors.green.shade600;
    case ReviewScope.globalWithAdaptations:
      return Colors.orange.shade700;
  }
}

/// Inline review controls shown on every tree node, immediately behind its
/// headline.
///
/// Layout: an **edit** button (scope dot + pencil — opens the flags/comment
/// dialog), a separate **reviewed** checkmark toggle (progress tracking), and a
/// compact **summary** of the comment and any checked boxes. All three reflect
/// the live [ReviewEntry] for [path] and update when the store changes.
class ReviewControls extends StatelessWidget {
  /// The observation store these controls read and write.
  ///
  /// Listened to, so a marking made in the dialog is reflected in the inline
  /// summary without the tree rebuilding from the top.
  final ReviewStore store;

  /// The structural path this node's observations are keyed by.
  ///
  /// The key is the path, not the class: the same class reached through two
  /// documents carries two independent sets of markings, which is deliberate —
  /// a section can be right in one document and wrong in another.
  final String path;

  /// The node's headline, shown in the dialog so the reviewer can see what
  /// they are judging without looking back at the tree behind it.
  final String nodeLabel;

  /// Whether this node sits inside a `@CodeSpecsProjection` root, in which case
  /// the detail-oriented controls are caveated rather than offered plainly.
  final bool isProjection;

  /// Builds the inline controls for one tree node.
  ///
  /// [isProjection] is the only optional argument and defaults to false, so a
  /// caller that has not thought about projections gets the plain controls
  /// rather than the caveated ones.
  const ReviewControls({
    super.key,
    required this.store,
    required this.path,
    required this.nodeLabel,
    this.isProjection = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final entry = store.entryFor(path);
        final scope = entry?.scope ?? ReviewScope.none;
        final reviewed = entry?.reviewed ?? false;
        final summary = _summary(entry);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: _tooltip(entry),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => _openDialog(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _dot(scope, entry?.stopHere ?? false),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.edit_note,
                        size: 16,
                        color: Colors.grey.shade700,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Tooltip(
              message: reviewed
                  ? 'Reviewed — click to clear'
                  : 'Mark as reviewed',
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () =>
                    store.update(path, (e) => e.reviewed = !e.reviewed),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 2,
                  ),
                  child: Icon(
                    reviewed ? Icons.check_circle : Icons.check_circle_outline,
                    size: 17,
                    color: reviewed
                        ? Colors.green.shade600
                        : Colors.grey.shade400,
                  ),
                ),
              ),
            ),
            if (summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  summary,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.blueGrey.shade700,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _dot(ReviewScope scope, bool stopHere) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: scopeColor(scope),
        shape: BoxShape.circle,
        border: stopHere
            ? Border.all(color: Colors.red.shade700, width: 2.5)
            : Border.all(color: Colors.black26, width: 1),
      ),
    );
  }

  /// One-line summary of the comment and checked boxes, shown behind the
  /// buttons.
  String _summary(ReviewEntry? entry) {
    if (entry == null || entry.isEmpty) return '';
    final parts = <String>[];
    if (entry.scope != ReviewScope.none) parts.add(entry.scope.label);
    if (entry.stopHere) parts.add('stop');
    if (entry.addDetails) parts.add('+details');
    if (entry.mustBeList) parts.add('must-be-list');
    if (entry.singleEntry) parts.add('single-entry');
    if (entry.mustBeContentString) parts.add('content-not-form');
    if (entry.convertFormToContent) parts.add('→content-subsection');
    if (entry.shouldBeOneOf) parts.add('one-of');
    if (entry.caseSetIncomplete) parts.add('case-set✗');
    if (entry.idPatternWrong) parts.add('id✗');
    if (entry.handoffWrong) parts.add('handoff✗');
    if (entry.contentTypeWrong) parts.add('content-type✗');
    if (entry.standardRefWrong) parts.add('std-ref✗');
    if (entry.standardRefMissing) parts.add('std-ref?');
    if (entry.unusedConfirmed) parts.add('unused✓');
    if (entry.unusedRejected) parts.add('unused✗');
    if (entry.destination != ReviewDestination.unset) {
      parts.add('→${entry.destination.label}');
    }
    if (entry.codeSpecKindMissing) parts.add('cs-kind?');
    if (entry.codeSpecKindWrong) parts.add('cs-kind✗');
    if (entry.notCodeSpecs) parts.add('not-codespecs');
    if (entry.suggestedCodeSpecKinds.isNotEmpty) {
      parts.add('cs→${entry.suggestedCodeSpecKinds.join(",")}');
    }
    if (entry.followUpKindMissing) parts.add('fu-kind?');
    if (entry.followUpKindWrong) parts.add('fu-kind✗');
    if (entry.suggestedFollowUpKinds.isNotEmpty) {
      parts.add('fu→${entry.suggestedFollowUpKinds.join(",")}');
    }
    if (entry.noArtifactMissing) parts.add('na?');
    if (entry.noArtifactWrong) parts.add('na✗');
    if (entry.noArtifactReasonWrong) parts.add('na-reason✗');
    if (entry.suggestedNoArtifactReason != null) {
      parts.add('na→${entry.suggestedNoArtifactReason!.name}');
    }
    if (entry.comment.trim().isNotEmpty) {
      var c = entry.comment.trim().replaceAll('\n', ' ');
      if (c.length > 60) c = '${c.substring(0, 60)}…';
      parts.add('“$c”');
    }
    return parts.join(' · ');
  }

  String _tooltip(ReviewEntry? entry) {
    if (entry == null || entry.isEmpty) return 'Not reviewed — click to set';
    final summary = _summary(entry);
    return summary.isEmpty ? 'Edit review' : summary;
  }

  void _openDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _ReviewDialog(
        store: store,
        path: path,
        nodeLabel: nodeLabel,
        isProjection: isProjection,
      ),
    );
  }
}

/// Editing dialog for a single node's review entry. Each change is written
/// straight through to the store (which persists immediately).
class _ReviewDialog extends StatefulWidget {
  final ReviewStore store;
  final String path;
  final String nodeLabel;
  final bool isProjection;

  const _ReviewDialog({
    required this.store,
    required this.path,
    required this.nodeLabel,
    required this.isProjection,
  });

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late final TextEditingController _comment;
  late final TextEditingController _followUpCode;

  /// Headings of the sections currently open.
  ///
  /// Expansion is held here rather than left to `ExpansionTile`'s own state so
  /// that "a section carrying feedback opens" is decided by the entry every
  /// time the dialog is built, and cannot be overridden by remembered UI state.
  late final Set<String> _expanded;

  @override
  void initState() {
    super.initState();
    final entry = widget.store.entryFor(widget.path) ?? ReviewEntry();
    _comment = TextEditingController(text: entry.comment);
    _followUpCode = TextEditingController();
    _expanded = {
      if (_structureCarriesFeedback(entry)) kStructureSectionLabel,
      if (_annotationsCarryFeedback(entry)) kAnnotationsSectionLabel,
      if (_codeSpecsCarryFeedback(entry)) kCodeSpecsSectionLabel,
      if (_followUpCarriesFeedback(entry)) kFollowUpSectionLabel,
      if (_noArtifactCarriesFeedback(entry)) kNoArtifactSectionLabel,
    };
  }

  @override
  void dispose() {
    _comment.dispose();
    _followUpCode.dispose();
    super.dispose();
  }

  static bool _structureCarriesFeedback(ReviewEntry e) =>
      e.mustBeList ||
      e.singleEntry ||
      e.mustBeContentString ||
      e.convertFormToContent ||
      e.shouldBeOneOf ||
      e.caseSetIncomplete;

  static bool _annotationsCarryFeedback(ReviewEntry e) =>
      e.idPatternWrong ||
      e.handoffWrong ||
      e.contentTypeWrong ||
      e.standardRefWrong ||
      e.standardRefMissing ||
      e.unusedConfirmed ||
      e.unusedRejected;

  static bool _codeSpecsCarryFeedback(ReviewEntry e) =>
      e.codeSpecKindMissing ||
      e.codeSpecKindWrong ||
      e.notCodeSpecs ||
      e.suggestedCodeSpecKinds.isNotEmpty;

  static bool _followUpCarriesFeedback(ReviewEntry e) =>
      e.followUpKindMissing ||
      e.followUpKindWrong ||
      e.suggestedFollowUpKinds.isNotEmpty;

  static bool _noArtifactCarriesFeedback(ReviewEntry e) =>
      e.noArtifactMissing ||
      e.noArtifactWrong ||
      e.noArtifactReasonWrong ||
      e.suggestedNoArtifactReason != null;

  ReviewEntry get _current =>
      widget.store.entryFor(widget.path) ?? ReviewEntry();

  /// Banner shown above the detail controls inside a projection root.
  Widget _projectionBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        border: Border.all(color: Colors.teal.shade200),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.alt_route, size: 16, color: Colors.teal.shade700),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              kProjectionExplanation,
              style: TextStyle(fontSize: 12, color: Colors.teal.shade900),
            ),
          ),
        ],
      ),
    );
  }

  /// The suggested-kind picker: the chosen kinds as removable chips, plus a
  /// dropdown over the kinds not yet chosen.
  ///
  /// Offering only the remaining vocabulary makes an invalid token
  /// unreachable from the UI — the store's validation then guards the file and
  /// API paths, not the reviewer's typing.
  Widget _suggestedKinds(ReviewEntry entry) {
    final chosen = entry.suggestedCodeSpecKinds;
    final remaining =
        kCodeSpecPartTokens.where((t) => !chosen.contains(t)).toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kSuggestedKindsLabel,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 4),
        if (chosen.isEmpty)
          Text(
            'none proposed',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Colors.grey.shade600,
            ),
          )
        else
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final kind in chosen)
                InputChip(
                  label: Text(kind, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () {
                    widget.store.update(
                      widget.path,
                      (e) => e.toggleSuggestedCodeSpecKind(kind),
                    );
                    setState(() {});
                  },
                ),
            ],
          ),
        if (remaining.isNotEmpty)
          DropdownButton<String>(
            value: null,
            isDense: true,
            hint: const Text('Add a kind…', style: TextStyle(fontSize: 12)),
            items: [
              for (final kind in remaining)
                DropdownMenuItem(
                  value: kind,
                  child: Text(kind, style: const TextStyle(fontSize: 12)),
                ),
            ],
            onChanged: (kind) {
              if (kind == null) return;
              widget.store.update(
                widget.path,
                (e) => e.toggleSuggestedCodeSpecKind(kind),
              );
              setState(() {});
            },
          ),
      ],
    );
  }

  /// The follow-up picker: chosen codes as removable chips, a dropdown over the
  /// known vocabulary, and a free-text field for a code that vocabulary lacks.
  ///
  /// The free-text field is the point: `FollowUpProcess` is extensible, so
  /// "this belongs to a process we have not named" must be recordable, and a
  /// dropdown alone would make it unsayable.
  Widget _suggestedFollowUpKinds(ReviewEntry entry) {
    final chosen = entry.suggestedFollowUpKinds;
    final unknown = entry.unknownFollowUpKinds.toSet();
    final remaining =
        kFollowUpProcessTokens.where((t) => !chosen.contains(t)).toList()
          ..sort();

    void propose(String raw) {
      final code = raw.trim();
      if (code.isEmpty) return;
      widget.store.update(
        widget.path,
        (e) => e.toggleSuggestedFollowUpKind(code),
      );
      _followUpCode.clear();
      setState(() {});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kSuggestedFollowUpKindsLabel,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 4),
        if (chosen.isEmpty)
          Text(
            'none proposed',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Colors.grey.shade600,
            ),
          )
        else
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final kind in chosen)
                InputChip(
                  label: Text(kind, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: unknown.contains(kind)
                      ? Colors.amber.shade100
                      : null,
                  onDeleted: () => propose(kind),
                ),
            ],
          ),
        if (entry.hasUnknownFollowUpKind)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Colors.amber.shade800,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    kUnknownFollowUpWarning,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (remaining.isNotEmpty)
          DropdownButton<String>(
            value: null,
            isDense: true,
            hint: const Text('Add a process…', style: TextStyle(fontSize: 12)),
            items: [
              for (final kind in remaining)
                DropdownMenuItem(
                  value: kind,
                  child: Text(kind, style: const TextStyle(fontSize: 12)),
                ),
            ],
            onChanged: (kind) => propose(kind ?? ''),
          ),
        TextField(
          controller: _followUpCode,
          style: const TextStyle(fontSize: 12),
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Propose a new process code',
            border: OutlineInputBorder(),
          ),
          onSubmitted: propose,
        ),
      ],
    );
  }

  /// A dense checkbox bound to one boolean axis of the entry.
  Widget _check(
    String title,
    bool value,
    void Function(ReviewEntry, bool) apply, {
    String? subtitle,
  }) {
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: value,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onChanged: (v) {
        widget.store.update(widget.path, (e) => apply(e, v ?? false));
        setState(() {});
      },
    );
  }

  /// One collapsible feedback section.
  Widget _section(String label, List<Widget> children) {
    final expanded = _expanded.contains(label);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 16),
        InkWell(
          onTap: () => setState(() {
            if (!_expanded.remove(label)) _expanded.add(label);
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                  color: Colors.grey.shade700,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        if (expanded) ...children,
      ],
    );
  }

  /// The always-visible destination choice — where this subtree belongs.
  Widget _destination(ReviewEntry entry) {
    return Column(
      key: const ValueKey('destination-options'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          kDestinationLabel,
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        RadioGroup<ReviewDestination>(
          groupValue: entry.destination,
          onChanged: (value) {
            if (value == null) return;
            widget.store.update(widget.path, (e) => e.destination = value);
            setState(() {});
          },
          child: Wrap(
            children: [
              for (final destination in ReviewDestination.values)
                SizedBox(
                  width: 160,
                  child: RadioListTile<ReviewDestination>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: destination,
                    title: Text(
                      destination.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The suggested no-artifact reason: a single choice, not a chip multi-select.
  ///
  /// The two mapping axes propose *lists* because a section can become several
  /// parts or feed several processes. This one cannot: a section is unrouted for
  /// one reason, so offering a set would let a reviewer record a proposal the
  /// model has no way to accept. `null` is the fourth option rather than an
  /// absent one — "no proposal" has to be reachable again after a mis-click.
  Widget _suggestedNoArtifactReason(ReviewEntry entry) {
    return Column(
      key: const ValueKey('no-artifact-reason-options'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kSuggestedNoArtifactReasonLabel,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        RadioGroup<NoArtifactReason?>(
          groupValue: entry.suggestedNoArtifactReason,
          onChanged: (value) {
            widget.store.update(
              widget.path,
              (e) => e.suggestedNoArtifactReason = value,
            );
            setState(() {});
          },
          child: Wrap(
            children: [
              for (final reason in <NoArtifactReason?>[
                null,
                ...NoArtifactReason.values,
              ])
                SizedBox(
                  width: 160,
                  child: RadioListTile<NoArtifactReason?>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: reason,
                    title: Text(
                      noArtifactReasonLabel(reason),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = _current;
    return AlertDialog(
      title: const Text('Review node'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.nodeLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              SelectableText(
                widget.path,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                  fontFamily: 'monospace',
                ),
              ),
              const Divider(height: 20),
              const Text(
                'Scope',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              RadioGroup<ReviewScope>(
                groupValue: entry.scope,
                onChanged: (value) {
                  if (value == null) return;
                  widget.store.update(widget.path, (e) => e.scope = value);
                  setState(() {});
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final scope in ReviewScope.values)
                      RadioListTile<ReviewScope>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: scope,
                        title: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: scopeColor(scope),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(scope.label),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 20),
              if (widget.isProjection) _projectionBanner(),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.stopHere,
                title: const Text('Stop here'),
                subtitle: Text(
                  widget.isProjection
                      ? 'Do not descend further into this re-referenced branch'
                      : 'Do not descend further into this branch',
                ),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.stopHere = value ?? false,
                  );
                  setState(() {});
                },
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.addDetails,
                title: const Text('Add details'),
                subtitle: Text(
                  widget.isProjection
                      ? kProjectionDetailSubtitle
                      : 'This node needs further specification',
                ),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.addDetails = value ?? false,
                  );
                  setState(() {});
                },
              ),
              const Divider(height: 20),
              _destination(entry),
              _section(kStructureSectionLabel, [
                _check(
                  'Must be a list',
                  entry.mustBeList,
                  (e, v) => e.mustBeList = v,
                ),
                _check(
                  'Is only a single entry (not a list)',
                  entry.singleEntry,
                  (e, v) => e.singleEntry = v,
                ),
                _check(
                  'Must be a content string (not a form field)',
                  entry.mustBeContentString,
                  (e, v) => e.mustBeContentString = v,
                ),
                _check(
                  'Convert form field → content string subsection',
                  entry.convertFormToContent,
                  (e, v) => e.convertFormToContent = v,
                ),
                _check(
                  kShouldBeOneOfLabel,
                  entry.shouldBeOneOf,
                  (e, v) => e.shouldBeOneOf = v,
                ),
                _check(
                  kCaseSetIncompleteLabel,
                  entry.caseSetIncomplete,
                  (e, v) => e.caseSetIncomplete = v,
                  subtitle: 'Closure is the point of a closed choice',
                ),
              ]),
              _section(kAnnotationsSectionLabel, [
                _check(
                  kIdPatternWrongLabel,
                  entry.idPatternWrong,
                  (e, v) => e.idPatternWrong = v,
                ),
                _check(
                  kHandoffWrongLabel,
                  entry.handoffWrong,
                  (e, v) => e.handoffWrong = v,
                ),
                _check(
                  kContentTypeWrongLabel,
                  entry.contentTypeWrong,
                  (e, v) => e.contentTypeWrong = v,
                ),
                _check(
                  kStandardRefWrongLabel,
                  entry.standardRefWrong,
                  (e, v) => e.standardRefWrong = v,
                ),
                _check(
                  kStandardRefMissingLabel,
                  entry.standardRefMissing,
                  (e, v) => e.standardRefMissing = v,
                ),
                _check(
                  kUnusedConfirmedLabel,
                  entry.unusedConfirmed,
                  (e, v) => e.unusedConfirmed = v,
                ),
                _check(
                  kUnusedRejectedLabel,
                  entry.unusedRejected,
                  (e, v) => e.unusedRejected = v,
                ),
              ]),
              _section(kCodeSpecsSectionLabel, [
                _check(
                  kCodeSpecKindMissingLabel,
                  entry.codeSpecKindMissing,
                  (e, v) => e.codeSpecKindMissing = v,
                ),
                _check(
                  kCodeSpecKindWrongLabel,
                  entry.codeSpecKindWrong,
                  (e, v) => e.codeSpecKindWrong = v,
                ),
                _check(
                  kNotCodeSpecsLabel,
                  entry.notCodeSpecs,
                  (e, v) => e.notCodeSpecs = v,
                ),
                const SizedBox(height: 6),
                _suggestedKinds(entry),
              ]),
              _section(kFollowUpSectionLabel, [
                _check(
                  kFollowUpKindMissingLabel,
                  entry.followUpKindMissing,
                  (e, v) => e.followUpKindMissing = v,
                ),
                _check(
                  kFollowUpKindWrongLabel,
                  entry.followUpKindWrong,
                  (e, v) => e.followUpKindWrong = v,
                ),
                const SizedBox(height: 6),
                _suggestedFollowUpKinds(entry),
              ]),
              _section(kNoArtifactSectionLabel, [
                _check(
                  kNoArtifactMissingLabel,
                  entry.noArtifactMissing,
                  (e, v) => e.noArtifactMissing = v,
                ),
                _check(
                  kNoArtifactWrongLabel,
                  entry.noArtifactWrong,
                  (e, v) => e.noArtifactWrong = v,
                  subtitle:
                      'It carries normative content, or a view a '
                      'generator would consume',
                ),
                _check(
                  kNoArtifactReasonWrongLabel,
                  entry.noArtifactReasonWrong,
                  (e, v) => e.noArtifactReasonWrong = v,
                ),
                const SizedBox(height: 6),
                _suggestedNoArtifactReason(entry),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _comment,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Comment',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                onChanged: (value) {
                  widget.store.update(widget.path, (e) => e.comment = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
