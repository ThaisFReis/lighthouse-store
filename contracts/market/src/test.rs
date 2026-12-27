#![cfg(test)]

use super::*;
use soroban_sdk::{
    testutils::{Address as _, Ledger},
    Address, BytesN, Env,
};

fn setup() -> (Env, MarketClient<'static>) {
    let env = Env::default();
    env.mock_all_auths();
    env.ledger().set_sequence_number(100);
    let admin = Address::generate(&env);
    let id = env.register(Market, (admin,));
    let client = MarketClient::new(&env, &id);
    (env, client)
}

#[test]
fn post_then_read_back() {
    let (env, c) = setup();
    let seller = Address::generate(&env);
    let id = c.post(&seller, &SELLS, &3, &4, &12);
    assert_eq!(id, 1);
    let o = c.get(&id).unwrap();
    assert_eq!(o.poster, seller);
    assert_eq!((o.side, o.good, o.qty, o.unit_price), (SELLS, 3, 4, 12));
    assert_eq!(o.status, OPEN);
    assert_eq!(o.expires, 100 + LIFETIME_LEDGERS);
    assert_eq!(o.taker, None);
    assert_eq!(c.book().len(), 1);
    assert_eq!(c.post(&seller, &WANTS, &0, &1, &2), 2);
}

#[test]
fn accept_fills_once_and_leaves_the_book() {
    let (env, c) = setup();
    let seller = Address::generate(&env);
    let buyer = Address::generate(&env);
    let id = c.post(&seller, &SELLS, &1, &2, &5);
    c.accept(&buyer, &id);
    let o = c.get(&id).unwrap();
    assert_eq!(o.status, FILLED);
    assert_eq!(o.taker, Some(buyer.clone()));
    assert_eq!(c.book().len(), 0);
    // a second accept of the same offer is refused
    let other = Address::generate(&env);
    assert_eq!(c.try_accept(&other, &id), Err(Ok(Error::NotOpen)));
    // and so is cancelling a filled one
    assert_eq!(c.try_cancel(&seller, &id), Err(Ok(Error::NotOpen)));
}

#[test]
fn only_the_poster_cancels_and_it_leaves_the_book() {
    let (env, c) = setup();
    let seller = Address::generate(&env);
    let other = Address::generate(&env);
    let id = c.post(&seller, &WANTS, &5, &1, &9);
    assert_eq!(c.try_cancel(&other, &id), Err(Ok(Error::NotPoster)));
    c.cancel(&seller, &id);
    assert_eq!(c.get(&id).unwrap().status, CANCELLED);
    assert_eq!(c.book().len(), 0);
    assert_eq!(c.try_accept(&other, &id), Err(Ok(Error::NotOpen)));
}

#[test]
fn nobody_trades_with_themselves() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    let id = c.post(&a, &SELLS, &1, &1, &1);
    assert_eq!(c.try_accept(&a, &id), Err(Ok(Error::SelfTrade)));
    assert_eq!(c.get(&id).unwrap().status, OPEN);
}

#[test]
fn inputs_are_bounded() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    assert_eq!(c.try_post(&a, &2, &1, &1, &1), Err(Ok(Error::BadSide)));
    assert_eq!(
        c.try_post(&a, &SELLS, &ITEMS, &1, &1),
        Err(Ok(Error::BadGood))
    );
    assert_eq!(c.try_post(&a, &SELLS, &0, &0, &1), Err(Ok(Error::BadQty)));
    assert_eq!(
        c.try_post(&a, &SELLS, &0, &(MAX_QTY + 1), &1),
        Err(Ok(Error::BadQty))
    );
    assert_eq!(c.try_post(&a, &SELLS, &0, &1, &0), Err(Ok(Error::BadPrice)));
    assert_eq!(
        c.try_post(&a, &SELLS, &0, &1, &(MAX_PRICE + 1)),
        Err(Ok(Error::BadPrice))
    );
    assert!(c
        .try_post(&a, &SELLS, &(GOODS - 1), &MAX_QTY, &MAX_PRICE)
        .is_ok());
    assert_eq!(c.try_accept(&a, &99), Err(Ok(Error::NoSuchOffer)));
    assert_eq!(c.try_cancel(&a, &99), Err(Ok(Error::NoSuchOffer)));
}

