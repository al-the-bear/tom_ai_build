// The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7,
// SOM §12.3 rule 8): `tom_som_conformance/corpus/embedded_cases.json`, its model
// `embedded.meta.json`, its schemas (`embedded_schemas/`, the override folder
// of every case, and `embedded_override/`, one case's), and the golden log
// `tom_som_conformance/golden/embedded/dart.log`.
//
// The Dart reference builds every file here (`UPDATE_CORPUS=1`) and, on every
// run, replays the committed cases and compares each outcome with the case's
// `expect` and the log with the golden byte for byte. The TypeScript runtime
// replays the same file and writes `golden/embedded/typescript.log`, which
// must equal the Dart log.
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | parse | text, lines? | ok, value / errors [{line}], commentLine, lines? |
// | write | value, content? | text |
// | rewrite | text, content? | text, unchanged |
// | check | text, content, sectionId, firstLine?, overrideDirs? | findings |
// | setEmbedded | path, stored, value, overrideDirs? | text, or refused + findings; stored |
// | embedded | path, stored | value, or error |
// | entry | path, stored, key | entry |
// | validate | content (path → text) | errors |
// | yaml | yaml | content, encoded |
// | markdown | markdown | content, exported |
// | yamlMarkdown | yaml | markdown, yaml, unchanged |
// | docspecs | markdown | violations (the embedded rules only) |
// | docspecsSchema | schema | error |
// | resolve | schema, overrideDirs? | found, source, uri / file |
// | boundWrite | content (stored before the binding), writes [{path, text}] | results [{text} / {refused, message}] |
// | review | content (stored before the binding), op | applied (paths), refused [{path, code, message}], content |
//
// `boundWrite` and `review` run on a document bound to the model
// (`SpecDocument.embeddedBinding`): every write of an embedded member is
// written canonically or refused, and a review decision (`op`: acceptAll,
// rejectAll, removeAll) is refused for an embedded value whose decided text
// does not read or pass.
//
// A finding is {code, line, message}; `line` is null when it names none, and
// `message` is null for an `embeddedParse` the YAML parser words (its text
// differs between runtimes; the line does not).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The bundled `$id` of the dependency changes.
const depchId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.0/dependency-change.schema.json';

/// The bundled `$id` of the dependency changes 1.1 (the todo schema 1.2).
const _depch11Id =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.1/dependency-change.schema.json';

/// The bundled `$id` of the dependency changes 1.2: the planning state the
/// dependency update writes (state, planned availability, provider release).
const _depch12Id =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.2/dependency-change.schema.json';

/// The bundled `$id` of the dependency changes 1.3: `spec.neededBy.release`,
/// the later release that needs an entry filed ahead of it.
const _depch13Id =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.3/dependency-change.schema.json';

/// The bundled `$id`s of the dependency changes 1.4 and the todo schema 1.4:
/// 1.3 with the todo id pattern written without a lookahead, so every
/// runtime's regex engine checks it (tom_specs 14_rcy2a).
const _depch14Id =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.4/dependency-change.schema.json';
const _todo14 =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.4/todo.schema.json';

/// The bundled `$id` of the dependency changes 1.5: `spec.neededBy.deferred`,
/// the Blueprint's deferred scope items that wait for an entry (tom_specs
/// rcyfin1).
const _depch15Id =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.5/dependency-change.schema.json';
const _todo10 =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.0/todo.schema.json';
const _todo11 =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.1/todo.schema.json';
const _todo20 =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/2.0/todo.schema.json';

/// The `$id` base of the corpus's own schemas.
const _ids = 'https://example.org/tom-som-conformance';

const _settingsId = '$_ids/settings/1.0/settings.schema.json';
const _pairId = '$_ids/pair/1.0/pair.schema.json';
const _oddId = '$_ids/odd/1.0/odd.schema.json';
const _danglingId = '$_ids/dangling/1.0/dangling.schema.json';
const _missingId = '$_ids/missing/1.0/missing.schema.json';
const _countPath = 'embedded_schemas/count.schema.json';

/// The content definitions the cases name, as the corpus writes them.
const Map<String, Map<String, Object?>> _contents = {
  'depch': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': depchId,
    'shape': 'list',
    'itemKey': 'id',
  },
  'depch11': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': _depch11Id,
    'shape': 'list',
    'itemKey': 'id',
  },
  'depch12': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': _depch12Id,
    'shape': 'list',
    'itemKey': 'id',
  },
  'depch13': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': _depch13Id,
    'shape': 'list',
    'itemKey': 'id',
  },
  'depch14': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': _depch14Id,
    'shape': 'list',
    'itemKey': 'id',
  },
  'depch15': {
    'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    'schema': _depch15Id,
    'shape': 'list',
    'itemKey': 'id',
  },
  'todos14': {
    'mediaType': 'application/vnd.tom.conformance.todos+yaml',
    'schema': _todo14,
    'shape': 'map',
  },
  'pairs': {
    'mediaType': 'application/vnd.tom.conformance.pairs+yaml',
    'schema': _pairId,
    'shape': 'list',
    'itemKey': 'key',
  },
  'settings': {
    'mediaType': 'application/vnd.tom.conformance.settings+yaml',
    'schema': _settingsId,
    'shape': 'map',
  },
  'count': {
    'mediaType': 'application/vnd.tom.conformance.count+yaml',
    'schema': _countPath,
  },
  'odd': {
    'mediaType': 'application/vnd.tom.conformance.odd+yaml',
    'schema': _oddId,
    'shape': 'map',
  },
  'unknown': {
    'mediaType': 'application/vnd.tom.conformance.unknown+yaml',
    'schema': _missingId,
  },
  'dangling': {
    'mediaType': 'application/vnd.tom.conformance.dangling+yaml',
    'schema': _danglingId,
    'shape': 'map',
  },
  'missingPath': {
    'mediaType': 'application/vnd.tom.conformance.missing+yaml',
    'schema': 'embedded_schemas/missing.schema.json',
  },
};

// ---------------------------------------------------------------------------
// The corpus files
// ---------------------------------------------------------------------------

/// The members of the model's root, in order: (member, class, section id,
/// content key in [_contents]).
const _members = [
  ('deps', 'DependencyChangesDemo', 'DEPCH', 'depch'),
  ('pairs', 'PairList', 'PAIRS', 'pairs'),
  ('settings', 'Settings', 'SET', 'settings'),
  ('count', 'Count', 'CNT', 'count'),
  ('odd', 'Odd', 'ODD', 'odd'),
  ('unknown', 'Unknown', 'UNK', 'unknown'),
  ('dangling', 'Dangling', 'DNG', 'dangling'),
];

