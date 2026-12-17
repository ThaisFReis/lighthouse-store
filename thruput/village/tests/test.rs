mod common;

use village::register_mock_contract;
use thruput_sdk::*;

fn setup() -> (TestEnvironmentHandle, SHA256Hash) {
    let env = TestEnvironment::no_cost();
    let contract = register_mock_contract(&env);
    let hash = *contract.as_hash();
    (env, hash)
}

#[test]
fn coins_are_claimed_once() {
    let (env, hash) = setup();
    common::coins_are_claimed_once(&env, &hash);
}

#[test]
fn donation_moves_coins_and_builds() {
    let (env, hash) = setup();
    common::donation_moves_coins_and_builds(&env, &hash);
}

#[test]
fn bad_donations_are_rejected() {
    let (env, hash) = setup();
    common::bad_donations_are_rejected(&env, &hash);
}

#[test]
fn donations_in_one_block_all_land() {
    let (env, hash) = setup();
    common::donations_in_one_block_all_land(&env, &hash);
}

#[test]
fn a_block_cannot_overfill_a_work() {
    let (env, hash) = setup();
    common::a_block_cannot_overfill_a_work(&env, &hash);
}

#[test]
fn pot_has_a_cap_per_player() {
    let (env, hash) = setup();
    common::pot_has_a_cap_per_player(&env, &hash);
}

#[test]
fn leaving_the_pot_pays_a_fee_to_the_work() {
    let (env, hash) = setup();
    common::leaving_the_pot_pays_a_fee_to_the_work(&env, &hash);
}

#[test]
fn pot_deposits_in_one_block_merge() {
    let (env, hash) = setup();
    common::pot_deposits_in_one_block_merge(&env, &hash);
}

#[test]
fn pot_dividend_needs_a_built_work() {
    let (env, hash) = setup();
    common::pot_dividend_needs_a_built_work(&env, &hash);
}

#[test]
fn term_pays_after_three_days() {
    let (env, hash) = setup();
    common::term_pays_after_three_days(&env, &hash);
}

#[test]
fn leaving_the_term_early_gives_the_yield_to_the_work() {
    let (env, hash) = setup();
    common::leaving_the_term_early_gives_the_yield_to_the_work(&env, &hash);
}
