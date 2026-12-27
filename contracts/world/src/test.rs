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

/// Seven omens of a test season, in day order.
const OMENS7: [u32; 7] = [2, 0, 3, 1, 1, 0, 2];
/// The scoring window of a season: WINDOW_DAYS rate days.
const WINDOW: u64 = DAY * WINDOW_DAYS as u64;

/// Commits the seven days of the current season (the opening has not happened yet).
fn commit_all(env: &Env, c: &WorldClient) {
    for d in 1..=7u32 {
        let s = salt(env, d as u8);
        c.commit(&d, &hash_of(env, d, OMENS7[d as usize - 1], &s));
    }
}

/// Reveals the seven days of the current season (the season has opened).
fn reveal_all(env: &Env, c: &WorldClient) {
    for d in 1..=7u32 {
        c.reveal(&d, &OMENS7[d as usize - 1], &salt(env, d as u8));
    }
}

/// Commits the first season before it opens, moves the clock to the opening and reveals every day.
fn open_season(env: &Env, c: &WorldClient) {
    at(env, START - 10);
    commit_all(env, c);
    at(env, START);
    reveal_all(env, c);
}

/// A player plays the whole week of the current season, one night after the other.
fn play_week(c: &WorldClient, p: &Address) {
    for d in 1..=7u32 {
        c.play_night(p, &d, &(d % MAX_CHOICES));
    }
}

#[test]
fn the_day_clock_counts_rate_days_and_caps_at_the_window() {
    let (env, c, _) = setup();
    assert_eq!(c.current_day(), 0);
    at(&env, START);
    assert_eq!(c.current_day(), 1);
    at(&env, START + DAY - 1);
    assert_eq!(c.current_day(), 1);
    at(&env, START + DAY);
    assert_eq!(c.current_day(), 2);
    // the story has 7 days but the season window is 30 rate days
    at(&env, START + DAY * 20);
    assert_eq!(c.current_day(), 21);
    at(&env, START + DAY * 1000);
    assert_eq!(c.current_day(), WINDOW_DAYS);
    assert_eq!(WINDOW_DAYS, 30);
    assert_eq!(c.window_end(), START + WINDOW);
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
fn commitments_close_when_the_season_opens() {
    let (env, c, _) = setup();
    let h = hash_of(&env, 1, 0, &salt(&env, 1));
    c.commit(&2, &hash_of(&env, 2, 0, &salt(&env, 2)));
    at(&env, START - 1);
    c.commit(&3, &hash_of(&env, 3, 0, &salt(&env, 3)));
    at(&env, START); // the season is open: no day can be sealed any more, not even a later one
    assert_eq!(c.try_commit(&1, &h), Err(Ok(Error::DayAlreadyStarted)));
    assert_eq!(
        c.try_commit(&4, &hash_of(&env, 4, 0, &salt(&env, 4))),
        Err(Ok(Error::DayAlreadyStarted))
    );
}

#[test]
fn no_day_can_be_revealed_before_the_season_opens() {
    let (env, c, _) = setup();
    let s = salt(&env, 1);
    c.commit(&2, &hash_of(&env, 2, 0, &s));
    at(&env, START - 1);
    assert_eq!(c.try_reveal(&2, &0, &s), Err(Ok(Error::DayNotStarted)));
    at(&env, START); // day 2 is revealable at once: it does not wait for its world day
    c.reveal(&2, &0, &s);
    assert_eq!(c.omen_of(&S1, &2), Some(0));
}

#[test]
fn all_seven_days_are_revealed_at_the_opening_in_any_order() {
    let (env, c, _) = setup();
    at(&env, START - 10);
    commit_all(&env, &c);
    at(&env, START);
    for d in [7u32, 3, 1, 5, 2, 6, 4] {
        c.reveal(&d, &OMENS7[d as usize - 1], &salt(&env, d as u8));
    }
    for d in 1..=7u32 {
        assert_eq!(c.omen_of(&S1, &d), Some(OMENS7[d as usize - 1]));
    }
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
fn a_day_can_be_committed_only_once_and_only_within_the_story() {
    let (env, c, _) = setup();
    let h = hash_of(&env, 1, 0, &salt(&env, 1));
    c.commit(&1, &h);
    assert_eq!(c.try_commit(&1, &h), Err(Ok(Error::AlreadyCommitted)));
    assert_eq!(c.try_commit(&0, &h), Err(Ok(Error::BadDay)));
    assert_eq!(c.try_commit(&8, &h), Err(Ok(Error::BadDay)));
}

#[test]
fn a_night_needs_its_omen_and_is_recorded_once() {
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
    // day 2 is in order but still sealed
    assert_eq!(
        c.try_play_night(&player, &2, &0),
        Err(Ok(Error::NotRevealed))
    );
    // revealed at the same instant: the player does not wait for a world day
    c.reveal(&2, &0, &s2);
    c.play_night(&player, &2, &1);
    assert_eq!(c.nights_played(&S1, &player), 2);
}

#[test]
fn nights_are_played_in_order_and_inside_the_story() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    open_season(&env, &c);
    assert_eq!(c.try_play_night(&p, &2, &0), Err(Ok(Error::NotInOrder)));
    assert_eq!(c.try_play_night(&p, &7, &0), Err(Ok(Error::NotInOrder)));
    assert_eq!(c.try_play_night(&p, &0, &0), Err(Ok(Error::BadDay)));
    assert_eq!(c.try_play_night(&p, &8, &0), Err(Ok(Error::BadDay)));
    c.play_night(&p, &1, &0);
    assert_eq!(c.try_play_night(&p, &3, &0), Err(Ok(Error::NotInOrder)));
    c.play_night(&p, &2, &1);
    assert_eq!(c.try_play_night(&p, &2, &1), Err(Ok(Error::AlreadyPlayed)));
    assert_eq!(c.nights_played(&S1, &p), 2);
}

#[test]
fn a_player_plays_the_whole_week_back_to_back_with_no_clock() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    open_season(&env, &c);
    // the ledger clock never moves: there is nothing to wait for
    play_week(&c, &p);
    assert_eq!(c.nights_played(&S1, &p), 7);
    assert_eq!(c.night_choice(&S1, &p, &7), Some(7 % MAX_CHOICES));
}

