// No Apple credentials, network or signing tools needed.
import {strict as assert} from 'node:assert';
import {test} from 'node:test';
import {checkNumber} from './testflight.mjs';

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
