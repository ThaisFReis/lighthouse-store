# The Lighthouse Store (Armazém do Farol)

A cozy shop at the foot of a lighthouse, with a dark side. By day you buy from the supplier, set
prices, haggle with villagers and decide where your coins go. At night the whole coast faces the
same dilemma, and the shop remembers what you chose. Built for **Stellar Hacks: Full Orbit**.

It is a game and a simulator. Coins, prices and rates are make-believe and compressed on purpose
(one world day stands for about a month in the text). Nothing here is financial advice, and nothing
has real value: the chain part runs on **Stellar testnet only**.

- Godot 4.7 (GDScript), exported to the web. Bilingual: pt-BR and English (the game picks the
  device language; Portuguese locales get pt-BR, everything else gets English; a button switches).
- A Soroban contract keeps the **world clock**, the **shared night event** and an opt-in
  **anonymous result** on Stellar testnet.
- Playable offline: a local backend simulates the same clock and commit-reveal.
- Live build (GitHub Pages): https://thaisfreis.github.io/lighthouse-store/ . The testnet mode only
  advances while the author's season operator is running (see "Trust model").

## What you play

Seven world days: morning (supplier, display, prices), afternoon (customers and haggling), night
(a choice with a cost), summary. Around that loop sit the money ideas the game lets you live and
write down in the "Caderno do Farol" notebook (nine of them: emergency reserve, compound interest,
inflation, scams and easy promises, liquidity, saving together, margin and average cost, planning,
risk and return). The game does not claim to measure learning.

## How the chain is used

The season is 7 "world days". An on-chain clock advances (24 h in real mode, 2 minutes in the demo
mode). You can play up to the current world day, never beyond it, and missed nights can be caught
up without punishment.

Each day's event ("omen": which good is scarce) is drawn ahead of time and **sealed** with a
commitment `sha256(day u32 BE | omen u32 BE | salt 32 bytes)`. A commitment cannot be added once its
day has started. The operator reveals the omen when that world day begins and the contract checks it
against the commitment; the game shows "verified" next to the day. The preimage is identical in Rust,
JavaScript and GDScript (golden vector test).

Your night choice is recorded on-chain (`play_night`, once per player per day), and after the night
the game shows how many players made the same choice. At the end of a season you may send four
yes/no marks about how you played (reserve before the surprises, vault day, fell for the scam) with
one button. Marks leave your device only then, are public and permanent, and are tied only to a
throw-away key.

Luck lives only in the shared night event, never in item drops. There is no prize pot and no
pay-to-skip.

| Piece | Where |
| --- | --- |
| Contract (Rust, soroban-sdk 30) | `contracts/world` |
| Game (Godot) | `game` |
| Browser bridge to the contract | `web/chain.js` |
| Season operator (commit / reveal / new season) | `ops/keeper.mjs` |
| Web export | `web` |
| Page publishing | `scripts/publish_pages.sh` |