#[test]
fn players_of_a_season_see_the_same_omens_and_keep_their_own_pace() {
    let (env, c, _) = setup();
    let (a, b) = (Address::generate(&env), Address::generate(&env));
    open_season(&env, &c);
    c.play_night(&a, &1, &0);
    c.play_night(&a, &2, &0);
    c.play_night(&a, &3, &0);
    c.play_night(&b, &1, &1);
    assert_eq!(c.nights_played(&S1, &a), 3);
    assert_eq!(c.nights_played(&S1, &b), 1);
    for d in 1..=7u32 {
        assert_eq!(c.omen_of(&S1, &d), Some(OMENS7[d as usize - 1]));
    }
    assert_eq!(c.choice_count(&S1, &1, &0), 1);
    assert_eq!(c.choice_count(&S1, &1, &1), 1);
    assert_eq!(c.choice_count(&S1, &2, &0), 1);
}

#[test]
fn a_choice_outside_the_valid_range_is_rejected() {
    let (env, c, _) = setup();
    let player = Address::generate(&env);
    open_season(&env, &c);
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
    open_season(&env, &c);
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
    open_season(&env, &c);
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
fn marks_are_written_once_after_the_seventh_night() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    open_season(&env, &c);
    // a player who has not played yet, and one who has played six nights, cannot share marks
    assert_eq!(
        c.try_record_marks(&p, &pack(true, true, 1, false)),
        Err(Ok(Error::SeasonNotOver))
    );
    for d in 1..=6u32 {
        c.play_night(&p, &d, &0);
    }
    assert_eq!(
        c.try_record_marks(&p, &pack(true, true, 1, false)),
        Err(Ok(Error::SeasonNotOver))
    );
    c.play_night(&p, &7, &0);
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
    open_season(&env, &c);
    play_week(&c, &p);
    // vault day above the story length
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
    open_season(&env, &c);
    let (a, b, d) = (
        Address::generate(&env),
        Address::generate(&env),
        Address::generate(&env),
    );
    for p in [&a, &b, &d] {
        play_week(&c, p);
    }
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
fn marks_written_after_the_window_closes_are_kept_but_not_counted() {
    let (env, c, _) = setup();
    let (inside, late) = (Address::generate(&env), Address::generate(&env));
    open_season(&env, &c);
    play_week(&c, &inside);
    play_week(&c, &late);
    at(&env, START + WINDOW - 1);
    c.record_marks(&inside, &pack(true, true, 2, false));
    // the window is over: a player may still finish, but the scoreboard is closed
    at(&env, START + WINDOW);
    c.record_marks(&late, &pack(true, false, 3, true));
    assert_eq!(c.marks_of(&S1, &late), Some(pack(true, false, 3, true)));
    let s = c.marks_summary(&S1);
    assert_eq!(s.players, 1);
    assert_eq!(s.scam, 0);
    assert_eq!(s.reserve_3, 1);
    // nights are still playable after the close
    let latecomer = Address::generate(&env);
    play_week(&c, &latecomer);
    assert_eq!(c.nights_played(&S1, &latecomer), 7);
}

#[test]
fn a_new_season_needs_the_window_of_the_previous_one_to_close() {
    let (env, c, _) = setup();
    let next = START + WINDOW * 2;
    at(&env, START + DAY * 3);
    assert_eq!(
        c.try_new_season(&next, &DAY, &7),
        Err(Ok(Error::SeasonNotOver))
    );
    // the seven story days being over is not enough: the window is a month
    at(&env, START + DAY * 7);
    assert_eq!(
        c.try_new_season(&next, &DAY, &7),
        Err(Ok(Error::SeasonNotOver))
    );
    at(&env, START + WINDOW - 1);
    assert_eq!(
        c.try_new_season(&next, &DAY, &7),
        Err(Ok(Error::SeasonNotOver))
    );
    at(&env, START + WINDOW);
    assert_eq!(c.new_season(&next, &DAY, &7), 2);
    assert_eq!(c.config().season, 2);
    assert_eq!(c.config().start, next);
    assert_eq!(c.window_end(), next + WINDOW);
}

#[test]
fn seasons_keep_their_own_history() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    open_season(&env, &c);
    c.play_night(&p, &1, &1);
    at(&env, START + WINDOW);
    let start2 = START + WINDOW + DAY * 10;
    c.new_season(&start2, &DAY, &7);
    // season 1 data stays readable, season 2 starts empty
    assert_eq!(c.omen_of(&1, &1), Some(OMENS7[0]));
    assert_eq!(c.night_choice(&1, &p, &1), Some(1));
    assert_eq!(c.omen_of(&2, &1), None);
    assert_eq!(c.night_choice(&2, &p, &1), None);
    assert_eq!(c.nights_played(&2, &p), 0);
    // season 2: commit before its opening, reveal at the opening, and the player starts again from day 1
    commit_all(&env, &c);
    at(&env, start2);
    reveal_all(&env, &c);
    assert_eq!(c.omen_of(&2, &1), Some(OMENS7[0]));
    c.play_night(&p, &1, &0);
    assert_eq!(c.night_choice(&2, &p, &1), Some(0));
    assert_eq!(c.night_choice(&1, &p, &1), Some(1));
    assert_eq!(c.choice_count(&1, &1, &1), 1);
    assert_eq!(c.choice_count(&2, &1, &0), 1);
    // marks are per season too
    for d in 2..=7u32 {
        c.play_night(&p, &d, &0);
    }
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
    c.commit(&1, &hash_of(&env, 1, OMENS7[0], &salt(&env, 1)));
    assert!(ttl(&env) >= TTL_THRESHOLD, "commit must bump the instance");
    for d in 2..=7u32 {
        c.commit(
            &d,
            &hash_of(&env, d, OMENS7[d as usize - 1], &salt(&env, d as u8)),
        );
    }
    env.ledger().set_sequence_number(base + 450_000 + 450_000);
    at(&env, START);
    c.reveal(&1, &OMENS7[0], &salt(&env, 1));
    assert!(ttl(&env) >= TTL_THRESHOLD, "reveal must bump the instance");
    for d in 2..=7u32 {
        c.reveal(&d, &OMENS7[d as usize - 1], &salt(&env, d as u8));
    }
    env.ledger().set_sequence_number(base + 450_000 * 3);
    let p = Address::generate(&env);
    c.play_night(&p, &1, &0);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "play_night must bump the instance"
    );
    for d in 2..=7u32 {
        c.play_night(&p, &d, &0);
    }
    env.ledger().set_sequence_number(base + 450_000 * 4);
    c.record_marks(&p, &0);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "record_marks must bump the instance"
    );
}

