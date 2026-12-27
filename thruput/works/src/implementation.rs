//! "Town works": the village fund as one shared thing for every player, in rounds that never run out for a game.
//!
//! The contract only records donations. It holds no coins: a player's coins live in the game's save, so anyone can
//! write any amount here, and nothing of value depends on these numbers.
use thruput_sdk::storage::{Array, Balance, CapacityConstraint, Map, Node};
use thruput_sdk::*;

/// What each work costs (the game's four works: quay, bakery, school, lantern). Round `i` is work `i % 4`.
pub const COSTS: [u64; 4] = [30, 40, 50, 60];
/// How many rounds the contract holds.
pub const ROUNDS: u64 = 40;

#[contract_exception]
pub enum WorksError {
    UnknownRound = 1,
    AlreadyReady = 2,
    ZeroAmount = 3,
    NotOpen = 4,
}

/// One gift. The page reads these to show who gave last and who gave most.
#[derive(Event, Clone, Debug)]
pub struct Given {
    #[topic]
    pub round: u64,
    pub giver: ContractAddress,
    pub amount: u64,
}

/// One round: what it still needs, what it got, and from whom.
#[thruput_sdk::storage]
pub struct Round {
    left: CapacityConstraint,
    raised: Balance,
    donors: Map<ContractAddress, Balance>,
}

#[thruput_sdk::storage]
pub struct Works {
    ready: thruput_sdk::storage::Value<bool>,
    rounds: Array<Node<Round>, 40>,
}

fn check_round(round: u64) -> u32 {
    if round >= ROUNDS {
        throw(WorksError::UnknownRound);
    }
    round as u32
}

#[contract(throws = WorksError, emits(Given))]
impl Works {
    /// Sets what each round needs. Anyone can call it once; the numbers are constants.
    pub fn initialize(&mut self) {
        if self.ready.try_get().unwrap_or(false) {
            throw(WorksError::AlreadyReady);
        }
        self.ready.set(&true);
        for i in 0..ROUNDS {
            self.rounds
                .at_mut(i as u32)
                .left
                .set_capacity(COSTS[(i % 4) as usize] as i128);
        }
    }

    /// Records coins given to an open round. Donations in one block merge, and a round never goes over its cost.
    pub fn donate(&mut self, round: u64, amount: u64) {
        let r = check_round(round);
        if amount == 0 {
            throw(WorksError::ZeroAmount);
        }
        if r > 0 && self.rounds.at(r - 1).left.get_remaining_capacity() > 0 {
            throw(WorksError::NotOpen);
        }
        let me = get_caller();
        let mut item = self.rounds.at_mut(r);
        item.left.consume_capacity(amount as i128);
        item.raised.lazy_increase(amount as i128);
        item.donors.at_mut(&me).lazy_increase(amount as i128);
        log_event(&Given {
            round,
            giver: me,
            amount,
        });
    }

    /// The first round that still needs coins; `ROUNDS` when all are built.
    pub fn current(&self) -> u64 {
        (0..ROUNDS)
            .find(|i| self.rounds.at(*i as u32).left.get_remaining_capacity() > 0)
            .unwrap_or(ROUNDS)
    }

    pub fn left(&self, round: u64) -> u64 {
        let r = check_round(round);
        self.rounds.at(r).left.get_remaining_capacity().max(0) as u64
    }

    pub fn raised(&self, round: u64) -> u64 {
        let r = check_round(round);
        self.rounds.at(r).raised.get() as u64
    }

    pub fn donated_by(&self, round: u64, who: ContractAddress) -> u64 {
        let r = check_round(round);
        self.rounds.at(r).donors.at(&who).get() as u64
    }
}
