// Browser bridge between the Godot web export and the Lighthouse Store world contract.
// Exposes window.StellarWorld { snapshot(), recordNight(day, choiceIndex) }.
// Godot reads snapshot() (a JSON string) and never awaits a promise: this module refreshes in the background.
//
// Prototype scope: a throw-away "guest" keypair is generated in localStorage and funded by friendbot
// (testnet only). Passkey smart accounts and a fee relayer are the production path, not built yet.
(function () {
  const SDK = window.StellarSdk;
  const DAYS = 7;
  const state = { day: 0, next_in: 0, omens: [], commits: [], played: {}, contract: '', player: '', error: '', start: 0, dayLen: 0 };
  let cfg = null, server = null, contract = null, keypair = null, ready = false, sending = false;

  const u32 = (n) => SDK.nativeToScVal(n, { type: 'u32' });
  const hex = (u8) => Array.from(u8, (b) => b.toString(16).padStart(2, '0')).join('');

  async function simulate(method, ...args) {
    const source = new SDK.Account(keypair.publicKey(), '0');
    const tx = new SDK.TransactionBuilder(source, { fee: '100', networkPassphrase: cfg.passphrase })
      .addOperation(contract.call(method, ...args)).setTimeout(30).build();
    const sim = await server.simulateTransaction(tx);
    if (SDK.rpc.Api.isSimulationError(sim)) throw new Error(method + ': ' + sim.error);
    return sim.result ? SDK.scValToNative(sim.result.retval) : undefined;
  }

  async function send(method, ...args) {
    const account = await server.getAccount(keypair.publicKey());
    let tx = new SDK.TransactionBuilder(account, { fee: '100000', networkPassphrase: cfg.passphrase })
      .addOperation(contract.call(method, ...args)).setTimeout(60).build();
    tx = await server.prepareTransaction(tx);
    tx.sign(keypair);
    const sent = await server.sendTransaction(tx);
    if (sent.status === 'ERROR') throw new Error(method + ' rejected');
    for (let i = 0; i < 30; i++) {
      const r = await server.getTransaction(sent.hash);
      if (r.status === 'SUCCESS') return sent.hash;
      if (r.status === 'FAILED') throw new Error(method + ' failed');
      await new Promise((ok) => setTimeout(ok, 1500));
    }
    throw new Error(method + ' timed out');
  }

  async function fund() {
    try { await server.getAccount(keypair.publicKey()); return; } catch (_) { /* not funded yet */ }
    const res = await fetch('https://friendbot.stellar.org/?addr=' + keypair.publicKey());
    if (!res.ok && res.status !== 400) throw new Error('friendbot ' + res.status);
    for (let i = 0; i < 10; i++) {
      try { await server.getAccount(keypair.publicKey()); return; } catch (_) { await new Promise((ok) => setTimeout(ok, 1500)); }
    }
  }

  async function refresh() {
    try {
      const day = Number(await simulate('current_day'));
      const conf = await simulate('config');
      state.start = Number(conf.start);
      state.dayLen = Number(conf.day_len);
      state.day = day;
      const next = state.start + day * state.dayLen;
      state.next_in = Math.max(0, next - Math.floor(Date.now() / 1000));
      const omens = [], commits = [];
      for (let d = 1; d <= DAYS; d++) {
        const o = await simulate('omen_of', u32(d));
        omens.push(o === undefined || o === null ? -1 : Number(o));
        const c = await simulate('commitment', u32(d));
        commits.push(c ? hex(c) : '');
      }
      state.omens = omens;
      state.commits = commits;
      const played = {};
      for (let d = 1; d <= Math.min(day, DAYS); d++) {
        const c = await simulate('night_choice', new SDK.Address(keypair.publicKey()).toScVal(), u32(d));
        if (c !== undefined && c !== null) played[String(d)] = Number(c);
      }
      state.played = played;
      state.error = '';
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
    }
  }

  async function boot() {
    try {
      cfg = await (await fetch('config.json')).json();
      server = new SDK.rpc.Server(cfg.rpc);
      contract = new SDK.Contract(cfg.contract);
      const saved = localStorage.getItem('lighthouse_guest');
      keypair = saved ? SDK.Keypair.fromSecret(saved) : SDK.Keypair.random();
      localStorage.setItem('lighthouse_guest', keypair.secret());
      state.contract = cfg.contract;
      state.player = keypair.publicKey();
      await fund();
      ready = true;
      await refresh();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
    }
    setInterval(refresh, 8000);
  }

  window.StellarWorld = {
    snapshot() {
      const next = state.start + state.day * state.dayLen;
      state.next_in = state.start ? Math.max(0, next - Math.floor(Date.now() / 1000)) : 0;
      return JSON.stringify(state);
    },
    async recordNight(day, choiceIndex) {
      if (!ready || sending) return;
      sending = true;
      try {
        await send('play_night', new SDK.Address(keypair.publicKey()).toScVal(), u32(day), u32(choiceIndex));
        state.played[String(day)] = choiceIndex;
        state.error = '';
      } catch (e) {
        state.error = String(e.message || e).slice(0, 160);
      } finally {
        sending = false;
      }
    },
  };
  boot();
})();
