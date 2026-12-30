/// The WSOM definition: the Tom root, workspace folders, repositories, projects and AI workspaces (`.tom/tom_root.yaml`, `repos.yaml`, `_ai/workspaces/`).
///
/// Annotated classes, one per concept, in `lib/src/wsom/`; read by
/// tom_aiom_generator, never imported at run time.
library;

export 'src/wsom/wsom.dart';
export 'src/wsom/ai_workspace.dart';
export 'src/wsom/repos.dart';
export 'src/wsom/tom_root.dart';
