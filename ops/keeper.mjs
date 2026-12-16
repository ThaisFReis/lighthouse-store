#!/usr/bin/env node
// Season operator for the Lighthouse Store world contract (Stellar testnet).
//
//   ADMIN_SECRET=S... node keeper.mjs start [--day-len 300] [--delay 60]
//   ADMIN_SECRET=S... node keeper.mjs run
//   node keeper.mjs status
//
// `start` seals the omen of every day of the season (commit) and sets the clock (init).
// `run` reveals each day's omen when that world day begins. The omens and salts live in
// season.json, which stays private to the operator until each day is revealed.
import { createHash, randomBytes } from 'node:crypto';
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
const DAYS = 7;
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

// day (4 bytes BE) | omen (4 bytes BE) | salt (32 bytes), hashed with SHA-256: the contract's preimage.
function commitment(day, omen, salt) {
  const head = Buffer.alloc(8);
  head.writeUInt32BE(day, 0);
  head.writeUInt32BE(omen, 4);
  return createHash('sha256').update(Buffer.concat([head, salt])).digest();
}

async function start() {
  const kp = adminKeypair();
  const dayLen = Number(arg('day-len', 300));
  const delay = Number(arg('delay', 60));
  const startAt = Math.floor(Date.now() / 1000) + delay;
  const season = { contract: cfg.contract, start: startAt, dayLen, days: DAYS, omens: [], salts: [], commits: [] };
  for (let d = 1; d <= DAYS; d++) {
    const omen = randomBytes(1)[0] % OMENS;
    const salt = randomBytes(32);
    season.omens.push(omen);
    season.salts.push(salt.toString('hex'));
    season.commits.push(commitment(d, omen, salt).toString('hex'));
  }
  writeFileSync(seasonFile, JSON.stringify(season, null, 2));
  console.log('init  ', await send(kp, 'init', new Address(kp.publicKey()).toScVal(), u64(startAt), u64(dayLen), u32(DAYS)));
  for (let d = 1; d <= DAYS; d++) {
    console.log(`commit day ${d}`, await send(kp, 'commit', u32(d), bytes(Buffer.from(season.commits[d - 1], 'hex'))));
  }
  console.log(`season starts at ${new Date(startAt * 1000).toISOString()}, ${dayLen}s per world day`);
}

async function run() {
  const kp = adminKeypair();
  const season = JSON.parse(readFileSync(seasonFile, 'utf8'));
  for (let d = 1; d <= season.days; d++) {
    const at = (season.start + (d - 1) * season.dayLen) * 1000;
    const wait = at - Date.now();
    if (wait > 0) {
      console.log(`waiting ${Math.ceil(wait / 1000)}s for world day ${d}`);
      await sleep(wait + 2000);
    }
    const already = await read('omen_of', u32(d));
    if (already !== undefined && already !== null) {
      console.log(`day ${d} already revealed: omen ${already}`);
      continue;
    }
    for (let attempt = 0; attempt < 5; attempt++) {
      try {
        console.log(`reveal day ${d} omen ${season.omens[d - 1]}`, await send(kp, 'reveal', u32(d), u32(season.omens[d - 1]), bytes(Buffer.from(season.salts[d - 1], 'hex'))));
        break;
      } catch (e) {
        console.log(`day ${d} attempt ${attempt + 1}: ${e.message}`);
        await sleep(4000);
      }
    }
  }
  console.log('season complete');
}

async function status() {
  const c = await read('config');
  const day = await read('current_day');
  console.log('config', JSON.stringify(c, (k, v) => (typeof v === 'bigint' ? Number(v) : v)));
  console.log('current_day', day);
  for (let d = 1; d <= DAYS; d++) {
    const o = await read('omen_of', u32(d));
    console.log(`day ${d}: omen ${o ?? 'sealed'}`);
  }
}

const cmd = process.argv[2];
({ start, run, status }[cmd] ?? (() => { console.log('usage: keeper.mjs start|run|status'); }))().catch((e) => { console.error(e.message); process.exit(1); });
