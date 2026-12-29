/// What identifies the machines and the people of a workspace, read at run
/// time (never written into the selection), and its replacement by
/// placeholders.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The placeholder of the Tom root (and of every machine's root).
const String tomRootPlaceholder = '/TOM_ROOT';

/// The placeholder of a home folder.
const String homePlaceholder = '/HOME';

/// The placeholder of every e-mail address.
const String emailPlaceholder = 'user@example.com';

/// The identifying strings of a workspace and their placeholders, applied
/// to text by [apply].
class Identities {
  /// Creates the identities from their parts; [hosts] are host names (each
  /// list one machine, its id first), [users] user names and the words of
  /// a person's name, [owners] repository owners, [roots] the absolute
  /// paths of Tom roots, [homes] home folders.
  Identities({
    List<List<String>> hosts = const [],
    List<String> users = const [],
    List<String> owners = const [],
    List<String> roots = const [],
    List<String> homes = const [],
  }) {
    for (final (i, names) in hosts.indexed) {
      for (final n in names) {
        _addWord(n, 'host${i + 1}');
      }
    }
    _numbered(users, 'user');
    _numbered(owners, 'owner');
    for (final r in roots) {
      _addPath(r, tomRootPlaceholder);
    }
    for (final h in homes) {
      _addPath(h, homePlaceholder);
    }
    _words.sort((a, b) => b.$1.length.compareTo(a.$1.length));
    _paths.sort((a, b) => b.$1.length.compareTo(a.$1.length));
  }

  final List<(String, String)> _words = [];
  final List<(String, String)> _paths = [];
  final Map<String, String> _ips = {};

