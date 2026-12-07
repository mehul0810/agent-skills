import assert from 'node:assert/strict';
import { importStableIds, safeOffsetWalk, traversePages } from './migration-regression-fixture.mjs';

const ids = Array.from({ length: 300 }, (_, index) => `record-${String(index + 1).padStart(3, '0')}`);
const live = ids.slice();
const processed = [];
const walked = safeOffsetWalk((offset, size) => live.slice(offset, offset + size), id => {
  processed.push(id);
  live.splice(live.indexOf(id), 1);
}, { windowSize: 100, maxRequests: 10, maxItems: 300 });
assert.equal(walked.complete, true);
assert.equal(processed.length, 300);
assert.equal(new Set(processed).size, 300);
assert.deepEqual(live, []);

// The legacy offset progression queries a shrinking resultset and skips its middle 100.
const legacyLive = ids.slice();
const legacyProcessed = [];
for (const offset of [0, 100, 200]) {
  const batch = legacyLive.slice(offset, offset + 100);
  for (const id of batch) {
    legacyProcessed.push(id);
    legacyLive.splice(legacyLive.indexOf(id), 1);
  }
}
assert.equal(legacyProcessed.length, 200);
assert.equal(legacyLive.length, 100);
assert.equal(legacyLive[0], 'record-101');

let failOnce = true;
const calls = new Map();
const write = async id => {
  calls.set(id, (calls.get(id) ?? 0) + 1);
  if (id === 'b' && failOnce) { failOnce = false; throw new Error('temporary'); }
};
let ledger = {};
const first = await importStableIds(['a', 'b', 'c'], write, ledger);
assert.equal(first.complete, false);
assert.equal(ledger.b, 'failed');
ledger = JSON.parse(JSON.stringify(ledger));
const resumed = await importStableIds(['a', 'b', 'c'], write, ledger);
assert.equal(resumed.complete, true);
assert.equal(calls.get('a'), 1);
assert.equal(calls.get('b'), 2);
assert.equal(calls.get('c'), 1);

const pages = [
  { identity: 'p1', items: [{ id: 'x' }, { id: 'y' }], next: 'late-page' },
  { identity: 'p2', items: [{ id: 'y' }, { id: 'z' }], next: null },
];
const result = traversePages(cursor => cursor == null ? pages[0] : pages[1], { maxRequests: 5, maxItems: 10 });
assert.equal(result.complete, true);
assert.deepEqual(result.items.map(item => item.id), ['x', 'y', 'z']);

const clamped = traversePages(() => ({ identity: 'terminal', items: [{ id: 'last' }], next: 'out-of-range' }), { maxRequests: 10, maxItems: 10 });
assert.equal(clamped.complete, false);
assert.equal(clamped.stoppedBy, 'repeated-page');
const budget = traversePages(cursor => ({ identity: String(cursor ?? 0), items: [{ id: String(cursor ?? 0) }], next: (cursor ?? 0) + 1 }), { maxRequests: 2, maxItems: 10 });
assert.equal(budget.complete, false);
assert.equal(budget.stoppedBy, 'request-limit');
const genuinelyEmpty = traversePages(() => ({ identity: 'empty', items: [], next: null }), { maxRequests: 2, maxItems: 10 });
assert.equal(genuinelyEmpty.complete, true);
assert.equal(genuinelyEmpty.items.length, 0);
const stuck = safeOffsetWalk(() => ['same'], () => false, { windowSize: 1, maxRequests: 20, maxItems: 20 });
assert.equal(stuck.complete, false);
assert.equal(stuck.stoppedBy, 'no-progress');
assert.ok(stuck.failed.has('same'));
const throws = safeOffsetWalk(() => ['bad'], () => { throw new Error('write failed'); }, { windowSize: 1, maxRequests: 3, maxItems: 4 });
assert.equal(throws.complete, false);
assert.equal(throws.failed.has('bad'), true);
let endlessPage = 0;
const endless = safeOffsetWalk((offset, size) => {
  const page = endlessPage++;
  return Array.from({ length: size }, (_, i) => `fresh-${page}-${i}`);
}, () => true, { windowSize: 2, maxRequests: 3, maxItems: 100 });
assert.equal(endless.complete, false);
assert.equal(endless.stoppedBy, 'request-limit');
assert.equal(endless.requests, 3);
const itemBound = safeOffsetWalk(() => ['a', 'b', 'c'], () => true, { windowSize: 3, maxRequests: 20, maxItems: 2 });
assert.equal(itemBound.complete, false);
assert.equal(itemBound.stoppedBy, 'item-limit');
assert.equal(itemBound.attempts, 2);

for (const failure of ['false', 'throw']) {
  const partial = ['pending'];
  const result = safeOffsetWalk((offset, size) => partial.slice(offset, offset + size), () => {
    partial.shift();
    if (failure === 'throw') throw new Error('write failed after changing membership');
    return false;
  }, { windowSize: 1, maxRequests: 3, maxItems: 3 });
  assert.equal(result.complete, false, `${failure} after mutation cannot pass an empty selector`);
  assert.equal(result.stoppedBy, 'unresolved-failure');
  assert.deepEqual([...result.failed], ['pending']);
}

