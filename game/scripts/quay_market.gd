extends RefCounted
## (No class_name: it uses the autoloads, so scripts load it by path: the autoloads themselves at run time.)
## The quay market between players (T-068, DEC-045, INV-13).
##
## The `market` contract on testnet only records who offered what and who took it; it holds no coins and no goods.
## So the game keeps the books: while an offer is open, the goods or coins it needs are HELD (taken out of the save),
## and they are settled only when the chain says the offer was filled (credit) or cancelled or expired (give back).
## Nothing is ever credited from a transaction that did not succeed, and an offer is settled once: its record leaves
## the save in the same step. The simulated villagers never go through here and are always present (INV-13).
##
## The state lives in the save under "mk":
##   posting: {key: {side, good, qty, unit, held, ledger}}  posts sent, not yet numbered
##   mine:    {id:  {side, good, qty, unit, held, cancel}}  own open offers (cancel: a withdrawal was sent)
##   taking:  {id:  {side, good, qty, unit, held, poster}}  offers this player accepted, not yet settled
##   n:       counter for the keys of writes

const SELLS := 0
const WANTS := 1
const OPEN := 0
const FILLED := 1
const CANCELLED := 2
const MAX_OPEN := 3
const MAX_QTY := 10
const MAX_PRICE := 500
const POST_GRACE_LEDGERS := 60   # a post with no answer after this long is given back (about five minutes)


static func _mk() -> Dictionary:
	var mk = Game.s.get("mk")
	if typeof(mk) != TYPE_DICTIONARY:
		mk = {}
	for k in ["posting", "mine", "taking"]:
		if typeof(mk.get(k)) != TYPE_DICTIONARY:
			mk[k] = {}
	mk["n"] = int(mk.get("n", 0))
	Game.s["mk"] = mk
	return mk


# ---------- items: the goods, then the store decorations (T-085) ----------

static func item_ids() -> Array:
	return Content.CATALOGUE + Content.DECOR.map(func(d): return d["id"])


static func item_index(id: String) -> int:
	return item_ids().find(id)


## True while an offer the player posted to buy, or accepted to buy, may still bring this piece.
static func incoming(id: String) -> bool:
	return _pending(id, WANTS, SELLS)


## True while the player has any open offer or acceptance for this item.
static func pending(id: String) -> bool:
	return _pending(id, WANTS, SELLS) or _pending(id, SELLS, WANTS)


static func _pending(id: String, posted: int, taken: int) -> bool:
	var mk := _mk()
	for part in [["posting", posted], ["mine", posted], ["taking", taken]]:
		for rec in mk[part[0]].values():
			if str(rec["good"]) == id and int(rec["side"]) == part[1]:
				return true
	return false


# ---------- reading the book ----------

static func good_of(o: Dictionary) -> String:
	var i := int(o.get("good", -1))
	var ids := item_ids()
	return ids[i] if i >= 0 and i < ids.size() else ""


static func coins_of(o: Dictionary) -> int:
	return int(o["qty"]) * int(o["unit"])


static func is_mine(o: Dictionary) -> bool:
	return Chain.player_address() != "" and str(o.get("poster", "")) == Chain.player_address()


static func _live(o: Dictionary) -> bool:
	return int(o.get("status", -1)) == OPEN and int(o.get("expires", 0)) > Chain.market_ledger()


## Offers of other players that can be taken now, of the given side (SELLS: they sell to you; WANTS: they buy from
## you), best first for the player: cheapest sells, highest wants.
static func offers(side: int) -> Array:
	var taking: Dictionary = _mk()["taking"]
	var out: Array = []
	for o in Chain.market_book():
		if typeof(o) != TYPE_DICTIONARY or int(o.get("side", -1)) != side or good_of(o) == "":
			continue
		if _live(o) and not is_mine(o) and not taking.has(str(o["id"])):
			out.append(o)
	out.sort_custom(func(a, b): return int(a["unit"]) < int(b["unit"]) if side == SELLS else int(a["unit"]) > int(b["unit"]))
	return out


