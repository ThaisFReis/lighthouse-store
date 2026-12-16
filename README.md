# The Lighthouse Store (Armazém do Farol)

A cozy shop at the foot of a lighthouse, with a dark side. By day you buy from the supplier, set the
window display and serve villagers. At night the whole coast faces the same dilemma, and the shop
remembers what you chose. Built for **Stellar Hacks: Full Orbit**.

- Godot 4.7 (GDScript), exported to the web. Bilingual: pt-BR and English.
- A Soroban contract keeps the **world clock** and the **shared night event** on Stellar testnet.
- Playable offline: a local backend simulates the same clock and commit-reveal.

## How the chain is used

The season is 7 "world days". An on-chain counter advances by a clock (24 h in production, a few
minutes in demo mode). You can play up to the current world day, never beyond it, and missed
nights can be caught up without punishment.

Each day's event ("omen": which good is scarce) is drawn ahead of time and **sealed** with a
commitment `sha256(day u32 BE | omen u32 BE | salt 32 bytes)`. The operator reveals it when that
world day begins, and the contract checks it against the commitment. So the draw cannot be changed
once set, and the game shows "verified" next to the day. The player's night choice is recorded
on-chain (`play_night`, once per player per day).

Luck lives only in the shared night event, never in item drops. There is no prize pot and no
pay-to-skip. Testnet only.

| Piece | Where |
| --- | --- |
| Contract (Rust, soroban-sdk 30) | `contracts/world` |
| Game (Godot) | `game` |
| Browser bridge to the contract | `web/chain.js` |
| Season operator (commit / reveal) | `ops/keeper.mjs` |
| Web export | `web` |

Deployed on testnet: contract `CCGLHZ5KL5VS6W346525LYSBIQOAZNYS7WRCSVX2JDONSYFCOMSODC4V`
([view](https://lab.stellar.org/r/testnet/contract/CCGLHZ5KL5VS6W346525LYSBIQOAZNYS7WRCSVX2JDONSYFCOMSODC4V)).
Deploy tx: `2eb63b402126fd7a568c3c36324780d5fbdd32272755149141dec9186c4d9e46`.
That season used 300-second world days, so it has already ended. `init` runs once per contract:
for a new season, deploy a new instance (below).

## Run it

Needs Godot 4.7 with web export templates.

```bash
godot --path game                 # play locally (local backend)
godot --headless --path game --script res://tests/smoke_test.gd   # 40 simulated seasons
cd contracts/world && cargo test  # 9 contract tests
```

Web build, with the testnet option enabled:

```bash
godot --headless --path game --export-release Web ../web/index.html
cd web && python3 -m http.server 8765    # open http://127.0.0.1:8765
```

Choose "Stellar testnet" on the title screen. The page creates a guest key in `localStorage` and
funds it with friendbot.

## Run your own season

Needs stellar-cli 30+ (soroban-sdk 30 will not build with older versions) and Node 22+.

```bash
cd contracts/world && stellar contract build
stellar contract deploy --wasm target/wasm32v1-none/release/world.wasm --source <identity> --network testnet
# put the new contract ID in ops/deployment.json and web/config.json
cd ops && npm install
export ADMIN_SECRET=<secret of the operator identity>
node keeper.mjs start --day-len 120 --delay 60    # seals 7 days; use 86400 for real days
node keeper.mjs run                                # reveals each day when it begins
node keeper.mjs status
node test-bridge.mjs                               # runs web/chain.js against the contract
```

## What is mocked or not built (declared)

- **Local backend**: simulated clock and commit-reveal, same preimage as the contract. Used offline.
- **Market peers**: the afternoon "other shops" offers are simulated. They are not other players and
  there is no order book integration yet.
- **Guest key**: the browser uses a throw-away friendbot-funded key. Passkey smart accounts and a
  fee relayer are the production path and are not built.
- **Operator**: one admin key commits and reveals. A single operator is a trust assumption; the
  commit-reveal only guarantees the draw cannot be altered after sealing.
- **Skip the wait** button exists only in local mode, for demos.
- Art is procedural (drawn in code); there is no audio yet.

## Verified

- Contract: 9 unit tests pass.
- Game logic: 4,840 checks across 40 random seasons, all three endings reachable, every day's omen
  verified against its commitment, save/load round trip.
- Testnet: deployed, 7 commitments sealed, reveals checked on-chain, `play_night` recorded from the
  browser bridge, web export loads and detects the bridge.
