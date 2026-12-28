#!/usr/bin/env bash
# Runs every gate from the repository root. Set STELLAR_CLI to a stellar-cli >= 30 binary if the
# default `stellar` is older. Slow or networked gates (bridge test) are not part of this script.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
STELLAR_CLI="${STELLAR_CLI:-stellar}"
GODOT="${GODOT:-godot}"
# The Godot tests write user://save.json. Give them a throw-away data directory so a run never
# overwrites (or reads) the save of a game being played on this machine.
real_data="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_DATA_HOME="$(mktemp -d)"
export XDG_DATA_HOME
# the web export needs the installed export templates
if [ -d "$real_data/godot/export_templates" ]; then
  mkdir -p "$XDG_DATA_HOME/godot"
  ln -s "$real_data/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"
fi
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
fail=0
# A step fails on a non-zero exit, and also on a Godot script error, which does not change the exit code (T-093).
step() {
  printf '\n== %s\n' "$1"; shift
  local log; log="$(mktemp)"
  "$@" 2>&1 | tee "$log"
  local rc=${PIPESTATUS[0]}
  if [ "$rc" -eq 0 ] && ! grep -q 'SCRIPT ERROR' "$log"; then echo "ok"; else echo "FAILED"; fail=1; fi
  rm -f "$log"
}

