// A minimal Solution Blueprint for the section import
// (`:spec-import-answers --section`): a section body outside the section
// (systemDescription) and a list of two in-scope items inside it
// (scopeBoundaries) — one with a stored headline, one under its default title,
// each with a form of two fields whose values wrap over several lines.
//
// It decodes against the D00SolutionBlueprint model; it is not complete
// enough to pass the schema and instance tiers, which the tests do not run.

/// The fixture YAML text.
const String sectionFixtureYaml = '''
# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.
version: 2
modelVersion: "1.4"
document:
  SBP D00SolutionBlueprint:
    INSC introductionAndScope:
      SYDSC systemDescription:
        content: |2-
          Tom UAM is the identity layer of a tenant.
        SYPUP systemPurpose:
          SCBND scopeBoundaries:
            SIE-INSC-LST inScopeItems:
              SIE-INSC-ALPHA:
                headline: |2-
                  Alpha scope
                content:
                  itemDescription: |2-
                    The first item, described over
                    two lines.
                  category: |2-
                    Functional
              SIE-INSC-BETA:
                content:
                  itemDescription: |2-
                    The second item.
                  category: |2-
                    Functional
''';