// ---- T-037: decoration store priced from the oracle (DEC-032) ----

mod mock_oracle {
    use super::super::{OracleAsset, PriceData};
    use soroban_sdk::{contract, contractimpl, contracttype, Env};

    #[contracttype]
    enum K {
        Price,
        Stamp,
        Empty,
    }

    /// Stands in for the Reflector contract: same three reads, price set by the test.
    #[contract]
    pub struct MockOracle;

    #[contractimpl]
    impl MockOracle {
        pub fn set(env: Env, price: i128, stamp: u64) {
            env.storage().instance().set(&K::Price, &price);
            env.storage().instance().set(&K::Stamp, &stamp);
            env.storage().instance().set(&K::Empty, &false);
        }
        pub fn clear(env: Env) {
            env.storage().instance().set(&K::Empty, &true);
        }
        pub fn resolution(_env: Env) -> u32 {
            300
        }
        pub fn decimals(_env: Env) -> u32 {
            14
        }
        pub fn lastprice(env: Env, asset: OracleAsset) -> Option<PriceData> {
            // only XLM is listed here, like the one the game reads
            match asset {
                OracleAsset::Other(s) if s == soroban_sdk::symbol_short!("XLM") => {}
                _ => return None,
            }
            if env.storage().instance().get(&K::Empty).unwrap_or(true) {
                return None;
            }
            Some(PriceData {
                price: env.storage().instance().get(&K::Price)?,
                timestamp: env.storage().instance().get(&K::Stamp)?,
            })
        }
    }
}
use mock_oracle::{MockOracle, MockOracleClient};