// Connect traversal, mutation, retry and reconciliation in one in-memory case.
const connectedLive = new Set(ids);
const fetchConnectedPage = cursor => {
  const offset = cursor ?? 0;
  const remaining = [...connectedLive];
  const items = remaining.slice(offset, offset + 100).map(id => ({ id }));
  return {
    identity: `connected-${offset}`,
    items,
    next: offset + items.length < remaining.length ? offset + items.length : null,
  };
};
const connectedDiscovery = traversePages(fetchConnectedPage, { maxRequests: 4, maxItems: 300 });
const truncatedDiscovery = traversePages(fetchConnectedPage, { maxRequests: 2, maxItems: 300 });
let failedDiscovery;
try {
  traversePages(cursor => {
    if (cursor === 100) throw new Error('synthetic request failure');
    return fetchConnectedPage(cursor);
  }, { maxRequests: 4, maxItems: 300 });
} catch (error) {
  failedDiscovery = { error };
}
assert.equal(connectedDiscovery.stoppedBy, 'terminal');
assert.equal(connectedDiscovery.requests, 3);
assert.deepEqual(connectedDiscovery.items.map(item => item.id), ids);
assert.equal(truncatedDiscovery.stoppedBy, 'request-limit');
assert.equal(truncatedDiscovery.items.length, 200);
assert.match(failedDiscovery?.error?.message ?? '', /synthetic request failure/);

const connectedDestination = new Set();
const connectedAttempts = new Map();
const connectedEffects = new Map();
const connectedLedger = Object.create(null);
const failedId = ids[150];
const connectedWrite = async id => {
  const attempts = (connectedAttempts.get(id) ?? 0) + 1;
  connectedAttempts.set(id, attempts);
  if (id === failedId && attempts === 1) throw new Error('synthetic write failure');
  connectedEffects.set(id, (connectedEffects.get(id) ?? 0) + 1);
  connectedDestination.add(id);
  connectedLive.delete(id);
};
const sameIds = (actual, expected) => {
  const found = new Set(actual);
  return found.size === expected.length && expected.every(id => found.has(id));
};
const connectedComplete = (discovery, destination) => {
  if (!discovery?.complete || discovery.stoppedBy !== 'terminal') return false;
  const discoveredIds = discovery.items.map(item => item.id);
  return sameIds(discoveredIds, ids)
    && sameIds(Object.keys(connectedLedger), ids)
    && ids.every(id => connectedLedger[id] === 'done')
    && sameIds(destination, ids)
    && ids.every(id => connectedEffects.get(id) === 1);
};
const discoveredIds = connectedDiscovery.items.map(item => item.id);
for (let offset = 0; offset < discoveredIds.length; offset += 100) {
  await importStableIds(discoveredIds.slice(offset, offset + 100), connectedWrite, connectedLedger);
}
assert.equal(connectedLedger[failedId], 'failed');
assert.equal(Object.values(connectedLedger).filter(value => value === 'done').length, 299);
assert.equal(connectedDestination.size, 299);
assert.equal(connectedEffects.size, 299);
assert.equal(connectedEffects.has(failedId), false);
assert.ok([...connectedEffects.values()].every(count => count === 1));
assert.deepEqual([...connectedLive], [failedId]);
assert.equal(connectedComplete(connectedDiscovery, connectedDestination), false);

const connectedResume = await importStableIds(discoveredIds, connectedWrite, connectedLedger);
assert.equal(connectedResume.complete, true);
assert.equal(connectedComplete(connectedDiscovery, connectedDestination), true);
assert.deepEqual([...connectedDestination].sort(), [...ids].sort());
assert.equal(connectedLive.size, 0);
assert.equal(connectedAttempts.size, 300);
assert.equal(connectedEffects.size, 300);
for (const id of ids) {
  assert.equal(connectedAttempts.get(id), id === failedId ? 2 : 1);
  assert.equal(connectedEffects.get(id), 1);
}
assert.equal(connectedComplete(truncatedDiscovery, connectedDestination), false);
assert.equal(connectedComplete(failedDiscovery, connectedDestination), false);
const substitutedDestination = new Set(connectedDestination);
substitutedDestination.delete(ids[0]);
substitutedDestination.add('unexpected-record');
assert.equal(substitutedDestination.size, ids.length);
assert.equal(connectedComplete(connectedDiscovery, substitutedDestination), false);
connectedEffects.set(ids[0], 2);
assert.equal(connectedDestination.size, ids.length);
assert.equal(connectedComplete(connectedDiscovery, connectedDestination), false);
connectedEffects.set(ids[0], 1);
assert.equal(connectedComplete(connectedDiscovery, connectedDestination), true);

console.log('Content migration regression fixtures passed.');
