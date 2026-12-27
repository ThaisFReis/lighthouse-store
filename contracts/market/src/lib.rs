//! Quay market of the Lighthouse Store: offers between real players, on Stellar testnet.
//!
//! The contract records who offered what and who took it. It holds no coins and no goods:
//! balances stay in each player's own save, so a trade is a record both clients read and apply
//! (DEC-045, Q24 option 1). There is no real value in the game. `world` is not touched.
#![no_std]

use soroban_sdk::{
    contract, contracterror, contractevent, contractimpl, contracttype, Address, BytesN,
    ContractExecutable, Env, Vec,
};

/// Goods in the catalogue (the game numbers them 0..16).
pub const GOODS: u32 = 16;
/// Items 0 to 15 are goods; 16 to 21 are the six store decorations, offered one at a time.
pub const ITEMS: u32 = GOODS + 6;
pub const MAX_QTY: u32 = 10;
pub const MAX_PRICE: u32 = 500;
/// Open offers one player may hold at the same time.
pub const MAX_OPEN_PER_POSTER: u32 = 3;
/// Open offers the book holds at once.
pub const MAX_BOOK: u32 = 64;
/// About one day at five seconds a ledger.
pub const LIFETIME_LEDGERS: u32 = 17_280;

/// The poster sells the goods (the taker pays `qty * unit_price`).
pub const SELLS: u32 = 0;
/// The poster wants the goods (the taker delivers them and is paid).
pub const WANTS: u32 = 1;

pub const OPEN: u32 = 0;
pub const FILLED: u32 = 1;
pub const CANCELLED: u32 = 2;

#[contracterror]
#[derive(Copy, Clone, Debug, Eq, PartialEq, PartialOrd, Ord)]
#[repr(u32)]
pub enum Error {
    BadSide = 1,
    BadGood = 2,
    BadQty = 3,
    BadPrice = 4,
    TooManyOpen = 5,
    BookFull = 6,
    NoSuchOffer = 7,
    NotOpen = 8,
    Expired = 9,
    NotPoster = 10,
    SelfTrade = 11,
}

#[contracttype]
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Offer {
    pub id: u64,
    pub poster: Address,
    pub side: u32,
    pub good: u32,
    pub qty: u32,
    pub unit_price: u32,
    /// Ledger sequence at which the offer stops being takeable.
    pub expires: u32,
    pub status: u32,
    pub taker: Option<Address>,
}

#[contracttype]
enum Key {
    Next,
    Book,
    Offer(u64),
    Admin,
}

#[contractevent]
pub struct Posted {
    #[topic]
    pub poster: Address,
    pub id: u64,
    pub side: u32,
    pub good: u32,
    pub qty: u32,
    pub unit_price: u32,
}

#[contractevent]
pub struct Taken {
    #[topic]
    pub taker: Address,
    pub id: u64,
    pub poster: Address,
}

#[contractevent]
pub struct Cancelled {
    #[topic]
    pub poster: Address,
    pub id: u64,
}

fn load(env: &Env, id: u64) -> Result<Offer, Error> {
    env.storage()
        .persistent()
        .get(&Key::Offer(id))
        .ok_or(Error::NoSuchOffer)
}

fn store(env: &Env, o: &Offer) {
    env.storage().persistent().set(&Key::Offer(o.id), o);
}

fn book_ids(env: &Env) -> Vec<u64> {
    env.storage()
        .instance()
        .get(&Key::Book)
        .unwrap_or(Vec::new(env))
}

fn live(env: &Env, o: &Offer) -> bool {
    o.status == OPEN && env.ledger().sequence() < o.expires
}

fn remove_from_book(env: &Env, id: u64) {
    let mut keep = Vec::new(env);
    for i in book_ids(env).iter() {
        if i != id {
            keep.push_back(i);
        }
    }
    env.storage().instance().set(&Key::Book, &keep);
}

#[contract]
pub struct Market;

#[contractimpl]
impl Market {
    /// The admin is named at deployment and may only replace the code (DEC-050).
    pub fn __constructor(env: Env, admin: Address) {
        env.storage().instance().set(&Key::Admin, &admin);
    }

