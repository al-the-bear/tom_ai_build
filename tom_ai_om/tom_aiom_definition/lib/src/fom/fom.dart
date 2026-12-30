import 'package:tom_om_generator_base/annotations.dart';

/// The FOM: the fleet: machines and build artefacts (`.tom/fleet.yaml`, `.tom/build_artefacts.yaml`).
///
/// The model's root: its name and the format's major version. The model's
/// concepts are the annotated classes of this folder (`lib/src/fom/`).
@ObjectModel('fom', formatMajor: 16)
class Fom {}
