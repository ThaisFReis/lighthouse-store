// web/chain.js against a stand-in network (no real RPC): writes are queued and never dropped, a write is only
// called failed when it can no longer be applied, and a refresh does not re-read what cannot change (T-093).
// Usage: node test-bridge-writes.mjs
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync(new URL('../web/chain.js', import.meta.url), 'utf8');
let fails = 0;
const check = (c, m) => { if (!c) { fails++; console.error('FAIL: ' + m); } else console.log('ok: ' + m); };
const tick = () => new Promise((r) => setImmediate(r));
const until = async (cond) => { for (let i = 0; i < 4000 && !cond(); i++) await tick(); return cond(); };

function world() {
  const w = {
    nights: {}, decor: 0, marks: null, days: 7, reads: [], sent: [], txs: {}, closeTime: Math.floor(Date.now() / 1000), failNight: 0,
    friendbotDown: false, funded: false, sendMode: 'ok', offerId: 7, save: undefined, oldContract: false,
  };
  const contractError = (n) => ({ error: `HostError: Error(Contract, #${n})` });
  // what the contract would answer to a write; returns {error} when it would refuse
  w.apply = (op, dry) => {
    const a = op.args;
    if (op.method === 'play_night') {
      const [, day, choice] = a;
      if (w.nights[day] !== undefined) return contractError(9);
      if (day !== Object.keys(w.nights).length + 1) return contractError(10);
      if (!dry) w.nights[day] = choice;
    } else if (op.method === 'record_marks') {
      if (Object.keys(w.nights).length < w.days) return contractError(12);
      if (w.marks !== null) return contractError(14);
      if (!dry) w.marks = a[1];
    } else if (op.method === 'put_save') {
      if (!dry) w.save = { at: w.closeTime, data: a[1] };
      return { value: w.closeTime };
    } else if (op.method === 'post') return { value: w.offerId };
    return {};
  };
  w.read = (method, a) => {
    w.reads.push(method);
    if (method === 'config') return { season: 1, days: w.days, start: 1, day_len: 1e12 };
    if (method === 'current_day') return 1;
    if (method === 'omen_of') return 2;
    if (method === 'commitment') return new Uint8Array([1, 2]);
    if (method === 'night_choice') return w.nights[a[2]];
    if (method === 'choice_count') return 1;
    if (method === 'marks_of') return w.marks === null ? undefined : w.marks;
    if (method === 'marks_summary') return { players: 1, reserve_3: 0, reserve_5: 0, vault: 0, scam: 0 };
    if (method === 'rate_ref') return 100;
    if (method === 'rate_of') return 101;
    if (method === 'decor_of') return w.decor;
    if (method === 'book') return [];
    if (method === 'get_save') return a[0] === 'GGUEST' ? undefined : w.save;
    return undefined;
  };
  return w;
}