/// 0.1 USD at the oracle's 14 decimals.
const R0: i128 = 10_000_000_000_000;

fn with_oracle() -> (Env, WorldClient<'static>, MockOracleClient<'static>) {
    let (env, c, _) = setup();
    let oid = env.register(MockOracle, ());
    let oracle = MockOracleClient::new(&env, &oid);
    c.set_oracle(&oid);
    (env, c, oracle)
}

/// Moves the clock to the start of `day`, publishes `price` as fresh, and rolls the day's rate.
fn roll(env: &Env, c: &WorldClient, o: &MockOracleClient, day: u32, price: i128) -> i128 {
    at(env, START + DAY * (day as u64 - 1));
    o.set(&price, &env.ledger().timestamp());
    c.roll_rate(&day)
}

#[test]
fn the_oracle_can_only_be_set_after_init() {
    let env = Env::default();
    env.mock_all_auths();
    let id = env.register(World, ());
    let c = WorldClient::new(&env, &id);
    let o = env.register(MockOracle, ());
    assert_eq!(c.try_set_oracle(&o), Err(Ok(Error::NotInitialized)));
}

#[test]
fn the_first_rate_of_a_season_is_the_oracle_price_and_the_reference() {
    let (env, c, o) = with_oracle();
    assert_eq!(roll(&env, &c, &o, 1, R0), R0);
    assert_eq!(c.rate_of(&S1, &1), Some(R0));
    assert_eq!(c.rate_ref(&S1), Some(R0));
    // the reference stays on the first rate
    assert_eq!(roll(&env, &c, &o, 2, R0 * 11 / 10), R0 * 11 / 10);
    assert_eq!(c.rate_ref(&S1), Some(R0));
}

#[test]
fn a_day_rate_moves_at_most_15_percent_from_the_last_rate() {
    let (env, c, o) = with_oracle();
    roll(&env, &c, &o, 1, R0);
    // the market doubles: the rate only follows by +15%
    assert_eq!(roll(&env, &c, &o, 2, R0 * 2), R0 * 115 / 100);
    // inside the band the oracle value is used as it is
    assert_eq!(roll(&env, &c, &o, 3, R0 * 118 / 100), R0 * 118 / 100);
    // the market halves: -15% from the previous rate (1.18 R0)
    assert_eq!(roll(&env, &c, &o, 4, R0 / 2), R0 * 118 / 100 * 85 / 100);
}

