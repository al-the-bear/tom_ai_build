import 'package:tom_om_generator_base/annotations.dart';

/// The WSOM: the Tom root, workspace folders, repositories, projects and AI workspaces (`.tom/tom_root.yaml`, `repos.yaml`, `_ai/workspaces/`).
///
/// The model's root: its name and the format's major version. The model's
/// concepts are the annotated classes of this folder (`lib/src/wsom/`).
@ObjectModel('wsom', formatMajor: 16)
class Wsom {}
