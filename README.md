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
  **result with no name** on Stellar testnet.
- A second Soroban contract, `market`, records **offers between players** in the quay market (testnet). The villagers
  who also trade there are simulated, always present and labelled as such.
- Playable offline: a local backend simulates the same clock and commit-reveal.
- Live build (GitHub Pages): https://thaisfreis.github.io/lighthouse-store/ . The testnet mode only
  advances while the author's season operator is running (see "Trust model").

## What you play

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
| Sign-in required on the web page (Google or e-mail, Pollar wallet on testnet) | `web/chain.js`, `web/pollar.min.js`, `web/login-done.html` |
| Season operator (commit / reveal / day rate / new season) | `ops/keeper.mjs` |
| Web export | `web` |
| Page publishing | `scripts/publish_pages.sh` |

Deployed on testnet (v4 contract, continuous play and the decoration store): `CBEQ33MZ3UYFGFT74BQTI5R3OH6NLJ7KF2K7HBN23COP7UJIXGWEHQ7M`
([view](https://lab.stellar.org/r/testnet/contract/CBEQ33MZ3UYFGFT74BQTI5R3OH6NLJ7KF2K7HBN23COP7UJIXGWEHQ7M)),
first season started by init transaction `a45798c9d0544af8595ef0998a4aba52ae1ba4f5501c0269c8a53ec3fd3be923`
on 2026-12-17: the season opened at 18:56:36 UTC with a 30-day window of 24-hour rate days. The v1, v2 and
v3 contracts from earlier in the week are abandoned.
Seasons roll on the same contract: when a window ends, the operator calls `new_season`.

## Quay market between players

In the afternoon the quay market has two tabs. **Village** holds the three offers of simulated villagers (always there,
labelled "simulated", so the game is fully playable with nobody else online). **Players** lists the open offers other
players posted on the `market` contract on testnet
(`CDUAQZPNOWGZWGICBD5TFZPFE3HPQGOFJ4ISAYSLYGXKVATOZK3BF3AT`,
[view](https://lab.stellar.org/r/testnet/contract/CDUAQZPNOWGZWGICBD5TFZPFE3HPQGOFJ4ISAYSLYGXKVATOZK3BF3AT)), each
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

## Trust model

- **One operator.** A single admin key draws every omen, knows it before the day starts, seals it
  and reveals it. The commit-reveal guarantees that a revealed omen matches what was sealed and that
  nothing can be sealed after its day started. It does not make the operator impartial, and the
  operator can stop revealing.
- **Anyone can read the chain.** Counts per choice and the marks summary are public.
- **Accounts.** On the published page the player signs in and Pollar creates a testnet wallet (see "Sign-in"); a guest
  key (throw-away, funded by friendbot) is only the fallback where signing in is impossible. There are no passkeys or
  fee relayer.
- **Market.** Anyone can take an offer, including a throw-away key made for a test: there is no identity check, and balances
  stay in each player's own save, so a trade is a record both sides apply, not a settlement. Nothing of value moves.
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

On the web, "Play" starts the season against the testnet contract; "Details" lets you pick the local simulated season
instead, and the game falls back to it if the contract does not answer. On the published page the game opens on the
sign-in; a page served from another address plays with a guest key in `localStorage`.

## Run your own season

Needs stellar-cli 30+ (soroban-sdk 30 will not build with older versions) and Node 22+.

```bash
cd contracts/world && stellar contract build
stellar contract deploy --wasm target/wasm32v1-none/release/world.wasm --source <identity> --network testnet
# put the new contract ID in ops/deployment.json and web/config.json
cd ops && npm ci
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
  AI-generated images (see "Art provenance"), as are the six decorations; the rest of the interface is drawn in code. There is
  no audio in this build.
- **Town works** run on Project Thruput, a parallel-execution preview on Futurenet. See "Town works
  on Project Thruput" below.

## Town works on Project Thruput

In the morning, **Town works** opens one work that every player funds together. Coins given come out of your game;
the work only counts them, so your shop does not change. When a work is full the next one opens (the four village
works in turn, 40 rounds). The count is kept by a small contract (`thruput/works`) on Futurenet, the shared test
network of [Project Thruput](https://www.thruput.network/), a technology preview that can be reset. Soroban
contracts do not run on it, and it is separate from the Stellar testnet contracts above.

- The page signs with its own throw-away key kept in the browser, not with the account's wallet.
- Coins are held while a donation is sent and come back if the chain did not count it. A donation that loses the
  race for the last coins gets no reason from the network, only a timeout of about 30 seconds.
- The contract holds no coins and cannot check them: anyone can send it donations without playing.
- If Futurenet is away or reset, the panel says so and the rest of the game goes on.

## Sign-in

In the web build the game opens on a sign-in and nothing starts until the player is signed in, with Google or an e-mail
code. Pollar then creates an embedded **testnet** wallet; on testnet Pollar manages that wallet's keys, and the game
never sees a secret key. The login goes through Pollar, so Pollar (not this game) receives the e-mail or Google identity;
the game keeps neither. The local save stays in the browser; the address only identifies the player's records on the
contract. Every signature is asked for by a game button, and any other signature request is rejected.

Where signing in is not possible, the game plays with a throw-away key kept in the browser (a "guest"): a desktop build,
a page served from an address the Pollar app does not allow (it allows only the Pages address and `localhost:8765`),
or a build without the Pollar bundle or the key in `web/config.json`. This lets anyone who clones the repository run
the game; it is a fallback, not a mode a player can choose on the published page.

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

## Thruput prototype

`thruput/village` holds a Thruput contract (Rust to RV32, thruput-sdk 0.64.0, CLI 0.48.0) that rebuilds the
village fund as a prototype: works with a fixed cost, a group pot with a per-player cap, a pot
dividend and a term vault. It came before the town works and the game does not use it. It has 11 native and 11 RV32 tests. On 2026-12-17, from one client machine through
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

MIT, see `LICENSE`. Third-party files (the Stellar SDK bundle, the Pollar SDK bundle, the Thruput bundle (`web/thruput.LICENSE.txt`), Godot web templates)
keep their own licenses. `web/pollar.min.js` is `@pollar/core` 0.12.0 (Apache-2.0, its licence and notice are in
`web/pollar.LICENSE.txt`), rebuilt by `scripts/build_pollar.sh`.