#[test]
fn a_stale_or_missing_oracle_price_keeps_the_previous_rate() {
    let (env, c, o) = with_oracle();
    roll(&env, &c, &o, 1, R0);
    // day 2: the price is older than two oracle resolutions (600 s)
    at(&env, START + DAY);
    o.set(&(R0 * 2), &(env.ledger().timestamp() - 601));
    assert_eq!(c.roll_rate(&2), R0);
    // day 3: the oracle has no price at all
    at(&env, START + DAY * 2);
    o.clear();
    assert_eq!(c.roll_rate(&3), R0);
    // exactly two resolutions old is still fresh
    at(&env, START + DAY * 3);
    o.set(&(R0 * 11 / 10), &(env.ledger().timestamp() - 600));
    assert_eq!(c.roll_rate(&4), R0 * 11 / 10);
}

#[test]
fn without_any_usable_price_there_is_no_rate() {
    let (env, c, o) = with_oracle();
    at(&env, START);
    o.clear();
    assert_eq!(c.try_roll_rate(&1), Err(Ok(Error::NoRate)));
    o.set(&R0, &(env.ledger().timestamp() - 5000));
    assert_eq!(c.try_roll_rate(&1), Err(Ok(Error::NoRate)));
    assert_eq!(c.rate_of(&S1, &1), None);
}

#[test]
fn rolling_needs_the_oracle_and_a_started_day_and_sticks_once_done() {
    let (env, c, _) = setup();
    at(&env, START);
    assert_eq!(c.try_roll_rate(&1), Err(Ok(Error::NoOracle)));

    let (env, c, o) = with_oracle();
    at(&env, START);
    o.set(&R0, &env.ledger().timestamp());
    assert_eq!(c.try_roll_rate(&2), Err(Ok(Error::DayNotStarted)));
    assert_eq!(c.try_roll_rate(&0), Err(Ok(Error::BadDay)));
    assert_eq!(c.try_roll_rate(&8), Err(Ok(Error::DayNotStarted)));
    assert_eq!(c.try_roll_rate(&(WINDOW_DAYS + 1)), Err(Ok(Error::BadDay)));
    assert_eq!(c.roll_rate(&1), R0);
    // a later oracle move cannot rewrite the day
    o.set(&(R0 * 11 / 10), &env.ledger().timestamp());
    assert_eq!(c.roll_rate(&1), R0);
    assert_eq!(c.rate_of(&S1, &1), Some(R0));
}

#[test]
fn a_skipped_day_clamps_against_the_last_rolled_day() {
    let (env, c, o) = with_oracle();
    roll(&env, &c, &o, 1, R0);
    // days 2 and 3 were never rolled; day 4 compares with day 1
    assert_eq!(roll(&env, &c, &o, 4, R0 * 3), R0 * 115 / 100);
    assert_eq!(c.rate_of(&S1, &2), None);
}

#[test]
fn a_decoration_costs_its_base_coins_scaled_by_the_rate_and_rounded_up() {
    let (env, c, o) = with_oracle();
    // ids: 0 painting, 1 clock, 2 fern, 3 bottle, 4 rug, 5 lights
    assert_eq!(DECOR_BASE, [20, 15, 10, 25, 15, 30]);
    roll(&env, &c, &o, 1, R0);
    for id in 0..DECOR_COUNT {
        assert_eq!(c.decor_price(&S1, &1, &id), DECOR_BASE[id as usize]);
    }
    roll(&env, &c, &o, 2, R0 * 115 / 100); // +15%
    assert_eq!(c.decor_price(&S1, &2, &0), 23); // 20 * 1.15
    assert_eq!(c.decor_price(&S1, &2, &2), 12); // 11.5 rounds up
    roll(&env, &c, &o, 3, R0 * 85 / 100 * 115 / 100); // the band's lower edge: 0.9775 R0
    assert_eq!(c.decor_price(&S1, &3, &0), 20); // 19.55 rounds up, never below the cost
    assert_eq!(c.decor_price(&S1, &3, &5), 30); // 29.325 rounds up
}

