//! A bench contract for the load test (T-089): the same gift written two ways.
//!
//! `give` uses the storage the town works use (a capacity, balances changed by deltas, one entry per giver).
//! `give_plain` is the naive way, read a number and write it back, kept only to show and measure the difference.
use thruput_sdk::storage::{Balance, CapacityConstraint, Map, Value};
use thruput_sdk::*;

#[contract_exception]
pub enum LoadError {
    AlreadyReady = 1,
    ZeroAmount = 2,
}

#[thruput_sdk::storage]
pub struct Load {
    ready: Value<bool>,
    left: CapacityConstraint,
    total: Balance,
    givers: Map<ContractAddress, Balance>,
    plain: Value<u64>,
}

#[contract(throws = LoadError)]
impl Load {
    pub fn initialize(&mut self, capacity: u64) {
        if self.ready.try_get().unwrap_or(false) {
            throw(LoadError::AlreadyReady);
        }
        self.ready.set(&true);
        self.left.set_capacity(capacity as i128);
        self.plain.set(&0);
    }

    pub fn give(&mut self, amount: u64) {
        if amount == 0 {
            throw(LoadError::ZeroAmount);
        }
        let me = get_caller();
        self.left.consume_capacity(amount as i128);
        self.total.lazy_increase(amount as i128);
        self.givers.at_mut(&me).lazy_increase(amount as i128);
    }

    pub fn give_plain(&mut self, amount: u64) {
        let now = self.plain.get();
        self.plain.set(&(now + amount));
    }

    pub fn left(&self) -> u64 {
        self.left.get_remaining_capacity().max(0) as u64
    }

    pub fn total(&self) -> u64 {
        self.total.get() as u64
    }

    pub fn plain_total(&self) -> u64 {
        self.plain.get()
    }

    pub fn given_by(&self, who: ContractAddress) -> u64 {
        self.givers.at(&who).get() as u64
    }
}
