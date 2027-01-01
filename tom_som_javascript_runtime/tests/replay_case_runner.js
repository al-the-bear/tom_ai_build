#!/usr/bin/env node
'use strict';

/**
 * The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-REP): `replay`, `oweReplay` and `owedReplayStates`. The case file
 * `tom_som_conformance/corpus/replay_cases.json` (over the release tier's
 * model and documents: `release.meta.json`,
 * `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`)
 * is built by the Dart reference
 * (`tom_som_dart_runtime/test/replay_case_runner.dart`) and replayed here as
 * it replays it.
 *
 * A document of a case is `{name, file, edits}` as the release-folder tier
 * reads it (ops formField, embedded, raw, changes, clear, addItem); a `null`
 * file is an empty document. Case kinds:
 *
 * - `replay`: items (document), onto `{prm, documents}`, request `{version,
 *   line?, select?}`, releases [document] — expect `refused` (`{source, code,
 *   concerns, message}`, source `replay` or `folder`) or null, `result`
 *   (SpecReplayResult.toJson) or null, `prm` (YAML) or null;
 * - `owe`: release (document), items (document), date — expect as `replay`,
 *   `result` SpecOweReplayResult.toJson;
 * - `states`: release (document), product [document] — expect `states`
 *   (SpecOwedReplayState.toJson each).
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code has a case, one case answers `alreadyOwed`,
 * and the `states` cases hold a settled and an open debt; the log is compared
 * with the committed `golden/replay/javascript.log` and byte for byte with
 * `dart.log`. `UPDATE_REPLAY=1` (or `UPDATE_CORPUS=1`) rewrites
 * `javascript.log` from the outcomes.
 *
 * Run alone with `node tests/replay_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runReplayTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  SpecReleaseFolderBase,
  SpecReleaseFolderRefusal,
  SpecReplayRefusal,
  SpecReplayRefusalCode,
  oweReplay,
  owedReplayStates,
  replay,
  setEmbedded,
  yamlEncode,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');
const { ReleaseCaseContext } = require('./release_case_runner');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'replay');

/** The log format version. */
const _LOG_FORMAT = 1;

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m, key) {
  return _get(m, key);
}

