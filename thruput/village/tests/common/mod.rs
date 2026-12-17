//! Behaviour checks shared by the native tests (`test.rs`) and the compiled RV32 guest (`test_rv32.rs`).
use std::{
    cell::Cell,
    panic::{AssertUnwindSafe, UnwindSafe},
};

use thruput_sdk::*;
use village::{Donated, PotMoved, VillageClient};

static NONCE: SHA256Hash = thruput_sdk::sha256_static!("VILLAGE_NONCE");

fn who(name: &str) -> ContractAddress {
    ContractAddress::named(name)
}

fn deploy(env: &TestEnvironmentHandle, hash: &SHA256Hash) -> ContractAddress {
    let address = Cell::new(ContractAddress::default());
    env.transact(|tx| {
        tx.call(&who("deployer")).run(AssertUnwindSafe(|| {
            let deployed = deploy_contract(&NONCE, hash);
            VillageClient::new(&deployed).initialize();
            address.set(deployed);
        }))
    })
    .assert_success();
    env.advance_block();
    address.get()
}

/// One transaction in its own block, so the next one sees what it committed.
fn call(
    env: &TestEnvironmentHandle,
    address: &ContractAddress,
    caller: &str,
    operation: impl FnOnce(&VillageClient) + UnwindSafe,
) -> TransactResult {
    let result = env.transact(|tx| tx.call(&who(caller)).run(|| operation(&VillageClient::new(address))));
    env.advance_block();
    result
}

/// One transaction in the open block, without advancing it; reports whether the block took it.
fn in_block(
    env: &TestEnvironmentHandle,
    address: &ContractAddress,
    caller: &str,
    operation: impl FnOnce(&VillageClient) + UnwindSafe,
) -> TryCommitResult {
    env.transact_manual(|tx| {
        tx.call(&who(caller)).run(|| operation(&VillageClient::new(address))).assert_success();
        tx.try_commit_transaction()
    })
}

fn claim(env: &TestEnvironmentHandle, address: &ContractAddress, caller: &str) {
    call(env, address, caller, |c| c.claim_coins()).assert_success();
}

pub fn coins_are_claimed_once(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    call(env, &a, "alice", |c| {
        assert_eq!(c.coins_of(who("alice")), 90);
        assert!(c.try_claim_coins().is_err(), "a second claim must fail");
    })
    .assert_success();
    call(env, &a, "bob", |c| assert_eq!(c.coins_of(who("bob")), 0)).assert_success();
}

pub fn donation_moves_coins_and_builds(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    let result = call(env, &a, "alice", |c| c.donate(0, 20));
    result.assert_success();
    result.assert_event_count(1);
    assert_eq!(result.filter_events::<Donated>(&a).len(), 1);
    call(env, &a, "alice", |c| {
        assert_eq!(c.coins_of(who("alice")), 70);
        assert_eq!(c.raised(0), 20);
        assert_eq!(c.left(0), 10);
        assert!(!c.built(0));
        assert_eq!(c.donated_by(0, who("alice")), 20);
        c.donate(0, 10);
    })
    .assert_success();
    call(env, &a, "alice", |c| {
        assert!(c.built(0));
        assert_eq!(c.left(0), 0);
    })
    .assert_success();
}

pub fn bad_donations_are_rejected(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    call(env, &a, "alice", |c| {
        assert!(c.try_donate(0, 0).is_err(), "zero amount");
        assert!(c.try_donate(4, 5).is_err(), "unknown work");
        assert!(c.try_donate(3, 91).is_err(), "more than the player has");
    })
    .assert_success();
    call(env, &a, "alice", |c| {
        assert_eq!(c.coins_of(who("alice")), 90);
        assert_eq!(c.raised(3), 0);
    })
    .assert_success();
}

// Three donors give to the lantern in one block. None sees the others, and all three land.
pub fn donations_in_one_block_all_land(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    for p in ["alice", "bob", "carol"] {
        claim(env, &a, p);
    }
    for p in ["alice", "bob", "carol"] {
        assert_eq!(in_block(env, &a, p, |c| c.donate(3, 15)), TryCommitResult::Ok);
    }
    env.advance_block();
    call(env, &a, "alice", |c| {
        assert_eq!(c.raised(3), 45);
        assert_eq!(c.left(3), 15);
        assert_eq!(c.donated_by(3, who("bob")), 15);
    })
    .assert_success();
}

// The quay costs 30. Four players give 10 each in one block: the block takes three and leaves the fourth out.
pub fn a_block_cannot_overfill_a_work(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    let players = ["alice", "bob", "carol", "dave"];
    for p in players {
        claim(env, &a, p);
    }
    let mut taken = 0;
    for p in players {
        match in_block(env, &a, p, |c| c.donate(0, 10)) {
            TryCommitResult::Ok => taken += 1,
            TryCommitResult::TxNonDeterministicError(_) => {}
            other => panic!("unexpected result {other:?}"),
        }
    }
    assert_eq!(taken, 3, "exactly the cost fits");
    env.advance_block();
    call(env, &a, "alice", |c| {
        assert_eq!(c.raised(0), 30);
        assert!(c.built(0));
    })
    .assert_success();
}

