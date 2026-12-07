// The document root of a `*.tomspecs.yaml` sample, read off its root key.
//
// A sample's `document:` map has exactly one key, `<SECTIONID> <RootClass>`
// (`SBP D00SolutionBlueprint`, `PRM D14ProductReleaseManagement`; SOM §12).
// The sample gates decode and validate each sample against its own root's
// metadata tree, so a sample of any root joins them by landing in a samples
// folder.
import 'dart:io';

final _rootKey = RegExp(r'^  ([A-Z][A-Z0-9]*) ([A-Za-z0-9_]+):\s*$');

/// The root class name of the sample at [path], e.g. `D00SolutionBlueprint`.
///
/// Throws [FormatException] when the file holds no `document:` root key, so a
/// malformed sample fails the gate by name instead of being decoded against
/// the wrong tree.
String sampleRootType(String path) {
  var inDocument = false;
  for (final line in File(path).readAsLinesSync()) {
    if (line == 'document:') {
      inDocument = true;
      continue;
    }
    if (!inDocument) continue;
    final m = _rootKey.firstMatch(line);
    if (m != null) return m.group(2)!;
  }
  throw FormatException('no `document:` root key in $path');
}