function page(w, store, account) {
  let interval = null;
  class Server {
    async simulateTransaction(tx) {
      if (w.hold && tx.op.method === w.holdAt) await w.hold;
      if (w.oldContract && tx.op.method === 'get_save') return { error: 'HostError: Error(WasmVm, MissingValue)' };
      return { result: { retval: w.read(tx.op.method, tx.op.args) } };
    }
    async getAccount() { if (!w.funded) throw new Error('account not found'); return {}; }
    async getLatestLedger() { return { sequence: 100 }; }
    async prepareTransaction(tx) {
      if (tx.op.method === 'play_night' && tx.op.args[1] === w.failNight) throw new Error('network');
      const r = w.apply(tx.op, true);
      if (r.error) throw new Error(r.error);
      return tx;
    }
    async sendTransaction(tx) {
      w.sent.push(tx.op.method);
      w.txs[Buffer.from(tx.hash()).toString('hex')] = { tx, mode: w.sendMode };
      if (w.sendMode === 'drop-answer') throw new Error('network');
      return { status: 'PENDING', hash: tx.hash() };
    }
    async getTransaction(hash) {
      // as the real RPC does: anything but 64 hex digits is refused, for ever (T-098)
      if (!/^[0-9a-f]{64}$/.test(hash)) throw new Error('unexpected hash length (' + hash.length + ')');
      const t = w.txs[hash];
      if (w.sendMode === 'offline') throw new Error('network');
      if (!t || w.sendMode === 'slow') return { status: 'NOT_FOUND', latestLedgerCloseTime: w.closeTime };
      if (!t.done) t.done = w.apply(t.tx.op, false);
      if (t.done.error) return { status: 'FAILED', latestLedgerCloseTime: w.closeTime };
      return { status: 'SUCCESS', returnValue: t.done.value, latestLedgerCloseTime: w.closeTime };
    }
  }
  let n = 0;
  class TransactionBuilder {
    constructor() { this.op = null; }
    addOperation(op) { this.op = op; return this; }
    setTimeout() { return this; }
    build() {
      // a plain Uint8Array, as the bundled SDK returns it: its toString ignores the 'hex' argument
      const hash = new Uint8Array(32).map(() => Math.floor(Math.random() * 256));
      const built = { op: this.op, timeBounds: { maxTime: String(w.closeTime + 60) }, sign() {}, hash: () => hash };
      built.toXDR = () => built;
      return built;
    }
  }
  const sdk = {
    rpc: { Server, Api: { isSimulationError: (sim) => !!sim.error } },
    Contract: class { call(method, ...args) { return { method, args }; } },
    Keypair: { random: () => ({ secret: () => 'S', publicKey: () => 'GGUEST' }), fromSecret: () => ({ secret: () => 'S', publicKey: () => 'GGUEST' }) },
    Account: class {}, TransactionBuilder,
    Address: class { constructor(a) { this.a = a; } toScVal() { return this.a; } },
    nativeToScVal: (v) => (typeof v === 'bigint' ? Number(v) : v), scValToNative: (v) => v,
  };
  const cfg = { rpc: 'x', passphrase: 'p', contract: 'CWORLD', market: 'CMARKET' };
  class PollarClient {
    onConfirmationRequest(cb) { this.confirm = cb; }
    onAuthStateChange(cb) { w.auth = cb; }
    getAuthState() { return { step: w.loggedOut ? 'idle' : 'authenticated' }; }
    getWallet() { return { address: account }; }
    async signTx(x) { return { status: 'signed', signedXdr: x }; }
  }
  if (account) { cfg.pollar_key = 'k'; TransactionBuilder.fromXDR = (x) => x; }
  const win = { StellarSdk: sdk, Pollar: account ? { PollarClient } : undefined, location: { href: 'http://localhost/index.html' } };
  const ctx = {
    window: win, URL, console, btoa, atob, Uint8Array,
    localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = String(v); } },
    fetch: async (u) => {
      if (u === 'config.json') return { ok: true, json: async () => cfg };
      if (w.friendbotDown) return { ok: false, status: 503 };
      w.funded = true;
      return { ok: true, status: 200 };
    },
    setInterval: (f) => { interval = f; return 0; },
    setTimeout: (f) => setImmediate(f),
  };
  vm.createContext(ctx);
  vm.runInContext(src, ctx);
  return {
    api: win.StellarWorld,
    snap: () => JSON.parse(win.StellarWorld.snapshot()),
    beat: async () => { if (interval) interval(); for (let i = 0; i < 200; i++) await tick(); },
  };
}

const ready = (p) => until(() => p.snap().omens.length === 7);

