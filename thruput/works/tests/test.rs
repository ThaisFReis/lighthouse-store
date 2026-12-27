use std::{
    cell::Cell,
    panic::{AssertUnwindSafe, UnwindSafe},
};

use thruput_sdk::*;
use works::{COSTS, Given, ROUNDS, WorksClient, register_mock_contract};

static NONCE: SHA256Hash = thruput_sdk::sha256_static!("WORKS_NONCE");

fn who(name: &str) -> ContractAddress {
    ContractAddress::named(name)
}

fn setup() -> (TestEnvironmentHandle, ContractAddress) {
    let env = TestEnvironment::no_cost();
    let hash = *register_mock_contract(&env).as_hash();
    let address = Cell::new(ContractAddress::default());
    env.transact(|tx| {
        tx.call(&who("deployer")).run(AssertUnwindSafe(|| {
            let deployed = deploy_contract(&NONCE, &hash);
            WorksClient::new(&deployed).initialize();
            address.set(deployed);
        }))
    })
    .assert_success();
    env.advance_block();
    (env, address.get())
}

fn call(
    env: &TestEnvironmentHandle,
    a: &ContractAddress,
    caller: &str,
    op: impl FnOnce(&WorksClient) + UnwindSafe,
) {
    env.transact(|tx| tx.call(&who(caller)).run(|| op(&WorksClient::new(a))))
        .assert_success();
    env.advance_block();
}

fn in_block(
    env: &TestEnvironmentHandle,
    a: &ContractAddress,
    caller: &str,
    op: impl FnOnce(&WorksClient) + UnwindSafe,
) -> TryCommitResult {
    env.transact_manual(|tx| {
        tx.call(&who(caller))
            .run(|| op(&WorksClient::new(a)))
            .assert_success();
        tx.try_commit_transaction()
    })
}

#[test]
fn donations_add_up_and_the_next_round_opens() {
    let (env, a) = setup();
    call(&env, &a, "alice", |c| {
        assert_eq!(c.current(), 0);
        assert_eq!(c.left(0), COSTS[0]);
        c.donate(0, 10);
    });
    call(&env, &a, "bob", |c| {
        assert_eq!(c.raised(0), 10);
        assert_eq!(c.donated_by(0, who("alice")), 10);
        assert_eq!(c.donated_by(0, who("bob")), 0);
        c.donate(0, COSTS[0] - 10);
    });
    call(&env, &a, "alice", |c| {
        assert_eq!(c.left(0), 0);
        assert_eq!(c.current(), 1, "a full work opens the next round");
        assert_eq!(c.left(1), COSTS[1]);
        assert_eq!(c.left(4), COSTS[0], "the four works repeat");
        assert_eq!(c.left(ROUNDS - 1), COSTS[3]);
    });
}

#[test]
fn bad_donations_are_rejected() {
    let (env, a) = setup();
    call(&env, &a, "alice", |c| {
        assert!(c.try_donate(0, 0).is_err(), "zero amount");
        assert!(c.try_donate(ROUNDS, 1).is_err(), "no such round");
        assert!(c.try_donate(1, 1).is_err(), "a round that is not open yet");
        assert_eq!(c.raised(0), 0);
    });
}

#[test]
fn a_block_cannot_overfill_a_work() {
    let (env, a) = setup();
    let mut taken = 0;
    for p in ["alice", "bob", "carol", "dave"] {
        match in_block(&env, &a, p, |c| c.donate(0, 10)) {
            TryCommitResult::Ok => taken += 1,
            TryCommitResult::TxNonDeterministicError(_) => {}
            other => panic!("unexpected result {other:?}"),
        }
    }
    assert_eq!(taken, 3, "exactly the cost fits");
    env.advance_block();
    call(&env, &a, "alice", |c| assert_eq!(c.raised(0), 30));
}

// The wall and the ranking are built by the page from these events.
#[test]
fn every_gift_is_announced() {
    let (env, a) = setup();
    let result = env.transact(|tx| {
        tx.call(&who("alice"))
            .run(|| WorksClient::new(&a).donate(0, 7))
    });
    result.assert_success();
    let given = result.filter_events::<Given>(&a);
    assert_eq!(given.len(), 1);
    assert_eq!(
        (given[0].payload().giver, given[0].payload().amount),
        (who("alice"), 7)
    );
}
