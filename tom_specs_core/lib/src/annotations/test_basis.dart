/// Marks a class as an **item kind tests are derived from**: a requirement, a
/// scenario, an interaction, an operation, an error code, a screen, an access
/// rule — anything Phase 5 derives test cases from.
///
/// Such a class must carry a place where its behaviour is stated precisely
/// enough to derive a test: a member whose class, or whose list's element
/// class, is a [TestFacet] — the examples-and-criteria facet of
/// `tom_specs_model`, or one of the existing places (a requirement's
/// acceptance criteria and test cases, a business rule's examples, an
/// external interface's test scenarios). The model's static validator holds
/// this (`tom_specs_model_rules.md` §10.2 invariant `TEST-FACET`).
///
/// Example:
/// ```dart
/// @TestBasis()
/// @SectionId('SVOPE')
/// class ServerOperationEntry extends DocSpecsSection {
///   @SerializationOrder(9)
///   ExamplesAndCriteria examplesAndCriteria = ExamplesAndCriteria();
/// }
/// ```
class TestBasis {
  /// Marks the annotated class as an item kind tests are derived from.
  ///
  /// Takes no arguments — the marker carries no state beyond its presence.
  const TestBasis();
}
