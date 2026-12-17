// T-037: the keeper's day-rate helpers (no network). Usage: node test-decor.mjs
import assert from 'node:assert/strict';
import { daysToRoll, isSoftRollError, rateLine } from './decor.mjs';

const conf = { start: 1000, dayLen: 100, window: 30 };
// before the season starts nothing is due
assert.deepEqual(daysToRoll(conf, 999, new Set()), []);
// day 1 begins at the start; every started day that has no rate is due, oldest first
assert.deepEqual(daysToRoll(conf, 1000, new Set()), [1]);
assert.deepEqual(daysToRoll(conf, 1250, new Set()), [1, 2, 3]);
// days that already have a rate are skipped
assert.deepEqual(daysToRoll(conf, 1250, new Set([1, 3])), [2]);
assert.deepEqual(daysToRoll(conf, 1250, new Set([1, 2, 3])), []);
// the window has 30 rate days (DEC-034), however late it is
assert.equal(daysToRoll(conf, 99999, new Set([1, 2, 3, 4])).length, 26);
assert.equal(daysToRoll(conf, 99999, new Set()).at(-1), 30);
assert.deepEqual(daysToRoll(conf, 1000 + 100 * 12, new Set(Array.from({ length: 12 }, (_, i) => i + 1))), [13]);
// the last second of a day still belongs to it
assert.deepEqual(daysToRoll(conf, 1099, new Set()), [1]);
assert.deepEqual(daysToRoll(conf, 1100, new Set()), [1, 2]);

// contract errors that mean "try again later" are soft; others are real failures
assert.equal(isSoftRollError('roll_rate: HostError: Error(Contract, #17)'), true);   // NoOracle
assert.equal(isSoftRollError('roll_rate: HostError: Error(Contract, #18)'), true);   // NoRate
assert.equal(isSoftRollError('roll_rate: HostError: Error(Contract, #6)'), true);    // DayNotStarted (clock trails)
assert.equal(isSoftRollError('roll_rate: HostError: Error(Contract, #3)'), false);   // BadDay
assert.equal(isSoftRollError('roll_rate: network down'), false);

// the log line shows the rate as USD per XLM and its move against the reference
assert.equal(rateLine(1, 10000000000000n, 10000000000000n), 'day 1 rate 0.1000 USD/XLM (1.0000x the reference)');
assert.equal(rateLine(2, 11500000000000n, 10000000000000n), 'day 2 rate 0.1150 USD/XLM (1.1500x the reference)');
console.log('decor helpers ok');
