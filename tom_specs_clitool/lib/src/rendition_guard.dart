/// The guard every rendition write passes: a rendition (`*.tomspecs.md`) is
/// not overwritten while it holds review annotations its YAML of record
/// lacks.
///
/// A reviewer answers questions and writes comments in the rendition; they
/// reach the YAML only through `tomspecs :spec-import-answers`. A command that
/// renders the YAML again before that would write the rendition from the YAML
/// alone and the reviewer's work would be gone. So, before a rendition is
/// written, its annotations are compared with the YAML's as it stands before
/// the write (the record the rendition was made from), read with
/// [SpecReviewAnnotations] as the import reads them:
///
/// * a question whose team answer, or a member's individual answer, the
///   rendition holds and the YAML does not (or holds differently);
/// * a comment block the YAML does not hold;
/// * an inline comment (a comment-thread reply) the YAML does not hold.
///
/// A command refuses the write and names each loss, unless `--force` was
/// given ([renditionGuardForce]). What a command removes from the YAML on
/// purpose (a resolved comment) is never a loss: the YAML of record still
/// held it when the rendition was made.
library;

import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// Whether the commands of this run discard a rendition's unimported review
/// annotations (`--force`): set by a command that parses the switch.
bool renditionGuardForce = false;

/// One review annotation a rendition holds that its YAML of record lacks.
class RenditionReviewLoss {
  /// A loss of [kind] (`answer`, `individualAnswer`, `comment`, `reply`).
  const RenditionReviewLoss({
    required this.kind,
    required this.text,
    this.id,
    this.section,
  });

  /// `answer`, `individualAnswer`, `comment` or `reply`.
  final String kind;

  /// The question id (an answer) or the comment id; null for a comment
  /// without one and for a reply.
  final String? id;

  /// The section the annotation stands in: the id chain of the nearest
  /// heading above it in the rendition (`SBP.REQS.FRE`), or null above the
  /// first heading.
  final String? section;

  /// The answer, comment or reply text, whitespace collapsed.
  final String text;

  /// One report line: kind, id, section and the start of the text.
  String get line {
    final shown = text.length > 60 ? '${text.substring(0, 57)}...' : text;
    return '$kind ${id ?? '(no id)'}'
        '${section == null ? '' : ' in $section'}: $shown';
  }

  /// The loss as JSON.
  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': id,
    'section': section,
    'text': text,
  };
}

/// The review annotations [rendition] (a rendition's text) holds that
/// [record] (its YAML of record, decoded) lacks, in rendition order.
List<RenditionReviewLoss> renditionReviewLosses(
  String rendition,
  SpecDocument record,
) {
  String norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  final yaml = SpecReviewAnnotations(record).list();
  final answers = <String, String>{};
  final individual = <String>{};
  final comments = <String>{};
  final replies = <String>{};
  for (final a in yaml) {
    switch (a.kind) {
      case SpecReviewAnnotationKind.question:
        if (a.id != null) answers[a.id!] = norm(a.answer);
        for (final i in a.answers) {
          individual.add('${a.id} ${i.members.join(',')} ${norm(i.answer)}');
        }
      case SpecReviewAnnotationKind.comment:
        comments.add(norm(a.text));
      case SpecReviewAnnotationKind.mark:
        if (a.comment case final c? when c.trim().isNotEmpty) {
          replies.add(norm(c));
        }
      case SpecReviewAnnotationKind.conflict:
        break;
    }
  }

  final whole = SpecDocument()..setContent('RENDITION/content', rendition);
  final lines = rendition.split('\n');
  String? section(int line) {
    final heading = RegExp(r'^#{1,6} .*?<!--\[([^\]]+)\]-->');
    for (var i = line.clamp(0, lines.length - 1); i >= 0; i--) {
      final m = heading.firstMatch(lines[i]);
      if (m != null) return m.group(1);
    }
    return null;
  }

  final out = <RenditionReviewLoss>[];
  for (final a in SpecReviewAnnotations(whole).list()) {
    switch (a.kind) {
      case SpecReviewAnnotationKind.question:
        final answer = norm(a.answer);
        if (answer.isNotEmpty && answers[a.id] != answer) {
          out.add(
            RenditionReviewLoss(
              kind: 'answer',
              id: a.id,
              section: section(a.line),
              text: answer,
            ),
          );
        }
        for (final i in a.answers) {
          final key = '${a.id} ${i.members.join(',')} ${norm(i.answer)}';
          if (norm(i.answer).isNotEmpty && !individual.contains(key)) {
            out.add(
              RenditionReviewLoss(
                kind: 'individualAnswer',
                id: a.id,
                section: section(a.line),
                text: '${i.members.join(', ')}: ${norm(i.answer)}',
              ),
            );
          }
        }
      case SpecReviewAnnotationKind.comment:
        if (!comments.contains(norm(a.text))) {
          out.add(
            RenditionReviewLoss(
              kind: 'comment',
              id: a.id,
              section: section(a.line),
              text: norm(a.text),
            ),
          );
        }
      case SpecReviewAnnotationKind.mark:
        if (a.comment case final c? when c.trim().isNotEmpty) {
          if (!replies.contains(norm(c))) {
            out.add(
              RenditionReviewLoss(
                kind: 'reply',
                section: section(a.line),
                text: norm(c),
              ),
            );
          }
        }
      case SpecReviewAnnotationKind.conflict:
        break;
    }
  }
  return out;
}

/// The losses writing the rendition at [renditionPath] would cause, given
/// [record], the YAML of record it was made from: none when no rendition
/// is there, or when [renditionGuardForce] is set.
List<RenditionReviewLoss> renditionWriteLosses(
  String renditionPath,
  SpecDocument record,
) {
  if (renditionGuardForce) return const [];
  final f = File(renditionPath);
  if (!f.existsSync()) return const [];
  return renditionReviewLosses(f.readAsStringSync(), record);
}

/// Why the rendition at [renditionPath] is not written, with the remedy.
String renditionGuardMessage(
  String renditionPath,
  String yamlPath,
  List<RenditionReviewLoss> losses,
) =>
    '$renditionPath holds ${losses.length} review annotation(s) its YAML '
    'lacks (${losses.map(_named).join(', ')}); '
    'import them first (tomspecs :spec-import-answers $yamlPath '
    '$renditionPath), or pass --force to discard them';

/// A loss as the refusal names it: kind, id and section.
String _named(RenditionReviewLoss l) =>
    [l.kind, ?l.id, if (l.section != null) 'in ${l.section}'].join(' ');
