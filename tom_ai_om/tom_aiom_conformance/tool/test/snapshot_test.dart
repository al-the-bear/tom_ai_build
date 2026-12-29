// The snapshot: the selection, a run on a synthetic root (deterministic:
// a second run gives identical bytes), --check, and the review of the
// committed fixtures against this machine's identities.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_scrub/tom_aiom_scrub.dart';

const _selection = '''
freeTextKeys: [title, notes]
files:
  - {source: _ai/quests/q/todos.q.todo.yaml, target: pom/todo/own.todo.yaml}
  - {source: "_ai/queue/{host}_entry.queue.yaml", target: pom/queue_entry/entry.queue.yaml}
  - {source: _ai/s.session.json, target: pom/session/s.session.json}
''';

Directory _syntheticRoot() {
  final root = Directory.systemTemp.createTempSync('aiomscrub_root_');
  void write(String rel, String text) => File(p.join(root.path, rel))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  write('.tom/tom_root.yaml', 'version: 1\n');
  write(
    '.tom/fleet.yaml',
    'hosts:\n  - id: station\n    hostnames: ["station*"]\n    ssh: jdoe@10.1.2.3\n    root: /srv/tomroot\n',
  );
  write(
    '_ai/quests/q/todos.q.todo.yaml',
    'todos:\n  - id: q1\n    title: Build on station by Jane\n    notes: |-\n      Ask jdoe.\n    status: open\n',
  );
  write('_ai/queue/station_entry.queue.yaml', 'meta:\n  host: station\nnotes: Started at /srv/tomroot/_ai\n');
  write('_ai/s.session.json', '{\n  "basedOn": "default@station"\n}\n');
  return root;
}

Identities _ids(String root) =>
    Identities.collect(root, environment: {'HOME': '/Users/jdoe', 'USER': 'jdoe'}, extra: 'Jane');

void main() {
  test('AIOMSCRUB-SN-1: the selection names model, concept and file; a target chosen twice is refused', () {
    final s = Selection.parse(_selection);
    expect(s.freeTextKeys, {'title', 'notes'});
    expect(s.entries.map((e) => e.format), ['yaml', 'yaml', 'json']);
    expect(() => Selection.parse('freeTextKeys: []\nfiles:\n  - {source: a, target: x.yaml}\n'), throwsFormatException);
    expect(
      () => Selection.parse(
        'freeTextKeys: []\nfiles:\n  - {source: a, target: m/c/x.yaml}\n  - {source: b, target: m/c/x.yaml}\n',
      ),
      throwsFormatException,
    );
  });

  test('AIOMSCRUB-SN-2: a snapshot of the same input is byte-identical, and --check then finds nothing stale', () {
    final root = _syntheticRoot();
    final a = Directory.systemTemp.createTempSync('aiomscrub_a_');
    final b = Directory.systemTemp.createTempSync('aiomscrub_b_');
    addTearDown(() {
      for (final d in [root, a, b]) {
        d.deleteSync(recursive: true);
      }
    });
    final selection = Selection.parse(_selection);
    final ra = takeSnapshot(
      root: root.path,
      fixturesDir: a.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'station',
    );
    final rb = takeSnapshot(
      root: root.path,
      fixturesDir: b.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'station',
    );
    expect(ra.problems, isEmpty);
    expect(ra.written, [
      'pom/todo/own.todo.yaml',
      'pom/queue_entry/entry.queue.yaml',
      'pom/session/s.session.json',
      'snapshot.json',
    ]);
    for (final t in ra.written) {
      expect(File(p.join(b.path, t)).readAsBytesSync(), File(p.join(a.path, t)).readAsBytesSync(), reason: t);
    }
    final check = takeSnapshot(
      root: root.path,
      fixturesDir: a.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'station',
      check: true,
    );
    expect(check.ok, isTrue);
    expect(check.stale, isEmpty);
    expect(check.unchanged, hasLength(4));
    expect(rb.ok, isTrue);

    final all = [for (final t in ra.written) File(p.join(a.path, t)).readAsStringSync()].join('\n');
    for (final word in ['station', 'jdoe', 'Jane', '10.1.2.3', '/srv/tomroot']) {
      expect(all, isNot(contains(word)), reason: word);
    }
    expect(File(p.join(a.path, 'pom/queue_entry/entry.queue.yaml')).readAsStringSync(), contains('host: host1'));
    expect(
      jsonDecode(File(p.join(a.path, 'snapshot.json')).readAsStringSync())['files'][1]['source'],
      '_ai/queue/{host}_entry.queue.yaml',
    );
  });

  test('AIOMSCRUB-SN-3: a changed fixture is stale under --check; a missing source is a problem', () {
    final root = _syntheticRoot();
    final out = Directory.systemTemp.createTempSync('aiomscrub_c_');
    addTearDown(() {
      root.deleteSync(recursive: true);
      out.deleteSync(recursive: true);
    });
    final selection = Selection.parse(_selection);
    takeSnapshot(
      root: root.path,
      fixturesDir: out.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'station',
    );
    File(p.join(out.path, 'pom/todo/own.todo.yaml')).writeAsStringSync('edited\n');
    final check = takeSnapshot(
      root: root.path,
      fixturesDir: out.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'station',
      check: true,
    );
    expect(check.stale, ['pom/todo/own.todo.yaml']);
    expect(check.ok, isFalse);
    final missing = takeSnapshot(
      root: root.path,
      fixturesDir: out.path,
      selection: selection,
      identities: _ids(root.path),
      host: 'other',
      check: true,
    );
    expect(missing.problems.single, startsWith('pom/queue_entry/entry.queue.yaml: no source'));
  });

  test('AIOMSCRUB-SN-4: the committed fixtures hold none of this machine\'s identities', () {
    final toolDir = Directory.current.path;
    final fixtures = p.join(toolDir, '..', 'fixtures');
    final root = findTomRoot(toolDir);
    if (root == null || !File(p.join(fixtures, snapshotManifest)).existsSync()) {
      markTestSkipped('no Tom root or no snapshot here');
      return;
    }
    final ids = Identities.collect(root, extra: Platform.environment['AIOMSCRUB_EXTRA']);
    // Short names can occur by chance in text of the same shape; names of
    // five letters and more cannot in practice.
    final words = ids.words.where((w) => w.length >= 5).toList();
    final found = <String>[];
    for (final f in Directory(fixtures).listSync(recursive: true).whereType<File>()) {
      final text = f.readAsStringSync();
      for (final w in words) {
        if (RegExp('(?<![A-Za-z0-9])${RegExp.escape(w)}(?![A-Za-z0-9])', caseSensitive: false).hasMatch(text)) {
          found.add('${p.relative(f.path, from: fixtures)}: a ${w.length}-letter identity');
        }
      }
      if (text.contains(root)) found.add('${p.relative(f.path, from: fixtures)}: the Tom root');
    }
    expect(found, isEmpty);
  });
}