## The player's own open offers, oldest first: [{id, rec, state}] with state "open", "withdrawing" or "waiting" (no number yet).
static func own() -> Array:
	var mk := _mk()
	var out: Array = []
	for key in mk["posting"]:
		out.append({"id": "", "key": key, "rec": mk["posting"][key], "state": "waiting"})
	var ids: Array = mk["mine"].keys()
	ids.sort_custom(func(a, b): return int(a) < int(b))
	for id in ids:
		var rec: Dictionary = mk["mine"][id]
		out.append({"id": id, "key": "", "rec": rec, "state": "withdrawing" if bool(rec.get("cancel", false)) else "open"})
	return out


static func open_count() -> int:
	var mk := _mk()
	return mk["posting"].size() + mk["mine"].size()


# ---------- accepting ----------

static func can_accept(o: Dictionary) -> bool:
	if not Chain.market_enabled() or not _live(o) or is_mine(o) or _mk()["taking"].has(str(o["id"])):
		return false
	var g := good_of(o)
	if g == "":
		return false
	if Content.is_piece(g) and (int(o["qty"]) != 1 or pending(g) or (int(o["side"]) == SELLS and Game.decor_owned(g))):
		return false
	if int(o["side"]) == SELLS:
		return int(Game.s["cash"]) >= coins_of(o)
	if Content.is_piece(g):
		return Game.decor_owned(g)
	return int(Game.s["stock"].get(g, 0)) >= int(o["qty"])


## Takes the other side of an offer: holds what it costs, asks the chain, and settles when the chain answers.
static func accept(o: Dictionary) -> bool:
	if not can_accept(o):
		return false
	var g := good_of(o)
	var held: Dictionary
	if int(o["side"]) == SELLS:
		held = Game.market_hold("", 0, coins_of(o))
	else:
		held = Game.market_hold(g, int(o["qty"]), 0)
	if held.is_empty():
		return false
	var id := str(o["id"])
	_mk()["taking"][id] = {"side": int(o["side"]), "good": g, "qty": int(o["qty"]), "unit": int(o["unit"]), "held": held, "poster": str(o["poster"])}
	Game.commit()
	_watch()
	Chain.market_accept("a" + id, id)
	return true


# ---------- posting ----------

## "" when the offer can be posted, else why not: "offline", "limit", "good", "qty", "price", "stock", "coins",
## and for a decoration "pending" (it already has an offer) or "owned".
static func why_not_post(side: int, good: String, qty: int, unit: int) -> String:
	if not Chain.market_enabled():
		return "offline"
	if open_count() >= MAX_OPEN:
		return "limit"
	if item_index(good) < 0:
		return "good"
	var piece: bool = Content.is_piece(good)
	if qty < 1 or qty > (1 if piece else MAX_QTY):
		return "qty"
	if unit < 1 or unit > MAX_PRICE:
		return "price"
	if piece:
		if side == SELLS and not Game.decor_owned(good):
			return "stock"
		if pending(good):
			return "pending"
		if side == WANTS and Game.decor_owned(good):
			return "owned"
	elif side == SELLS and int(Game.s["stock"].get(good, 0)) < qty:
		return "stock"
	if side == WANTS and int(Game.s["cash"]) < qty * unit:
		return "coins"
	return ""


## Posts an offer: holds the goods (to sell) or the coins (to buy) until the chain settles it.
static func post(side: int, good: String, qty: int, unit: int) -> bool:
	if why_not_post(side, good, qty, unit) != "":
		return false
	var held: Dictionary
	if side == SELLS:
		held = Game.market_hold(good, qty, 0)
	else:
		held = Game.market_hold("", 0, qty * unit)
	if held.is_empty():
		return false
	var mk := _mk()
	mk["n"] = int(mk["n"]) + 1
	var key := "p%d" % int(mk["n"])
	mk["posting"][key] = {"side": side, "good": good, "qty": qty, "unit": unit, "held": held, "ledger": Chain.market_ledger()}
	Game.commit()
	Chain.market_post(key, side, item_index(good), qty, unit)
	return true


## Withdraws one of the player's open offers; what it held comes back when the chain shows it cancelled.
static func cancel(id: String) -> void:
	var mk := _mk()
	if not mk["mine"].has(id) or bool(mk["mine"][id].get("cancel", false)):
		return
	mk["mine"][id]["cancel"] = true
	Game.commit()
	Chain.market_cancel("c" + id, id)


