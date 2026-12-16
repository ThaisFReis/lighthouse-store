//! World clock and shared nightly event for the Lighthouse Store prototype.
//!
//! The contract keeps one thing every player must agree on: which world day it
//! is, and which "omen" (the scarce good of the night) that day brought.
//! The omen of day N is committed as a hash before day N starts and revealed
//! once day N begins; the contract recomputes the hash on reveal. A single
//! admin generates and knows the omens in advance (trusted operator).
//!
//! Seasons are numbered. The admin can start season N+1 once season N is over.
//! Night choices and behavior marks are stored per season. Players can read how
//! many others made each choice and an anonymous summary of the behavior marks.
#![no_std]

use soroban_sdk::{
    contract, contracterror, contractevent, contractimpl, contracttype, Address, Bytes, BytesN, Env,
};

/// Number of distinct omens (bread, candles, oil, blankets).
pub const OMENS: u32 = 4;
/// Night choices are numbered 0..MAX_CHOICES; anything else is rejected.
pub const MAX_CHOICES: u32 = 4;
/// Ledgers to keep persistent entries alive (about 30 days at 5s per ledger).
const TTL_BUMP: u32 = 518_400;
const TTL_THRESHOLD: u32 = TTL_BUMP - 100_000;

#[contracterror]
#[derive(Copy, Clone, Debug, Eq, PartialEq, PartialOrd, Ord)]
#[repr(u32)]
pub enum Error {
    AlreadyInitialized = 1,
    NotInitialized = 2,
    BadDay = 3,
    AlreadyCommitted = 4,
    NotCommitted = 5,
    DayNotStarted = 6,
    BadOmen = 7,
    RevealMismatch = 8,
    AlreadyRevealed = 9,
    NotRevealed = 10,
    AlreadyPlayed = 11,
    /// A commitment cannot be added once its day has started.
    DayAlreadyStarted = 12,
    BadChoice = 13,
    /// A new season needs the current one to be over; marks need the last day.
    SeasonNotOver = 14,
    AlreadyMarked = 15,
    BadMarks = 16,
}

#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Config {
    pub admin: Address,
    /// Season number, starting at 1.
    pub season: u32,
    /// Unix time (seconds) when world day 1 starts.
    pub start: u64,
    /// Length of a world day in seconds. 86_400 in production, minutes in a demo.
    pub day_len: u64,
    /// Days in a season.
    pub days: u32,
}

/// Anonymous counts of the behavior marks written by players in a season.
#[contracttype]
#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub struct MarksSummary {
    pub players: u32,
    pub reserve_3: u32,
    pub reserve_5: u32,
    pub vault: u32,
    pub scam: u32,
}

#[contracttype]
#[derive(Clone)]
enum Key {
    Config,
    Commit(u32, u32),
    Omen(u32, u32),
    Night(u32, Address, u32),
    Played(u32, Address),
    Count(u32, u32, u32),
    Marks(u32, Address),
    Summary(u32),
}

#[contractevent]
pub struct Revealed {
    #[topic]
    pub season: u32,
    #[topic]
    pub day: u32,
    pub omen: u32,
}

#[contractevent]
pub struct NightPlayed {
    #[topic]
    pub player: Address,
    pub season: u32,
    pub day: u32,
    pub choice: u32,
}

#[contract]
pub struct World;

fn config(env: &Env) -> Result<Config, Error> {
    env.storage()
        .instance()
        .get(&Key::Config)
        .ok_or(Error::NotInitialized)
}

fn day_now(env: &Env, cfg: &Config) -> u32 {
    let now = env.ledger().timestamp();
    if now < cfg.start || cfg.day_len == 0 {
        return 0;
    }
    let d = (now - cfg.start) / cfg.day_len + 1;
    if d > cfg.days as u64 {
        cfg.days
    } else {
        d as u32
    }
}

fn bump_instance(env: &Env) {
    env.storage().instance().extend_ttl(TTL_THRESHOLD, TTL_BUMP);
}

