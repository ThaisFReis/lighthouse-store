// T-040: the keeper's season plan (no network). Usage: node test-season.mjs
import assert from 'node:assert/strict';
import { WINDOW_DAYS, DAYS, planKeeper, nextSeasonStart, keepGoing } from './season.mjs';

assert.equal(WINDOW_DAYS, 30);
assert.equal(DAYS, 7);
const conf = { start: 10000, dayLen: 100, days: 7 };
const none = { revealed: new Set(), rolled: new Set() };
const all7 = new Set([1, 2, 3, 4, 5, 6, 7]);

// before the opening: nothing to do, wake at the start
let p = planKeeper(conf, 9990, none);
assert.deepEqual(p.reveal, []);
assert.deepEqual(p.roll, []);
assert.equal(p.newSeason, false);
assert.equal(p.sleep, 10 + 2);

// at the opening all seven days are revealed at once, not day by day; day 1 rate is due
p = planKeeper(conf, 10000, none);
assert.deepEqual(p.reveal, [1, 2, 3, 4, 5, 6, 7]);
assert.deepEqual(p.roll, [1]);
assert.equal(p.newSeason, false);

// days already revealed are skipped
p = planKeeper(conf, 10050, { revealed: new Set([1, 2, 3]), rolled: new Set([1]) });
assert.deepEqual(p.reveal, [4, 5, 6, 7]);
assert.deepEqual(p.roll, []);

// once everything is done the keeper sleeps until the next rate day, never past it
p = planKeeper(conf, 10050, { revealed: all7, rolled: new Set([1]) });
assert.deepEqual(p.reveal, []);
assert.equal(p.sleep, 50 + 2);

// the story days do not end the season: day 8 still needs a rate and no new season yet
p = planKeeper(conf, 10000 + 100 * 7, { revealed: all7, rolled: new Set([1, 2, 3, 4, 5, 6, 7]) });
assert.deepEqual(p.roll, [8]);
assert.equal(p.newSeason, false);

// the last rate day: sleep until the window closes
const lastDay = 10000 + 100 * 29;
p = planKeeper(conf, lastDay + 10, { revealed: all7, rolled: new Set(Array.from({ length: 30 }, (_, i) => i + 1)) });
assert.deepEqual(p.roll, []);
assert.equal(p.newSeason, false);
assert.equal(p.sleep, 90 + 2);

// the window closes at start + 30 * dayLen: then a new season is due
const end = 10000 + 100 * 30;
p = planKeeper(conf, end - 1, { revealed: all7, rolled: new Set(Array.from({ length: 30 }, (_, i) => i + 1)) });
assert.equal(p.newSeason, false);
p = planKeeper(conf, end, { revealed: all7, rolled: new Set(Array.from({ length: 30 }, (_, i) => i + 1)) });
assert.equal(p.newSeason, true);

// a long sleep is capped so the loop checks again within the hour
p = planKeeper({ start: 0, dayLen: 86400, days: 7 }, 1, { revealed: all7, rolled: new Set([1]) });
assert.equal(p.sleep, 3600);

// the next season starts `gap` seconds after the call
assert.equal(nextSeasonStart(5000, 90), 5090);
// T-093: an RPC error does not stop the keeper; it waits and tries again. With --once it does.
let calls = 0;
const waits = [];
await keepGoing(async () => { calls++; if (calls < 3) throw new Error('preflight queue full'); return 'stop'; },
  { sleep: async (ms) => waits.push(ms), log: () => {} });
assert.equal(calls, 3);
assert.deepEqual(waits, [30000, 30000]);
await assert.rejects(keepGoing(async () => { throw new Error('x'); }, { sleep: async () => {}, log: () => {}, once: true }));
console.log('season plan ok');
