// The scrub: same-shape text, identities, YAML kept line by line, JSON.
import 'package:test/test.dart';
import 'package:tom_aiom_scrub/tom_aiom_scrub.dart';

final _ids = Identities(
  hosts: [
    ['station', 'station-pro', 'stationbox'],
    ['bigiron'],
  ],
  users: ['jdoe', 'Jane', 'Doe', 'jane'],
  owners: ['jane-org'],
  roots: ['/Users/jdoe/code/root', '/srv/root'],
  homes: ['/Users/jdoe'],
);

const _free = {'title', 'description', 'notes', 'text', 'questions', 'answer'};

void main() {
  group('shape', () {
    test('AIOMSCRUB-SH-1: letters and digits replaced, case, length and everything else kept', () {
      const text = 'Fix the **CLI** (v2.3): see `doc/x.md`, ok?\n- Ünïcödé 42';
      final out = shapeText(text);
      expect(out.length, text.length);
      expect(out, isNot(text));
      for (var i = 0; i < text.length; i++) {
        final a = text[i], b = out[i];
        if (RegExp(r'[A-Z]').hasMatch(a)) {
          expect(b, matches(RegExp(r'[A-Z]')));
        } else if (RegExp(r'[a-z]').hasMatch(a)) {
          expect(b, matches(RegExp(r'[a-z]')));
        } else if (RegExp(r'\d').hasMatch(a)) {
          expect(b, matches(RegExp(r'\d')));
        } else if (!RegExp(r'\p{L}', unicode: true).hasMatch(a)) {
          expect(b, a, reason: 'position $i');
        }
      }
    });

    test('AIOMSCRUB-SH-2: deterministic, seeded by the text', () {
      expect(shapeText('the same words'), shapeText('the same words'));
      expect(shapeText('the same words'), isNot(shapeText('the same wordz')));
    });

    test('AIOMSCRUB-SH-3: double-quoted escapes stay as written', () {
      final out = shapeText(r'"a\nb\"c\u00e4d"', doubleQuoted: true);
      expect(out, matches(RegExp(r'^"[a-z]\\n[a-z]\\"[a-z]\\u00e4[a-z]"$')));
    });
  });

  group('identities', () {
    test('AIOMSCRUB-ID-1: roots, homes and other home paths become placeholders', () {
      expect(
        _ids.apply('at /Users/jdoe/code/root/_ai and /Users/jdoe/x and /srv/root/y'),
        'at /TOM_ROOT/_ai and /HOME/x and /TOM_ROOT/y',
      );
      expect(_ids.apply('/home/someone/a|/Users/other/b'), '/HOME/a|/HOME/b');
      expect(_ids.apply(r'C:\Users\jdoe\x and C:\\Users\\jdoe\\y'), r'C:\HOME\x and C:\\HOME\\y');
    });

    test('AIOMSCRUB-ID-2: hosts, users and owners as whole words, case-insensitively, longest first', () {
      expect(_ids.apply('station-pro and STATION, stationery, bigiron01'), 'host1 and host1, stationery, bigiron01');
      expect(
        _ids.apply('jdoe@10.8.0.7 by Jane Doe for git@github.com:jane-org/repo'),
        'user1@192.0.2.1 by user2 user3 for git@github.com:owner1/repo',
      );
    });

    test('AIOMSCRUB-ID-3: e-mail addresses and IPv4 addresses (numbered in order of appearance)', () {
      final ids = Identities();
      expect(
        ids.apply('mail jane@doe.example, 10.0.0.9 then 10.0.0.1 then 10.0.0.9; version 1.29.0'),
        'mail user@example.com, 192.0.2.1 then 192.0.2.2 then 192.0.2.1; version 1.29.0',
      );
    });
  });

  group('yaml', () {
    String scrub(String text) => scrubYaml(text, _free, _ids);

    test(
      'AIOMSCRUB-Y-1: free-text values of every style get the same shape; other values keep with identities replaced',
      () {
        const text =
            'todos:\n'
            '  - id: abc1_alös-x\n'
            '    title: Fix the station bug\n'
            '    description: |-\n'
            '      First line by Jane.\n'
            '\n'
            '      - a list inside the block\n'
            '    notes: "quoted \\"note\\" text"\n'
            '    status: completed\n'
            '    host: station\n';
        final out = scrub(text);
        final lines = out.split('\n');
        expect(lines[1], '  - id: abc1_alös-x');
        expect(lines[2], matches(RegExp(r'^    title: [A-Za-z]{3} [a-z]{3} [a-z]{7} [a-z]{3}$')));
        expect(lines[3], '    description: |-');
        expect(lines[4], matches(RegExp(r'^      [A-Z][a-z]{4} [a-z]{4} [a-z]{2} [A-Z][a-z]{3}\.$')));
        expect(lines[5], '');
        expect(lines[6], matches(RegExp(r'^      - [a-z] [a-z]{4} [a-z]{6} [a-z]{3} [a-z]{5}$')));
        expect(lines[7], matches(RegExp(r'^    notes: "[a-z]{6} \\"[a-z]{4}\\" [a-z]{4}"$')));
        expect(lines.sublist(8), ['    status: completed', '    host: host1', '']);
        expect(checkYamlStructure(text, out, _ids), isEmpty);
      },
    );

    test('AIOMSCRUB-Y-2: a plain value continued over lines, and a value that reads as no string', () {
      const text = 'title: one two\n  three four\nanswer: true\nnotes: 42\nnext: x\n';
      final out = scrub(text).split('\n');
      expect(out[0], matches(RegExp(r'^title: [a-z]{3} [a-z]{3}$')));
      expect(out[1], matches(RegExp(r'^  [a-z]{5} [a-z]{4}$')));
      expect(out.sublist(2), ['answer: true', 'notes: 42', 'next: x', '']);
    });

    test('AIOMSCRUB-Y-3: a list of scalars, block items with dashes inside, and a list of mappings', () {
      const text =
          'questions:\n'
          '  - |-\n'
          '    Why at station?\n'
          '    - **(a) Yes** at station\n'
          '  - plain question\n'
          'answer:\n'
          '  text: Fine by Jane\n'
          '  by: jdoe\n';
      final out = scrub(text);
      expect(out, isNot(contains('station')));
      expect(out, isNot(contains('Jane')));
      expect(out, contains('  by: user1'));
      expect(out.split('\n')[3], matches(RegExp(r'^    - \*\*\([a-z]\) [A-Z][a-z]{2}\*\* [a-z]{2} [a-z]{7}$')));
      expect(checkYamlStructure(text, out, _ids), isEmpty);
    });

    test('AIOMSCRUB-Y-4: comments get the same shape, the schema comment stays; inline comments and flow mappings', () {
      const text =
          '# yaml-language-server: \$schema=../x.json\n'
          '# Owned by Jane\n'
          'build: true   # the station builder\n'
          'repos:\n'
          '  - {path: a, url: git@github.com:jane-org/a.git, description: "Jane\'s tools"}\n';
      final out = scrub(text).split('\n');
      expect(out[0], '# yaml-language-server: \$schema=../x.json');
      expect(out[1], matches(RegExp(r'^# [A-Z][a-z]{4} [a-z]{2} [A-Z][a-z]{3}$')));
      expect(out[2], matches(RegExp(r'^build: true   # [a-z]{3} [a-z]{7} [a-z]{7}$')));
      expect(
        out[4],
        matches(
          RegExp(r'^  - \{path: a, url: git@github.com:owner1/a.git, description: "[A-Z][a-z]{3}.[a-z] [a-z]{5}"\}$'),
        ),
      );
    });

    test('AIOMSCRUB-Y-5: line endings are kept (CRLF)', () {
      const text = 'title: one\r\nstatus: open\r\n';
      final out = scrub(text);
      expect(out, matches(RegExp(r'^title: [a-z]{3}\r\nstatus: open\r\n$')));
    });

    test('AIOMSCRUB-Y-7: a key of freeTextMappings has every value below it scrubbed', () {
      // A prompt panel's `slots`: drafts keyed by slot number, in block scalars and plain values.
      const text =
          'slots:\n  "1": >+\n    Draft one about Jane\n\n  "2": a plain draft\n  three:\n    nested: text here\nstatus: open\n';
      final out = scrubYaml(text, _free, _ids, freeTextMappings: {'slots'});
      final lines = out.split('\n');
      expect(lines[0], 'slots:');
      expect(lines[1], '  "1": >+');
      expect(lines[2], matches(RegExp(r'^    [A-Z][a-z]{4} [a-z]{3} [a-z]{5} [A-Z][a-z]{3}$')));
      expect(lines[4], matches(RegExp(r'^  "2": [a-z] [a-z]{5} [a-z]{5}$')));
      expect(lines[5], '  three:');
      expect(lines[6], matches(RegExp(r'^    nested: [a-z]{4} [a-z]{4}$')));
      expect(lines[7], 'status: open', reason: 'the mapping ends with its indentation');
      expect(out, isNot(contains('Jane')));
      expect(checkYamlStructure(text, out, _ids), isEmpty);
    });

    test('AIOMSCRUB-Y-6: the structure check names a changed tree', () {
      final problems = checkYamlStructure('a: 1\nb: [x]\n', 'a: "1"\nb: [x, y]\n', Identities());
      expect(problems.first, '/a: int became String');
      expect(problems.last, startsWith('/b: a list of 1 became'));
      expect(checkYamlStructure('a: 1\n', 'a: [', Identities()).single, startsWith('the scrubbed file does not parse'));
    });
  });

  group('json', () {
    test('AIOMSCRUB-J-1: free-text strings get the same shape, others their identities replaced; layout kept', () {
      const text = '{\n  "text": "Hello Jane",\n  "host": "station",\n  "n": 3\n}\n';
      final out = scrubJson(text, _free, _ids);
      expect(
        out,
        matches(RegExp(r'^\{\n  "text": "[A-Z][a-z]{4} [A-Z][a-z]{3}",\n  "host": "host1",\n  "n": 3\n\}\n$')),
      );
    });

    test('AIOMSCRUB-J-2: a key of freeTextMappings has every string below it scrubbed', () {
      const text = '{"slots": {"1": "Hello Jane", "n": 3, "more": ["Second draft"]}, "host": "station"}';
      final out = scrubJson(text, _free, _ids, freeTextMappings: {'slots'});
      expect(out, isNot(contains('Jane')));
      expect(out, isNot(contains('Second draft')));
      expect(out, contains('"n":3'));
      expect(out, contains('"host":"host1"'));
    });
  });
}
