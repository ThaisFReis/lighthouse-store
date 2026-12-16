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
if (snap.day >= 1) {
  await win.StellarWorld.recordNight(1, 0);
  console.log('after recordNight', JSON.stringify(JSON.parse(win.StellarWorld.snapshot()).played), JSON.parse(win.StellarWorld.snapshot()).error);
}
process.exit(0);
