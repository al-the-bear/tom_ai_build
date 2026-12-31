# Migration path dependencies — branch ai_build_api_migration

The `path:` (Dart) and `file:` (npm) dependencies on another `@api_migration` worktree that exist only on this branch, for the lifetime of the idea agentkit_and_om (quest ai_runtime). Every todo that adds one adds a row; the final merge replaces each with the published version named here, and its check fails while one is left.

| File | Dependency | Replacing version |
| --- | --- | --- |
| `tom_ai_om/tom_aiom_definition/pubspec.yaml` (dev) | `tom_om_generator_base: path: ../../../basics@api_migration/tom_om_generator_base` | `tom_om_generator_base: ^0.1.0` (pub.dev, published from tom_basics at the merge) |
| `tom_ai_om/tom_aiom_generator/pubspec.yaml` | `tom_om_generator_base: path: ../../../basics@api_migration/tom_om_generator_base` | `tom_om_generator_base: ^0.1.0` (pub.dev, published from tom_basics at the merge) |
| `tom_ai_om/tom_aiom_conformance/schema_comparison/pubspec.yaml` | `tom_aibuild_base: path: ../../../../basics@api_migration/tom_aibuild_base` (the check rule todos.model-schema reads the generated todo schema only on the tom_basics branch) | `tom_aibuild_base` at the next minor above `main`'s version, the same as tom_basics' `tom_build_kit` (pub.dev, published from tom_basics at the merge) |
| `tom_ai_om/tom_aiom_conformance/drivers/dart/pubspec.yaml` | `tom_aibuild_base: path: ../../../../../basics@api_migration/tom_aibuild_base` (the todo cases run through the Dart POM, `pom.dart`, as through `tom_todo_model`) | `tom_aibuild_base` at the next minor above `main`'s version, the same as tom_basics' `tom_build_kit` (pub.dev, published from tom_basics at the merge) |
