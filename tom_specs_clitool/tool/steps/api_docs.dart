// The generated API reference of the eighteen SOM language packages
// (tom_specs_documentation_standard.md §5) and the eight documentation
// generators behind it (som_toolchains.md, "Documentation generation"); a D4rt
// step script of this package's pipelines (buildkit.yaml `pipelines:`):
//
//   buildkit :pipeline api-references            # every package's build/api_doc/
//   buildkit :pipeline doc-generators            # report; fails when one is missing
//   buildkit :pipeline doc-generators-install    # install what is missing
//   buildkit :pipeline doc-generators-install-dry-run  # print the install commands
//   buildkit :pipeline doc-generators-markdown   # the som_toolchains.md table
//
// `generate` writes each package's reference into its gitignored
// `build/api_doc/`; it is never committed (1.8 GB over the eighteen, every byte
// regenerated from source). A package whose generator is not installed is
// SKIPPED with the reason, never silently: the summary cannot read "all done"
// while one was skipped, and API_DOCS_STRICT=1 makes a skip a failure.
// API_DOCS_TARGETS (space-separated, e.g. `dart_v0 go_runtime`) narrows the
// run; TYPEDOC_VERSION overrides the pinned typedoc.
//
// `provision` reports the generators, and with `--install` installs the two
// that are real work: pdoc and doxygen. The other six ship with a toolchain the
// host needs anyway, and typedoc is never installed (npx runs the pinned one).
// pdoc imports the module it documents, so the interpreter behind it must have
// PyYAML and be Python >= 3.13: below 3.13 inspect.findsource re-parses the
// whole module for every class, and a facade of ~4,000 classes then takes
// hours (measured on bomber: over 2h39m on 3.12, 1m48s on 3.13). The report
// names that interpreter, since the pdoc version alone cannot tell a working
// install from one that fails or never finishes. It reports by default and
// installs only when asked: asking a question must not change a host.
//
// Both modes resolve the generators on one PATH (the shell's, plus what a
// non-interactive shell hides): ~/.cargo/bin and the Go tarball, Node from nvm,
// Dart from a Flutter checkout when none is on PATH, and javadoc from JDK 21 by
// preference (Homebrew's openjdk@21 is keg-only, so a platform javadoc shim
// for another major would otherwise win).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/scripting.dart';

const String defaultTypedocVersion = '0.28.15';

const List<String> languages = [
  'dart',
  'python',
  'javascript',
  'typescript',
  'go',
  'rust',
  'java',
  'c',
  'cpp',
];

Future<void> step(StepContext c) async {
  final mode = c.args.isEmpty ? 'generate' : c.args.first;
  final options = c.args.skip(1).toList();
  final path = toolchainPath();
  if (mode == 'generate') {
    await generate(c, path);
  } else if (mode == 'provision') {
    await provision(c, path, options);
  } else {
    throw 'api_docs: unknown mode "$mode" (generate, provision)';
  }
}

// --- PATH ------------------------------------------------------------------

