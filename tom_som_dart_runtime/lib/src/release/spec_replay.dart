// A replay: another line's released release run again as a new patch
// release, once the release that receives it is past Phase 3
// (`tom_specs_release_cycles.md` §RCY-PAR-REP): [replay], and the debt
// recorded before it ([oweReplay], [owedReplayStates]).
//
// A part of the team review merge's library, beside the take-in: it writes
// the release part's lists through the same helpers.
part of '../spec_review_merge.dart';

/// Why [replay] or [oweReplay] refuses.
enum SpecReplayRefusalCode {
  /// A release document holds no release (`PRM`).
  prmInvalid,

  /// The release replayed, or the release the replay is set up on, is not
  /// released.
  notReleased,

  /// The releases are releases of different products.
  productMismatch,

  /// The release that receives the replay took the version in already.
  alreadyTakenIn,

  /// Results flow forward only ([takeInFlowsForward]): a patch or emergency
  /// into the minor of its line, the production line into a major.
  wrongDirection,

  /// A selected item is no item of the replayed release, or one it dropped
  /// or moved.
  unknownItem,

  /// The replayed release has no item left to replay.
  nothingToReplay,

  /// A patch release takes no item of the category
  /// ([kReleaseCategoryTable]): the item is planned by hand.
  kindRefusesCategory,

  /// The release that owes the replay is no longer in work (`released` or
  /// `withdrawn`): nothing is written into a released folder.
  notInWork,
}

/// A refused replay: nothing is written.
class SpecReplayRefusal implements Exception {
  /// Why.
  final SpecReplayRefusalCode code;

  /// What it concerns, when one thing: a version, a change item.
  final String? concerns;

  /// In words.
  final String message;

  /// Creates a refusal.
  const SpecReplayRefusal(this.code, this.message, {this.concerns});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'concerns': concerns,
    'message': message,
  };

  @override
  String toString() => '${code.name}: $message';
}

/// One item set up by a replay.
class SpecReplayedItem {
  /// The new item's id in the replay's change set.
  final String item;

  /// The item it replays, `<version>:CHI-ITEM-<n>`.
  final String replaces;

  /// Its title and category, copied.
  final String? title, category;

  /// Every part.
  const SpecReplayedItem({
    required this.item,
    required this.replaces,
    this.title,
    this.category,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'item': item,
    'replaces': replaces,
    'title': title,
    'category': category,
  };
}

/// What [replay] sets up: the new patch release folder, its `PRM` holding
/// the replayed items and the version in its `replays`.
class SpecReplayResult {
  /// The new release folder ([createReleaseFolder]); its `prm` holds the
  /// change set and the `replays` entry.
  final SpecReleaseFolder folder;

  /// The version replayed.
  final String replayed;

  /// The items set up, in the replayed release's order.
  final List<SpecReplayedItem> items;

  /// Every part.
  const SpecReplayResult({
    required this.folder,
    required this.replayed,
    required this.items,
  });

  /// The canonical JSON form (without the documents).
  Map<String, Object?> toJson() => {
    'folder': folder.toJson(),
    'replayed': replayed,
    'items': [for (final i in items) i.toJson()],
  };
}

/// What [oweReplay] records.
class SpecOweReplayResult {
  /// The release document with the owed replay recorded; unchanged when it
  /// was owed already.
  final SpecDocument prm;

  /// The version owed a replay.
  final String version;

  /// The entry's id (`OWEREP-OWED-<n>`): the new one, or the one recording
  /// the debt already.
  final String entry;

  /// Whether the debt was recorded already: nothing new written.
  final bool alreadyOwed;

  /// Every part.
  const SpecOweReplayResult({
    required this.prm,
    required this.version,
    required this.entry,
    required this.alreadyOwed,
  });

  /// The canonical JSON form (without the document).
  Map<String, Object?> toJson() => {
    'version': version,
    'entry': entry,
    'alreadyOwed': alreadyOwed,
  };
}

/// An owed replay and whether it is settled.
class SpecOwedReplayState {
  /// The entry recording the debt.
  final SpecOwedReplay owed;

  /// The release documents of the product whose `replays` name the version
  /// (by their names), in the order given; empty while it is open.
  final List<String> settledBy;

  /// Every part.
  const SpecOwedReplayState(this.owed, this.settledBy);

  /// Whether some release document of the product replays the version.
  bool get settled => settledBy.isNotEmpty;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'owed': owed.toJson(),
    'settled': settled,
    'settledBy': settledBy,
  };
}