/// `embedded.meta.json`: a root `EMB` with a text member and one embedded
/// member per content definition, each an own section holding an embedded
/// `content` member, as the model's `DependencyChanges` does.
Map<String, Object?> embeddedMeta() {
  Map<String, Object?> sectionClass(
    String name,
    String id,
    Map<String, Object?> content,
  ) => {
    'name': name,
    'sectionId': id,
    'annotations': [
      {
        'name': 'SectionId',
        'arguments': {'id': id},
      },
    ],
    'fields': [
      {
        'name': 'content',
        'kind': 'content',
        'serializationOrder': 0,
        'annotations': [
          {
            'name': 'ContentType',
            'arguments': {
              'type': 'Embedded',
              'description': 'The $name value.',
              ...content,
            },
          },
          {
            'name': 'SerializationOrder',
            'arguments': {'order': 0},
          },
        ],
        'contentType': 'Embedded',
        'embedded': content,
      },
    ],
  };

  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'embedded-1.0',
    'generatedAt': '2026-12-08T08:00:00.000000Z',
    'classCount': _members.length + 1,
    'rootCount': 1,
    'roots': [
      {
        'type': 'EmbeddedDemo',
        'title': 'Embedded Demo',
        'sectionId': 'EMB',
        'description':
            'The embedded-sections conformance fixture: one embedded member '
            'per shape and schema lookup.',
      },
    ],
    'classes': {
      'EmbeddedDemo': {
        'name': 'EmbeddedDemo',
        'sectionId': 'EMB',
        'annotations': [
          {
            'name': 'Document',
            'arguments': {'title': 'Embedded Demo'},
          },
          {
            'name': 'SectionId',
            'arguments': {'id': 'EMB'},
          },
        ],
        'fields': [
          {
            'name': 'notes',
            'kind': 'content',
            'sectionId': 'NTS',
            'contentType': 'text',
            'serializationOrder': 0,
          },
          for (var i = 0; i < _members.length; i++)
            {
              'name': _members[i].$1,
              'kind': 'complex',
              'type': _members[i].$2,
              'serializationOrder': i + 1,
            },
        ],
      },
      for (final (_, cls, id, content) in _members)
        cls: sectionClass(cls, id, _contents[content]!),
    },
  };
}

const _enc = JsonEncoder.withIndent('  ');

/// The corpus's schema files, by path below the corpus folder.
Map<String, String> embeddedSchemaFiles() {
  String j(Object o) => '${_enc.convert(o)}\n';
  const s2020 = 'https://json-schema.org/draft/2020-12/schema';
  const s07 = 'http://json-schema.org/draft-07/schema#';
  return {
    'embedded_schemas/settings/1.0/settings.schema.json': j({
      r'$schema': s07,
      r'$id': _settingsId,
      'title': 'Settings (conformance, draft-07)',
      'type': 'object',
      'required': ['mode'],
      'properties': {
        'mode': {
          'enum': ['fast', 'safe'],
        },
        'retries': {'type': 'integer', 'minimum': 0, 'maximum': 9},
        'label': {'type': 'string', 'minLength': 1},
        'note': {'type': 'string'},
        'since': {'type': 'string', 'format': 'date'},
        'home': {'type': 'string', 'format': 'uri'},
        'flags': {
          'type': 'array',
          'items': {'type': 'string'},
          'uniqueItems': true,
        },
      },
      'additionalProperties': false,
    }),
    // A file at the path of settings 2.0 that declares another `$id`: it is
    // not the schema asked for.
    'embedded_schemas/settings/2.0/settings.schema.json': j({
      r'$schema': s07,
      r'$id': '$_ids/settings/2.1/settings.schema.json',
      'type': 'object',
    }),
    'embedded_schemas/pair/1.0/pair.schema.json': j({
      r'$schema': s2020,
      r'$id': _pairId,
      'title': 'Pairs (conformance, 2020-12)',
      'type': 'array',
      'minItems': 1,
      'items': {r'$ref': r'#/$defs/entry'},
      r'$defs': {
        'entry': {
          r'$ref': '$_ids/base/1.0/base.schema.json#/\$defs/item',
          'required': ['key', 'kind'],
          'properties': {
            'key': {'type': 'string', 'pattern': r'^P-[1-9][0-9]*$'},
            'kind': {'const': 'pair'},
            'values': {
              'type': 'array',
              'minItems': 1,
              'items': {
                'type': ['string', 'integer'],
              },
              'contains': {'type': 'string'},
            },
            'choice': {
              'oneOf': [
                {'type': 'string'},
                {'type': 'integer'},
              ],
            },
            'either': {
              'anyOf': [
                {'type': 'boolean'},
                {'type': 'null'},
              ],
            },
            'meta': {
              'type': 'object',
              'minProperties': 1,
              'propertyNames': {'pattern': r'^[a-z]+$'},
              'additionalProperties': {'type': 'string'},
            },
          },
        },
      },
    }),
    'embedded_schemas/base/1.0/base.schema.json': j({
      r'$schema': s2020,
      r'$id': '$_ids/base/1.0/base.schema.json',
      'title': 'The base of a pair entry (conformance)',
      r'$defs': {
        'item': {
          'type': 'object',
          'properties': {
            'key': {'type': 'string'},
            'title': {'type': 'string'},
            'kind': {'type': 'string'},
            'when': {'type': 'string', 'format': 'date'},
          },
          'allOf': [
            {
              'if': {
                'required': ['when'],
              },
              'then': {
                'required': ['title'],
              },
            },
          ],
        },
      },
    }),
    'embedded_schemas/odd/1.0/odd.schema.json': j({
      r'$schema': s2020,
      r'$id': _oddId,
      'title': 'Keywords the checker does not support (conformance)',
      'type': 'object',
      'properties': {
        'name': {'type': 'string', 'maxLength': 3},
        'mail': {'type': 'string', 'format': 'email'},
        'tags': {
          'type': 'array',
          'items': [
            {'type': 'string'},
          ],
        },
      },
      'patternProperties': {
        '^x-': {'type': 'string'},
      },
    }),
    'embedded_schemas/dangling/1.0/dangling.schema.json': j({
      r'$schema': s2020,
      r'$id': _danglingId,
      'type': 'object',
      'properties': {
        'part': {r'$ref': '$_ids/gone/1.0/gone.schema.json'},
      },
    }),
    'embedded_schemas/count.schema.json': j({
      r'$schema': s2020,
      'type': 'integer',
      'minimum': 0,
    }),
    'embedded_override/dependency-change/1.0/dependency-change.schema.json': j({
      r'$schema': s2020,
      r'$id': depchId,
      'title': 'Dependency changes (conformance override-marker)',
      'type': 'array',
      'items': {
        'type': 'object',
        'required': ['override-marker'],
      },
    }),
  };
}

/// The DocSpecs schema of the `docspecs` cases (`schema:` paths relative to
/// the corpus folder, the schema file's folder).
const embeddedDocSpecsSchema =
    '''
title-format: "# <!--[EMB]--> Embedded Demo"
section-types:
  depch:
    prefix: DEPCH
    format: yaml
    content:
      media-type: application/vnd.tom.tomspecs.dependency-changes+yaml
      schema: $depchId
      shape: list
      item-key: id
  pairs:
    prefix: PAIRS
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.pairs+yaml
      schema: $_pairId
      shape: list
      item-key: key
  set:
    prefix: SET
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.settings+yaml
      schema: $_settingsId
      shape: map
  cnt:
    prefix: CNT
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.count+yaml
      schema: $_countPath
  unk:
    prefix: UNK
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.unknown+yaml
      schema: $_missingId
  odd:
    prefix: ODD
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.odd+yaml
      schema: $_oddId
      shape: map
  plain:
    prefix: PLAIN
    format: yaml
document:
  sections:
    depch:
      section-type: depch
      optional: true
    pairs:
      section-type: pairs
      optional: true
    set:
      section-type: set
      optional: true
    cnt:
      section-type: cnt
      optional: true
    unk:
      section-type: unk
      optional: true
    odd:
      section-type: odd
      optional: true
    plain:
      section-type: plain
      optional: true
''';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

