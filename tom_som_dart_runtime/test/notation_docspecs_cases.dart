// The reading notation's nine rules (the DocSpecs specification's *Reading
// Notation*, RN-10) in the DocSpecs tier's table. `_docSpecsCases` in
// conformance_test.dart appends them to `docspecs_cases.json` with their
// violations computed by the Dart validator; all nine runners run them, so
// each rule is pinned by the nine-runtime table rather than by the notation
// table alone.
//
// Each case is a minimal edit of the clean demo document's overview and
// provokes one rule, so the reported line is legible against it. A case that
// carries `tomSpecs` is validated as a TomSpecs rendition: the kind rules
// (`divWithoutKind`, `unknownKind`) apply only there, since another document
// may use any Pandoc class.

/// The cases as `{name, markdown}` plus `tomSpecs` where the case is a
/// TomSpecs rendition, each an edit of [validDoc] (the corpus's clean demo
/// document).
List<Map<String, Object>> notationDocSpecsCases(String validDoc) {
  Map<String, Object> c(String name, String overview, {bool tomSpecs = false}) {
    final markdown = validDoc.replaceFirst('Some overview text.\n', overview);
    assert(markdown != validDoc, 'the overview text is no longer there');
    return {'name': name, if (tomSpecs) 'tomSpecs': true, 'markdown': markdown};
  }

  return [
    c(
      'notation: unclosedDiv — a div the next heading closes',
      '::: {.provenance}\nTaken from the workshop.\n',
    ),
    c(
      'notation: unclosedSpan — a span without its closing brace',
      'The limit [per order]{.aside label="x".\n',
    ),
    c(
      'notation: strayClosingFence — a closing fence with no div open',
      'Some overview text.\n:::\n',
    ),
    c(
      'notation: divWithoutKind — a div naming no kind in a TomSpecs '
          'rendition',
      'Some overview text.\n\n::: {#n1}\nNo kind.\n:::\n',
      tomSpecs: true,
    ),
    c(
      'notation: unknownKind — a span of a kind the notation does not know in '
          'a TomSpecs rendition',
      'Some [noted]{.vendor-span} overview text.\n',
      tomSpecs: true,
    ),
    c(
      'notation: annotationInsideDiv — a comment block inside a div',
      '::: {.editorial}\n'
          '> ⬆️ **C-12** (alice, 2026-11-19T10:05+01:00): Still true?\n'
          ':::\n',
    ),
    c(
      'notation: divInsideAnnotation — a div inside a comment block',
      '> ⬆️ **C-13** (alice, 2026-11-19T10:06+01:00): Move?\n'
          '> ::: {.aside}\n'
          '> A note.\n'
          '> :::\n',
    ),
    c(
      'notation: markAcrossNotation — a review mark crossing a span',
      'Backed by [the review {++of March]{.aside} and April++}.\n',
    ),
    c(
      'notation: rejectedBlock — a block the import kept as rejected',
      '::: {.rejected reason="malformedBlock"}\nOwner: Platform team\n:::\n',
    ),
  ];
}
