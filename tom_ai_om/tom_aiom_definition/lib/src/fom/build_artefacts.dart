// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions); members the hand-kept schema leaves undocumented stay undocumented here. The definition's own
// documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// The build-artefact kinds of the rules for pull and reconcile (repo_skills.md § 2.4, rule 7): the files a build or a generator writes into tracked paths. On a peer they are put back to the driver's committed files instead of being merged or asked about; only the driver commits them. buildkit (tom_aibuild_base BuildArtefacts) and the fleet skills read this one list; a tree without the file uses the same list built into buildkit.
@StoredIn('.tom/build_artefacts.yaml', base: PathBase.tomRoot)
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/fleet/build_artefacts.schema.json', version: '1')
@Open()
class BuildArtefactsFile {
  /// The kinds, in order: the first that matches a file and applies where it is wins.
  @Field(required: true)
  List<BuildArtefactKind> kinds = [];
}

// An element of `kinds` (undocumented in the hand-kept schema).
@Open()
class BuildArtefactKind {
  /// A short stable id, e.g. d4rt-bridge.
  @Field(required: true, minLength: 1)
  String id = '';

  /// What the files are, for people.
  String? title;

  /// Globs on the file name (not the path): * any run of characters, ? one.
  @Field(required: true, minItems: 1, itemMinLength: 1)
  List<String> patterns = [];

  /// Where the kind is a build artefact: always (every host, every repository), library (the pubspec.lock of a library package), peer (on a host other than the one the run is started on), fork (in a fork, whose upstream tracks the files).
  @Field(values: ['always', 'library', 'peer', 'fork'], defaultValue: 'always')
  String? where;
}