// 1. nights asked for while another is being written are all sent, in order
{
  const w = world(); const p = page(w, {});
  await ready(p);
  p.api.recordNight(1, 0); p.api.recordNight(2, 1); p.api.recordNight(3, 2);
  await until(() => Object.keys(w.nights).length === 3);
  check(JSON.stringify(w.nights) === '{"1":0,"2":1,"3":2}', 'three quick nights all reach the chain (' + JSON.stringify(w.nights) + ')');
}
// 2. a night that failed is sent again, also after a reload, and the later ones wait for it
{
  const w = world(); const store = {}; const p = page(w, store);
  await ready(p);
  w.sendMode = 'offline';
  p.api.recordNight(1, 3);
  for (let i = 0; i < 50; i++) await tick();
  p.api.recordNight(2, 1);
  w.txs = {}; w.sendMode = 'ok'; w.closeTime += 1000;   // the first try was lost and has expired
  const q = page(w, store);
  await ready(q);
  await q.beat();
  await until(() => Object.keys(w.nights).length === 2);
  check(w.nights[1] === 3 && w.nights[2] === 1, 'a lost night is sent again after a reload (' + JSON.stringify(w.nights) + ')');
}
// 3. a market write stays pending while the transaction can still be applied
{
  const w = world(); const p = page(w, {});
  await ready(p);
  w.sendMode = 'slow';
  p.api.marketPost('k1', 0, 0, 1, 5);
  for (let i = 0; i < 500; i++) await tick();
  check(p.snap().market.results.k1?.pending === true, 'a slow confirmation is still pending, not failed (' + JSON.stringify(p.snap().market.results.k1) + ')');
  w.sendMode = 'ok';
  await until(() => !p.snap().market.results.k1?.pending);
  check(p.snap().market.results.k1?.ok === true && p.snap().market.results.k1?.id === '7', 'and succeeds when the chain says so');
  w.sendMode = 'slow';
  p.api.marketPost('k2', 0, 0, 1, 5);
  for (let i = 0; i < 50; i++) await tick();
  w.closeTime += 1000;
  await until(() => !p.snap().market.results.k2?.pending);
  check(p.snap().market.results.k2?.ok === false, 'it fails only once it has expired');
}
// 4. a lost answer to the send itself is checked on the chain, not assumed failed
{
  const w = world(); const p = page(w, {});
  await ready(p);
  w.sendMode = 'drop-answer';
  p.api.marketAccept('a1', '3');
  await until(() => p.snap().market.results.a1 && !p.snap().market.results.a1.pending);
  check(p.snap().market.results.a1.ok === true, 'the chain had it: success');
}
// 5. a market write sent before a reload is still reported
{
  const w = world(); const store = {}; const p = page(w, store);
  await ready(p);
  w.sendMode = 'slow';
  p.api.marketPost('k9', 0, 0, 1, 5);
  for (let i = 0; i < 50; i++) await tick();
  const q = page(w, store);
  await until(() => q.snap().market.results.k9 !== undefined);
  w.sendMode = 'ok';
  await until(() => q.snap().market.results.k9?.ok !== undefined);
  check(q.snap().market.results.k9?.ok === true && q.snap().market.results.k9?.id === '7', 'the reloaded page finds the outcome');
  q.api.marketAck('k9');
  const r = page(w, store);
  await ready(r);
  check(r.snap().market.results.k9 === undefined, 'an acknowledged outcome is forgotten');
}
// 6. "sent" only when the chain has the marks; they wait for the last night
{
  const w = world(); const p = page(w, {});
  await ready(p);
  w.failNight = 7;
  for (let d = 1; d <= 7; d++) p.api.recordNight(d, 0);
  p.api.recordMarks(5);
  await until(() => Object.keys(w.nights).length === 6);
  for (let i = 0; i < 100; i++) await tick();
  await p.beat();
  check(p.snap().marks_done === false && p.snap().marks_failed === false, 'not reported as sent, nor failed, while the last night is waiting');
  w.failNight = 0;
  await p.beat();
  await until(() => w.marks === 5);
  await p.beat();
  check(p.snap().marks_done === true, 'sent after the seventh night');
}
// 7. marks the contract can never take are reported as failed
{
  const w = world(); const p = page(w, {});
  await ready(p);
  p.api.recordMarks(5);
  await until(() => p.snap().marks_failed === true);
  check(p.snap().marks_failed === true && w.marks === null, 'refused marks are reported');
}
// 8. friendbot down at first: the page keeps trying and then writes
{
  const w = world(); w.friendbotDown = true; const p = page(w, {});
  await ready(p);
  p.api.recordNight(1, 1);
  for (let i = 0; i < 100; i++) await tick();
  check(p.snap().ready === false, 'the page says it cannot write yet');
  w.friendbotDown = false;
  await until(() => p.snap().ready === true);
  await until(() => w.nights[1] === 1);
  check(w.nights[1] === 1, 'the night asked for meanwhile is written');
}
// 9. what cannot change is read once
{
  const w = world(); const p = page(w, {});
  await ready(p);
  for (let i = 0; i < 100; i++) await tick();
  w.reads = [];
  await p.beat();
  const again = w.reads.filter((m) => ['omen_of', 'commitment', 'rate_of'].includes(m)).length;
  check(again === 0, 'revealed omens, commitments and rates are not read again (' + again + ')');
}