  static final _home = RegExp(r'(?:/Users|/home)/[A-Za-z0-9._-]+');
  static final _winHome = RegExp(r'[A-Za-z]:(\\\\|\\|/)Users(?:\\\\|\\|/)[A-Za-z0-9._-]+');
  // Not an SSH remote (`git@github.com:owner/repo`): no `:` after it.
  static final _email = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}(?![A-Za-z0-9.:-])');
  static final _ipv4 = RegExp(r'(?<![\w.])(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\w.])');

  void _numbered(List<String> names, String prefix) {
    var n = 0;
    final seen = <String, String>{};
    for (final name in names) {
      final key = name.toLowerCase();
      _addWord(name, seen.putIfAbsent(key, () => '$prefix${++n}'));
    }
  }

  void _addWord(String word, String placeholder) {
    final w = word.trim();
    if (w.length < 3 || _words.any((e) => e.$1.toLowerCase() == w.toLowerCase())) return;
    _words.add((w, placeholder));
  }

  void _addPath(String path, String placeholder) {
    final s = path.trim();
    if (s.length < 2 || s == '/' || _paths.any((e) => e.$1 == s)) return;
    _paths.add((s, placeholder));
  }

  /// The words replaced (for the review test), longest first.
  List<String> get words => [for (final w in _words) w.$1];

  /// [text] with every identifying string replaced: roots and home folders,
  /// other home paths, e-mail addresses, IPv4 addresses (numbered in order of
  /// appearance, from 192.0.2.1), then host, user and owner names as whole
  /// words, case-insensitively.
  String apply(String text) {
    var s = text;
    for (final (path, placeholder) in _paths) {
      s = s.replaceAll(path, placeholder);
    }
    s = s.replaceAllMapped(_winHome, (m) => 'C:${m[1]}HOME');
    s = s.replaceAll(_home, homePlaceholder);
    s = s.replaceAll(_email, emailPlaceholder);
    s = s.replaceAllMapped(_ipv4, (m) => _ips.putIfAbsent(m[0]!, () => '192.0.2.${_ips.length + 1}'));
    for (final (word, placeholder) in _words) {
      s = s.replaceAll(
        RegExp('(?<![A-Za-z0-9])${RegExp.escape(word)}(?![A-Za-z0-9])', caseSensitive: false),
        placeholder,
      );
    }
    return s;
  }

  /// The identities of the Tom root [root] and this machine: the hosts,
  /// SSH users, private names, addresses and roots of `.tom/fleet.yaml`, the
  /// owners of the repositories in `repos.yaml`, this machine's host name,
  /// the user, the git identity (name words and e-mail), the home folder,
  /// and [extra] names (comma-separated, e.g. from `AIOMSCRUB_EXTRA`).
  static Identities collect(String root, {Map<String, String>? environment, String? extra}) {
    final env = environment ?? Platform.environment;
    final fleet = _readYaml(p.join(root, '.tom', 'fleet.yaml'));
    final hosts = <List<String>>[];
    final users = <String>[];
    final roots = <String>[root, if (_realPath(root) != root) _realPath(root)];
    final fleetHosts = fleet is Map && fleet['hosts'] is List ? fleet['hosts'] as List : const [];
    for (final h in fleetHosts.whereType<Map>()) {
      final names = <String>['${h['id']}'];
      for (final pattern in (h['hostnames'] as List? ?? const [])) {
        names.addAll('$pattern'.split('*').where((s) => s.isNotEmpty));
      }
      hosts.add(names);
      final ssh = '${h['ssh'] ?? ''}';
      if (ssh.contains('@')) users.add(ssh.split('@').first);
      if (h['root'] is String) roots.add(h['root'] as String);
    }
    final local = Platform.localHostname;
    final localShort = local.split('.').first;
    final localIndex = hosts.indexWhere(
      (names) => names.skip(1).any((n) => localShort.toLowerCase().contains(n.toLowerCase())),
    );
    final localNames = [local, localShort, localShort.toLowerCase()];
    if (localIndex >= 0) {
      hosts[localIndex] = [...localNames, ...hosts[localIndex]];
    } else {
      hosts.add(localNames);
    }
    for (final name in (fleet is Map && fleet['private_names'] is List ? fleet['private_names'] as List : const [])) {
      hosts.add(['$name']);
    }
    final home = env['HOME'] ?? env['USERPROFILE'];
    for (final u in [env['USER'], env['USERNAME'], if (home != null) p.basename(home)]) {
      if (u != null && u.isNotEmpty) users.add(u);
    }
    final gitName = _git(root, 'user.name');
    if (gitName != null) users.addAll(gitName.split(RegExp(r'\s+')));
    final gitEmail = _git(root, 'user.email');
    if (gitEmail != null && gitEmail.contains('@')) {
      users.add(gitEmail.split('@').first);
      users.add(gitEmail.split('@').last.split('.').first);
    }
    if (extra != null) users.addAll(extra.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
    return Identities(hosts: hosts, users: users, owners: _owners(root), roots: roots, homes: [?home]);
  }

  static Object? _readYaml(String path) {
    final f = File(path);
    return f.existsSync() ? loadYaml(f.readAsStringSync()) : null;
  }

  static String _realPath(String path) {
    try {
      return Directory(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return path;
    }
  }

  static String? _git(String root, String key) {
    try {
      final r = Process.runSync('git', ['config', key], workingDirectory: root);
      final out = '${r.stdout}'.trim();
      return r.exitCode == 0 && out.isNotEmpty ? out : null;
    } on ProcessException {
      return null;
    }
  }

  /// The owners of the workspace's own repositories: the URLs of the root's
  /// and the cloned workspaces' `repos.yaml`, upstream clones and forks left
  /// out (their owners are public projects).
  static List<String> _owners(String root) {
    final owners = <String>{};
    final owner = RegExp(r'github\.com[:/]([^/\s]+)/');
    final pending = [p.join(root, 'repos.yaml')];
    while (pending.isNotEmpty) {
      final repos = _readYaml(pending.removeLast());
      final entries = repos is Map && repos['repos'] is List ? repos['repos'] as List : const [];
      for (final r in entries.whereType<Map>()) {
        if (r['kind'] == 'workspace') pending.add(p.join(root, '${r['path']}', 'repos.yaml'));
        if (r['kind'] == 'upstream' || r['kind'] == 'fork') continue;
        final m = owner.firstMatch('${r['url'] ?? ''}');
        if (m != null) owners.add(m[1]!);
      }
    }
    return owners.toList()..sort();
  }
}