/// The PATH the generators are looked up on: the process's, with the folders
/// a non-interactive shell does not have, and JDK 21's bin first.
String toolchainPath() {
  final env = Platform.environment;
  final home = env['HOME'] ?? '';
  final dirs = (env['PATH'] ?? '')
      .split(':')
      .where((d) => d.isNotEmpty)
      .toList();
  void append(String dir) {
    if (!dirs.contains(dir) && Directory(dir).existsSync()) dirs.add(dir);
  }

  for (final extra in [
    '$home/.cargo/bin',
    '/usr/local/go/bin',
    '$home/.local/go/bin',
    '/opt/homebrew/bin',
    '$home/.local/bin',
  ]) {
    append(extra);
  }
  if (findOn('npx', dirs) == null) {
    final nvm = Directory('${env['NVM_DIR'] ?? '$home/.nvm'}/versions/node');
    if (nvm.existsSync()) {
      final versions =
          nvm
              .listSync()
              .whereType<Directory>()
              .map((d) => p.basename(d.path))
              .toList()
            ..sort(compareVersions);
      if (versions.isNotEmpty &&
          File('${nvm.path}/${versions.last}/bin/npx').existsSync()) {
        append('${nvm.path}/${versions.last}/bin');
      }
    }
  }
  if (findOn('dart', dirs) == null) {
    final candidates = <String>[
      if (env['DART_SDK'] != null) '${env['DART_SDK']}/bin',
      if (env['FLUTTER_ROOT'] != null) '${env['FLUTTER_ROOT']}/bin',
      '$home/development/flutter/bin',
      '$home/Desktop/development/flutter/bin',
      '$home/flutter/bin',
      '/opt/flutter/bin',
      '/srv/flutter/flutter/bin',
      '/usr/lib/dart/bin',
    ];
    final flutter = findOn('flutter', dirs);
    if (flutter != null) candidates.insert(0, p.dirname(flutter));
    for (final d in candidates) {
      if (File('$d/dart').existsSync()) {
        append(d);
        break;
      }
    }
  }
  String? javadoc21;
  for (final cand in [
    '/opt/homebrew/opt/openjdk@21/bin',
    '/usr/lib/jvm/java-21-openjdk-amd64/bin',
    '/usr/lib/jvm/java-21-openjdk/bin',
  ]) {
    if (File('$cand/javadoc').existsSync()) {
      javadoc21 = cand;
      break;
    }
  }
  if (javadoc21 == null) {
    final home21 = javaHome('21');
    if (home21 != null && File('$home21/bin/javadoc').existsSync()) {
      javadoc21 = '$home21/bin';
    }
  }
  if (javadoc21 != null) {
    dirs.remove(javadoc21);
    dirs.insert(0, javadoc21);
  } else if (findOn('javadoc', dirs) == null) {
    final anyHome = javaHome(null);
    if (anyHome != null && File('$anyHome/bin/javadoc').existsSync()) {
      dirs.insert(0, '$anyHome/bin');
    }
  }
  return dirs.join(':');
}

/// macOS's java_home for [version] (any version when null), or null.
String? javaHome(String? version) {
  if (!File('/usr/libexec/java_home').existsSync()) return null;
  final r = Process.runSync('/usr/libexec/java_home', [
    if (version != null) ...['-v', version],
  ]);
  final out = '${r.stdout}'.trim();
  return r.exitCode == 0 && out.isNotEmpty ? out : null;
}

/// The executable [name] on [dirs], or null.
String? findOn(String name, List<String> dirs) {
  for (final d in dirs) {
    if (File('$d/$name').existsSync()) return '$d/$name';
  }
  return null;
}

/// The executable [name] on [path], or null.
String? which(String name, String path) =>
    findOn(name, path.split(':').where((d) => d.isNotEmpty).toList());

