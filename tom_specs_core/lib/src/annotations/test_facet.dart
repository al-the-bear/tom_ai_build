/// Marks a class as a **place that states behaviour precisely enough to derive
/// a test**: acceptance criteria (given, when, then), examples (input,
/// expected outcome), test cases or test scenarios.
///
/// A [TestBasis] class satisfies its rule by a member whose class, or whose
/// list's element class, carries this marker (`tom_specs_model_rules.md`
/// §10.2 invariant `TEST-FACET`). In `tom_specs_model` it marks the
/// examples-and-criteria facet with its criterion and example entries, and the
/// existing places: a requirement's acceptance criteria and test cases, a
/// business rule's examples, an external interface's test scenarios.
///
/// Example:
/// ```dart
/// @TestFacet()
/// @SectionId('EXACR')
/// class ExamplesAndCriteria extends DocSpecsSection { ... }
/// ```
class TestFacet {
  /// Marks the annotated class as a place tests are derived from.
  ///
  /// Takes no arguments — the marker carries no state beyond its presence.
  const TestFacet();
}
