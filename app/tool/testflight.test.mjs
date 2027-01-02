// No Apple credentials, network or signing tools needed.
import {strict as assert} from 'node:assert';
import {spawnSync} from 'node:child_process';
import {copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {test} from 'node:test';
import {checkNumber, publishNotes, readNotes} from './testflight.mjs';

const start = Date.parse('2026-12-31T18:10:53Z');
const window = {start, end: start + 22000};
const receipt = {createdDate: new Date(start + 4000).toISOString(), uploadedDate: null,
  platform: 'IOS', cfBundleShortVersionString: '0.1.0'};
const reserved = {next: 4, stage: 'AWAITING_UPLOAD', receipt};

test('select only the next unused build, including pending uploads', () => {
  checkNumber('3', {next: 3});
  assert.throws(() => checkNumber('3', {next: 4, found: {}}));
  assert.throws(() => checkNumber('3', reserved));
  assert.throws(() => checkNumber('4', {next: 3}));
});

test('before upload accept a fresh empty reservation from this local export', () => {
  checkNumber('3', reserved, window);
  checkNumber('3', {next: 3}, window);
  for (const change of [{found: {}}, {stage: 'PROCESSING'}, {next: 5},
    {receipt: {...receipt, createdDate: new Date(start - 5000).toISOString()}},
    {receipt: {...receipt, uploadedDate: receipt.createdDate}},
    {receipt: {...receipt, platform: 'MAC_OS'}},
    {receipt: {...receipt, cfBundleShortVersionString: '1.0.0'}}]) {
    assert.throws(() => checkNumber('3', {...reserved, ...change}, window));
  }
});

const notes = 'The globe shows rain.\n\nPlease test\n- Find a storm.\n- Zoom in.';

test('upload refuses missing, empty, oversized and incomplete notes before credentials', t => {
  // Run an isolated copy with no Apple environment or project checkout.
  const cache = new URL('../.cache/', import.meta.url);
  mkdirSync(cache, {recursive: true});
  const root = mkdtempSync(new URL('notes-test-', cache));
  t.after(() => rmSync(root, {recursive: true}));
  mkdirSync(join(root, 'tool'));
  mkdirSync(join(root, 'docs/release-notes'), {recursive: true});
  copyFileSync(new URL('testflight.mjs', import.meta.url), join(root, 'tool/testflight.mjs'));
  const file = join(root, 'docs/release-notes/77.md');
  writeFileSync(join(root, 'docs/release-notes/76.md'), notes);
  for (const [value, message] of [
    [undefined, /Missing docs\/release-notes\/77\.md/],
    ['  \n', /1–4000/], ['x'.repeat(4001), /1–4000/],
    ['Changes only', /Please test/], ['New map\nPlease test\n- Zoom.', /2–4/],
    [notes + '\n- Pan.\n- Close.\n- Return.', /2–4/],
  ]) {
    if (value !== undefined) writeFileSync(file, value);
    const r = spawnSync(process.execPath, ['tool/testflight.mjs', '--upload', '77'],
      {cwd: root, env: {}, encoding: 'utf8'});
    assert.equal(r.status, 1);
    assert.match(r.stderr, message);
  }
  writeFileSync(file, notes.replaceAll('\n', '\r\n') + '\r\n');
  assert.equal(readNotes('77', root), notes);
});

const row = (whatsNew, locale = 'en-US') => ({type: 'betaBuildLocalizations',
  id: locale + '-row', attributes: {locale, whatsNew}});

test('create en-US for the selected build, leaving other locales intact, then read it back', async () => {
  const calls = [];
  await publishNotes(async (method, path, options) => {
    calls.push([method, path]);
    if (method === 'GET') return calls.length === 1 ? [row('Autre', 'fr-FR')] : [row(notes)];
    assert.deepEqual(options.data, {type: 'betaBuildLocalizations',
      attributes: {locale: 'en-US', whatsNew: notes},
      relationships: {build: {data: {type: 'builds', id: 'chosen'}}}});
  }, 'chosen', notes);
  const get = ['GET', 'builds/chosen/betaBuildLocalizations'];
  assert.deepEqual(calls, [get, ['POST', 'betaBuildLocalizations'], get]);
});

test('patch only the English text once, even when the first read-back is stale', async () => {
  const calls = [];
  await publishNotes(async (method, path, options) => {
    calls.push(method);
    if (method === 'GET') return [row('Other', 'fr-FR'), row(calls.length < 4 ? 'Old' : notes)];
    assert.equal(path, 'betaBuildLocalizations/en-US-row');
    assert.deepEqual(options.data, {type: 'betaBuildLocalizations', id: 'en-US-row',
      attributes: {whatsNew: notes}});
  }, 'chosen', notes, async () => {});
  assert.deepEqual(calls, ['GET', 'PATCH', 'GET', 'GET']);
});

test('exact matches skip writes, mismatched verification stops the release', async () => {
  await publishNotes(async method => {
    assert.equal(method, 'GET');
    return [row(notes)];
  }, 'chosen', notes);
  let writes = 0;
  await assert.rejects(publishNotes(async method => {
    if (method === 'GET') return [row(notes + ' ')];
    writes++;
    return row(notes); // A successful write response alone is insufficient.
  }, 'chosen', notes, async () => {}), /read-back differs/);
  assert.equal(writes, 1);
  await assert.rejects(publishNotes(async () => [row('One'), row('Two')], 'chosen', notes),
    /More than one/);
});