step "G1 cargo fmt"        bash -c 'cd contracts/world && cargo fmt --check'
step "G2 cargo clippy"     bash -c 'cd contracts/world && cargo clippy --locked --all-targets -- -D warnings'
step "G3 cargo test"       bash -c 'cd contracts/world && cargo test --locked'
step "G4 contract build"   bash -c "cd contracts/world && $STELLAR_CLI contract build"
step "G1m market fmt"      bash -c 'cd contracts/market && cargo fmt --check'
step "G2m market clippy"   bash -c 'cd contracts/market && cargo clippy --locked --all-targets -- -D warnings'
step "G3m market test"     bash -c 'cd contracts/market && cargo test --locked'
step "G4m market build"    bash -c "cd contracts/market && $STELLAR_CLI contract build"
step "G3t town works contract (Thruput)" bash -c 'cd thruput/works && cargo fmt --check && cargo test --locked'
step "G3l load bench contract (Thruput)" bash -c 'cd thruput/load && cargo fmt --check && cargo test --locked'
# a fresh clone has no imported assets and no script class list yet: build them before any Godot step
step "G5i godot import"     "$GODOT" --headless --path game --import
step "G5 godot parse"      bash -c "out=\$($GODOT --headless --path game --quit 2>&1); ! echo \"\$out\" | grep -E 'ERROR|SCRIPT'"
step "G6 smoke test"       "$GODOT" --headless --path game --script res://tests/smoke_test.gd
step "G6b guards test"     "$GODOT" --headless --path game --script res://tests/guards_test.gd
step "G6c entry test"       "$GODOT" --headless --path game --script res://tests/entry_test.gd
step "G6d reserve test"     "$GODOT" --headless --path game --script res://tests/reserve_test.gd
step "G6e vault test"       "$GODOT" --headless --path game --script res://tests/vault_test.gd
step "G6f inflation test"   "$GODOT" --headless --path game --script res://tests/inflation_test.gd
step "G6g broker test"      "$GODOT" --headless --path game --script res://tests/broker_test.gd
step "G6h strategy test"    "$GODOT" --headless --path game --script res://tests/strategy_test.gd
step "G6i pricing test"     "$GODOT" --headless --path game --script res://tests/pricing_test.gd
step "G6j chain test"       "$GODOT" --headless --path game --script res://tests/chain_test.gd
step "G6k village test"     "$GODOT" --headless --path game --script res://tests/village_test.gd
step "G6l term test"        "$GODOT" --headless --path game --script res://tests/term_test.gd
step "G6m pot test"         "$GODOT" --headless --path game --script res://tests/pot_test.gd
step "G6n prologue test"    "$GODOT" --headless --path game --script res://tests/prologue_test.gd
step "G6o shelf test"       "$GODOT" --headless --path game --script res://tests/shelf_test.gd
step "G6p dock test"        "$GODOT" --headless --path game --script res://tests/dock_test.gd
step "G6q works test"       "$GODOT" --headless --path game --script res://tests/works_test.gd
step "G6r keeper test"      "$GODOT" --headless --path game --script res://tests/keeper_test.gd
step "G6s shelf ui test"    "$GODOT" --headless --path game --script res://tests/shelf_ui_test.gd
step "G6t m3 test"          "$GODOT" --headless --path game --script res://tests/m3_test.gd
step "G6u counter test"     "$GODOT" --headless --path game --script res://tests/counter_test.gd
step "G6v guide test"       "$GODOT" --headless --path game --script res://tests/guide_test.gd
step "G6w decor test"       "$GODOT" --headless --path game --script res://tests/decor_test.gd
step "G6x decor ui test"    "$GODOT" --headless --path game --script res://tests/decor_ui_test.gd
step "G6y decor chain test" "$GODOT" --headless --path game --script res://tests/decor_chain_test.gd
step "G6aa continuous play test" "$GODOT" --headless --path game --script res://tests/continuous_test.gd
step "G6ab story test"           "$GODOT" --headless --path game --script res://tests/story_test.gd
step "G6ac scene engine test"     "$GODOT" --headless --path game --script res://tests/scene_test.gd
step "G6ad scene screen test"     "$GODOT" --headless --path game --script res://tests/scene_ui_test.gd
step "G6ae catalogue test"        "$GODOT" --headless --path game --script res://tests/catalogue_test.gd
step "G6af basket test"           "$GODOT" --headless --path game --script res://tests/basket_test.gd
step "G6ag weeks test"            "$GODOT" --headless --path game --script res://tests/weeks_test.gd
step "G6ah weeks screen test"     "$GODOT" --headless --path game --script res://tests/weeks_ui_test.gd
step "G6ai inauguration test"      "$GODOT" --headless --path game --script res://tests/inauguration_test.gd
step "G6aj 21-day simulation"       "$GODOT" --headless --path game --script res://tests/sim21_test.gd
step "G6ar Testnet by default" "$GODOT" --headless --path game --script res://tests/testnet_default_test.gd
step "G6as Lazy room pictures" "$GODOT" --headless --path game --script res://tests/lazy_bg_test.gd
step "G6aq Layout fit, all screens" "$GODOT" --headless --path game --script res://tests/layout_fit_test.gd
step "G6ao Quay market rules"  "$GODOT" --headless --path game --script res://tests/quay_market_test.gd
step "G6ap Quay market screen" "$GODOT" --headless --path game --script res://tests/quay_market_ui_test.gd
step "G6zk redraw keeps place" "$GODOT" --headless --path game --script res://tests/redraw_keeps_place_test.gd
step "G6zl audio" "$GODOT" --headless --path game --script res://tests/audio_test.gd
step "G6aw Town works"       "$GODOT" --headless --path game --script res://tests/town_works_test.gd
step "G6an Account block"  "$GODOT" --headless --path game --script res://tests/account_test.gd
step "G6am Epilogue choices ledger" "$GODOT" --headless --path game --script res://tests/ledger_test.gd
step "G6al Notebook facts" "$GODOT" --headless --path game --script res://tests/notebook_facts_test.gd
step "G6ak Previews equal outcomes" "$GODOT" --headless --path game --script res://tests/literacy_test.gd
step "G6zi autosave" "$GODOT" --headless --path game --script res://tests/autosave_test.gd
step "G6zj account save" "$GODOT" --headless --path game --script res://tests/account_save_test.gd
step "G6z night test"       "$GODOT" --headless --path game --script res://tests/night_test.gd
step "G6zb polish test"      "$GODOT" --headless --path game --script res://tests/polish_test.gd
step "G6zc goods art"         "$GODOT" --headless --path game --script res://tests/goods_art_test.gd
step "G6zd story scenes"      "$GODOT" --headless --path game --script res://tests/story_scenes_test.gd
step "G6ze shop layers"      "$GODOT" --headless --path game --script res://tests/shop_layers_test.gd
step "G6zf decor overlap"    "$GODOT" --headless --path game --script res://tests/decor_overlap_test.gd
step "G6zg boot splash"       "$GODOT" --headless --path game --script res://tests/boot_splash_test.gd
step "G6zh morning room"      "$GODOT" --headless --path game --script res://tests/morning_room_test.gd
step "G7 web export"       bash -c "d=\$(mktemp -d) && $GODOT --headless --path game --export-release Web \$d/index.html >/dev/null 2>&1 && test -f \$d/index.wasm"
step "G8 ops and bridge"   bash -c 'cd ops && npm ci --ignore-scripts >/dev/null 2>&1 && node --check keeper.mjs && node --check season.mjs && node --check test-bridge.mjs && node --check ../web/chain.js && node --check ../web/thruput.js && node --check test-account.mjs && node test-vector.mjs && node test-audio-loop.mjs && node test-decor.mjs && node test-season.mjs && node test-account.mjs && node test-market.mjs && node test-bridge-writes.mjs'
step "G11 repo guards"     scripts/check_repo.sh

printf '\n'
[ "$fail" -eq 0 ] && echo "ALL GATES PASSED" || echo "SOME GATES FAILED"
exit "$fail"
