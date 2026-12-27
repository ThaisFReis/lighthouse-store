// T-087 feasibility spike: can a plain web page sign and write to the village contract on Futurenet?
import {
  addressFromBase58, createPubkeyAccount, createThruputClient, createWalletClient, Ed25519Signer,
  futurenet, gasAmount, getContract, toBase58,
} from "@thruputchain/client";
import { Village } from "./village.js";

const CONTRACT = addressFromBase58("5x7F7HP9QaxP9rZTXjuet6pHDW7JnGJaBn6PAhVwrH88");
const out = document.getElementById("out")!;
const log = (s: string) => { out.textContent += s + "\n"; console.log(s); };

function seed(): Uint8Array {
  const saved = localStorage.getItem("thruput_spike_seed");
  if (saved) return Uint8Array.from(JSON.parse(saved));
  const s = crypto.getRandomValues(new Uint8Array(32));
  localStorage.setItem("thruput_spike_seed", JSON.stringify([...s]));
  return s;
}

async function run() {
  out.textContent = "";
  const work = BigInt(new URLSearchParams(location.search).get("work") ?? "0");
  const t0 = performance.now();
  const step = (name: string) => log(`${name} (+${Math.round(performance.now() - t0)} ms)`);
  const client = await createThruputClient({ cluster: futurenet() });
  const account = createPubkeyAccount({ signer: Ed25519Signer.fromSeed(seed()) });
  const wallet = createWalletClient({ client, account });
  const me = account.address;
  const village = getContract({ binding: Village.v0_1, address: CONTRACT, client });
  step(`connected, account ${toBase58(me)}`);

  await wallet.requestAirdrop();
  step("funded");

  const send = async (call: any) => {
    const { receipt } = await wallet.executeCallsAndWait({ calls: [call], gasLimit: gasAmount(10_000_000n) });
    return receipt.blockHeight;
  };
  const read = async (minStateBlockHeight?: bigint) => {
    const at = { args: { work }, minStateBlockHeight };
    const [left, raised] = await Promise.all([village.left.view(at), village.raised.view(at)]);
    return { left: left.value, raised: raised.value };
  };
  const opts = { address: CONTRACT, gasLimit: gasAmount(5_000_000n) };

  if ((await village.coinsOf.view({ args: { who: me } })).value === 0n) {
    await send(Village.v0_1.claimCoins.call({ ...opts, args: undefined }));
    step("claimed coins");
  }
  const before = await read();
  log(`work ${work}: raised ${before.raised}, left ${before.left}`);
  if (before.left > 0n) {
    const h = await send(Village.v0_1.donate.call({ ...opts, args: { work, amount: 1n } }));
    const after = await read(h);
    step(`donated 1 in block ${h}: raised ${after.raised}, left ${after.left}`);
  }

  // a donation bigger than what is left must be refused; the page tells why by reading the state
  const now = await read();
  try {
    await send(Village.v0_1.donate.call({ ...opts, args: { work, amount: now.left + 1n } }));
    log("RESULT overfill: ACCEPTED (bad)");
  } catch (e: any) {
    const seen = await read();
    step(`refused: ${String(e?.message ?? e).slice(0, 200)}`);
    log(`RESULT overfill: refused, raised ${seen.raised}, left ${seen.left}`);
  }
  log("RESULT done");
}

const go = () => run().catch((e) => log("FAILED: " + String(e?.message ?? e).slice(0, 300)));
document.getElementById("run")!.addEventListener("click", go);
if (new URLSearchParams(location.search).has("auto")) go();