# ---------- settling ----------

static func _watch() -> void:
	var mk := _mk()
	var ids: Array = []
	ids.append_array(mk["mine"].keys())
	ids.append_array(mk["taking"].keys())
	Chain.market_watch(ids)


static func _who(a: String) -> String:
	return Chain.short_address(a)


## Reads what the page reports and settles what the chain has decided. Safe to call any number of times.
static func sync() -> void:
	_leave_old_market()
	var mk := _mk()
	var results := Chain.market_results()
	var watched := Chain.market_watched()
	var ledger := Chain.market_ledger()
	var changed := false
	# posts that were sent: numbered, refused, or lost with a page reload
	for key in mk["posting"].keys():
		var rec: Dictionary = mk["posting"][key]
		var r = results.get(key)
		if typeof(r) == TYPE_DICTIONARY and bool(r.get("pending", false)):
			continue
		if typeof(r) == TYPE_DICTIONARY and bool(r.get("ok", false)) and str(r.get("id", "")) != "":
			rec["cancel"] = false
			mk["mine"][str(r["id"])] = rec
			mk["posting"].erase(key)
			Chain.market_ack(key)
			changed = true
		elif typeof(r) == TYPE_DICTIONARY:
			Game.market_release(rec["held"])
			mk["posting"].erase(key)
			Chain.market_ack(key)
			Game.add_log("A oferta não foi publicada; o que estava reservado voltou.", "The offer was not posted; what was held came back.")
			changed = true
		else:
			var adopted := _adopt(mk, key, rec)
			if adopted:
				changed = true
			elif ledger > int(rec.get("ledger", 0)) + POST_GRACE_LEDGERS and ledger > 0:
				Game.market_release(rec["held"])
				mk["posting"].erase(key)
				changed = true
	# own offers: filled, cancelled, or expired and still open
	for id in mk["mine"].keys():
		var rec: Dictionary = mk["mine"][id]
		var o = watched.get(id)
		if typeof(o) != TYPE_DICTIONARY:
			continue
		var st := int(o.get("status", -1))
		if st == FILLED:
			_settle_poster(rec, str(o.get("taker", "")))
			mk["mine"].erase(id)
			changed = true
		elif st == CANCELLED:
			Game.market_release(rec["held"])
			mk["mine"].erase(id)
			Game.add_log("Você retirou uma oferta; o que estava reservado voltou.", "You withdrew an offer; what was held came back.")
			changed = true
		elif st == OPEN and ledger >= int(o.get("expires", 0)) and ledger > 0 and not bool(rec.get("cancel", false)):
			rec["cancel"] = true   # expired: the contract lets its poster close it, which gives the goods or coins back
			Chain.market_cancel("c" + id, id)
			changed = true
		var cr = results.get("c" + id)
		if typeof(cr) == TYPE_DICTIONARY and not bool(cr.get("pending", false)):
			if not bool(cr.get("ok", false)):
				rec["cancel"] = false   # the withdrawal failed (for example someone took the offer first): the chain decides
			Chain.market_ack("c" + id)
	# offers the player accepted
	for id in mk["taking"].keys():
		var rec: Dictionary = mk["taking"][id]
		var r = results.get("a" + id)
		var o = watched.get(id)
		var done := false
		if typeof(r) == TYPE_DICTIONARY and bool(r.get("pending", false)):
			continue
		if typeof(r) == TYPE_DICTIONARY and bool(r.get("ok", false)):
			_settle_taker(rec)
			done = true
		elif typeof(r) == TYPE_DICTIONARY:
			Game.market_release(rec["held"])
			Game.add_log("Alguém foi mais rápido: a oferta já não estava aberta. O que estava reservado voltou.", "Someone was faster: the offer was no longer open. What was held came back.")
			done = true
		elif typeof(o) == TYPE_DICTIONARY:
			# the answer was lost with a page reload: the chain's record decides
			if int(o.get("status", -1)) == FILLED and str(o.get("taker", "")) == Chain.player_address():
				_settle_taker(rec)
				done = true
			elif int(o.get("status", -1)) != OPEN or ledger >= int(o.get("expires", 0)):
				Game.market_release(rec["held"])
				done = true
		if done:
			mk["taking"].erase(id)
			Chain.market_ack("a" + id)
			changed = true
	if changed:
		Game.commit()
	_watch()


