import 'package:tom_om_generator_base/annotations.dart';

/// The POM: everything in `_ai`: quest records, todos and their file kinds, processes, roles, aspect guidelines, the runtime state, the journals and the lease table.
///
/// The model's root: its name and the format's major version. The model's
/// concepts are the annotated classes of this folder (`lib/src/pom/`).
@ObjectModel('pom', formatMajor: 16)
class Pom {}
