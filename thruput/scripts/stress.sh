#!/usr/bin/env bash
# Futurenet stress run: N players send one transaction each at the same moment.
# Usage: scripts/stress.sh N [op=pot_put|donate] [work=3] [amount]
#   pot_put: every player puts `amount` (default 5) into the group pot of `work` (no shared limit,
#            only a per-player cap), so it measures throughput without the work filling up.
#   donate : every player gives `amount` (default 1) to `work`; the work has a fixed cost, so the
#            surplus must be refused (WorkFull), which tests the overfill rule under load.
# Same requirements as crowd.sh (CLI 0.48.0 on PATH, contract deployed from ./village).
# Output: a table per player and a summary (landed, refused, other, blocks used, wall time).
set -uo pipefail; export LC_ALL=C
N=${1:?players}; OP=${2:-pot_put}; WORK=${3:-3}
if [ "$OP" = donate ]; then AMOUNT=${4:-1}; else AMOUNT=${4:-5}; fi
cd "$(dirname "$0")/../village"
TP=${THRUPUT:-thruput}
ADDR=$(sed -n '/^\[profile.futurenet.contracts\]/,/^\[/{s/^village *= *"\(.*\)"/\1/p}' thruput.toml | head -1)
[ -n "$ADDR" ] || { echo "no village address in thruput.toml"; exit 1; }
RPC=$($TP config get futurenet --no-ui 2>&1 | sed -n 's/^RPC URL *//p')
HASH=$($TP config get futurenet --no-ui 2>&1 | sed -n 's/^Network hash *//p')
view() { $TP view "$ADDR" "$@" --profile futurenet --no-ui 2>&1 | sed -n 's/^Return: "\(.*\)"/\1/p'; }

prep() { # one player: key, profile, wallet, airdrop, coins
  local p="stress$1"
  $TP keys generate "$p" --no-ui >/dev/null 2>&1 || true
  $TP config new "$p" --network futurenet --rpc-url "$RPC" --network-hash "$HASH" --default-key "$p" --global --no-ui >/dev/null 2>&1 || true
  $TP wallet create --key "$p" --name "$p" --profile "$p" --yes --no-ui >/dev/null 2>&1 || true
  local bal; bal=$($TP balance "$p" --profile "$p" --no-ui 2>&1 | sed -n 's/^Balance: \([0-9]*\).*/\1/p')
  if [ -z "$bal" ] || [ "$bal" -lt 1 ]; then $TP airdrop "$p" --profile "$p" --yes --no-ui >/dev/null 2>&1; fi
  $TP call "$ADDR" claim_coins --profile "$p" --wallet "$p" --yes --no-ui >/dev/null 2>&1 || true
}

T0=$(date +%s)
for start in $(seq 1 10 "$N"); do   # setup in batches of 10 so the faucet is not hammered
  for i in $(seq "$start" $((start+9 < N ? start+9 : N))); do prep "$i" & done
  wait
done
echo "setup: $N players in $(( $(date +%s) - T0 )) s"
echo "before: pot=$(view pot_total "$WORK") raised=$(view raised "$WORK") left=$(view left "$WORK")"

D=${STRESS_LOGS:-$(mktemp -d)}; mkdir -p "$D"
S=$(date +%s.%N)
for i in $(seq 1 "$N"); do
  ( t=$(date +%s.%N)
    $TP call "$ADDR" "$OP" "$WORK" "$AMOUNT" --profile "stress$i" --wallet "stress$i" --yes --no-ui > "$D/$i.log" 2>&1
    echo "$(date +%s.%N) $t" > "$D/$i.t" ) &
done
wait
E=$(date +%s.%N)

landed=0; refused=0; other=0; : > "$D/blocks"
for i in $(seq 1 "$N"); do
  h=$(sed -n 's/^Block height: //p' "$D/$i.log" | head -1)
  if grep -q '"result":"return"' "$D/$i.log"; then st=landed; landed=$((landed+1)); echo "$h" >> "$D/blocks"
  elif grep -qi 'WorkFull\|OverPotCap' "$D/$i.log"; then st=refused; refused=$((refused+1))
  else st=other; other=$((other+1)); fi
  read -r te ts < "$D/$i.t"
  printf 'player %-3s %-8s block %-9s %5.1f s\n' "$i" "$st" "${h:-none}" "$(echo "$te - $ts" | bc -l)"
done
echo "--- summary: op=$OP work=$WORK amount=$AMOUNT players=$N"
echo "landed=$landed refused=$refused other=$other  wall=$(printf '%.1f' "$(echo "$E - $S" | bc -l)") s"
echo "landed per block:"; sort "$D/blocks" | uniq -c | sort -k2n | awk '{print "  block " $2 ": " $1}'
echo "blocks used: $(sort -u "$D/blocks" | wc -l)"
echo "after:  pot=$(view pot_total "$WORK") raised=$(view raised "$WORK") left=$(view left "$WORK")"
[ "$other" -gt 0 ] && { echo "first 'other' log:"; for i in $(seq 1 "$N"); do grep -q '"result":"return"' "$D/$i.log" || { tail -5 "$D/$i.log"; break; }; done; }
[ -z "${STRESS_LOGS:-}" ] && rm -rf "$D"
