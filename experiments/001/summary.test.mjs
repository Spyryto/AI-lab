import { test } from 'node:test';
import assert from 'node:assert/strict';
import { summarize } from './summary.mjs';

test('empty input and unknown event types', () => {
  assert.deepEqual(summarize([]), []);
  assert.deepEqual(summarize([{ id: 'a', type: 'toString' }]), []);
});

test('maps each recognized type', () => {
  assert.deepEqual(summarize([
    { id: 'a', type: 'start' },
    { id: 'b', type: 'success' },
    { id: 'c', type: 'failure' },
  ]), [
    { id: 'a', status: 'running' },
    { id: 'b', status: 'succeeded' },
    { id: 'c', status: 'failed' },
  ]);
});

test('last recognized event wins; first recognized occurrence sets order', () => {
  assert.deepEqual(summarize([
    { id: 'b', type: 'unknown' },
    { id: 'a', type: 'start' },
    { id: 'b', type: 'failure' },
    { id: 'a', type: 'success' },
    { id: 'b', type: 'unknown' },
  ]), [
    { id: 'a', status: 'succeeded' },
    { id: 'b', status: 'failed' },
  ]);
});

test('IDs are arbitrary nonempty strings; input is unchanged', () => {
  const events = Object.freeze([
    Object.freeze({ id: '__proto__', type: 'start' }),
    Object.freeze({ id: '10', type: 'failure' }),
    Object.freeze({ id: '2', type: 'success' }),
  ]);
  assert.deepEqual(summarize(events), [
    { id: '__proto__', status: 'running' },
    { id: '10', status: 'failed' },
    { id: '2', status: 'succeeded' },
  ]);
});
