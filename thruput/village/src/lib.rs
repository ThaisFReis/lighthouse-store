#![cfg_attr(not(feature = "dev"), no_std)]

thruput_sdk::declare_mock_contract!();

mod implementation;

pub use implementation::{Donated, PotMoved, Village, VillageClient, VillageError, COSTS, DAY_BLOCKS, START_COINS};
