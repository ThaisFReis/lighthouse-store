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
    contract, contractclient, contracterror, contractevent, contractimpl, contracttype, Address,
    Bytes, BytesN, ContractExecutable, Env, Symbol,
};

/// Number of distinct omens (bread, candles, oil, blankets).
pub const OMENS: u32 = 4;
/// Night choices are numbered 0..MAX_CHOICES; anything else is rejected.
pub const MAX_CHOICES: u32 = 4;
/// Ledgers to keep persistent entries alive (about 30 days at 5s per ledger).
const TTL_BUMP: u32 = 518_400;
const TTL_THRESHOLD: u32 = TTL_BUMP - 100_000;

/// Decorations sold in the shop: painting, clock, fern, ship in a bottle, rug, string lights.
pub const DECOR_COUNT: u32 = 6;
/// A season's window is 30 rate days (one month with 24 h days). The story has `Config.days`
/// nights; the window only bounds the day rates and the scoreboard (DEC-033, DEC-034).
pub const WINDOW_DAYS: u32 = 30;
/// Base price of each decoration in game coins, at the season's reference rate.
pub const DECOR_BASE: [u32; DECOR_COUNT as usize] = [20, 15, 10, 25, 15, 30];
/// Largest saved game the contract keeps, in bytes (DEC-053). The game's compressed save is about 2 KiB.
pub const MAX_SAVE: u32 = 16_384;
/// The day rate moves at most this many percent from the last rolled rate.
const RATE_BAND: i128 = 15;
/// An oracle price counts as fresh up to this many oracle resolutions old.
const FRESH_RESOLUTIONS: u64 = 2;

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
    /// No oracle address has been set yet.
    NoOracle = 17,
    /// No usable rate: the day was not rolled, or the oracle never gave a fresh price.
    NoRate = 18,
    BadDecor = 19,
    AlreadyOwned = 20,
    /// The price paid is not the price of that decoration for that day.
    WrongPrice = 21,
    /// Decorations are bought at the price of the current world day only.
    NotToday = 22,
    /// Nights are played in order: night n needs night n-1 played (DEC-033).
    NotInOrder = 23,
    /// A saved game is empty or larger than MAX_SAVE.
    BadSave = 24,
}

/// Asset key of a Reflector-style oracle (same shape as its `Asset` enum).
#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum OracleAsset {
    Stellar(Address),
    Other(Symbol),
}

/// Price answer of a Reflector-style oracle.
#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct PriceData {
    pub price: i128,
    pub timestamp: u64,
}

/// The two oracle reads the contract uses.
#[contractclient(name = "OracleClient")]
pub trait OracleReads {
    fn lastprice(env: Env, asset: OracleAsset) -> Option<PriceData>;
    fn resolution(env: Env) -> u32;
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
    Oracle,
    Rate(u32, u32),
    RateRef(u32),
    Decor(u32, Address),
    Save(Address),
}

/// A player's saved game: an opaque, public blob the game writes, and when it was written.
#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Save {
    pub at: u64,
    pub data: Bytes,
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

#[contractevent]
pub struct DecorBought {
    #[topic]
    pub player: Address,
    pub season: u32,
    pub day: u32,
    pub decor: u32,
    pub paid: u32,
}

#[contract]
pub struct World;

fn config(env: &Env) -> Result<Config, Error> {
    env.storage()
        .instance()
        .get(&Key::Config)
        .ok_or(Error::NotInitialized)
}

/// When the scoring window of the current season closes.
fn window_end(cfg: &Config) -> u64 {
    cfg.start
        .saturating_add(cfg.day_len.saturating_mul(WINDOW_DAYS as u64))
}

fn day_now(env: &Env, cfg: &Config) -> u32 {
    let now = env.ledger().timestamp();
    if now < cfg.start || cfg.day_len == 0 {
        return 0;
    }
    let d = (now - cfg.start) / cfg.day_len + 1;
    if d > WINDOW_DAYS as u64 {
        WINDOW_DAYS
    } else {
        d as u32
    }
}

