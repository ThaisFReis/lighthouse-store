use std::{
    cell::Cell,
    panic::{AssertUnwindSafe, UnwindSafe},
};

use load::{LoadClient, register_mock_contract};
use thruput_sdk::*;

static NONCE: SHA256Hash = thruput_sdk::sha256_static!("LOAD_NONCE");

fn who(name: &str) -> ContractAddress {
    ContractAddress::named(name)
}

fn setup(capacity: u64) -> (TestEnvironmentHandle, ContractAddress) {
    let env = TestEnvironment::no_cost();
    let hash = *register_mock_contract(&env).as_hash();
    let address = Cell::new(ContractAddress::default());
    env.transact(|tx| {
        tx.call(&who("deployer")).run(AssertUnwindSafe(|| {
            let deployed = deploy_contract(&NONCE, &hash);
            LoadClient::new(&deployed).initialize(capacity);
            address.set(deployed);
        }))
    })
    .assert_success();
    env.advance_block();
    (env, address.get())
}

fn in_block(
    env: &TestEnvironmentHandle,
    a: &ContractAddress,
    caller: &str,
    op: impl FnOnce(&LoadClient) + UnwindSafe,
) -> TryCommitResult {
    env.transact_manual(|tx| {
        tx.call(&who(caller))
            .run(|| op(&LoadClient::new(a)))
            .assert_success();
        tx.try_commit_transaction()
    })
}

fn read(
    env: &TestEnvironmentHandle,
    a: &ContractAddress,
    check: impl FnOnce(&LoadClient) + UnwindSafe,
) {
    env.transact(|tx| tx.call(&who("reader")).run(|| check(&LoadClient::new(a))))
        .assert_success();
}

#[test]
fn mergeable_gifts_in_one_block_all_land() {
    let (env, a) = setup(100);
    for p in ["alice", "bob", "carol", "dave"] {
        assert_eq!(in_block(&env, &a, p, |c| c.give(5)), TryCommitResult::Ok);
    }
    env.advance_block();
    read(&env, &a, |c| {
        assert_eq!(c.total(), 20);
        assert_eq!(c.left(), 80);
        assert_eq!(c.given_by(who("bob")), 5);
    });
}

// Read-then-write with equal amounts: every transaction writes the same number, so they all commit
// and all but one gift is silently lost.
#[test]
fn a_plain_counter_loses_equal_gifts() {
    let (env, a) = setup(100);
    for p in ["alice", "bob", "carol", "dave"] {
        assert_eq!(
            in_block(&env, &a, p, |c| c.give_plain(5)),
            TryCommitResult::Ok
        );
    }
    env.advance_block();
    read(&env, &a, |c| {
        assert_eq!(c.plain_total(), 5, "20 given, 5 kept")
    });
}

// With different amounts the writes disagree and only the first is taken.
#[test]
fn a_plain_counter_refuses_different_gifts_in_one_block() {
    let (env, a) = setup(100);
    let taken = [("alice", 1), ("bob", 2), ("carol", 3), ("dave", 4)]
        .into_iter()
        .filter(|(p, n)| {
            let n = *n;
            in_block(&env, &a, p, move |c| c.give_plain(n)) == TryCommitResult::Ok
        })
        .count();
    assert_eq!(taken, 1);
    env.advance_block();
    read(&env, &a, |c| assert_eq!(c.plain_total(), 1));
}
