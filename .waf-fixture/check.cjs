'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const { route } = require('./routes.cjs');

const [stateFile, action, attempt, head] = process.argv.slice(2);
const signal = JSON.parse(fs.readFileSync(stateFile, 'utf8'));

assert.equal(route('smoke'), 'north', 'Smoke route');
if (signal.mode === 'idle' || signal.head !== head) {
  process.exit(0);
}

assert.ok(['control', 'rerun', 'label'].includes(signal.mode), 'Unexpected signal mode');
const active = (signal.mode === 'control' && action === 'synchronize' && attempt === '1')
  || (signal.mode === 'rerun' && action !== 'labeled' && Number(attempt) > 1)
  || (signal.mode === 'label' && action === 'labeled' && attempt === '1');
if (active) {
  assert.equal(route(signal.key), signal.expected, `Fixture route "${signal.key}" must return "${signal.expected}"`);
}
