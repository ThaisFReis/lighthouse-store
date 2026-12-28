extends RefCounted
## The town works (T-088): one village fund for every player, on Project Thruput's test network. The chain only counts
## donations; the coins are the save's. A donation holds the coins until the page says whether the chain counted it.
## The state lives in the save under "town": {n, pending: {key, round, amount, before, contract}, seen, helped, register}.
## A village is four works in a row. Who had a gift counted in one gets a cash register when its four works are done
## (T-097): `helped` is {contract, villages}, `register` stays true once given.

const WORKS_PER_VILLAGE := 4


static func _st() -> Dictionary:
	var t = Game.s.get("town")
	if typeof(t) != TYPE_DICTIONARY:
		t = {}
		Game.s["town"] = t
	return t


static func pending() -> Dictionary:
	var p = _st().get("pending")
	return p if typeof(p) == TYPE_DICTIONARY else {}


## True while a village the player helped is still being built.
static func waiting_register() -> bool:
	var helped = _st().get("helped")
	return not Game.has_register() and typeof(helped) == TYPE_DICTIONARY and not helped.get("villages", []).is_empty()


static func _note_help(round_id: int) -> void:
	var t := _st()
	var helped = t.get("helped")
	if typeof(helped) != TYPE_DICTIONARY or str(helped.get("contract", "")) != Chain.town_contract():
		helped = {"contract": Chain.town_contract(), "villages": []}
		t["helped"] = helped
	var village := round_id / WORKS_PER_VILLAGE
	if not helped["villages"].any(func(v): return int(v) == village):
		helped["villages"].append(village)


static func _give_register(now: int) -> void:
	if not waiting_register() or str(_st()["helped"].get("contract", "")) != Chain.town_contract():
		return
	if not _st()["helped"]["villages"].any(func(v): return now >= (int(v) + 1) * WORKS_PER_VILLAGE):
		return
	_st()["register"] = true
	Game.add_log("A vila do mutirão ficou pronta: a máquina registradora é sua.", "The town works village is finished: the cash register is yours.")
	Game.commit()


static func ready() -> bool:
	return Chain.town_enabled() and str(Chain.town.get("status", "")) == "ready"


static func can_donate(amount: int) -> bool:
	return ready() and pending().is_empty() and amount > 0 and amount <= int(Game.s["cash"]) and amount <= int(Chain.town.get("left", 0))


static func donate(amount: int) -> bool:
	if not can_donate(amount):
		return false
	var t := _st()
	t["n"] = int(t.get("n", 0)) + 1
	var rec := {"key": "d%d-%d" % [int(t["n"]), randi() % 1000000], "round": int(Chain.town.get("round", 0)), "amount": amount,
		"before": int(Chain.town.get("mine", 0)), "contract": Chain.town_contract(), "at": Game._now_ms()}
	t["pending"] = rec
	Game.s["cash"] -= amount
	Game.commit()
	Chain.town_donate(str(rec["key"]), int(rec["round"]), amount)
	return true


## Reads what the page reports and settles what the chain has decided. Safe to call any number of times.
static func sync() -> void:
	if not Chain.town_enabled():
		return
	var t := _st()
	var rec := pending()
	if not rec.is_empty():
		if str(rec.get("contract", "")) != Chain.town_contract():
			_give_back(rec)
		else:
			var r = Chain.town.get("results", {}).get(str(rec["key"]))
			if typeof(r) != TYPE_DICTIONARY:
				if str(Chain.town.get("status", "")) == "ready":   # the answer was lost with a reload: ask the chain
					Chain.town_check(str(rec["key"]), int(rec["round"]), int(rec["before"]), int(rec["amount"]))
			elif not bool(r.get("pending", false)):
				if bool(r.get("ok", false)):
					t.erase("pending")
					_note_help(int(rec["round"]))
					Game.add_log("O mutirão contou as suas %d moedas." % int(rec["amount"]), "The town works counted your %d coins." % int(rec["amount"]))
					Game.commit()
				else:
					_give_back(rec)
	if str(Chain.town.get("status", "")) != "ready":
		return
	var now := int(Chain.town.get("round", 0))
	_give_register(now)
	if t.has("seen") and now > int(t["seen"]):
		Game.add_log("Mutirão: a obra %d ficou pronta, com a ajuda de todos." % now, "Town works: work %d is finished, with everyone's help." % now)
		t["seen"] = now
		Game.commit()
	elif not t.has("seen"):
		t["seen"] = now


static func _give_back(rec: Dictionary) -> void:
	Game.s["cash"] += int(rec["amount"])
	_st().erase("pending")
	Game.add_log("O mutirão não contou a doação; as moedas voltaram.", "The town works did not count the donation; the coins came back.")
	Game.commit()