    /// Replaces the contract's code; the offers stay. Admin only.
    pub fn upgrade(env: Env, wasm_hash: BytesN<32>) {
        let admin: Address = env.storage().instance().get(&Key::Admin).unwrap();
        admin.require_auth();
        env.deployer()
            .update_current_contract(ContractExecutable::Wasm(wasm_hash));
    }

    /// Puts an offer in the book and returns its number.
    pub fn post(
        env: Env,
        poster: Address,
        side: u32,
        good: u32,
        qty: u32,
        unit_price: u32,
    ) -> Result<u64, Error> {
        poster.require_auth();
        if side > WANTS {
            return Err(Error::BadSide);
        }
        if good >= ITEMS {
            return Err(Error::BadGood);
        }
        if qty == 0 || qty > MAX_QTY || (good >= GOODS && qty != 1) {
            return Err(Error::BadQty);
        }
        if unit_price == 0 || unit_price > MAX_PRICE {
            return Err(Error::BadPrice);
        }
        // drop what expired or was settled, then check the limits
        let mut keep = Vec::new(&env);
        let mut mine = 0u32;
        for i in book_ids(&env).iter() {
            let o = load(&env, i)?;
            if live(&env, &o) {
                if o.poster == poster {
                    mine += 1;
                }
                keep.push_back(i);
            }
        }
        if mine >= MAX_OPEN_PER_POSTER {
            return Err(Error::TooManyOpen);
        }
        if keep.len() >= MAX_BOOK {
            return Err(Error::BookFull);
        }
        let id: u64 = env.storage().instance().get(&Key::Next).unwrap_or(0) + 1;
        env.storage().instance().set(&Key::Next, &id);
        let o = Offer {
            id,
            poster: poster.clone(),
            side,
            good,
            qty,
            unit_price,
            expires: env.ledger().sequence() + LIFETIME_LEDGERS,
            status: OPEN,
            taker: None,
        };
        store(&env, &o);
        keep.push_back(id);
        env.storage().instance().set(&Key::Book, &keep);
        Posted {
            poster,
            id,
            side,
            good,
            qty,
            unit_price,
        }
        .publish(&env);
        Ok(id)
    }

    /// Takes the other side of an open offer. The record is final: it is filled once.
    pub fn accept(env: Env, taker: Address, id: u64) -> Result<(), Error> {
        taker.require_auth();
        let mut o = load(&env, id)?;
        if o.status != OPEN {
            return Err(Error::NotOpen);
        }
        if env.ledger().sequence() >= o.expires {
            return Err(Error::Expired);
        }
        if o.poster == taker {
            return Err(Error::SelfTrade);
        }
        o.status = FILLED;
        o.taker = Some(taker.clone());
        store(&env, &o);
        remove_from_book(&env, id);
        Taken {
            taker,
            id,
            poster: o.poster,
        }
        .publish(&env);
        Ok(())
    }

    /// The poster withdraws an open offer (also after it expired, so the client can settle it).
    pub fn cancel(env: Env, poster: Address, id: u64) -> Result<(), Error> {
        poster.require_auth();
        let mut o = load(&env, id)?;
        if o.poster != poster {
            return Err(Error::NotPoster);
        }
        if o.status != OPEN {
            return Err(Error::NotOpen);
        }
        o.status = CANCELLED;
        store(&env, &o);
        remove_from_book(&env, id);
        Cancelled { poster, id }.publish(&env);
        Ok(())
    }

    pub fn get(env: Env, id: u64) -> Option<Offer> {
        env.storage().persistent().get(&Key::Offer(id))
    }

    /// The offers that can be taken now, oldest first.
    pub fn book(env: Env) -> Vec<Offer> {
        let mut out = Vec::new(&env);
        for i in book_ids(&env).iter() {
            if let Ok(o) = load(&env, i) {
                if live(&env, &o) {
                    out.push_back(o);
                }
            }
        }
        out
    }
}

#[cfg(test)]
mod test;
