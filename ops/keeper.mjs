#!/usr/bin/env node
// Season operator for the Lighthouse Store world contract (Stellar testnet).
//
//   ADMIN_SECRET=S... node keeper.mjs init [--day-len 86400] [--delay 60]   (first season of a fresh contract)
//   ADMIN_SECRET=S... node keeper.mjs run [--once] [--gap 90]            (reveals all days at the opening; rolls rates; starts new seasons)
//   ADMIN_SECRET=... node keeper.mjs set-oracle [ADDRESS]            (price oracle for the decoration store; default: deployment.json "oracle")
//   node keeper.mjs status
//
// `init` sets the clock of season 1 and seals the omen of every day (commit).
// `run` reveals the omens of all seven days when the season opens, rolls the day rate of every rate day
// of the 30-day window and, when the window closes, starts the next season on the same contract. Omens and salts live in season.json, private to the operator.
import { randomBytes } from 'node:crypto';
import { commitment } from './commitment.mjs';
import { daysToRoll, isSoftRollError, rateLine } from './decor.mjs';
import { DAYS, WINDOW_DAYS, planKeeper, nextSeasonStart, keepGoing } from './season.mjs';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import * as sdk from '@stellar/stellar-sdk';

const { Keypair, Contract, TransactionBuilder, Networks, rpc, scValToNative, nativeToScVal, Address, xdr } = sdk;
const here = dirname(fileURLToPath(import.meta.url));
const cfg = JSON.parse(readFileSync(join(here, 'deployment.json'), 'utf8'));
const seasonFile = join(here, 'season.json');
const server = new rpc.Server(cfg.rpc);
const contract = new Contract(cfg.contract);
const OMENS = 4;

