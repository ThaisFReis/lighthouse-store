#![cfg(test)]

use super::*;
use soroban_sdk::{
    testutils::{Address as _, Ledger},
    Address, Bytes, BytesN, Env,
};

const START: u64 = 1_000_000;
const DAY: u64 = 120;
const S1: u32 = 1;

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

/// Commits and reveals a day (moves the clock to the start of that day).
fn open_day(env: &Env, c: &WorldClient, day: u32, omen: u32) {
    at(env, START - 10);
    let s = salt(env, day as u8);
    c.commit(&day, &hash_of(env, day, omen, &s));
    at(env, START + DAY * (day as u64 - 1));
    c.reveal(&day, &omen, &s);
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
fn init_runs_once_and_starts_season_one() {
    let (_env, c, admin) = setup();
    assert_eq!(c.config().season, 1);
    assert_eq!(
        c.try_init(&admin, &START, &DAY, &7),
        Err(Ok(Error::AlreadyInitialized))
    );
}

#[test]
fn commit_then_reveal_publishes_the_omen_for_everyone() {
    let (env, c, _) = setup();
    let s = salt(&env, 7);
    c.commit(&1, &hash_of(&env, 1, 2, &s));
    assert_eq!(c.omen_of(&S1, &1), None);
    at(&env, START);
    c.reveal(&1, &2, &s);
    assert_eq!(c.omen_of(&S1, &1), Some(2));
}

#[test]
fn a_commitment_cannot_be_added_once_its_day_has_started() {
    let (env, c, _) = setup();
    let h = hash_of(&env, 1, 0, &salt(&env, 1));
    at(&env, START); // day 1 has started
    assert_eq!(c.try_commit(&1, &h), Err(Ok(Error::DayAlreadyStarted)));
    // a later day can still be committed
    c.commit(&2, &hash_of(&env, 2, 0, &salt(&env, 2)));
    at(&env, START + DAY);
    assert_eq!(
        c.try_commit(&3, &hash_of(&env, 3, 0, &salt(&env, 3))),
        Ok(Ok(()))
    );
    assert_eq!(
        c.try_commit(&2, &hash_of(&env, 2, 1, &salt(&env, 2))),
        Err(Ok(Error::DayAlreadyStarted))
    );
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
    assert_eq!(c.omen_of(&S1, &1), None);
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
    assert_eq!(c.night_choice(&S1, &player, &1), Some(2));
    assert_eq!(c.nights_played(&S1, &player), 1);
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
    assert_eq!(c.nights_played(&S1, &player), 2);
}

#[test]
fn a_choice_outside_the_valid_range_is_rejected() {
    let (env, c, _) = setup();
    let player = Address::generate(&env);
    open_day(&env, &c, 1, 0);
    assert_eq!(
        c.try_play_night(&player, &1, &u32::MAX),
        Err(Ok(Error::BadChoice))
    );
    assert_eq!(
        c.try_play_night(&player, &1, &MAX_CHOICES),
        Err(Ok(Error::BadChoice))
    );
    c.play_night(&player, &1, &(MAX_CHOICES - 1));
    assert_eq!(c.night_choice(&S1, &player, &1), Some(MAX_CHOICES - 1));
}

#[test]
fn choices_are_counted_for_everyone_to_read() {
    let (env, c, _) = setup();
    open_day(&env, &c, 1, 0);
    let (a, b, d) = (
        Address::generate(&env),
        Address::generate(&env),
        Address::generate(&env),
    );
    c.play_night(&a, &1, &0);
    c.play_night(&b, &1, &0);
    c.play_night(&d, &1, &2);
    assert_eq!(c.choice_count(&S1, &1, &0), 2);
    assert_eq!(c.choice_count(&S1, &1, &1), 0);
    assert_eq!(c.choice_count(&S1, &1, &2), 1);
    assert_eq!(c.choice_count(&S1, &2, &0), 0);
}

#[test]
fn players_are_independent() {
    let (env, c, _) = setup();
    open_day(&env, &c, 1, 0);
    let (a, b) = (Address::generate(&env), Address::generate(&env));
    c.play_night(&a, &1, &1);
    assert_eq!(c.night_choice(&S1, &b, &1), None);
    c.play_night(&b, &1, &0);
    assert_eq!(c.night_choice(&S1, &a, &1), Some(1));
    assert_eq!(c.night_choice(&S1, &b, &1), Some(0));
}

fn pack(reserve_3: bool, reserve_5: bool, vault_day: u32, scam: bool) -> u32 {
    (reserve_3 as u32) | ((reserve_5 as u32) << 1) | ((scam as u32) << 2) | (vault_day << 3)
}

#[test]
fn marks_are_written_once_per_player_per_season_and_only_on_the_last_day() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    at(&env, START + DAY * 2); // day 3
    assert_eq!(
        c.try_record_marks(&p, &pack(true, true, 1, false)),
        Err(Ok(Error::SeasonNotOver))
    );
    at(&env, START + DAY * 6); // day 7
    c.record_marks(&p, &pack(true, false, 1, true));
    assert_eq!(c.marks_of(&S1, &p), Some(pack(true, false, 1, true)));
    assert_eq!(
        c.try_record_marks(&p, &pack(false, false, 0, false)),
        Err(Ok(Error::AlreadyMarked))
    );
}