fn bump<K: soroban_sdk::IntoVal<Env, soroban_sdk::Val>>(env: &Env, key: &K) {
    env.storage()
        .persistent()
        .extend_ttl(key, TTL_THRESHOLD, TTL_BUMP);
}

/// The preimage that a commitment hashes: day (4 bytes BE) | omen (4 bytes BE) | salt (32 bytes).
fn preimage(env: &Env, day: u32, omen: u32, salt: &BytesN<32>) -> Bytes {
    let mut b = Bytes::new(env);
    b.extend_from_array(&day.to_be_bytes());
    b.extend_from_array(&omen.to_be_bytes());
    b.extend_from_array(&salt.to_array());
    b
}

#[contractimpl]
impl World {
    /// Sets the season clock. Callable once.
    pub fn init(
        env: Env,
        admin: Address,
        start: u64,
        day_len: u64,
        days: u32,
    ) -> Result<(), Error> {
        if env.storage().instance().has(&Key::Config) {
            return Err(Error::AlreadyInitialized);
        }
        admin.require_auth();
        if day_len == 0 || days == 0 {
            return Err(Error::BadDay);
        }
        env.storage().instance().set(
            &Key::Config,
            &Config {
                admin,
                season: 1,
                start,
                day_len,
                days,
            },
        );
        bump_instance(&env);
        Ok(())
    }

    /// Admin starts the next season once the current one is over. Returns the new season number.
    pub fn new_season(env: Env, start: u64, day_len: u64, days: u32) -> Result<u32, Error> {
        let mut cfg = config(&env)?;
        cfg.admin.require_auth();
        if day_len == 0 || days == 0 {
            return Err(Error::BadDay);
        }
        let end = cfg
            .start
            .saturating_add(cfg.day_len.saturating_mul(cfg.days as u64));
        if env.ledger().timestamp() < end {
            return Err(Error::SeasonNotOver);
        }
        cfg.season += 1;
        cfg.start = start;
        cfg.day_len = day_len;
        cfg.days = days;
        env.storage().instance().set(&Key::Config, &cfg);
        bump_instance(&env);
        Ok(cfg.season)
    }