// 10. the saved game follows the account, not the browser
{
  const w = world();
  const a = page(w, {}, 'GACCOUNT');
  await until(() => a.snap().cloud.available);
  await until(() => a.snap().ready);
  a.api.putSave(btoa('day three'));
  a.api.putSave(btoa('day four'));
  await until(() => w.save && Buffer.from(w.save.data).toString() === 'day four');
  check(Buffer.from(w.save.data).toString() === 'day four', 'the newest save is the one kept');
  const b = page(w, {}, 'GACCOUNT');   // another device: empty storage
  await until(() => b.snap().cloud.data !== '');
  check(atob(b.snap().cloud.data) === 'day four' && b.snap().cloud.at === w.save.at, 'another device reads it');
  const g = page(w, {});
  await ready(g);
  g.api.putSave(btoa('guest'));
  for (let i = 0; i < 100; i++) await tick();
  check(g.snap().cloud.available === false && !w.sent.slice(2).includes('put_save'), 'a guest has no account save');
}
// 11. a contract without the functions yet: the game is told there is no account save
{
  const w = world(); w.oldContract = true;
  const p = page(w, {}, 'GACCOUNT');
  await ready(p);
  await p.beat();
  check(p.snap().cloud.available === false && p.snap().error === '', 'no account save, and no error shown');
}

// 12. a login that finishes while the background read is running must not report "this account has no save" (T-095)
{
  const w = world(); w.save = { at: 5, data: Buffer.from('day five') }; w.loggedOut = true;
  const p = page(w, {}, 'GACCOUNT');
  await ready(p);
  let release; w.hold = new Promise((r) => (release = r)); w.holdAt = 'marks_of';
  await p.beat();                                        // the read starts, still as the guest
  w.loggedOut = false; w.auth({ step: 'authenticated' });
  for (let i = 0; i < 200; i++) await tick();
  w.hold = null; release();
  await until(() => p.snap().cloud.checked);
  check(p.snap().cloud.at === 5 && p.snap().cloud.data !== '', 'the first answer about the account is about the account (' + JSON.stringify(p.snap().cloud) + ')');
}
// 13. a save that waited while another device saved is not sent over it (T-095)
{
  const w = world(); const store = {};
  const a = page(w, store, 'GACCOUNT');
  await until(() => a.snap().cloud.available && a.snap().ready);
  w.sendMode = 'offline';
  a.api.putSave(btoa('old'));
  for (let i = 0; i < 50; i++) await tick();
  w.txs = {}; w.sendMode = 'ok'; w.closeTime += 1000;    // that try is lost and expired
  w.save = { at: w.closeTime, data: Buffer.from('from the other device') };
  const again = page(w, store, 'GACCOUNT');
  await until(() => again.snap().cloud.available && again.snap().ready);
  await again.beat();
  check(Buffer.from(w.save.data).toString() === 'from the other device', 'the newer save stays (' + Buffer.from(w.save.data) + ')');
  again.api.putSave(btoa('chosen after seeing it'));
  await until(() => Buffer.from(w.save.data).toString() === 'chosen after seeing it');
  check(Buffer.from(w.save.data).toString() === 'chosen after seeing it', 'a save made after seeing it is sent');
  w.closeTime += 10;
  again.api.putSave(btoa('and the next'));
  await until(() => Buffer.from(w.save.data).toString() === 'and the next');
  check(Buffer.from(w.save.data).toString() === 'and the next', 'and so is this device\'s next one');
}

console.log(fails ? 'bridge writes: ' + fails + ' failures' : 'bridge writes: all ok');
process.exit(fails ? 1 : 0);
