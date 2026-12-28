# The Lighthouse Store (Armazém do Farol)

A cosy shop game at the foot of a lighthouse, with a dark side. By day you buy from the supplier, set prices, haggle
with villagers and decide where your coins go. At night the whole coast faces the same dilemma, sealed in advance on
Stellar testnet, and the shop remembers what you chose. Built for **Stellar Hacks: Full Orbit**.

**Play it in the browser:** https://thaisfreis.github.io/lighthouse-store/ (press **Play as guest**: no account, no wallet)

## Who it is for

People who like small shop games and want to meet everyday money choices (a reserve before a surprise bill, compound
interest, a promise that is too good, the margin on a sale) without risking anything. You do not need to know anything
about crypto. It speaks pt-BR and English (it picks the device language; a button switches).

It is a game and a simulator. Coins, prices and rates are make-believe and compressed on purpose (one world day stands
for about a month in the text). Nothing here is financial advice, and nothing has real value: the chain parts run on
**test networks only**.

## What is on chain

| What | Where | Network |
| --- | --- | --- |
| World: season clock, sealed night events, night choices, result marks, account save, decoration prices | [`CDGC7FPH…C6AD`](https://lab.stellar.org/r/testnet/contract/CDGC7FPHZYS7NAESS5QZDV7RXO2JTP5IECHKPKVFTS4VD7QD36AKC6AD), source `contracts/world` | Stellar testnet |
| Market: offers between players (a record; coins and goods stay in the save) | [`CBEOT6S5…ZZTY`](https://lab.stellar.org/r/testnet/contract/CBEOT6S5DKEXQHAAZRAMMGY23LE2YAQLRCZVRNRKYWDSM7ZZ6OJTZZTY), source `contracts/market` | Stellar testnet |
| Town works: one count every player adds to | `4J2rpA4ju6NQHw2hdKZMuz6GazueY5Y5FGPjcgKTXxX9`, source `thruput/works` | Project Thruput, Futurenet (not Soroban) |

The full world contract ID, the first season's transaction and how the season works are in "How the chain is used".
What is simulated or not built is listed in "What is mocked or not built".

## How to run

The quickest way is the live link above. To run it from a clone you need Godot 4.7 with its web export templates; no
environment variables or secrets.

```bash
godot --headless --path game --export-release Web ../web/index.html && python3 -m http.server 8765 -d web
# then open http://127.0.0.1:8765 and press "Play as guest"
```

Without the web export templates, `godot --path game` plays the local simulated season (no chain).

## What you play

The game is made with Godot 4.7 (GDScript) and exported to the web. It also plays offline: a local backend simulates the
same clock and commit-reveal. The testnet mode only advances while the author's season operator is running (see "Trust
model"). Every player also funds the same **town works**, counted on [Project Thruput](https://www.thruput.network/),
Stellar's parallel-execution preview.

The story runs 21 days in three chapters of seven. A day is: morning (supplier, display, prices),
afternoon (customers and haggling), night (a choice with a cost), summary. Chapter 1 is the season played
against the testnet contract; chapters 2 and 3 are played off chain (see Mocks). Along the way residents
and passing visitors have short scenes, opened by how well you treat them and by the village works you finish. Around that loop sit the money ideas the game lets you live and
write down in the "Caderno do Farol" notebook (nine of them: emergency reserve, compound interest,
inflation, scams and easy promises, liquidity, saving together, margin and average cost, planning,
risk and return). The game does not claim to measure learning.

## How the chain is used

The on-chain story is the first chapter, 7 days, and you play them at your own pace: there is no waiting between days. A season
opens on the chain, stays open for a 30-day window, and then the operator opens the next one. Nights
are played in order, each once, and nothing is lost by taking your time or joining late. The 30
"rate days" of the window only price the decoration store and close the opt-in scoreboard.

Each day's event ("omen": which good is scarce) is drawn ahead of time and **sealed** with a
commitment `sha256(day u32 BE | omen u32 BE | salt 32 bytes)`. A commitment cannot be added once the
season has opened. The operator reveals all seven omens when the season opens and the contract checks
each against its commitment; the game shows "verified" next to the day. Because the omens are public
from the opening, the draw of a day is no longer a surprise of the morning: the commitment shows the
operator did not choose them after seeing the players. The preimage is identical in Rust,
JavaScript and GDScript (golden vector test).

Your night choice is recorded on-chain (`play_night`, once per player per day), and after the night
the game shows how many players made the same choice. At the end of a season you may send four
yes/no marks about how you played (reserve before the surprises, vault day, fell for the scam) with
one button. Marks leave your device only then, are public and permanent, carry no name, and are tied to
the address that plays: the account's wallet for a signed-in player, a throw-away key for a guest.

Luck lives only in the shared night event, never in item drops. There is no prize pot and no
pay-to-skip.

| Piece | Where |
| --- | --- |
| Contract (Rust, soroban-sdk 30) | `contracts/world` |
| Market contract (offers between players) | `contracts/market`, bridge calls in `web/chain.js`, rules in `game/scripts/quay_market.gd` |
| Game (Godot) | `game` |
| Browser bridge to the contract | `web/chain.js` |
| Town works (shared by all players, Project Thruput) | `thruput/works`, `thruput/web/src/bridge.ts` built into `web/thruput.js`, rules in `game/scripts/town_works.gd` |
| Optional sign-in on the web page (Google or e-mail, Pollar wallet on testnet), or play as guest | `web/chain.js`, `web/pollar.min.js`, `web/login-done.html` |
| Season operator (commit / reveal / day rate / new season) | `ops/keeper.mjs` |
| Web export | `web` |
| Page publishing | `scripts/publish_pages.sh` |

Deployed on testnet (v5 contract, continuous play, the decoration store and `upgrade`): `CDGC7FPHZYS7NAESS5QZDV7RXO2JTP5IECHKPKVFTS4VD7QD36AKC6AD`
([view](https://lab.stellar.org/r/testnet/contract/CDGC7FPHZYS7NAESS5QZDV7RXO2JTP5IECHKPKVFTS4VD7QD36AKC6AD)),
first season started by init transaction `f4420ff22fb664e90a34519a7e7712d225b3adb7cba023814e013a5d225818d3`
on 2026-12-27: the season opened at 20:14:38 UTC with a 30-day window of 24-hour rate days. Earlier contracts
(v1 to v4) are abandoned.
Seasons roll on the same contract: when a window ends, the operator calls `new_season`.

## Quay market between players

In the afternoon the quay market has two tabs. **Village** holds the three offers of simulated villagers (always there,
labelled "simulated", so the game is fully playable with nobody else online). **Players** lists the open offers other
players posted on the `market` contract on testnet
(`CBEOT6S5DKEXQHAAZRAMMGY23LE2YAQLRCZVRNRKYWDSM7ZZ6OJTZZTY`,
[view](https://lab.stellar.org/r/testnet/contract/CBEOT6S5DKEXQHAAZRAMMGY23LE2YAQLRCZVRNRKYWDSM7ZZ6OJTZZTY)), each
labelled with the poster's short address. A player can post an offer to sell or to buy (a good, 1 to 10 units, 1 to 500
coins each, at most three open at a time) and withdraw it; a taken offer cannot be taken again, and an offer lapses after
about a day.

The six store decorations are traded the same way, one per offer. A piece leaves the shop, with its bonus, while it is
on offer. The store sells each piece only once per season, so a piece that was sold comes back only from another player,
and the `world` contract's record of decorations (`decor_of`) lists store purchases, not trades. The season-1 pack is
not tradable. Decorations are not NFTs.

The contract records who offered what and who took it. It holds no coins and no goods, so the game keeps the books:
goods or coins are **held** in the save while an offer is open and are credited only when the chain shows the offer
filled; a cancelled, expired or refused offer gives them back, and each offer is settled once. Trading is asynchronous:
the poster is paid the next time they open the game. The market works only in the testnet mode (see "Run it"); in local
mode the Players tab says so and the villagers remain.
`node ops/test-market.mjs --live` trades between two throw-away keys on testnet and checks the refusals.

## Built on Project Thruput: the town works

One village work that **every player funds at the same time**. It is the part of the game where many people write to
the same number at once, which is what Thruput's parallel execution is for.

**In the game.** In the morning, **Town works** opens the current work. Coins you give leave your game and are held
until the network answers; when a work is full the next one opens (the four village works in turn, 40 rounds). The
work only counts coins.

**The village bonus.** Four works in a row make a village. A player who had a gift counted in one gets a cash register
on the counter once its four works are done: customers then accept a tenth more (at least one coin), and prices may be
set that much above the day's market. It is kept in the player's save; the contract knows nothing about it, and since
anyone can record any amount there, it is a game reward with no other value. While the panel is open it is read every 1.5 s. A donation
carries an expiry of 5 blocks (about 10 s on Futurenet): if it was not taken by then it never can be, and the coins
come back. A refusal took 12.6 s in our test.

The panel also shows a **wall** (the last five gifts) and a **ranking** (the three who gave most to the current work and
how many people gave). The contract announces each gift as an event, and the page builds both lists from the events the
public RPC still keeps, so they cost no shared write. Players appear as shortened addresses of their Thruput keys, with
no name. If the network's history is pruned or cannot be read, the lists are partial or empty; the count itself is read
from the contract's storage.

**How the contract uses Thruput** (`thruput/works`):

| Need | Storage used | What it gives |
| --- | --- | --- |
| Many gifts to one work in the same block | `Balance` changed by deltas (`lazy_increase`) | Gifts merge instead of waiting for each other |
| A work never takes more than its cost | `CapacityConstraint` | The block leaves out what does not fit |
| What each player gave | `Map<ContractAddress, Balance>` | Each player writes their own entry |
| Who gave, for the wall and ranking | A `Given` event per gift | Read off chain; nothing shared is written |

### Load test

On 2026-12-27, from one machine through the public RPC, on a bench contract (`thruput/load`) with the same storage as
the town works (without the event). Every transaction was signed first and then sent together.

| Gifts sent at once | Accounts | Recorded | Blocks | Most in one block | Seconds until recorded |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 100 | 100 | 100 | 1 | 100 | 2.2 |
| 250 | 100 | 250 | 2 | 130 | 3.2 |
| 500 | 100 | 500 | 2 | 467 | 4.4 |
| 1,000 | 100 | 1,000 | 2 | 533 | 4.2 |
| 2,000 | 100 | 2,000 | 3 | 1,186 | 5.0 |
| 5,000 | 200 | 5,000 | 5 | 1,996 | 9.0 |
| 10,000 | 200 | 10,000 | 7 | 2,034 | 14.4 |

With room for only 101 coins and 500 gifts of 1 sent at once, exactly 101 were recorded.

We stopped at 10,000 without reaching a failure, because Futurenet is a shared network. These are measurements of
this path on that day, not the capacity of the platform: the time is mostly our own client sending, and the accounts
are far fewer than the gifts.

### Why the storage type matters

The same gift written the plain way (read a number, add, write it back), 200 sent at once:

| Plain counter | "Successful" transactions | Gifts actually recorded |
| --- | ---: | ---: |
| Every gift the same amount | 200 | **4** |
| Every gift a different amount | 2 | 2 |

With equal amounts, every transaction in a block writes the same new number, so all of them are accepted and all but
one are **silently lost**. With different amounts the writes disagree and only one per block is taken. The mergeable
version of the same load recorded every gift. Both cases are also unit tests in `thruput/load`.

### Limits of what is built

- Futurenet is a technology preview (alpha-pre.1) and can be reset; then the contracts must be deployed again. If it is
  away, the panel says so and the rest of the game goes on.
- Soroban contracts do not run on Thruput. The season, the market and the results stay on Stellar testnet.
- The page signs for Thruput with its own throw-away key kept in the browser, not with the account's wallet.
- The contract holds no coins and cannot check them: anyone can send it gifts without playing.
- A refused donation gets no reason from the network; the game reads the count to know what happened.

### Run it yourself

```bash
cargo install thruput --version 0.48.0 --locked
cd thruput/works && cargo test --locked && thruput build       # the town works contract
cd ../load && cargo test --locked && thruput build             # the bench contract
cd ../web && npm ci && npm run build:game                      # web/thruput.js, loaded by the game
npm run build:stress && node dist/stress.mjs <contract> 100 give 100 1000
```

`thruput/load/README.md` explains how to deploy the bench contract. An earlier, larger prototype (group pot, term
vault; `thruput/village`) is not used by the game; its notes are in `thruput/README.md`.

## Trust model

- **One operator.** A single admin key draws every omen, knows it before the day starts, seals it
  and reveals it. The commit-reveal guarantees that a revealed omen matches what was sealed and that
  nothing can be sealed after its day started. It does not make the operator impartial, and the
  operator can stop revealing.
- **The operator can change the code.** `world` and `market` have an `upgrade` call that only their admin key can use:
  it replaces the contract's code and keeps what is stored. Players have to trust that key not to change the rules or
  the data. The town works contract
  cannot be upgraded at all: Project Thruput contracts are immutable, so a new version is a new address.
- **Anyone can read the chain.** Counts per choice and the marks summary are public.
- **Accounts.** A player signs in (Pollar creates a testnet wallet, see "Sign-in") or plays as a guest with a
  throw-away key funded by friendbot. There are no passkeys or fee relayer.
- **Market.** Anyone can take an offer, including a throw-away key made for a test: there is no identity check, and balances
  stay in each player's own save, so a trade is a record both sides apply, not a settlement. Nothing of value moves.
- **Testnet.** Coins in the game are not tokens. Nothing of value moves.

## Run your own season

Needs stellar-cli 30+ (soroban-sdk 30 will not build with older versions) and Node 22+.

```bash
cd contracts/world && stellar contract build
stellar contract deploy --wasm target/wasm32v1-none/release/world.wasm --source <identity> --network testnet
# put the new contract ID in ops/deployment.json and web/config.json
cd ../market && stellar contract build
stellar contract deploy --wasm target/wasm32v1-none/release/market.wasm --source <identity> --network testnet \
  -- --admin <address of the identity>              # put the ID in web/config.json ("market")
# later versions keep the data: upload the new wasm, then call upgrade with its hash (world or market)
stellar contract upload --wasm <new.wasm> --source <identity> --network testnet
stellar contract invoke --id <contract> --source <identity> --network testnet -- upgrade --wasm_hash <hash>
cd ../../ops && npm ci
export ADMIN_SECRET=<secret of the operator identity>
node keeper.mjs init --delay 60                    # first season of a fresh contract (rate day 86400 s, 30-day window)
node keeper.mjs run                                # reveals each day and starts the next season
node keeper.mjs status
node test-bridge.mjs                               # runs web/chain.js against the contract
```

## Decoration store

The shop sells six decorations. Each is bought once per season, hangs in the shop scene, and gives
one small bonus on a number the game already has (for example the pot exit fee or the vault rate).
Prices in coins are **indexed to** an XLM/USD price: the contract reads it from a price oracle on
the testnet (Reflector, `CCYOZJCOPG34LLQQ7N24YXBM7LL62R7ONMZ3G6WZAAYPB5OYKOMJRN63`, read-only), fixes
one rate per world day that moves at most 15% from the day before, and keeps the last rate when the
oracle price is stale or missing. A piece costs its base price scaled by that day's rate over the
season's first rate, rounded up, and only at the current day's rate. Nothing holds or backs these
prices: they are an index, not a reserve. Half of each price goes to the village works, which is a
game rule.

## What is mocked or not built (declared)

- **Local backend**: simulated clock and commit-reveal, same preimage as the contract. Used offline.
  It also simulates the oracle: the decoration day rate is a seeded random walk inside the 15% band,
  and the panel says "simulated".
- **Price oracle**: on the testnet the rate comes from a testnet oracle contract. Its prices are
  testnet data with no real value, and the game makes no claim about their accuracy.
- **Villagers, customers and the Tide Broker**: scripted characters, not players. The village
  works and the Village Fund are simulated (villagers add coins on a fixed rule); the group pot
  dividend is a game rule paid by the game, not by other players.
- **Market peers**: the afternoon "Village" tab of the quay market shows simulated offers from the villagers; they are
  always there and labelled "simulated". The "Players" tab shows offers from other players on the `market` contract
  (testnet). The contract only records who offered what and who took it; coins and goods are not on the chain, they stay
  in each player's save, and the game holds them while an offer is open. A trade can be taken by anyone, so the
  counterparty can be a guest key made for a test: there is no identity check and no real value. Trades are asynchronous:
  the poster is paid when they next open the game.
- **Financial products**: vaults, the term vault and the pot are game mechanics with compressed
  rates. They are not real products, rates or advice.
- **Guest key**: throw-away key, no passkeys, no fee relayer.
- **Operator**: one admin key, run by the author on a personal machine. If it stops, testnet seasons
  stop advancing.
- **Waiting**: the only wait left is for a season to open on the testnet. The local mode has no clock.
- **Chapters 2 and 3 are off chain**: the story runs 21 days in three chapters of seven. Only the first chapter is the
  season played against the testnet contract (omens, choices, marks). After its epilogue the player can go on; chapters
  2 and 3 reuse the seven nights as echoes, and each night's omen is derived from the season's public commitments
  (`sha256(commitment | chapter)`), the same for every player. No transaction is made after chapter 1, and the marks
  are recorded once.
- **Wider catalogue**: twelve goods beyond the four staples (salt, matches, biscuits, rope, yarn, tea, hooks, flour,
  notebooks, paint, lamps, paper lanterns) are on sale on rotating days or after a village work. A customer
  takes a basket of one to three goods (most take one). Neighbours, fishermen and children, who have no
  relationship level, are scripted customers like the residents.
- **Season-1 pack**: on the second day of season 1 of the contract, an inauguration night scene gives five
  decorations (lanterns, dusk mural, boat banner, lighthouse plaque, honour ledge). They are rare in the sense that only
  players of season 1 receive them. They have no price and no effect on any number, and they never overlap the other
  decorations. They are recorded in the local profile file only, not on chain, so they prove nothing and a player can
  edit them.
- **Story scenes**: each scene has its own picture (`assets/scenes/story/<scene id>.webp`). A talk with a resident
  opens with that picture and then continues in the shop, the resident standing at the counter, line by line; scenes
  about works and chapter closings have no speaker and use a card. Scenes only change a relationship step and a memory;
  they never change the night's draw or a price.
- **Art and sound**: the scenes (title, prologue, shop shelf, stock room, supplier dock, village
  works, vault, term vault, notebook desk), the character portraits and the interface pieces are
  AI-generated images (see "Art provenance"), as are the six decorations and the cash register; the rest of the interface is drawn in code. The sound
  is synthesised by `scripts/make_audio.py` (short cues, a day and a night music loop, the sea and gulls), with no
  third-party recording; it has not been mixed by a sound designer. The volume is in the menu and in the title's
  details, and **M** mutes.
- **Town works** run on Project Thruput, a parallel-execution preview on Futurenet. See "Town works
  on Project Thruput" below.

## Sign-in

The web game opens on three choices: **Play as guest**, Google, or an e-mail code. With a sign-in, Pollar creates an
embedded **testnet** wallet; on testnet Pollar manages that wallet's keys, and the game never sees a secret key. The login
goes through Pollar, so Pollar (not this game) receives the e-mail or Google identity; the game keeps neither. A guest
plays with a throw-away key kept in the browser, and "Sign in" stays on the title screen. The game saves by itself in the
browser.

For a signed-in player, a copy of the save (compressed, at most 16 KiB) is also written to the `world` contract
(`put_save`) when the day or part of the day changes and on "Back to the start", so another device on the same account
can continue it. When the two differ, the game offers the account's and replaces it only after a second press. **That copy is public and not encrypted**: anyone can read a player's coins, stock and progress by
address. It takes a contract that has `put_save`; on one without it the save stays in the browser only. Signatures for
the game's own writes are confirmed by the page, including retries of something the player did earlier; any other
signature request is rejected.

A guest's game stays in that browser only, and a guest is not offered a game that belongs to an account. Where signing
in is not possible (a desktop build, a page served from an address the Pollar app does not allow, which allows only the
Pages address and `localhost:8765`, or a build without the Pollar bundle or the key in `web/config.json`) the guest key
plays without asking.

## Tests

```bash
scripts/check.sh                                                   # every gate (needs stellar-cli 30 on PATH or STELLAR_CLI)
cd contracts/world && cargo test                                   # contract tests only
godot --headless --path game --script res://tests/smoke_test.gd    # 40 simulated seasons
```

On the web, "Play" starts the season against the testnet contract; "Details" lets you pick the local simulated season
instead, and the game falls back to it if the contract does not answer.

## What the checks are

`scripts/check.sh` runs formatting, lint, build, the contract tests (40 for `world`, 10 for `market`), the Godot test
scripts of headless checks (among them the smoke test, which plays 40 random seasons, and the 21-day simulation of 40
seasons in five play styles), and the browser-bridge tests against the testnet contracts. Most are range invariants of the local backend (cash never negative, the
commitment verifies, save/load round trips, savings never return less than the principal apart
from the documented exit fees). They are not independent oracles and do not prove the game is
balanced or fun. Balance was checked with scripted strategies, not with human players.

## Prior work read

- PigFi, a savings and financial-education app for Brazilian families on Stellar: README and listing
  read on 2026-12-16 (`github.com/ChatPay-Go-Labs-Oficial/SmartPig_Stellar-37o`, `stellarlight.xyz/project/pigfi`).
- Vaquita, gamified savings pools with early-withdrawal penalties: SCF, Devfolio and ETHGlobal pages
  read on 2026-12-16. The "Vaquinha do farol" here is our own design for a game and shares no code.

## Art provenance

The title screen, the scenes, the character portraits and the interface pieces (signs, plaques,
buttons, icons) were generated with Google Gemini image mode ("Nano Banana") from text prompts
written for this project, then processed by hand (cut-outs into transparent images, scenes
converted to WebP). No text is baked into any image. Fonts are open fonts under the SIL Open Font
License 1.1, each with its licence file beside it in `game/assets/fonts`: Jersey 10, Nunito and
Pixelify Sans. Dates, sources and file hashes are kept in the author's working notes, which are not part of this
repository.

## License

MIT, see `LICENSE`. Third-party files (the Stellar SDK bundle, the Pollar SDK bundle, the Thruput bundle (`web/thruput.LICENSE.txt`), Godot web templates)
keep their own licenses. `web/pollar.min.js` is `@pollar/core` 0.12.0 (Apache-2.0, its licence and notice are in
`web/pollar.LICENSE.txt`), rebuilt by `scripts/build_pollar.sh`.
