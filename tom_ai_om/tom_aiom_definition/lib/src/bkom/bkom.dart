import 'package:tom_om_generator_base/annotations.dart';

/// The BKOM: buildkit's project and workspace configuration (`buildkit.yaml`, `buildkit_master.yaml`).
///
/// The model's root: its name and the format's major version. The model's
/// concepts are the annotated classes of this folder (`lib/src/bkom/`).
@ObjectModel('bkom', formatMajor: 16)
class Bkom {}