const arg = (name, fallback) => {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 ? process.argv[i + 1] : fallback;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function adminKeypair() {
  if (!process.env.ADMIN_SECRET) throw new Error('Set ADMIN_SECRET to the season operator secret key.');
  return Keypair.fromSecret(process.env.ADMIN_SECRET);
}

async function read(method, ...args) {
  const source = new sdk.Account(Keypair.random().publicKey(), '0');
  const tx = new TransactionBuilder(source, { fee: '100', networkPassphrase: Networks.TESTNET })
    .addOperation(contract.call(method, ...args)).setTimeout(30).build();
  const sim = await server.simulateTransaction(tx);
  if (rpc.Api.isSimulationError(sim)) throw new Error(`${method}: ${sim.error}`);
  return sim.result ? scValToNative(sim.result.retval) : undefined;
}

async function send(kp, method, ...args) {
  const account = await server.getAccount(kp.publicKey());
  let tx = new TransactionBuilder(account, { fee: '100000', networkPassphrase: Networks.TESTNET })
    .addOperation(contract.call(method, ...args)).setTimeout(60).build();
  tx = await server.prepareTransaction(tx);
  tx.sign(kp);
  const sent = await server.sendTransaction(tx);
  if (sent.status === 'ERROR') throw new Error(`${method}: ${JSON.stringify(sent.errorResult)}`);
  for (let i = 0; i < 40; i++) {
    const res = await server.getTransaction(sent.hash);
    if (res.status === 'SUCCESS') return sent.hash;
    if (res.status === 'FAILED') throw new Error(`${method} failed: ${sent.hash}`);
    await sleep(1500);
  }
  throw new Error(`${method} timed out: ${sent.hash}`);
}

const u32 = (n) => nativeToScVal(n, { type: 'u32' });
const u64 = (n) => nativeToScVal(BigInt(n), { type: 'u64' });
const bytes = (buf) => xdr.ScVal.scvBytes(buf);
const nowSec = () => Math.floor(Date.now() / 1000);

// season.json keeps the private omens and salts of each season: { "<season>": { omens, salts, commits } }.
function loadSeasons() {
  return existsSync(seasonFile) ? JSON.parse(readFileSync(seasonFile, 'utf8')) : {};
}

function saveSeasons(all) {
  writeFileSync(seasonFile, JSON.stringify(all, null, 2));
}

// Draws the omens of a season and writes them down, once.
function drawSeason(season, days) {
  const all = loadSeasons();
  if (!all[season]) {
    const entry = { omens: [], salts: [], commits: [] };
    for (let d = 1; d <= days; d++) {
      const omen = randomBytes(1)[0] % OMENS;
      const salt = randomBytes(32);
      entry.omens.push(omen);
      entry.salts.push(salt.toString('hex'));
      entry.commits.push(commitment(d, omen, salt).toString('hex'));
    }
    all[season] = entry;
    saveSeasons(all);
  }
  return all[season];
}

// Seals every day of a season on chain.
async function sealSeason(kp, season, days) {
  const entry = drawSeason(season, days);
  for (let d = 1; d <= days; d++) {
    const sealed = await read('commitment', u32(season), u32(d));
    if (sealed) continue;
    try {
      console.log(`season ${season} commit day ${d}`, await send(kp, 'commit', u32(d), bytes(Buffer.from(entry.commits[d - 1], 'hex'))));
    } catch (e) {
      console.log(`season ${season} day ${d} not sealed: ${e.message}`);
    }
  }
}

// Fixes the day rate of every started day that has none (decoration store prices). Never fatal: an old
// contract without the store, or an oracle that has no fresh price yet, is only logged.
async function rollRates(kp, conf) {
  const season = Number(conf.season);
  const rolled = new Set();
  try {
    for (let d = 1; d <= WINDOW_DAYS; d++) {
      const r = await read('rate_of', u32(season), u32(d));
      if (r !== undefined && r !== null) rolled.add(d);
    }
    const due = daysToRoll({ start: Number(conf.start), dayLen: Number(conf.day_len), window: WINDOW_DAYS }, nowSec(), rolled);
    for (const d of due) {
      await send(kp, 'roll_rate', u32(d));
      const ref = await read('rate_ref', u32(season));
      const rate = await read('rate_of', u32(season), u32(d));
      console.log(`season ${season} ${rateLine(d, rate, ref)}`);
    }
  } catch (e) {
    console.log(`rates not rolled${isSoftRollError(e.message) ? ' yet' : ''}: ${e.message}`);
  }
}

async function setOracle() {
  const kp = adminKeypair();
  const addr = process.argv[3] ?? cfg.oracle;
  if (!addr) throw new Error('Give the oracle contract address or set "oracle" in deployment.json.');
  console.log('set_oracle', addr, await send(kp, 'set_oracle', new Address(addr).toScVal()));
}

// First season of a fresh contract.
async function init() {
  const kp = adminKeypair();
  const dayLen = Number(arg('day-len', 86400));
  const delay = Number(arg('delay', 60));
  const startAt = nowSec() + delay;
  console.log('init', await send(kp, 'init', new Address(kp.publicKey()).toScVal(), u64(startAt), u64(dayLen), u32(DAYS)));
  await sealSeason(kp, 1, DAYS);
  console.log(`season 1 opens at ${new Date(startAt * 1000).toISOString()}; rate day ${dayLen}s, window ${WINDOW_DAYS} rate days`);
}

// Runs forever: reveals the seven days when a season opens, rolls the day rates and starts the next
// season when the 30-day window closes.
async function run() {
  const kp = adminKeypair();
  const gap = Number(arg('gap', 90));
  await keepGoing(async () => {
    const conf = await read('config');
    const season = Number(conf.season);
    const dayLen = Number(conf.day_len);
    const days = Number(conf.days);
    const all = loadSeasons();
    if (!all[season]) console.log(`no local omens for season ${season}: it cannot be revealed by this keeper`);
    else await sealSeason(kp, season, days);
    const revealed = new Set();
    const rolled = new Set();
    for (let d = 1; d <= days; d++) {
      const o = await read('omen_of', u32(season), u32(d));
      if (o !== undefined && o !== null) revealed.add(d);
    }
    for (let d = 1; d <= WINDOW_DAYS; d++) {
      const r = await read('rate_of', u32(season), u32(d)).catch(() => null);
      if (r !== undefined && r !== null) rolled.add(d);
    }
    if (!all[season]) for (let d = 1; d <= days; d++) revealed.add(d); // nothing this keeper can reveal
    const plan = planKeeper({ start: conf.start, dayLen, days }, nowSec(), { revealed, rolled });
    for (const d of plan.reveal) {
      const entry = all[season];
      for (let attempt = 0; attempt < 5; attempt++) {
        try {
          console.log(`season ${season} reveal day ${d} omen ${entry.omens[d - 1]}`, await send(kp, 'reveal', u32(d), u32(entry.omens[d - 1]), bytes(Buffer.from(entry.salts[d - 1], 'hex'))));
          break;
        } catch (e) {
          console.log(`season ${season} day ${d} attempt ${attempt + 1}: ${e.message}`);
          await sleep(4000);
        }
      }
    }
    if (plan.roll.length) await rollRates(kp, conf);
    if (plan.newSeason) {
      if (process.argv.includes('--once')) return 'stop';
      // written down before the season exists: if the answer to new_season is lost, it can still be revealed
      drawSeason(season + 1, days);
      // The ledger clock trails the wall clock by a few seconds, so retry while the window is "not over" yet.
      for (let attempt = 0; ; attempt++) {
        try {
          console.log('new_season', await send(kp, 'new_season', u64(nextSeasonStart(nowSec(), gap)), u64(dayLen), u32(days)));
          break;
        } catch (e) {
          if (attempt >= 8) throw e;
          console.log(`new_season attempt ${attempt + 1}: ${e.message}`);
          await sleep(6000);
        }
      }
      await sealSeason(kp, season + 1, days);
      console.log(`season ${season + 1} sealed`);
      return;
    }
    if (process.argv.includes('--once')) return 'stop';
    console.log(`season ${season}: next check in ${plan.sleep}s`);
    await sleep(plan.sleep * 1000);
  }, { sleep, log: console.log, once: process.argv.includes('--once') });
  console.log('stopped');
}

async function status() {
  const c = await read('config');
  const day = await read('current_day');
  const season = Number(c.season);
  console.log('config', JSON.stringify(c, (k, v) => (typeof v === 'bigint' ? Number(v) : v)));
  console.log('current_day', day);
  for (let d = 1; d <= Number(c.days); d++) {
    const o = await read('omen_of', u32(season), u32(d));
    console.log(`day ${d}: omen ${o ?? 'sealed'}`);
  }
  try {
    const ref = await read('rate_ref', u32(season));
    console.log('rate reference', ref === undefined || ref === null ? 'not set' : String(ref));
    for (let d = 1; d <= WINDOW_DAYS; d++) {
      const r = await read('rate_of', u32(season), u32(d));
      if (r !== undefined && r !== null) console.log(rateLine(d, r, ref));
    }
  } catch (e) {
    console.log('rates: this contract has no decoration store');
  }
  console.log('marks summary', JSON.stringify(await read('marks_summary', u32(season)), (k, v) => (typeof v === 'bigint' ? Number(v) : v)));
}

const cmd = process.argv[2];
({ init, run, status, 'set-oracle': setOracle }[cmd] ?? (() => { console.log('usage: keeper.mjs init|run [--once]|set-oracle [ADDRESS]|status'); return Promise.resolve(); }))().catch((e) => { console.error(e.message); process.exit(1); });
