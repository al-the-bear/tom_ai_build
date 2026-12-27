/// The release options of the writing commands — `:spec-backfill`,
/// `:spec-prefill`, `:spec-derive-fields`, `:spec-rename-id` and
/// `:spec-import-answers`: `--prm <file>` (the release document of the
/// release folder the documents belong to), `--change-items <ids>` and
/// `--allow-released` (SOM §11.9.3, *Release change marks*).
///
/// Without `--prm` nothing is marked. With it, the command writes
/// release change marks naming the change items when the release is in work
/// and not the initial development (`specChangeMode`); a released or
/// withdrawn release refuses every write unless `--allow-released`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

import 'spec_load_cache.dart';

/// A release option given wrong: printed as a usage error, exit 2.
class SpecReleaseOptionError implements Exception {
  /// What is wrong.
  final String message;

  /// Creates the error.
  const SpecReleaseOptionError(this.message);

  @override
  String toString() => message;
}

/// The help texts of the three options, by name.
const Map<String, String> specReleaseOptionHelp = {
  'prm':
      'The release document (PRM) of the release the documents belong to: '
      'in a release in work its changes are written as release change marks '
      'naming --change-items. Without it nothing is marked.',
  'change-items':
      'The change items the write serves (CHI-ITEM-<n> or '
      '<version>:CHI-ITEM-<n>, comma-separated); required with an in-work, '
      'non-initial --prm.',
  'allow-released':
      "Write a released or withdrawn release's documents anyway (plain).",
};

/// Adds `--prm`, `--change-items` and `--allow-released` to [p].
void addReleaseOptions(ArgParser p) => p
  ..addOption('prm', help: specReleaseOptionHelp['prm'], valueHelp: 'file')
  ..addOption(
    'change-items',
    help: specReleaseOptionHelp['change-items'],
    valueHelp: 'ids',
  )
  ..addFlag(
    'allow-released',
    help: specReleaseOptionHelp['allow-released'],
    negatable: false,
  );

/// The write context of a command given [prmPath] (`--prm`), [changeItems]
/// (`--change-items`) and [allowReleased] (`--allow-released`): null when
/// the writes are plain — no `--prm`, or a release that does not mark
/// ([specChangeMode]) — else the context naming the change items, with
/// [author] and [at] for the attribution tokens.
///
/// Throws a [SpecReleaseOptionError] for `--change-items` without `--prm`,
/// a missing file or one that is no release document; a [SpecChangeRefusal]
/// for a released or withdrawn release (`releasedFolder`), a marking release
/// without `--change-items` (`noActiveChangeItems`) and items that are not
/// change items (`changeItemInvalid`).
SpecChangeContext? specReleaseContext(
  SpecModel model, {
  String? prmPath,
  String? changeItems,
  bool allowReleased = false,
  String? author,
  String? at,
}) {
  if (prmPath == null) {
    if (changeItems != null) {
      throw const SpecReleaseOptionError(
        '--change-items needs --prm, the release they are items of',
      );
    }
    if (allowReleased) {
      throw const SpecReleaseOptionError(
        '--allow-released needs --prm, the release it allows',
      );
    }
    return null;
  }
  final file = File(prmPath);
  if (!file.existsSync()) {
    throw SpecReleaseOptionError('no such file: $prmPath');
  }
  final text = file.readAsStringSync();
  final SpecDocument prm;
  try {
    prm = prmPath.endsWith('.md')
        ? SpecDocument.fromMarkdown(text, model).document
        : decodeSpecYaml(
            text,
            identical(model, somSpecModel)
                ? specMetaTree('D14ProductReleaseManagement')
                : buildSomMetaTree(
                    model,
                    rootType: 'D14ProductReleaseManagement',
                  ),
          ).document;
  } on Object catch (x) {
    throw SpecReleaseOptionError('$prmPath does not read as a PRM: $x');
  }
  final release = specReleaseOfPrm(model, prm);
  if (release == null) {
    throw SpecReleaseOptionError('$prmPath is no release document (PRM)');
  }
  if (specChangeMode(release, allowReleased: allowReleased) ==
      SpecChangeMode.plain) {
    return null;
  }
  final items = [
    for (final s in (changeItems ?? '').split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];
  if (items.isEmpty) {
    throw SpecChangeRefusal(
      SpecChangeRefusalCode.noActiveChangeItems,
      'the release ${release.label} is in work and marks its changes; name '
      'the change items the write serves with --change-items',
    );
  }
  final problem = changesProblem(items);
  if (problem != null) {
    throw SpecChangeRefusal(
      SpecChangeRefusalCode.changeItemInvalid,
      '--change-items is not a list of change items: $problem',
    );
  }
  return SpecChangeContext(items, author: author, at: at);
}