/// A valid dependency change, canonical.
const _depchCanonical = '''
- id: DEP-1
  title: Tenant export API in tom_core_server
  description: The export endpoint our tenant export calls.
  status: not-started
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-1
    form: candidate
    interface: IIS/externalInterfaces/EIE-INTE-LST-4
    neededBy:
      changeItems:
        - CHI-ITEM-1
      byContract: phase4
- id: DEP-2
  title: Session expiry callback
  description: "The session store calls back on expiry: tom_core gains it."
  status: in-progress
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-2
    form: change
    interface: IIS/externalInterfaces/EIE-INTE-LST-7
    neededBy:
      byImplementation: phase6''';

/// A dependency change carrying the planning state of dependency-change 1.2:
/// its state, planned availability, and the provider's release that took its
/// candidate with that release's status, all under `spec`.
const _depchPlanning = '''
- id: DEP-1
  title: Tenant export API in tom_core_server
  description: The export endpoint our tenant export calls.
  status: in-progress
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-1
    form: candidate
    interface: IIS/externalInterfaces/EIE-INTE-LST-4
    neededBy:
      changeItems:
        - CHI-ITEM-1
      byContract: phase4
    generated:
      - todo: tom_core/cand_algs-tenant-export
        flow: candidate@tom_core
        flowStatus: accepted
        status: in-progress
    state: accepted
    plannedAvailability: 2027-03-15
    providerRelease: tom_core@2.3.0
    providerReleaseStatus: inWork''';

/// A dependency change of dependency-change 1.3 filed ahead of the release
/// that needs it: `spec.neededBy.release` names the later release, as
/// `<product>@<version>` (a version alone names one of this product).
/// Todos against the todo schema 1.4: ids starting with a letter and with a
/// digit (then holding a letter); the case that drops the letter is refused.
const _todos14Valid = '''
todos:
  - id: todo1_abc
    description: An id starting with a letter.
    status: not-started
  - id: 1a_b
    description: An id starting with a digit, holding a letter.
    status: completed
''';

/// A dependency change of dependency-change 1.5 a deferred scope item of
/// the Blueprint waits for: `spec.neededBy.deferred`.
const _depchDeferred = '''
- id: DEP-3
  title: Offline sync in tom_core_server
  status: not-started
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-1
    form: candidate
    interface: IIS/externalInterfaces/EIE-INTE-LST-5
    neededBy:
      deferred:
        - DFSCP-DEFE-2
      byContract: phase4''';

const _depchNextRelease = '''
- id: DEP-2
  title: Audit stream in tom_core_server
  status: not-started
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-1
    form: candidate
    interface: IIS/externalInterfaces/EIE-INTE-LST-4
    neededBy:
      features:
        - FPE-AUDIT-STREAM
      byContract: phase4
      release: tom_uam@1.3.0''';

/// The planning state with values the schema 1.2 refuses: an unknown state,
/// a date that is no `YYYY-MM-DD`, a release status and a release that are
/// not of their forms.
const _depchPlanningInvalid = '''
- id: DEP-1
  title: Tenant export API in tom_core_server
  description: The export endpoint our tenant export calls.
  status: in-progress
  item_types:
    - dependency-change
  spec:
    provider: PRV-PROV-1
    form: candidate
    interface: IIS/externalInterfaces/EIE-INTE-LST-4
    neededBy:
      byContract: phase4
    generated:
      - todo: tom_core/cand_algs-tenant-export
    state: done
    plannedAvailability: 2027-3-15
    providerRelease: tom_core
    providerReleaseStatus: shipped''';

/// The same value in another key order and flow style.
const _depchMessy = '''
- spec:
    neededBy: {byContract: phase4, changeItems: [CHI-ITEM-1]}
    interface: IIS/externalInterfaces/EIE-INTE-LST-4
    form: candidate
    provider: PRV-PROV-1
  item_types: [dependency-change]
  status: not-started
  description: The export endpoint our tenant export calls.
  title: Tenant export API in tom_core_server
  id: DEP-1
- {id: DEP-2, title: Session expiry callback, description: "The session store calls back on expiry: tom_core gains it.", status: in-progress, item_types: [dependency-change], spec: {provider: PRV-PROV-2, form: change, interface: IIS/externalInterfaces/EIE-INTE-LST-7, neededBy: {byImplementation: phase6}}}''';

const _pairsValid = '''
- key: P-1
  title: First pair
  kind: pair
  when: 2026-12-08
  values:
    - one
    - 2
  choice: a
  either: true
  meta:
    owner: alice
- key: P-2
  kind: pair''';