Deployed on testnet (v2 contract): `CCDNQAO67KDYVGFXLPJJZX7OSPTLG2W2PNAYOJMAVK5GO76OE3DXS626`
([view](https://lab.stellar.org/r/testnet/contract/CCDNQAO67KDYVGFXLPJJZX7OSPTLG2W2PNAYOJMAVK5GO76OE3DXS626)),
first season started by init transaction `9f522a3911b7c6016a2b73fdc42107b70ab5586e1440f219166df48d9bdcddd5`
on 2026-12-16 with 120-second world days. The v1 contract from earlier in the week is abandoned.
Seasons roll on the same contract: when one ends, the operator calls `new_season`.

## Trust model

- **One operator.** A single admin key draws every omen, knows it before the day starts, seals it
  and reveals it. The commit-reveal guarantees that a revealed omen matches what was sealed and that
  nothing can be sealed after its day started. It does not make the operator impartial, and the
  operator can stop revealing.
- **Anyone can read the chain.** Counts per choice and the marks summary are public.
- **Guest key.** The browser makes a throw-away key and funds it with friendbot. There are no
  passkeys or fee relayer.
- **Testnet.** Coins in the game are not tokens. Nothing of value moves.

## Run it

Needs Godot 4.7 with web export templates.

```bash
godot --path game                 # play locally (local backend)
godot --headless --path game --script res://tests/smoke_test.gd   # 40 simulated seasons
cd contracts/world && cargo test  # contract tests
scripts/check.sh                  # every gate (needs stellar-cli 30 on PATH or STELLAR_CLI)
```

Web build with the testnet option:

```bash
godot --headless --path game --export-release Web ../web/index.html
cd web && python3 -m http.server 8765    # open http://127.0.0.1:8765
```

Choose "Details", then "Stellar testnet". The page creates a guest key in `localStorage`.

## Run your own season

Needs stellar-cli 30+ (soroban-sdk 30 will not build with older versions) and Node 22+.

```bash
cd contracts/world && stellar contract build
stellar contract deploy --wasm target/wasm32v1-none/release/world.wasm --source <identity> --network testnet
# put the new contract ID in ops/deployment.json and web/config.json
cd ops && npm ci
export ADMIN_SECRET=<secret of the operator identity>
node keeper.mjs init --day-len 120 --delay 60     # first season of a fresh contract (86400 for real days)
node keeper.mjs run                                # reveals each day and starts the next season
node keeper.mjs status
node test-bridge.mjs                               # runs web/chain.js against the contract
```

## What is mocked or not built (declared)

- **Local backend**: simulated clock and commit-reveal, same preimage as the contract. Used offline.
- **Villagers, customers and the Tide Broker**: scripted characters, not players. The village
  works and the Village Fund are simulated (villagers add coins on a fixed rule); the group pot
  dividend is a game rule paid by the game, not by other players.
- **Market peers**: the afternoon "other shops" offers are simulated.
- **Financial products**: vaults, the term vault and the pot are game mechanics with compressed
  rates. They are not real products, rates or advice.
- **Guest key**: throw-away key, no passkeys, no fee relayer.
- **Operator**: one admin key, run by the author on a personal machine. If it stops, testnet seasons
  stop advancing.
- **Skip the wait** button exists only in local mode, for demos.
- **Art and sound**: the scenes (title, prologue, shop shelf, stock room, supplier dock, village
  works, vault, term vault, notebook desk), the character portraits and the interface pieces are
  AI-generated images (see "Art provenance"); the rest of the interface is drawn in code. There is
  no audio in this build.
- **Project Thruput experiment** (`thruput/`): a separate prototype of the village fund on Project
  Thruput, a parallel-execution preview on Futurenet. It is not used by the game. See "Thruput
  experiment" below.

## What the checks are

`scripts/check.sh` runs formatting, lint, build, 19 contract tests and 20 Godot test scripts with
6,807 headless checks at the time of writing (4,840 of them in the smoke test, which plays 40
random seasons). Most are range invariants of the local backend (cash never negative, the
commitment verifies, save/load round trips, savings never return less than the principal apart
from the documented exit fees). They are not independent oracles and do not prove the game is
balanced or fun. Balance was checked with scripted strategies, not with human players.

## Prior work read

- PigFi, a savings and financial-education app for Brazilian families on Stellar: README and listing
  read on 2026-12-16 (`github.com/ChatPay-Go-Labs-Oficial/SmartPig_Stellar-37o`, `stellarlight.xyz/project/pigfi`).
- Vaquita, gamified savings pools with early-withdrawal penalties: SCF, Devfolio and ETHGlobal pages
  read on 2026-12-16. The "Vaquinha do farol" here is our own design for a game and shares no code.

## Thruput experiment

`thruput/` holds a Thruput contract (Rust to RV32, thruput-sdk 0.64.0, CLI 0.48.0) that rebuilds the
village fund as a prototype: works with a fixed cost, a group pot with a per-player cap, a pot
dividend and a term vault. It runs on Futurenet, a shared preview network that can be reset, and
Soroban contracts do not run on it unchanged, so the playable game keeps using the Soroban contract
above. The prototype has 11 native and 11 RV32 tests. On 2026-12-17, from one client machine through
the public RPC, 20, 50 and 100 players each sent one transaction at the same moment and all landed
(in 1, 2 and 4 blocks); when 100 players gave 1 coin each to a work with 59 coins left, exactly 59
landed. That measures what this path accepted that day, not the capacity of the platform. One
pitfall is written up in `thruput/README.md`: a contract that runs out of native balance stalls
every write at `retry`, and only the status call says why.

## Art provenance

The title screen, the scenes, the character portraits and the interface pieces (signs, plaques,
buttons, icons) were generated with Google Gemini image mode ("Nano Banana") from text prompts
written for this project, then processed by hand (cut-outs into transparent images, scenes
converted to WebP). No text is baked into any image. Fonts are open fonts under the SIL Open Font
License 1.1, each with its licence file beside it in `game/assets/fonts`: Jersey 10, Nunito and
Pixelify Sans. Dates, sources and file hashes are kept in the author's working notes, which are not part of this
repository.

## License

MIT, see `LICENSE`. Third-party files (the Stellar SDK bundle, Godot web templates) keep their own
licenses.
