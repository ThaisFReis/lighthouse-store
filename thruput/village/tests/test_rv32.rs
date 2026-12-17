mod common;

use std::path::PathBuf;
use thruput_sdk::*;

fn thruput_artifact(file_name: &str) -> PathBuf {
    std::env::var_os("CARGO_TARGET_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("target"))
        .join("thruput")
        .join(file_name)
}

fn setup() -> (TestEnvironmentHandle, SHA256Hash) {
    let contract = load_rv32_contract(thruput_artifact("village.rv32a"));
    let env = TestEnvironment::no_cost();
    let hash = env.setup_create_contract(&contract);
    (env, hash)
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn coins_are_claimed_once_rv32() {
    let (env, hash) = setup();
    common::coins_are_claimed_once(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn donation_moves_coins_and_builds_rv32() {
    let (env, hash) = setup();
    common::donation_moves_coins_and_builds(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn bad_donations_are_rejected_rv32() {
    let (env, hash) = setup();
    common::bad_donations_are_rejected(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn donations_in_one_block_all_land_rv32() {
    let (env, hash) = setup();
    common::donations_in_one_block_all_land(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn a_block_cannot_overfill_a_work_rv32() {
    let (env, hash) = setup();
    common::a_block_cannot_overfill_a_work(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn pot_has_a_cap_per_player_rv32() {
    let (env, hash) = setup();
    common::pot_has_a_cap_per_player(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn leaving_the_pot_pays_a_fee_to_the_work_rv32() {
    let (env, hash) = setup();
    common::leaving_the_pot_pays_a_fee_to_the_work(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn pot_deposits_in_one_block_merge_rv32() {
    let (env, hash) = setup();
    common::pot_deposits_in_one_block_merge(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn pot_dividend_needs_a_built_work_rv32() {
    let (env, hash) = setup();
    common::pot_dividend_needs_a_built_work(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn term_pays_after_three_days_rv32() {
    let (env, hash) = setup();
    common::term_pays_after_three_days(&env, &hash);
}

#[test]
#[ignore = "requires RV32 build — run via `thruput test`"]
fn leaving_the_term_early_gives_the_yield_to_the_work_rv32() {
    let (env, hash) = setup();
    common::leaving_the_term_early_gives_the_yield_to_the_work(&env, &hash);
}