    /// Admin commits the hash of (day, omen, salt) for a day. One commitment per day.
    pub fn commit(env: Env, day: u32, hash: BytesN<32>) -> Result<(), Error> {
        let cfg = config(&env)?;
        cfg.admin.require_auth();
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if day_now(&env, &cfg) >= day {
            return Err(Error::DayAlreadyStarted);
        }
        let key = Key::Commit(cfg.season, day);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyCommitted);
        }
        env.storage().persistent().set(&key, &hash);
        bump(&env, &key);
        bump_instance(&env);
        Ok(())
    }

    /// Anyone holding the opening can reveal a day once it has started.
    /// The contract recomputes the hash, so a wrong omen or salt is rejected.
    pub fn reveal(env: Env, day: u32, omen: u32, salt: BytesN<32>) -> Result<(), Error> {
        let cfg = config(&env)?;
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if day_now(&env, &cfg) < day {
            return Err(Error::DayNotStarted);
        }
        if omen >= OMENS {
            return Err(Error::BadOmen);
        }
        let omen_key = Key::Omen(cfg.season, day);
        if env.storage().persistent().has(&omen_key) {
            return Err(Error::AlreadyRevealed);
        }
        let committed: BytesN<32> = env
            .storage()
            .persistent()
            .get(&Key::Commit(cfg.season, day))
            .ok_or(Error::NotCommitted)?;
        let digest = env
            .crypto()
            .sha256(&preimage(&env, day, omen, &salt))
            .to_bytes();
        if digest != committed {
            return Err(Error::RevealMismatch);
        }
        env.storage().persistent().set(&omen_key, &omen);
        bump(&env, &omen_key);
        bump_instance(&env);
        Revealed {
            season: cfg.season,
            day,
            omen,
        }
        .publish(&env);
        Ok(())
    }

    /// The player records the choice they made on a night. Only up to the current world day,
    /// only once per night, and only for a valid choice number.
    pub fn play_night(env: Env, player: Address, day: u32, choice: u32) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if choice >= MAX_CHOICES {
            return Err(Error::BadChoice);
        }
        if day_now(&env, &cfg) < day {
            return Err(Error::DayNotStarted);
        }
        let season = cfg.season;
        if !env.storage().persistent().has(&Key::Omen(season, day)) {
            return Err(Error::NotRevealed);
        }
        let key = Key::Night(season, player.clone(), day);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyPlayed);
        }
        env.storage().persistent().set(&key, &choice);
        bump(&env, &key);
        let count_key = Key::Played(season, player.clone());
        let n: u32 = env.storage().persistent().get(&count_key).unwrap_or(0);
        env.storage().persistent().set(&count_key, &(n + 1));
        bump(&env, &count_key);
        let tally = Key::Count(season, day, choice);
        let c: u32 = env.storage().persistent().get(&tally).unwrap_or(0);
        env.storage().persistent().set(&tally, &(c + 1));
        bump(&env, &tally);
        bump_instance(&env);
        NightPlayed {
            player,
            season,
            day,
            choice,
        }
        .publish(&env);
        Ok(())
    }

    /// The player shares four behavior marks once per season, on the last world day.
    /// Packed: bit 0 reserve covered the day-3 cost, bit 1 the day-5 cost, bit 2 fell for the scam,
    /// bits 3.. the day of the first vault deposit (0 = never, at most the season length).
    pub fn record_marks(env: Env, player: Address, marks: u32) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if marks >> 6 != 0 || (marks >> 3) > cfg.days {
            return Err(Error::BadMarks);
        }
        if day_now(&env, &cfg) < cfg.days {
            return Err(Error::SeasonNotOver);
        }
        let key = Key::Marks(cfg.season, player);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyMarked);
        }
        env.storage().persistent().set(&key, &marks);
        bump(&env, &key);
        let sk = Key::Summary(cfg.season);
        let mut s: MarksSummary = env.storage().persistent().get(&sk).unwrap_or_default();
        s.players += 1;
        s.reserve_3 += marks & 1;
        s.reserve_5 += (marks >> 1) & 1;
        s.scam += (marks >> 2) & 1;
        s.vault += ((marks >> 3) > 0) as u32;
        env.storage().persistent().set(&sk, &s);
        bump(&env, &sk);
        bump_instance(&env);
        Ok(())
    }

    // ---- reads ----

    pub fn config(env: Env) -> Result<Config, Error> {
        config(&env)
    }

    /// 0 before the season starts, then 1..=days, capped at the last day.
    pub fn current_day(env: Env) -> Result<u32, Error> {
        let cfg = config(&env)?;
        Ok(day_now(&env, &cfg))
    }

    pub fn commitment(env: Env, season: u32, day: u32) -> Option<BytesN<32>> {
        env.storage().persistent().get(&Key::Commit(season, day))
    }

    /// The revealed omen of a day, or None while it is still sealed.
    pub fn omen_of(env: Env, season: u32, day: u32) -> Option<u32> {
        env.storage().persistent().get(&Key::Omen(season, day))
    }

    pub fn night_choice(env: Env, season: u32, player: Address, day: u32) -> Option<u32> {
        env.storage()
            .persistent()
            .get(&Key::Night(season, player, day))
    }

    pub fn nights_played(env: Env, season: u32, player: Address) -> u32 {
        env.storage()
            .persistent()
            .get(&Key::Played(season, player))
            .unwrap_or(0)
    }

    /// How many players made `choice` on `day` of `season`.
    pub fn choice_count(env: Env, season: u32, day: u32, choice: u32) -> u32 {
        env.storage()
            .persistent()
            .get(&Key::Count(season, day, choice))
            .unwrap_or(0)
    }

    pub fn marks_of(env: Env, season: u32, player: Address) -> Option<u32> {
        env.storage().persistent().get(&Key::Marks(season, player))
    }

    pub fn marks_summary(env: Env, season: u32) -> MarksSummary {
        env.storage()
            .persistent()
            .get(&Key::Summary(season))
            .unwrap_or_default()
    }
}

#[cfg(test)]
mod test;