function _optStr(m, key) {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

function _list(v) {
  return Array.isArray(v) ? v : [];
}

/** The document `d` (`{name, file, edits}`) of a case, read and edited; a `null` file is an empty document. */
function _load(ctx, d) {
  const file = _optStr(d, 'file');
  const doc = file === null ? new SpecDocument() : ctx.load(file);
  for (const e of _list(_get(d, 'edits'))) {
    const p = _str(e, 'path');
    switch (_str(e, 'op')) {
      case 'formField':
        doc.setFormField(p, _str(e, 'field'), _str(e, 'value'));
        break;
      case 'embedded':
        setEmbedded(doc, p, _get(e, 'value'), { model: ctx.model });
        break;
      case 'raw': {
        const binding = doc.embeddedBinding;
        doc.embeddedBinding = null;
        doc.setContent(p, _str(e, 'value'));
        doc.embeddedBinding = binding;
        break;
      }
      case 'changes':
        doc.setChanges(
          p,
          _get(e, 'value').map((x) => String(x)),
        );
        break;
      case 'clear':
        doc.removeValuesUnder(p);
        break;
      case 'addItem':
        doc.addListItem(p, _str(e, 'sectionId'));
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  return doc;
}

function _yaml(ctx, doc) {
  const root = ctx.model.roots.find((r) => doc.hasValuesUnder(r.sectionId));
  if (root === undefined) throw new Error('a document without a root');
  return yamlEncode(doc, ctx.tree(root.type));
}

function _read(ctx, d) {
  const r = SpecRelease.read(new SpecDocumentSet(ctx.model, [[_str(d, 'name'), _load(ctx, d)]]));
  if (r === null) throw new Error('a release without a PRM');
  return r;
}

function _refused(r, source) {
  return new Map([
    [
      'refused',
      new Map([
        ['source', source],
        ['code', r.code],
        ['concerns', r.concerns],
        ['message', r.message],
      ]),
    ],
    ['result', null],
    ['prm', null],
  ]);
}

/** The outcome of case `c`, as its `expect`. */
function runReplayCase(c, ctx) {
  switch (_str(c, 'kind')) {
    case 'replay': {
      const request = _get(c, 'request');
      const o = _get(c, 'onto');
      const select = _get(request, 'select');
      try {
        const r = replay(ctx.model, {
          items: _load(ctx, _get(c, 'items')),
          onto: new SpecReleaseFolderBase({
            documents: new Map(_list(_get(o, 'documents')).map((d) => [_str(d, 'name'), _load(ctx, d)])),
            prmName: _str(_get(o, 'prm'), 'name'),
            prm: _load(ctx, _get(o, 'prm')),
          }),
          version: _str(request, 'version'),
          line: _optStr(request, 'line'),
          select: Array.isArray(select) ? select.map((x) => String(x)) : null,
          releases: _list(_get(c, 'releases')).map((d) => _read(ctx, d)),
        });
        return new Map([
          ['refused', null],
          ['result', r.toJson()],
          ['prm', _yaml(ctx, r.folder.prm)],
        ]);
      } catch (e) {
        if (e instanceof SpecReplayRefusal) return _refused(e.toJson(), 'replay');
        if (e instanceof SpecReleaseFolderRefusal) return _refused(e.toJson(), 'folder');
        throw e;
      }
    }
    case 'owe':
      try {
        const r = oweReplay(ctx.model, {
          release: _load(ctx, _get(c, 'release')),
          items: _load(ctx, _get(c, 'items')),
          date: _optStr(c, 'date'),
        });
        return new Map([
          ['refused', null],
          ['result', r.toJson()],
          ['prm', _yaml(ctx, r.prm)],
        ]);
      } catch (e) {
        if (e instanceof SpecReplayRefusal) return _refused(e.toJson(), 'replay');
        throw e;
      }
    case 'states':
      return new Map([
        [
          'states',
          owedReplayStates(
            _read(ctx, _get(c, 'release')),
            _list(_get(c, 'product')).map((d) => _read(ctx, d)),
          ).map((s) => s.toJson()),
        ],
      ]);
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

function _esc(s) {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v) {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

/**
 * The log of every case, as `replayLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
function replayLog(cases, expects) {
  const b = [];
  const w = (line) => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM replays — corpus/replay_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    const kind = _str(c, 'kind');
    w(`CASE\t${i}\t${kind}\t${_str(c, 'name')}`);
    if (kind === 'states') {
      for (const s of _list(_get(e, 'states'))) {
        const by = _list(_get(s, 'settledBy'));
        w(
          `STATE\t${_opt(_get(_get(s, 'owed'), 'version'))}\t${String(_get(s, 'settled'))}\t` +
            `${by.length === 0 ? '-' : _esc(by.join(','))}`,
        );
      }
      continue;
    }
    const r = _get(e, 'refused');
    if (r instanceof Map) {
      w(
        `REFUSED\t${String(r.get('source'))}\t${String(r.get('code'))}\t${_opt(r.get('concerns'))}\t` +
          `${_opt(r.get('message'))}`,
      );
      continue;
    }
    w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
    w(`PRM\t${_esc(String(_get(e, 'prm')))}`);
  }
  return b.join('');
}

function _firstDiff(actual, expected) {
  const a = actual.split('\n');
  const e = expected.split('\n');
  for (let i = 0; i < Math.max(a.length, e.length); i++) {
    if (a[i] !== e[i]) {
      return `first diff at line ${i + 1}: got ${JSON.stringify(a[i] ?? '<EOF>')} want ${JSON.stringify(e[i] ?? '<EOF>')}`;
    }
  }
  return '';
}

/**
 * Replays `replay_cases.json`: each case against its `expect`, the refusal
 * codes, `alreadyOwed` and both settlement states covered, and the log
 * against `javascript.log` (rewritten with `UPDATE_REPLAY=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
function runReplayTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'replay_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases');
  const expects = [];
  for (const c of cases) {
    const name = `replay.${_str(c, 'name')}`;
    let got;
    try {
      got = jsonText(runReplayCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    // The outcome as the corpus would hold it: every object a `Map`, in order.
    expects.push(parseOrderedJson(got));
  }

  // Every refusal code has a case; alreadyOwed and settlement too.
  const codes = new Set();
  let alreadyOwed = false;
  const settled = new Set();
  for (const c of cases) {
    const e = _get(c, 'expect');
    const r = _get(e, 'refused');
    if (r instanceof Map && r.get('source') === 'replay') codes.add(String(r.get('code')));
    if (_get(_get(e, 'result'), 'alreadyOwed') === true) alreadyOwed = true;
    if (_str(c, 'kind') === 'states') {
      for (const s of _list(_get(e, 'states'))) settled.add(String(_get(s, 'settled')));
    }
  }
  const missing = Object.values(SpecReplayRefusalCode).filter((x) => !codes.has(x));
  check('replay.every refusal code has a case', missing.length === 0, `missing ${missing.join(', ')}`);
  check('replay.an alreadyOwed case', alreadyOwed, 'no case answers alreadyOwed');
  check(
    'replay.a settled and an open owed replay',
    settled.has('true') && settled.has('false') && settled.size === 2,
    `settled values ${Array.from(settled).join(', ')}`,
  );

  const log = replayLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'javascript.log');
  if (process.env.UPDATE_REPLAY === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'replay.log == golden/replay/javascript.log',
    own === log,
    own === null ? 'javascript.log is missing (UPDATE_REPLAY=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('replay.log == golden/replay/dart.log', log === dart, _firstDiff(log, dart));
}

function main() {
  let passed = 0;
  const failed = [];
  runReplayTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} replay checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  runReplayCase,
  replayLog,
  runReplayTier,
};
