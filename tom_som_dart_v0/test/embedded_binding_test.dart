// The facade root of a document with an embedded member (the release
// document PRM, its dependency changes) binds the document, so a value
// written through the facade goes through the canonical writing (SOM §11.3
// rule 7) also when the document was built blank.
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0.dart';

void main() {
  test('a blank PRM document is bound by its facade root', () {
    final doc = SpecDocument();
    D14ProductReleaseManagement(doc);
    expect(doc.embeddedBinding, isNotNull);
    expect(
      () => doc.setContent('PRM/dependencyChanges/content', '- id: [unclosed'),
      throwsA(isA<SpecEmbeddedException>()),
    );
  });

  test('a root without an embedded member leaves the document unbound', () {
    final doc = SpecDocument();
    D00SolutionBlueprint(doc);
    expect(doc.embeddedBinding, isNull);
  });
}
