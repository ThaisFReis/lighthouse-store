//! The village fund and the group pot of "The Lighthouse Store", as a Thruput contract.
//!
//! The contract is a ledger of game coins, not of real tokens: every player claims the starting
//! coins once and spends them on village works. Each work is a shared piece of state that many
//! players write to in the same block, which is what Thruput's mergeable storage is for:
//!
//! - `left` (CapacityConstraint) is how many coins the work still needs. Donations in one block
//!   all consume it, and the runtime keeps the block from taking more than the work needs.
//! - `raised` (Balance) and `donors` (Map of Balance) only grow by deltas, so many donations
//!   to the same work merge instead of waiting for each other.
//! - `pot_by` is a player's coins locked in the group pot of that work. The cap per player is
//!   checked against the player's own entry, which no other player writes.
use thruput_sdk::storage::{Array, Balance, CapacityConstraint, Map, Node, Value};
use thruput_sdk::*;

/// Coins each new player gets, once (START_CASH in the game).
pub const START_COINS: u64 = 90;
/// What each work costs in coins (the same four works as the game: quay, bakery, school, lantern).
pub const COSTS: [u64; 4] = [30, 40, 50, 60];
/// Leaving the pot early costs this share of the coins taken out; it goes to the work.
pub const EXIT_FEE_PERCENT: u64 = 20;
/// A game day is this many blocks (demo scale; the game's world day is 120 seconds).
pub const DAY_BLOCKS: u64 = 10;
/// Pot dividend per locked day, in tenths of a percent (2%), paid only when the work is built.
pub const POT_DIVIDEND_PER_MILLE: u64 = 20;
/// The term vault: 3 days at 3.5% a day, in tenths of a percent.
pub const TERM_DAYS: u64 = 3;
pub const TERM_PER_MILLE: u64 = 35;

#[contract_exception]
pub enum VillageError {
    UnknownWork = 1,
    AlreadyClaimed = 2,
    AlreadyReady = 3,
    OverPotCap = 4,
    ZeroAmount = 5,
    WorkFull = 6,
    NotBuilt = 7,
    AlreadyInTerm = 8,
    NoTerm = 9,
}

#[derive(Event, Clone, Debug)]
pub struct Donated {
    #[topic]
    pub work: u64,
    pub amount: u64,
}

#[derive(Event, Clone, Debug)]
pub struct PotMoved {
    #[topic]
    pub work: u64,
    pub amount: u64,
    pub locked: bool,
}

/// One village work and everything players have put into it.
#[thruput_sdk::storage]
pub struct Work {
    left: CapacityConstraint,
    raised: Balance,
    donors: Map<ContractAddress, Balance>,
    pot: Balance,
    pot_by: Map<ContractAddress, Balance>,
    pot_since: Map<ContractAddress, Value<u64>>,
}

#[thruput_sdk::storage]
pub struct Village {
    ready: Value<bool>,
    coins: Map<ContractAddress, Balance>,
    claimed: Map<ContractAddress, Value<bool>>,
    works: Array<Node<Work>, 4>,
    term: Map<ContractAddress, Balance>,
    term_since: Map<ContractAddress, Value<u64>>,
}

fn height() -> u64 {
    get_block_height().into_inner() as u64
}

fn check_work(work: u64) -> u32 {
    if work >= COSTS.len() as u64 {
        throw(VillageError::UnknownWork);
    }
    work as u32
}

fn check_amount(amount: u64) {
    if amount == 0 {
        throw(VillageError::ZeroAmount);
    }
}

#[contract(throws = VillageError, emits(Donated, PotMoved))]
impl Village {
    /// Sets how much each work needs. Anyone can call it once; the numbers are constants.
    pub fn initialize(&mut self) {
        if self.ready.try_get().unwrap_or(false) {
            throw(VillageError::AlreadyReady);
        }
        for (i, cost) in COSTS.iter().enumerate() {
            self.works.at_mut(i as u32).left.set_capacity(*cost as i128);
        }
        self.ready.set(&true);
    }

    /// The starting coins, once per player.
    pub fn claim_coins(&mut self) {
        let me = get_caller();
        if self.claimed.at(&me).try_get().unwrap_or(false) {
            throw(VillageError::AlreadyClaimed);
        }
        self.claimed.at_mut(&me).set(&true);
        self.coins.at_mut(&me).lazy_increase(START_COINS as i128);
    }

    /// Gives coins to a work. Many of these can land in one block; the work cannot go over its cost.
    pub fn donate(&mut self, work: u64, amount: u64) {
        let w = check_work(work);
        check_amount(amount);
        let me = get_caller();
        self.coins.at_mut(&me).decrease(amount as i128);
        let mut item = self.works.at_mut(w);
        item.left.consume_capacity(amount as i128);
        item.raised.lazy_increase(amount as i128);
        item.donors.at_mut(&me).lazy_increase(amount as i128);
        log_event(&Donated { work, amount });
    }