#[test]
fn marks_are_validated() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    at(&env, START + DAY * 6);
    // vault day above the season length
    assert_eq!(
        c.try_record_marks(&p, &pack(false, false, 8, false)),
        Err(Ok(Error::BadMarks))
    );
    // unknown high bits
    assert_eq!(c.try_record_marks(&p, &u32::MAX), Err(Ok(Error::BadMarks)));
    assert_eq!(c.marks_of(&S1, &p), None);
}

#[test]
fn the_marks_summary_counts_each_mark() {
    let (env, c, _) = setup();
    at(&env, START + DAY * 6);
    let (a, b, d) = (
        Address::generate(&env),
        Address::generate(&env),
        Address::generate(&env),
    );
    c.record_marks(&a, &pack(true, true, 1, false));
    c.record_marks(&b, &pack(false, true, 0, true));
    c.record_marks(&d, &pack(true, false, 3, true));
    let s = c.marks_summary(&S1);
    assert_eq!(s.players, 3);
    assert_eq!(s.reserve_3, 2);
    assert_eq!(s.reserve_5, 2);
    assert_eq!(s.vault, 2);
    assert_eq!(s.scam, 2);
}

#[test]
fn a_new_season_needs_the_previous_one_to_be_over() {
    let (env, c, _) = setup();
    let next = START + DAY * 20;
    at(&env, START + DAY * 3);
    assert_eq!(
        c.try_new_season(&next, &DAY, &7),
        Err(Ok(Error::SeasonNotOver))
    );
    at(&env, START + DAY * 7 - 1);
    assert_eq!(
        c.try_new_season(&next, &DAY, &7),
        Err(Ok(Error::SeasonNotOver))
    );
    at(&env, START + DAY * 7);
    assert_eq!(c.new_season(&next, &DAY, &7), 2);
    assert_eq!(c.config().season, 2);
    assert_eq!(c.config().start, next);
}

#[test]
fn seasons_keep_their_own_history() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    open_day(&env, &c, 1, 2);
    c.play_night(&p, &1, &1);
    at(&env, START + DAY * 7);
    let start2 = START + DAY * 10;
    c.new_season(&start2, &DAY, &7);
    // season 1 data stays readable, season 2 starts empty
    assert_eq!(c.omen_of(&1, &1), Some(2));
    assert_eq!(c.night_choice(&1, &p, &1), Some(1));
    assert_eq!(c.omen_of(&2, &1), None);
    assert_eq!(c.night_choice(&2, &p, &1), None);
    assert_eq!(c.nights_played(&2, &p), 0);
    // season 2: commit, reveal and play work again, and day 1 of season 2 is separate
    let s = salt(&env, 9);
    c.commit(&1, &hash_of(&env, 1, 3, &s));
    at(&env, start2);
    c.reveal(&1, &3, &s);
    assert_eq!(c.omen_of(&2, &1), Some(3));
    c.play_night(&p, &1, &0);
    assert_eq!(c.night_choice(&2, &p, &1), Some(0));
    assert_eq!(c.night_choice(&1, &p, &1), Some(1));
    assert_eq!(c.choice_count(&1, &1, &1), 1);
    assert_eq!(c.choice_count(&2, &1, &0), 1);
    // marks are per season too
    at(&env, start2 + DAY * 6);
    c.record_marks(&p, &pack(true, true, 1, false));
    assert_eq!(c.marks_summary(&1).players, 0);
    assert_eq!(c.marks_summary(&2).players, 1);
}

#[test]
fn the_commitment_preimage_matches_the_golden_vector() {
    // INV-04: the same bytes are hashed in Rust, JavaScript and GDScript.
    let env = Env::default();
    let h = hash_of(&env, 1, 2, &salt(&env, 7));
    let hex = "eb73adf21459d2d2959ac61e1c76343653bc06487765c0cfa2e29ff08ddbaea0";
    let mut out = [0u8; 32];
    for i in 0..32 {
        out[i] = u8::from_str_radix(&hex[2 * i..2 * i + 2], 16).unwrap();
    }
    assert_eq!(h.to_array(), out);
    // and the contract's own preimage function agrees
    assert_eq!(
        env.crypto()
            .sha256(&preimage(&env, 1, 2, &salt(&env, 7)))
            .to_bytes()
            .to_array(),
        out
    );
}

#[test]
fn instance_storage_stays_alive_through_every_write() {
    use soroban_sdk::testutils::Deployer as _;
    let (env, c, _) = setup();
    let base = env.ledger().sequence();
    let ttl = |env: &Env| env.deployer().get_contract_instance_ttl(&c.address);
    // late in the first bump window the instance is about to expire
    env.ledger().set_sequence_number(base + 450_000);
    let low = ttl(&env);
    assert!(low < TTL_THRESHOLD, "low ttl expected, got {low}");
    // every kind of write bumps it again
    c.commit(&1, &hash_of(&env, 1, 0, &salt(&env, 1)));
    assert!(ttl(&env) >= TTL_THRESHOLD, "commit must bump the instance");
    env.ledger().set_sequence_number(base + 450_000 + 450_000);
    at(&env, START);
    let s = salt(&env, 1);
    c.reveal(&1, &0, &s);
    assert!(ttl(&env) >= TTL_THRESHOLD, "reveal must bump the instance");
    env.ledger().set_sequence_number(base + 450_000 * 3);
    let p = Address::generate(&env);
    c.play_night(&p, &1, &0);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "play_night must bump the instance"
    );
    env.ledger().set_sequence_number(base + 450_000 * 4);
    at(&env, START + DAY * 6);
    c.record_marks(&p, &0);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "record_marks must bump the instance"
    );
}
