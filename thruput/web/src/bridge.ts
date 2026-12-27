// The bridge the game uses for the town works (T-088). Built into web/thruput.js and loaded only when a player opens
// the panel. It signs with its own throw-away key; nothing of value is at stake.
import {
  addressFromBase58, createPubkeyAccount, createThruputClient, createWalletClient, Ed25519Signer,
  futurenet, gasAmount, getContract, toBase58,
} from "@thruputchain/client";
import { Works, works as worksEvents } from "./works.js";

const REFRESH_MS = 1200;
const EXPIRY_BLOCKS = 5n; // about 10 s on Futurenet: a donation not taken within this many blocks can never be taken
const AFTER_RELOAD_MS = 45000; // a donation sent before a reload may still be on its way
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
type Result = { pending: boolean; ok?: boolean };

const w = window as any;
const state = {
  status: "loading", round: 0, left: 0, raised: 0, mine: 0, rounds: 40,
  results: {} as Record<string, Result>,
  feed: [] as { who: string; amount: number; you: boolean }[],
  top: [] as { who: string; total: number; you: boolean }[],
  givers: 0,
  rank: 0,
};

function seed(): Uint8Array {
  const saved = localStorage.getItem("lighthouse_thruput_seed");
  if (saved) return Uint8Array.from(JSON.parse(saved));
  const s = crypto.getRandomValues(new Uint8Array(32));
  localStorage.setItem("lighthouse_thruput_seed", JSON.stringify([...s]));
  return s;
}

async function start() {
  const contract = addressFromBase58(w.LighthouseTownContract);
  const client = await createThruputClient({ cluster: futurenet() });
  const account = createPubkeyAccount({ signer: Ed25519Signer.fromSeed(seed()) });
  const wallet = createWalletClient({ client, account });
  const works = getContract({ binding: Works.v0_1, address: contract, client });
  const me = account.address;
  let funded = false;
  let last = 0;
  let reading: Promise<void> | null = null;

  const mineOf = async (round: number, minStateBlockHeight?: bigint) =>
    Number((await works.donatedBy.view({ args: { round: BigInt(round), who: me }, minStateBlockHeight })).value);

  // The wall and the ranking: every gift the RPC still keeps, read once and then only what is new.
  const gifts = new Map<string, { round: number; who: string; amount: number; block: bigint; seq: number }>();
  let readUpTo: bigint | undefined;
  const mineName = toBase58(me);
  const short = (a: string) => `${a.slice(0, 4)}…${a.slice(-3)}`;

  const readGifts = async () => {
    const query = { event: worksEvents.v0_1.implementation.Given, addresses: [contract] as const, limit: 200 };
    let page = await client.getContractEvents({
      ...query,
      start: { order: "ascending", anchor: readUpTo === undefined ? { kind: "atBeginning" } : { kind: "atHeight", blockHeight: readUpTo as any } },
    } as any);
    for (;;) {
      for (const e of page.events as any[]) {
        gifts.set(`${toBase58(e.transactionHash)}:${e.sequenceNumber}`, {
          round: Number(e.topics.round), who: toBase58(e.fields.giver), amount: Number(e.fields.amount),
          block: BigInt(e.blockHeight), seq: Number(e.sequenceNumber),
        });
        if (readUpTo === undefined || BigInt(e.blockHeight) > readUpTo) readUpTo = BigInt(e.blockHeight);
      }
      if (!page.nextCursor) break;
      page = await client.getContractEvents({ ...query, cursor: page.nextCursor } as any);
    }
  };

  const wall = (round: number) => {
    const all = [...gifts.values()].sort((a, b) => (a.block === b.block ? b.seq - a.seq : a.block < b.block ? 1 : -1));
    state.feed = all.slice(0, 5).map((g) => ({ who: short(g.who), amount: g.amount, you: g.who === mineName }));
    const totals = new Map<string, number>();
    for (const g of all) if (g.round === round) totals.set(g.who, (totals.get(g.who) ?? 0) + g.amount);
    const ranked = [...totals].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
    state.givers = ranked.length;
    state.rank = ranked.findIndex(([who]) => who === mineName) + 1;
    state.top = ranked.slice(0, 3).map(([who, total]) => ({ who: short(who), total, you: who === mineName }));
  };

  const read = async (minStateBlockHeight?: bigint) => {
    const current = (await works.current.view({ args: undefined, minStateBlockHeight })).value;
    const round = Number(current);
    if (round < state.rounds) {
      const at = { args: { round: current }, minStateBlockHeight };
      const [left, raised, mine] = await Promise.all([works.left.view(at), works.raised.view(at), mineOf(round, minStateBlockHeight)]);
      Object.assign(state, { round, left: Number(left.value), raised: Number(raised.value), mine, status: "ready" });
    } else {
      Object.assign(state, { round, left: 0, raised: 0, mine: 0, status: "ready" });
    }
    // the wall is extra: if the events cannot be read, the count above still stands
    await readGifts().catch((e) => console.warn("town wall:", String(e?.message ?? e)));
    wall(round);
  };

  const refresh = (minStateBlockHeight?: bigint) => {
    last = Date.now();
    reading = read(minStateBlockHeight)
      .catch(() => { state.status = "error"; })
      .finally(() => { reading = null; });
    return reading;
  };

  // The chain's own record decides. If it cannot be read, the result is left out and asked for again later.
  const decide = async (key: string, round: number, before: number, amount: number) => {
    try {
      const mine = await mineOf(round);
      await refresh();
      state.results[key] = { pending: false, ok: mine >= before + amount };
    } catch {
      delete state.results[key];
    }
  };

  w.LighthouseTown = {
    snapshot() {
      if (!reading && Date.now() - last > REFRESH_MS) void refresh();
      return JSON.stringify(state);
    },
    async donate(key: string, round: number, amount: number) {
      if (state.results[key]) return;
      state.results[key] = { pending: true };
      let before = 0;
      let expiry = 0n;
      try {
        before = await mineOf(round);
        if (!funded) {
          await wallet.requestAirdrop();
          funded = true;
        }
        const call = Works.v0_1.donate.call({
          address: contract, gasLimit: gasAmount(5_000_000n), args: { round: BigInt(round), amount: BigInt(amount) },
        });
        expiry = (await client.getChainTip()).blockHeight + EXPIRY_BLOCKS;
        const { receipt } = await wallet.executeCallsAndWait(
          { calls: [call], gasLimit: gasAmount(10_000_000n), blockExpiryHeight: expiry as any },
          { timeoutMs: 6000 },
        );
        await refresh(receipt.blockHeight);
        state.results[key] = { pending: false, ok: true };
      } catch {
        // Refused (the work filled first) and lost look the same here. Past the expiry block the donation can no
        // longer be taken, so what the chain says then is final.
        while (expiry > 0n && (await client.getChainTip().then((t) => t.blockHeight, () => 0n)) <= expiry) await sleep(1000);
        await decide(key, round, before, amount);
      }
    },
    check(key: string, round: number, before: number, amount: number) {
      if (state.results[key]) return;
      state.results[key] = { pending: true };
      setTimeout(() => void decide(key, round, before, amount), AFTER_RELOAD_MS);
    },
  };
  await refresh();
}

start().catch(() => { w.__town = "error"; });