/// The inputs of every case, in order.
List<Map<String, Object?>> embeddedCaseInputs() {
  Map<String, Object?> c(
    String name,
    String kind,
    Map<String, Object?> inputs,
  ) => {'name': name, 'kind': kind, ...inputs};

  return [
    // --- parse -------------------------------------------------------------
    c('parse-list', 'parse', {'text': _pairsValid, 'lines': true}),
    c('parse-core-schema', 'parse', {
      'text':
          'when: 2026-12-07\nbase: &b {a: 1}\ncopy: *b\nn: ~\nf: no\n'
          'num: 0x1F\nyes: True\nquoted: "42"',
      'lines': false,
    }),
    c('parse-comment', 'parse', {
      'text': 'mode: safe # the default\nretries: 3',
      'lines': true,
    }),
    c('parse-hash-in-scalars', 'parse', {
      'text':
          'label: "safe # not a comment"\nnote: |\n  # a heading-like line\n'
          'mode: safe',
      'lines': true,
    }),
    c('parse-error-unclosed', 'parse', {
      'text': 'mode: safe\nretries: [1, 2',
      'lines': false,
    }),
    c('parse-error-key', 'parse', {
      'text': 'mode: safe\n1: one\ntrue: two',
      'lines': false,
    }),
    c('parse-empty', 'parse', {'text': '', 'lines': true}),

    // --- write -------------------------------------------------------------
    c('write-scalars', 'write', {
      'value': {
        'plain': 'Tenant export API',
        'colon': 'a: b',
        'hash': 'a #b',
        'dash': '- item',
        'indicator': '*star',
        'quote': "it's \"quoted\"",
        'backslash': r'C:\path',
        'core-true': 'true',
        'core-int': '42',
        'core-null': 'null',
        'yaml11': 'yes',
        'date': '2026-12-08',
        'empty': '',
        'spaces': ' padded ',
        'tab': 'a\tb',
        'unicode': 'Größe – ok',
        'control': 'bell\u0007',
        'number': 42,
        'negative': -7,
        'flag': false,
        'nothing': null,
        'key with space': 'v',
        '1': 'numeric key',
        'a: b': 'colon key',
      },
    }),
    c('write-blocks', 'write', {
      'value': [
        'line one\nline two',
        'a\n\nb',
        '  indented first\nsecond',
        'first\n  indented second',
        'ends with newline\n',
        'a\n  \nb',
        '#not a comment\nx',
        'with\ttab\nx',
      ],
    }),
    c('write-nested', 'write', {
      'value': {
        'empty-list': <Object?>[],
        'empty-map': <String, Object?>{},
        'list': [
          'x',
          ['y', 'z'],
          {
            'k': 'v',
            'l': [1, 2],
            'm': {'n': 'o'},
          },
          <Object?>[],
          <String, Object?>{},
        ],
        'map': {
          'inner': {'deep': 'value'},
        },
      },
    }),
    c('write-top-scalar-string', 'write', {'value': 'plain text'}),
    c('write-top-scalar-block', 'write', {'value': 'two\nlines'}),
    c('write-top-number', 'write', {'value': 42}),
    c('write-top-empty-list', 'write', {'value': <Object?>[]}),
    c('write-order-pairs', 'write', {
      'content': _contents['pairs'],
      'value': [
        {
          'meta': {'owner': 'alice'},
          'either': true,
          'choice': 'a',
          'values': ['one', 2],
          'when': '2026-12-08',
          'kind': 'pair',
          'title': 'First pair',
          'key': 'P-1',
          'zz-unknown': 'last',
          'aa-unknown': 'after it',
        },
      ],
    }),
    c('write-order-depch', 'write', {
      'content': _contents['depch'],
      'value': [
        {
          'spec': {
            'neededBy': {
              'byContract': 'phase4',
              'changeItems': ['CHI-ITEM-1'],
            },
            'interface': 'IIS/externalInterfaces/EIE-INTE-LST-4',
            'form': 'candidate',
            'provider': 'PRV-PROV-1',
          },
          'item_types': ['dependency-change'],
          'status': 'not-started',
          'description': 'The export endpoint our tenant export calls.',
          'title': 'Tenant export API in tom_core_server',
          'id': 'DEP-1',
        },
      ],
    }),

    // --- rewrite -----------------------------------------------------------
    c('rewrite-canonical', 'rewrite', {
      'content': _contents['depch'],
      'text': _depchCanonical,
    }),
    c('rewrite-messy', 'rewrite', {
      'content': _contents['depch'],
      'text': _depchMessy,
    }),
    c('rewrite-settings', 'rewrite', {
      'content': _contents['settings'],
      'text': "flags: [a, b]\nretries: 3\nmode: 'safe'",
    }),

    // --- check -------------------------------------------------------------
    c('check-valid-depch', 'check', {
      'content': _contents['depch'],
      'sectionId': 'DEPCH',
      'text': _depchCanonical,
    }),
    c('check-valid-depch-planning-state', 'check', {
      'content': _contents['depch12'],
      'sectionId': 'DEPCH',
      'text': _depchPlanning,
    }),
    c('check-depch-planning-state-invalid', 'check', {
      'content': _contents['depch12'],
      'sectionId': 'DEPCH',
      'text': _depchPlanningInvalid,
    }),
    c('check-depch11-has-no-planning-state', 'check', {
      'content': _contents['depch11'],
      'sectionId': 'DEPCH',
      'text': _depchPlanning,
    }),
    c('check-valid-depch-needed-by-release', 'check', {
      'content': _contents['depch13'],
      'sectionId': 'DEPCH',
      'text': _depchNextRelease,
    }),
    c('check-depch-needed-by-release-invalid', 'check', {
      'content': _contents['depch13'],
      'sectionId': 'DEPCH',
      'text': _depchNextRelease.replaceAll(
        'release: tom_uam@1.3.0',
        'release: the next one',
      ),
    }),
    c('check-depch12-has-no-needed-by-release', 'check', {
      'content': _contents['depch12'],
      'sectionId': 'DEPCH',
      'text': _depchNextRelease,
    }),
    c('check-valid-depch14', 'check', {
      'content': _contents['depch14'],
      'sectionId': 'DEPCH',
      'text': _depchNextRelease,
    }),
    c('check-valid-depch15-needed-by-deferred', 'check', {
      'content': _contents['depch15'],
      'sectionId': 'DEPCH',
      'text': _depchDeferred,
    }),
    c('check-depch15-needed-by-deferred-invalid', 'check', {
      'content': _contents['depch15'],
      'sectionId': 'DEPCH',
      'text': _depchDeferred.replaceAll('- DFSCP-DEFE-2', '- FPE-ITEM-2'),
    }),
    c('check-depch14-has-no-needed-by-deferred', 'check', {
      'content': _contents['depch14'],
      'sectionId': 'DEPCH',
      'text': _depchDeferred,
    }),
    c('check-todo14-ids', 'check', {
      'content': _contents['todos14'],
      'sectionId': 'TODOS',
      'text': _todos14Valid,
    }),
    c('check-todo14-id-without-letter', 'check', {
      'content': _contents['todos14'],
      'sectionId': 'TODOS',
      'text': _todos14Valid.replaceAll('id: 1a_b', 'id: "123"'),
    }),
    c('check-valid-pairs', 'check', {
      'content': _contents['pairs'],
      'sectionId': 'PAIRS',
      'text': _pairsValid,
    }),
    c('check-valid-map', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text':
          'mode: safe\nretries: 3\nlabel: Main\nsince: 2024-02-29\n'
          'home: https://example.org/x\nflags:\n  - a\n  - b',
    }),
    c('check-valid-value', 'check', {
      'content': _contents['count'],
      'sectionId': 'CNT',
      'text': '42',
    }),
    c('check-marks-in-text', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text': 'mode: safe\nnote: The store gains an {++expiry++} callback.',
    }),
    c('check-parse-error', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text': 'mode: safe\nretries: [1, 2',
      'firstLine': 7,
    }),
    c('check-parse-key', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text': 'mode: safe\n1: one',
      'firstLine': 7,
    }),
    c('check-shape', 'check', {
      'content': _contents['depch'],
      'sectionId': 'DEPCH',
      'text': 'id: DEP-1\ntitle: x',
    }),
    c('check-schema-settings', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text':
          'mode: wrong\nretries: 12\nlabel: ""\nsince: 2026-02-30\n'
          'home: not a uri\nflags:\n  - a\n  - a\nextra: 1',
    }),
    c('check-schema-settings-missing', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text': 'retries: -1',
    }),
    c('check-schema-pairs', 'check', {
      'content': _contents['pairs'],
      'sectionId': 'PAIRS',
      'text': '''
- key: Q-1
  kind: other
  values: []
- key: P-2
  kind: pair
  when: 2026-13-01
  values:
    - 1
  choice: true
  either: x
  meta:
    Owner: x
    count: 3
- key: P-3
  kind: pair
  meta: {}''',
    }),
    c('check-schema-pairs-empty', 'check', {
      'content': _contents['pairs'],
      'sectionId': 'PAIRS',
      'text': '[]',
    }),
    c('check-duplicate-key', 'check', {
      'content': _contents['pairs'],
      'sectionId': 'PAIRS',
      'text': '- key: P-1\n  kind: pair\n- key: P-1\n  kind: pair',
      'firstLine': 7,
    }),
    c('check-missing-item-key', 'check', {
      'content': _contents['pairs'],
      'sectionId': 'PAIRS',
      'text': '- key: P-1\n  kind: pair\n- kind: pair\n- plain',
    }),
    c('check-depch-invalid', 'check', {
      'content': _contents['depch14'],
      'sectionId': 'DEPCH',
      'text': '''
- id: DEP-3
  title: x
  description: y
  status: open
  item_types:
    - todo
  extra: 1''',
    }),
    c('check-not-found', 'check', {
      'content': _contents['unknown'],
      'sectionId': 'UNK',
      'text': 'anything: goes',
    }),
    c('check-not-found-path', 'check', {
      'content': _contents['missingPath'],
      'sectionId': 'MIS',
      'text': 'anything: goes',
    }),
    c('check-dangling-ref', 'check', {
      'content': _contents['dangling'],
      'sectionId': 'DNG',
      'text': 'part: x',
    }),
    c('check-unsupported', 'check', {
      'content': _contents['odd'],
      'sectionId': 'ODD',
      'text': 'name: longer\nmail: x\ntags:\n  - a\nx-extra: y',
    }),
    c('check-comments', 'check', {
      'content': _contents['settings'],
      'sectionId': 'SET',
      'text': 'mode: safe # the default\nretries: 3',
      'firstLine': 7,
    }),
    c('check-override', 'check', {
      'content': _contents['depch'],
      'sectionId': 'DEPCH',
      'text': _depchCanonical,
      'overrideDirs': ['embedded_override'],
    }),

    // --- setEmbedded ---------------------------------------------------------
    c('set-depch', 'setEmbedded', {
      'path': 'EMB/deps/content',
      'stored': null,
      'value': parseEmbeddedYaml(_depchMessy).value,
    }),
    c('set-unchanged', 'setEmbedded', {
      'path': 'EMB/deps/content',
      'stored': _depchCanonical,
      'value': parseEmbeddedYaml(_depchCanonical).value,
    }),
    c('set-refused-schema', 'setEmbedded', {
      'path': 'EMB/settings/content',
      'stored': 'mode: safe',
      'value': {'mode': 'wrong'},
    }),
    c('set-refused-parse', 'setEmbedded', {
      'path': 'EMB/settings/content',
      'stored': 'mode: [unclosed',
      'value': {'mode': 'safe'},
    }),
    c('set-refused-duplicate', 'setEmbedded', {
      'path': 'EMB/pairs/content',
      'stored': null,
      'value': [
        {'key': 'P-1', 'kind': 'pair'},
        {'key': 'P-1', 'kind': 'pair'},
      ],
    }),
    c('set-refused-not-found', 'setEmbedded', {
      'path': 'EMB/unknown/content',
      'stored': null,
      'value': {'a': 1},
    }),
    c('set-unsupported-written', 'setEmbedded', {
      'path': 'EMB/odd/content',
      'stored': null,
      'value': {'name': 'ab', 'x-extra': 'y'},
    }),
    c('set-value-shape', 'setEmbedded', {
      'path': 'EMB/count/content',
      'stored': '7',
      'value': 8,
    }),

    // --- embedded / entry ----------------------------------------------------
    c('embedded-read', 'embedded', {
      'path': 'EMB/pairs/content',
      'stored': _pairsValid,
    }),
    c('embedded-parse-error', 'embedded', {
      'path': 'EMB/settings/content',
      'stored': 'mode: [unclosed',
    }),
    c('embedded-rendition-text', 'embedded', {
      'path': 'EMB/settings/content',
      'stored': 'The settings follow.\n\n```yaml\nmode: safe\n```',
    }),
    c('entry-found', 'entry', {
      'path': 'EMB/deps/content',
      'stored': _depchCanonical,
      'key': 'DEP-2',
    }),
    c('entry-missing', 'entry', {
      'path': 'EMB/deps/content',
      'stored': _depchCanonical,
      'key': 'DEP-9',
    }),

    // --- validate ------------------------------------------------------------
    c('validate-document', 'validate', {
      'content': {
        'EMB/NTS': 'Free text, no YAML.',
        'EMB/deps/content': _depchCanonical,
        'EMB/pairs/content':
            '- key: P-1\n  kind: pair\n- key: P-1\n  kind: pair',
        'EMB/settings/content': 'mode: wrong # was safe\nretries: 3',
        'EMB/count/content': 'The count.\n\n```yaml\n1\n```\n\n```yaml\n2\n```',
        'EMB/odd/content': 'name: ab',
        'EMB/unknown/content': 'a: [1',
        'EMB/dangling/content': 'part: x',
      },
    }),
    c('validate-rendition-block', 'validate', {
      'content': {'EMB/count/content': '```yaml\n-1\n```'},
    }),

    // --- the codecs ----------------------------------------------------------
    c('yaml-structure', 'yaml', {
      'yaml': '''
version: 2
document:
  EMB EmbeddedDemo:
    NTS notes: |-
      Some notes.
    DEPCH deps:
      content:
        - {id: DEP-2, title: Session expiry callback, description: "The session store calls back on expiry: tom_core gains it.", status: in-progress, item_types: [dependency-change], spec: {provider: PRV-PROV-2, form: change, interface: IIS/externalInterfaces/EIE-INTE-LST-7, neededBy: {byImplementation: phase6}}}
    SET settings:
      content:
        retries: 3
        mode: safe
    CNT count:
      content: 42
    PAIRS pairs:
      headline: The pairs
      content:
        - kind: pair
          key: P-1
''',
    }),
    c('markdown-read', 'markdown', {
      'markdown': '''
<!-- docspec: embedded-demo/1.0 -->
# <!--[EMB]--> Embedded Demo

## <!--[DEPCH]--> Dependency Changes Demo

```yaml
- id: DEP-1   # kept as written
  title: x
```

## <!--[SET]--> Settings

The settings follow.

```yaml
mode: safe
```

## <!--[CNT]--> Count

````yaml
7
````
''',
    }),
    c('yaml-markdown-yaml', 'yamlMarkdown', {
      'yaml':
          '''
# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.
version: 2
modelVersion: "1.0"
document:
  EMB EmbeddedDemo:
    DEPCH deps:
      content:
${_depchCanonical.split('\n').map((l) => l.isEmpty ? '' : '        $l').join('\n')}
    SET settings:
      content:
        mode: safe
        note: |-
          ```dart
          code in a string
          ```
''',
    }),

    // --- the DocSpecs tier ---------------------------------------------------
    for (final (name, body) in _docSpecsDocs)
      c(name, 'docspecs', {'markdown': body}),
    for (final (name, schema) in _docSpecsSchemaErrors)
      c(name, 'docspecsSchema', {'schema': schema}),

    // --- a bound document ----------------------------------------------------
    c('bound-writes', 'boundWrite', {
      'content': <String, String>{},
      'writes': [
        {'path': 'EMB/deps/content', 'text': _depchMessy},
        {'path': 'EMB/deps/content', 'text': '- id: DEP-1'},
        {'path': 'EMB/deps/content', 'text': '- [unclosed'},
        {'path': 'EMB/settings/content', 'text': '{retries: 3, mode: fast}'},
        {'path': 'EMB/settings/content', 'text': 'mode: safe\n{++note: x++}'},
        {
          'path': 'EMB/settings/content',
          'text': 'mode: safe\nnote: an {++expiry++} hook',
        },
        {
          'path': 'EMB/settings/content',
          'text': 'The settings.\n\n```yaml\nmode: safe\n```',
        },
        {'path': 'EMB/odd/content', 'text': 'extra: {++x++}'},
        {'path': 'EMB/NTS', 'text': 'free: text ['},
        {'path': 'EMB/settings/content', 'text': ''},
      ],
    }),
    for (final op in ['acceptAll', 'rejectAll', 'removeAll'])
      c('review-$op', 'review', {
        'content': {
          'EMB/settings/content': 'mode: {~~safe~>slow~~}\nretries: 3',
          'EMB/pairs/content':
              '- key: P-1\n  kind: pair\n  title: An {++added++} word',
          'EMB/NTS': 'An {++added++} word.',
        },
        'op': op,
      }),

    // --- resolution ----------------------------------------------------------
    c('resolve-bundled-depch', 'resolve', {'schema': depchId}),
    c('resolve-bundled-todo-1.0', 'resolve', {'schema': _todo10}),
    c('resolve-bundled-todo-1.1', 'resolve', {'schema': _todo11}),
    c('resolve-bundled-todo-1.4', 'resolve', {'schema': _todo14}),
    c('resolve-bundled-depch-1.4', 'resolve', {'schema': _depch14Id}),
    c('resolve-bundled-depch-1.5', 'resolve', {'schema': _depch15Id}),
    c('resolve-todo-2.0-not-found', 'resolve', {'schema': _todo20}),
    c('resolve-override', 'resolve', {'schema': _settingsId}),
    c('resolve-override-wins', 'resolve', {
      'schema': depchId,
      'overrideDirs': ['embedded_override'],
    }),
    c('resolve-override-id-mismatch', 'resolve', {
      'schema': '$_ids/settings/2.0/settings.schema.json',
    }),
    c('resolve-path', 'resolve', {'schema': _countPath}),
    c('resolve-path-missing', 'resolve', {
      'schema': 'embedded_schemas/missing.schema.json',
    }),
  ];
}

