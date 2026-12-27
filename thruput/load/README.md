# Load test bench

`give` uses the same storage as the town works (`../works`); `give_plain` reads a number and writes it back, kept to
show what goes wrong. `../web/src/stress.ts` drives it.

```bash
thruput build
thruput init --generate-key && thruput airdrop --yes
thruput deploy --fund 25 --init initialize --init-arg 1000000000 --alias big --yes   # capacity in coins
cd ../web && npm ci && npm run build:stress
node dist/stress.mjs <contract> 100 give 100 250 500 1000      # accounts, mode, gifts per level
node dist/stress.mjs <contract> 100 plain 200                  # or plainmix
```

The argument to `initialize` is the capacity: deploy with a small one (for example 101) to see that a full work takes
no more. Each run asks the faucet for every account. Futurenet is shared: raise the levels gradually.

Results of 2026-12-27 are in the repository README. Contracts used then: `GKovgoEMPBubN1oiwTGTh3FybQL63ZDNjcBNsqoEuJrL`
(large), `CRcsdz2XxDL1CHRwDkFd73jHrgTTVTEdcBMVibewxXq7` (101 coins).