/// Orders version folder names (`v22.22.3`) numerically.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .replaceAll(RegExp(r'[^0-9.]'), '')
      .split('.')
      .where((s) => s.isNotEmpty)
      .map(int.parse)
      .toList();
  final x = parts(a);
  final y = parts(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

/// Runs [exe] with [args] in [dir] on [path]; answers the exit code and the
/// last lines of its output.
Map<String, Object> run(
  String exe,
  List<String> args,
  String dir,
  String path, {
  Map<String, String> env = const {},
}) {
  final r = Process.runSync(
    exe,
    args,
    workingDirectory: dir,
    environment: {'PATH': path, ...env},
  );
  final text = '${r.stdout}\n${r.stderr}'.trim().split('\n');
  final tail = text.length > 5 ? text.sublist(text.length - 5) : text;
  return {'code': r.exitCode, 'tail': tail.join(' | ')};
}

// --- generate ----------------------------------------------------------------

Future<void> generate(StepContext c, String path) async {
  final aiBuild = p.dirname(c.folder);
  final typedoc =
      Platform.environment['TYPEDOC_VERSION'] ?? defaultTypedocVersion;
  final strict = Platform.environment['API_DOCS_STRICT'] == '1';
  final selected = (Platform.environment['API_DOCS_TARGETS'] ?? '')
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  final targets = <String>[];
  for (final lang in languages) {
    targets.add('${lang}_runtime');
    targets.add('${lang}_v0');
  }
  final chosen = selected.isEmpty ? targets : selected;
  final rows = <String>[];
  var failed = 0;
  var skipped = 0;
  for (final target in chosen) {
    c.log('== $target ==');
    final dir = '$aiBuild/tom_som_$target';
    final lang = target.substring(0, target.lastIndexOf('_'));
    if (!Directory(dir).existsSync()) {
      rows.add('$target MISSING no such package');
      failed++;
      continue;
    }
    // [status, detail]: OK, SKIP (generator absent) or FAIL.
    final result = generateFor(lang, dir, aiBuild, path, typedoc);
    var status = result[0];
    if (status == 'SKIP' && strict) status = 'FAIL';
    if (status == 'SKIP') skipped++;
    if (status == 'FAIL') failed++;
    rows.add('$target $status ${result[1]}');
  }
  c.log('');
  c.log('== API reference summary ==');
  for (final r in rows) {
    c.log('  $r');
  }
  if (failed > 0) {
    throw 'api_docs: $failed package(s) failed, $skipped skipped';
  }
  if (skipped > 0) {
    c.log(
      'INCOMPLETE: $skipped package(s) skipped (a generator is not '
      'installed; buildkit :pipeline doc-generators names it).',
    );
  } else {
    c.log('All ${rows.length} references written to build/api_doc/.');
  }
}

/// Generates [dir]'s reference; answers [status, detail].
List<String> generateFor(
  String lang,
  String dir,
  String aiBuild,
  String path,
  String typedoc,
) {
  if (lang == 'dart') return genDart(dir, path);
  if (lang == 'python') return genPython(dir, aiBuild, path);
  if (lang == 'javascript' || lang == 'typescript') {
    return genTypedoc(dir, path, typedoc);
  }
  if (lang == 'go') return genGo(dir, path);
  if (lang == 'rust') return genRust(dir, path);
  if (lang == 'java') return genJava(dir, path);
  if (lang == 'c' || lang == 'cpp') return genDoxygen(dir, path);
  return ['FAIL', 'unknown language'];
}

List<String> outcome(Map<String, Object> r, String what) => r['code'] == 0
    ? ['OK', 'build/api_doc']
    : ['FAIL', '$what exited ${r['code']}: ${r['tail']}'];

List<String> genDart(String dir, String path) {
  final dart = which('dart', path);
  if (dart == null) return ['SKIP', 'dart not on PATH'];
  if (!File('$dir/.dart_tool/package_config.json').existsSync()) {
    final got = run(dart, ['pub', 'get'], dir, path);
    if (got['code'] != 0) return outcome(got, 'dart pub get');
  }
  return outcome(
    run(dart, ['doc', '--output', 'build/api_doc'], dir, path),
    'dart doc',
  );
}

List<String> genPython(String dir, String aiBuild, String path) {
  final pdoc = which('pdoc', path);
  if (pdoc == null) return ['SKIP', 'pdoc not installed (pip install pdoc)'];
  final modules = <String>[];
  for (final e in Directory(dir).listSync()) {
    final name = p.basename(e.path);
    if (e is Directory &&
        File('${e.path}/__init__.py').existsSync() &&
        !['build', 'tests', 'dist'].contains(name) &&
        !name.endsWith('.egg-info')) {
      modules.add(name);
    }
    if (e is File && name.startsWith('tom_som_') && name.endsWith('.py')) {
      modules.add(name.substring(0, name.length - 3));
    }
  }
  modules.sort();
  if (modules.isEmpty) return ['FAIL', 'no importable python module found'];
  final pythonPath = [
    dir,
    '$aiBuild/tom_som_python_runtime',
    if (Platform.environment['PYTHONPATH'] != null)
      Platform.environment['PYTHONPATH']!,
  ].join(':');
  return outcome(
    run(
      pdoc,
      ['-o', 'build/api_doc', ...modules],
      dir,
      path,
      env: {'PYTHONPATH': pythonPath},
    ),
    'pdoc',
  );
}

List<String> genTypedoc(String dir, String path, String typedocVersion) {
  final npx = which('npx', path);
  if (npx == null) return ['SKIP', 'npx not on PATH (Node.js not installed)'];
  final entry = typedocEntry(dir);
  if (entry == null) return ['FAIL', 'no entry point found'];
  final args = <String>[
    '--yes',
    'typedoc@$typedocVersion',
    '--out',
    'build/api_doc',
    '--skipErrorChecking',
    '--excludePrivate',
  ];
  File? tsconfig;
  if (entry.endsWith('.js')) {
    // A JavaScript package has no tsconfig; typedoc reads it with allowJs.
    tsconfig = File('$dir/${p.dirname(entry)}/.typedoc-tsconfig.json');
    tsconfig.writeAsStringSync(
      '{ "compilerOptions": { "allowJs": true, "checkJs": false, '
      '"noEmit": true,\n  "target": "ES2022", "module": "CommonJS", '
      '"moduleResolution": "node" },\n  "include": ["**/*.js"] }\n',
    );
    args.addAll(['--tsconfig', '${p.dirname(entry)}/.typedoc-tsconfig.json']);
  }
  args.add(entry);
  final out = Directory('$dir/build/api_doc');
  if (out.existsSync()) out.deleteSync(recursive: true);
  final r = run(npx, args, dir, path);
  if (tsconfig != null && tsconfig.existsSync()) tsconfig.deleteSync();
  if (r['code'] == 0 && !File('$dir/build/api_doc/index.html').existsSync()) {
    return ['FAIL', 'typedoc wrote no index.html'];
  }
  return outcome(r, 'typedoc');
}

/// The entry point typedoc documents: package.json's `main` (its source for
/// a `dist/` build), else src/index or index, else the package's module.
String? typedocEntry(String dir) {
  final pkg = File('$dir/package.json');
  if (pkg.existsSync()) {
    final m = RegExp(r'"main"\s*:\s*"([^"]*)"')
        .firstMatch(pkg.readAsStringSync());
    var entry = m?.group(1) ?? '';
    if (entry.startsWith('dist/')) {
      final inSource = entry.substring('dist/'.length);
      if (File('$dir/$inSource').existsSync()) entry = inSource;
      if (entry.endsWith('.js')) {
        entry = '${entry.substring(0, entry.length - 3)}.ts';
      }
    }
    if (entry.isNotEmpty && File('$dir/$entry').existsSync()) return entry;
  }
  for (final cand in ['src/index.ts', 'src/index.js', 'index.ts', 'index.js']) {
    if (File('$dir/$cand').existsSync()) return cand;
  }
  final own =
      Directory(dir)
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .where(
            (n) =>
                n.startsWith('tom_som_') &&
                (n.endsWith('.js') || n.endsWith('.ts')),
          )
          .toList()
        ..sort();
  return own.isEmpty ? null : own.first;
}

List<String> genGo(String dir, String path) {
  final go = which('go', path);
  if (go == null) return ['SKIP', 'go not on PATH'];
  final r = Process.runSync(
    go,
    ['doc', '-all', '.'],
    workingDirectory: dir,
    environment: {'PATH': path},
  );
  if (r.exitCode != 0) {
    return ['FAIL', 'go doc exited ${r.exitCode}: ${'${r.stderr}'.trim()}'];
  }
  Directory('$dir/build/api_doc').createSync(recursive: true);
  File('$dir/build/api_doc/index.txt').writeAsStringSync('${r.stdout}');
  return ['OK', 'build/api_doc'];
}

List<String> genRust(String dir, String path) {
  final cargo = which('cargo', path);
  if (cargo == null) return ['SKIP', 'cargo not on PATH'];
  final r = run(cargo, ['doc', '--no-deps', '--quiet'], dir, path);
  if (r['code'] != 0) return outcome(r, 'cargo doc');
  final out = Directory('$dir/build/api_doc');
  if (out.existsSync()) out.deleteSync(recursive: true);
  Directory('$dir/build').createSync(recursive: true);
  return outcome(
    run('cp', ['-R', 'target/doc', 'build/api_doc'], dir, path),
    'cp',
  );
}

List<String> genJava(String dir, String path) {
  final javadoc = which('javadoc', path);
  if (javadoc == null) return ['SKIP', 'javadoc not on PATH (no JDK)'];
  final src = Directory('$dir/src');
  if (!src.existsSync()) return ['FAIL', 'no src/ directory'];
  final packages =
      src
          .listSync()
          .whereType<Directory>()
          .map((d) => p.basename(d.path))
          .toList()
        ..sort();
  if (packages.isEmpty) return ['FAIL', 'no java package under src/'];
  // The facade documents against the runtime's sources it extends.
  final runtimeSrc = '${p.dirname(dir)}/tom_som_java_runtime/src';
  final sourcepath =
      p.basename(dir) != 'tom_som_java_runtime' &&
          Directory(runtimeSrc).existsSync()
      ? 'src:../tom_som_java_runtime/src'
      : 'src';
  final out = Directory('$dir/build/api_doc');
  if (out.existsSync()) out.deleteSync(recursive: true);
  out.createSync(recursive: true);
  return outcome(
    run(
      javadoc,
      [
        '-d',
        'build/api_doc',
        '-quiet',
        '-Xdoclint:none',
        '-sourcepath',
        sourcepath,
        '-subpackages',
        packages.join(':'),
      ],
      dir,
      path,
    ),
    'javadoc',
  );
}

List<String> genDoxygen(String dir, String path) {
  final doxygen = which('doxygen', path);
  if (doxygen == null) {
    return ['SKIP', 'doxygen not installed (brew install doxygen)'];
  }
  if (!Directory('$dir/include').existsSync()) {
    return ['FAIL', 'no include/ directory'];
  }
  Directory('$dir/build').createSync(recursive: true);
  final config = File('$dir/build/api_doc.Doxyfile')
    ..writeAsStringSync(
      'PROJECT_NAME    = "${p.basename(dir)}"\n'
      'OUTPUT_DIRECTORY = build\n'
      'HTML_OUTPUT     = api_doc\n'
      'GENERATE_LATEX  = NO\n'
      'RECURSIVE       = YES\n'
      'INPUT           = include\n'
      'QUIET           = YES\n'
      'WARNINGS        = NO\n'
      'SOURCE_BROWSER  = NO\n'
      'VERBATIM_HEADERS = NO\n',
    );
  final r = run(doxygen, ['build/api_doc.Doxyfile'], dir, path);
  config.deleteSync();
  return outcome(r, 'doxygen');
}

// --- provision ---------------------------------------------------------------

Future<void> provision(StepContext c, String path, List<String> options) async {
  final install = options.contains('--install');
  final markdown = options.contains('--markdown');
  final dryRun = options.contains('--dry-run');
  final typedoc =
      Platform.environment['TYPEDOC_VERSION'] ?? defaultTypedocVersion;
  // [name, status, version, how]; status: present, missing, inadequate,
  // by-design.
  final rows = <List<String>>[
    probeSimple(
      'dart doc',
      'dart',
      ['--version'],
      path,
      (v) =>
          'ships with Dart ${v.replaceFirst('Dart SDK version: ', '').split(' ').first}',
      'fleet-managed SDK',
      'the Dart SDK (fleet-managed)',
    ),
    probePdoc(path),
    which('npx', path) != null
        ? [
            'typedoc',
            'by-design',
            'pinned $typedoc, run via npx',
            'npx --yes typedoc@$typedoc (never installed globally)',
          ]
        : ['typedoc', 'missing', 'pinned $typedoc', 'needs Node.js for npx'],
    probeSimple(
      'go doc',
      'go',
      ['version'],
      path,
      (v) =>
          'ships with ${v.split(' ').length > 2 ? v.split(' ')[2].replaceFirst('go', '') : v}',
      'the Go toolchain',
      'the Go toolchain',
    ),
    probeSimple(
      'cargo doc',
      'cargo',
      ['--version'],
      path,
      (v) => 'ships with ${v.split(' ').length > 1 ? v.split(' ')[1] : v}',
      'rustup',
      'rustup',
    ),
    probeSimple(
      'javadoc',
      'javadoc',
      ['--version'],
      path,
      (v) => v.split(' ').last,
      'the JDK',
      'the JDK',
    ),
    probeSimple(
      'doxygen',
      'doxygen',
      ['--version'],
      path,
      (v) => v.split(' ').first,
      doxygenHint(path),
      doxygenHint(path),
    ),
  ];
  final host = hostName();
  if (markdown) {
    c.log('| Generator | On `$host` | How obtained |');
    c.log('| --- | --- | --- |');
    for (final r in rows) {
      var version = r[2];
      if (r[1] == 'missing') version = '**MISSING**';
      if (r[1] == 'inadequate') version = '**INADEQUATE** — ${r[2]}';
      if (r[1] == 'by-design') version = '${r[2]}, **no host install**';
      c.log('| `${r[0]}` | $version | ${r[3]} |');
    }
    return;
  }
  c.log('${'GENERATOR'.padRight(10)} ${'STATUS'.padRight(24)} DETAIL');
  for (final r in rows) {
    final status = r[1] == 'present'
        ? 'present'
        : r[1] == 'by-design'
        ? 'by design: no install'
        : r[1] == 'missing'
        ? 'MISSING'
        : 'INADEQUATE';
    final detail = r[1] == 'missing'
        ? 'install: ${r[3]}'
        : r[1] == 'inadequate'
        ? '${r[2]}; install: ${r[3]}'
        : r[2];
    c.log('${r[0].padRight(10)} ${status.padRight(24)} $detail');
  }
  c.log('');
  c.log('host: $host  package manager: ${packageManager(path)}');
  final wanting = rows.where((r) => r[1] == 'missing' || r[1] == 'inadequate');
  if (!install) {
    if (wanting.isNotEmpty) {
      throw 'api_docs: ${wanting.length} generator(s) missing or inadequate — '
          'run buildkit :pipeline doc-generators-install, or install by hand '
          'from the column above.';
    }
    c.log('all eight generators available.');
    return;
  }
  // Only pdoc and doxygen are ever a documentation-only install; a missing
  // Dart, Go, Rust or JDK is a toolchain gap, reported by the re-probe.
  var ok = true;
  String status(String name) => rows.firstWhere((r) => r[0] == name)[1];
  void installOne(String heading, String command, String how) {
    c.log(heading);
    if (command.isEmpty) {
      c.log('  (no install command for this platform — install by hand: $how)');
      ok = false;
      return;
    }
    c.log('  \$ $command');
    if (dryRun) return;
    final res = Process.runSync(
      'sh',
      ['-c', command],
      environment: {'PATH': path},
    );
    final out = '${res.stdout}${res.stderr}'.trim();
    if (out.isNotEmpty) c.log(out);
    if (res.exitCode != 0) ok = false;
  }

  final pdocStatus = status('pdoc');
  if (pdocStatus == 'missing' || pdocStatus == 'inadequate') {
    installOne(
      'installing pdoc (with PyYAML, which pdoc needs because it imports the '
      'module):',
      installPdocCommand(path),
      rows.firstWhere((r) => r[0] == 'pdoc')[3],
    );
  } else {
    c.log('pdoc: already present');
  }
  if (status('doxygen') == 'missing') {
    installOne(
      'installing doxygen:',
      installDoxygenCommand(path),
      doxygenHint(path),
    );
  } else {
    c.log('doxygen: already present');
  }
  if (dryRun) {
    c.log('');
    c.log('dry run: nothing was installed.');
    return;
  }
  c.log('');
  c.log('re-probing:');
  final again = [
    probeSimple('dart doc', 'dart', ['--version'], path, (v) => v, '', ''),
    probePdoc(path),
    which('npx', path) != null
        ? ['typedoc', 'by-design', '', '']
        : ['typedoc', 'missing', '', ''],
    probeSimple('go doc', 'go', ['version'], path, (v) => v, '', ''),
    probeSimple('cargo doc', 'cargo', ['--version'], path, (v) => v, '', ''),
    probeSimple('javadoc', 'javadoc', ['--version'], path, (v) => v, '', ''),
    probeSimple('doxygen', 'doxygen', ['--version'], path, (v) => v, '', ''),
  ];
  for (final r in again) {
    final shown = r[1] == 'by-design' ? 'not-installed-by-design' : r[1];
    c.log('  ${r[0].padRight(10)} $shown');
  }
  final still = again
      .where((r) => r[1] == 'missing' || r[1] == 'inadequate')
      .length;
  if (still > 0) throw 'api_docs: $still still missing.';
  if (!ok) throw 'api_docs: an install failed or has no command here';
  c.log('all eight generators available.');
}

/// A generator that is present when [exe] is on [path].
List<String> probeSimple(
  String name,
  String exe,
  List<String> versionArgs,
  String path,
  String Function(String firstLine) version,
  String how,
  String missingHow,
) {
  final bin = which(exe, path);
  if (bin == null) return [name, 'missing', '', missingHow];
  final r = Process.runSync(bin, versionArgs, environment: {'PATH': path});
  final first = '${r.stdout}${r.stderr}'.trim().split('\n').first.trim();
  return [name, 'present', version(first), how];
}

/// pdoc, judged by the interpreter behind it (its shebang): Python >= 3.13
/// with PyYAML.
List<String> probePdoc(String path) {
  const how =
      'uv tool install --python 3.13 pdoc --with PyYAML '
      '(uv fetches 3.13 itself)';
  final pdoc = which('pdoc', path);
  if (pdoc == null) return ['pdoc', 'missing', '', how];
  var interpreter = which('python3', path) ?? 'python3';
  final first = File(pdoc).readAsLinesSync().first;
  if (first.startsWith('#!')) {
    interpreter = first.substring(2).trim().split(' ').first;
  }
  final py = Process.runSync(
    interpreter,
    ['-c', 'import sys;print("%d.%d.%d"%sys.version_info[:3])'],
    environment: {'PATH': path},
  );
  final pyVersion = '${py.stdout}'.trim();
  final yamlOk =
      Process.runSync(
        interpreter,
        ['-c', 'import yaml'],
        environment: {'PATH': path},
      ).exitCode ==
      0;
  final v = Process.runSync(pdoc, ['--version'], environment: {'PATH': path});
  final pdocVersion = '${v.stdout}'.trim().split('\n').first.split(' ').last;
  var note = 'on ${p.basename(interpreter)} $pyVersion';
  var status = 'present';
  final parts = pyVersion.split('.');
  final minor = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  if (parts.first == '3' && minor < 10) {
    note = '$note — TOO OLD, pdoc needs >= 3.10';
    status = 'inadequate';
  } else if (parts.first == '3' && minor < 13) {
    note =
        '$note — TOO SLOW: below 3.13 each class re-parses the whole '
        'module, so a facade takes hours';
    status = 'inadequate';
  }
  if (!yamlOk) {
    note = '$note — PyYAML MISSING for this interpreter';
    status = 'inadequate';
  }
  return ['pdoc', status, '$pdocVersion $note', how];
}

String packageManager(String path) {
  if (which('apt-get', path) != null) return 'apt';
  if (which('brew', path) != null) return 'brew';
  if (which('dnf', path) != null) return 'dnf';
  return 'unknown';
}

String doxygenHint(String path) {
  final pm = packageManager(path);
  return pm == 'unknown' ? 'the host package manager' : '$pm install doxygen';
}

String sudo(String path) {
  final uid = Process.runSync('id', ['-u']);
  if ('${uid.stdout}'.trim() == '0') return '';
  return which('sudo', path) != null ? 'sudo ' : '';
}

String installDoxygenCommand(String path) {
  final pm = packageManager(path);
  if (pm == 'apt') return '${sudo(path)}apt-get install -y doxygen';
  if (pm == 'brew') return 'brew install doxygen';
  if (pm == 'dnf') return '${sudo(path)}dnf install -y doxygen';
  return '';
}

String installPdocCommand(String path) {
  final home = Platform.environment['HOME'] ?? '';
  final uv =
      which('uv', path) ??
      (File('$home/.local/bin/uv').existsSync() ? '$home/.local/bin/uv' : null);
  if (uv == null) return '';
  return '$uv tool install --force --python 3.13 pdoc --with PyYAML';
}

String hostName() {
  final r = Process.runSync('hostname', ['-s']);
  final name = '${r.stdout}'.trim();
  return name.isEmpty ? Platform.localHostname : name;
}
