# Thruput prototype: village fund and group pot

An experiment, separate from the game. It ports two shared mechanics of The Lighthouse Store (the village
fund and the group pot) to [Project Thruput](https://www.thruput.network/), a technology preview
(alpha-pre.1) whose shared test network is called Futurenet. The shipped game still runs on the Soroban
contract in `contracts/`. Nothing here is wired into the game yet.

## What it shows

Many players write to the same village work in the same block, and it never overfills:

- `Work.left` is a `CapacityConstraint` holding what the work still needs. Donations in one block all
  consume it and the runtime leaves out whatever would not fit.
- `raised` and each donor's total are `Balance` values changed by deltas (`lazy_increase`), so
  concurrent donations merge instead of queueing.
- The pot keeps each player's locked coins in their own `Map` entry, which gives a per-player cap
  (half of the work's cost) without touching anyone else's state. Leaving early costs 20%, paid to the work.
- The contract is a ledger of game coins, not real tokens. Each player claims 90 coins once.

- The pot pays 2% of the locked coins per full day, only once the work is built (`pot_claim`). The three-day
  term vault pays 3.5% a day (`term_deposit`, `term_withdraw`); leaving early returns the principal and gives
  the yield accrued so far to a work. A "day" is 10 blocks here (`DAY_BLOCKS`), a demo scale: Futurenet
  produced about one block per second in the smoke run, so a day lasts seconds, not the game's 120.

## Versions

Futurenet platform 0.1.38 documents CLI 0.48.0, which pins SDK 0.64.0 (`village/Cargo.toml`). A contract built
with CLI 0.49.1 and SDK 0.67.0 was accepted by the RPC but dropped by the executor (error source `executor`,
code 200) three times; the same template built with CLI 0.48.0 deployed at once. Futurenet "can be reset", so
the deployed address in `village/thruput.toml` may stop existing; redeploy from `village/` if so.

## Run it

```bash
cargo install thruput --version 0.48.0 --locked      # needs rustup and cargo
cd village && thruput test                           # native and RV32 tests (11 each)
thruput config use futurenet && thruput init --generate-key
thruput airdrop --yes
thruput deploy --fund 0.1 --init initialize --alias village --yes
../scripts/crowd.sh 6 1 10                           # 6 players give 10 each to the 40-coin work
```

## Stress run (Futurenet, 2026-12-17, CLI 0.48.0, contract `Fx88PC6J...`)

`scripts/stress.sh N op work amount` sends one transaction per player at the same moment, one profile per player,
from one machine through the public RPC. Results (`pot_put`, 5 coins each, work 3):

| Players | Landed | Blocks used | Per-call latency (min / median / max) |
|--------:|-------:|------------:|---------------------------------------|
| 20      | 20     | 1           | 4.1 / 4.2 / 4.3 s                     |
| 50      | 50     | 2           | 4.5 / 4.9 / 8.9 s                     |
| 100     | 100    | 4           | 3.9 / 9.9 / 14.3 s                    |

Overfill rule under load: 100 players gave 1 coin each to a work with 59 left. Exactly 59 landed, `raised` ended
at 60 and `left` at 0, so the work never overfilled. The other 41 got no clean refusal: the RPC kept them at
`retry` (executor code 3) and then `unknown`, so a client sees a timeout, not a `WorkFull` error.

What this does not show: it is one client machine, one public RPC and a shared test network, so it measures what
that path accepts, not the capacity of the platform (the announced 7.02M payments/s is execution inside one
validator, not end to end). Numbers will vary with Futurenet load.

### Gotcha: fund the contract for its storage

Storage locks native balance of the contract. A contract deployed with `--fund 0.1` ran out after a few dozen
players: the next write failed with `{"status":"retry","error":{"source":"executor","code":3}}` and
`recentFailure.cause = dbConflict ... insufficientFunds` on the contract address, then `unknown` after 15-40 s.
Nothing in the CLI output says so. Look with `getTransactionStatus` (named params `{"transactionHash": ...}`),
and top up with `thruput transfer <contract> 20`. After that the same calls landed in about 4 s.

## Result of the last live run (Futurenet, block 1315881)

Six players tried to give 10 coins each to the bakery, which costs 40. Four donations landed in the same
block, the work ended with `raised=40 left=0`, and the two that did not fit kept their 90 coins.
This is one run on a shared test network, not a benchmark.