#[test]
fn a_player_holds_a_few_open_offers() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    for _ in 0..MAX_OPEN_PER_POSTER {
        c.post(&a, &SELLS, &0, &1, &1);
    }
    assert_eq!(
        c.try_post(&a, &SELLS, &0, &1, &1),
        Err(Ok(Error::TooManyOpen))
    );
    // a filled one frees a place
    let b = Address::generate(&env);
    c.accept(&b, &1);
    assert!(c.try_post(&a, &SELLS, &0, &1, &1).is_ok());
}

#[test]
fn offers_expire_and_cannot_be_accepted() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    let b = Address::generate(&env);
    let id = c.post(&a, &SELLS, &1, &1, &1);
    env.ledger().set_sequence_number(100 + LIFETIME_LEDGERS);
    assert_eq!(c.try_accept(&b, &id), Err(Ok(Error::Expired)));
    assert_eq!(c.book().len(), 0, "an expired offer is not listed");
    // the poster can still cancel it (to learn that the goods come back)
    c.cancel(&a, &id);
    assert_eq!(c.get(&id).unwrap().status, CANCELLED);
}

#[test]
fn the_book_is_capped_and_expired_offers_make_room() {
    let (env, c) = setup();
    for _ in 0..MAX_BOOK {
        let p = Address::generate(&env);
        c.post(&p, &SELLS, &0, &1, &1);
    }
    let p = Address::generate(&env);
    assert_eq!(c.try_post(&p, &SELLS, &0, &1, &1), Err(Ok(Error::BookFull)));
    env.ledger().set_sequence_number(100 + LIFETIME_LEDGERS + 1);
    assert!(c.try_post(&p, &SELLS, &0, &1, &1).is_ok());
    assert_eq!(c.book().len(), 1);
}

#[test]
fn the_book_lists_open_offers_in_order() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    let b = Address::generate(&env);
    let i1 = c.post(&a, &SELLS, &1, &1, &1);
    let i2 = c.post(&b, &WANTS, &2, &1, &1);
    let i3 = c.post(&a, &SELLS, &3, &1, &1);
    c.cancel(&b, &i2);
    let book = c.book();
    assert_eq!(book.len(), 2);
    assert_eq!(book.get(0).unwrap().id, i1);
    assert_eq!(book.get(1).unwrap().id, i3);
}

#[test]
fn posting_needs_the_posters_signature() {
    let env = Env::default();
    let id = env.register(Market, (Address::generate(&env),));
    let c = MarketClient::new(&env, &id);
    let a = Address::generate(&env);
    assert!(c.try_post(&a, &SELLS, &0, &1, &1).is_err());
}

#[test]
fn a_decoration_is_offered_one_at_a_time() {
    let (env, c) = setup();
    let a = Address::generate(&env);
    let b = Address::generate(&env);
    assert_eq!((GOODS, ITEMS), (16, 22));
    assert_eq!(
        c.try_post(&a, &SELLS, &GOODS, &2, &20),
        Err(Ok(Error::BadQty))
    );
    let id = c.post(&a, &SELLS, &(ITEMS - 1), &1, &30);
    c.accept(&b, &id);
    assert_eq!(c.get(&id).unwrap().status, FILLED);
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

// T-091: the operator can replace the code; the offers stay.
#[test]
fn only_the_admin_can_upgrade_and_the_offers_stay() {
    let env = Env::default();
    env.mock_all_auths();
    let admin = Address::generate(&env);
    let id = env.register(Market, (admin.clone(),));
    let c = MarketClient::new(&env, &id);
    let seller = Address::generate(&env);
    let offer = c.post(&seller, &SELLS, &3, &4, &12);
    let code = replacement_code(&env);
    env.set_auths(&[]);
    assert!(c.try_upgrade(&code).is_err(), "no signature, no upgrade");
    env.mock_all_auths();
    c.upgrade(&code);
    assert_eq!(env.auths()[0].0, admin);
    let kept: Offer = env.as_contract(&id, || {
        env.storage().persistent().get(&Key::Offer(offer)).unwrap()
    });
    assert_eq!((kept.poster, kept.qty, kept.status), (seller, 4, OPEN));
}