    /// Locks coins in the group pot of a work. A player can lock at most half of what the work costs.
    pub fn pot_put(&mut self, work: u64, amount: u64) {
        let w = check_work(work);
        check_amount(amount);
        let me = get_caller();
        let cap = COSTS[w as usize] / 2;
        let mut item = self.works.at_mut(w);
        let mine = item.pot_by.at(&me).get() as u64;
        if mine + amount > cap {
            throw(VillageError::OverPotCap);
        }
        self.coins.at_mut(&me).decrease(amount as i128);
        if mine == 0 {
            item.pot_since.at_mut(&me).set(&height());
        }
        item.pot_by.at_mut(&me).increase(amount as i128);
        item.pot.lazy_increase(amount as i128);
        log_event(&PotMoved { work, amount, locked: true });
    }

    /// Takes coins out of the pot. The exit fee goes to the work, so it also counts toward its cost.
    pub fn pot_out(&mut self, work: u64, amount: u64) {
        let w = check_work(work);
        check_amount(amount);
        let me = get_caller();
        let fee = amount * EXIT_FEE_PERCENT / 100;
        let mut item = self.works.at_mut(w);
        item.pot_by.at_mut(&me).decrease(amount as i128);
        item.pot.lazy_decrease(amount as i128);
        if fee > 0 {
            item.left.consume_capacity(fee as i128);
            item.raised.lazy_increase(fee as i128);
        }
        self.coins.at_mut(&me).lazy_increase((amount - fee) as i128);
        log_event(&PotMoved { work, amount, locked: false });
    }

    pub fn coins_of(&self, who: ContractAddress) -> u64 {
        self.coins.at(&who).get() as u64
    }

    pub fn raised(&self, work: u64) -> u64 {
        let w = check_work(work);
        self.works.at(w).raised.get() as u64
    }

    pub fn left(&self, work: u64) -> u64 {
        let w = check_work(work);
        self.works.at(w).left.get_remaining_capacity() as u64
    }

    pub fn built(&self, work: u64) -> bool {
        let w = check_work(work);
        self.works.at(w).left.get_remaining_capacity() <= 0
    }

    pub fn donated_by(&self, work: u64, who: ContractAddress) -> u64 {
        let w = check_work(work);
        self.works.at(w).donors.at(&who).get() as u64
    }

    pub fn pot_total(&self, work: u64) -> u64 {
        let w = check_work(work);
        self.works.at(w).pot.get() as u64
    }

    pub fn pot_of(&self, work: u64, who: ContractAddress) -> u64 {
        let w = check_work(work);
        self.works.at(w).pot_by.at(&who).get() as u64
    }

    /// Pays the pot dividend for the days the coins were locked, once the work is built.
    pub fn pot_claim(&mut self, work: u64) -> u64 {
        let w = check_work(work);
        let me = get_caller();
        let now = height();
        let mut item = self.works.at_mut(w);
        if item.left.get_remaining_capacity() > 0 {
            throw(VillageError::NotBuilt);
        }
        let locked = item.pot_by.at(&me).get() as u64;
        let since = item.pot_since.at(&me).try_get().unwrap_or(now);
        let days = now.saturating_sub(since) / DAY_BLOCKS;
        let pay = locked * POT_DIVIDEND_PER_MILLE * days / 1000;
        if days > 0 {
            item.pot_since.at_mut(&me).set(&(since + days * DAY_BLOCKS));
        }
        if pay > 0 {
            self.coins.at_mut(&me).lazy_increase(pay as i128);
        }
        pay
    }

    /// Locks coins in the term vault. One term per player at a time.
    pub fn term_deposit(&mut self, amount: u64) {
        check_amount(amount);
        let me = get_caller();
        if self.term.at(&me).get() > 0 {
            throw(VillageError::AlreadyInTerm);
        }
        self.coins.at_mut(&me).decrease(amount as i128);
        self.term.at_mut(&me).increase(amount as i128);
        self.term_since.at_mut(&me).set(&height());
    }

    /// Takes the term back. After the full term the player gets the principal and the yield. Leaving early
    /// returns only the principal, and the yield accrued so far goes to `work` (as far as it still needs).
    pub fn term_withdraw(&mut self, work: u64) -> u64 {
        let w = check_work(work);
        let me = get_caller();
        let principal = self.term.at(&me).get() as u64;
        if principal == 0 {
            throw(VillageError::NoTerm);
        }
        let now = height();
        let since = self.term_since.at(&me).get();
        let days = (now.saturating_sub(since) / DAY_BLOCKS).min(TERM_DAYS);
        let earned = principal * TERM_PER_MILLE * days / 1000;
        self.term.at_mut(&me).decrease(principal as i128);
        if days >= TERM_DAYS {
            self.coins.at_mut(&me).lazy_increase((principal + earned) as i128);
            return principal + earned;
        }
        self.coins.at_mut(&me).lazy_increase(principal as i128);
        let mut item = self.works.at_mut(w);
        let room = item.left.get_remaining_capacity().max(0) as u64;
        let give = earned.min(room);
        if give > 0 {
            item.left.consume_capacity(give as i128);
            item.raised.lazy_increase(give as i128);
        }
        principal
    }

    pub fn term_of(&self, who: ContractAddress) -> u64 {
        self.term.at(&who).get() as u64
    }
}
