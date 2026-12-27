// Load test for the storage pattern of the town works (T-089), on the bench contract `thruput/load`.
// It signs every transaction first, fires them together and then counts, from the receipts, what each block took.
//
//   npm run build:stress && node dist/stress.mjs <contract> <accounts> <mode> <size> [<size> ...]
//   mode: give (amount 1, mergeable) | plain (same amount) | plainmix (different amounts)
//
// Futurenet is a shared test network: the run stops at the first level where more than 5% of the submissions fail.
import {
  addressFromBase58, createPubkeyAccount, createThruputClient, createWalletClient, Ed25519Signer,
  futurenet, gasAmount, getContract, sendTransaction, toBase58,
} from "@thruputchain/client";
import { Load } from "./load.js";

const [address, accountsArg, mode, ...sizes] = process.argv.slice(2);
if (!address || !mode || sizes.length === 0) throw new Error("usage: stress.mjs <contract> <accounts> <mode> <size>...");
const contract = addressFromBase58(address);
const client = await createThruputClient({ cluster: futurenet() });
const load = getContract({ binding: Load.v0_1, address: contract, client });

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function pool<T, U>(items: T[], width: number, f: (x: T, i: number) => Promise<U>) {
  const out: PromiseSettledResult<U>[] = new Array(items.length);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(width, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      try { out[i] = { status: "fulfilled", value: await f(items[i]!, i) }; }
      catch (reason) { out[i] = { status: "rejected", reason }; }
    }
  }));
  return out;
}
const firstError = (rs: PromiseSettledResult<unknown>[]) => {
  const bad = rs.find((r) => r.status === "rejected") as PromiseRejectedResult | undefined;
  return bad ? String(bad.reason?.message ?? bad.reason).slice(0, 200) : "";
};

const wallets = Array.from({ length: Number(accountsArg) }, () => {
  const seed = crypto.getRandomValues(new Uint8Array(32));
  return createWalletClient({ client, account: createPubkeyAccount({ signer: Ed25519Signer.fromSeed(seed) }) });
});
const funded = await pool(wallets, 8, (w) => w.requestAirdrop());
const ready = wallets.filter((_, i) => funded[i]!.status === "fulfilled");
console.log(JSON.stringify({ accounts: wallets.length, funded: ready.length, fundingError: firstError(funded) }));
if (ready.length < wallets.length * 0.9) process.exit(1);

const view = async () => {
  const m = mode === "give" ? await load.total.view({ args: undefined }) : await load.plainTotal.view({ args: undefined });
  return Number(m.value);
};

for (const size of sizes.map(Number)) {
  const items = Array.from({ length: size }, (_, i) => i);
  const t0 = performance.now();
  // one expiry for the whole level, so signing does not read the chain tip once per transaction
  const blockExpiryHeight = ((await client.getChainTip()).blockHeight + 900n) as any;
  const signed = await pool(items, 50, async (i) => {
    const wallet = ready[i % ready.length]!;
    const amount = BigInt(mode === "plainmix" ? i + 1 : 1);
    const method = mode === "give" ? Load.v0_1.give : Load.v0_1.givePlain;
    const call = method.call({ address: contract, gasLimit: gasAmount(2_000_000n), args: { amount } });
    const tx = await wallet.prepareExecution({ invocation: call.invocation, gasLimit: gasAmount(4_000_000n), blockExpiryHeight });
    return wallet.signTransaction(tx);
  });
  const txs = signed.flatMap((r) => (r.status === "fulfilled" ? [r.value] : []));
  const signedMs = performance.now() - t0;
  const before = await view();
  const startHeight = (await client.getChainTip()).blockHeight;
  const t1 = performance.now();
  const sent = await pool(txs, 200, (tx: any) => sendTransaction(client, tx));
  const submitMs = performance.now() - t1;
  const hashes = sent.flatMap((r) => (r.status === "fulfilled" ? [r.value] : []));

  // wait until the contract stops changing
  let last = before, changedAt = performance.now();
  while (performance.now() - changedAt < 20000) {
    await sleep(500);
    const now = await view().catch(() => last);
    if (now !== last) { last = now; changedAt = performance.now(); }
    if (mode === "give" && now - before >= hashes.length) break;
  }
  const landedMs = changedAt - t1;

  const receipts = await pool(hashes, 40, (h) => client.waitForTransactionReceipt(h, { timeoutMs: 4000 }));
  const blocks = new Map<string, number>();
  let succeeded = 0;
  for (const r of receipts) {
    if (r.status !== "fulfilled" || !r.value) continue;
    const v = r.value as any;
    if (v.execution?.result !== "return") continue;
    succeeded++;
    blocks.set(String(v.blockHeight), (blocks.get(String(v.blockHeight)) ?? 0) + 1);
  }
  const heights = [...blocks.keys()].map(BigInt).sort((a, b) => (a < b ? -1 : 1));
  const result = {
    mode, size, signed: txs.length, signError: firstError(signed), submitted: hashes.length, submitError: firstError(sent),
    inReceipts: succeeded, recorded: last - before,
    blocks: blocks.size, blockSpan: heights.length ? Number(heights.at(-1)! - heights[0]!) + 1 : 0,
    maxPerBlock: Math.max(0, ...blocks.values()), firstBlockAfterStart: heights.length ? Number(heights[0]! - startHeight) : null,
    signSeconds: +(signedMs / 1000).toFixed(1), submitSeconds: +(submitMs / 1000).toFixed(1), landedSeconds: +(landedMs / 1000).toFixed(1),
    sample: hashes[0] ? toBase58(hashes[0]) : "",
  };
  console.log(JSON.stringify(result));
  if (hashes.length < size * 0.95) { console.log("stopping: too many submissions failed"); break; }
}