## The open offers this save knows as its own, on the market the page is talking to.
static func offers_to_withdraw() -> Array:
	var mk = Game.s.get("mk")
	if typeof(mk) != TYPE_DICTIONARY or typeof(mk.get("mine")) != TYPE_DICTIONARY:
		return []
	var now := Chain.market_id()
	if now != "" and str(mk.get("contract", "")) != now:
		return []
	return mk["mine"].keys()


## A new game replaces the save, so its open offers are taken off the market first: nobody buys from a game that is gone.
static func withdraw_all() -> void:
	for id in offers_to_withdraw():
		Chain.market_cancel("c" + str(id), str(id))


## Offer numbers belong to one contract. When the market is redeployed, what offers on the old one held comes back.
static func _leave_old_market() -> void:
	var now := Chain.market_id()
	var mk := _mk()
	if now == "" or str(mk.get("contract", "")) == now:
		return
	var had := 0
	for part in ["posting", "mine", "taking"]:
		for rec in mk[part].values():
			Game.market_release(rec["held"])
			had += 1
		mk[part].clear()
	mk["contract"] = now
	if had > 0:
		Game.add_log("O mercado do cais mudou; o que estava reservado voltou.", "The quay market changed; what was held came back.")
		Game.commit()   # with nothing held, the contract's id is saved by the next commit


## A post whose answer was lost (page reloaded while it was sent): the same offer in the open book is the post.
static func _adopt(mk: Dictionary, key: String, rec: Dictionary) -> bool:
	for o in Chain.market_book():
		if typeof(o) != TYPE_DICTIONARY or not is_mine(o) or mk["mine"].has(str(o["id"])):
			continue
		if int(o["side"]) == int(rec["side"]) and good_of(o) == str(rec["good"]) and int(o["qty"]) == int(rec["qty"]) and int(o["unit"]) == int(rec["unit"]):
			rec["cancel"] = false
			mk["mine"][str(o["id"])] = rec
			mk["posting"].erase(key)
			return true
	return false


## Someone took the player's offer: a seller gets the coins, a buyer gets the goods.
static func _settle_poster(rec: Dictionary, taker: String) -> void:
	var q := Game.quantity_text(str(rec["good"]), int(rec["qty"]))
	var coins := int(rec["qty"]) * int(rec["unit"])
	if int(rec["side"]) == SELLS:
		Game.market_receive_coins(str(rec["good"]), int(rec["qty"]), coins)
		Game.add_log("Vendeu %s ao jogador %s por %d moedas." % [q["pt"], _who(taker), coins], "Sold %s to player %s for %d coins." % [q["en"], _who(taker), coins])
	else:
		Game.market_receive_goods(str(rec["good"]), int(rec["qty"]), coins)
		Game.add_log("Comprou %s do jogador %s por %d moedas." % [q["pt"], _who(taker), coins], "Bought %s from player %s for %d coins." % [q["en"], _who(taker), coins])


## The player took someone's offer: from a seller, goods for the coins held; from a buyer, the coins for the goods held.
static func _settle_taker(rec: Dictionary) -> void:
	var q := Game.quantity_text(str(rec["good"]), int(rec["qty"]))
	var coins := int(rec["qty"]) * int(rec["unit"])
	var who := _who(str(rec["poster"]))
	if int(rec["side"]) == SELLS:
		Game.market_receive_goods(str(rec["good"]), int(rec["qty"]), coins)
		Game.add_log("Comprou %s do jogador %s por %d moedas." % [q["pt"], who, coins], "Bought %s from player %s for %d coins." % [q["en"], who, coins])
	else:
		Game.market_receive_coins(str(rec["good"]), int(rec["qty"]), coins)
		Game.add_log("Vendeu %s ao jogador %s por %d moedas." % [q["pt"], who, coins], "Sold %s to player %s for %d coins." % [q["en"], who, coins])