pub fn pot_has_a_cap_per_player(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    claim(env, &a, "bob");
    // The quay costs 30, so one player can lock 15 at most.
    call(env, &a, "alice", |c| c.pot_put(0, 10)).assert_success();
    call(env, &a, "alice", |c| {
        assert!(c.try_pot_put(0, 6).is_err(), "10 + 6 is over the cap of 15");
        c.pot_put(0, 5);
    })
    .assert_success();
    call(env, &a, "bob", |c| c.pot_put(0, 15)).assert_success();
    call(env, &a, "alice", |c| {
        assert_eq!(c.pot_of(0, who("alice")), 15);
        assert_eq!(c.pot_of(0, who("bob")), 15);
        assert_eq!(c.pot_total(0), 30);
        assert_eq!(c.coins_of(who("alice")), 75);
    })
    .assert_success();
}

pub fn leaving_the_pot_pays_a_fee_to_the_work(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    call(env, &a, "alice", |c| c.pot_put(1, 20)).assert_success();
    let result = call(env, &a, "alice", |c| c.pot_out(1, 10));
    result.assert_success();
    assert_eq!(result.filter_events::<PotMoved>(&a).len(), 1);
    call(env, &a, "alice", |c| {
        // 90 - 20 locked + 8 back (10 less the 20% fee of 2).
        assert_eq!(c.coins_of(who("alice")), 78);
        assert_eq!(c.pot_of(1, who("alice")), 10);
        assert_eq!(c.pot_total(1), 10);
        assert_eq!(c.raised(1), 2);
        assert_eq!(c.left(1), 38);
        assert!(c.try_pot_out(1, 11).is_err(), "cannot take out more than was locked");
    })
    .assert_success();
}

// Two players lock coins in the same pot in one block: both land and the pot adds them up.
pub fn pot_deposits_in_one_block_merge(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    claim(env, &a, "bob");
    assert_eq!(in_block(env, &a, "alice", |c| c.pot_put(2, 20)), TryCommitResult::Ok);
    assert_eq!(in_block(env, &a, "bob", |c| c.pot_put(2, 20)), TryCommitResult::Ok);
    env.advance_block();
    call(env, &a, "alice", |c| assert_eq!(c.pot_total(2), 40)).assert_success();
}

fn wait_days(env: &TestEnvironmentHandle, days: u64) {
    for _ in 0..days * village::DAY_BLOCKS {
        env.advance_block();
    }
}

// The pot pays 2% of the locked coins per full day, but only once the work is built.
pub fn pot_dividend_needs_a_built_work(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    claim(env, &a, "bob");
    call(env, &a, "alice", |c| c.pot_put(0, 10)).assert_success();
    wait_days(env, 2);
    call(env, &a, "alice", |c| assert!(c.try_pot_claim(0).is_err(), "not built yet")).assert_success();
    call(env, &a, "bob", |c| c.donate(0, 30)).assert_success();
    call(env, &a, "alice", |c| {
        assert_eq!(c.pot_claim(0), 0, "10 coins x 2% x 2 days rounds down to 0");
    })
    .assert_success();
    call(env, &a, "bob", |c| c.pot_put(1, 20)).assert_success();
    call(env, &a, "alice", |c| c.pot_put(0, 5)).assert_success();
    wait_days(env, 3);
    call(env, &a, "alice", |c| {
        let paid = c.pot_claim(0);
        assert!(paid <= 1, "15 coins x 2% x 3 days = 0.9, rounds down to 0 or 1, got {paid}");
    })
    .assert_success();
}

pub fn term_pays_after_three_days(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    call(env, &a, "alice", |c| c.term_deposit(60)).assert_success();
    call(env, &a, "alice", |c| {
        assert_eq!(c.term_of(who("alice")), 60);
        assert_eq!(c.coins_of(who("alice")), 30);
        assert!(c.try_term_deposit(10).is_err(), "one term at a time");
    })
    .assert_success();
    wait_days(env, 3);
    call(env, &a, "alice", |c| assert_eq!(c.term_withdraw(0), 60 + 6)).assert_success();
    call(env, &a, "alice", |c| {
        // 60 x 3.5% x 3 days = 6.3, rounded down.
        assert_eq!(c.coins_of(who("alice")), 96);
        assert_eq!(c.term_of(who("alice")), 0);
        assert!(c.try_term_withdraw(0).is_err(), "nothing left to take");
    })
    .assert_success();
}

pub fn leaving_the_term_early_gives_the_yield_to_the_work(env: &TestEnvironmentHandle, hash: &SHA256Hash) {
    let a = deploy(env, hash);
    claim(env, &a, "alice");
    call(env, &a, "alice", |c| c.term_deposit(80)).assert_success();
    wait_days(env, 2);
    call(env, &a, "alice", |c| assert_eq!(c.term_withdraw(1), 80)).assert_success();
    call(env, &a, "alice", |c| {
        // Principal back; the 2 days of yield (80 x 3.5% x 2 = 5.6, so 5) went to the bakery.
        assert_eq!(c.coins_of(who("alice")), 90);
        assert_eq!(c.raised(1), 5);
        assert_eq!(c.left(1), 35);
    })
    .assert_success();
}
