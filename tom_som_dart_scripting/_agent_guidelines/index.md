# tom_som_dart_scripting Guidelines

> Type: Dart Package

## Global Guidelines

- Documentation Guidelines (`documentation_guidelines.md`, root guidelines)

## Dart Guidelines

- [Coding Guidelines](../../../../_agent_guidelines/dart/coding_guidelines.md)
- [Unit Testing](../../../../_agent_guidelines/dart/unit_tests.md)
- [Examples](../../../../_agent_guidelines/dart/examples.md)

## Project-Specific Guidelines

- **The bridges are generated.** Never edit a `*.b.dart` file; regenerate with
  `cd tool/bridge_generator && dart run bin/regenerate_bridges.dart` and commit
  the bridges with `tool/som_surface.stamp.json` (README § The bridges).
- **No dependency on `tom_d4rt_generator`** in this package's pubspec: it is a
  release package, and the release set forbids the generator. The generator
  runs from `tool/bridge_generator`, which is not published.
