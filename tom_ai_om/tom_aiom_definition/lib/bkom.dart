/// The BKOM definition: buildkit's project and workspace configuration (`buildkit.yaml`, `buildkit_master.yaml`).
///
/// Annotated classes, one per concept, in `lib/src/bkom/`; read by
/// tom_aiom_generator, never imported at run time.
library;

export 'src/bkom/bkom.dart';
export 'src/bkom/buildkit_file.dart';
export 'src/bkom/buildkit_master.dart';
export 'src/bkom/buildkit_model.dart';
export 'src/bkom/buildkit_projects.dart';
export 'src/bkom/check_results.dart';