fn price_of(env: &Env, season: u32, day: u32, decor: u32) -> Result<u32, Error> {
    if decor >= DECOR_COUNT {
        return Err(Error::BadDecor);
    }
    let rate: i128 = env
        .storage()
        .persistent()
        .get(&Key::Rate(season, day))
        .ok_or(Error::NoRate)?;
    let reference: i128 = env
        .storage()
        .persistent()
        .get(&Key::RateRef(season))
        .ok_or(Error::NoRate)?;
    let num = DECOR_BASE[decor as usize] as i128 * rate;
    Ok(((num + reference - 1) / reference) as u32)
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

    /// Replaces the contract's code; everything stored stays. Admin only (DEC-050).
    pub fn upgrade(env: Env, wasm_hash: BytesN<32>) -> Result<(), Error> {
        config(&env)?.admin.require_auth();
        env.deployer()
            .update_current_contract(ContractExecutable::Wasm(wasm_hash));
        bump_instance(&env);
        Ok(())
    }

    /// Keeps the player's saved game, replacing the one before. The contract does not read it (DEC-053).
    pub fn put_save(env: Env, player: Address, data: Bytes) -> Result<u64, Error> {
        player.require_auth();
        config(&env)?;
        if data.is_empty() || data.len() > MAX_SAVE {
            return Err(Error::BadSave);
        }
        let key = Key::Save(player);
        let at = env.ledger().timestamp();
        env.storage().persistent().set(&key, &Save { at, data });
        bump(&env, &key);
        bump_instance(&env);
        Ok(at)
    }

    pub fn get_save(env: Env, player: Address) -> Option<Save> {
        env.storage().persistent().get(&Key::Save(player))
    }

    /// Admin starts the next season once the current one is over. Returns the new season number.
    pub fn new_season(env: Env, start: u64, day_len: u64, days: u32) -> Result<u32, Error> {
        let mut cfg = config(&env)?;
        cfg.admin.require_auth();
        if day_len == 0 || days == 0 {
            return Err(Error::BadDay);
        }
        if env.ledger().timestamp() < window_end(&cfg) {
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

    /// Admin commits the hash of (day, omen, salt) for a day, before the season opens. One per day.
    pub fn commit(env: Env, day: u32, hash: BytesN<32>) -> Result<(), Error> {
        let cfg = config(&env)?;
        cfg.admin.require_auth();
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if env.ledger().timestamp() >= cfg.start {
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

    /// Anyone holding the opening can reveal any day once the season has opened.
    /// The contract recomputes the hash, so a wrong omen or salt is rejected.
    pub fn reveal(env: Env, day: u32, omen: u32, salt: BytesN<32>) -> Result<(), Error> {
        let cfg = config(&env)?;
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if env.ledger().timestamp() < cfg.start {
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

    /// The player records the choice they made on a night. Nights are played in order, at the
    /// player's own pace, once each, once their omen is revealed, with a valid choice number.
    pub fn play_night(env: Env, player: Address, day: u32, choice: u32) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if day == 0 || day > cfg.days {
            return Err(Error::BadDay);
        }
        if choice >= MAX_CHOICES {
            return Err(Error::BadChoice);
        }
        let season = cfg.season;
        let key = Key::Night(season, player.clone(), day);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyPlayed);
        }
        let count_key = Key::Played(season, player.clone());
        let done: u32 = env.storage().persistent().get(&count_key).unwrap_or(0);
        if day != done + 1 {
            return Err(Error::NotInOrder);
        }
        if !env.storage().persistent().has(&Key::Omen(season, day)) {
            return Err(Error::NotRevealed);
        }
        env.storage().persistent().set(&key, &choice);
        bump(&env, &key);
        env.storage().persistent().set(&count_key, &(done + 1));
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

    /// The player shares four behavior marks once per season, after their last night of the story.
    /// Packed: bit 0 reserve covered the day-3 cost, bit 1 the day-5 cost, bit 2 fell for the scam,
    /// bits 3.. the day of the first vault deposit (0 = never, at most the season length).
    pub fn record_marks(env: Env, player: Address, marks: u32) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if marks >> 6 != 0 || (marks >> 3) > cfg.days {
            return Err(Error::BadMarks);
        }
        let played: u32 = env
            .storage()
            .persistent()
            .get(&Key::Played(cfg.season, player.clone()))
            .unwrap_or(0);
        if played < cfg.days {
            return Err(Error::SeasonNotOver);
        }
        let key = Key::Marks(cfg.season, player);
        if env.storage().persistent().has(&key) {
            return Err(Error::AlreadyMarked);
        }
        env.storage().persistent().set(&key, &marks);
        bump(&env, &key);
        // after the window closes a player may still finish, but the scoreboard is closed
        if env.ledger().timestamp() >= window_end(&cfg) {
            bump_instance(&env);
            return Ok(());
        }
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

    /// Admin points the contract at the price oracle (Reflector on testnet).
    pub fn set_oracle(env: Env, oracle: Address) -> Result<(), Error> {
        let cfg = config(&env)?;
        cfg.admin.require_auth();
        env.storage().instance().set(&Key::Oracle, &oracle);
        bump_instance(&env);
        Ok(())
    }

    /// Fixes the XLM/USD rate of a world day (anyone may call it, once per day). It follows the
    /// oracle but moves at most 15% from the last rolled rate; a stale or missing oracle price
    /// keeps the last rate. The first rate of a season is also its reference.
    pub fn roll_rate(env: Env, day: u32) -> Result<i128, Error> {
        let cfg = config(&env)?;
        if day == 0 || day > WINDOW_DAYS {
            return Err(Error::BadDay);
        }
        let oracle: Address = env
            .storage()
            .instance()
            .get(&Key::Oracle)
            .ok_or(Error::NoOracle)?;
        if day > day_now(&env, &cfg) {
            return Err(Error::DayNotStarted);
        }
        let key = Key::Rate(cfg.season, day);
        if let Some(done) = env.storage().persistent().get::<_, i128>(&key) {
            return Ok(done);
        }
        let client = OracleClient::new(&env, &oracle);
        let fresh = client
            .lastprice(&OracleAsset::Other(Symbol::new(&env, "XLM")))
            .filter(|p| p.price > 0)
            .filter(|p| {
                let age = env.ledger().timestamp().saturating_sub(p.timestamp);
                age <= FRESH_RESOLUTIONS * client.resolution() as u64
            })
            .map(|p| p.price);
        let previous = (1..day).rev().find_map(|d| {
            env.storage()
                .persistent()
                .get::<_, i128>(&Key::Rate(cfg.season, d))
        });
        let rate = match (fresh, previous) {
            (Some(p), Some(prev)) => p.clamp(
                prev * (100 - RATE_BAND) / 100,
                prev * (100 + RATE_BAND) / 100,
            ),
            (Some(p), None) => p,
            (None, Some(prev)) => prev,
            (None, None) => return Err(Error::NoRate),
        };
        env.storage().persistent().set(&key, &rate);
        bump(&env, &key);
        let rk = Key::RateRef(cfg.season);
        if !env.storage().persistent().has(&rk) {
            env.storage().persistent().set(&rk, &rate);
        }
        bump(&env, &rk);
        bump_instance(&env);
        Ok(rate)
    }

    /// The player buys a decoration at today's price; `paid` must match it exactly.
    pub fn buy_decor(
        env: Env,
        player: Address,
        day: u32,
        decor: u32,
        paid: u32,
    ) -> Result<(), Error> {
        player.require_auth();
        let cfg = config(&env)?;
        if decor >= DECOR_COUNT {
            return Err(Error::BadDecor);
        }
        if day == 0 || day > WINDOW_DAYS {
            return Err(Error::BadDay);
        }
        let today = day_now(&env, &cfg);
        if day > today {
            return Err(Error::DayNotStarted);
        }
        if day < today {
            return Err(Error::NotToday);
        }
        let key = Key::Decor(cfg.season, player.clone());
        let owned: u32 = env.storage().persistent().get(&key).unwrap_or(0);
        if owned & (1 << decor) != 0 {
            return Err(Error::AlreadyOwned);
        }
        if paid != price_of(&env, cfg.season, day, decor)? {
            return Err(Error::WrongPrice);
        }
        env.storage()
            .persistent()
            .set(&key, &(owned | (1 << decor)));
        bump(&env, &key);
        bump_instance(&env);
        DecorBought {
            player,
            season: cfg.season,
            day,
            decor,
            paid,
        }
        .publish(&env);
        Ok(())
    }

    // ---- reads ----

    pub fn rate_of(env: Env, season: u32, day: u32) -> Option<i128> {
        env.storage().persistent().get(&Key::Rate(season, day))
    }

    pub fn rate_ref(env: Env, season: u32) -> Option<i128> {
        env.storage().persistent().get(&Key::RateRef(season))
    }

    /// Coins a decoration costs on a rolled day: base price scaled by the day rate over the
    /// season's reference rate, rounded up.
    pub fn decor_price(env: Env, season: u32, day: u32, decor: u32) -> Result<u32, Error> {
        price_of(&env, season, day, decor)
    }

    /// Bit i is set when the player owns decoration i in that season.
    pub fn decor_of(env: Env, season: u32, player: Address) -> u32 {
        env.storage()
            .persistent()
            .get(&Key::Decor(season, player))
            .unwrap_or(0)
    }

    pub fn config(env: Env) -> Result<Config, Error> {
        config(&env)
    }

    /// 0 before the season starts, then 1..=WINDOW_DAYS (rate days), capped at the last one.
    /// When the scoring window of the current season closes.
    pub fn window_end(env: Env) -> Result<u64, Error> {
        Ok(window_end(&config(&env)?))
    }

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
