#!/usr/bin/env bash
# Futurenet demo: N players give to the same village work at the same time.
# Usage: scripts/crowd.sh [players=6] [work=1] [amount=10]
# Needs the `thruput` CLI 0.48.0 on PATH (the version the Futurenet platform 0.1.38 documents) and the
# contract deployed from ./village with the alias `village` (its address is read from village/thruput.toml).
# Each player is a Thruput key plus a profile of the same name; they live in ~/.config/thruput, never in
# this repository. Futurenet is a shared test network and can be reset.
set -uo pipefail
N=${1:-6}; WORK=${2:-1}; AMOUNT=${3:-10}
cd "$(dirname "$0")/../village"
TP=${THRUPUT:-thruput}
ADDR=$(sed -n '/^\[profile.futurenet.contracts\]/,/^\[/{s/^village *= *"\(.*\)"/\1/p}' thruput.toml | head -1)
[ -n "$ADDR" ] || { echo "no village address in thruput.toml"; exit 1; }

# Players are profiles of their own (a profile picks the signing key), so copy the network settings.
RPC=$($TP config get futurenet --no-ui 2>&1 | sed -n 's/^RPC URL *//p')
HASH=$($TP config get futurenet --no-ui 2>&1 | sed -n 's/^Network hash *//p')

state() { $TP view "$ADDR" "$1" "$WORK" --profile futurenet --no-ui 2>&1 | sed -n 's/^Return: "\(.*\)"/\1/p'; }

for i in $(seq 1 "$N"); do
  p="crowd$i"
  $TP keys generate "$p" --no-ui >/dev/null 2>&1 || true
  $TP config new "$p" --network futurenet --rpc-url "$RPC" --network-hash "$HASH" --default-key "$p" --global --no-ui >/dev/null 2>&1 || true
  $TP wallet create --key "$p" --name "$p" --profile "$p" --yes --no-ui >/dev/null 2>&1 || true
  bal=$($TP balance "$p" --profile "$p" --no-ui 2>&1 | sed -n 's/^Balance: \([0-9]*\).*/\1/p')
  if [ -z "$bal" ] || [ "$bal" -lt 1 ]; then $TP airdrop "$p" --profile "$p" --yes --no-ui >/dev/null 2>&1; fi
  $TP call "$ADDR" claim_coins --profile "$p" --wallet "$p" --yes --no-ui >/dev/null 2>&1 || true
done
echo "players ready: $N"
echo "before: raised=$(state raised) left=$(state left)"

# All donations are sent together, so they land in the same block or in neighbouring ones.
D=$(mktemp -d)
for i in $(seq 1 "$N"); do
  ( $TP call "$ADDR" donate "$WORK" "$AMOUNT" --profile "crowd$i" --wallet "crowd$i" --yes --no-ui > "$D/$i.log" 2>&1 ) &
done
wait
for i in $(seq 1 "$N"); do
  h=$(sed -n 's/^Block height: //p' "$D/$i.log" | head -1)
  r=$(grep -c '"result":"return"' "$D/$i.log")
  echo "player $i: block ${h:-none} landed=$r"
done
echo "after:  raised=$(state raised) left=$(state left)"
rm -rf "$D"
