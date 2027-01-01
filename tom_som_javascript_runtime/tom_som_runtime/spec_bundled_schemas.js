'use strict';

// GENERATED from tom_som_typescript_runtime/src/spec_bundled_schemas.ts, which
// tom_som_conformance/tool/bundle_embedded_schemas.dart writes from
// tom_binaries/schemas/<id>/<version>/<id>.schema.json.
// Do not edit by hand: change the published schema, run the generator, then
// copy the TypeScript literal (the same JSON string literals) into this file.

/**
 * The JSON Schemas bundled with the runtime, by `$id`: the
 * text of each published file, byte for byte (SOM §11.3 rule 7).
 */
const specBundledJsonSchemas = Object.freeze({
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/change-report/1.0/change-report.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/change-report/1.0/change-report.schema.json\",\n" +
    "  \"title\": \"Change report\",\n" +
    "  \"description\": \"The embedded YAML section `CHANGES` of a change report (DocSpecs `change-report/1.0`, media type `application/vnd.tom.tomspecs.change-report+yaml`): every change of a review round (`kind: round`, written by `tomspecs :spec-round-end`) or of a release against its base (`kind: base-to-release`), one entry per changed value, item or list order, with its change items and its attribution. Owner: tom_specs_clitool (tom_specs_model/doc/tom_specs_change_report.md).\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"required\": [\"kind\", \"product\", \"version\", \"documents\", \"summary\", \"changes\"],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"properties\": {\n" +
    "    \"kind\": {\n" +
    "      \"enum\": [\"round\", \"base-to-release\"],\n" +
    "      \"description\": \"What the report compares: the documents at a review round's start commit with their state at its end (`round`), or a base release's folder with the released folder (`base-to-release`).\"\n" +
    "    },\n" +
    "    \"product\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The product of the release (`tom_uam`).\"\n" +
    "    },\n" +
    "    \"version\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The release's version (`1.2.0`).\"\n" +
    "    },\n" +
    "    \"round\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The review round (`round-2`); required with `kind: round`.\"\n" +
    "    },\n" +
    "    \"step\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"The review's step folder, or null.\"\n" +
    "    },\n" +
    "    \"fromCommit\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The commit the round started at (the documents compared from); required with `kind: round`.\"\n" +
    "    },\n" +
    "    \"toCommit\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The commit the round ended at (`HEAD` when the report was written; the documents compared to are the working tree at that commit); required with `kind: round`. The next round starts there.\"\n" +
    "    },\n" +
    "    \"base\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"With `kind: base-to-release`: the base release's version.\"\n" +
    "    },\n" +
    "    \"documents\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": { \"type\": \"string\", \"minLength\": 1 },\n" +
    "      \"description\": \"The documents compared, by name (a fragmented document by its first fragment's file name).\"\n" +
    "    },\n" +
    "    \"summary\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"required\": [\"changes\", \"sections\", \"unattributed\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"changes\": { \"type\": \"integer\", \"minimum\": 0 },\n" +
    "        \"sections\": { \"type\": \"integer\", \"minimum\": 0 },\n" +
    "        \"unattributed\": { \"type\": \"integer\", \"minimum\": 0 }\n" +
    "      },\n" +
    "      \"description\": \"How many changes, changed sections and unattributed changes the report holds.\"\n" +
    "    },\n" +
    "    \"changes\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": { \"$ref\": \"#/$defs/change\" },\n" +
    "      \"description\": \"Every change, document by document.\"\n" +
    "    }\n" +
    "  },\n" +
    "  \"allOf\": [\n" +
    "    {\n" +
    "      \"if\": {\n" +
    "        \"required\": [\"kind\"],\n" +
    "        \"properties\": { \"kind\": { \"const\": \"round\" } }\n" +
    "      },\n" +
    "      \"then\": { \"required\": [\"round\", \"fromCommit\", \"toCommit\"] }\n" +
    "    }\n" +
    "  ],\n" +
    "  \"$defs\": {\n" +
    "    \"change\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"One change: a value, an item or a list order of one document.\",\n" +
    "      \"required\": [\n" +
    "        \"document\",\n" +
    "        \"path\",\n" +
    "        \"fromPath\",\n" +
    "        \"section\",\n" +
    "        \"chain\",\n" +
    "        \"kind\",\n" +
    "        \"what\",\n" +
    "        \"field\",\n" +
    "        \"sectionId\",\n" +
    "        \"changeItems\",\n" +
    "        \"unattributed\",\n" +
    "        \"old\",\n" +
    "        \"new\"\n" +
    "      ],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"document\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document.\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The value's path (an item's, a list's for an order) as the document holds it now; as it held it for a removal.\"\n" +
    "        },\n" +
    "        \"fromPath\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The same place's path at the start, null when added.\"\n" +
    "        },\n" +
    "        \"section\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The path of the section the change belongs to: the section whose heading change ids record it.\"\n" +
    "        },\n" +
    "        \"chain\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The section's section-id chain (`SBP > REQS > FRE-REQU-LST > FRE-REQU-1`).\"\n" +
    "        },\n" +
    "        \"kind\": { \"enum\": [\"added\", \"removed\", \"changed\"] },\n" +
    "        \"what\": {\n" +
    "          \"enum\": [\n" +
    "            \"content\",\n" +
    "            \"formField\",\n" +
    "            \"headline\",\n" +
    "            \"codeSpec\",\n" +
    "            \"units\",\n" +
    "            \"item\",\n" +
    "            \"itemId\",\n" +
    "            \"order\"\n" +
    "          ],\n" +
    "          \"description\": \"A content value, a form field, a headline, a section's codeSpec or units, a list item added or removed, an item's section id, or the order of a list's items.\"\n" +
    "        },\n" +
    "        \"field\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A form field's name; `@headline`, `@codeSpec`, `@units`; else null.\"\n" +
    "        },\n" +
    "        \"sectionId\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An item's section id (for `item` and `itemId`), else null.\"\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"items\": { \"type\": \"string\", \"minLength\": 1 },\n" +
    "          \"description\": \"The change items the change serves (`CHI-ITEM-3`, `1.0.1:CHI-ITEM-4`): its release change marks' tokens, or the heading change ids of its section for a change no mark carries.\"\n" +
    "        },\n" +
    "        \"unattributed\": {\n" +
    "          \"type\": \"boolean\",\n" +
    "          \"description\": \"Whether the change was made without a mark (a hand edit): the gate lists it as a finding.\"\n" +
    "        },\n" +
    "        \"old\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The text before, as written (null when added; for `itemId` the old id, for `order` the old order of the section ids, comma-joined).\"\n" +
    "        },\n" +
    "        \"new\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The text after, as written, with its marks (null when removed).\"\n" +
    "        },\n" +
    "        \"embedded\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"items\": { \"$ref\": \"#/$defs/embeddedChange\" },\n" +
    "          \"description\": \"For an embedded value: its changes as data, by entry.\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"embeddedChange\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"One change of an embedded value: an entry added or removed whole, or one place of an entry changed, added or removed.\",\n" +
    "      \"required\": [\"kind\", \"key\", \"address\", \"pointer\", \"old\", \"new\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"kind\": { \"enum\": [\"added\", \"removed\", \"changed\"] },\n" +
    "        \"key\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The entry's item-key value (`DEP-2`), null for a value that is no keyed list.\"\n" +
    "        },\n" +
    "        \"address\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The entry's address `<SECTION-ID>#<key>` (`DEPCH#DEP-2`), null without a key.\"\n" +
    "        },\n" +
    "        \"pointer\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The JSON Pointer of the place inside the entry (or the value); empty for the whole entry.\"\n" +
    "        },\n" +
    "        \"old\": { \"description\": \"The value before (any JSON value), null when added.\" },\n" +
    "        \"new\": { \"description\": \"The value after (any JSON value), null when removed.\" }\n" +
    "      }\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/change-report/1.1/change-report.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/change-report/1.1/change-report.schema.json\",\n" +
    "  \"title\": \"Change report\",\n" +
    "  \"description\": \"The embedded YAML section `CHANGES` of a change report (DocSpecs `change-report/1.0` and `1.2`, media type `application/vnd.tom.tomspecs.change-report+yaml`): every change of a review round (`kind: round`, written by `tomspecs :spec-round-end`) or of a release against its base (`kind: base-to-release`), one entry per changed value, item or list order, with its change items and its attribution. Owner: tom_specs_clitool (tom_specs_model/doc/tom_specs_change_report.md). Version 1.1 adds, additively, the dependency update's planning writes (`planningWrites`, `summary.planningWrites`, an embedded change's `planning`): every value written by 1.0 is valid under 1.1.\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"required\": [\n" +
    "    \"kind\",\n" +
    "    \"product\",\n" +
    "    \"version\",\n" +
    "    \"documents\",\n" +
    "    \"summary\",\n" +
    "    \"changes\"\n" +
    "  ],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"properties\": {\n" +
    "    \"kind\": {\n" +
    "      \"enum\": [\n" +
    "        \"round\",\n" +
    "        \"base-to-release\"\n" +
    "      ],\n" +
    "      \"description\": \"What the report compares: the documents at a review round's start commit with their state at its end (`round`), or a base release's folder with the released folder (`base-to-release`).\"\n" +
    "    },\n" +
    "    \"product\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The product of the release (`tom_uam`).\"\n" +
    "    },\n" +
    "    \"version\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The release's version (`1.2.0`).\"\n" +
    "    },\n" +
    "    \"round\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The review round (`round-2`); required with `kind: round`.\"\n" +
    "    },\n" +
    "    \"step\": {\n" +
    "      \"type\": [\n" +
    "        \"string\",\n" +
    "        \"null\"\n" +
    "      ],\n" +
    "      \"description\": \"The review's step folder, or null.\"\n" +
    "    },\n" +
    "    \"fromCommit\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The commit the round started at (the documents compared from); required with `kind: round`.\"\n" +
    "    },\n" +
    "    \"toCommit\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"The commit the round ended at (`HEAD` when the report was written; the documents compared to are the working tree at that commit); required with `kind: round`. The next round starts there.\"\n" +
    "    },\n" +
    "    \"base\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"minLength\": 1,\n" +
    "      \"description\": \"With `kind: base-to-release`: the base release's version.\"\n" +
    "    },\n" +
    "    \"documents\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"type\": \"string\",\n" +
    "        \"minLength\": 1\n" +
    "      },\n" +
    "      \"description\": \"The documents compared, by name (a fragmented document by its first fragment's file name).\"\n" +
    "    },\n" +
    "    \"summary\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"required\": [\n" +
    "        \"changes\",\n" +
    "        \"sections\",\n" +
    "        \"unattributed\"\n" +
    "      ],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"changes\": {\n" +
    "          \"type\": \"integer\",\n" +
    "          \"minimum\": 0\n" +
    "        },\n" +
    "        \"sections\": {\n" +
    "          \"type\": \"integer\",\n" +
    "          \"minimum\": 0\n" +
    "        },\n" +
    "        \"unattributed\": {\n" +
    "          \"type\": \"integer\",\n" +
    "          \"minimum\": 0\n" +
    "        },\n" +
    "        \"planningWrites\": {\n" +
    "          \"type\": \"integer\",\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many planning writes the report lists apart (new in 1.1).\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"description\": \"How many changes, changed sections and unattributed changes the report holds, and (1.1) how many planning writes.\"\n" +
    "    },\n" +
    "    \"changes\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/change\"\n" +
    "      },\n" +
    "      \"description\": \"Every change, document by document.\"\n" +
    "    },\n" +
    "    \"planningWrites\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/planningWrite\"\n" +
    "      },\n" +
    "      \"description\": \"New in 1.1: the dependency update's planning writes (tom_specs_release_cycles.md §RCY-DEP-UPD), listed apart from the specification's changes: a change of a dependency change entry of the release document's `DEPCH` confined to its planning places (`/spec/generated`, `/spec/state`, `/spec/plannedAvailability`, `/spec/providerRelease`, `/spec/providerReleaseStatus`), the entry's other fields unchanged. A value holding only planning writes is no entry of `changes`; a value holding others too stays there, its planning writes marked `planning`. Never unattributed.\"\n" +
    "    }\n" +
    "  },\n" +
    "  \"allOf\": [\n" +
    "    {\n" +
    "      \"if\": {\n" +
    "        \"required\": [\n" +
    "          \"kind\"\n" +
    "        ],\n" +
    "        \"properties\": {\n" +
    "          \"kind\": {\n" +
    "            \"const\": \"round\"\n" +
    "          }\n" +
    "        }\n" +
    "      },\n" +
    "      \"then\": {\n" +
    "        \"required\": [\n" +
    "          \"round\",\n" +
    "          \"fromCommit\",\n" +
    "          \"toCommit\"\n" +
    "        ]\n" +
    "      }\n" +
    "    }\n" +
    "  ],\n" +
    "  \"$defs\": {\n" +
    "    \"change\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"One change: a value, an item or a list order of one document.\",\n" +
    "      \"required\": [\n" +
    "        \"document\",\n" +
    "        \"path\",\n" +
    "        \"fromPath\",\n" +
    "        \"section\",\n" +
    "        \"chain\",\n" +
    "        \"kind\",\n" +
    "        \"what\",\n" +
    "        \"field\",\n" +
    "        \"sectionId\",\n" +
    "        \"changeItems\",\n" +
    "        \"unattributed\",\n" +
    "        \"old\",\n" +
    "        \"new\"\n" +
    "      ],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"document\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document.\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The value's path (an item's, a list's for an order) as the document holds it now; as it held it for a removal.\"\n" +
    "        },\n" +
    "        \"fromPath\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The same place's path at the start, null when added.\"\n" +
    "        },\n" +
    "        \"section\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The path of the section the change belongs to: the section whose heading change ids record it.\"\n" +
    "        },\n" +
    "        \"chain\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The section's section-id chain (`SBP > REQS > FRE-REQU-LST > FRE-REQU-1`).\"\n" +
    "        },\n" +
    "        \"kind\": {\n" +
    "          \"enum\": [\n" +
    "            \"added\",\n" +
    "            \"removed\",\n" +
    "            \"changed\"\n" +
    "          ]\n" +
    "        },\n" +
    "        \"what\": {\n" +
    "          \"enum\": [\n" +
    "            \"content\",\n" +
    "            \"formField\",\n" +
    "            \"headline\",\n" +
    "            \"codeSpec\",\n" +
    "            \"units\",\n" +
    "            \"item\",\n" +
    "            \"itemId\",\n" +
    "            \"order\"\n" +
    "          ],\n" +
    "          \"description\": \"A content value, a form field, a headline, a section's codeSpec or units, a list item added or removed, an item's section id, or the order of a list's items.\"\n" +
    "        },\n" +
    "        \"field\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"A form field's name; `@headline`, `@codeSpec`, `@units`; else null.\"\n" +
    "        },\n" +
    "        \"sectionId\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"An item's section id (for `item` and `itemId`), else null.\"\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"minLength\": 1\n" +
    "          },\n" +
    "          \"description\": \"The change items the change serves (`CHI-ITEM-3`, `1.0.1:CHI-ITEM-4`): its release change marks' tokens, or the heading change ids of its section for a change no mark carries.\"\n" +
    "        },\n" +
    "        \"unattributed\": {\n" +
    "          \"type\": \"boolean\",\n" +
    "          \"description\": \"Whether the change was made without a mark (a hand edit): the gate lists it as a finding.\"\n" +
    "        },\n" +
    "        \"old\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The text before, as written (null when added; for `itemId` the old id, for `order` the old order of the section ids, comma-joined).\"\n" +
    "        },\n" +
    "        \"new\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The text after, as written, with its marks (null when removed).\"\n" +
    "        },\n" +
    "        \"embedded\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/embeddedChange\"\n" +
    "          },\n" +
    "          \"description\": \"For an embedded value: its changes as data, by entry.\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"embeddedChange\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"One change of an embedded value: an entry added or removed whole, or one place of an entry changed, added or removed.\",\n" +
    "      \"required\": [\n" +
    "        \"kind\",\n" +
    "        \"key\",\n" +
    "        \"address\",\n" +
    "        \"pointer\",\n" +
    "        \"old\",\n" +
    "        \"new\"\n" +
    "      ],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"kind\": {\n" +
    "          \"enum\": [\n" +
    "            \"added\",\n" +
    "            \"removed\",\n" +
    "            \"changed\"\n" +
    "          ]\n" +
    "        },\n" +
    "        \"key\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The entry's item-key value (`DEP-2`), null for a value that is no keyed list.\"\n" +
    "        },\n" +
    "        \"address\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The entry's address `<SECTION-ID>#<key>` (`DEPCH#DEP-2`), null without a key.\"\n" +
    "        },\n" +
    "        \"pointer\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The JSON Pointer of the place inside the entry (or the value); empty for the whole entry.\"\n" +
    "        },\n" +
    "        \"old\": {\n" +
    "          \"description\": \"The value before (any JSON value), null when added.\"\n" +
    "        },\n" +
    "        \"new\": {\n" +
    "          \"description\": \"The value after (any JSON value), null when removed.\"\n" +
    "        },\n" +
    "        \"planning\": {\n" +
    "          \"const\": true,\n" +
    "          \"description\": \"New in 1.1: the change is a planning write of the dependency update (it is also listed in `planningWrites`), never counted unattributed.\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"planningWrite\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"required\": [\n" +
    "        \"document\",\n" +
    "        \"path\",\n" +
    "        \"section\",\n" +
    "        \"key\",\n" +
    "        \"address\",\n" +
    "        \"pointer\",\n" +
    "        \"kind\",\n" +
    "        \"old\",\n" +
    "        \"new\"\n" +
    "      ],\n" +
    "      \"description\": \"One planning write: one place of a dependency change entry.\",\n" +
    "      \"properties\": {\n" +
    "        \"document\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document (the release document `PRM`).\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The path of the embedded member (`PRM/dependencyChanges/content`).\"\n" +
    "        },\n" +
    "        \"section\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The member's section id (`DEPCH`).\"\n" +
    "        },\n" +
    "        \"key\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The entry's key (`DEP-2`).\"\n" +
    "        },\n" +
    "        \"address\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The entry's address `<SECTION-ID>#<key>` (`DEPCH#DEP-2`).\"\n" +
    "        },\n" +
    "        \"pointer\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The planning place inside the entry (`/spec/state`).\"\n" +
    "        },\n" +
    "        \"kind\": {\n" +
    "          \"enum\": [\n" +
    "            \"added\",\n" +
    "            \"removed\",\n" +
    "            \"changed\"\n" +
    "          ]\n" +
    "        },\n" +
    "        \"old\": {\n" +
    "          \"description\": \"The value before (any JSON value), null when added.\"\n" +
    "        },\n" +
    "        \"new\": {\n" +
    "          \"description\": \"The value after (any JSON value), null when removed.\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.0/dependency-change.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.0/dependency-change.schema.json\",\n" +
    "  \"title\": \"Dependency changes\",\n" +
    "  \"description\": \"The dependency changes of one release: the YAML of the `PRM`'s section `DEPCH` (media type `application/vnd.tom.tomspecs.dependency-changes+yaml`, item key `id`). Each entry is a todo of the workspace todo schema of item type `dependency-change`: its id `DEP-<n>` is its key in the `PRM`, the specification's fields are under `spec`, and remarks go into `notes`. Owner: tom_specs_model (tom_specs_release_cycles.md, the dependency changes).\",\n" +
    "  \"type\": \"array\",\n" +
    "  \"items\": {\n" +
    "    \"$ref\": \"#/$defs/entry\"\n" +
    "  },\n" +
    "  \"$defs\": {\n" +
    "    \"entry\": {\n" +
    "      \"description\": \"One dependency change: a todo of the todo schema (every todo key as it defines it, nothing else) with the item type `dependency-change`, a `DEP-<n>` id and the specification's fields under `spec`.\",\n" +
    "      \"$ref\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.1/todo.schema.json#/$defs/todo\",\n" +
    "      \"required\": [\"id\", \"item_types\", \"title\", \"spec\"],\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The entry's key in the `PRM`, `DEP-<n>`; never reused, even when the entry is dropped.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"contains\": {\n" +
    "            \"const\": \"dependency-change\"\n" +
    "          },\n" +
    "          \"description\": \"Holds `dependency-change`, the item type a `DEP-<n>` id belongs to.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"$ref\": \"#/$defs/spec\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"spec\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"The specification's fields for a dependency change, under the general todo key `spec`.\",\n" +
    "      \"required\": [\"provider\", \"form\", \"interface\", \"neededBy\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"provider\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^PRV-PROV-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The provider in the `PRM`'s providers (`PRV-PROV-<n>`); its kind decides the form.\"\n" +
    "        },\n" +
    "        \"form\": {\n" +
    "          \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"],\n" +
    "          \"description\": \"What the entry becomes at the provider: a change todo (internal, other process), a candidate (internal, TomSpecs), a negotiation (external, influenceable), our fork's change (open source), or a constraint (external product).\"\n" +
    "        },\n" +
    "        \"interface\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document path of the interface in our specification, e.g. `IIS/externalInterfaces/INTE-LST-4`.\"\n" +
    "        },\n" +
    "        \"neededBy\": {\n" +
    "          \"type\": \"object\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"minProperties\": 1,\n" +
    "          \"description\": \"What needs the change, and by when.\",\n" +
    "          \"properties\": {\n" +
    "            \"changeItems\": {\n" +
    "              \"$ref\": \"#/$defs/localChangeItems\"\n" +
    "            },\n" +
    "            \"features\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^FPE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's features (`FPE-…`).\"\n" +
    "            },\n" +
    "            \"stages\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^STAGE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's stages (`STAGE-…`).\"\n" +
    "            },\n" +
    "            \"byContract\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which the interface is agreed.\"\n" +
    "            },\n" +
    "            \"byImplementation\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which it is in production at the provider.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"minItems\": 1,\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#CHI-ITEM-[1-9]\\\\d*$\"\n" +
    "          },\n" +
    "          \"description\": \"Why the entry changed in this release: the change items, `<product>@<version>#CHI-ITEM-<n>`, its change marks are attributed to.\"\n" +
    "        },\n" +
    "        \"generated\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"The todos the dependency update filed for the entry, written by it, never by hand.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"required\": [\"todo\"],\n" +
    "            \"properties\": {\n" +
    "              \"todo\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "                \"description\": \"The generated todo, `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The flow it runs in, `<flow>@<quest>`.\"\n" +
    "              },\n" +
    "              \"flowStatus\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its status in that flow.\"\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its todo status.\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"localChangeItems\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"type\": \"string\",\n" +
    "        \"pattern\": \"^CHI-ITEM-[1-9][0-9]*$\"\n" +
    "      },\n" +
    "      \"description\": \"Change items of this release (`CHI-ITEM-<n>`).\"\n" +
    "    },\n" +
    "    \"phase\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^phase[1-8]$\"\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.1/dependency-change.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.1/dependency-change.schema.json\",\n" +
    "  \"title\": \"Dependency changes\",\n" +
    "  \"description\": \"The dependency changes of one release: the YAML of the `PRM`'s section `DEPCH` (media type `application/vnd.tom.tomspecs.dependency-changes+yaml`, item key `id`). Each entry is a todo of the workspace todo schema of item type `dependency-change`: its id `DEP-<n>` is its key in the `PRM`, the specification's fields are under `spec`, and remarks go into `notes`. Owner: tom_specs_model (tom_specs_release_cycles.md, the dependency changes).\",\n" +
    "  \"type\": \"array\",\n" +
    "  \"items\": {\n" +
    "    \"$ref\": \"#/$defs/entry\"\n" +
    "  },\n" +
    "  \"$defs\": {\n" +
    "    \"entry\": {\n" +
    "      \"description\": \"One dependency change: a todo of the todo schema (every todo key as it defines it, nothing else) with the item type `dependency-change`, a `DEP-<n>` id and the specification's fields under `spec`.\",\n" +
    "      \"$ref\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.2/todo.schema.json#/$defs/todo\",\n" +
    "      \"required\": [\"id\", \"item_types\", \"title\", \"spec\"],\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The entry's key in the `PRM`, `DEP-<n>`; never reused, even when the entry is dropped.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"contains\": {\n" +
    "            \"const\": \"dependency-change\"\n" +
    "          },\n" +
    "          \"description\": \"Holds `dependency-change`, the item type a `DEP-<n>` id belongs to.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"$ref\": \"#/$defs/spec\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"spec\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"The specification's fields for a dependency change, under the general todo key `spec`.\",\n" +
    "      \"required\": [\"provider\", \"form\", \"interface\", \"neededBy\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"provider\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^PRV-PROV-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The provider in the `PRM`'s providers (`PRV-PROV-<n>`); its kind decides the form.\"\n" +
    "        },\n" +
    "        \"form\": {\n" +
    "          \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"],\n" +
    "          \"description\": \"What the entry becomes at the provider: a change todo (internal, other process), a candidate (internal, TomSpecs), a negotiation (external, influenceable), our fork's change (open source), or a constraint (external product).\"\n" +
    "        },\n" +
    "        \"interface\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document path of the interface in our specification, e.g. `IIS/externalInterfaces/INTE-LST-4`.\"\n" +
    "        },\n" +
    "        \"neededBy\": {\n" +
    "          \"type\": \"object\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"minProperties\": 1,\n" +
    "          \"description\": \"What needs the change, and by when.\",\n" +
    "          \"properties\": {\n" +
    "            \"changeItems\": {\n" +
    "              \"$ref\": \"#/$defs/localChangeItems\"\n" +
    "            },\n" +
    "            \"features\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^FPE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's features (`FPE-…`).\"\n" +
    "            },\n" +
    "            \"stages\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^STAGE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's stages (`STAGE-…`).\"\n" +
    "            },\n" +
    "            \"byContract\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which the interface is agreed.\"\n" +
    "            },\n" +
    "            \"byImplementation\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which it is in production at the provider.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"minItems\": 1,\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#CHI-ITEM-[1-9]\\\\d*$\"\n" +
    "          },\n" +
    "          \"description\": \"Why the entry changed in this release: the change items, `<product>@<version>#CHI-ITEM-<n>`, its change marks are attributed to.\"\n" +
    "        },\n" +
    "        \"generated\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"The todos the dependency update filed for the entry, written by it, never by hand.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"required\": [\"todo\"],\n" +
    "            \"properties\": {\n" +
    "              \"todo\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "                \"description\": \"The generated todo, `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The flow it runs in, `<flow>@<quest>`.\"\n" +
    "              },\n" +
    "              \"flowStatus\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its status in that flow.\"\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its todo status.\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"localChangeItems\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"type\": \"string\",\n" +
    "        \"pattern\": \"^CHI-ITEM-[1-9][0-9]*$\"\n" +
    "      },\n" +
    "      \"description\": \"Change items of this release (`CHI-ITEM-<n>`).\"\n" +
    "    },\n" +
    "    \"phase\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^phase[1-8]$\"\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.2/dependency-change.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.2/dependency-change.schema.json\",\n" +
    "  \"title\": \"Dependency changes\",\n" +
    "  \"description\": \"The dependency changes of one release: the YAML of the `PRM`'s section `DEPCH` (media type `application/vnd.tom.tomspecs.dependency-changes+yaml`, item key `id`). Each entry is a todo of the workspace todo schema of item type `dependency-change`: its id `DEP-<n>` is its key in the `PRM`, the specification's fields are under `spec`, and remarks go into `notes`. Owner: tom_specs_model (tom_specs_release_cycles.md, the dependency changes).\",\n" +
    "  \"type\": \"array\",\n" +
    "  \"items\": {\n" +
    "    \"$ref\": \"#/$defs/entry\"\n" +
    "  },\n" +
    "  \"$defs\": {\n" +
    "    \"entry\": {\n" +
    "      \"description\": \"One dependency change: a todo of the todo schema (every todo key as it defines it, nothing else) with the item type `dependency-change`, a `DEP-<n>` id and the specification's fields under `spec`.\",\n" +
    "      \"$ref\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.2/todo.schema.json#/$defs/todo\",\n" +
    "      \"required\": [\"id\", \"item_types\", \"title\", \"spec\"],\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The entry's key in the `PRM`, `DEP-<n>`; never reused, even when the entry is dropped.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"contains\": {\n" +
    "            \"const\": \"dependency-change\"\n" +
    "          },\n" +
    "          \"description\": \"Holds `dependency-change`, the item type a `DEP-<n>` id belongs to.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"$ref\": \"#/$defs/spec\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"spec\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"The specification's fields for a dependency change, under the general todo key `spec`.\",\n" +
    "      \"required\": [\"provider\", \"form\", \"interface\", \"neededBy\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"provider\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^PRV-PROV-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The provider in the `PRM`'s providers (`PRV-PROV-<n>`); its kind decides the form.\"\n" +
    "        },\n" +
    "        \"form\": {\n" +
    "          \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"],\n" +
    "          \"description\": \"What the entry becomes at the provider: a change todo (internal, other process), a candidate (internal, TomSpecs), a negotiation (external, influenceable), our fork's change (open source), or a constraint (external product).\"\n" +
    "        },\n" +
    "        \"interface\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document path of the interface in our specification, e.g. `IIS/externalInterfaces/EIE-INTE-LST-4`.\"\n" +
    "        },\n" +
    "        \"neededBy\": {\n" +
    "          \"type\": \"object\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"minProperties\": 1,\n" +
    "          \"description\": \"What needs the change, and by when.\",\n" +
    "          \"properties\": {\n" +
    "            \"changeItems\": {\n" +
    "              \"$ref\": \"#/$defs/localChangeItems\"\n" +
    "            },\n" +
    "            \"features\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^FPE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's features (`FPE-…`).\"\n" +
    "            },\n" +
    "            \"stages\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^STAGE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's stages (`STAGE-…`).\"\n" +
    "            },\n" +
    "            \"byContract\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which the interface is agreed.\"\n" +
    "            },\n" +
    "            \"byImplementation\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which it is in production at the provider.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"minItems\": 1,\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#CHI-ITEM-[1-9]\\\\d*$\"\n" +
    "          },\n" +
    "          \"description\": \"Why the entry changed in this release: the change items, `<product>@<version>#CHI-ITEM-<n>`, its change marks are attributed to.\"\n" +
    "        },\n" +
    "        \"generated\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"The todos the dependency update filed for the entry, written by it, never by hand.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"required\": [\"todo\"],\n" +
    "            \"properties\": {\n" +
    "              \"todo\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "                \"description\": \"The generated todo, `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The flow it runs in, `<flow>@<quest>`.\"\n" +
    "              },\n" +
    "              \"flowStatus\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its status in that flow.\"\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its todo status.\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"state\": {\n" +
    "          \"enum\": [\"to-file\", \"filed\", \"accepted\", \"agreed\", \"in-work\", \"available\", \"refused\", \"withdrawn\"],\n" +
    "          \"description\": \"The entry's state, derived by the dependency update from the todos it filed (tom_specs_release_cycles.md §RCY-DEP-BAC): to be filed, filed, accepted (taken by the provider), agreed (the interface agreed), in work, available (in production at the provider: released there, or the todo completed for the other kinds), refused, withdrawn. Planning state, written by the update, never a change mark.\"\n" +
    "        },\n" +
    "        \"plannedAvailability\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[0-9]{4}-[0-9]{2}-[0-9]{2}$\",\n" +
    "          \"description\": \"The provider's expected availability, `YYYY-MM-DD`, read from the filed todo's `due`; written by the dependency update.\"\n" +
    "        },\n" +
    "        \"providerRelease\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "          \"description\": \"For a candidate entry a TomSpecs provider took: the provider's release that took the candidate, `<product>@<version>`, read from the filed candidate's `change_item` (a candidate entry files one candidate); written by the dependency update.\"\n" +
    "        },\n" +
    "        \"providerReleaseStatus\": {\n" +
    "          \"enum\": [\"planned\", \"inWork\", \"released\", \"withdrawn\"],\n" +
    "          \"description\": \"That release's status in the provider's `PRM` (`ReleaseStatus`); written by the dependency update.\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"localChangeItems\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"type\": \"string\",\n" +
    "        \"pattern\": \"^CHI-ITEM-[1-9][0-9]*$\"\n" +
    "      },\n" +
    "      \"description\": \"Change items of this release (`CHI-ITEM-<n>`).\"\n" +
    "    },\n" +
    "    \"phase\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^phase[1-8]$\"\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.3/dependency-change.schema.json":
    "{\n" +
    "  \"$schema\": \"https://json-schema.org/draft/2020-12/schema\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.3/dependency-change.schema.json\",\n" +
    "  \"title\": \"Dependency changes\",\n" +
    "  \"description\": \"The dependency changes of one release: the YAML of the `PRM`'s section `DEPCH` (media type `application/vnd.tom.tomspecs.dependency-changes+yaml`, item key `id`). Each entry is a todo of the workspace todo schema of item type `dependency-change`: its id `DEP-<n>` is its key in the `PRM`, the specification's fields are under `spec`, and remarks go into `notes`. Owner: tom_specs_model (tom_specs_release_cycles.md, the dependency changes).\",\n" +
    "  \"type\": \"array\",\n" +
    "  \"items\": {\n" +
    "    \"$ref\": \"#/$defs/entry\"\n" +
    "  },\n" +
    "  \"$defs\": {\n" +
    "    \"entry\": {\n" +
    "      \"description\": \"One dependency change: a todo of the todo schema (every todo key as it defines it, nothing else) with the item type `dependency-change`, a `DEP-<n>` id and the specification's fields under `spec`.\",\n" +
    "      \"$ref\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.3/todo.schema.json#/$defs/todo\",\n" +
    "      \"required\": [\"id\", \"item_types\", \"title\", \"spec\"],\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The entry's key in the `PRM`, `DEP-<n>`; never reused, even when the entry is dropped.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"contains\": {\n" +
    "            \"const\": \"dependency-change\"\n" +
    "          },\n" +
    "          \"description\": \"Holds `dependency-change`, the item type a `DEP-<n>` id belongs to.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"$ref\": \"#/$defs/spec\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"spec\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"The specification's fields for a dependency change, under the general todo key `spec`.\",\n" +
    "      \"required\": [\"provider\", \"form\", \"interface\", \"neededBy\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"provider\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^PRV-PROV-[1-9][0-9]*$\",\n" +
    "          \"description\": \"The provider in the `PRM`'s providers (`PRV-PROV-<n>`); its kind decides the form.\"\n" +
    "        },\n" +
    "        \"form\": {\n" +
    "          \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"],\n" +
    "          \"description\": \"What the entry becomes at the provider: a change todo (internal, other process), a candidate (internal, TomSpecs), a negotiation (external, influenceable), our fork's change (open source), or a constraint (external product).\"\n" +
    "        },\n" +
    "        \"interface\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"minLength\": 1,\n" +
    "          \"description\": \"The document path of the interface in our specification, e.g. `IIS/externalInterfaces/EIE-INTE-LST-4`.\"\n" +
    "        },\n" +
    "        \"neededBy\": {\n" +
    "          \"type\": \"object\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"minProperties\": 1,\n" +
    "          \"description\": \"What needs the change, and by when.\",\n" +
    "          \"properties\": {\n" +
    "            \"changeItems\": {\n" +
    "              \"$ref\": \"#/$defs/localChangeItems\"\n" +
    "            },\n" +
    "            \"features\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^FPE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's features (`FPE-…`).\"\n" +
    "            },\n" +
    "            \"stages\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^STAGE-[A-Z0-9]+(-[A-Z0-9]+)*$\"\n" +
    "              },\n" +
    "              \"description\": \"The Blueprint's stages (`STAGE-…`).\"\n" +
    "            },\n" +
    "            \"byContract\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which the interface is agreed.\"\n" +
    "            },\n" +
    "            \"byImplementation\": {\n" +
    "              \"$ref\": \"#/$defs/phase\",\n" +
    "              \"description\": \"The phase of ours before which it is in production at the provider.\"\n" +
    "            },\n" +
    "            \"release\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([a-z][a-z0-9_]*@)?v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "              \"description\": \"A later release of this product that needs the change, `<version>` or `<product>@<version>`; absent: this release. The entry is filed now but counts for that release's gate, not this one's, and the creation of that release's folder carries it over as its own; its phases (`byContract`, `byImplementation`) are that release's.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"changeItems\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"minItems\": 1,\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#CHI-ITEM-[1-9]\\\\d*$\"\n" +
    "          },\n" +
    "          \"description\": \"Why the entry changed in this release: the change items, `<product>@<version>#CHI-ITEM-<n>`, its change marks are attributed to.\"\n" +
    "        },\n" +
    "        \"generated\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"The todos the dependency update filed for the entry, written by it, never by hand.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"required\": [\"todo\"],\n" +
    "            \"properties\": {\n" +
    "              \"todo\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "                \"description\": \"The generated todo, `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The flow it runs in, `<flow>@<quest>`.\"\n" +
    "              },\n" +
    "              \"flowStatus\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its status in that flow.\"\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"Its todo status.\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"state\": {\n" +
    "          \"enum\": [\"to-file\", \"filed\", \"accepted\", \"agreed\", \"in-work\", \"available\", \"refused\", \"withdrawn\"],\n" +
    "          \"description\": \"The entry's state, derived by the dependency update from the todos it filed (tom_specs_release_cycles.md §RCY-DEP-BAC): to be filed, filed, accepted (taken by the provider), agreed (the interface agreed), in work, available (in production at the provider: released there, or the todo completed for the other kinds), refused, withdrawn. Planning state, written by the update, never a change mark.\"\n" +
    "        },\n" +
    "        \"plannedAvailability\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[0-9]{4}-[0-9]{2}-[0-9]{2}$\",\n" +
    "          \"description\": \"The provider's expected availability, `YYYY-MM-DD`, read from the filed todo's `due`; written by the dependency update.\"\n" +
    "        },\n" +
    "        \"providerRelease\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "          \"description\": \"For a candidate entry a TomSpecs provider took: the provider's release that took the candidate, `<product>@<version>`, read from the filed candidate's `change_item` (a candidate entry files one candidate); written by the dependency update.\"\n" +
    "        },\n" +
    "        \"providerReleaseStatus\": {\n" +
    "          \"enum\": [\"planned\", \"inWork\", \"released\", \"withdrawn\"],\n" +
    "          \"description\": \"That release's status in the provider's `PRM` (`ReleaseStatus`); written by the dependency update.\"\n" +
    "        }\n" +
    "      }\n" +
    "    },\n" +
    "    \"localChangeItems\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"items\": {\n" +
    "        \"type\": \"string\",\n" +
    "        \"pattern\": \"^CHI-ITEM-[1-9][0-9]*$\"\n" +
    "      },\n" +
    "      \"description\": \"Change items of this release (`CHI-ITEM-<n>`).\"\n" +
    "    },\n" +
    "    \"phase\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^phase[1-8]$\"\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.0/todo.schema.json":
    "{\n" +
    "  \"$schema\": \"http://json-schema.org/draft-07/schema#\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.0/todo.schema.json\",\n" +
    "  \"title\": \"Todo File Schema\",\n" +
    "  \"description\": \"Schema for YAML todo files used in the Tom workspace. OPTIONAL MEANS OMITTED-OR-NULL. Every optional field admits an explicit `null` alongside its own type, and the two say the same thing: this todo has no value for it. Only the three required keys on a todo (`id`, `description`, `status`) refuse null, because there a null is a real error rather than an absence. The reason is the writers: hand-authored and MCP-written todos omit what they do not set, but the VS Code todo panel serialises every field it knows about and fills the unset ones with null, so a UI edit to one todo would otherwise plant violations that block an unrelated commit -- the pre-commit guard validates the whole staged file. Modelling optionality as key-absence alone made that a recurring break, one field at a time (`completed_date`, `completed_by`, then `title`), so the tolerance is stated for the whole shape rather than for the fields that have failed so far. `reference` is the deliberate exception: its `path` / `url` / `description` are held by an `anyOf`, so a present-but-null key there would satisfy a constraint it does not actually meet.\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"properties\": {\n" +
    "    \"quest\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Quest ID this todo list is associated with\"\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"$ref\": \"#/$defs/scope\",\n" +
    "      \"description\": \"Global scope for all todos in this file\"\n" +
    "    },\n" +
    "    \"references\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"Global references relevant to all todos\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/reference\"\n" +
    "      }\n" +
    "    },\n" +
    "    \"created\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was created (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"updated\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was last updated (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"author\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Author of the todo file\"\n" +
    "    },\n" +
    "    \"todos\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"List of todo items\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/todo\"\n" +
    "      }\n" +
    "    }\n" +
    "  },\n" +
    "  \"required\": [\"todos\"],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"$defs\": {\n" +
    "    \"address\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"address\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The email address or messaging handle, as written.\"\n" +
    "        },\n" +
    "        \"name\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The display name.\"\n" +
    "        },\n" +
    "        \"contact\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The contact record: `[<contacts document>]#<UID>`.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\n" +
    "        \"address\"\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reminder\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"at\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"An absolute instant with its offset.\"\n" +
    "        },\n" +
    "        \"before\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"An ISO-8601 duration before `due` at `time`.\"\n" +
    "        },\n" +
    "        \"time\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"pattern\": \"^\\\\d{2}:\\\\d{2}$\",\n" +
    "          \"description\": \"With `before`: the time of day on the `due` day.\"\n" +
    "        },\n" +
    "        \"snoozed_until\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ]\n" +
    "        },\n" +
    "        \"acknowledged\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ]\n" +
    "        }\n" +
    "      },\n" +
    "      \"oneOf\": [\n" +
    "        {\n" +
    "          \"required\": [\n" +
    "            \"at\"\n" +
    "          ]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\n" +
    "            \"before\"\n" +
    "          ]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Scope definition for context\",\n" +
    "      \"properties\": {\n" +
    "        \"project\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Project name\"\n" +
    "        },\n" +
    "        \"projects\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Multiple project names\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"module\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Module name within the project\"\n" +
    "        },\n" +
    "        \"area\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Functional area (e.g., auth, api, ui)\"\n" +
    "        },\n" +
    "        \"files\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Specific files this scope affects\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Workspace-relative path (file OR directory) the scope is anchored to. Complements the named fields: `project`/`module`/`area` say WHAT, `path` says WHERE. Use it when the location is a directory, which `files` (a list of files) cannot express.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reference\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Reference to a document or resource\",\n" +
    "      \"properties\": {\n" +
    "        \"type\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Reference type (e.g., file, url, doc)\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Relative path to a file in the workspace\"\n" +
    "        },\n" +
    "        \"url\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"format\": \"uri\",\n" +
    "          \"description\": \"External URL reference\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Description of what this reference contains\"\n" +
    "        },\n" +
    "        \"lines\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Line range or location hint (e.g., '45-60', 'near class Foo')\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"anyOf\": [\n" +
    "        { \"required\": [\"path\"] },\n" +
    "        { \"required\": [\"url\"] },\n" +
    "        { \"required\": [\"description\"] }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"todo\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A single todo item\",\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\",\n" +
    "          \"description\": \"Unique text identifier for the todo (lowercase letters, digits, hyphens and underscores; starts with a letter or a digit and holds at least one letter). A leading number names the todo's group and sorts it: `001_cleanup1_akki-x` is todo 1 of group `001_cleanup` (tom_todo_model tomTodoGroupOf; this pattern is its tomTodoIdPattern, held equal by _bin/check_todo_model.py). The five accented letters are the day-of-month codes 27-31 emitted by the mandatory `tomAi_generateIdPrefix` tool (a=2026.., a=Jan.., a=1..z=26 then ä ñ ö ß ü, a=00h..x=23h), so ids of the form `<baseId>_<prefix>-<description>` validate as generated.\"\n" +
    "        },\n" +
    "        \"title\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Short descriptive title (optional)\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Full description of what needs to be done, as Markdown: CommonMark with the GitHub extensions (tables, task lists, strikethrough, autolinks).\"\n" +
    "        },\n" +
    "        \"status\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"enum\": [\"not-started\", \"in-progress\", \"blocked\", \"completed\", \"cancelled\", \"decision-needed\", \"waiting-for-repeat\", \"group\", \"none\"],\n" +
    "          \"description\": \"Current status of the todo. `waiting-for-repeat`: a repeated todo (`repeat`) that was done and waits for its next repetition (`next_repeat`; a manual rule waits until it is repeated by hand); the repeated-todo controller moves it back to `not-started` when it is due. `decision-needed` means the `decisions` list holds at least one unanswered question: the todo cannot be started without guessing at it, and `prefix*` queue iteration refuses to run it. `group`: a todo group, not work itself — its members are listed in `comprised_of`; it becomes `completed` once every member is completed or cancelled, and `group` again when a member is reopened; `prefix*` queue iteration passes it. `none`: an item that is currently not treated as a todo (the item model's status for a section, a note or an idea); it stays out of the todo and reminder handling until it is given a todo status.\"\n" +
    "        },\n" +
    "        \"priority\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"low\", \"medium\", \"high\", \"critical\", null],\n" +
    "          \"description\": \"Priority level\"\n" +
    "        },\n" +
    "        \"due\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Optional target/due date (YYYY-MM-DD). Shared todo-model field (Webwork C3 item due-date / DeepWork due date); date-only by design — timed obligations are appointments, not todos.\"\n" +
    "        },\n" +
    "        \"estimate\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Optional effort estimate as an ISO-8601 duration string (e.g. PT2H30M, P1D). Shared todo-model field used by DeepWork for slot sizing; required for a small todo tagged to a milestone.\"\n" +
    "        },\n" +
    "        \"tags\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Tags for filtering and categorization\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"scope\": {\n" +
    "          \"anyOf\": [{ \"$ref\": \"#/$defs/scope\" }, { \"type\": \"null\" }],\n" +
    "          \"description\": \"Todo-specific scope (overrides global)\"\n" +
    "        },\n" +
    "        \"decisions\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Open questions the user still has to answer before this todo can be started. An entry with no `decision` is unanswered; a todo holding one belongs in `status: decision-needed`. Archiving the todo copies this list into `decisions.<quest-id>.md` so the reasoning outlives the todo.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"summary\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"One line naming what has to be decided. Shown when the entry is collapsed, so it must be identifiable on its own.\"\n" +
    "              },\n" +
    "              \"decision_needed\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The full question: its context and the options.\"\n" +
    "              },\n" +
    "              \"decision\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The user's answer. Absent until they give one — that absence is what makes the decision open.\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"summary\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          }\n" +
    "        },\n" +
    "        \"references\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Todo-specific references\",\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reference\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"dependencies\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos that must be completed first\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocked_by\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos or quest/todo pairs that block this item\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocking\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The reverse of blocked_by: the live todos whose blocked_by names this one, as their id in the same quest or quest/todo from another. Derived, never written by hand: the extension's todo writers keep it in step with blocked_by after every write, and validate_todo_corpus.py reports a pair that does not match.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"comprised_of\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"On a group todo (status `group`): its members, as todo ids in the same quest or quest/todo from another (as blocked_by names its blockers). Each member's part_of, the reverse, is derived and never stored. The group completes by itself once every member is completed or cancelled.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocked_until\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Machine-readable publish conditions that block this item, each '<package> >= <x.y.z>' (or '>'). Met when pub.dev's latest version satisfies it. Read by _bin/check_todo_blocks.py (SCE246); prose explaining the block stays in notes.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^\\\\s*[a-z0-9_]+\\\\s*(>=|>)\\\\s*\\\\d+\\\\.\\\\d+\\\\.\\\\d+\\\\s*$\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"user_action\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The todo is the user's to do (looking at something, answering, deciding by hand): an agent only prepares and reports. A '<prefix>*' queue walk passes it by and goes on with the series; the todo panel marks it with a person icon. Absent or false: an agent's todo.\"\n" +
    "        },\n" +
    "        \"repeat\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": { \"type\": \"string\", \"enum\": [\"manual\", \"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"] },\n" +
    "            \"every\": { \"type\": \"integer\", \"minimum\": 1, \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the todo was done.\" },\n" +
    "            \"unit\": { \"type\": \"string\", \"enum\": [\"days\", \"weeks\", \"months\", \"years\"], \"description\": \"For `after`.\" },\n" +
    "            \"weekdays\": { \"type\": \"array\", \"items\": { \"type\": \"string\", \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"] }, \"minItems\": 1, \"description\": \"For `weekly`.\" },\n" +
    "            \"day\": { \"oneOf\": [{ \"type\": \"integer\", \"minimum\": 1, \"maximum\": 31 }, { \"const\": \"last\" }], \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\" },\n" +
    "            \"nth\": { \"oneOf\": [{ \"type\": \"integer\", \"minimum\": 1, \"maximum\": 5 }, { \"const\": \"last\" }], \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\" },\n" +
    "            \"weekday\": { \"type\": \"string\", \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"] },\n" +
    "            \"working_day\": { \"type\": \"string\", \"enum\": [\"first\", \"last\"], \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\" },\n" +
    "            \"month\": { \"type\": \"integer\", \"minimum\": 1, \"maximum\": 12, \"description\": \"For `yearly`.\" },\n" +
    "            \"time\": { \"type\": \"string\", \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\", \"description\": \"The time of day, local; absent: the start of the day.\" },\n" +
    "            \"until\": { \"type\": \"string\", \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\", \"description\": \"The last day a repetition may fall on.\" },\n" +
    "            \"count\": { \"type\": \"integer\", \"minimum\": 1, \"description\": \"The number of repetitions after which the todo is completed for good.\" }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_repeat\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When a `waiting-for-repeat` todo is due again, with its offset. Absent for a manual rule.\"\n" +
    "        },\n" +
    "        \"repeat_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many times the repeated todo has been done.\"\n" +
    "        },\n" +
    "        \"remind\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": { \"type\": \"string\", \"enum\": [\"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"] },\n" +
    "            \"every\": { \"type\": \"integer\", \"minimum\": 1, \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the reminder before.\" },\n" +
    "            \"unit\": { \"type\": \"string\", \"enum\": [\"days\", \"weeks\", \"months\", \"years\"], \"description\": \"For `after`.\" },\n" +
    "            \"weekdays\": { \"type\": \"array\", \"items\": { \"type\": \"string\", \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"] }, \"minItems\": 1, \"description\": \"For `weekly`.\" },\n" +
    "            \"day\": { \"oneOf\": [{ \"type\": \"integer\", \"minimum\": 1, \"maximum\": 31 }, { \"const\": \"last\" }], \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\" },\n" +
    "            \"nth\": { \"oneOf\": [{ \"type\": \"integer\", \"minimum\": 1, \"maximum\": 5 }, { \"const\": \"last\" }], \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\" },\n" +
    "            \"weekday\": { \"type\": \"string\", \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"] },\n" +
    "            \"working_day\": { \"type\": \"string\", \"enum\": [\"first\", \"last\"], \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\" },\n" +
    "            \"month\": { \"type\": \"integer\", \"minimum\": 1, \"maximum\": 12, \"description\": \"For `yearly`.\" },\n" +
    "            \"time\": { \"type\": \"string\", \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\", \"description\": \"The time of day, local; absent: the start of the day.\" },\n" +
    "            \"until\": { \"type\": \"string\", \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\", \"description\": \"The last day a reminder may fall on.\" },\n" +
    "            \"count\": { \"type\": \"integer\", \"minimum\": 1, \"description\": \"The number of reminders after which the schedule ends.\" }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_remind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the `remind` schedule rings next, with its offset. Written before the reminder is sent, so it rings once across windows, hosts and devices; absent once the schedule has ended.\"\n" +
    "        },\n" +
    "        \"remind_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many reminders the `remind` schedule has sent.\"\n" +
    "        },\n" +
    "        \"due_reminded\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the one reminder for `due` was sent, with its offset (written by the VS Code extension, so it is sent once across windows and hosts). Absent until it is sent; a change of `due` removes it.\"\n" +
    "        },\n" +
    "        \"notes\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Additional context or notes\"\n" +
    "        },\n" +
    "        \"created\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was created (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"updated\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was last updated (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"completed_date\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was completed\"\n" +
    "        },\n" +
    "        \"author\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who created the todo. Per-item counterpart of the file-level `author`. Distinct from `completed_by`: an author is recorded when the item is written, so a not-started todo legitimately has one.\"\n" +
    "        },\n" +
    "        \"completed_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who completed the todo\"\n" +
    "        },\n" +
    "        \"last_answer\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The final answer (Markdown) of the prompt-queue run that executed and completed the todo; only the last run's answer is kept. Written by the VS Code extension when a <prefix>* walk's todo is completed, removed when the todo is archived. Not edited by hand.\"\n" +
    "        },\n" +
    "        \"archived\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -archived sibling file\"\n" +
    "        },\n" +
    "        \"deleted\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -deleted sibling file\"\n" +
    "        },\n" +
    "        \"execution_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that carries the todo out when execution is agent-driven (Worktracker)\"\n" +
    "        },\n" +
    "        \"qa_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that checks the todo's result (Worktracker)\"\n" +
    "        },\n" +
    "        \"orchestration_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that orchestrates the execution bundle the todo belongs to (Worktracker)\"\n" +
    "        },\n" +
    "        \"bundle_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The execution bundle the todo is grouped into (Worktracker)\"\n" +
    "        },\n" +
    "        \"role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"The role the todo runs in: a folder name under `_ai/roles/`. A queued prompt for the todo runs as this role, before its queue item's role, the queuing process step's role and the chat variable `role`.\"\n" +
    "        },\n" +
    "        \"guidelines\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The guideline aspects the todo chooses: an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove` (nothing is sent for that section, whatever a higher level chose). A section the todo does not choose has no entry and inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.\",\n" +
    "          \"propertyNames\": {\n" +
    "            \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "          },\n" +
    "          \"additionalProperties\": {\n" +
    "            \"oneOf\": [\n" +
    "              { \"type\": \"string\", \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\" },\n" +
    "              { \"type\": \"array\", \"items\": { \"type\": \"string\", \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\" }, \"uniqueItems\": true }\n" +
    "            ]\n" +
    "          }\n" +
    "        },\n" +
    "        \"profile\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\S(?:[^\\\\n\\\\r]*\\\\S)?$\",\n" +
    "          \"description\": \"The Anthropic profile the todo is done with (a profile id of the extension's configuration). A `<prefix>*` walk, a GROUP or TODO item and the todo panel's Send / Queue run the todo with it — every stage of its iteration — before the queue item's profile and the run's default. A profile the window does not have, or one of another conversation family than the walk's session (Agent SDK vs our own history), is an error naming the todo, when queuing and when its turn comes.\"\n" +
    "        },\n" +
    "        \"chat_variables\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"properties\": {\n" +
    "            \"values\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"propertyNames\": { \"pattern\": \"^[^.\\\\s](?:[^.\\\\n\\\\r]*[^.\\\\s])?$\" },\n" +
    "              \"additionalProperties\": { \"type\": [\"string\", \"number\", \"boolean\"], \"pattern\": \"^[^\\\\n\\\\r]*$\" }\n" +
    "            },\n" +
    "            \"restore\": { \"type\": \"boolean\" }\n" +
    "          }\n" +
    "        },\n" +
    "        \"derived_from\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The todo this one was derived from (Worktracker)\"\n" +
    "        },\n" +
    "        \"feedback_source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The feedback that raised this todo (Worktracker)\"\n" +
    "        },\n" +
    "        \"on_done\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": { \"type\": \"string\", \"description\": \"The quest the instructions are sent to. Default: this todo's quest.\" },\n" +
    "            \"run\": { \"type\": \"string\", \"description\": \"The process run the instructions are sent to. Default: the run the todo is completed in (in another quest: its default run).\" },\n" +
    "            \"todos\": { \"type\": \"array\", \"items\": { \"type\": \"string\" }, \"description\": \"The targets of `unblock`: a bare id in this todo's quest, `<quest>/<id>` in another.\" },\n" +
    "            \"action\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": { \"enum\": [\"unblock\", \"notify\"] },\n" +
    "              \"description\": \"The actions, in order. Absent: none.\"\n" +
    "            },\n" +
    "            \"instructions\": { \"type\": \"string\", \"description\": \"Sent as a prompt to `quest` / `run` when the todo is completed, with a header naming the todo and its answer.\" },\n" +
    "            \"notify_prompt\": { \"type\": \"string\", \"description\": \"The done notification: sent to the run that queued the todo; with `notify` to the filed-by quest and run. Unset: the configured template when allowed, else none.\" },\n" +
    "            \"report_to\": { \"type\": \"string\", \"description\": \"The document, `path#section`, the outcome is recorded in.\" }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"filed_by\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Who filed this todo: the quest, process run, session and todo it was filed from, and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": { \"type\": \"string\" },\n" +
    "            \"run\": { \"type\": \"string\" },\n" +
    "            \"session\": { \"type\": \"string\" },\n" +
    "            \"todo\": { \"type\": \"string\" },\n" +
    "            \"at\": { \"type\": \"string\", \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\" }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"resources\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The resources this todo claims: full keys (`github/al-the-bear/tom_vscode`, `infra:vsix-release`, `ai:quests/tom_core`) or short forms resolved against `agent.workspace.yaml` (`tom_vscode`, `tom_vscode:<unit path>`). An empty list claims nothing; absent, the todo's `scope` (else the quest's defaults) says what it claims.\",\n" +
    "          \"items\": { \"type\": \"string\" }\n" +
    "        },\n" +
    "        \"claim_hold\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The queue holds this todo's claims for its group (`hold: group`) across the following stages of the same walk item, until a `claim_free` todo is completed or the item ends.\"\n" +
    "        },\n" +
    "        \"claim_free\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"When this todo is completed, the queue releases everything its group holds.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"The stored item types: `todo`, `reminder` (a later type is kept as written). Absent means `[todo]`, which every workspace todo is; the computed types (`journal-entry`, `mindmap-node`, `email`) are never written. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"summary\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"A one-line abstract. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"flag\": {\n" +
    "          \"type\": [\n" +
    "            \"boolean\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"Flagged by the user. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"start\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"The day the item may be begun (YYYY-MM-DD). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"reminders\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reminder\"\n" +
    "          },\n" +
    "          \"description\": \"One-shot reminders, in the order they were added (Webwork D1 §3.5.1): each rings once at its moment (`at`, or `before` `due` at `time`), not before `snoozed_until`; `acknowledged` records that it rang or was dismissed (the VS Code extension writes it before it sends one, so it rings once across windows and hosts). Nothing rings on a completed or cancelled todo.\"\n" +
    "        },\n" +
    "        \"categories\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"Hierarchical categories, inherited along a document tree (a leading `+` adds to the inherited set). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"related\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"An item reference: `[<document>]#<id>` or `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"label\": {\n" +
    "                \"type\": [\n" +
    "                  \"string\",\n" +
    "                  \"null\"\n" +
    "                ]\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\n" +
    "              \"$ref\"\n" +
    "            ],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"Cross references to other items that are not structure. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"assignees\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/address\"\n" +
    "          },\n" +
    "          \"description\": \"Who is to do it. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"memberships\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The list, journal or mindmap: `[<document>]#<id>`.\"\n" +
    "              },\n" +
    "              \"order\": {\n" +
    "                \"type\": [\n" +
    "                  \"string\",\n" +
    "                  \"null\"\n" +
    "                ],\n" +
    "                \"description\": \"The order key (a journal's entry date).\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\n" +
    "              \"$ref\"\n" +
    "            ],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"The lists, journals and mindmaps the item appears in besides its home. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"source\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"pattern\": \"^[A-Za-z][A-Za-z0-9+.-]*:[\\\\s\\\\S]+$\",\n" +
    "          \"description\": \"The external anchor `<scheme>:<rest>` the item came from (`mail:`, `msg:`, `web:`, `ical:` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"edited_by\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"Who edited it last, in the form of `author`. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body_type\": {\n" +
    "          \"type\": [\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The MIME type of `body` (`text/markdown`, `application/vnd.tom.webwork.<name>+yaml`, `application/pdf` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body\": {\n" +
    "          \"type\": [\n" +
    "            \"object\",\n" +
    "            \"string\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The content beyond the description, read according to `body_type`: a mapping for a Webwork type, a string for a text type, base64 text otherwise. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"presentation\": {\n" +
    "          \"type\": [\n" +
    "            \"object\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"How the body is shown (slide and list presentation). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"template\": {\n" +
    "          \"type\": [\n" +
    "            \"boolean\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"description\": \"The item is a template. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"children\": {\n" +
    "          \"type\": [\n" +
    "            \"array\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\"\n" +
    "          },\n" +
    "          \"description\": \"The container extension: ordered children, each a reference slot (`$ref`, `embedded`, `alias`) or an inline item (an item mapping starting with `id`). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"people\": {\n" +
    "          \"type\": [\n" +
    "            \"object\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"properties\": {\n" +
    "            \"from\": {\n" +
    "              \"$ref\": \"#/$defs/address\"\n" +
    "            },\n" +
    "            \"to\": {\n" +
    "              \"type\": [\n" +
    "                \"array\",\n" +
    "                \"null\"\n" +
    "              ],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"cc\": {\n" +
    "              \"type\": [\n" +
    "                \"array\",\n" +
    "                \"null\"\n" +
    "              ],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"bcc\": {\n" +
    "              \"type\": [\n" +
    "                \"array\",\n" +
    "                \"null\"\n" +
    "              ],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"mail\": {\n" +
    "          \"type\": [\n" +
    "            \"object\",\n" +
    "            \"null\"\n" +
    "          ],\n" +
    "          \"properties\": {\n" +
    "            \"message_id\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"thread_id\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"in_reply_to\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"mail_references\": {\n" +
    "              \"type\": [\n" +
    "                \"array\",\n" +
    "                \"null\"\n" +
    "              ],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"sent\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"received\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"mailbox\": {\n" +
    "              \"type\": [\n" +
    "                \"string\",\n" +
    "                \"null\"\n" +
    "              ]\n" +
    "            },\n" +
    "            \"mail_flags\": {\n" +
    "              \"type\": [\n" +
    "                \"array\",\n" +
    "                \"null\"\n" +
    "              ],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"id\", \"description\", \"status\"],\n" +
    "      \"additionalProperties\": false\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.1/todo.schema.json":
    "{\n" +
    "  \"$schema\": \"http://json-schema.org/draft-07/schema#\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.1/todo.schema.json\",\n" +
    "  \"title\": \"Todo File Schema\",\n" +
    "  \"description\": \"Schema for YAML todo files used in the Tom workspace. OPTIONAL MEANS OMITTED-OR-NULL. Every optional field admits an explicit `null` alongside its own type, and the two say the same thing: this todo has no value for it. Only the three required keys on a todo (`id`, `description`, `status`) refuse null, because there a null is a real error rather than an absence. The reason is the writers: hand-authored and MCP-written todos omit what they do not set, but the VS Code todo panel serialises every field it knows about and fills the unset ones with null, so a UI edit to one todo would otherwise plant violations that block an unrelated commit -- the pre-commit guard validates the whole staged file. Modelling optionality as key-absence alone made that a recurring break, one field at a time (`completed_date`, `completed_by`, then `title`), so the tolerance is stated for the whole shape rather than for the fields that have failed so far. `reference` is the deliberate exception: its `path` / `url` / `description` are held by an `anyOf`, so a present-but-null key there would satisfy a constraint it does not actually meet.\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"properties\": {\n" +
    "    \"quest\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Quest ID this todo list is associated with\"\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"$ref\": \"#/$defs/scope\",\n" +
    "      \"description\": \"Global scope for all todos in this file\"\n" +
    "    },\n" +
    "    \"references\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"Global references relevant to all todos\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/reference\"\n" +
    "      }\n" +
    "    },\n" +
    "    \"created\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was created (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"updated\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was last updated (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"author\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Author of the todo file\"\n" +
    "    },\n" +
    "    \"todos\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"List of todo items; an entry with `ref` is a reference entry (`$defs/pointer`).\",\n" +
    "      \"items\": {\n" +
    "        \"if\": {\n" +
    "          \"required\": [\"ref\"]\n" +
    "        },\n" +
    "        \"then\": {\n" +
    "          \"$ref\": \"#/$defs/pointer\"\n" +
    "        },\n" +
    "        \"else\": {\n" +
    "          \"$ref\": \"#/$defs/todo\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  },\n" +
    "  \"required\": [\"todos\"],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"$defs\": {\n" +
    "    \"address\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"address\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The email address or messaging handle, as written.\"\n" +
    "        },\n" +
    "        \"name\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The display name.\"\n" +
    "        },\n" +
    "        \"contact\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The contact record: `[<contacts document>]#<UID>`.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"address\"],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reminder\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"at\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An absolute instant with its offset.\"\n" +
    "        },\n" +
    "        \"before\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An ISO-8601 duration before `due` at `time`.\"\n" +
    "        },\n" +
    "        \"time\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{2}:\\\\d{2}$\",\n" +
    "          \"description\": \"With `before`: the time of day on the `due` day.\"\n" +
    "        },\n" +
    "        \"snoozed_until\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        },\n" +
    "        \"acknowledged\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        }\n" +
    "      },\n" +
    "      \"oneOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"at\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"before\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Scope definition for context\",\n" +
    "      \"properties\": {\n" +
    "        \"project\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Project name\"\n" +
    "        },\n" +
    "        \"projects\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Multiple project names\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"module\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Module name within the project\"\n" +
    "        },\n" +
    "        \"area\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Functional area (e.g., auth, api, ui)\"\n" +
    "        },\n" +
    "        \"files\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Specific files this scope affects\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Workspace-relative path (file OR directory) the scope is anchored to. Complements the named fields: `project`/`module`/`area` say WHAT, `path` says WHERE. Use it when the location is a directory, which `files` (a list of files) cannot express.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reference\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Reference to a document or resource\",\n" +
    "      \"properties\": {\n" +
    "        \"type\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Reference type (e.g., file, url, doc)\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Relative path to a file in the workspace\"\n" +
    "        },\n" +
    "        \"url\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"format\": \"uri\",\n" +
    "          \"description\": \"External URL reference\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Description of what this reference contains\"\n" +
    "        },\n" +
    "        \"lines\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Line range or location hint (e.g., '45-60', 'near class Foo')\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"anyOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"path\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"url\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"description\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"todo\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A single todo item\",\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Unique text identifier for the todo (lowercase letters, digits, hyphens and underscores; starts with a letter or a digit and holds at least one letter). A leading number names the todo's group and sorts it: `001_cleanup1_akki-x` is todo 1 of group `001_cleanup` (tom_todo_model tomTodoGroupOf; this pattern is its tomTodoIdPattern, held equal by _bin/check_todo_model.py). The five accented letters are the day-of-month codes 27-31 emitted by the mandatory `tomAi_generateIdPrefix` tool (a=2026.., a=Jan.., a=1..z=26 then ä ñ ö ß ü, a=00h..x=23h), so ids of the form `<baseId>_<prefix>-<description>` validate as generated. An issue item (`item_types` holding `issue`) has an issue id instead: `<KEY>-<date code><two letters>[<letter>]` (`$defs/issueId`, tom_todo_model `tomIssueIdPattern`). The pattern applies by the item's type (`allOf` below): the todo id pattern, or the issue id.\"\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "          \"description\": \"A reference entry (pointer) to a todo of another quest, `<quest>/<id>`: an entry with exactly `id` and `ref`, its id the record's (`$defs/pointer`). Never on a todo with other fields.\"\n" +
    "        },\n" +
    "        \"title\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Short descriptive title (optional)\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Full description of what needs to be done, as Markdown: CommonMark with the GitHub extensions (tables, task lists, strikethrough, autolinks).\"\n" +
    "        },\n" +
    "        \"work_analysis\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"How the todo is done (Markdown): the description says what (ending with DONE WHEN), the notes how it went.\"\n" +
    "        },\n" +
    "        \"status\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"enum\": [\"not-started\", \"in-progress\", \"blocked\", \"completed\", \"cancelled\", \"decision-needed\", \"failed\", \"waiting-for-repeat\", \"group\", \"none\"],\n" +
    "          \"description\": \"Current status of the todo. `waiting-for-repeat`: a repeated todo (`repeat`) that was done and waits for its next repetition (`next_repeat`; a manual rule waits until it is repeated by hand); the repeated-todo controller moves it back to `not-started` when it is due. `decision-needed` means the `decisions` list holds at least one unanswered question: the todo cannot be started without guessing at it, and `prefix*` queue iteration refuses to run it. `group`: a todo group, not work itself — its members are listed in `comprised_of`; it becomes `completed` once every member is completed or cancelled, and `group` again when a member is reopened; `prefix*` queue iteration passes it. `none`: an item that is currently not treated as a todo (the item model's status for a section, a note or an idea); it stays out of the todo and reminder handling until it is given a todo status. `failed`: the todo's work did not succeed (typically set by a process's end, e.g. a negotiation refused); it is open and needs attention, a walk stops at it as at `decision-needed`, a todo it blocks stays blocked, and replanning sets it back to `not-started` or to `cancelled`.\"\n" +
    "        },\n" +
    "        \"priority\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"low\", \"medium\", \"high\", \"critical\", null],\n" +
    "          \"description\": \"Priority level\"\n" +
    "        },\n" +
    "        \"due\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Optional target/due date (YYYY-MM-DD). Shared todo-model field (Webwork C3 item due-date / DeepWork due date); date-only by design — timed obligations are appointments, not todos.\"\n" +
    "        },\n" +
    "        \"estimate\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Optional effort estimate as an ISO-8601 duration string (e.g. PT2H30M, P1D). Shared todo-model field used by DeepWork for slot sizing; required for a small todo tagged to a milestone.\"\n" +
    "        },\n" +
    "        \"tags\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Tags for filtering and categorization\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"product\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*$\",\n" +
    "          \"description\": \"The product the todo belongs to: a product id of the todo's quest (its `quest.yaml`). Required on a release todo and a candidates group; no default.\"\n" +
    "        },\n" +
    "        \"release\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "          \"description\": \"On a release todo: the release it serves, `<product>@<version>` (e.g. `tom_uam@1.1.0`). A release has exactly one release todo.\"\n" +
    "        },\n" +
    "        \"release_phase\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a release phase todo: the id of the release process's phase it serves.\"\n" +
    "        },\n" +
    "        \"change_item\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\",\n" +
    "          \"description\": \"The change item this todo is, `<product>@<version>#<change item id>`: the id of its entry in the release's `PRM` change set (`CHI-ITEM-<n>`), written when it is planned into a release's change set. The pattern accepts any list-item id; that it names an item of that release is the `PRM`'s check.\"\n" +
    "        },\n" +
    "        \"scope\": {\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/scope\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"type\": \"null\"\n" +
    "            }\n" +
    "          ],\n" +
    "          \"description\": \"Todo-specific scope (overrides global)\"\n" +
    "        },\n" +
    "        \"decisions\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Open questions the user still has to answer before this todo can be started. An entry with no `decision` is unanswered; a todo holding one belongs in `status: decision-needed`. Archiving the todo copies this list into `decisions.<quest-id>.md` so the reasoning outlives the todo.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"summary\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"One line naming what has to be decided. Shown when the entry is collapsed, so it must be identifiable on its own.\"\n" +
    "              },\n" +
    "              \"decision_needed\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The full question: its context and the options.\"\n" +
    "              },\n" +
    "              \"decision\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The user's answer. Absent until they give one — that absence is what makes the decision open.\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"summary\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          }\n" +
    "        },\n" +
    "        \"references\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Todo-specific references\",\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reference\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"dependencies\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos that must be completed first\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocked_by\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos or quest/todo pairs that block this item\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocking\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The reverse of blocked_by: the live todos whose blocked_by names this one, as their id in the same quest or quest/todo from another. Derived, never written by hand: the extension's todo writers keep it in step with blocked_by after every write, and validate_todo_corpus.py reports a pair that does not match.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"comprised_of\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"On a group todo (status `group`): its members, as todo ids in the same quest or quest/todo from another (as blocked_by names its blockers). Each member's part_of, the reverse, is derived and never stored. The group completes by itself once every member is completed or cancelled.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"phases\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"array\",\n" +
    "            \"minItems\": 1,\n" +
    "            \"items\": {\n" +
    "              \"type\": \"string\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"description\": \"On a group: its phases, each a non-empty list of member ids (as in `comprised_of`, also `<quest>/<id>`); every member is in exactly one phase, and a member depends only on members of earlier phases. A group without phases is one phase.\"\n" +
    "        },\n" +
    "        \"group_kind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"release\", \"release_phase\", \"candidates\", null],\n" +
    "          \"description\": \"What a group is in a release: `release` (the release todo: `release` and `product` required, a member of no group), `release_phase` (a release phase todo: `release_phase` required, a member of exactly one release todo and of no other group), `candidates` (the product's candidates group: `product` required, one per product). Absent: an ordinary group.\"\n" +
    "        },\n" +
    "        \"work_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a group: the process that runs it when it is queued (a process id), or `none`; the nearest group up the chain that sets it wins.\"\n" +
    "        },\n" +
    "        \"blocked_until\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Machine-readable publish conditions that block this item, each '<package> >= <x.y.z>' (or '>'). Met when pub.dev's latest version satisfies it. Read by _bin/check_todo_blocks.py (SCE246); prose explaining the block stays in notes.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^\\\\s*[a-z0-9_]+\\\\s*(>=|>)\\\\s*\\\\d+\\\\.\\\\d+\\\\.\\\\d+\\\\s*$\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"user_action\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The todo is the user's to do (looking at something, answering, deciding by hand): an agent only prepares and reports. A '<prefix>*' queue walk passes it by and goes on with the series; the todo panel marks it with a person icon. Absent or false: an agent's todo.\"\n" +
    "        },\n" +
    "        \"repeat\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"manual\", \"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the todo was done.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a repetition may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of repetitions after which the todo is completed for good.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_repeat\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When a `waiting-for-repeat` todo is due again, with its offset. Absent for a manual rule.\"\n" +
    "        },\n" +
    "        \"repeat_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many times the repeated todo has been done.\"\n" +
    "        },\n" +
    "        \"remind\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the reminder before.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a reminder may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of reminders after which the schedule ends.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_remind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the `remind` schedule rings next, with its offset. Written before the reminder is sent, so it rings once across windows, hosts and devices; absent once the schedule has ended.\"\n" +
    "        },\n" +
    "        \"remind_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many reminders the `remind` schedule has sent.\"\n" +
    "        },\n" +
    "        \"remind_target\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A reminder is also delivered as `remind_prompt` to this quest and run.\"\n" +
    "        },\n" +
    "        \"remind_prompt\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The prompt a reminder delivers to `remind_target`.\"\n" +
    "        },\n" +
    "        \"due_reminded\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the one reminder for `due` was sent, with its offset (written by the VS Code extension, so it is sent once across windows and hosts). Absent until it is sent; a change of `due` removes it.\"\n" +
    "        },\n" +
    "        \"notes\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Additional context or notes\"\n" +
    "        },\n" +
    "        \"created\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was created (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"updated\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was last updated (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"completed_date\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was completed\"\n" +
    "        },\n" +
    "        \"author\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who created the todo. Per-item counterpart of the file-level `author`. Distinct from `completed_by`: an author is recorded when the item is written, so a not-started todo legitimately has one.\"\n" +
    "        },\n" +
    "        \"completed_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who completed the todo\"\n" +
    "        },\n" +
    "        \"last_answer\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The final answer (Markdown) of the prompt-queue run that executed and completed the todo; only the last run's answer is kept. Written by the VS Code extension when a <prefix>* walk's todo is completed, removed when the todo is archived. Not edited by hand.\"\n" +
    "        },\n" +
    "        \"archived\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -archived sibling file\"\n" +
    "        },\n" +
    "        \"deleted\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -deleted sibling file\"\n" +
    "        },\n" +
    "        \"execution_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that carries the todo out when execution is agent-driven (Worktracker)\"\n" +
    "        },\n" +
    "        \"qa_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that checks the todo's result (Worktracker)\"\n" +
    "        },\n" +
    "        \"orchestration_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that orchestrates the execution bundle the todo belongs to (Worktracker)\"\n" +
    "        },\n" +
    "        \"bundle_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The execution bundle the todo is grouped into (Worktracker)\"\n" +
    "        },\n" +
    "        \"role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"The role the todo runs in: a folder name under `_ai/roles/`. A queued prompt for the todo runs as this role, before its queue item's role, the queuing process step's role and the chat variable `role`.\"\n" +
    "        },\n" +
    "        \"guidelines\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The guideline aspects the todo chooses: an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove` (nothing is sent for that section, whatever a higher level chose). A section the todo does not choose has no entry and inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.\",\n" +
    "          \"propertyNames\": {\n" +
    "            \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "          },\n" +
    "          \"additionalProperties\": {\n" +
    "            \"oneOf\": [\n" +
    "              {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "              },\n" +
    "              {\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "                },\n" +
    "                \"uniqueItems\": true\n" +
    "              }\n" +
    "            ]\n" +
    "          }\n" +
    "        },\n" +
    "        \"guidelines_text\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A free-text Markdown guideline, sent after the aspect guidelines (`guidelines`) and summed along group → todo.\"\n" +
    "        },\n" +
    "        \"profile\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\S(?:[^\\\\n\\\\r]*\\\\S)?$\",\n" +
    "          \"description\": \"The Anthropic profile the todo is done with (a profile id of the extension's configuration). A `<prefix>*` walk, a GROUP or TODO item and the todo panel's Send / Queue run the todo with it — every stage of its iteration — before the queue item's profile and the run's default. A profile the window does not have, or one of another conversation family than the walk's session (Agent SDK vs our own history), is an error naming the todo, when queuing and when its turn comes.\"\n" +
    "        },\n" +
    "        \"chat_variables\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"properties\": {\n" +
    "            \"values\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"propertyNames\": {\n" +
    "                \"pattern\": \"^[^.\\\\s](?:[^.\\\\n\\\\r]*[^.\\\\s])?$\"\n" +
    "              },\n" +
    "              \"additionalProperties\": {\n" +
    "                \"type\": [\"string\", \"number\", \"boolean\"],\n" +
    "                \"pattern\": \"^[^\\\\n\\\\r]*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"restore\": {\n" +
    "              \"type\": \"boolean\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"revisioning_mode\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"main\", \"releasebranch-strict\", \"releasebranch-free\", null],\n" +
    "          \"description\": \"How the unit queued at this level is revisioned; overrides the quest's setting and is not applied on a member running inside a queued unit.\"\n" +
    "        },\n" +
    "        \"review\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"review\", \"no_review\", \"default\", null],\n" +
    "          \"description\": \"Whether the work is reviewed; the most specific value that is not `default` wins.\"\n" +
    "        },\n" +
    "        \"derived_from\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The todo this one was derived from (Worktracker)\"\n" +
    "        },\n" +
    "        \"feedback_source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The feedback that raised this todo (Worktracker)\"\n" +
    "        },\n" +
    "        \"on_done\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The quest the instructions are sent to. Default: this todo's quest.\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The process run the instructions are sent to. Default: the run the todo is completed in (in another quest: its default run).\"\n" +
    "            },\n" +
    "            \"todos\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"description\": \"The targets of `unblock`: a bare id in this todo's quest, `<quest>/<id>` in another.\"\n" +
    "            },\n" +
    "            \"action\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"enum\": [\"unblock\", \"notify\"]\n" +
    "              },\n" +
    "              \"description\": \"The actions, in order. Absent: none.\"\n" +
    "            },\n" +
    "            \"instructions\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Sent as a prompt to `quest` / `run` when the todo is completed, with a header naming the todo and its answer.\"\n" +
    "            },\n" +
    "            \"finished_prompt\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Always queued in the same quest and run, directly after the todo; for a group it is the group-finished prompt.\"\n" +
    "            },\n" +
    "            \"notify_prompt\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The done notification: sent to the run that queued the todo; with `notify` to the filed-by quest and run. Unset: the configured template when allowed, else none.\"\n" +
    "            },\n" +
    "            \"report_to\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The document, `path#section`, the outcome is recorded in.\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"on_event\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The events the todo reacts to besides its completion (`on_done`): `when` a core status change (`status`), a flow status change (`flow`, optionally of one `flow` only) or a member added to the group (`member_added`); `from` / `to` narrow a status change; `action` takes `on_done`'s actions and `dependency_update`; `instructions` are sent to `quest` / `run`.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"when\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"when\": {\n" +
    "                \"enum\": [\"status\", \"flow\", \"member_added\"]\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"from\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"to\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"action\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                    }\n" +
    "                  }\n" +
    "                ]\n" +
    "              },\n" +
    "              \"quest\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"instructions\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"processes\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The processes started on the todo, the only place their state is kept; one entry per process and owner. A process with prompts keeps its `position` (the process stack), `variables` (its run parameters) and lane `run`; a state-only process (a flow facet `_ai/processes/<id>/<id>.flow.yaml`, no prompts) keeps its `status`. `history`: `{status or position, at, by}`, newest last, capped at the facet's `historyLimit` (default 10).\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"process\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"process\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"owner\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"position\": {},\n" +
    "              \"variables\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"history\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"object\",\n" +
    "                  \"required\": [\"at\"],\n" +
    "                  \"additionalProperties\": false,\n" +
    "                  \"properties\": {\n" +
    "                    \"status\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    },\n" +
    "                    \"position\": {},\n" +
    "                    \"at\": {\n" +
    "                      \"type\": \"string\",\n" +
    "                      \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                    },\n" +
    "                    \"by\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"oneOf\": [\n" +
    "                    {\n" +
    "                      \"required\": [\"status\"]\n" +
    "                    },\n" +
    "                    {\n" +
    "                      \"required\": [\"position\"]\n" +
    "                    }\n" +
    "                  ]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"filed_by\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Who filed this todo: the quest, process run, session and todo it was filed from, and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"session\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"todo\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"at\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"resources\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The resources this todo claims in addition to its packages (`scope.projects`), in the resource notation `<type>://<server>[:<port>]/<part>`: `git://<server>/<owner>/<repository>[@<branch>][#<path>]` (a path ending in `/` is a folder; no globs), `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`, `named://<name>` (tom_todo_model `TomTodoResource`). Older forms (`<owner>/<repository>[#<glob>]`, `github/…`, `ai:…`, `infra:…`) are read and mapped never narrower, and warned about. An empty list claims nothing; absent, the todo's `scope` (else the quest's defaults) says what it claims.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"claim_hold\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The queue holds this todo's claims for its group (`hold: group`) across the following stages of the same walk item, until a `claim_free` todo is completed or the item ends.\"\n" +
    "        },\n" +
    "        \"claim_free\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"When this todo is completed, the queue releases everything its group holds.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"The stored item types: `todo`, `reminder`, `issue`, `dependency-change` (a later type is kept as written). Absent means `[todo]`, which every workspace todo is; the computed types (`journal-entry`, `mindmap-node`, `email`) are never written. An `issue` item lives in a quest's `issues*.todo.yaml` file and carries the `issue` mapping; a `dependency-change` item is an entry of the dependency changes of a release's `PRM` (its id `DEP-<n>`, its specification fields under `spec`), never a todo file's entry. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional.\"\n" +
    "        },\n" +
    "        \"summary\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A one-line abstract. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"flag\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"Flagged by the user. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"start\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"The day the item may be begun (YYYY-MM-DD). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"reminders\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reminder\"\n" +
    "          },\n" +
    "          \"description\": \"One-shot reminders, in the order they were added (Webwork D1 §3.5.1): each rings once at its moment (`at`, or `before` `due` at `time`), not before `snoozed_until`; `acknowledged` records that it rang or was dismissed (the VS Code extension writes it before it sends one, so it rings once across windows and hosts). Nothing rings on a completed or cancelled todo.\"\n" +
    "        },\n" +
    "        \"categories\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"Hierarchical categories, inherited along a document tree (a leading `+` adds to the inherited set). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"related\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"An item reference: `[<document>]#<id>` or `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"label\": {\n" +
    "                \"type\": [\"string\", \"null\"]\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"Cross references to other items that are not structure. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"assignees\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/address\"\n" +
    "          },\n" +
    "          \"description\": \"Who is to do it. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"memberships\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The list, journal or mindmap: `[<document>]#<id>`.\"\n" +
    "              },\n" +
    "              \"order\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The order key (a journal's entry date).\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"The lists, journals and mindmaps the item appears in besides its home. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z][A-Za-z0-9+.-]*:[\\\\s\\\\S]+$\",\n" +
    "          \"description\": \"The external anchor `<scheme>:<rest>` the item came from (`mail:`, `msg:`, `web:`, `ical:` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The todo's link into the specifications, as tom_specs writes it: `provider`, `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys are kept as written.\",\n" +
    "          \"properties\": {\n" +
    "            \"provider\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"form\": {\n" +
    "              \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"]\n" +
    "            },\n" +
    "            \"interface\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"neededBy\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"changeItems\": {},\n" +
    "                \"features\": {},\n" +
    "                \"stages\": {},\n" +
    "                \"byContract\": {},\n" +
    "                \"byImplementation\": {}\n" +
    "              }\n" +
    "            },\n" +
    "            \"changeItems\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"generated\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"todo\": {},\n" +
    "                  \"flow\": {},\n" +
    "                  \"flowStatus\": {},\n" +
    "                  \"status\": {}\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"origin_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The issue link of a todo raised from an issue: the origin's correlation id.\"\n" +
    "        },\n" +
    "        \"internal_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The internal correlation id of a todo raised from an issue.\"\n" +
    "        },\n" +
    "        \"edited_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who edited it last, in the form of `author`. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The MIME type of `body` (`text/markdown`, `application/vnd.tom.webwork.<name>+yaml`, `application/pdf` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body\": {\n" +
    "          \"type\": [\"object\", \"string\", \"null\"],\n" +
    "          \"description\": \"The content beyond the description, read according to `body_type`: a mapping for a Webwork type, a string for a text type, base64 text otherwise. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"presentation\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"How the body is shown (slide and list presentation). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"template\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The item is a template. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"children\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\"\n" +
    "          },\n" +
    "          \"description\": \"The container extension: ordered children, each a reference slot (`$ref`, `embedded`, `alias`) or an inline item (an item mapping starting with `id`). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"people\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"from\": {\n" +
    "              \"$ref\": \"#/$defs/address\"\n" +
    "            },\n" +
    "            \"to\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"cc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"bcc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"mail\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"message_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"thread_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"in_reply_to\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_references\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"sent\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"received\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mailbox\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_flags\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"issue\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The issue extension of an `issue` item (build_tom issues_in_quests.md § 2.3). Its lifecycle runs in `processes` (the state-only process `issue`).\",\n" +
    "          \"properties\": {\n" +
    "            \"severity\": {\n" +
    "              \"enum\": [\"critical\", \"high\", \"normal\", \"low\"],\n" +
    "              \"description\": \"Default `normal`.\"\n" +
    "            },\n" +
    "            \"reporter\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"login\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"name\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"anyOf\": [\n" +
    "                {\n" +
    "                  \"required\": [\"login\"]\n" +
    "                },\n" +
    "                {\n" +
    "                  \"required\": [\"name\"]\n" +
    "                }\n" +
    "              ]\n" +
    "            },\n" +
    "            \"report\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"url\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"labels\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"context\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"expected\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"root_cause\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"resolution\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"duplicate_of\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"candidate\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "            },\n" +
    "            \"change_items\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"tests\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"required\": [\"project\"],\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"project\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_.-]*$\"\n" +
    "                  },\n" +
    "                  \"module\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  },\n" +
    "                  \"ids\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"scanned\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                  },\n" +
    "                  \"spec_sections\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"mirror\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"status\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"at\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"migrated_from\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"ids\": {\n" +
    "                  \"type\": \"array\",\n" +
    "                  \"items\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"id\", \"description\", \"status\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"allOf\": [\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"enum\": [\"issue\", \"dependency-change\"]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/issueId\"\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "                  }\n" +
    "                ]\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"else\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"issue\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/issueId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"dependency-change\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"ref\"],\n" +
    "            \"properties\": {\n" +
    "              \"ref\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": false\n" +
    "        }\n" +
    "      ]\n" +
    "    },\n" +
    "    \"issueId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$\",\n" +
    "      \"description\": \"An issue id: the quest's issue key (2-6 upper case letters and digits, starting with a letter), the four-letter date code and a suffix of two or three letters. Accepted only on an item whose `item_types` holds `issue`.\"\n" +
    "    },\n" +
    "    \"dependencyChangeId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "      \"description\": \"A dependency change's id, `DEP-<n>`: its key in the dependency changes of a release's `PRM` (tom_specs_model, schema `dependency-change`). Accepted only on an item whose `item_types` holds `dependency-change`.\"\n" +
    "    },\n" +
    "    \"pointer\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A reference entry: stands for the todo `ref` names in another quest (the record, the only place its fields are written). Exactly `id` and `ref`; the id equals the record's.\",\n" +
    "      \"required\": [\"id\", \"ref\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/issueId\"\n" +
    "            }\n" +
    "          ]\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.2/todo.schema.json":
    "{\n" +
    "  \"$schema\": \"http://json-schema.org/draft-07/schema#\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.2/todo.schema.json\",\n" +
    "  \"title\": \"Todo File Schema\",\n" +
    "  \"description\": \"Schema for YAML todo files used in the Tom workspace. OPTIONAL MEANS OMITTED-OR-NULL. Every optional field admits an explicit `null` alongside its own type, and the two say the same thing: this todo has no value for it. Only the three required keys on a todo (`id`, `description`, `status`) refuse null, because there a null is a real error rather than an absence. The reason is the writers: hand-authored and MCP-written todos omit what they do not set, but the VS Code todo panel serialises every field it knows about and fills the unset ones with null, so a UI edit to one todo would otherwise plant violations that block an unrelated commit -- the pre-commit guard validates the whole staged file. Modelling optionality as key-absence alone made that a recurring break, one field at a time (`completed_date`, `completed_by`, then `title`), so the tolerance is stated for the whole shape rather than for the fields that have failed so far. `reference` is the deliberate exception: its `path` / `url` / `description` are held by an `anyOf`, so a present-but-null key there would satisfy a constraint it does not actually meet.\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"properties\": {\n" +
    "    \"quest\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Quest ID this todo list is associated with\"\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"$ref\": \"#/$defs/scope\",\n" +
    "      \"description\": \"Global scope for all todos in this file\"\n" +
    "    },\n" +
    "    \"references\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"Global references relevant to all todos\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/reference\"\n" +
    "      }\n" +
    "    },\n" +
    "    \"created\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was created (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"updated\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was last updated (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"author\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Author of the todo file\"\n" +
    "    },\n" +
    "    \"todos\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"List of todo items; an entry with `ref` is a reference entry (`$defs/pointer`).\",\n" +
    "      \"items\": {\n" +
    "        \"if\": {\n" +
    "          \"required\": [\"ref\"]\n" +
    "        },\n" +
    "        \"then\": {\n" +
    "          \"$ref\": \"#/$defs/pointer\"\n" +
    "        },\n" +
    "        \"else\": {\n" +
    "          \"$ref\": \"#/$defs/todo\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  },\n" +
    "  \"required\": [\"todos\"],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"$defs\": {\n" +
    "    \"address\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"address\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The email address or messaging handle, as written.\"\n" +
    "        },\n" +
    "        \"name\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The display name.\"\n" +
    "        },\n" +
    "        \"contact\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The contact record: `[<contacts document>]#<UID>`.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"address\"],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reminder\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"at\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An absolute instant with its offset.\"\n" +
    "        },\n" +
    "        \"before\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An ISO-8601 duration before `due` at `time`.\"\n" +
    "        },\n" +
    "        \"time\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{2}:\\\\d{2}$\",\n" +
    "          \"description\": \"With `before`: the time of day on the `due` day.\"\n" +
    "        },\n" +
    "        \"snoozed_until\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        },\n" +
    "        \"acknowledged\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        }\n" +
    "      },\n" +
    "      \"oneOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"at\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"before\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Scope definition for context\",\n" +
    "      \"properties\": {\n" +
    "        \"project\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Project name\"\n" +
    "        },\n" +
    "        \"projects\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Multiple project names\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"module\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Module name within the project\"\n" +
    "        },\n" +
    "        \"area\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Functional area (e.g., auth, api, ui)\"\n" +
    "        },\n" +
    "        \"files\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Specific files this scope affects\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Workspace-relative path (file OR directory) the scope is anchored to. Complements the named fields: `project`/`module`/`area` say WHAT, `path` says WHERE. Use it when the location is a directory, which `files` (a list of files) cannot express.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reference\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Reference to a document or resource\",\n" +
    "      \"properties\": {\n" +
    "        \"type\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Reference type (e.g., file, url, doc)\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Relative path to a file in the workspace\"\n" +
    "        },\n" +
    "        \"url\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"format\": \"uri\",\n" +
    "          \"description\": \"External URL reference\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Description of what this reference contains\"\n" +
    "        },\n" +
    "        \"lines\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Line range or location hint (e.g., '45-60', 'near class Foo')\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"anyOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"path\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"url\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"description\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"todo\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A single todo item\",\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Unique text identifier for the todo (lowercase letters, digits, hyphens and underscores; starts with a letter or a digit and holds at least one letter). A leading number names the todo's group and sorts it: `001_cleanup1_akki-x` is todo 1 of group `001_cleanup` (tom_todo_model tomTodoGroupOf; this pattern is its tomTodoIdPattern, held equal by _bin/check_todo_model.py). The five accented letters are the day-of-month codes 27-31 emitted by the mandatory `tomAi_generateIdPrefix` tool (a=2026.., a=Jan.., a=1..z=26 then ä ñ ö ß ü, a=00h..x=23h), so ids of the form `<baseId>_<prefix>-<description>` validate as generated. An issue item (`item_types` holding `issue`) has an issue id instead: `<KEY>-<date code><two letters>[<letter>]` (`$defs/issueId`, tom_todo_model `tomIssueIdPattern`). The pattern applies by the item's type (`allOf` below): the todo id pattern, or the issue id.\"\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "          \"description\": \"A reference entry (pointer) to a todo of another quest, `<quest>/<id>`: an entry with exactly `id` and `ref`, its id the record's (`$defs/pointer`). Never on a todo with other fields.\"\n" +
    "        },\n" +
    "        \"title\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Short descriptive title (optional)\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Full description of what needs to be done, as Markdown: CommonMark with the GitHub extensions (tables, task lists, strikethrough, autolinks).\"\n" +
    "        },\n" +
    "        \"work_analysis\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"How the todo is done (Markdown): the description says what (ending with DONE WHEN), the notes how it went.\"\n" +
    "        },\n" +
    "        \"status\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"enum\": [\"not-started\", \"in-progress\", \"blocked\", \"completed\", \"cancelled\", \"decision-needed\", \"failed\", \"waiting-for-repeat\", \"group\", \"none\"],\n" +
    "          \"description\": \"Current status of the todo. `waiting-for-repeat`: a repeated todo (`repeat`) that was done and waits for its next repetition (`next_repeat`; a manual rule waits until it is repeated by hand); the repeated-todo controller moves it back to `not-started` when it is due. `decision-needed` means the `decisions` list holds at least one unanswered question: the todo cannot be started without guessing at it, and `prefix*` queue iteration refuses to run it. `group`: a todo group, not work itself — its members are listed in `comprised_of`; it becomes `completed` once every member is completed or cancelled, and `group` again when a member is reopened; `prefix*` queue iteration passes it. `none`: an item that is currently not treated as a todo (the item model's status for a section, a note or an idea); it stays out of the todo and reminder handling until it is given a todo status. `failed`: the todo's work did not succeed (typically set by a process's end, e.g. a negotiation refused); it is open and needs attention, a walk stops at it as at `decision-needed`, a todo it blocks stays blocked, and replanning sets it back to `not-started` or to `cancelled`.\"\n" +
    "        },\n" +
    "        \"priority\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"low\", \"medium\", \"high\", \"critical\", null],\n" +
    "          \"description\": \"Priority level\"\n" +
    "        },\n" +
    "        \"due\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Optional target/due date (YYYY-MM-DD). Shared todo-model field (Webwork C3 item due-date / DeepWork due date); date-only by design — timed obligations are appointments, not todos.\"\n" +
    "        },\n" +
    "        \"estimate\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Optional effort estimate as an ISO-8601 duration string (e.g. PT2H30M, P1D). Shared todo-model field used by DeepWork for slot sizing; required for a small todo tagged to a milestone.\"\n" +
    "        },\n" +
    "        \"tags\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Tags for filtering and categorization\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"product\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*$\",\n" +
    "          \"description\": \"The product the todo belongs to: a product id of the todo's quest (its `quest.yaml`). Required on a release todo and a candidates group; no default.\"\n" +
    "        },\n" +
    "        \"release\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "          \"description\": \"On a release todo: the release it serves, `<product>@<version>` (e.g. `tom_uam@1.1.0`). A release has exactly one release todo.\"\n" +
    "        },\n" +
    "        \"release_phase\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a release phase todo: the id of the release process's phase it serves.\"\n" +
    "        },\n" +
    "        \"change_item\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\",\n" +
    "          \"description\": \"The change item this todo is, `<product>@<version>#<change item id>`: the id of its entry in the release's `PRM` change set (`CHI-ITEM-<n>`), written when it is planned into a release's change set. The pattern accepts any list-item id; that it names an item of that release is the `PRM`'s check.\"\n" +
    "        },\n" +
    "        \"scope\": {\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/scope\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"type\": \"null\"\n" +
    "            }\n" +
    "          ],\n" +
    "          \"description\": \"Todo-specific scope (overrides global)\"\n" +
    "        },\n" +
    "        \"decisions\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Open questions the user still has to answer before this todo can be started. An entry with no `decision` is unanswered; a todo holding one belongs in `status: decision-needed`. Archiving the todo copies this list into `decisions.<quest-id>.md` so the reasoning outlives the todo.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"summary\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"One line naming what has to be decided. Shown when the entry is collapsed, so it must be identifiable on its own.\"\n" +
    "              },\n" +
    "              \"decision_needed\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The full question: its context and the options.\"\n" +
    "              },\n" +
    "              \"decision\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The user's answer. Absent until they give one — that absence is what makes the decision open.\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"summary\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          }\n" +
    "        },\n" +
    "        \"references\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Todo-specific references\",\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reference\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"dependencies\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos that must be completed first\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocked_by\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos or quest/todo pairs that block this item\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocking\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The reverse of blocked_by: the live todos whose blocked_by names this one, as their id in the same quest or quest/todo from another. Derived, never written by hand: the extension's todo writers keep it in step with blocked_by after every write, and validate_todo_corpus.py reports a pair that does not match.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"comprised_of\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"On a group todo (status `group`): its members, as todo ids in the same quest or quest/todo from another (as blocked_by names its blockers). Each member's part_of, the reverse, is derived and never stored. The group completes by itself once every member is completed or cancelled.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"phases\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"array\",\n" +
    "            \"minItems\": 1,\n" +
    "            \"items\": {\n" +
    "              \"type\": \"string\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"description\": \"On a group: its phases, each a non-empty list of member ids (as in `comprised_of`, also `<quest>/<id>`); every member is in exactly one phase, and a member depends only on members of earlier phases. A group without phases is one phase.\"\n" +
    "        },\n" +
    "        \"group_kind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"release\", \"release_phase\", \"candidates\", null],\n" +
    "          \"description\": \"What a group is in a release: `release` (the release todo: `release` and `product` required, a member of no group), `release_phase` (a release phase todo: `release_phase` required, a member of exactly one release todo and of no other group), `candidates` (the product's candidates group: `product` required, one per product). Absent: an ordinary group.\"\n" +
    "        },\n" +
    "        \"work_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a group: the process that runs it when it is queued (a process id), or `none`; the nearest group up the chain that sets it wins.\"\n" +
    "        },\n" +
    "        \"blocked_until\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Machine-readable publish conditions that block this item, each '<package> >= <x.y.z>' (or '>'). Met when pub.dev's latest version satisfies it. Read by _bin/check_todo_blocks.py (SCE246); prose explaining the block stays in notes.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^\\\\s*[a-z0-9_]+\\\\s*(>=|>)\\\\s*\\\\d+\\\\.\\\\d+\\\\.\\\\d+\\\\s*$\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"user_action\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The todo is the user's to do (looking at something, answering, deciding by hand): an agent only prepares and reports. A '<prefix>*' queue walk passes it by and goes on with the series; the todo panel marks it with a person icon. Absent or false: an agent's todo.\"\n" +
    "        },\n" +
    "        \"repeat\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"manual\", \"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the todo was done.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a repetition may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of repetitions after which the todo is completed for good.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_repeat\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When a `waiting-for-repeat` todo is due again, with its offset. Absent for a manual rule.\"\n" +
    "        },\n" +
    "        \"repeat_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many times the repeated todo has been done.\"\n" +
    "        },\n" +
    "        \"remind\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the reminder before.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a reminder may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of reminders after which the schedule ends.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_remind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the `remind` schedule rings next, with its offset. Written before the reminder is sent, so it rings once across windows, hosts and devices; absent once the schedule has ended.\"\n" +
    "        },\n" +
    "        \"remind_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many reminders the `remind` schedule has sent.\"\n" +
    "        },\n" +
    "        \"remind_target\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A reminder is also delivered as `remind_prompt` to this quest and run.\"\n" +
    "        },\n" +
    "        \"remind_prompt\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The prompt a reminder delivers to `remind_target`.\"\n" +
    "        },\n" +
    "        \"due_reminded\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the one reminder for `due` was sent, with its offset (written by the VS Code extension, so it is sent once across windows and hosts). Absent until it is sent; a change of `due` removes it.\"\n" +
    "        },\n" +
    "        \"notes\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Additional context or notes\"\n" +
    "        },\n" +
    "        \"created\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was created (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"updated\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was last updated (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"completed_date\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was completed\"\n" +
    "        },\n" +
    "        \"author\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who created the todo. Per-item counterpart of the file-level `author`. Distinct from `completed_by`: an author is recorded when the item is written, so a not-started todo legitimately has one.\"\n" +
    "        },\n" +
    "        \"completed_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who completed the todo\"\n" +
    "        },\n" +
    "        \"last_answer\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The final answer (Markdown) of the prompt-queue run that executed and completed the todo; only the last run's answer is kept. Written by the VS Code extension when a <prefix>* walk's todo is completed, removed when the todo is archived. Not edited by hand.\"\n" +
    "        },\n" +
    "        \"archived\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -archived sibling file\"\n" +
    "        },\n" +
    "        \"deleted\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -deleted sibling file\"\n" +
    "        },\n" +
    "        \"execution_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that carries the todo out when execution is agent-driven (Worktracker)\"\n" +
    "        },\n" +
    "        \"qa_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that checks the todo's result (Worktracker)\"\n" +
    "        },\n" +
    "        \"orchestration_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that orchestrates the execution bundle the todo belongs to (Worktracker)\"\n" +
    "        },\n" +
    "        \"bundle_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The execution bundle the todo is grouped into (Worktracker)\"\n" +
    "        },\n" +
    "        \"role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"The role the todo runs in: a folder name under `_ai/roles/`. A queued prompt for the todo runs as this role, before its queue item's role, the queuing process step's role and the chat variable `role`.\"\n" +
    "        },\n" +
    "        \"guidelines\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The guideline aspects the todo chooses: an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove` (nothing is sent for that section, whatever a higher level chose). A section the todo does not choose has no entry and inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.\",\n" +
    "          \"propertyNames\": {\n" +
    "            \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "          },\n" +
    "          \"additionalProperties\": {\n" +
    "            \"oneOf\": [\n" +
    "              {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "              },\n" +
    "              {\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "                },\n" +
    "                \"uniqueItems\": true\n" +
    "              }\n" +
    "            ]\n" +
    "          }\n" +
    "        },\n" +
    "        \"guidelines_text\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A free-text Markdown guideline, sent after the aspect guidelines (`guidelines`) and summed along group → todo.\"\n" +
    "        },\n" +
    "        \"profile\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\S(?:[^\\\\n\\\\r]*\\\\S)?$\",\n" +
    "          \"description\": \"The Anthropic profile the todo is done with (a profile id of the extension's configuration). A `<prefix>*` walk, a GROUP or TODO item and the todo panel's Send / Queue run the todo with it — every stage of its iteration — before the queue item's profile and the run's default. A profile the window does not have, or one of another conversation family than the walk's session (Agent SDK vs our own history), is an error naming the todo, when queuing and when its turn comes.\"\n" +
    "        },\n" +
    "        \"chat_variables\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"properties\": {\n" +
    "            \"values\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"propertyNames\": {\n" +
    "                \"pattern\": \"^[^.\\\\s](?:[^.\\\\n\\\\r]*[^.\\\\s])?$\"\n" +
    "              },\n" +
    "              \"additionalProperties\": {\n" +
    "                \"type\": [\"string\", \"number\", \"boolean\"],\n" +
    "                \"pattern\": \"^[^\\\\n\\\\r]*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"restore\": {\n" +
    "              \"type\": \"boolean\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"revisioning_mode\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"main\", \"releasebranch-strict\", \"releasebranch-free\", null],\n" +
    "          \"description\": \"How the unit queued at this level is revisioned; overrides the quest's setting and is not applied on a member running inside a queued unit.\"\n" +
    "        },\n" +
    "        \"review\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"review\", \"no_review\", \"default\", null],\n" +
    "          \"description\": \"Whether the work is reviewed; the most specific value that is not `default` wins.\"\n" +
    "        },\n" +
    "        \"derived_from\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The todo this one was derived from (Worktracker)\"\n" +
    "        },\n" +
    "        \"feedback_source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The feedback that raised this todo (Worktracker)\"\n" +
    "        },\n" +
    "        \"on_done\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The quest the instructions are sent to. Default: this todo's quest.\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The process run the instructions are sent to. Default: the run the todo is completed in (in another quest: its default run).\"\n" +
    "            },\n" +
    "            \"todos\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"description\": \"The targets of `unblock`: a bare id in this todo's quest, `<quest>/<id>` in another.\"\n" +
    "            },\n" +
    "            \"action\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"enum\": [\"unblock\", \"notify\"]\n" +
    "              },\n" +
    "              \"description\": \"The actions, in order. Absent: none.\"\n" +
    "            },\n" +
    "            \"instructions\": {\n" +
    "              \"contentMediaType\": \"text/markdown\",\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Sent as a prompt to `quest` / `run` when the todo is completed, with a header naming the todo and its answer.\"\n" +
    "            },\n" +
    "            \"finished_prompt\": {\n" +
    "              \"contentMediaType\": \"text/markdown\",\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Always queued in the same quest and run, directly after the todo; for a group it is the group-finished prompt.\"\n" +
    "            },\n" +
    "            \"notify_prompt\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The done notification: sent to the run that queued the todo; with `notify` to the filed-by quest and run. Unset: the configured template when allowed, else none.\"\n" +
    "            },\n" +
    "            \"report_to\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The document, `path#section`, the outcome is recorded in.\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"on_event\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The events the todo reacts to besides its completion (`on_done`): `when` a core status change (`status`), a flow status change (`flow`, optionally of one `flow` only) or a member added to the group (`member_added`); `from` / `to` narrow a status change; `action` takes `on_done`'s actions and `dependency_update`; `instructions` are sent to `quest` / `run`.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"when\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"when\": {\n" +
    "                \"enum\": [\"status\", \"flow\", \"member_added\"]\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"from\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"to\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"action\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                    }\n" +
    "                  }\n" +
    "                ]\n" +
    "              },\n" +
    "              \"quest\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"instructions\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"processes\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The processes started on the todo, the only place their state is kept; one entry per process and owner. A process with prompts keeps its `position` (the process stack), `variables` (its run parameters) and lane `run`; a state-only process (a flow facet `_ai/processes/<id>/<id>.flow.yaml`, no prompts) keeps its `status`. `history`: `{status or position, at, by}`, newest last, capped at the facet's `historyLimit` (default 10).\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"process\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"process\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"owner\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"position\": {},\n" +
    "              \"variables\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"history\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"object\",\n" +
    "                  \"required\": [\"at\"],\n" +
    "                  \"additionalProperties\": false,\n" +
    "                  \"properties\": {\n" +
    "                    \"status\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    },\n" +
    "                    \"position\": {},\n" +
    "                    \"at\": {\n" +
    "                      \"type\": \"string\",\n" +
    "                      \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                    },\n" +
    "                    \"by\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"oneOf\": [\n" +
    "                    {\n" +
    "                      \"required\": [\"status\"]\n" +
    "                    },\n" +
    "                    {\n" +
    "                      \"required\": [\"position\"]\n" +
    "                    }\n" +
    "                  ]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"filed_by\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Who filed this todo: the quest, process run, session and todo it was filed from, and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"session\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"todo\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"at\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"resources\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The resources this todo claims in addition to its packages (`scope.projects`), in the resource notation `<type>://<server>[:<port>]/<part>`: `git://<server>/<owner>/<repository>[@<branch>][#<path>]` (a path ending in `/` is a folder; no globs), `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`, `named://<name>` (tom_todo_model `TomTodoResource`). Older forms (`<owner>/<repository>[#<glob>]`, `github/…`, `ai:…`, `infra:…`) are read and mapped never narrower, and warned about. An empty list claims nothing; absent, the todo's `scope` (else the quest's defaults) says what it claims.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"claim_hold\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The queue holds this todo's claims for its group (`hold: group`) across the following stages of the same walk item, until a `claim_free` todo is completed or the item ends.\"\n" +
    "        },\n" +
    "        \"claim_free\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"When this todo is completed, the queue releases everything its group holds.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"The stored item types: `todo`, `reminder`, `issue`, `dependency-change` (a later type is kept as written). Absent means `[todo]`, which every workspace todo is; the computed types (`journal-entry`, `mindmap-node`, `email`) are never written. An `issue` item lives in a quest's `issues*.todo.yaml` file and carries the `issue` mapping; a `dependency-change` item is an entry of the dependency changes of a release's `PRM` (its id `DEP-<n>`, its specification fields under `spec`), never a todo file's entry. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional.\"\n" +
    "        },\n" +
    "        \"summary\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A one-line abstract. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"flag\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"Flagged by the user. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"start\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"The day the item may be begun (YYYY-MM-DD). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"reminders\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reminder\"\n" +
    "          },\n" +
    "          \"description\": \"One-shot reminders, in the order they were added (Webwork D1 §3.5.1): each rings once at its moment (`at`, or `before` `due` at `time`), not before `snoozed_until`; `acknowledged` records that it rang or was dismissed (the VS Code extension writes it before it sends one, so it rings once across windows and hosts). Nothing rings on a completed or cancelled todo.\"\n" +
    "        },\n" +
    "        \"categories\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"Hierarchical categories, inherited along a document tree (a leading `+` adds to the inherited set). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"related\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"An item reference: `[<document>]#<id>` or `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"label\": {\n" +
    "                \"type\": [\"string\", \"null\"]\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"Cross references to other items that are not structure. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"assignees\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/address\"\n" +
    "          },\n" +
    "          \"description\": \"Who is to do it. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"memberships\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The list, journal or mindmap: `[<document>]#<id>`.\"\n" +
    "              },\n" +
    "              \"order\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The order key (a journal's entry date).\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"The lists, journals and mindmaps the item appears in besides its home. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z][A-Za-z0-9+.-]*:[\\\\s\\\\S]+$\",\n" +
    "          \"description\": \"The external anchor `<scheme>:<rest>` the item came from (`mail:`, `msg:`, `web:`, `ical:` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The todo's link into the specifications, as tom_specs writes it: `provider`, `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys are kept as written.\",\n" +
    "          \"properties\": {\n" +
    "            \"provider\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"form\": {\n" +
    "              \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"]\n" +
    "            },\n" +
    "            \"interface\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"neededBy\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"changeItems\": {},\n" +
    "                \"features\": {},\n" +
    "                \"stages\": {},\n" +
    "                \"byContract\": {},\n" +
    "                \"byImplementation\": {}\n" +
    "              }\n" +
    "            },\n" +
    "            \"changeItems\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"generated\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"todo\": {},\n" +
    "                  \"flow\": {},\n" +
    "                  \"flowStatus\": {},\n" +
    "                  \"status\": {}\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"origin_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The issue link of a todo raised from an issue: the origin's correlation id.\"\n" +
    "        },\n" +
    "        \"internal_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The internal correlation id of a todo raised from an issue.\"\n" +
    "        },\n" +
    "        \"edited_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who edited it last, in the form of `author`. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The MIME type of `body` (`text/markdown`, `application/vnd.tom.webwork.<name>+yaml`, `application/pdf` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body\": {\n" +
    "          \"type\": [\"object\", \"string\", \"null\"],\n" +
    "          \"description\": \"The content beyond the description, read according to `body_type`: a mapping for a Webwork type, a string for a text type, base64 text otherwise. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"presentation\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"How the body is shown (slide and list presentation). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"template\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The item is a template. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"children\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\"\n" +
    "          },\n" +
    "          \"description\": \"The container extension: ordered children, each a reference slot (`$ref`, `embedded`, `alias`) or an inline item (an item mapping starting with `id`). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"people\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"from\": {\n" +
    "              \"$ref\": \"#/$defs/address\"\n" +
    "            },\n" +
    "            \"to\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"cc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"bcc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"mail\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"message_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"thread_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"in_reply_to\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_references\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"sent\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"received\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mailbox\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_flags\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"issue\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The issue extension of an `issue` item (build_tom issues_in_quests.md § 2.3). Its lifecycle runs in `processes` (the state-only process `issue`).\",\n" +
    "          \"properties\": {\n" +
    "            \"severity\": {\n" +
    "              \"enum\": [\"critical\", \"high\", \"normal\", \"low\"],\n" +
    "              \"description\": \"Default `normal`.\"\n" +
    "            },\n" +
    "            \"reporter\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"login\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"name\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"anyOf\": [\n" +
    "                {\n" +
    "                  \"required\": [\"login\"]\n" +
    "                },\n" +
    "                {\n" +
    "                  \"required\": [\"name\"]\n" +
    "                }\n" +
    "              ]\n" +
    "            },\n" +
    "            \"report\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"url\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"labels\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"context\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"expected\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"root_cause\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"resolution\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"duplicate_of\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"candidate\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "            },\n" +
    "            \"change_items\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"tests\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"required\": [\"project\"],\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"project\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_.-]*$\"\n" +
    "                  },\n" +
    "                  \"module\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  },\n" +
    "                  \"ids\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"scanned\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                  },\n" +
    "                  \"spec_sections\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"mirror\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"status\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"at\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"migrated_from\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"ids\": {\n" +
    "                  \"type\": \"array\",\n" +
    "                  \"items\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"id\", \"description\", \"status\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"allOf\": [\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"enum\": [\"issue\", \"dependency-change\"]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/issueId\"\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "                  }\n" +
    "                ]\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"else\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"issue\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/issueId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"dependency-change\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"ref\"],\n" +
    "            \"properties\": {\n" +
    "              \"ref\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": false\n" +
    "        }\n" +
    "      ]\n" +
    "    },\n" +
    "    \"issueId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$\",\n" +
    "      \"description\": \"An issue id: the quest's issue key (2-6 upper case letters and digits, starting with a letter), the four-letter date code and a suffix of two or three letters. Accepted only on an item whose `item_types` holds `issue`.\"\n" +
    "    },\n" +
    "    \"dependencyChangeId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "      \"description\": \"A dependency change's id, `DEP-<n>`: its key in the dependency changes of a release's `PRM` (tom_specs_model, schema `dependency-change`). Accepted only on an item whose `item_types` holds `dependency-change`.\"\n" +
    "    },\n" +
    "    \"pointer\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A reference entry: stands for the todo `ref` names in another quest (the record, the only place its fields are written). Exactly `id` and `ref`; the id equals the record's.\",\n" +
    "      \"required\": [\"id\", \"ref\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/issueId\"\n" +
    "            }\n" +
    "          ]\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.3/todo.schema.json":
    "{\n" +
    "  \"$schema\": \"http://json-schema.org/draft-07/schema#\",\n" +
    "  \"$id\": \"https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.3/todo.schema.json\",\n" +
    "  \"title\": \"Todo File Schema\",\n" +
    "  \"description\": \"Schema for YAML todo files used in the Tom workspace. OPTIONAL MEANS OMITTED-OR-NULL. Every optional field admits an explicit `null` alongside its own type, and the two say the same thing: this todo has no value for it. Only the three required keys on a todo (`id`, `description`, `status`) refuse null, because there a null is a real error rather than an absence. The reason is the writers: hand-authored and MCP-written todos omit what they do not set, but the VS Code todo panel serialises every field it knows about and fills the unset ones with null, so a UI edit to one todo would otherwise plant violations that block an unrelated commit -- the pre-commit guard validates the whole staged file. Modelling optionality as key-absence alone made that a recurring break, one field at a time (`completed_date`, `completed_by`, then `title`), so the tolerance is stated for the whole shape rather than for the fields that have failed so far. `reference` is the deliberate exception: its `path` / `url` / `description` are held by an `anyOf`, so a present-but-null key there would satisfy a constraint it does not actually meet.\",\n" +
    "  \"type\": \"object\",\n" +
    "  \"properties\": {\n" +
    "    \"quest\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Quest ID this todo list is associated with\"\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"$ref\": \"#/$defs/scope\",\n" +
    "      \"description\": \"Global scope for all todos in this file\"\n" +
    "    },\n" +
    "    \"references\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"Global references relevant to all todos\",\n" +
    "      \"items\": {\n" +
    "        \"$ref\": \"#/$defs/reference\"\n" +
    "      }\n" +
    "    },\n" +
    "    \"created\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was created (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"updated\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"format\": \"date\",\n" +
    "      \"description\": \"Date the todo file was last updated (YYYY-MM-DD)\"\n" +
    "    },\n" +
    "    \"author\": {\n" +
    "      \"type\": [\"string\", \"null\"],\n" +
    "      \"description\": \"Author of the todo file\"\n" +
    "    },\n" +
    "    \"todos\": {\n" +
    "      \"type\": \"array\",\n" +
    "      \"description\": \"List of todo items; an entry with `ref` is a reference entry (`$defs/pointer`).\",\n" +
    "      \"items\": {\n" +
    "        \"if\": {\n" +
    "          \"required\": [\"ref\"]\n" +
    "        },\n" +
    "        \"then\": {\n" +
    "          \"$ref\": \"#/$defs/pointer\"\n" +
    "        },\n" +
    "        \"else\": {\n" +
    "          \"$ref\": \"#/$defs/todo\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  },\n" +
    "  \"required\": [\"todos\"],\n" +
    "  \"additionalProperties\": false,\n" +
    "  \"$defs\": {\n" +
    "    \"address\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"address\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The email address or messaging handle, as written.\"\n" +
    "        },\n" +
    "        \"name\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The display name.\"\n" +
    "        },\n" +
    "        \"contact\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The contact record: `[<contacts document>]#<UID>`.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"address\"],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reminder\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"properties\": {\n" +
    "        \"at\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An absolute instant with its offset.\"\n" +
    "        },\n" +
    "        \"before\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"An ISO-8601 duration before `due` at `time`.\"\n" +
    "        },\n" +
    "        \"time\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{2}:\\\\d{2}$\",\n" +
    "          \"description\": \"With `before`: the time of day on the `due` day.\"\n" +
    "        },\n" +
    "        \"snoozed_until\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        },\n" +
    "        \"acknowledged\": {\n" +
    "          \"type\": [\"string\", \"null\"]\n" +
    "        }\n" +
    "      },\n" +
    "      \"oneOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"at\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"before\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"scope\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Scope definition for context\",\n" +
    "      \"properties\": {\n" +
    "        \"project\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Project name\"\n" +
    "        },\n" +
    "        \"projects\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Multiple project names\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"module\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Module name within the project\"\n" +
    "        },\n" +
    "        \"area\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Functional area (e.g., auth, api, ui)\"\n" +
    "        },\n" +
    "        \"files\": {\n" +
    "          \"type\": \"array\",\n" +
    "          \"description\": \"Specific files this scope affects\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Workspace-relative path (file OR directory) the scope is anchored to. Complements the named fields: `project`/`module`/`area` say WHAT, `path` says WHERE. Use it when the location is a directory, which `files` (a list of files) cannot express.\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"reference\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"Reference to a document or resource\",\n" +
    "      \"properties\": {\n" +
    "        \"type\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Reference type (e.g., file, url, doc)\"\n" +
    "        },\n" +
    "        \"path\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Relative path to a file in the workspace\"\n" +
    "        },\n" +
    "        \"url\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"format\": \"uri\",\n" +
    "          \"description\": \"External URL reference\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Description of what this reference contains\"\n" +
    "        },\n" +
    "        \"lines\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Line range or location hint (e.g., '45-60', 'near class Foo')\"\n" +
    "        }\n" +
    "      },\n" +
    "      \"anyOf\": [\n" +
    "        {\n" +
    "          \"required\": [\"path\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"url\"]\n" +
    "        },\n" +
    "        {\n" +
    "          \"required\": [\"description\"]\n" +
    "        }\n" +
    "      ],\n" +
    "      \"additionalProperties\": false\n" +
    "    },\n" +
    "    \"todo\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A single todo item\",\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Unique text identifier for the todo (lowercase letters, digits, hyphens and underscores; starts with a letter or a digit and holds at least one letter). A leading number names the todo's group and sorts it: `001_cleanup1_akki-x` is todo 1 of group `001_cleanup` (tom_todo_model tomTodoGroupOf; this pattern is its tomTodoIdPattern, held equal by _bin/check_todo_model.py). The five accented letters are the day-of-month codes 27-31 emitted by the mandatory `tomAi_generateIdPrefix` tool (a=2026.., a=Jan.., a=1..z=26 then ä ñ ö ß ü, a=00h..x=23h), so ids of the form `<baseId>_<prefix>-<description>` validate as generated. An issue item (`item_types` holding `issue`) has an issue id instead: `<KEY>-<date code><two letters>[<letter>]` (`$defs/issueId`, tom_todo_model `tomIssueIdPattern`). The pattern applies by the item's type (`allOf` below): the todo id pattern, or the issue id.\"\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\",\n" +
    "          \"description\": \"A reference entry (pointer) to a todo of another quest, `<quest>/<id>`: an entry with exactly `id` and `ref`, its id the record's (`$defs/pointer`). Never on a todo with other fields.\"\n" +
    "        },\n" +
    "        \"title\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Short descriptive title (optional)\"\n" +
    "        },\n" +
    "        \"description\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"Full description of what needs to be done, as Markdown: CommonMark with the GitHub extensions (tables, task lists, strikethrough, autolinks).\"\n" +
    "        },\n" +
    "        \"work_analysis\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"How the todo is done (Markdown): the description says what (ending with DONE WHEN), the notes how it went.\"\n" +
    "        },\n" +
    "        \"status\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"enum\": [\"not-started\", \"in-progress\", \"blocked\", \"completed\", \"cancelled\", \"decision-needed\", \"failed\", \"waiting-for-repeat\", \"group\", \"none\"],\n" +
    "          \"description\": \"Current status of the todo. `waiting-for-repeat`: a repeated todo (`repeat`) that was done and waits for its next repetition (`next_repeat`; a manual rule waits until it is repeated by hand); the repeated-todo controller moves it back to `not-started` when it is due. `decision-needed` means the `decisions` list holds at least one unanswered question: the todo cannot be started without guessing at it, and `prefix*` queue iteration refuses to run it. `group`: a todo group, not work itself — its members are listed in `comprised_of`; it becomes `completed` once every member is completed or cancelled, and `group` again when a member is reopened; `prefix*` queue iteration passes it. `none`: an item that is currently not treated as a todo (the item model's status for a section, a note or an idea); it stays out of the todo and reminder handling until it is given a todo status. `failed`: the todo's work did not succeed (typically set by a process's end, e.g. a negotiation refused); it is open and needs attention, a walk stops at it as at `decision-needed`, a todo it blocks stays blocked, and replanning sets it back to `not-started` or to `cancelled`.\"\n" +
    "        },\n" +
    "        \"priority\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"low\", \"medium\", \"high\", \"critical\", null],\n" +
    "          \"description\": \"Priority level\"\n" +
    "        },\n" +
    "        \"due\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Optional target/due date (YYYY-MM-DD). Shared todo-model field (Webwork C3 item due-date / DeepWork due date); date-only by design — timed obligations are appointments, not todos.\"\n" +
    "        },\n" +
    "        \"estimate\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Optional effort estimate as an ISO-8601 duration string (e.g. PT2H30M, P1D). Shared todo-model field used by DeepWork for slot sizing; required for a small todo tagged to a milestone.\"\n" +
    "        },\n" +
    "        \"tags\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Tags for filtering and categorization\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"product\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*$\",\n" +
    "          \"description\": \"The product the todo belongs to: a product id of the todo's quest (its `quest.yaml`). Required on a release todo and a candidates group; no default.\"\n" +
    "        },\n" +
    "        \"release\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*$\",\n" +
    "          \"description\": \"On a release todo: the release it serves, `<product>@<version>` (e.g. `tom_uam@1.1.0`). A release has exactly one release todo.\"\n" +
    "        },\n" +
    "        \"release_phase\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a release phase todo: the id of the release process's phase it serves.\"\n" +
    "        },\n" +
    "        \"change_item\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\",\n" +
    "          \"description\": \"The change item this todo is, `<product>@<version>#<change item id>`: the id of its entry in the release's `PRM` change set (`CHI-ITEM-<n>`), written when it is planned into a release's change set. The pattern accepts any list-item id; that it names an item of that release is the `PRM`'s check.\"\n" +
    "        },\n" +
    "        \"scope\": {\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/scope\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"type\": \"null\"\n" +
    "            }\n" +
    "          ],\n" +
    "          \"description\": \"Todo-specific scope (overrides global)\"\n" +
    "        },\n" +
    "        \"decisions\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Open questions the user still has to answer before this todo can be started. An entry with no `decision` is unanswered; a todo holding one belongs in `status: decision-needed`. Archiving the todo copies this list into `decisions.<quest-id>.md` so the reasoning outlives the todo.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"summary\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"One line naming what has to be decided. Shown when the entry is collapsed, so it must be identifiable on its own.\"\n" +
    "              },\n" +
    "              \"decision_needed\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The full question: its context and the options.\"\n" +
    "              },\n" +
    "              \"decision\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The user's answer. Absent until they give one — that absence is what makes the decision open.\"\n" +
    "              },\n" +
    "              \"actions\": {\n" +
    "                \"type\": [\"array\", \"null\"],\n" +
    "                \"maxItems\": 8,\n" +
    "                \"description\": \"Buttons on the decision in the Q&A editor's Decisions tab (the editor's one action set): an `answer` action writes its label as the decision; `suggestTodo`, `fileIntoGroup`, `queueTodo`, `sendPrompt`, `sendToQuestMaster`, `run` and `copy` act as on every Q&A entry.\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"object\",\n" +
    "                  \"required\": [\"id\", \"label\", \"kind\"],\n" +
    "                  \"properties\": {\n" +
    "                    \"id\": { \"type\": \"string\", \"pattern\": \"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$\" },\n" +
    "                    \"label\": { \"type\": \"string\", \"minLength\": 1 },\n" +
    "                    \"kind\": { \"enum\": [\"suggestTodo\", \"fileIntoGroup\", \"queueTodo\", \"sendPrompt\", \"sendToQuestMaster\", \"answer\", \"run\", \"copy\"] },\n" +
    "                    \"record\": { \"type\": \"object\" },\n" +
    "                    \"quest\": { \"type\": \"string\" },\n" +
    "                    \"file\": { \"type\": \"string\" },\n" +
    "                    \"group\": { \"type\": \"string\" },\n" +
    "                    \"todo\": { \"type\": \"string\" },\n" +
    "                    \"prompt\": { \"type\": \"string\" },\n" +
    "                    \"run\": { \"type\": \"string\" },\n" +
    "                    \"position\": { \"enum\": [\"end\", \"top\", \"next\"] },\n" +
    "                    \"command\": { \"type\": \"string\" },\n" +
    "                    \"cwd\": { \"type\": \"string\" },\n" +
    "                    \"shell\": { \"type\": \"string\" }\n" +
    "                  },\n" +
    "                  \"additionalProperties\": false\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"summary\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          }\n" +
    "        },\n" +
    "        \"references\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Todo-specific references\",\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reference\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"dependencies\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos that must be completed first\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocked_by\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"IDs of todos or quest/todo pairs that block this item\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"blocking\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The reverse of blocked_by: the live todos whose blocked_by names this one, as their id in the same quest or quest/todo from another. Derived, never written by hand: the extension's todo writers keep it in step with blocked_by after every write, and validate_todo_corpus.py reports a pair that does not match.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"comprised_of\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"On a group todo (status `group`): its members, as todo ids in the same quest or quest/todo from another (as blocked_by names its blockers). Each member's part_of, the reverse, is derived and never stored. The group completes by itself once every member is completed or cancelled.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"phases\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"array\",\n" +
    "            \"minItems\": 1,\n" +
    "            \"items\": {\n" +
    "              \"type\": \"string\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"description\": \"On a group: its phases, each a non-empty list of member ids (as in `comprised_of`, also `<quest>/<id>`); every member is in exactly one phase, and a member depends only on members of earlier phases. A group without phases is one phase.\"\n" +
    "        },\n" +
    "        \"generated\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"A group a process item filed around a single todo it was queued for, because the item's process works on a group (a wrapper, `auto_<date code>-<todo id>`): it is the item's for its run, not reviewed by default, completed and archived with its member. The todo panel shows it with an *auto* badge and hides it by default.\"\n" +
    "        },\n" +
    "        \"group_kind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"release\", \"release_phase\", \"candidates\", \"change_set\", null],\n" +
    "          \"description\": \"What a group is in a release: `release` (the release todo: `release` and `product` required, a member of no group), `release_phase` (a release phase todo: `release_phase` required, a member of exactly one release todo and of no other group), `candidates` (the product's candidates group: `product` required, one per product), `change_set` (a release's change set while the release is planned or in work: `release` and `product` required, one per release, a member of its product's candidates group). Absent: an ordinary group.\"\n" +
    "        },\n" +
    "        \"work_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"On a group: the process that runs it when it is queued (a process id), or `none`; the nearest group up the chain that sets it wins.\"\n" +
    "        },\n" +
    "        \"blocked_until\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"Machine-readable publish conditions that block this item, each '<package> >= <x.y.z>' (or '>'). Met when pub.dev's latest version satisfies it. Read by _bin/check_todo_blocks.py (SCE246); prose explaining the block stays in notes.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\",\n" +
    "            \"pattern\": \"^\\\\s*[a-z0-9_]+\\\\s*(>=|>)\\\\s*\\\\d+\\\\.\\\\d+\\\\.\\\\d+\\\\s*$\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"user_action\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The todo is the user's to do (looking at something, answering, deciding by hand): an agent only prepares and reports. A '<prefix>*' queue walk passes it by and goes on with the series; the todo panel marks it with a person icon. Absent or false: an agent's todo.\"\n" +
    "        },\n" +
    "        \"repeat\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"manual\", \"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the todo was done.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a repetition may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of repetitions after which the todo is completed for good.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_repeat\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When a `waiting-for-repeat` todo is due again, with its offset. Absent for a manual rule.\"\n" +
    "        },\n" +
    "        \"repeat_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many times the repeated todo has been done.\"\n" +
    "        },\n" +
    "        \"remind\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"required\": [\"rule\"],\n" +
    "          \"properties\": {\n" +
    "            \"rule\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"after\", \"daily\", \"weekly\", \"monthly\", \"yearly\"]\n" +
    "            },\n" +
    "            \"every\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the reminder before.\"\n" +
    "            },\n" +
    "            \"unit\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"days\", \"weeks\", \"months\", \"years\"],\n" +
    "              \"description\": \"For `after`.\"\n" +
    "            },\n" +
    "            \"weekdays\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "              },\n" +
    "              \"minItems\": 1,\n" +
    "              \"description\": \"For `weekly`.\"\n" +
    "            },\n" +
    "            \"day\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 31\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the day of the month, or its last day.\"\n" +
    "            },\n" +
    "            \"nth\": {\n" +
    "              \"oneOf\": [\n" +
    "                {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1,\n" +
    "                  \"maximum\": 5\n" +
    "                },\n" +
    "                {\n" +
    "                  \"const\": \"last\"\n" +
    "                }\n" +
    "              ],\n" +
    "              \"description\": \"For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.\"\n" +
    "            },\n" +
    "            \"weekday\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"mon\", \"tue\", \"wed\", \"thu\", \"fri\", \"sat\", \"sun\"]\n" +
    "            },\n" +
    "            \"working_day\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"enum\": [\"first\", \"last\"],\n" +
    "              \"description\": \"For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.\"\n" +
    "            },\n" +
    "            \"month\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"maximum\": 12,\n" +
    "              \"description\": \"For `yearly`.\"\n" +
    "            },\n" +
    "            \"time\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^([01]\\\\d|2[0-3]):[0-5]\\\\d$\",\n" +
    "              \"description\": \"The time of day, local; absent: the start of the day.\"\n" +
    "            },\n" +
    "            \"until\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}$\",\n" +
    "              \"description\": \"The last day a reminder may fall on.\"\n" +
    "            },\n" +
    "            \"count\": {\n" +
    "              \"type\": \"integer\",\n" +
    "              \"minimum\": 1,\n" +
    "              \"description\": \"The number of reminders after which the schedule ends.\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"next_remind\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the `remind` schedule rings next, with its offset. Written before the reminder is sent, so it rings once across windows, hosts and devices; absent once the schedule has ended.\"\n" +
    "        },\n" +
    "        \"remind_count\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 0,\n" +
    "          \"description\": \"How many reminders the `remind` schedule has sent.\"\n" +
    "        },\n" +
    "        \"remind_target\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A reminder is also delivered as `remind_prompt` to this quest and run.\"\n" +
    "        },\n" +
    "        \"remind_prompt\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The prompt a reminder delivers to `remind_target`.\"\n" +
    "        },\n" +
    "        \"due_reminded\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\",\n" +
    "          \"description\": \"When the one reminder for `due` was sent, with its offset (written by the VS Code extension, so it is sent once across windows and hosts). Absent until it is sent; a change of `due` removes it.\"\n" +
    "        },\n" +
    "        \"notes\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Additional context or notes\"\n" +
    "        },\n" +
    "        \"created\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was created (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"updated\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\",\n" +
    "          \"description\": \"Date the todo was last updated (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).\"\n" +
    "        },\n" +
    "        \"completed_date\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was completed\"\n" +
    "        },\n" +
    "        \"author\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who created the todo. Per-item counterpart of the file-level `author`. Distinct from `completed_by`: an author is recorded when the item is written, so a not-started todo legitimately has one.\"\n" +
    "        },\n" +
    "        \"completed_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who completed the todo\"\n" +
    "        },\n" +
    "        \"last_answer\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The final answer (Markdown) of the prompt-queue run that executed and completed the todo; only the last run's answer is kept. Written by the VS Code extension when a <prefix>* walk's todo is completed, removed when the todo is archived. Not edited by hand.\"\n" +
    "        },\n" +
    "        \"archived\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -archived sibling file\"\n" +
    "        },\n" +
    "        \"deleted\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"Date the todo was moved to the -deleted sibling file\"\n" +
    "        },\n" +
    "        \"execution_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that carries the todo out when execution is agent-driven (Worktracker)\"\n" +
    "        },\n" +
    "        \"qa_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that checks the todo's result (Worktracker)\"\n" +
    "        },\n" +
    "        \"orchestration_role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The role that orchestrates the execution bundle the todo belongs to (Worktracker)\"\n" +
    "        },\n" +
    "        \"bundle_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The execution bundle the todo is grouped into (Worktracker)\"\n" +
    "        },\n" +
    "        \"role\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\",\n" +
    "          \"description\": \"The role the todo runs in: a folder name under `_ai/roles/`. A queued prompt for the todo runs as this role, before its queue item's role, the queuing process step's role and the chat variable `role`.\"\n" +
    "        },\n" +
    "        \"guidelines\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The guideline aspects the todo chooses: an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove` (nothing is sent for that section, whatever a higher level chose). A section the todo does not choose has no entry and inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); one list never mixes the two, and `remove` stands alone; a single choice stays a string.\",\n" +
    "          \"propertyNames\": {\n" +
    "            \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "          },\n" +
    "          \"additionalProperties\": {\n" +
    "            \"oneOf\": [\n" +
    "              {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[^/\\\\s](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "              },\n" +
    "              {\n" +
    "                \"description\": \"Choices added to the levels below's: every entry starts with `+` (`[+react]`); `+remove` is no choice.\",\n" +
    "                \"type\": \"array\",\n" +
    "                \"minItems\": 1,\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^\\\\+[^/\\\\s+](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "                },\n" +
    "                \"not\": { \"contains\": { \"const\": \"+remove\" } },\n" +
    "                \"uniqueItems\": true\n" +
    "              },\n" +
    "              {\n" +
    "                \"description\": \"Choices replacing the levels below's: no entry starts with `+`; `remove` stands alone (`[remove]`).\",\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[^/\\\\s+](?:[^/\\\\n\\\\r]*[^/\\\\s])?$\"\n" +
    "                },\n" +
    "                \"if\": { \"contains\": { \"const\": \"remove\" } },\n" +
    "                \"then\": { \"maxItems\": 1 },\n" +
    "                \"uniqueItems\": true\n" +
    "              }\n" +
    "            ]\n" +
    "          }\n" +
    "        },\n" +
    "        \"guidelines_text\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A free-text Markdown guideline, sent after the aspect guidelines (`guidelines`) and summed along group → todo.\"\n" +
    "        },\n" +
    "        \"profile\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^\\\\S(?:[^\\\\n\\\\r]*\\\\S)?$\",\n" +
    "          \"description\": \"The Anthropic profile the todo is done with (a profile id of the extension's configuration). A `<prefix>*` walk, a GROUP or TODO item and the todo panel's Send / Queue run the todo with it — every stage of its iteration — before the queue item's profile and the run's default. A profile the window does not have, or one of another conversation family than the walk's session (Agent SDK vs our own history), is an error naming the todo, when queuing and when its turn comes.\"\n" +
    "        },\n" +
    "        \"chat_variables\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.\",\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"properties\": {\n" +
    "            \"values\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"propertyNames\": {\n" +
    "                \"pattern\": \"^[^.\\\\s](?:[^.\\\\n\\\\r]*[^.\\\\s])?$\"\n" +
    "              },\n" +
    "              \"additionalProperties\": {\n" +
    "                \"type\": [\"string\", \"number\", \"boolean\"],\n" +
    "                \"pattern\": \"^[^\\\\n\\\\r]*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"restore\": {\n" +
    "              \"type\": \"boolean\"\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"revisioning_mode\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"main\", \"releasebranch-strict\", \"releasebranch-free\", null],\n" +
    "          \"description\": \"How the unit queued at this level is revisioned; overrides the quest's setting and is not applied on a member running inside a queued unit.\"\n" +
    "        },\n" +
    "        \"review\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"enum\": [\"review\", \"no_review\", \"default\", null],\n" +
    "          \"description\": \"Whether the work is reviewed; the most specific value that is not `default` wins.\"\n" +
    "        },\n" +
    "        \"review_round\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 1,\n" +
    "          \"description\": \"Marks a review todo: the round it reviews (the extension appends it as a group's last member when the group's work starts and its review is on).\"\n" +
    "        },\n" +
    "        \"rework_round\": {\n" +
    "          \"type\": [\"integer\", \"null\"],\n" +
    "          \"minimum\": 1,\n" +
    "          \"description\": \"Marks a rework todo: the review round whose findings it fixes.\"\n" +
    "        },\n" +
    "        \"derived_from\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The todo this one was derived from (Worktracker)\"\n" +
    "        },\n" +
    "        \"feedback_source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The feedback that raised this todo (Worktracker)\"\n" +
    "        },\n" +
    "        \"on_done\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The quest the instructions are sent to. Default: this todo's quest.\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The process run the instructions are sent to. Default: the run the todo is completed in (in another quest: its default run).\"\n" +
    "            },\n" +
    "            \"todos\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"description\": \"The targets of `unblock`: a bare id in this todo's quest, `<quest>/<id>` in another.\"\n" +
    "            },\n" +
    "            \"action\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"enum\": [\"unblock\", \"notify\"]\n" +
    "              },\n" +
    "              \"description\": \"The actions, in order. Absent: none.\"\n" +
    "            },\n" +
    "            \"instructions\": {\n" +
    "              \"contentMediaType\": \"text/markdown\",\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Sent as a prompt to `quest` / `run` when the todo is completed, with a header naming the todo and its answer.\"\n" +
    "            },\n" +
    "            \"finished_prompt\": {\n" +
    "              \"contentMediaType\": \"text/markdown\",\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"Always queued in the same quest and run, directly after the todo; for a group it is the group-finished prompt.\"\n" +
    "            },\n" +
    "            \"notify_prompt\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The done notification: sent to the run that queued the todo; with `notify` to the filed-by quest and run. Unset: the configured template when allowed, else none.\"\n" +
    "            },\n" +
    "            \"report_to\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The document, `path#section`, the outcome is recorded in.\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"on_event\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The events the todo reacts to besides its completion (`on_done`): `when` a core status change (`status`), a flow status change (`flow`, optionally of one `flow` only) or a member added to the group (`member_added`); `from` / `to` narrow a status change; `action` takes `on_done`'s actions and `dependency_update`; `instructions` are sent to `quest` / `run`.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"when\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"when\": {\n" +
    "                \"enum\": [\"status\", \"flow\", \"member_added\"]\n" +
    "              },\n" +
    "              \"flow\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"from\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"to\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"action\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"enum\": [\"unblock\", \"notify\", \"dependency_update\"]\n" +
    "                    }\n" +
    "                  }\n" +
    "                ]\n" +
    "              },\n" +
    "              \"quest\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"instructions\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"migrated_from\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"description\": \"The run state file this todo was migrated from by the _ai format migration (format version 14), relative to the quest folder: `config/process-state.<quest>[.<run>].yaml`, kept in `config/migrated/`. Written by the migration; a state file a todo names is not migrated again.\"\n" +
    "        },\n" +
    "        \"processes\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The processes started on the todo, the only place their state is kept; one entry per process and owner. A process with prompts keeps its `position` (the process stack), `variables` (its run parameters) and lane `run`; a state-only process (a flow facet `_ai/processes/<id>/<id>.flow.yaml`, no prompts) keeps its `status`. `history`: `{status or position, at, by}`, newest last, capped at the facet's `historyLimit` (default 10).\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"required\": [\"process\"],\n" +
    "            \"additionalProperties\": false,\n" +
    "            \"properties\": {\n" +
    "              \"process\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"owner\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"run\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*$\"\n" +
    "              },\n" +
    "              \"position\": {},\n" +
    "              \"variables\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"status\": {\n" +
    "                \"type\": \"string\"\n" +
    "              },\n" +
    "              \"history\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"items\": {\n" +
    "                  \"type\": \"object\",\n" +
    "                  \"required\": [\"at\"],\n" +
    "                  \"additionalProperties\": false,\n" +
    "                  \"properties\": {\n" +
    "                    \"status\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    },\n" +
    "                    \"position\": {},\n" +
    "                    \"at\": {\n" +
    "                      \"type\": \"string\",\n" +
    "                      \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                    },\n" +
    "                    \"by\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"oneOf\": [\n" +
    "                    {\n" +
    "                      \"required\": [\"status\"]\n" +
    "                    },\n" +
    "                    {\n" +
    "                      \"required\": [\"position\"]\n" +
    "                    }\n" +
    "                  ]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"filed_by\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"Who filed this todo: the quest, process run, session and todo it was filed from, the queue item whose turn filed it (`item`, so a resend of that item lists what it filed already), and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.\",\n" +
    "          \"properties\": {\n" +
    "            \"quest\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"run\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"session\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"todo\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"item\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"description\": \"The queue item whose turn filed the todo.\"\n" +
    "            },\n" +
    "            \"at\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}T\\\\d{2}:\\\\d{2}(:\\\\d{2})?(Z|[+-]\\\\d{2}:\\\\d{2})$\"\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false\n" +
    "        },\n" +
    "        \"resources\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"description\": \"The resources this todo claims in addition to its packages (`scope.projects`), in the resource notation `<type>://<server>[:<port>]/<part>`: `git://<server>/<owner>/<repository>[@<branch>][#<path>]` (a path ending in `/` is a folder; no globs), `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`, `named://<name>` (tom_todo_model `TomTodoResource`). Older forms (`<owner>/<repository>[#<glob>]`, `github/…`, `ai:…`, `infra:…`) are read and mapped never narrower, and warned about. An empty list claims nothing; absent, the todo's `scope` (else the quest's defaults) says what it claims.\",\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          }\n" +
    "        },\n" +
    "        \"claim_hold\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The queue holds this todo's claims for its group (`hold: group`) across the following stages of the same walk item, until a `claim_free` todo is completed or the item ends.\"\n" +
    "        },\n" +
    "        \"claim_free\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"When this todo is completed, the queue releases everything its group holds.\"\n" +
    "        },\n" +
    "        \"item_types\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"The stored item types: `todo`, `reminder`, `issue`, `dependency-change` (a later type is kept as written). Absent means `[todo]`, which every workspace todo is; the computed types (`journal-entry`, `mindmap-node`, `email`) are never written. An `issue` item lives in a quest's `issues*.todo.yaml` file and carries the `issue` mapping; a `dependency-change` item is an entry of the dependency changes of a release's `PRM` (its id `DEP-<n>`, its specification fields under `spec`), never a todo file's entry. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional.\"\n" +
    "        },\n" +
    "        \"summary\": {\n" +
    "          \"contentMediaType\": \"text/markdown\",\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"A one-line abstract. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"flag\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"Flagged by the user. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"start\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"format\": \"date\",\n" +
    "          \"description\": \"The day the item may be begun (YYYY-MM-DD). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"reminders\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/reminder\"\n" +
    "          },\n" +
    "          \"description\": \"One-shot reminders, in the order they were added (Webwork D1 §3.5.1): each rings once at its moment (`at`, or `before` `due` at `time`), not before `snoozed_until`; `acknowledged` records that it rang or was dismissed (the VS Code extension writes it before it sends one, so it rings once across windows and hosts). Nothing rings on a completed or cancelled todo.\"\n" +
    "        },\n" +
    "        \"categories\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"string\"\n" +
    "          },\n" +
    "          \"description\": \"Hierarchical categories, inherited along a document tree (a leading `+` adds to the inherited set). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"related\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"An item reference: `[<document>]#<id>` or `<quest>/<id>`.\"\n" +
    "              },\n" +
    "              \"label\": {\n" +
    "                \"type\": [\"string\", \"null\"]\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"Cross references to other items that are not structure. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"assignees\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"$ref\": \"#/$defs/address\"\n" +
    "          },\n" +
    "          \"description\": \"Who is to do it. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"memberships\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\",\n" +
    "            \"properties\": {\n" +
    "              \"$ref\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"description\": \"The list, journal or mindmap: `[<document>]#<id>`.\"\n" +
    "              },\n" +
    "              \"order\": {\n" +
    "                \"type\": [\"string\", \"null\"],\n" +
    "                \"description\": \"The order key (a journal's entry date).\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"required\": [\"$ref\"],\n" +
    "            \"additionalProperties\": false\n" +
    "          },\n" +
    "          \"description\": \"The lists, journals and mindmaps the item appears in besides its home. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"source\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"pattern\": \"^[A-Za-z][A-Za-z0-9+.-]*:[\\\\s\\\\S]+$\",\n" +
    "          \"description\": \"The external anchor `<scheme>:<rest>` the item came from (`mail:`, `msg:`, `web:`, `ical:` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"spec\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"The todo's link into the specifications, as tom_specs writes it: `provider`, `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys are kept as written.\",\n" +
    "          \"properties\": {\n" +
    "            \"provider\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"form\": {\n" +
    "              \"enum\": [\"change\", \"candidate\", \"negotiation\", \"fork\", \"product\"]\n" +
    "            },\n" +
    "            \"interface\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"neededBy\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"changeItems\": {},\n" +
    "                \"features\": {},\n" +
    "                \"stages\": {},\n" +
    "                \"byContract\": {},\n" +
    "                \"byImplementation\": {},\n" +
    "                \"release\": {}\n" +
    "              }\n" +
    "            },\n" +
    "            \"changeItems\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"generated\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"todo\": {},\n" +
    "                  \"flow\": {},\n" +
    "                  \"flowStatus\": {},\n" +
    "                  \"status\": {}\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        \"origin_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The issue link of a todo raised from an issue: the origin's correlation id.\"\n" +
    "        },\n" +
    "        \"internal_correlation_id\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The internal correlation id of a todo raised from an issue.\"\n" +
    "        },\n" +
    "        \"edited_by\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"Who edited it last, in the form of `author`. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body_type\": {\n" +
    "          \"type\": [\"string\", \"null\"],\n" +
    "          \"description\": \"The MIME type of `body` (`text/markdown`, `application/vnd.tom.webwork.<name>+yaml`, `application/pdf` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"body\": {\n" +
    "          \"type\": [\"object\", \"string\", \"null\"],\n" +
    "          \"description\": \"The content beyond the description, read according to `body_type`: a mapping for a Webwork type, a string for a text type, base64 text otherwise. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"presentation\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"description\": \"How the body is shown (slide and list presentation). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"template\": {\n" +
    "          \"type\": [\"boolean\", \"null\"],\n" +
    "          \"description\": \"The item is a template. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"children\": {\n" +
    "          \"type\": [\"array\", \"null\"],\n" +
    "          \"items\": {\n" +
    "            \"type\": \"object\"\n" +
    "          },\n" +
    "          \"description\": \"The container extension: ordered children, each a reference slot (`$ref`, `embedded`, `alias`) or an inline item (an item mapping starting with `id`). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"people\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"from\": {\n" +
    "              \"$ref\": \"#/$defs/address\"\n" +
    "            },\n" +
    "            \"to\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"cc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"bcc\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"$ref\": \"#/$defs/address\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"mail\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"properties\": {\n" +
    "            \"message_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"thread_id\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"in_reply_to\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_references\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"sent\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"received\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mailbox\": {\n" +
    "              \"type\": [\"string\", \"null\"]\n" +
    "            },\n" +
    "            \"mail_flags\": {\n" +
    "              \"type\": [\"array\", \"null\"],\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.\"\n" +
    "        },\n" +
    "        \"issue\": {\n" +
    "          \"type\": [\"object\", \"null\"],\n" +
    "          \"additionalProperties\": false,\n" +
    "          \"description\": \"The issue extension of an `issue` item (build_tom issues_in_quests.md § 2.3). Its lifecycle runs in `processes` (the state-only process `issue`).\",\n" +
    "          \"properties\": {\n" +
    "            \"severity\": {\n" +
    "              \"enum\": [\"critical\", \"high\", \"normal\", \"low\"],\n" +
    "              \"description\": \"Default `normal`.\"\n" +
    "            },\n" +
    "            \"reporter\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"login\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"name\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              },\n" +
    "              \"anyOf\": [\n" +
    "                {\n" +
    "                  \"required\": [\"login\"]\n" +
    "                },\n" +
    "                {\n" +
    "                  \"required\": [\"name\"]\n" +
    "                }\n" +
    "              ]\n" +
    "            },\n" +
    "            \"report\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"url\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"labels\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"context\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"expected\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"root_cause\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"resolution\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"duplicate_of\": {\n" +
    "              \"type\": \"string\"\n" +
    "            },\n" +
    "            \"candidate\": {\n" +
    "              \"type\": \"string\",\n" +
    "              \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "            },\n" +
    "            \"change_items\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"string\",\n" +
    "                \"pattern\": \"^[a-z][a-z0-9_]*@v?\\\\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\\\\d*$\"\n" +
    "              }\n" +
    "            },\n" +
    "            \"tests\": {\n" +
    "              \"type\": \"array\",\n" +
    "              \"items\": {\n" +
    "                \"type\": \"object\",\n" +
    "                \"required\": [\"project\"],\n" +
    "                \"additionalProperties\": false,\n" +
    "                \"properties\": {\n" +
    "                  \"project\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_.-]*$\"\n" +
    "                  },\n" +
    "                  \"module\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  },\n" +
    "                  \"ids\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  },\n" +
    "                  \"scanned\": {\n" +
    "                    \"type\": \"string\",\n" +
    "                    \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                  },\n" +
    "                  \"spec_sections\": {\n" +
    "                    \"type\": \"array\",\n" +
    "                    \"items\": {\n" +
    "                      \"type\": \"string\"\n" +
    "                    }\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"mirror\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"status\": {\n" +
    "                  \"type\": \"string\"\n" +
    "                },\n" +
    "                \"at\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^\\\\d{4}-\\\\d{2}-\\\\d{2}(T\\\\d{2}:\\\\d{2}(:\\\\d{2}(\\\\.\\\\d+)?)?(Z|[+-]\\\\d{2}:\\\\d{2}))?$\"\n" +
    "                }\n" +
    "              }\n" +
    "            },\n" +
    "            \"migrated_from\": {\n" +
    "              \"type\": \"object\",\n" +
    "              \"additionalProperties\": false,\n" +
    "              \"properties\": {\n" +
    "                \"repo\": {\n" +
    "                  \"type\": \"string\",\n" +
    "                  \"pattern\": \"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$\"\n" +
    "                },\n" +
    "                \"number\": {\n" +
    "                  \"type\": \"integer\",\n" +
    "                  \"minimum\": 1\n" +
    "                },\n" +
    "                \"ids\": {\n" +
    "                  \"type\": \"array\",\n" +
    "                  \"items\": {\n" +
    "                    \"type\": \"string\"\n" +
    "                  }\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        }\n" +
    "      },\n" +
    "      \"required\": [\"id\", \"description\", \"status\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"allOf\": [\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"enum\": [\"issue\", \"dependency-change\"]\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"anyOf\": [\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/issueId\"\n" +
    "                  },\n" +
    "                  {\n" +
    "                    \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "                  }\n" +
    "                ]\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"else\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"issue\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/issueId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"item_types\"],\n" +
    "            \"properties\": {\n" +
    "              \"item_types\": {\n" +
    "                \"type\": \"array\",\n" +
    "                \"contains\": {\n" +
    "                  \"const\": \"dependency-change\"\n" +
    "                }\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": {\n" +
    "            \"properties\": {\n" +
    "              \"id\": {\n" +
    "                \"$ref\": \"#/$defs/dependencyChangeId\"\n" +
    "              }\n" +
    "            }\n" +
    "          }\n" +
    "        },\n" +
    "        {\n" +
    "          \"if\": {\n" +
    "            \"required\": [\"ref\"],\n" +
    "            \"properties\": {\n" +
    "              \"ref\": {\n" +
    "                \"type\": \"string\"\n" +
    "              }\n" +
    "            }\n" +
    "          },\n" +
    "          \"then\": false\n" +
    "        }\n" +
    "      ]\n" +
    "    },\n" +
    "    \"issueId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$\",\n" +
    "      \"description\": \"An issue id: the quest's issue key (2-6 upper case letters and digits, starting with a letter), the four-letter date code and a suffix of two or three letters. Accepted only on an item whose `item_types` holds `issue`.\"\n" +
    "    },\n" +
    "    \"dependencyChangeId\": {\n" +
    "      \"type\": \"string\",\n" +
    "      \"pattern\": \"^DEP-[1-9][0-9]*$\",\n" +
    "      \"description\": \"A dependency change's id, `DEP-<n>`: its key in the dependency changes of a release's `PRM` (tom_specs_model, schema `dependency-change`). Accepted only on an item whose `item_types` holds `dependency-change`.\"\n" +
    "    },\n" +
    "    \"pointer\": {\n" +
    "      \"type\": \"object\",\n" +
    "      \"description\": \"A reference entry: stands for the todo `ref` names in another quest (the record, the only place its fields are written). Exactly `id` and `ref`; the id equals the record's.\",\n" +
    "      \"required\": [\"id\", \"ref\"],\n" +
    "      \"additionalProperties\": false,\n" +
    "      \"properties\": {\n" +
    "        \"id\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"anyOf\": [\n" +
    "            {\n" +
    "              \"pattern\": \"^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$\"\n" +
    "            },\n" +
    "            {\n" +
    "              \"$ref\": \"#/$defs/issueId\"\n" +
    "            }\n" +
    "          ]\n" +
    "        },\n" +
    "        \"ref\": {\n" +
    "          \"type\": \"string\",\n" +
    "          \"pattern\": \"^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\\\\s]+$\"\n" +
    "        }\n" +
    "      }\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
});

module.exports = { specBundledJsonSchemas };
