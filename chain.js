// Browser bridge between the Godot web export and the Lighthouse Store world contract.
// Exposes window.StellarWorld { snapshot(), recordNight(day, choiceIndex), recordMarks(packed), buyDecor(day, index, paid),
// marketPost / marketAccept / marketCancel / marketWatch / marketAck (the quay market between players, T-068) }.
// Godot reads snapshot() (a JSON string) and never awaits a promise: this module refreshes in the background.
//
// Two ways to play on the contract, both testnet only:
//  - guest (default, no account): a throw-away keypair kept in localStorage and funded by friendbot;
//  - signed in (optional, T-066): a Pollar embedded wallet created by a Google or e-mail login. Pollar signs, the game
//    never sees a secret key. window.Pollar (web/pollar.min.js) and `pollar_key` in config.json must both be present,
//    otherwise only guest play exists. Passkey smart accounts and a fee relayer are not built.
(function () {
  // Sound (T-101): Godot's web samples are not looped by the browser; they are started again after they end, which
  // leaves a hole in the sea every half minute. The beds are the only sounds this long: let the browser repeat them.
  // This script runs before the engine, so every sound goes through here.
  if (window.AudioBufferSourceNode) {
    const start = window.AudioBufferSourceNode.prototype.start;
    window.AudioBufferSourceNode.prototype.start = function (...args) {
      if (this.buffer && this.buffer.duration >= 20) this.loop = true;
      return start.apply(this, args);
    };
  }

  const SDK = window.StellarSdk;
  const MAX_CHOICES = 4;
  const state = { day: 0, season: 0, days: 7, next_in: 0, omens: [], commits: [], played: {}, counts: {}, marks_done: false, marks_failed: false, ready: false, cloud: { checked: false, available: false, at: 0, data: '' }, summary: {}, rates: {}, rate_ref: '', decor: 0,
    // The quay market (T-068): the open book, the offers this player watches (own posts and accepts), the outcome of each
    // write by the key the game gave it, and the ledger the offers' expiry is read against.
    market: { enabled: false, ledger: 0, book: [], watched: {}, results: {}, error: '' }, contract: '', player: '', error: '', start: 0, dayLen: 0,
    auth: { available: false, checked: false, mode: 'guest', step: 'idle', address: '', email: '', error: '' } };
  let cfg = null, server = null, contract = null, market = null, keypair = null, ready = false, refreshing = null;
  let pollar = null, walletAddr = '', intent = false, switching = false;
  const watching = new Set();

  // The address that plays: the Pollar wallet once signed in, otherwise the guest key.
  const addr = () => (walletAddr || keypair.publicKey());

  const u32 = (n) => SDK.nativeToScVal(n, { type: 'u32' });
  const hex = (u8) => Array.from(u8, (b) => b.toString(16).padStart(2, '0')).join('');

  async function simulate(method, ...args) { return simulateOn(contract, method, ...args); }

  async function simulateOn(target, method, ...args) {
    const source = new SDK.Account(keypair.publicKey(), '0');
    const tx = new SDK.TransactionBuilder(source, { fee: '100', networkPassphrase: cfg.passphrase })
      .addOperation(target.call(method, ...args)).setTimeout(30).build();
    const sim = await server.simulateTransaction(tx);
    if (SDK.rpc.Api.isSimulationError(sim)) throw new Error(method + ': ' + sim.error);
    return sim.result ? SDK.scValToNative(sim.result.retval) : undefined;
  }

  // Signs with the guest key, or asks Pollar. The player pressed a game button, so that press is the confirmation
  // Pollar asks for (see onConfirmationRequest below); nothing else is ever confirmed.
  async function sign(tx) {
    if (!walletAddr) { tx.sign(keypair); return tx; }
    intent = true;
    try {
      const out = await pollar.signTx(tx.toXDR());
      if (out.status !== 'signed') throw new Error('signing: ' + (out.code || out.status));
      return SDK.TransactionBuilder.fromXDR(out.signedXdr, cfg.passphrase);
    } finally {
      intent = false;
    }
  }

  // One write at a time (they share the account's sequence number); the others wait their turn, none is dropped.
  let turn = Promise.resolve(), busy = 0;
  function exclusive(job) {
    busy++;
    const run = turn.then(job).finally(() => { busy--; });
    turn = run.catch(() => {});
    return run;
  }

  const pause = (ms) => new Promise((ok) => setTimeout(ok, ms));
  const native = (v) => (v === undefined || v === null ? undefined : SDK.scValToNative(v));

  // Sends a write and returns what the call returned. `onHash` learns the hash before anything leaves the page.
  async function sendTo(target, onHash, method, ...args) {
    await fund();   // a wallet that was just created may not exist on the network yet
    const account = await server.getAccount(addr());
    let tx = new SDK.TransactionBuilder(account, { fee: '100', networkPassphrase: cfg.passphrase })
      .addOperation(target.call(method, ...args)).setTimeout(60).build();
    tx = await server.prepareTransaction(tx);
    tx = await sign(tx);
    const hash = hex(tx.hash()), maxTime = Number(tx.timeBounds.maxTime);
    if (onHash) onHash(hash, maxTime);
    let sent = null;
    try { sent = await server.sendTransaction(tx); } catch (_) { /* it may have arrived: the chain is asked below */ }
    if (sent && sent.status === 'ERROR') throw new Error(method + ' rejected');
    return settle(method, hash, maxTime);
  }

  // Waits until the chain has decided. A slow or unreachable network is not a failure: the write is only called
  // failed when the chain refused it, or when its time limit has passed and it can never be applied.
  async function settle(method, hash, maxTime) {
    for (;;) {
      let r = null;
      try { r = await server.getTransaction(hash); } catch (_) { /* ask again */ }
      if (r && r.status === 'SUCCESS') return native(r.returnValue);
      if (r && r.status === 'FAILED') throw new Error(method + ' failed');
      if (r && Number(r.latestLedgerCloseTime) > maxTime + 5) throw new Error(method + ' expired');
      await pause(1500);
    }
  }

  async function fund() {
    const who = addr();
    try { await server.getAccount(who); return; } catch (_) { /* not funded yet */ }
    const res = await fetch('https://friendbot.stellar.org/?addr=' + who);
    if (!res.ok && res.status !== 400) throw new Error('friendbot ' + res.status);
    for (let i = 0; i < 10; i++) {
      try { await server.getAccount(who); return; } catch (_) { await new Promise((ok) => setTimeout(ok, 1500)); }
    }
  }

  // What cannot change once it is on chain is read once per contract, season and player.
  const cache = { tag: '', omen: {}, commit: {}, rate: {}, mine: {} };
  async function once(bag, d, read) {
    if (bag[d] !== undefined) return bag[d];
    const v = await read();
    if (v !== undefined && v !== null) bag[d] = v;
    return v;
  }
  // Reads in parallel, a few at a time (the public RPC has a queue limit).
  async function each(list, read) {
    const out = [];
    for (let i = 0; i < list.length; i += 8) out.push(...(await Promise.all(list.slice(i, i + 8).map(read))));
    return out;
  }
  const upTo = (n) => Array.from({ length: n }, (_, i) => i + 1);

  // One read at a time. If the playing address changed while it ran (a login that just finished), what it read is
  // about someone else: it reads again before anyone is told (T-095).
  function refresh() {
    if (!keypair) return Promise.resolve();
    if (!refreshing) refreshing = (async () => {
      let who;
      do { who = addr(); await readAll(who); } while (who !== addr());
    })().finally(() => { refreshing = null; });
    return refreshing;
  }

  async function readAll(who) {
    try {
      const conf = await simulate('config');
      const day = Number(await simulate('current_day'));
      const season = Number(conf.season);
      const days = Number(conf.days);
      state.start = Number(conf.start);
      state.dayLen = Number(conf.day_len);
      state.season = season;
      state.days = days;
      state.day = day;
      const next = state.start + day * state.dayLen;
      state.next_in = Math.max(0, next - Math.floor(Date.now() / 1000));
      const me = new SDK.Address(who).toScVal();
      const tag = [cfg.contract, season, state.start, who].join('|');
      if (cache.tag !== tag) Object.assign(cache, { tag, omen: {}, commit: {}, rate: {}, mine: {} });
      const omens = await each(upTo(days), async (d) => {
        const o = await once(cache.omen, d, () => simulate('omen_of', u32(season), u32(d)));
        return o === undefined || o === null ? -1 : Number(o);
      });
      const commits = await each(upTo(days), async (d) => {
        const c = await once(cache.commit, d, () => simulate('commitment', u32(season), u32(d)));
        return c ? hex(c) : '';
      });
      const counts = {}, played = {};
      for (const d of upTo(Math.min(day, days))) {
        const mine = await once(cache.mine, d, () => simulate('night_choice', u32(season), me, u32(d)));
        if (mine === undefined || mine === null) continue;
        played[String(d)] = Number(mine);
        counts[String(d)] = (await each([0, 1, 2, 3].slice(0, MAX_CHOICES), (k) => simulate('choice_count', u32(season), u32(d), u32(k)))).map(Number);
      }
      state.omens = omens;
      state.commits = commits;
      state.played = played;
      state.counts = counts;
      const mk = await simulate('marks_of', u32(season), me);
      state.marks_done = mk !== undefined && mk !== null;
      if (state.marks_done) {
        state.marks_failed = false;
        const s = await simulate('marks_summary', u32(season));
        state.summary = { players: Number(s.players), reserve_3: Number(s.reserve_3), reserve_5: Number(s.reserve_5), vault: Number(s.vault), scam: Number(s.scam) };
      }
      // Decoration store (T-037): the day rates (14 decimals, as strings) and the pieces this player owns.
      // A contract without the store answers with errors: then there are simply no rates.
      try {
        const ref = await simulate('rate_ref', u32(season));
        const rates = {};
        await each(upTo(day), async (d) => {
          const r = await once(cache.rate, d, () => simulate('rate_of', u32(season), u32(d)));
          if (r !== undefined && r !== null) rates[String(d)] = String(r);
        });
        state.rate_ref = ref === undefined || ref === null ? '' : String(ref);
        state.rates = rates;
        state.decor = Number(await simulate('decor_of', u32(season), me));
      } catch (_) {
        state.rate_ref = '';
        state.rates = {};
        state.decor = 0;
      }
      await refreshSave(who, me);
      state.error = '';
      await refreshMarket();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
      if (who === walletAddr) state.cloud.checked = true;   // never keep the player waiting on a failing network
    }
  }

  // The account's saved game (T-094). Only for a signed-in account: a guest key lives in this browser, so a copy under
  // it could never be read anywhere else. A contract without the functions simply has no account save.
  async function refreshSave(who, me) {
    if (who !== walletAddr) return;   // a guest has none, and another address's save says nothing about this one
    try {
      const s = await simulate('get_save', me);
      if (who !== walletAddr) return;
      state.cloud = { checked: true, available: true, at: s ? Number(s.at) : 0, data: s ? btoa(String.fromCharCode(...s.data)) : '' };
    } catch (_) {
      if (who === walletAddr) state.cloud.checked = true;   // no such function on this contract, or a busy network: keep what was read before
    }
  }

  // ---- the quay market between players (T-068) ----
  const plainOffer = (o) => ({
    id: String(o.id), poster: String(o.poster), side: Number(o.side), good: Number(o.good), qty: Number(o.qty),
    unit: Number(o.unit_price), expires: Number(o.expires), status: Number(o.status), taker: o.taker ? String(o.taker) : '',
  });

  // The open book plus the offers the game asked to watch. A failure here never disturbs the rest of the snapshot.
  async function refreshMarket() {
    if (!market) return;
    const m = state.market;
    try {
      m.ledger = Number((await server.getLatestLedger()).sequence);
      const book = await simulateOn(market, 'book');
      m.book = (book || []).map(plainOffer);
      const watched = {};
      for (const id of watching) {
        const o = await simulateOn(market, 'get', SDK.nativeToScVal(BigInt(id), { type: 'u64' }));
        if (o) watched[id] = plainOffer(o);
      }
      m.watched = watched;
      m.error = '';
    } catch (e) {
      m.error = String(e.message || e).slice(0, 160);
    }
  }

  // Market writes sent and not yet read by the game, kept so that a reloaded page can still say how they ended.
  const PENDING = 'lighthouse_market_pending';
  const stored = (name) => { try { return JSON.parse(localStorage.getItem(name)) || []; } catch (_) { return []; } };
  const keep = (name, list) => localStorage.setItem(name, JSON.stringify(list));
  const forget = (key) => keep(PENDING, stored(PENDING).filter((p) => p.key !== key));

  const outcome = (value) => ({ ok: true, id: value === undefined ? '' : String(value) });
  const failure = (e) => ({ ok: false, error: String(e.message || e).slice(0, 160) });

  // One write to the market: waits its turn and records the outcome under the game's key.
  async function marketWrite(key, method, ...args) {
    const m = state.market;
    if (!ready || !market) { m.results[key] = { ok: false, error: 'market unavailable' }; return; }
    m.results[key] = { pending: true };
    await exclusive(async () => {
      try {
        const remember = (hash, maxTime) => { forget(key); keep(PENDING, [...stored(PENDING), { key, hash, maxTime, method, market: cfg.market }]); };
        m.results[key] = outcome(await sendTo(market, remember, method, ...args));
      } catch (e) {
        m.results[key] = failure(e);
      }
    });
    await refreshMarket();
  }

  // After a reload: ask the chain about the writes that were on their way. The public RPC does not keep a
  // transaction for ever, so an old one is left to the game, which looks at the offer itself.
  const KEPT_SECONDS = 20 * 3600;
  function resumeMarket() {
    // an entry written with a broken hash (T-098) can never be looked up: the game looks at the offer itself
    const list = stored(PENDING).filter((p) => p.market === cfg.market && /^[0-9a-f]{64}$/.test(p.hash) && Date.now() / 1000 - p.maxTime < KEPT_SECONDS);
    keep(PENDING, list);
    for (const p of list) {
      state.market.results[p.key] = { pending: true };
      // only while no newer write took the same key (a new game counts from one again)
      const report = (r) => { if (stored(PENDING).some((x) => x.key === p.key && x.hash === p.hash)) state.market.results[p.key] = r; };
      settle(p.method, p.hash, p.maxTime).then((v) => report(outcome(v)), (e) => report(failure(e)));
    }
  }

  const meVal = () => new SDK.Address(addr()).toScVal();
  const offerId = (id) => SDK.nativeToScVal(BigInt(id), { type: 'u64' });

  // ---- optional sign-in with Pollar (T-066) ----
  const authState = () => state.auth;
  function setAuth(patch) { Object.assign(state.auth, patch); }

  // Called whenever Pollar's auth state changes: switches the playing address when a wallet is ready.
  async function onAuth(a) {
    const step = a && a.step ? a.step : 'idle';
    setAuth({ step, error: a && a.step === 'error' ? String(a.message || a.code || 'error').slice(0, 120) : '' });
    if (step !== 'authenticated' || switching) return;
    switching = true;
    try {
      let w = pollar.getWallet();
      if (!w) w = await pollar.createWallet();
      walletAddr = w.address;
      state.player = walletAddr;
      let email = '';
      try { const u = pollar.getUserProfile && pollar.getUserProfile(); email = (u && u.mail) || ''; } catch (_) { /* optional */ }
      setAuth({ mode: 'pollar', address: walletAddr, email, error: '' });
      localStorage.setItem('lighthouse_mode', 'pollar');
      if (ready) { await fund(); await refresh(); flush(); }
    } catch (e) {
      setAuth({ error: String(e.code || e.message || e).slice(0, 120) });
    } finally {
      switching = false;
    }
  }

  async function startPollar() {
    if (!window.Pollar || !cfg.pollar_key) return;
    pollar = new window.Pollar.PollarClient({
      apiKey: cfg.pollar_key,
      oauthRedirectUri: new URL('login-done.html', window.location.href).href,
    });
    // Pollar asks the page to confirm every signature. Confirm only the one a game button just asked for.
    pollar.onConfirmationRequest((list) => {
      for (const p of list) { if (intent) p.confirm(); else p.reject(); }
    });
    setAuth({ available: true });
    pollar.onAuthStateChange((a) => { onAuth(a); });
    await onAuth(pollar.getAuthState());
  }

  async function signIn(provider, email) {
    if (!pollar) return;
    setAuth({ error: '' });
    try {
      if (provider === 'email') pollar.login({ provider: 'email', email: String(email || '').trim() });
      else pollar.login({ provider: provider === 'github' ? 'github' : 'google' });
    } catch (e) { setAuth({ error: String(e.message || e).slice(0, 120) }); }
  }

  async function verifyCode(code) {
    if (!pollar) return;
    try { await pollar.verifyEmailCode(String(code || '').trim()); } catch (e) { setAuth({ error: String(e.message || e).slice(0, 120) }); }
  }

  async function signOut() {
    if (!pollar) return;
    try { await pollar.logout(); } catch (_) { /* leaving anyway */ }
    walletAddr = '';
    state.cloud = { checked: false, available: false, at: 0, data: '' };
    state.player = keypair.publicKey();
    setAuth({ mode: 'guest', step: 'idle', address: '', email: '', error: '' });
    localStorage.setItem('lighthouse_mode', 'guest');
    if (ready) { await fund(); await refresh(); flush(); }
  }

  // Loads the configuration and the guest key, then gets the account funded. Each step is retried until it works.
  async function boot() {
    try {
      if (!cfg) {
        const loaded = await (await fetch('config.json')).json();
        server = new SDK.rpc.Server(loaded.rpc);
        contract = new SDK.Contract(loaded.contract);
        state.town = loaded.thruput_works || '';
        if (loaded.market) { market = new SDK.Contract(loaded.market); state.market.enabled = true; state.market.id = loaded.market; }
        const saved = localStorage.getItem('lighthouse_guest');
        keypair = saved ? SDK.Keypair.fromSecret(saved) : SDK.Keypair.random();
        localStorage.setItem('lighthouse_guest', keypair.secret());
        state.contract = loaded.contract;
        state.player = keypair.publicKey();
        cfg = loaded;
        if (market) resumeMarket();
        try { await startPollar(); } finally { setAuth({ checked: true }); }
      }
      refresh();
      await fund();
      ready = true;
      state.ready = true;
      await refresh();
      flush();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
      setAuth({ checked: true });
      setTimeout(boot, 8000);
    }
  }

  // ---- what the player did and the chain does not have yet (T-093) ----
  // Nights, decorations and the four marks are written down here first and removed only when the chain has them or
  // can never take them, so a slow network, a closed tab or a busy moment loses nothing.
  const OUTBOX = 'lighthouse_outbox';
  const ORDER = { night: 0, decor: 1, marks: 2, save: 3 };
  const same = (a, b) => a.kind === b.kind && a.owner === b.owner && a.contract === b.contract && a.season === b.season && a.day === b.day && a.index === b.index;
  // `at` keeps a newer save that replaced the one being sent from being removed with it.
  const drop = (item) => keep(OUTBOX, stored(OUTBOX).filter((x) => !(same(x, item) && x.at === item.at)));

  function queue(item) {
    if (!keypair) return Promise.resolve();
    const full = { ...item, owner: addr(), contract: cfg.contract, season: item.kind === 'save' ? 0 : state.season };
    keep(OUTBOX, [...stored(OUTBOX).filter((x) => !same(x, full)), full]);
    return flush();
  }

  const me = () => new SDK.Address(addr()).toScVal();
  async function deliver(item) {
    if (item.kind === 'night') await sendTo(contract, null, 'play_night', me(), u32(item.day), u32(item.choice));
    else if (item.kind === 'decor') await sendTo(contract, null, 'buy_decor', me(), u32(item.day), u32(item.index), u32(item.paid));
    else if (item.kind === 'marks') await sendTo(contract, null, 'record_marks', me(), u32(item.marks));
    else await deliverSave(item);
  }

  // A save is only written over the one the game knew about when it made it, or over this device's own last one.
  // If another device saved meanwhile it is dropped, and the game offers that one instead (T-095).
  const SENT = 'lighthouse_save_sent';
  async function deliverSave(item) {
    const slot = item.contract + '|' + item.owner;
    const sent = () => { try { return JSON.parse(localStorage.getItem(SENT)) || {}; } catch (_) { return {}; } };
    const there = await simulate('get_save', me());
    if (there && Number(there.at) !== item.base && Number(there.at) !== sent()[slot]) return;
    const bytes = Uint8Array.from(atob(item.data), (c) => c.charCodeAt(0));
    const at = await sendTo(contract, null, 'put_save', me(), SDK.nativeToScVal(bytes, { type: 'bytes' }));
    localStorage.setItem(SENT, JSON.stringify({ ...sent(), [slot]: Number(at) }));
  }

  // After a failed write: is there any point in trying again?
  async function hopeless(item, error, nightsWaiting) {
    const refused = /Error\(Contract/.test(String(error.message || error));
    try {
      if (item.kind === 'night') {
        const there = await simulate('night_choice', u32(item.season), me(), u32(item.day));
        return there !== undefined && there !== null;   // already written
      }
      if (item.kind === 'marks') {
        const there = await simulate('marks_of', u32(item.season), me());
        if (there !== undefined && there !== null) return true;
        if (refused && !nightsWaiting) { state.marks_failed = true; return true; }
        return false;
      }
    } catch (_) { return false; }
    return refused;   // a decoration the contract refuses (another day, other price) is not accepted later either
  }

  async function deliverAll() {
    const failed = new Set();
    let wrote = false;
    for (;;) {
      const all = stored(OUTBOX);
      const live = all.filter((x) => x.contract === cfg.contract && !(state.season && x.season && x.season < state.season));
      if (live.length !== all.length) keep(OUTBOX, live);
      const mine = live.filter((x) => x.owner === addr() && !failed.has(x.kind))
        .sort((a, b) => ORDER[a.kind] - ORDER[b.kind] || (a.day || 0) - (b.day || 0));
      const item = mine[0];
      if (!item || (item.kind === 'marks' && failed.has('night'))) break;
      try {
        await exclusive(() => deliver(item));
        drop(item);
        if (item.kind === 'night') state.played[String(item.day)] = item.choice;
        state.error = '';
        wrote = true;
      } catch (e) {
        state.error = String(e.message || e).slice(0, 160);
        if (await hopeless(item, e, live.some((x) => x.kind === 'night' && x.owner === addr()))) drop(item);
        else failed.add(item.kind);   // the rest of this kind waits for the next try
      }
    }
    if (wrote) await refresh();
  }

  let flushing = null;
  function flush() {
    if (!ready) return Promise.resolve();
    if (!flushing) flushing = deliverAll().finally(() => { flushing = null; });
    return flushing;
  }

  // Fixes the rate of a day that has none (anyone may call roll_rate). Skipped while another write is in flight;
  // an oracle without a fresh price is not an error for the player.
  async function rollRate(day) {
    if (!ready || busy) return;
    try {
      await exclusive(() => sendTo(contract, null, 'roll_rate', u32(day)));
      await refresh();
    } catch (_) {
      /* no fresh oracle price yet: the game asks again later */
    }
  }

  window.StellarWorld = {
    signIn,
    verifyCode,
    signOut,
    recordNight: (day, choice) => queue({ kind: 'night', day, choice }),
    recordMarks: (marks) => { state.marks_failed = false; return queue({ kind: 'marks', marks }); },
    rollRate,
    // data: the game's save, compressed, in base64. Only the newest one waits to be sent.
    putSave: (data) => (walletAddr ? queue({ kind: 'save', data, base: state.cloud.at, at: Date.now() + Math.random() }) : Promise.resolve()),
    buyDecor: (day, index, paid) => queue({ kind: 'decor', day, index, paid }),
    // key: any string the game picks to find the outcome again in snapshot().market.results
    marketPost: (key, side, good, qty, unit) => marketWrite(key, 'post', meVal(), u32(side), u32(good), u32(qty), u32(unit)),
    marketAccept: (key, id) => marketWrite(key, 'accept', meVal(), offerId(id)),
    marketCancel: (key, id) => marketWrite(key, 'cancel', meVal(), offerId(id)),
    marketWatch(ids) {
      watching.clear();
      for (const id of String(ids || '').split(',')) if (/^\d+$/.test(id)) watching.add(id);
    },
    marketAck(key) { delete state.market.results[key]; forget(key); },
    snapshot() {
      const next = state.start + state.day * state.dayLen;
      state.next_in = state.start ? Math.max(0, next - Math.floor(Date.now() / 1000)) : 0;
      return JSON.stringify(state);
    },
  };
  setInterval(() => { refresh().then(flush); }, 8000);
  boot();
})();