String _doc(String body) =>
    '<!-- docspec: embedded-demo/1.0 -->\n# <!--[EMB]--> Embedded Demo\n\n'
    '$body';

final List<(String, String)> _docSpecsDocs = [
  (
    'docspecs-valid',
    _doc(
      '## <!--[DEPCH]--> Dependency Changes\n\n```yaml\n$_depchCanonical\n```\n\n'
      '## <!--[SET]--> Settings\n\n```yaml\nmode: safe\nretries: 3\n```\n\n'
      '## <!--[CNT]--> Count\n\n```yaml\n42\n```\n\n'
      '## <!--[PLAIN]--> Plain\n\n```yaml\nany: [unchecked\n```\n',
    ),
  ),
  ('docspecs-missing-none', _doc('## <!--[SET]--> Settings\n\nmode: safe\n')),
  (
    'docspecs-missing-two',
    _doc(
      '## <!--[SET]--> Settings\n\n```yaml\nmode: safe\n```\n\n'
      '```yaml\nmode: fast\n```\n',
    ),
  ),
  (
    'docspecs-missing-beside',
    _doc(
      '## <!--[SET]--> Settings\n\nThe settings follow.\n\n'
      '```yaml\nmode: safe\n```\n',
    ),
  ),
  (
    'docspecs-never-closed',
    _doc('## <!--[SET]--> Settings\n\n```yaml\nmode: safe\n'),
  ),
  (
    'docspecs-parse-error',
    _doc(
      '## <!--[SET]--> Settings\n\n```yaml\nmode: safe\nretries: [1, 2\n```\n',
    ),
  ),
  (
    'docspecs-parse-key',
    _doc('## <!--[SET]--> Settings\n\n```yaml\nmode: safe\n1: one\n```\n'),
  ),
  (
    'docspecs-schema-error',
    _doc(
      '## <!--[PAIRS]--> Pairs\n\n```yaml\n- key: P-1\n  kind: pair\n'
      '- key: P-2\n  values: ["a", true]\n```\n',
    ),
  ),
  (
    'docspecs-shape',
    _doc('## <!--[DEPCH]--> Dependency Changes\n\n```yaml\nid: DEP-1\n```\n'),
  ),
  (
    'docspecs-duplicate-key',
    _doc(
      '## <!--[PAIRS]--> Pairs\n\n```yaml\n- key: P-1\n  kind: pair\n'
      '- key: P-1\n  kind: pair\n```\n',
    ),
  ),
  (
    'docspecs-missing-item-key',
    _doc(
      '## <!--[PAIRS]--> Pairs\n\n```yaml\n- key: P-1\n  kind: pair\n'
      '- kind: pair\n```\n',
    ),
  ),
  (
    'docspecs-not-found',
    _doc(
      '## <!--[SET]--> Settings\n\n```yaml\nmode: wrong\n```\n\n'
      '## <!--[UNK]--> Unknown\n\n```yaml\nanything: goes\n```\n',
    ),
  ),
  (
    'docspecs-comments',
    _doc(
      '## <!--[SET]--> Settings\n\n```yaml\nmode: safe # the default\n```\n',
    ),
  ),
  ('docspecs-path-schema', _doc('## <!--[CNT]--> Count\n\n```yaml\n-3\n```\n')),
  (
    'docspecs-unsupported',
    _doc('## <!--[ODD]--> Odd\n\n```yaml\nname: long\n```\n'),
  ),
];

