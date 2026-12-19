// Browser bridge between the Godot web export and the Lighthouse Store world contract.
// Exposes window.StellarWorld { snapshot(), recordNight(day, choiceIndex), recordMarks(packed), buyDecor(day, index, paid) }.
// Godot reads snapshot() (a JSON string) and never awaits a promise: this module refreshes in the background.
//
// Two ways to play on the contract, both testnet only:
//  - guest (default, no account): a throw-away keypair kept in localStorage and funded by friendbot;
//  - signed in (optional, T-066): a Pollar embedded wallet created by a Google or e-mail login. Pollar signs, the game
//    never sees a secret key. window.Pollar (web/pollar.min.js) and `pollar_key` in config.json must both be present,
//    otherwise only guest play exists. Passkey smart accounts and a fee relayer are not built.
(function () {
  const SDK = window.StellarSdk;
  const MAX_CHOICES = 4;
  const state = { day: 0, season: 0, days: 7, next_in: 0, omens: [], commits: [], played: {}, counts: {}, marks_done: false, summary: {}, rates: {}, rate_ref: '', decor: 0, contract: '', player: '', error: '', start: 0, dayLen: 0,
    auth: { available: false, checked: false, mode: 'guest', step: 'idle', address: '', email: '', error: '' } };
  let cfg = null, server = null, contract = null, keypair = null, ready = false, sending = false, refreshing = false;
  let pollar = null, walletAddr = '', intent = false, switching = false;

  // The address that plays: the Pollar wallet once signed in, otherwise the guest key.
  const addr = () => (walletAddr || keypair.publicKey());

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

  async function send(method, ...args) {
    await fund();   // a wallet that was just created may not exist on the network yet
    const account = await server.getAccount(addr());
    let tx = new SDK.TransactionBuilder(account, { fee: '100', networkPassphrase: cfg.passphrase })
      .addOperation(contract.call(method, ...args)).setTimeout(60).build();
    tx = await server.prepareTransaction(tx);
    tx = await sign(tx);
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
    const who = addr();
    try { await server.getAccount(who); return; } catch (_) { /* not funded yet */ }
    const res = await fetch('https://friendbot.stellar.org/?addr=' + who);
    if (!res.ok && res.status !== 400) throw new Error('friendbot ' + res.status);
    for (let i = 0; i < 10; i++) {
      try { await server.getAccount(who); return; } catch (_) { await new Promise((ok) => setTimeout(ok, 1500)); }
    }
  }

  async function refresh() {
    if (refreshing) return;
    refreshing = true;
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
      const me = new SDK.Address(addr()).toScVal();
      const omens = [], commits = [], counts = {}, played = {};
      for (let d = 1; d <= days; d++) {
        const o = await simulate('omen_of', u32(season), u32(d));
        omens.push(o === undefined || o === null ? -1 : Number(o));
        const c = await simulate('commitment', u32(season), u32(d));
        commits.push(c ? hex(c) : '');
        if (d <= day) {
          const mine = await simulate('night_choice', u32(season), me, u32(d));
          if (mine !== undefined && mine !== null) {
            played[String(d)] = Number(mine);
            const row = [];
            for (let k = 0; k < MAX_CHOICES; k++) row.push(Number(await simulate('choice_count', u32(season), u32(d), u32(k))));
            counts[String(d)] = row;
          }
        }
      }
      state.omens = omens;
      state.commits = commits;
      state.played = played;
      state.counts = counts;
      const mk = await simulate('marks_of', u32(season), me);
      state.marks_done = mk !== undefined && mk !== null;
      if (state.marks_done) {
        const s = await simulate('marks_summary', u32(season));
        state.summary = { players: Number(s.players), reserve_3: Number(s.reserve_3), reserve_5: Number(s.reserve_5), vault: Number(s.vault), scam: Number(s.scam) };
      }
      // Decoration store (T-037): the day rates (14 decimals, as strings) and the pieces this player owns.
      // A contract without the store answers with errors: then there are simply no rates.
      try {
        const ref = await simulate('rate_ref', u32(season));
        const rates = {};
        for (let d = 1; d <= day; d++) {
          const r = await simulate('rate_of', u32(season), u32(d));
          if (r !== undefined && r !== null) rates[String(d)] = String(r);
        }
        state.rate_ref = ref === undefined || ref === null ? '' : String(ref);
        state.rates = rates;
        state.decor = Number(await simulate('decor_of', u32(season), me));
      } catch (_) {
        state.rate_ref = '';
        state.rates = {};
        state.decor = 0;
      }
      state.error = '';
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
    } finally {
      refreshing = false;
    }
  }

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
      if (ready) { await fund(); await refresh(); }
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
    state.player = keypair.publicKey();
    setAuth({ mode: 'guest', step: 'idle', address: '', email: '', error: '' });
    localStorage.setItem('lighthouse_mode', 'guest');
    if (ready) { await fund(); await refresh(); }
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
      try { await startPollar(); } finally { setAuth({ checked: true }); }
      await fund();
      ready = true;
      await refresh();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
      setAuth({ checked: true });
    }
    setInterval(refresh, 8000);
  }

  async function recordMarks(packed) {
    if (!ready || sending || state.marks_done) return;
    sending = true;
    try {
      await send('record_marks', new SDK.Address(addr()).toScVal(), u32(packed));
      state.error = '';
      sending = false;
      await refresh();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
    } finally {
      sending = false;
    }
  }

  // Buys a decoration at today's price. Waits for a write in flight instead of dropping the purchase.
  async function buyDecor(day, index, paid) {
    for (let i = 0; i < 20 && sending; i++) await new Promise((ok) => setTimeout(ok, 1000));
    if (!ready || sending) return;
    sending = true;
    try {
      await send('buy_decor', new SDK.Address(addr()).toScVal(), u32(day), u32(index), u32(paid));
      state.error = '';
      sending = false;
      await refresh();
    } catch (e) {
      state.error = String(e.message || e).slice(0, 160);
    } finally {
      sending = false;
    }
  }

  // Fixes the rate of a day that has none (anyone may call roll_rate). Skipped while another write is in flight;
  // an oracle without a fresh price is not an error for the player.
  async function rollRate(day) {
    if (!ready || sending) return;
    sending = true;
    try {
      await send('roll_rate', u32(day));
      sending = false;
      await refresh();
    } catch (_) {
      /* no fresh oracle price yet: the game asks again later */
    } finally {
      sending = false;
    }
  }

  window.StellarWorld = {
    signIn,
    verifyCode,
    signOut,
    recordMarks,
    rollRate,
    buyDecor,
    snapshot() {
      const next = state.start + state.day * state.dayLen;
      state.next_in = state.start ? Math.max(0, next - Math.floor(Date.now() / 1000)) : 0;
      return JSON.stringify(state);
    },
    async recordNight(day, choiceIndex) {
      if (!ready || sending) return;
      sending = true;
      try {
        await send('play_night', new SDK.Address(addr()).toScVal(), u32(day), u32(choiceIndex));
        state.played[String(day)] = choiceIndex;
        state.error = '';
        await refresh();
      } catch (e) {
        state.error = String(e.message || e).slice(0, 160);
      } finally {
        sending = false;
      }
    },
  };
  boot();
})();
