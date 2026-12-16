//! World clock and shared nightly event for the Lighthouse Store prototype.
//!
//! The contract keeps one thing every player must agree on: which world day it
//! is, and which "omen" (the scarce good of the night) that day brought.
//! The omen of day N is committed as a hash before the season starts and
//! revealed once day N begins, so nobody can swap it afterwards.
#![no_std]

use soroban_sdk::{
    contract, contracterror, contractevent, contractimpl, contracttype, Address, Bytes, BytesN, Env,
};

/// Number of distinct omens (bread, candles, oil, blankets).
pub const OMENS: u32 = 4;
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
}

#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Config {
    pub admin: Address,
    /// Unix time (seconds) when world day 1 starts.
    pub start: u64,
    /// Length of a world day in seconds. 86_400 in production, minutes in a demo.
    pub day_len: u64,
    /// Days in a season.
    pub days: u32,
}

#[contracttype]
#[derive(Clone)]
enum Key {
    Config,
    Commit(u32),
    Omen(u32),
    Night(Address, u32),
    Played(Address),
}

#[contractevent]
pub struct Revealed {
    #[topic]
    pub day: u32,
    pub omen: u32,
}

#[contractevent]
pub struct NightPlayed {
    #[topic]
    pub player: Address,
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
                start,
                day_len,
                days,
            },
        );
        env.storage().instance().extend_ttl(TTL_THRESHOLD, TTL_BUMP);
        Ok(())
    }

    /// Admin commits the hash of (day, omen, salt) for a day. One commitment per day.
    pub fn commit(env: Env, day: u32, hash: BytesN<32>) -> Result<(), Error> {
        let cfg = config(&env)?;
        cfg.admin.require_auth();
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        let key = Key::Commit(day);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyCommitted);
        }
        env.storage().persistent().set(&key, &hash);
        env.storage()
            .persistent()
            .extend_ttl(&key, TTL_THRESHOLD, TTL_BUMP);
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
        let omen_key = Key::Omen(day);
        if env.storage().persistent().has(&omen_key) {
            return Err(Error::AlreadyRevealed);
        }
        let committed: BytesN<32> = env
            .storage()
            .persistent()
            .get(&Key::Commit(day))
            .ok_or(Error::NotCommitted)?;
        let digest = env
            .crypto()
            .sha256(&preimage(&env, day, omen, &salt))
            .to_bytes();
        if digest != committed {
            return Err(Error::RevealMismatch);
        }
        env.storage().persistent().set(&omen_key, &omen);
        env.storage()
            .persistent()
            .extend_ttl(&omen_key, TTL_THRESHOLD, TTL_BUMP);
        Revealed { day, omen }.publish(&env);
        Ok(())
    }

    /// The player records the choice they made on a night. Only up to the current world day.
    pub fn play_night(env: Env, player: Address, day: u32, choice: u32) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if day_now(&env, &cfg) < day {
            return Err(Error::DayNotStarted);
        }
        if !env.storage().persistent().has(&Key::Omen(day)) {
            return Err(Error::NotRevealed);
        }
        let key = Key::Night(player.clone(), day);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyPlayed);
        }
        env.storage().persistent().set(&key, &choice);
        env.storage()
            .persistent()
            .extend_ttl(&key, TTL_THRESHOLD, TTL_BUMP);
        let count_key = Key::Played(player.clone());
        let n: u32 = env.storage().persistent().get(&count_key).unwrap_or(0);
        env.storage().persistent().set(&count_key, &(n + 1));
        env.storage()
            .persistent()
            .extend_ttl(&count_key, TTL_THRESHOLD, TTL_BUMP);
        NightPlayed {
            player,
            day,
            choice,
        }
        .publish(&env);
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

    pub fn commitment(env: Env, day: u32) -> Option<BytesN<32>> {
        env.storage().persistent().get(&Key::Commit(day))
    }

    /// The revealed omen of a day, or None while it is still sealed.
    pub fn omen_of(env: Env, day: u32) -> Option<u32> {
        env.storage().persistent().get(&Key::Omen(day))
    }

    pub fn night_choice(env: Env, player: Address, day: u32) -> Option<u32> {
        env.storage().persistent().get(&Key::Night(player, day))
    }

    pub fn nights_played(env: Env, player: Address) -> u32 {
        env.storage()
            .persistent()
            .get(&Key::Played(player))
            .unwrap_or(0)
    }
}

#[cfg(test)]
mod test;