/// Sets up a replay of the released release [items] as a new patch release
/// on the released release [onto] (`tom_specs_release_cycles.md`
/// §RCY-PAR-REP): the release folder [createReleaseFolder] creates from
/// [onto] (kind `patch`, base the version of [onto], [line] default that of
/// [onto]; [version], [releases] and [prmName] as it takes them), whose
/// change set gets one item per item of [items] — the ones named by
/// [select], else every item it did not drop or move — with title,
/// category and links copied, `replaces: <items version>:<item>`, status
/// `proposed` and no todo (the todos are filed by the caller); its `PRM`
/// gets the version of [items] in its `replays`, and with a [date] its
/// first revision entry ([createReleaseFolder]).
///
/// Refused ([SpecReplayRefusal], nothing set up): `prmInvalid`,
/// `notReleased` ([items] or [onto]), `productMismatch`, `alreadyTakenIn`
/// ([onto] took the version in), `wrongDirection`, `unknownItem` (a
/// selected item), `nothingToReplay`, `kindRefusesCategory` (a replayed
/// item a patch does not take, named); and the release folder's refusals
/// ([SpecReleaseFolderRefusal]).
SpecReplayResult replay(
  SpecModel model, {
  required SpecDocument items,
  required SpecReleaseFolderBase onto,
  required String version,
  String? line,
  List<String>? select,
  List<SpecRelease> releases = const <SpecRelease>[],
  String? prmName,
  SpecSchemaResolver? schemas,
  String? date,
  String? author,
}) {
  final from = _releaseOf(model, items, 'the replayed release');
  final into = _releaseOf(model, onto.prm, 'the release replayed onto');
  _checkReceives(from, into, 'replayed onto');
  if (into.release.status != 'released') {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.notReleased,
      'the release replayed onto ${into.label} is '
      '${into.release.status ?? 'without a status'}, not released; a replay '
      'is set up on a released release',
      concerns: into.release.version,
    );
  }

  final fromVersion = from.release.version!;
  final replayable = [
    for (final i in from.changeItems)
      if (!kLeftItemStatuses.contains(i.status)) i,
  ];
  final List<SpecChangeItem> chosen;
  if (select == null) {
    chosen = replayable;
  } else {
    chosen = [];
    for (final id in select) {
      final item = replayable.where((i) => i.id == id).firstOrNull;
      if (item == null) {
        throw SpecReplayRefusal(
          SpecReplayRefusalCode.unknownItem,
          '$id is no item ${from.label} delivered'
          '${from.changeItems.any((i) => i.id == id) ? ' (dropped or moved)' : ''}',
          concerns: id,
        );
      }
      if (!chosen.contains(item)) chosen.add(item);
    }
  }
  if (chosen.isEmpty) {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.nothingToReplay,
      '${from.label} has no item to replay',
      concerns: fromVersion,
    );
  }
  for (final i in chosen) {
    if (releaseCategoryCondition('patch', i.category ?? '') == null) {
      throw SpecReplayRefusal(
        SpecReplayRefusalCode.kindRefusesCategory,
        'a patch release takes no ${i.category ?? 'uncategorised'} item: '
        '$fromVersion:${i.id} is planned by hand',
        concerns: '$fromVersion:${i.id}',
      );
    }
  }

  final folder = createReleaseFolder(
    model,
    product: into.release.product!,
    version: version,
    kind: 'patch',
    line: line ?? into.release.line,
    base: onto,
    releases: releases,
    prmName: prmName,
    schemas: schemas,
    date: date,
    author: author,
  );

  final prm = folder.prm;
  final fresh = _releaseOf(model, prm, 'the new release');
  final setUp = <SpecReplayedItem>[];
  var n = 0;
  for (final i in fresh.changeItems) {
    final m = RegExp(r'^CHI-ITEM-([1-9][0-9]*)$').firstMatch(i.id);
    if (m != null && int.parse(m.group(1)!) > n) n = int.parse(m.group(1)!);
  }
  for (final i in chosen) {
    final id = 'CHI-ITEM-${++n}';
    final path = prm.addListItem(fresh.changeSetPath, sectionId: id);
    final form = '$path/content';
    if (i.title != null) prm.setHeadline(path, i.title!);
    for (final field in ['category', 'features', 'requirements', 'stages']) {
      final value = items.formField(i.formPath, field);
      if (value != null && value.isNotEmpty) {
        prm.setFormField(form, field, value);
      }
    }
    final replaces = '$fromVersion:${i.id}';
    prm
      ..setFormField(form, 'status', 'proposed')
      ..setFormField(form, 'replaces', replaces);
    setUp.add(
      SpecReplayedItem(
        item: id,
        replaces: replaces,
        title: i.title,
        category: i.category,
      ),
    );
  }
  _addReleaseEntry(
    model,
    prm,
    'replays',
    '${_capitalised(from.release.kind)} $fromVersion replayed',
    {'version': fromVersion},
  );
  return SpecReplayResult(folder: folder, replayed: fromVersion, items: setUp);
}

