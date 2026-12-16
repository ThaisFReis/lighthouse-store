#!/usr/bin/env bash
# Repository guards: INV-07 (testnet only) and INV-08 (no secrets in git).
# Run from the repository root: scripts/check_repo.sh
set -u
fail=0
skip=(':!CLAUDE.md' ':!README.md' ':!scripts/check_repo.sh' ':!web/stellar-sdk.min.js' ':!ops/package-lock.json')

out=$(git grep -nIE 'soroban-mainnet|Public Global Stellar Network|horizon\.stellar\.org|mainnet\.sorobanrpc' -- . "${skip[@]}" | cut -c1-160)
if [ -n "$out" ]; then
  echo "$out"; echo "FAIL INV-07: mainnet endpoint or passphrase found in tracked files"; fail=1
fi

out=$(git grep -nIE '\bS[A-Z2-7]{55}\b' -- . "${skip[@]}" | cut -c1-160)
if [ -n "$out" ]; then
  echo "$out"; echo "FAIL INV-08: a Stellar secret key pattern is tracked"; fail=1
fi

for p in 'ops/.stellar/' 'ops/season.json' 'ops/season.v1.json'; do
  if git ls-files --error-unmatch "$p" >/dev/null 2>&1; then
    echo "FAIL INV-08: $p is tracked"; fail=1
  fi
done

[ "$fail" -eq 0 ] && echo "repo guards: ok"
exit "$fail"