#[test]
fn a_price_needs_a_rolled_day_and_a_known_decoration() {
    let (env, c, o) = with_oracle();
    assert_eq!(c.try_decor_price(&S1, &1, &0), Err(Ok(Error::NoRate)));
    roll(&env, &c, &o, 1, R0);
    assert_eq!(
        c.try_decor_price(&S1, &1, &DECOR_COUNT),
        Err(Ok(Error::BadDecor))
    );
}

#[test]
fn buying_records_the_piece_once_at_the_price_of_the_day() {
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    assert_eq!(c.decor_of(&S1, &p), 0);
    c.buy_decor(&p, &1, &5, &DECOR_BASE[5]);
    assert_eq!(c.decor_of(&S1, &p), 1 << 5);
    c.buy_decor(&p, &1, &0, &DECOR_BASE[0]);
    assert_eq!(c.decor_of(&S1, &p), (1 << 5) | 1);
    assert_eq!(
        c.try_buy_decor(&p, &1, &5, &DECOR_BASE[5]),
        Err(Ok(Error::AlreadyOwned))
    );
}

#[test]
fn buying_is_refused_for_a_wrong_price_piece_or_day() {
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    assert_eq!(
        c.try_buy_decor(&p, &1, &2, &(DECOR_BASE[2] - 1)),
        Err(Ok(Error::WrongPrice))
    );
    assert_eq!(
        c.try_buy_decor(&p, &1, &DECOR_COUNT, &1),
        Err(Ok(Error::BadDecor))
    );
    // day 2 has no rate yet
    assert_eq!(
        c.try_buy_decor(&p, &2, &2, &DECOR_BASE[2]),
        Err(Ok(Error::DayNotStarted))
    );
    at(&env, START + DAY);
    assert_eq!(
        c.try_buy_decor(&p, &2, &2, &DECOR_BASE[2]),
        Err(Ok(Error::NoRate))
    );
    assert_eq!(c.decor_of(&S1, &p), 0);
}

#[test]
fn a_piece_bought_on_a_later_day_pays_that_days_price() {
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    roll(&env, &c, &o, 2, R0 * 11 / 10);
    // 25 * 1.10 = 27.5 -> 28
    assert_eq!(c.try_buy_decor(&p, &2, &3, &25), Err(Ok(Error::WrongPrice)));
    c.buy_decor(&p, &2, &3, &28);
    assert_eq!(c.decor_of(&S1, &p), 1 << 3);
}

#[test]
fn players_own_their_decorations_independently() {
    let (env, c, o) = with_oracle();
    let a = Address::generate(&env);
    let b = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    c.buy_decor(&a, &1, &1, &DECOR_BASE[1]);
    assert_eq!(c.decor_of(&S1, &a), 1 << 1);
    assert_eq!(c.decor_of(&S1, &b), 0);
    c.buy_decor(&b, &1, &1, &DECOR_BASE[1]);
}

#[test]
fn a_new_season_starts_with_no_decorations_and_its_own_reference_rate() {
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    c.buy_decor(&p, &1, &0, &DECOR_BASE[0]);
    at(&env, START + WINDOW);
    let start2 = START + WINDOW + DAY;
    c.new_season(&start2, &DAY, &7);
    assert_eq!(c.decor_of(&2, &p), 0);
    assert_eq!(c.decor_of(&S1, &p), 1);
    at(&env, start2);
    o.set(&(R0 * 2), &env.ledger().timestamp());
    // season 2 begins from the oracle price, with its own reference
    assert_eq!(c.roll_rate(&1), R0 * 2);
    assert_eq!(c.rate_ref(&2), Some(R0 * 2));
    assert_eq!(c.rate_ref(&S1), Some(R0));
}