/// Records in the release document [release] of a release in work that it
/// owes a replay of the released release [items] (the event of a release
/// tagged on another line, received once [release] had passed Phase 3):
/// an entry `{version, date}` in its `owedReplays`. A version owed already
/// answers [SpecOweReplayResult.alreadyOwed] and changes nothing.
///
/// Refused ([SpecReplayRefusal], nothing written): `prmInvalid`,
/// `notReleased` ([items]), `notInWork` ([release] released or withdrawn),
/// `productMismatch`, `alreadyTakenIn`, `wrongDirection`.
SpecOweReplayResult oweReplay(
  SpecModel model, {
  required SpecDocument release,
  required SpecDocument items,
  String? date,
}) {
  final from = _releaseOf(model, items, 'the replayed release');
  final into = _releaseOf(model, release, 'the release in work');
  final status = into.release.status;
  if (status == 'released' || status == 'withdrawn') {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.notInWork,
      '${into.label} is $status; nothing is written into a released folder',
      concerns: into.release.version,
    );
  }
  _checkReceives(from, into, 'owing the replay');
  final version = from.release.version!;
  for (final o in into.release.owedReplays) {
    if (o.version == version) {
      return SpecOweReplayResult(
        prm: release,
        version: version,
        entry: o.id,
        alreadyOwed: true,
      );
    }
  }
  final prm = SpecDocument()..loadJson(release.toJson());
  prm.embeddedBinding = release.embeddedBinding;
  final path = _addReleaseEntry(
    model,
    prm,
    'owedReplays',
    'Replay of ${_capitalised(from.release.kind).toLowerCase()} $version owed',
    {'version': version, 'date': date},
  );
  return SpecOweReplayResult(
    prm: prm,
    version: version,
    entry: prm.itemSectionId(path) ?? path.split('/').last,
    alreadyOwed: false,
  );
}

/// The owed replays of [release], each settled once a release document of
/// its product among [product] names the version in its `replays`
/// (documents of other products are ignored).
List<SpecOwedReplayState> owedReplayStates(
  SpecRelease release,
  Iterable<SpecRelease> product,
) => [
  for (final o in release.release.owedReplays)
    SpecOwedReplayState(o, [
      for (final r in product)
        if (r.release.product == release.release.product &&
            r.release.replays.any((p) => p.version == o.version))
          r.prmName,
    ]),
];

/// The release of [prm], refused as `prmInvalid` when it holds none or no
/// version.
SpecRelease _releaseOf(SpecModel model, SpecDocument prm, String what) {
  SpecRelease? r;
  try {
    r = specReleaseOfPrm(model, prm);
  } on SpecDocumentSetError {
    r = null;
  }
  if (r == null || (r.release.version ?? '').isEmpty) {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.prmInvalid,
      '$what has no release document (PRM) with a version',
    );
  }
  return r;
}

/// The checks of a release [from] received by [into] by replay: [from]
/// released, one product, not taken in, flowing forward.
void _checkReceives(SpecRelease from, SpecRelease into, String what) {
  final version = from.release.version!;
  if (from.release.status != 'released') {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.notReleased,
      'the replayed release ${from.label} is '
      '${from.release.status ?? 'without a status'}, not released',
      concerns: version,
    );
  }
  if (from.release.product != into.release.product) {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.productMismatch,
      '${from.label} and ${into.label} are releases of different products',
      concerns: from.release.product,
    );
  }
  if (into.release.takenIn.any((t) => t.version == version)) {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.alreadyTakenIn,
      '${into.label} took $version in already',
      concerns: version,
    );
  }
  if (!takeInFlowsForward(from.release, into.release)) {
    throw SpecReplayRefusal(
      SpecReplayRefusalCode.wrongDirection,
      'results flow forward only: ${from.release.kind ?? 'a release'} '
      '$version does not flow into ${into.release.kind ?? 'release'} '
      '${into.release.version} ($what)',
      concerns: version,
    );
  }
}

String _capitalised(String? kind) {
  final k = kind == null || kind.isEmpty ? 'release' : kind;
  return '${k[0].toUpperCase()}${k.substring(1)}';
}
