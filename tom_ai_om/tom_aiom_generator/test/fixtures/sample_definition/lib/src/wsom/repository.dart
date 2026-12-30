import 'package:tom_om_generator_base/annotations.dart';

/// A repository a machine holds.
class RepositoryRef {
  /// The repository's path under the root.
  @Field(required: true)
  String path = '';
}