final List<(String, String)> _docSpecsSchemaErrors = [
  (
    'docspecs-schema-content-without-yaml',
    'section-types:\n  x:\n    prefix: X\n    format: sql\n    content:\n'
        '      media-type: a/b+yaml\n      schema: x.schema.json\n',
  ),
  (
    'docspecs-schema-unknown-key',
    'section-types:\n  x:\n    prefix: X\n    format: yaml\n    content:\n'
        '      media-type: a/b+yaml\n      schema: x.schema.json\n'
        '      schemas: y\n',
  ),
  (
    'docspecs-schema-item-key-without-list',
    'section-types:\n  x:\n    prefix: X\n    format: yaml\n    content:\n'
        '      media-type: a/b+yaml\n      schema: x.schema.json\n'
        '      shape: map\n      item-key: id\n',
  ),
  (
    'docspecs-schema-missing-schema',
    'section-types:\n  x:\n    prefix: X\n    format: yaml\n    content:\n'
        '      media-type: a/b+yaml\n',
  ),
  (
    'docspecs-schema-bad-shape',
    'section-types:\n  x:\n    prefix: X\n    format: yaml\n    content:\n'
        '      media-type: a/b+yaml\n      schema: x.schema.json\n'
        '      shape: table\n',
  ),
];

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The context the cases run in: the corpus folder, the model and the
/// file's default override folders.
class EmbeddedCaseContext {
  /// The corpus folder (schema paths and override folders are relative to
  /// it).
  final String corpusDir;

  /// The model of `embedded.meta.json`.
  final SpecModel model;

  /// The override folders of a case that names none.
  final List<String> overrideDirs;

  /// The DocSpecs schema of the `docspecs` cases.
  final String docSpecsSchema;

  /// Creates a context.
  EmbeddedCaseContext(
    this.corpusDir,
    this.model,
    this.overrideDirs,
    this.docSpecsSchema,
  );

  /// The resolver of case [c].
  SpecSchemaResolver resolver(Map<String, dynamic> c) => SpecSchemaResolver(
    overrideDirs: [
      for (final d
          in (c['overrideDirs'] as List?)?.cast<String>() ?? overrideDirs)
        '$corpusDir/$d',
    ],
    baseDir: corpusDir,
  );
}

