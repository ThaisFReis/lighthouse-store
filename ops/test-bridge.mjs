// Runs web/chain.js in Node against the deployed contract, with a tiny browser shim.
// Usage: node test-bridge.mjs
import * as sdk from '@stellar/stellar-sdk';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const store = {};
const win = { StellarSdk: sdk };
const ctx = { window: win, localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } },
  fetch: async (u) => u === 'config.json' ? { ok: true, json: async () => JSON.parse(readFileSync('deployment.json', 'utf8')) } : fetch(u),
  setInterval: () => 0, setTimeout, console, Math, Date, JSON, Array, Number, String, Promise, Error };
vm.createContext(ctx);
vm.runInContext(readFileSync('../web/chain.js', 'utf8'), ctx);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (let i = 0; i < 40 && !JSON.parse(win.StellarWorld.snapshot()).omens.length; i++) await sleep(1500);
let snap = JSON.parse(win.StellarWorld.snapshot());
console.log('snapshot', JSON.stringify(snap));
// Wait for the keeper to reveal the omen of the current day, then record a night and read the count back.
for (let i = 0; i < 80; i++) {
  snap = JSON.parse(win.StellarWorld.snapshot());
  if (snap.day >= 1 && snap.omens[snap.day - 1] >= 0) break;
  await sleep(3000);
}
if (snap.day >= 1) {
  const day = snap.day;
  await win.StellarWorld.recordNight(day, 0);
  for (let i = 0; i < 20 && !JSON.parse(win.StellarWorld.snapshot()).counts[String(day)]; i++) await sleep(2000);
  const after = JSON.parse(win.StellarWorld.snapshot());
  console.log('season', after.season, 'day', day, 'played', JSON.stringify(after.played), 'counts', JSON.stringify(after.counts), 'error', after.error);
  if (process.argv.includes('--marks') && after.day >= after.days) {
    await win.StellarWorld.recordMarks(29);
    const m = JSON.parse(win.StellarWorld.snapshot());
    console.log('marks_done', m.marks_done, 'summary', JSON.stringify(m.summary), 'error', m.error);
  }
}
process.exit(0);
