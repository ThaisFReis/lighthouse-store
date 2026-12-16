#![cfg(test)]

use super::*;
use soroban_sdk::{
    testutils::{Address as _, Ledger},
    Address, Bytes, BytesN, Env,
};

const START: u64 = 1_000_000;
const DAY: u64 = 120;

fn salt(env: &Env, n: u8) -> BytesN<32> {
    BytesN::from_array(env, &[n; 32])
}

fn hash_of(env: &Env, day: u32, omen: u32, s: &BytesN<32>) -> BytesN<32> {
    let mut b = Bytes::new(env);
    b.extend_from_array(&day.to_be_bytes());
    b.extend_from_array(&omen.to_be_bytes());
    b.extend_from_array(&s.to_array());
    env.crypto().sha256(&b).to_bytes()
}

fn setup() -> (Env, WorldClient<'static>, Address) {
    let env = Env::default();
    env.mock_all_auths();
    env.ledger().set_timestamp(START - 10);
    let id = env.register(World, ());
    let client = WorldClient::new(&env, &id);
    let admin = Address::generate(&env);
    client.init(&admin, &START, &DAY, &7);
    (env, client, admin)
}

fn at(env: &Env, t: u64) {
    env.ledger().set_timestamp(t);
}

#[test]
fn world_day_follows_the_clock_and_caps_at_the_season_end() {
    let (env, c, _) = setup();
    assert_eq!(c.current_day(), 0);
    at(&env, START);
    assert_eq!(c.current_day(), 1);
    at(&env, START + DAY - 1);
    assert_eq!(c.current_day(), 1);
    at(&env, START + DAY);
    assert_eq!(c.current_day(), 2);
    at(&env, START + DAY * 100);
    assert_eq!(c.current_day(), 7);
}

#[test]
fn init_runs_once() {
    let (env, c, admin) = setup();
    assert_eq!(
        c.try_init(&admin, &START, &DAY, &7),
        Err(Ok(Error::AlreadyInitialized))
    );
    let _ = env;
}

#[test]
fn commit_then_reveal_publishes_the_omen_for_everyone() {
    let (env, c, _) = setup();
    let s = salt(&env, 7);
    c.commit(&1, &hash_of(&env, 1, 2, &s));
    assert_eq!(c.omen_of(&1), None);
    at(&env, START);
    c.reveal(&1, &2, &s);
    assert_eq!(c.omen_of(&1), Some(2));
}

#[test]
fn a_day_cannot_be_revealed_before_it_starts() {
    let (env, c, _) = setup();
    let s = salt(&env, 1);
    c.commit(&2, &hash_of(&env, 2, 0, &s));
    at(&env, START); // only day 1 has started
    assert_eq!(c.try_reveal(&2, &0, &s), Err(Ok(Error::DayNotStarted)));
}

#[test]
fn a_wrong_omen_or_salt_is_rejected() {
    let (env, c, _) = setup();
    let s = salt(&env, 3);
    c.commit(&1, &hash_of(&env, 1, 1, &s));
    at(&env, START);
    assert_eq!(c.try_reveal(&1, &2, &s), Err(Ok(Error::RevealMismatch)));
    assert_eq!(
        c.try_reveal(&1, &1, &salt(&env, 4)),
        Err(Ok(Error::RevealMismatch))
    );
    assert_eq!(c.omen_of(&1), None);
    c.reveal(&1, &1, &s);
    assert_eq!(c.try_reveal(&1, &1, &s), Err(Ok(Error::AlreadyRevealed)));
}

#[test]
fn reveal_needs_a_prior_commitment_and_a_valid_omen() {
    let (env, c, _) = setup();
    at(&env, START);
    assert_eq!(
        c.try_reveal(&1, &0, &salt(&env, 1)),
        Err(Ok(Error::NotCommitted))
    );
    assert_eq!(
        c.try_reveal(&1, &9, &salt(&env, 1)),
        Err(Ok(Error::BadOmen))
    );
}

#[test]
fn a_day_can_be_committed_only_once_and_only_within_the_season() {
    let (env, c, _) = setup();
    let h = hash_of(&env, 1, 0, &salt(&env, 1));
    c.commit(&1, &h);
    assert_eq!(c.try_commit(&1, &h), Err(Ok(Error::AlreadyCommitted)));
    assert_eq!(c.try_commit(&0, &h), Err(Ok(Error::BadDay)));
    assert_eq!(c.try_commit(&8, &h), Err(Ok(Error::BadDay)));
}

#[test]
fn a_night_is_recorded_once_and_never_ahead_of_the_world_day() {
    let (env, c, _) = setup();
    let player = Address::generate(&env);
    let s1 = salt(&env, 1);
    let s2 = salt(&env, 2);
    c.commit(&1, &hash_of(&env, 1, 3, &s1));
    c.commit(&2, &hash_of(&env, 2, 0, &s2));

    at(&env, START);
    // sealed: the night cannot be played yet
    assert_eq!(
        c.try_play_night(&player, &1, &0),
        Err(Ok(Error::NotRevealed))
    );
    c.reveal(&1, &3, &s1);
    c.play_night(&player, &1, &2);
    assert_eq!(c.night_choice(&player, &1), Some(2));
    assert_eq!(c.nights_played(&player), 1);
    assert_eq!(
        c.try_play_night(&player, &1, &1),
        Err(Ok(Error::AlreadyPlayed))
    );
    // day 2 has not begun
    assert_eq!(
        c.try_play_night(&player, &2, &0),
        Err(Ok(Error::DayNotStarted))
    );

    // a player who was away can still catch up on a past night
    at(&env, START + DAY * 3);
    c.reveal(&2, &0, &s2);
    c.play_night(&player, &2, &1);
    assert_eq!(c.nights_played(&player), 2);
}

#[test]
fn players_are_independent() {
    let (env, c, _) = setup();
    let a = Address::generate(&env);
    let b = Address::generate(&env);
    let s = salt(&env, 9);
    c.commit(&1, &hash_of(&env, 1, 1, &s));
    at(&env, START);
    c.reveal(&1, &1, &s);
    c.play_night(&a, &1, &0);
    assert_eq!(c.night_choice(&b, &1), None);
    assert_eq!(c.nights_played(&b), 0);
}