SpecEmbeddedContent _content(Object? json) {
  final m = (json as Map).cast<String, Object?>();
  return SpecEmbeddedContent(
    mediaType: m['mediaType'] as String?,
    schema: m['schema'] as String?,
    shape: m['shape'] as String? ?? 'value',
    itemKey: m['itemKey'] as String?,
  );
}

const _parserPrefix = 'the YAML does not parse: ';

Map<String, Object?> _finding(SpecEmbeddedFinding f) => {
  'code': f.code.name,
  'line': f.line,
  'message': f.message.startsWith(_parserPrefix) ? null : f.message,
};

/// The outcome of case [c].
Map<String, Object?> runEmbeddedCase(
  Map<String, dynamic> c,
  EmbeddedCaseContext ctx,
) {
  final resolver = ctx.resolver(c);
  SpecDocument stored() {
    final doc = SpecDocument();
    final text = c['stored'] as String?;
    if (text != null) doc.setContent(c['path'] as String, text);
    return doc;
  }

  switch (c['kind']) {
    case 'parse':
      final p = parseEmbeddedYaml(c['text'] as String);
      return {
        'ok': p.ok,
        if (p.ok) 'value': p.value,
        if (!p.ok) 'errors': [for (final (_, l) in p.errors) l],
        'commentLine': p.commentLine,
        if (c['lines'] == true && p.ok) 'lines': p.lines,
      };
    case 'write':
      final content = c['content'] == null ? null : _content(c['content']);
      final value = c['value'];
      final text = writeEmbeddedYaml(
        value,
        schema: embeddedSchemaView(content, resolver),
      );
      final back = parseEmbeddedYaml(text);
      if (!back.ok || !_sameJson(back.value, value)) {
        throw StateError('${c['name']}: the written text does not read back');
      }
      return {'text': text};
    case 'rewrite':
      final content = c['content'] == null ? null : _content(c['content']);
      final text = c['text'] as String;
      final out = writeEmbeddedYaml(
        parseEmbeddedYaml(text).value,
        schema: embeddedSchemaView(content, resolver),
      );
      return {'text': out, 'unchanged': out == text};
    case 'check':
      return {
        'findings': [
          for (final f in checkEmbeddedYaml(
            c['text'] as String,
            _content(c['content']),
            resolver: resolver,
            sectionId: c['sectionId'] as String,
            firstLine: c['firstLine'] as int? ?? 1,
          ))
            _finding(f),
        ],
      };
    case 'setEmbedded':
      final doc = stored();
      final path = c['path'] as String;
      try {
        doc.setEmbedded(path, c['value'], model: ctx.model, schemas: resolver);
        return {'text': doc.content(path)};
      } on SpecEmbeddedException catch (e) {
        return {
          'refused': e.code.name,
          'findings': [for (final f in e.findings) _finding(f)],
          'stored': doc.content(path),
        };
      }
    case 'embedded':
      try {
        return {'value': stored().embedded(c['path'] as String)};
      } on SpecEmbeddedException catch (e) {
        return {'error': e.code.name};
      }
    case 'entry':
      return {
        'entry': stored().embeddedEntry(
          c['path'] as String,
          c['key'] as String,
          model: ctx.model,
        ),
      };
    case 'validate':
      final doc = SpecDocument();
      (c['content'] as Map).forEach((p, t) => doc.setContent('$p', '$t'));
      return {
        'errors': [
          for (final e in validateDocument(ctx.model, doc, schemas: resolver))
            {
              'path': e.path,
              'code': e.code.name,
              'line': e.line,
              'message': e.message.startsWith(_parserPrefix) ? null : e.message,
              'warning': e.isWarning,
            },
        ],
      };
    case 'yaml':
      final tree = buildSomMetaTree(ctx.model);
      final decoded = SpecDocumentYaml.decode(
        c['yaml'] as String,
        tree,
        schemas: resolver,
      );
      final encoded = SpecDocumentYaml.encode(
        document: decoded.document,
        tree: tree,
        schemas: resolver,
      );
      return {'content': _contentOf(decoded.document), 'encoded': encoded};
    case 'markdown':
      final doc = SpecDocument();
      final result = SpecDocumentMarkdown(
        ctx.model,
        doc,
      ).parse(c['markdown'] as String);
      doc.applyMarkdownResult(result, allowRejections: true);
      return {
        'content': _contentOf(doc),
        'exported': SpecDocumentMarkdown(
          ctx.model,
          doc,
        ).exportRoot(ctx.model.roots.first),
      };
    case 'yamlMarkdown':
      final tree = buildSomMetaTree(ctx.model);
      final yaml = c['yaml'] as String;
      final first = SpecDocumentYaml.decode(yaml, tree, schemas: resolver);
      final markdown = SpecDocumentMarkdown(
        ctx.model,
        first.document,
      ).exportRoot(ctx.model.roots.first);
      final back = SpecDocument();
      back.applyMarkdownResult(
        SpecDocumentMarkdown(ctx.model, back).parse(markdown),
      );
      final again = SpecDocumentYaml.encode(
        document: back,
        tree: tree,
        modelVersion: first.modelVersion,
        schemas: resolver,
      );
      return {'markdown': markdown, 'yaml': again, 'unchanged': again == yaml};
    case 'docspecs':
      final schema = DocSpecsSchema.fromYamlText(ctx.docSpecsSchema);
      return {
        'violations': [
          for (final v in DocSpecsValidator(
            schema,
            schemas: resolver,
          ).validateMarkdown(c['markdown'] as String))
            if (v.rule.name.startsWith('embedded'))
              {
                'rule': v.rule.name,
                'sectionId': v.sectionId,
                'line': v.line,
                'message': v.message.startsWith(_parserPrefix)
                    ? null
                    : v.message,
                'warning': v.isWarning,
              },
        ],
      };
    case 'docspecsSchema':
      try {
        DocSpecsSchema.fromYamlText(c['schema'] as String);
        return {'error': null};
      } on FormatException catch (e) {
        return {'error': e.message};
      }
    case 'boundWrite':
      final doc = SpecDocument();
      (c['content'] as Map).forEach((p, t) => doc.setContent('$p', '$t'));
      doc.embeddedBinding = SpecEmbeddedBinding(ctx.model, schemas: resolver);
      final results = <Map<String, Object?>>[];
      for (final w in (c['writes'] as List).cast<Map>()) {
        final path = w['path'] as String;
        try {
          doc.setContent(path, w['text'] as String);
          results.add({'text': doc.content(path)});
        } on SpecEmbeddedException catch (e) {
          results.add({
            'refused': e.code.name,
            'message': e.message.startsWith(_parserPrefix) ? null : e.message,
          });
        }
      }
      return {'results': results};
    case 'review':
      final doc = SpecDocument();
      (c['content'] as Map).forEach((p, t) => doc.setContent('$p', '$t'));
      doc.embeddedBinding = SpecEmbeddedBinding(ctx.model, schemas: resolver);
      final review = SpecReviewAnnotations(doc);
      final report = switch (c['op']) {
        'acceptAll' => review.acceptAllMarks(),
        'rejectAll' => review.rejectAllMarks(),
        _ => review.removeAllAnnotations(),
      };
      return {
        'applied': [for (final a in report.applied) a.path],
        'refused': [for (final r in report.refused) r.toJson()],
        'content': _contentOf(doc),
      };
    case 'resolve':
      final found = resolver.resolve(c['schema'] as String);
      if (found == null) return {'found': false};
      return {
        'found': true,
        'source': found.source,
        if (found.uri.startsWith('file:'))
          'file': _relative(found.file!, ctx.corpusDir)
        else
          'uri': found.uri,
        if (found.source == 'override')
          'file': _relative(found.file!, ctx.corpusDir),
      };
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

/// JSON equality, key order aside.
bool _sameJson(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    return a.keys.every((k) => b.containsKey(k) && _sameJson(a[k], b[k]));
  }
  return a == b;
}

Map<String, String> _contentOf(SpecDocument doc) => {
  for (final p in doc.contentPaths.toList()..sort()) p: doc.content(p)!,
};

/// [file] below [dir], written with `/` on every platform as the corpus
/// writes it (on Windows the file system answers a backslash).
String _relative(String file, String dir) {
  final base = Directory(dir).absolute.path;
  final abs = File(file).absolute.path;
  final normalized = Uri.file(abs).normalizePath().toFilePath();
  final b = Uri.file('$base/').normalizePath().toFilePath();
  return normalized.startsWith(b)
      ? normalized.substring(b.length).replaceAll('\\', '/')
      : abs;
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const embeddedLogFormat = 1;

/// [s] with `\`, line feed, carriage return and tab escaped.
String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line and the
/// lines of its outcome; every line ends with a line feed. Fields are
/// separated by a tab; text is escaped (`\\`, `\n`, `\r`, `\t`); a missing
/// value is `-`; a JSON value is compact JSON (keys in their order).
String embeddedLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM embedded sections — corpus/embedded_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$embeddedLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    void findings(String tag, List? list) {
      for (final f in (list ?? const []).cast<Map>()) {
        b.writeln(
          '$tag\t${f['code'] ?? f['rule']}\t${_opt(f['line'])}\t'
          '${_opt(f['message'])}',
        );
      }
    }

    switch (c['kind']) {
      case 'parse':
        b.writeln('OK\t${e['ok']}');
        if (e['ok'] == true) b.writeln('VALUE\t${jsonEncode(e['value'])}');
        for (final l in (e['errors'] as List? ?? const [])) {
          b.writeln('ERROR\t${_opt(l)}');
        }
        b.writeln('COMMENT\t${_opt(e['commentLine'])}');
        final lines = e['lines'] as Map?;
        if (lines != null) {
          for (final MapEntry(:key, :value) in lines.entries) {
            b.writeln('LINE\t${key == '' ? '/' : key}\t$value');
          }
        }
      case 'write':
        b.writeln('TEXT\t${_esc(e['text'] as String)}');
      case 'rewrite':
        b
          ..writeln('TEXT\t${_esc(e['text'] as String)}')
          ..writeln('UNCHANGED\t${e['unchanged']}');
      case 'check':
        findings('F', e['findings'] as List?);
      case 'setEmbedded':
        if (e.containsKey('refused')) {
          b.writeln('REFUSED\t${e['refused']}');
          findings('F', e['findings'] as List?);
          b.writeln('STORED\t${_opt(e['stored'])}');
        } else {
          b.writeln('TEXT\t${_opt(e['text'])}');
        }
      case 'embedded':
        if (e.containsKey('error')) {
          b.writeln('ERROR\t${e['error']}');
        } else {
          b.writeln('VALUE\t${jsonEncode(e['value'])}');
        }
      case 'entry':
        b.writeln('ENTRY\t${jsonEncode(e['entry'])}');
      case 'validate':
        for (final f in (e['errors'] as List).cast<Map>()) {
          b.writeln(
            'E\t${f['path']}\t${f['code']}\t${_opt(f['line'])}\t'
            '${f['warning']}\t${_opt(f['message'])}',
          );
        }
      case 'yaml':
        for (final MapEntry(:key, :value) in (e['content'] as Map).entries) {
          b.writeln('C\t$key\t${_esc('$value')}');
        }
        b.writeln('ENCODED\t${_esc(e['encoded'] as String)}');
      case 'markdown':
        for (final MapEntry(:key, :value) in (e['content'] as Map).entries) {
          b.writeln('C\t$key\t${_esc('$value')}');
        }
        b.writeln('EXPORTED\t${_esc(e['exported'] as String)}');
      case 'yamlMarkdown':
        b
          ..writeln('MARKDOWN\t${_esc(e['markdown'] as String)}')
          ..writeln('YAML\t${_esc(e['yaml'] as String)}')
          ..writeln('UNCHANGED\t${e['unchanged']}');
      case 'docspecs':
        for (final f in (e['violations'] as List).cast<Map>()) {
          b.writeln(
            'V\t${f['rule']}\t${_opt(f['sectionId'])}\t${f['line']}\t'
            '${f['warning']}\t${_opt(f['message'])}',
          );
        }
      case 'docspecsSchema':
        b.writeln('ERROR\t${_opt(e['error'])}');
      case 'boundWrite':
        final results = (e['results'] as List).cast<Map>();
        for (var k = 0; k < results.length; k++) {
          final r = results[k];
          if (r.containsKey('refused')) {
            b.writeln('W\t$k\tREFUSED\t${r['refused']}\t${_opt(r['message'])}');
          } else {
            b.writeln('W\t$k\tTEXT\t${_opt(r['text'])}');
          }
        }
      case 'review':
        for (final p in e['applied'] as List) {
          b.writeln('APPLIED\t$p');
        }
        for (final r in (e['refused'] as List).cast<Map>()) {
          b.writeln(
            'REFUSED\t${r['path']}\t${r['code']}\t${_opt(r['message'])}',
          );
        }
        for (final MapEntry(:key, :value) in (e['content'] as Map).entries) {
          b.writeln('C\t$key\t${_esc('$value')}');
        }
      case 'resolve':
        b.writeln(
          'FOUND\t${e['found']}\t${_opt(e['source'])}\t${_opt(e['uri'])}\t'
          '${_opt(e['file'])}',
        );
    }
  }
  return b.toString();
}

/// The file `embedded_cases.json`: the inputs of every case with the outcome
/// the reference replays them to, as `expect`.
Map<String, Object?> buildEmbeddedCases(EmbeddedCaseContext ctx) {
  final inputs = embeddedCaseInputs();
  return {
    'description':
        'Embedded sections (SOM §11.3 rule 7, §12.3 rule 8; DocSpecs '
        'specification, Embedded YAML): parsing, canonical writing, '
        'checking, setEmbedded, the instance tier, the codecs, the DocSpecs '
        'tier and schema resolution. Model: embedded.meta.json; schema '
        'paths and override folders are relative to this folder. Replayed '
        'by the Dart and TypeScript runtimes; their logs are '
        'golden/embedded/<language>.log.',
    'model': 'embedded.meta.json',
    'overrideDirs': ctx.overrideDirs,
    'baseDir': '.',
    'docspecsSchema': ctx.docSpecsSchema,
    'cases': [
      for (final c in inputs)
        {
          ...c,
          'expect': jsonDecode(
            jsonEncode(
              runEmbeddedCase(
                jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
                ctx,
              ),
            ),
          ),
        },
    ],
  };
}

/// [json] as the corpus writes it.
String embeddedJsonFile(Object? json) => '${_enc.convert(json)}\n';
