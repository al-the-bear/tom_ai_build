/// The FOM definition: the fleet: machines and build artefacts (`.tom/fleet.yaml`, `.tom/build_artefacts.yaml`).
///
/// Annotated classes, one per concept, in `lib/src/fom/`; read by
/// tom_aiom_generator, never imported at run time.
library;

export 'src/fom/fom.dart';
export 'src/fom/build_artefacts.dart';
