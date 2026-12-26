// The quay market bridge (T-068) against the deployed `market` contract on testnet.
//   node test-market.mjs          read-only: the book can be read and the bridge reports it (runs in the gate)
//   node test-market.mjs --live   two guests trade through the contract: post, accept, cancel, refusals (sends transactions)
import * as sdk from '@stellar/stellar-sdk';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const live = process.argv.includes('--live');
const webCfg = JSON.parse(readFileSync('../web/config.json', 'utf8'));
const cfg = { ...JSON.parse(readFileSync('deployment.json', 'utf8')), market: webCfg.market };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let fails = 0;
const check = (c, m) => { if (!c) { fails++; console.error('FAIL: ' + m); } else console.log('ok: ' + m); };

// One page: its own localStorage, so its own guest key.
function page() {
  const store = {};
  const win = { StellarSdk: sdk, location: { href: 'http://localhost:8765/index.html' } };
  const ctx = { window: win, URL, localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } },
    fetch: async (u) => u === 'config.json' ? { ok: true, json: async () => cfg } : fetch(u),
    setInterval, setTimeout, console, Math, Date, JSON, Array, Number, String, Promise, Error, Object, BigInt, Set };
  vm.createContext(ctx);
  vm.runInContext(readFileSync('../web/chain.js', 'utf8'), ctx);
  const api = win.StellarWorld;
  const snap = () => JSON.parse(api.snapshot());
  return { api, snap };
}
async function until(f, what, tries = 60) {
  for (let i = 0; i < tries; i++) { const v = f(); if (v) return v; await sleep(1500); }
  check(false, 'timed out: ' + what);
  return null;
}

const a = page();
await until(() => a.snap().omens.length, 'the world snapshot');
let m = a.snap().market;
check(m.enabled === true && m.id === webCfg.market, 'the bridge knows the market contract from config.json and names it');
await until(() => a.snap().market.ledger > 0, 'the market was read');
m = a.snap().market;
check(Array.isArray(m.book) && m.error === '', 'the open book is readable (' + m.book.length + ' open offers)');
check(m.book.every((o) => typeof o.id === 'string' && Number.isInteger(o.unit) && o.taker === '' && o.status === 0), 'every open offer is plain data with a string id');

if (!live) {
  console.log(fails ? 'FAILED' : 'market bridge (read-only): all ok');
  process.exit(fails ? 1 : 0);
}

const b = page();
await until(() => b.snap().market.ledger > 0, 'the second page');
const A = a.snap().player, B = b.snap().player;
check(A !== B, 'two guests, two addresses');

// A offers 2 breads at 3 coins; B takes it
await a.api.marketPost('p1', 0, 0, 2, 3);
let r = (await until(() => a.snap().market.results.p1 && !a.snap().market.results.p1.pending && a.snap().market.results.p1, 'post result'));
check(r && r.ok && /^\d+$/.test(r.id), 'a post returns the offer number (' + (r && r.id) + ')');
const id = r.id;
a.api.marketWatch(id);
await until(() => b.snap().market.book.some((o) => o.id === id), 'the offer in the other page\'s book');
const seen = b.snap().market.book.find((o) => o.id === id);
check(seen && seen.poster === A && seen.side === 0 && seen.good === 0 && seen.qty === 2 && seen.unit === 3, 'the other player sees what was offered, and who offered it');

await a.api.marketAccept('x1', id);
r = await until(() => a.snap().market.results.x1 && !a.snap().market.results.x1.pending && a.snap().market.results.x1, 'self-trade result');
check(r && r.ok === false && /#11|SelfTrade/.test(r.error), 'taking your own offer is refused (' + (r && r.error) + ')');

await b.api.marketAccept('a1', id);
r = await until(() => b.snap().market.results.a1 && !b.snap().market.results.a1.pending && b.snap().market.results.a1, 'accept result');
check(r && r.ok === true, 'the other player takes the offer');
let w = await until(() => a.snap().market.watched[id] && a.snap().market.watched[id].status === 1 && a.snap().market.watched[id], 'filled state seen by the poster');
check(w && w.taker === B, 'the poster sees it filled, and by whom');
check(!a.snap().market.book.some((o) => o.id === id), 'a filled offer leaves the open book');

await b.api.marketAccept('a2', id);
r = await until(() => b.snap().market.results.a2 && !b.snap().market.results.a2.pending && b.snap().market.results.a2, 'second accept');
check(r && r.ok === false && /#8|NotOpen/.test(r.error), 'a filled offer cannot be taken twice (' + (r && r.error) + ')');

// A wants 1 rope at 4 coins, then withdraws it
await a.api.marketPost('p2', 1, 7, 1, 4);
r = await until(() => a.snap().market.results.p2 && !a.snap().market.results.p2.pending && a.snap().market.results.p2, 'second post');
check(r && r.ok, 'an offer to buy is posted');
a.api.marketWatch(r.id);
await a.api.marketCancel('c1', r.id);
w = await until(() => a.snap().market.watched[r.id] && a.snap().market.watched[r.id].status === 2 && a.snap().market.watched[r.id], 'cancelled state');
check(!!w, 'a withdrawn offer reads as cancelled');
// a decoration (item 18, the fern): one per offer
await a.api.marketPost('d1', 0, 18, 1, 9);
r = await until(() => a.snap().market.results.d1 && !a.snap().market.results.d1.pending && a.snap().market.results.d1, 'decoration post');
check(r && r.ok, 'a decoration is offered');
a.api.marketWatch(r.id);
await b.api.marketAccept('d2', r.id);
const d = await until(() => b.snap().market.results.d2 && !b.snap().market.results.d2.pending && b.snap().market.results.d2, 'decoration accept');
check(d && d.ok === true, 'the other player takes the decoration');
await a.api.marketPost('d3', 0, 18, 2, 9);
r = await until(() => a.snap().market.results.d3 && !a.snap().market.results.d3.pending && a.snap().market.results.d3, 'two of a decoration');
check(r && r.ok === false, 'two of a decoration in one offer are refused');
await b.api.marketPost('p3', 0, 99, 1, 1);
r = await until(() => b.snap().market.results.p3 && !b.snap().market.results.p3.pending && b.snap().market.results.p3, 'bad good');
check(r && r.ok === false, 'a good outside the catalogue is refused (' + (r && r.error) + ')');
console.log(fails ? 'FAILED' : 'market bridge (live): all ok');
process.exit(fails ? 1 : 0);
