import 'package:test/test.dart';
import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_spec_engine/tom_spec_engine.dart';

/// The scope registry against a real interpreter with the generated SOM
/// bridges this package owns (`somBridgedLibrary`): the registry itself is
/// `tom_spec_engine_scripting`'s, tested there; the bridges are generated
/// here, so a run that registers them is tested here.
void main() {
  group('applyTo — real interpreter integration', () {
    test('registers the SOM bridge, injects a global, grants permission; a '
        'script under the environment uses all three', () {
      const globalLib =
          'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
      final registry = ScopeRegistry();
      registry.register(
        ScriptScope(
          name: 'spec',
          libraries: [somBridgedLibrary()],
          globals: [
            const ScopeGlobal(
              name: 'runLabel',
              value: 'docspecs-run',
              library: globalLib,
            ),
          ],
          grants: [FilesystemPermission.read],
        ),
      );

      final env = registry.build(['spec']);
      final d4rt = D4rt();
      env.applyTo(d4rt);

      // The grant landed on the interpreter.
      expect(d4rt.hasPermission(FilesystemPermission.read), isTrue);

      // A script reaches both the bridged SOM API and the injected global,
      // proving the scope's libraries + globals are both live.
      final result =
          d4rt.execute(
                source: r'''
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

main() {
  final doc = SpecDocument();
  doc.setContent('PD/content', 'via scope');
  return {'read': doc.content('PD/content'), 'label': runLabel};
}
''',
              )
              as Map;

      expect(result['read'], 'via scope');
      expect(result['label'], 'docspecs-run');
    });
  });
}