#[test]
fn buying_and_rolling_bump_the_instance_ttl() {
    use soroban_sdk::testutils::Deployer as _;
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    let base = env.ledger().sequence();
    let ttl = |env: &Env| env.deployer().get_contract_instance_ttl(&c.address);
    env.ledger().set_sequence_number(base + 450_000);
    assert!(ttl(&env) < TTL_THRESHOLD);
    roll(&env, &c, &o, 1, R0);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "roll_rate must bump the instance"
    );
    env.ledger().set_sequence_number(base + 900_000);
    c.buy_decor(&p, &1, &0, &DECOR_BASE[0]);
    assert!(
        ttl(&env) >= TTL_THRESHOLD,
        "buy_decor must bump the instance"
    );
}

#[test]
fn a_decoration_is_bought_at_the_price_of_the_current_day_only() {
    let (env, c, o) = with_oracle();
    let p = Address::generate(&env);
    roll(&env, &c, &o, 1, R0);
    roll(&env, &c, &o, 2, R0 * 2);
    // day 1's lower price cannot be used once day 2 is running
    assert_eq!(
        c.try_buy_decor(&p, &1, &0, &DECOR_BASE[0]),
        Err(Ok(Error::NotToday))
    );
    assert_eq!(c.decor_of(&S1, &p), 0);
}

/// A tiny valid contract module, so an upgrade has real code to point at: the Wasm header plus the
/// `contractenvmetav0` section naming the protocol.
fn replacement_code(env: &Env) -> BytesN<32> {
    let mut w = soroban_sdk::Bytes::new(env);
    w.extend_from_slice(b"\0asm\x01\0\0\0\x00\x1e\x11contractenvmetav0\0\0\0\0");
    w.extend_from_array(&env.ledger().get().protocol_version.to_be_bytes());
    w.extend_from_array(&0u32.to_be_bytes());
    env.deployer().upload_contract_wasm(w)
}

// T-091: the operator can replace the code; what is stored stays.
#[test]
fn only_the_admin_can_upgrade_and_the_data_stays() {
    let (env, c, admin) = setup();
    let code = replacement_code(&env);
    env.set_auths(&[]);
    assert!(c.try_upgrade(&code).is_err(), "no signature, no upgrade");
    env.mock_all_auths();
    let before = c.config();
    let id = c.address.clone();
    c.upgrade(&code);
    assert_eq!(env.auths()[0].0, admin);
    let after: Config =
        env.as_contract(&id, || env.storage().instance().get(&Key::Config).unwrap());
    assert_eq!(after, before);
}

#[test]
fn upgrade_before_init_is_refused() {
    let env = Env::default();
    env.mock_all_auths();
    let c = WorldClient::new(&env, &env.register(World, ()));
    let code = replacement_code(&env);
    assert_eq!(c.try_upgrade(&code), Err(Ok(Error::NotInitialized)));
}

// T-094: the saved game follows the account.
#[test]
fn a_player_keeps_one_saved_game_that_only_they_can_write() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    assert_eq!(c.get_save(&p), None);
    let first = Bytes::from_slice(&env, b"day one");
    at(&env, START + 5);
    assert_eq!(c.put_save(&p, &first), START + 5);
    assert_eq!(env.auths()[0].0, p);
    at(&env, START + 9);
    let second = Bytes::from_slice(&env, b"day two");
    c.put_save(&p, &second);
    assert_eq!(
        c.get_save(&p),
        Some(Save {
            at: START + 9,
            data: second.clone()
        })
    );
    assert_eq!(c.get_save(&Address::generate(&env)), None);
    env.set_auths(&[]);
    assert!(
        c.try_put_save(&p, &first).is_err(),
        "no signature, no write"
    );
}

#[test]
fn a_saved_game_is_not_empty_and_has_a_size_limit() {
    let (env, c, _) = setup();
    let p = Address::generate(&env);
    assert_eq!(
        c.try_put_save(&p, &Bytes::new(&env)),
        Err(Ok(Error::BadSave))
    );
    let full = Bytes::from_slice(&env, &[7u8; MAX_SAVE as usize]);
    c.put_save(&p, &full);
    let mut over = full.clone();
    over.push_back(1);
    assert_eq!(c.try_put_save(&p, &over), Err(Ok(Error::BadSave)));
    assert_eq!(c.get_save(&p).unwrap().data, full);
}
