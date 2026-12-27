// Runs web/chain.js with a stand-in for the Pollar client: sign-in switches the playing address, a signature is
// confirmed only when a game action asked for it, and signing out goes back to the guest key. No transaction is sent.
// Usage: node test-account.mjs   (reads the deployed contract; needs network for the read-only calls)
import * as sdk from '@stellar/stellar-sdk';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const store = {};
const wallet = sdk.Keypair.random();
const log = [];
let authCb = null, confirmCb = null, authState = { step: 'idle' }, loggedIn = false;
class PollarClient {
  constructor(cfg) { log.push('client ' + (cfg.apiKey ? 'key' : 'nokey') + ' ' + new URL(cfg.oauthRedirectUri).pathname.split('/').pop()); }
  getAuthState() { return authState; }
  onAuthStateChange(cb) { authCb = cb; }
  onConfirmationRequest(cb) { confirmCb = cb; }
  getWallet() { return loggedIn ? { custody: 'internal', address: wallet.publicKey() } : null; }
  async createWallet() { return { custody: 'internal', address: wallet.publicKey() }; }
  getUserProfile() { return loggedIn ? { mail: 'player@example.com' } : null; }
  login() { loggedIn = true; authState = { step: 'authenticated' }; authCb(authState); }
  async logout() { loggedIn = false; authState = { step: 'idle' }; authCb(authState); }
  verifyEmailCode() {}
  // the SDK asks the page for a confirmation, then signs; here: remember what the page answered
  async signTx(xdr) {
    let answer = 'none';
    await new Promise((ok) => { confirmCb([{ id: 'x', confirm: () => { answer = 'confirm'; ok(); }, reject: () => { answer = 'reject'; ok(); } }]); setTimeout(ok, 50); });
    log.push('confirmation ' + answer);
    return { status: 'error', code: 'TEST_STOP' };
  }
}
const win = { StellarSdk: sdk, Pollar: { PollarClient }, location: { href: 'http://localhost:8765/index.html' } };
const cfg = { ...JSON.parse(readFileSync('deployment.json', 'utf8')), pollar_key: 'pub_testnet_test' };
const ctx = { window: win, URL, localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } },
  fetch: async (u) => u === 'config.json' ? { ok: true, json: async () => cfg } : fetch(u),
  setInterval: () => 0, setTimeout, console, Math, Date, JSON, Array, Number, String, Promise, Error, Object };
vm.createContext(ctx);
vm.runInContext(readFileSync('../web/chain.js', 'utf8'), ctx);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const snap = () => JSON.parse(win.StellarWorld.snapshot());
let fails = 0;
const check = (c, m) => { if (!c) { fails++; console.error('FAIL: ' + m); } else console.log('ok: ' + m); };
for (let i = 0; i < 60 && !(snap().ready && snap().omens.length); i++) await sleep(1500);
let s = snap();
const guest = s.player;
check(s.auth.available === true && s.auth.mode === 'guest', 'the page offers sign-in and starts as a guest');
check(s.auth.checked === true, 'the page says it has looked for a saved session, so the game can show the sign-in');
check(log[0] === 'client key login-done.html', 'the client gets the key and the small redirect page (' + log[0] + ')');
await win.StellarWorld.signIn('google');
for (let i = 0; i < 40 && snap().player === guest; i++) await sleep(500);
s = snap();
check(s.auth.mode === 'pollar' && s.player === wallet.publicKey() && s.auth.address === wallet.publicKey(), 'signing in switches the playing address to the wallet');
check(s.auth.email === 'player@example.com', 'the e-mail is shown to its owner only through the snapshot');
// a signature nobody asked for is rejected
confirmCb([{ id: 'y', confirm: () => log.push('WRONG confirm'), reject: () => log.push('unasked rejected') }]);
check(log.includes('unasked rejected') && !log.includes('WRONG confirm'), 'a confirmation with no game action behind it is rejected');
// a game action asks for a signature and the page confirms it
await win.StellarWorld.recordNight(1, 0);   // night 1 has no earlier night to wait for
check(log.includes('confirmation confirm'), 'a game action gets its confirmation');
check(/signing: TEST_STOP/.test(snap().error), 'a refused signature becomes a short error, not a crash (' + snap().error + ')');
await win.StellarWorld.signOut();
s = snap();
check(s.auth.mode === 'guest' && s.player === guest && s.auth.address === '', 'signing out returns to the guest key');
console.log(fails ? 'account bridge: ' + fails + ' failures' : 'account bridge: all ok');
process.exit(fails ? 1 : 0);
