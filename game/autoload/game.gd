extends Node
## Game rules and state. The UI reads `s` and calls the methods below; every change emits `changed`.

signal changed

var save_path := "user://save.json"
const SAVE_VERSION := 10
const SUPPLIER_STOCK := 6
const SCARCE_SUPPLIER_STOCK := 2
const CUSTOMERS_PER_DAY := 4
## Basket sizes (DEC-037): the share of customers who take one good, and up to two goods; the rest take three.
const BASKET_ONE := 0.9
const BASKET_TWO := 0.98
const WALKER_WEIGHT := 0.4
## Units of stock left on the last day that count as buying too much.
const PLANNING_LEFTOVER := 13

var s: Dictionary = {}

## Player profile, kept apart from the season save (a new season wipes `s`). Today it only remembers that the prologue
## was read once, which unlocks the Skip button from the second playthrough on (T-020).
const PROFILE_PATH := "user://profile.cfg"
var profile_path := PROFILE_PATH
var prologue_seen := false
var pack_s1 := false   # the season-1 decoration pack (DEC-042); lives in the profile, not in the season save
var decor_off: Array = []   # pieces the player has put away because another one shares their spot (T-057); profile only
var tutorial_seen := false   # the how-to-play tutorial opens by itself once; the menu reopens it


func _ready() -> void:
	load_profile()
	if not load_game():
		reset()


func load_profile() -> void:
	prologue_seen = false
	tutorial_seen = false
	pack_s1 = false
	decor_off = []
	var cf := ConfigFile.new()
	if cf.load(profile_path) == OK:
		prologue_seen = bool(cf.get_value("profile", "prologue_seen", false))
		tutorial_seen = bool(cf.get_value("profile", "tutorial_seen", false))
		pack_s1 = bool(cf.get_value("profile", "pack_s1", false))
		var off: Variant = cf.get_value("profile", "decor_off", [])
		if off is Array:
			for id in off:
				decor_off.append(String(id))


func save_profile() -> void:
	var cf := ConfigFile.new()
	cf.set_value("profile", "prologue_seen", prologue_seen)
	cf.set_value("profile", "tutorial_seen", tutorial_seen)
	cf.set_value("profile", "pack_s1", pack_s1)
	cf.set_value("profile", "decor_off", decor_off)
	cf.save(profile_path)


func reset(season_seed: int = 0) -> void:
	var rel := {}
	for v in Content.VILLAGERS:
		rel[v] = 2
	s = {
		"phase": "title", "day": 1, "cash": Content.START_CASH, "trust": Content.START_TRUST,
		"stock": _full_stock(Content.START_STOCK), "value": _start_value(), "shelf": Content.START_SHELF.duplicate(true),
		"rel": rel, "flags": {}, "flag_order": [],
		"log": [], "cash_at_dawn": Content.START_CASH, "trust_at_dawn": Content.START_TRUST,
		"bought": {}, "customers": [], "cust_idx": 0, "market": [],
		"night_choice": "", "night_extra": [], "gift_trust_given": false,
		"save_version": SAVE_VERSION, "marks": {}, "concepts": {}, "notebook": [], "liquidated_loss": 0, "ledger": {"gave_up": 0, "donated": 0, "broker": "", "stake": 0, "broker_lost": 0}, "vault": 0.0, "vault_in": 0.0, "vault_hist": [], "broker_stake": 0, "ask": {}, "fund": {}, "built": {}, "seen_scenes": [], "scene_day": 0, "terms": [], "pots": [], "used": {}, "sold": {}, "day_sales": {}, "day_tips": 0, "decor": {},
		"season_id": randi() if season_seed == 0 else hash(["season", season_seed]), "done_days": 0,
	}


# ---------- persistence ----------

## Writes the whole run. Called after every change (and when the window loses focus or closes), so there is nothing to
## press. The new file replaces the old one in one step, and the one before is kept as a copy.
func save_game() -> void:
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(s))
	f.close()
	if _read_save(save_path) != null:
		DirAccess.copy_absolute(save_path, save_path + ".bak")
	DirAccess.rename_absolute(tmp, save_path)


## The saved run in `path`, or null when there is none or it cannot be read whole.
func _read_save(path: String):
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	var data = json.data
	return data if typeof(data) == TYPE_DICTIONARY and data.has("stock") else null


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED]:
		if s.has("stock"):
			save_game()


## Which backend the save was played on: "local" or "testnet" (saves from before this field are local).
func saved_backend() -> String:
	return str(s.get("backend", "local"))


## A save the player can continue: a local one needs its local season; a testnet one needs the page and a season of the
## contract that has not ended.
func has_save() -> bool:
	if not FileAccess.file_exists(save_path) or other_account_save():
		return false
	if saved_backend() == "testnet":
		return int(s.get("chain_season", 0)) > 0 and Chain.web_ready and not season_ended()
	return Chain.has_season()


## The save on this browser belongs to an account other than the one signed in (T-095), or to any account while the
## player chose to play as a guest (T-096).
func other_account_save() -> bool:
	return (Chain.signed_in() or Chain.guest_chosen) and not str(s.get("owner", "")) in ["", Chain.player_address()] and FileAccess.file_exists(save_path)


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var data = _read_save(save_path)
	if data == null and JSON.new().parse(FileAccess.get_file_as_string(save_path)) != OK:
		data = _read_save(save_path + ".bak")   # the last file was cut off
	if data == null:
		return false
	s = data
	for k in ["day", "cash", "trust", "cust_idx", "season_id", "done_days", "cash_at_dawn", "trust_at_dawn"]:
		s[k] = int(s.get(k, 0))
	for k in s["stock"]:
		s["stock"][k] = int(s["stock"][k])
	s["stock"] = _full_stock(s["stock"])   # additive: a slot for every good of the catalogue (DEC-037)
	# save_version 8 -> 10 (two lines of work both wrote "9"): the displayed goods become shelf slots; "used" defaults below
	if typeof(s.get("shelf")) != TYPE_ARRAY or s["shelf"].size() != Content.SHELF_SLOTS:
		s["shelf"] = shelf_from_display(s.get("display", ["bread", "candle"]), s["stock"])
	# save_version 9 -> 10: a slot is {good, qty} (up to 5 units) instead of a single good name
	s["shelf"] = _normalize_shelf(s["shelf"])
	s.erase("display")
	if not s.has("value"):
		s["value"] = {}
		for k in s["stock"]:
			s["value"][k] = float(s["stock"][k] * Content.BUY_PRICE[k])
	# save_version 1 -> 2: finance fields
	for k in ["marks", "concepts"]:
		if typeof(s.get(k)) != TYPE_DICTIONARY:
			s[k] = {}
	if typeof(s.get("notebook")) != TYPE_ARRAY:
		s["notebook"] = []
	# the last sale to each villager (counter notebook); saves from before it have none
	if typeof(s.get("sold")) != TYPE_DICTIONARY:
		s["sold"] = {}
	# what was sold today, by good (end-of-day list), and the tips
	if typeof(s.get("day_sales")) != TYPE_DICTIONARY:
		s["day_sales"] = {}
	s["day_tips"] = int(s.get("day_tips", 0))
	s["chain_season"] = int(s.get("chain_season", 0))
	s["liquidated_loss"] = int(s.get("liquidated_loss", 0))
	_ledger()
	s["broker_stake"] = int(s.get("broker_stake", 0))
	if typeof(s.get("ask")) != TYPE_DICTIONARY:
		s["ask"] = {}
	for k in s["ask"]:
		s["ask"][k] = int(s["ask"][k])
	if typeof(s.get("used")) != TYPE_DICTIONARY:
		s["used"] = {}
	if typeof(s.get("decor")) != TYPE_DICTIONARY:
		s["decor"] = {}
	if typeof(s.get("pots")) != TYPE_ARRAY:
		s["pots"] = []
	for po in s["pots"]:
		po["amount"] = int(po["amount"])
		po["day"] = int(po["day"])
	if typeof(s.get("terms")) != TYPE_ARRAY:
		s["terms"] = []
	for tm in s["terms"]:
		tm["principal"] = int(tm["principal"])
		tm["age"] = int(tm.get("age", 0))
		tm["value"] = float(tm["value"])
	if typeof(s.get("fund")) != TYPE_DICTIONARY:
		s["fund"] = {}
	if typeof(s.get("built")) != TYPE_DICTIONARY:
		s["built"] = {}
	if typeof(s.get("seen_scenes")) != TYPE_ARRAY:
		s["seen_scenes"] = []
	s["scene_day"] = int(s.get("scene_day", 0))
	for k in s["fund"]:
		s["fund"][k] = int(s["fund"][k])
	s["vault"] = float(s.get("vault", 0.0))
	s["vault_in"] = float(s.get("vault_in", 0.0))
	if typeof(s.get("vault_hist")) != TYPE_ARRAY:
		s["vault_hist"] = []
	s["save_version"] = SAVE_VERSION
	for n in s["notebook"]:
		n["day"] = int(n.get("day", 0))
	for k in s["rel"]:
		s["rel"][k] = int(s["rel"][k])
	for k in s["bought"]:
		s["bought"][k] = int(s["bought"][k])
	for c in s["customers"]:
		c["qty"] = int(c["qty"])
		c["ref"] = float(c.get("ref", float(c.get("price", 0)) / maxf(1.0, float(c["qty"]))))
		c["tries"] = int(c.get("tries", Content.NEGOTIATION_TRIES))
		c["reply"] = str(c.get("reply", ""))
	for o in s["market"]:
		o["qty"] = int(o["qty"])
		o["unit"] = int(o["unit"])
	return true


func _commit() -> void:
	_note_progress()
	load(CLOUD).push()
	save_game()
	changed.emit()


const CLOUD := "res://scripts/cloud_save.gd"
var cloud_point := ""   # the last point sent to the account (not saved)


func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


## When the run last moved to another day or part of the day: how two devices tell which one is further on.
func _note_progress() -> void:
	if s.get("phase", "title") == "title":
		return
	var point := "%d:%s" % [int(s.get("day", 0)), s["phase"]]
	if point != str(s.get("point", "")):
		s["point"] = point
		s["progress_at"] = _now_ms()


## The account's saved run when it should be offered here, else {}.
func cloud_offer() -> Dictionary:
	return load(CLOUD).offer()


## The player chose this device's run over the account's: it may now replace it (T-095).
func keep_local() -> void:
	var run: Dictionary = load(CLOUD).account_run()
	if not run.is_empty():
		s["over"] = [load(CLOUD).tag(run)]


func take_cloud() -> bool:
	return load(CLOUD).take()


## Saves and tells the screens; for the parts of the game that live in their own script (the quay market).
func commit() -> void:
	_commit()


## "3 breads" in both languages: {pt, en}.
func quantity_text(good: String, qty: int) -> Dictionary:
	return _both(good, qty)


# ---------- seasons and days ----------

func start_season(rng_seed: int = 0) -> void:
	load("res://scripts/quay_market.gd").withdraw_all()
	Chain.new_local_season(rng_seed)
	reset(rng_seed)
	_begin_day(1)
	s["phase"] = "morning"
	_commit()


func start_testnet_season() -> void:
	load("res://scripts/quay_market.gd").withdraw_all()
	var replaced: Dictionary = load(CLOUD).account_run()   # Play asked before replacing it
	reset()
	if Chain.signed_in():
		s["owner"] = Chain.player_address()
	if not replaced.is_empty():
		s["over"] = [load(CLOUD).tag(replaced)]
	s["chain_season"] = Chain.season()
	s["chain_contract"] = Chain.contract_id()
	s["backend"] = "testnet"
	_begin_day(1)
	s["phase"] = "morning" if Chain.open_days() >= 1 else "waiting"
	_commit()


func _begin_day(d: int) -> void:
	s["day"] = d
	s["ask"] = {}
	_record_vault()
	s["cash_at_dawn"] = s["cash"]
	s["trust_at_dawn"] = s["trust"]
	s["log"] = []
	s["day_sales"] = {}
	s["day_tips"] = 0
	s["bought"] = {}
	s["customers"] = []
	s["cust_idx"] = 0
	s["market"] = []
	s["night_choice"] = ""
	s["night_extra"] = []
	s["gift_trust_given"] = false


# ---------- developer helpers (used by the debug-only dev panel and by tests) ----------

## Jumps to the morning of `day` (local backend only). Earlier days are not replayed.
func dev_jump(day: int) -> bool:
	day = clampi(day, 1, Content.DAYS * Content.CHAPTERS)
	if not day_open(day):
		return false
	_begin_day(day)
	s["phase"] = "morning"
	_commit()
	return true


func dev_set_cash(value: int) -> void:
	s["cash"] = maxi(0, value)
	_commit()


func dev_set_trust(value: int) -> void:
	s["trust"] = clampi(value, 0, Content.MAX_TRUST)
	_commit()


## True when this run was started on a testnet season that is gone: the contract moved on to a later one, or the game
## now points at another contract (season numbers start over there).
func season_ended() -> bool:
	if Chain.backend != "testnet" or int(s.get("chain_season", 0)) <= 0 or Chain.season() <= 0:
		return false
	return int(s["chain_season"]) != Chain.season() or str(s.get("chain_contract", "")) != Chain.contract_id()


func go_title() -> void:
	_leave_phase()
	_commit()


## To the title screen, writing down (in the save) the point of the day to come back to.
func _leave_phase() -> void:
	if s.get("phase", "title") != "title":
		s["resume_phase"] = str(s["phase"])
		s["phase"] = "title"


## Shows the prologue before the first morning of a new season (the UI calls this after starting one).
func show_prologue() -> void:
	s["after_prologue"] = s["phase"]
	s["phase"] = "prologue"
	_commit()


## The tutorial was shown (or dismissed) once: it will not open by itself again.
func mark_tutorial_seen() -> void:
	if not tutorial_seen:
		tutorial_seen = true
		save_profile()


## The Skip button exists only after the prologue has been read to the end once (T-020).
func can_skip_prologue() -> bool:
	return prologue_seen


## Reading to the last page and pressing "Open the store" ends the prologue and remembers it was seen.
func end_prologue() -> void:
	if s["phase"] == "prologue":
		if not prologue_seen:
			prologue_seen = true
			save_profile()
		s["phase"] = s.get("after_prologue", "morning")
		_commit()


## Skip leads to the same state as reading it all, and is refused until the prologue has been seen once.
func skip_prologue() -> void:
	if can_skip_prologue():
		end_prologue()


## The phase a saved game was in when it was sent back to the title ("" when none).
var gated_phase: String:
	get:
		return str(s.get("resume_phase", ""))


## A saved game opens in the phase it was left in. When a sign-in is required, park it on the title instead.
func park_for_login() -> void:
	_leave_phase()


func resume() -> void:
	if gated_phase != "":
		s["phase"] = gated_phase
		s.erase("resume_phase")
	elif s.get("phase", "title") == "title":
		s["phase"] = "morning"
	_commit()


func scarce_good(day: int = -1) -> String:
	if day < 0:
		day = s["day"]
	var o := omen_of(day)
	return Content.GOODS[o] if o >= 0 else ""


## The omen of a story day 1..21: the contract's for the first week, derived from the commitments for the next ones.
func omen_of(day: int) -> int:
	return Chain.omen_week(1 + (day - 1) / Content.DAYS, ((day - 1) % Content.DAYS) + 1)


## Day 1..7 inside its chapter.
func day_in_week(day: int = -1) -> int:
	if day < 0:
		day = int(s["day"])
	return ((day - 1) % Content.DAYS) + 1


## Is that story day open to play: the seven chain days follow the contract, later weeks are always open.
func day_open(day: int) -> bool:
	return day > Content.DAYS or Chain.open_days() >= day


func is_story_end() -> bool:
	return int(s["day"]) >= Content.DAYS * Content.CHAPTERS


func can_continue() -> bool:
	return s["phase"] == "epilogue" and not is_story_end()


## After a chapter's epilogue the shop opens for the next chapter: coins, stock, shelf, relations, works and scenes carry over.
func continue_story() -> bool:
	if not can_continue():
		return false
	_begin_day(int(s["day"]) + 1)
	s["phase"] = "morning"
	_commit()
	return true


func add_log(pt: String, en: String) -> void:
	s["log"].append({"pt": pt, "en": en})


func _clamp_trust() -> void:
	s["trust"] = clampi(s["trust"], 0, Content.MAX_TRUST)


func _add_rel(v: String, delta: int) -> void:
	if not Content.VILLAGERS.has(v):   # anonymous customers have no relationship level
		return
	s["rel"][v] = clampi(s["rel"].get(v, 2) + delta, 0, 5)


func _both(good: String, qty: int) -> Dictionary:
	if Content.is_piece(good):
		return decor_def(good)["name"]
	var pt: Array = Content.GOOD[good]["pt"]
	var en: Array = Content.GOOD[good]["en"]
	return {
		"pt": "%d %s" % [qty, pt[0] if qty == 1 else pt[1]],
		"en": "%d %s" % [qty, en[0] if qty == 1 else en[1]],
	}


# ---------- morning: supplier and window display ----------

func supplier_index(day: int) -> float:
	return pow(1.0 + supplier_inflation(), day - 1)


func customer_index(day: int) -> float:
	return pow(1.0 + Content.CUSTOMER_INFLATION, day - 1)


## Unit price with inflation, as a decimal. Purchases charge the rounded total in whole coins.
func supplier_unit(good: String) -> float:
	var variation := int(hash([s["season_id"], s["day"], good]) % 2)
	var p: int = Content.BUY_PRICE[good] + variation
	var unit: float = (p * 2 if good == scarce_good() else p) * supplier_index(s["day"])
	if good == "bread" and work_built("bakery"):
		unit *= 1.0 - Content.BAKERY_BREAD_DISCOUNT
	return unit


func supplier_price(good: String) -> float:
	return snappedf(supplier_unit(good), 0.1)


func supplier_cost(good: String, qty: int) -> int:
	return maxi(1, int(round(supplier_unit(good) * qty)))


## How many breads 100 coins buy at the day's reference price (no daily variation or scarcity).
func power_for(day: int) -> float:
	return 100.0 / (Content.BUY_PRICE["bread"] * supplier_index(day))


func supplier_left(good: String) -> int:
	if not good in goods_open():
		return 0
	var cap := (SCARCE_SUPPLIER_STOCK + (Content.QUAY_EXTRA_STOCK if work_built("quay") else 0)) if good == scarce_good() else SUPPLIER_STOCK
	return cap - int(s["bought"].get(good, 0))


## Stock with a slot (zero) for every good of the catalogue, so a good is never missing from the dictionary (DEC-037).
func _full_stock(have: Dictionary) -> Dictionary:
	var out := {}
	for g in Content.CATALOGUE:
		out[g] = int(have.get(g, 0))
	return out


## The goods the supplier offers on the current day: staples, "always" goods, today's rotating goods, and the goods unlocked
## by a work or a day. A pure function of the season, the day and the good, so every player of a season sees one market (INV-01).
func goods_open() -> Array:
	var out: Array = []
	for g in Content.CATALOGUE:
		var rule: Dictionary = Content.SUPPLY[g]
		var on := false
		match rule["mode"]:
			"staple", "always":
				on = true
			"rotating":
				var r := int(hash([s["season_id"], s["day"], g]) % 5)
				on = r == 0 if rule.get("rare", false) else r < 3
			"work":
				on = work_built(rule["work"])
			"day_min", "festival":
				on = int(s["day"]) >= int(rule["day"])
		if on:
			out.append(g)
	return out


## The goods the shop shows today: everything on sale plus anything still in stock.
func shop_goods() -> Array:
	var open := goods_open()
	return Content.CATALOGUE.filter(func(g): return g in open or int(s["stock"].get(g, 0)) > 0)


## The goods the player holds or always keeps in view: the four staples plus anything with stock.
func stock_goods() -> Array:
	return Content.CATALOGUE.filter(func(g): return g in Content.GOODS or int(s["stock"].get(g, 0)) > 0)


func _start_value() -> Dictionary:
	var v := {}
	for g in Content.START_STOCK:
		v[g] = float(Content.START_STOCK[g] * Content.BUY_PRICE[g])
	return v


func _stock_in(good: String, qty: int, cost: float) -> void:
	s["stock"][good] = int(s["stock"].get(good, 0)) + qty
	s["value"][good] = float(s["value"].get(good, 0.0)) + cost


func _stock_out(good: String, qty: int, from_shelf: bool = false) -> void:
	var have: int = int(s["stock"].get(good, 0))
	if from_shelf:
		_remove_units(good, qty)
	var avg := avg_cost(good)
	s["stock"][good] = have - qty
	s["value"][good] = maxf(0.0, float(s["value"].get(good, 0.0)) - avg * minf(qty, have))
	if int(s["stock"].get(good, 0)) <= 0:
		s["value"][good] = 0.0
	_trim_shelf(good)


## Average price paid per unit of what is in stock (free items count as 0).
func avg_cost(good: String) -> float:
	var n: int = int(s["stock"].get(good, 0))
	if n <= 0:
		return 0.0
	return float(s["value"].get(good, 0.0)) / n


## "bad" below cost, "ok" up to 40% over cost, "good" beyond. Empty stock: judged by the supplier price.
func price_verdict(good: String, unit_price: float) -> String:
	var base := avg_cost(good) if int(s["stock"].get(good, 0)) > 0 else float(Content.BUY_PRICE[good])
	if unit_price < base - 0.001:
		return "bad"
	if unit_price < base * 1.4:
		return "ok"
	return "good"


func buy(good: String, qty: int) -> bool:
	var cost := supplier_cost(good, qty) if qty > 0 else 0
	if qty <= 0 or qty > supplier_left(good) or cost > s["cash"]:
		return false
	s["cash"] -= cost
	_stock_in(good, qty, cost)
	s["bought"][good] = int(s["bought"].get(good, 0)) + qty
	var q := _both(good, qty)
	add_log("Comprou %s por %d moedas." % [q["pt"], cost], "Bought %s for %d coins." % [q["en"], cost])
	_commit()
	return true


## The shelf layout for a list of goods in the old format (one good name per slot): each good gets about an equal
## share of the slots, grouped, never more units than are in stock. Only used to migrate a version 8 save.
func shelf_from_display(goods: Array, stock: Dictionary) -> Array:
	var distinct: Array = []
	for g in goods:
		if g in Content.CATALOGUE and not g in distinct:
			distinct.append(g)
	var out: Array = []
	if distinct.is_empty():
		for i in Content.SHELF_SLOTS:
			out.append("")
		return out
	var quota := int(ceil(float(Content.SHELF_SLOTS) / distinct.size()))
	for g in distinct:
		for i in mini(quota, int(stock.get(g, 0))):
			if out.size() < Content.SHELF_SLOTS:
				out.append(g)
	while out.size() < Content.SHELF_SLOTS:
		out.append("")
	return out


## A shelf in any saved shape (a good name per slot, or {good, qty}) as six clean {good, qty} slots.
func _normalize_shelf(raw: Array) -> Array:
	var out: Array = []
	for i in Content.SHELF_SLOTS:
		var g := ""
		var n := 0
		if i < raw.size():
			var e = raw[i]
			if typeof(e) == TYPE_DICTIONARY:
				g = str(e.get("good", ""))
				n = int(e.get("qty", 0))
			elif typeof(e) == TYPE_STRING:
				g = e
				n = 1 if e != "" else 0
		if not g in Content.CATALOGUE or n <= 0:
			g = ""
			n = 0
		out.append({"good": g, "qty": mini(n, Content.SHELF_CAP)})
	for g in Content.CATALOGUE:   # never more units than in stock
		var extra := 0
		for sl in out:
			if sl["good"] == g:
				extra += sl["qty"]
		extra -= int(s["stock"].get(g, 0))
		for i in range(out.size() - 1, -1, -1):
			if extra > 0 and out[i]["good"] == g:
				var take := mini(extra, out[i]["qty"])
				out[i]["qty"] -= take
				extra -= take
				if out[i]["qty"] == 0:
					out[i]["good"] = ""
	return out


func slot_good(i: int) -> String:
	return s["shelf"][i]["good"]


func slot_qty(i: int) -> int:
	return int(s["shelf"][i]["qty"])


## Units of a good on the shelf, over all slots.
func shelf_count(good: String) -> int:
	var n := 0
	for sl in s["shelf"]:
		if sl["good"] == good:
			n += int(sl["qty"])
	return n


## The goods that are on the shelf, in slot order, without repeats.
func shelf_goods() -> Array:
	var out: Array = []
	for sl in s["shelf"]:
		if sl["good"] != "" and int(sl["qty"]) > 0 and not sl["good"] in out:
			out.append(sl["good"])
	return out


func _set_slot(i: int, good: String, qty: int) -> void:
	s["shelf"][i] = {"good": good if qty > 0 else "", "qty": qty if good != "" else 0}


## Puts up to `qty` units of `good` in `slot`: a slot holds one good and at most `SHELF_CAP` units, and only units
## that are in stock and not already on the shelf can be placed. The same good adds to the slot; another good replaces
## what was there (those units go back to the back room). Morning only. False when nothing was placed.
func place_on_shelf(slot: int, good: String, qty: int = Content.SHELF_CAP) -> bool:
	if s["phase"] != "morning" or slot < 0 or slot >= Content.SHELF_SLOTS or not good in Content.CATALOGUE:
		return false
	var same: bool = slot_good(slot) == good
	var held: int = slot_qty(slot) if same else 0
	var free: int = int(s["stock"].get(good, 0)) - shelf_count(good)
	var add := mini(qty, mini(Content.SHELF_CAP - held, free))
	if add <= 0:
		return false
	_set_slot(slot, good, held + add)
	_commit()
	return true


## Takes `qty` units (default all) off a slot. Morning only.
func take_from_shelf(slot: int, qty: int = -1) -> bool:
	if s["phase"] != "morning" or slot < 0 or slot >= Content.SHELF_SLOTS or slot_good(slot) == "":
		return false
	var left: int = 0 if qty < 0 else maxi(slot_qty(slot) - qty, 0)
	_set_slot(slot, slot_good(slot), left)
	_commit()
	return true


## Moves what is in slot `from` to slot `to`: into an empty slot, merging with the same good (up to five, the rest stays),
## or swapping with another good. Morning only.
func move_on_shelf(from: int, to: int) -> bool:
	if s["phase"] != "morning" or from == to:
		return false
	if from < 0 or from >= Content.SHELF_SLOTS or to < 0 or to >= Content.SHELF_SLOTS or slot_good(from) == "":
		return false
	if slot_good(to) == slot_good(from):
		var moved := mini(slot_qty(from), Content.SHELF_CAP - slot_qty(to))
		if moved <= 0:
			return false
		_set_slot(to, slot_good(to), slot_qty(to) + moved)
		_set_slot(from, slot_good(from), slot_qty(from) - moved)
	else:
		var tmp: Dictionary = s["shelf"][to]
		s["shelf"][to] = s["shelf"][from]
		s["shelf"][from] = tmp
	_commit()
	return true


## Takes everything off the shelf (the stock is kept). Morning only.
func clear_shelf() -> void:
	if s["phase"] != "morning":
		return
	for i in Content.SHELF_SLOTS:
		_set_slot(i, "", 0)
	_commit()


## One-click arrangement: every good in stock gets a slot, then the remaining slots go to the goods with the most
## units left, five units a slot, grouped by good. Morning only.
func fill_shelf() -> void:
	auto_shelf(Content.CATALOGUE)


## Lays out the shelf for these goods (see `fill_shelf`). Morning only.
func auto_shelf(goods: Array) -> void:
	if s["phase"] != "morning":
		return
	var left := {}
	var slots := {}
	var order: Array = []
	for g in goods:
		if g in Content.CATALOGUE and not g in order and int(s["stock"].get(g, 0)) > 0:
			order.append(g)
			left[g] = int(s["stock"].get(g, 0))
			slots[g] = []
	var used := 0
	var progress := true
	while used < Content.SHELF_SLOTS and progress:
		progress = false
		for g in order:
			if used < Content.SHELF_SLOTS and left[g] > 0:
				var n := mini(Content.SHELF_CAP, left[g])
				slots[g].append(n)
				left[g] -= n
				used += 1
				progress = true
	var i := 0
	for g in order:
		for n in slots[g]:
			_set_slot(i, g, n)
			i += 1
	while i < Content.SHELF_SLOTS:
		_set_slot(i, "", 0)
		i += 1
	_commit()


## Kept for scripted play and tests: same as `auto_shelf`.
func set_display(goods: Array) -> void:
	auto_shelf(goods)


## Takes `n` units of a good off the shelf, last slot first; a slot left with none loses its good.
func _remove_units(good: String, n: int) -> void:
	var left := n
	for i in range(Content.SHELF_SLOTS - 1, -1, -1):
		if left > 0 and slot_good(i) == good:
			var take := mini(left, slot_qty(i))
			_set_slot(i, good, slot_qty(i) - take)
			left -= take


## Units on the shelf can never outnumber units in stock; takes the extra ones off, last slot first.
func _trim_shelf(good: String) -> void:
	var extra := shelf_count(good) - int(s["stock"].get(good, 0))
	if extra > 0:
		_remove_units(good, extra)


func open_shop() -> void:
	s["phase"] = "afternoon"
	s["customers"] = _make_customers()
	s["cust_idx"] = 0
	s["market"] = _make_market()
	_commit()


# ---------- afternoon: customers and the market ----------

func _make_customers() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s["season_id"], s["day"], "customers"])
	var ids: Array = Content.VILLAGERS.keys() + Content.WALKERS.keys()
	var weights := PackedFloat32Array()
	var known: Array = shop_goods()   # a customer only asks for what the supplier or the shop has today
	for v in ids:
		var w := 1.0 if Content.VILLAGERS.has(v) else WALKER_WEIGHT
		for g in Content.person(v)["wants"]:
			if g in shelf_goods():
				w += 1.5
		weights.append(w)
	var out: Array = []
	for i in CUSTOMERS_PER_DAY:
		var idx := rng.rand_weighted(weights)
		weights[idx] = 0.0
		var vid: String = ids[idx]
		var person: Dictionary = Content.person(vid)
		var wants: Array = person["wants"].filter(func(g): return g in known)
		if wants.is_empty():
			wants = person["wants"].filter(func(g): return g in Content.GOODS)
		# a basket of one to three different goods: most customers take one, fewer two, fewest three (DEC-037)
		var roll := rng.randf()
		var lines_n := 1 if roll < BASKET_ONE else (2 if roll < BASKET_TWO else 3)
		var basket: Array = []
		for k in lines_n:
			var left: Array = wants.filter(func(g): return not g in basket)
			if left.is_empty():
				break
			var preferred: Array = left.filter(func(g): return g in shelf_goods())
			var pool: Array = preferred if preferred.size() > 0 else left
			basket.append(pool[rng.randi() % pool.size()])
		var rel: int = int(s["rel"].get(vid, 2))
		var factor := 0.8 + 0.05 * float(rng.randi() % 5)
		if person["needy"]:
			factor = 0.6
		elif rel >= Content.TIP_MIN_RELATION:
			factor = 1.0
		for k in basket.size():
			var good: String = basket[k]
			var cheap: bool = int(Content.SELL_PRICE[good]) <= 4
			var qty := 1 + rng.randi() % (3 if cheap else 2)
			if k > 0:
				qty = 1   # the extra goods of a basket are single units
			out.append({"v": vid, "good": good, "qty": qty, "ref": market_unit(good) * factor, "tries": Content.NEGOTIATION_TRIES,
				"reply": "", "done": false, "outcome": "", "follow": k > 0})
	return out


func current_customer() -> Dictionary:
	var i: int = s["cust_idx"]
	return s["customers"][i] if i < s["customers"].size() else {}


func customer_line(c: Dictionary) -> String:
	var v: Dictionary = Content.person(c["v"])
	var rel: int = int(s["rel"].get(c["v"], 2))
	var idx := 2 if rel >= 4 else (0 if rel <= 1 else 1)
	if c.get("follow", false):
		return Loc.p("E já que estou aqui, também quero %s.", "And while I'm here, I'd like %s too.") % Content.good_qty(c["good"], c["qty"])
	return Loc.s(v["lines"][idx], {"item": Content.good_qty(c["good"], c["qty"])})


func can_serve(c: Dictionary) -> bool:
	return shelf_count(c["good"]) >= c["qty"]


# ---------- prices and haggling (DEC-016) ----------

## What the day's market pays for one unit: sell price, customer inflation, and the scarce-good premium.
func market_unit(good: String) -> float:
	var m: float = Content.SELL_PRICE[good] * customer_index(s["day"])
	return m * Content.SCARCE_MARKET if good == scarce_good() else m


func market_price(good: String) -> int:
	return int(round(market_unit(good)))


## The lowest asking price: the average cost rounded up (the supplier price when out of stock).
func price_floor(good: String) -> int:
	if int(s["stock"].get(good, 0)) > 0:
		return maxi(1, int(ceil(avg_cost(good) - 0.0001)))
	return Content.BUY_PRICE[good]


func get_ask(good: String) -> int:
	return clampi(int(s["ask"].get(good, market_price(good))), price_floor(good), price_ceiling(good))


func set_ask(good: String, price: int) -> void:
	s["ask"][good] = clampi(price, price_floor(good), price_ceiling(good))
	_commit()


func _finish_customer(c: Dictionary, outcome: String) -> void:
	c["outcome"] = outcome
	c["done"] = true
	s["cust_idx"] += 1
	if outcome != "sell":
		# a person who was not served or left takes the rest of the basket with them
		while s["cust_idx"] < s["customers"].size() and s["customers"][s["cust_idx"]].get("follow", false) and s["customers"][s["cust_idx"]]["v"] == c["v"]:
			s["customers"][s["cust_idx"]]["done"] = true
			s["customers"][s["cust_idx"]]["outcome"] = "skipped"
			s["cust_idx"] += 1
	_commit()


## The village bonus (T-097, DEC-056): a cash register on the counter, for who helped build a town-works village.
func has_register() -> bool:
	var t = s.get("town")
	return typeof(t) == TYPE_DICTIONARY and bool(t.get("register", false))


## The most a customer pays in all for what they value at `ref_total`. With the register: a tenth more, at least a coin.
func accept_limit(ref_total: float) -> int:
	var base := int(round(ref_total))
	return maxi(base + 1, int(round(ref_total * (1.0 + Content.REGISTER_MARGIN)))) if has_register() else base


## The highest price the player may ask for one unit: the day's market, or a little above it with the register.
func price_ceiling(good: String) -> int:
	var top := maxi(market_price(good), price_floor(good))
	return maxi(top + 1, int(round(top * (1.0 + Content.REGISTER_MARGIN)))) if has_register() else top


## The player offers a price per unit. Returns "accepted", "almost", "no" or "left".
func propose(unit: int) -> String:
	var c: Dictionary = current_customer()
	if c.is_empty() or not can_serve(c):
		return "no"
	var vid: String = c["v"]
	var name_d: Dictionary = Content.person(vid)["short"]
	var q := _both(c["good"], c["qty"])
	unit = maxi(unit, price_floor(c["good"]))
	var total: int = unit * c["qty"]
	var ref_total: float = float(c["ref"]) * c["qty"]
	if total <= accept_limit(ref_total):
		var first: bool = c["tries"] == Content.NEGOTIATION_TRIES
		var was_friend: bool = int(s["rel"].get(vid, 0)) >= Content.TIP_MIN_RELATION
		s["cash"] += total
		_stock_out(c["good"], c["qty"], true)
		if Content.VILLAGERS.has(vid):
			s["sold"][vid] = {"good": c["good"], "unit": unit, "qty": c["qty"], "day": s["day"]}
		_count_sale(c["good"], c["qty"], total)
		add_log("%s levou %s por %d moedas." % [name_d["pt"], q["pt"], total], "%s took %s for %d coins." % [name_d["en"], q["en"], total])
		if first and float(total) <= round(ref_total * 0.9):
			_add_rel(vid, 1)
		if Content.person(vid)["needy"] and not s["gift_trust_given"]:
			s["gift_trust_given"] = true
			s["trust"] += 1
			_clamp_trust()
		if was_friend:
			var tip := maxi(1, int(round(total * Content.TIP_SHARE)))
			s["cash"] += tip
			s["day_tips"] = int(s["day_tips"]) + tip
			add_log("%s deixou %d de gorjeta." % [name_d["pt"], tip], "%s left %d as a tip." % [name_d["en"], tip])
			_see_concept("margin", "seen")
			_notebook_add("margin_tip")
		_finish_customer(c, "sell")
		return "accepted"
	c["tries"] -= 1
	if c["tries"] <= 0:
		_add_rel(vid, -1)
		add_log("%s desistiu e foi embora." % name_d["pt"], "%s gave up and left." % name_d["en"])
		_finish_customer(c, "left")
		return "left"
	c["reply"] = "almost" if float(total) <= ref_total * (1.0 + Content.ALMOST_MARGIN) else "no"
	_commit()
	return c["reply"]


## action: "sell" (offer the asking price, then the midpoint, then the floor), "friend" (offer the floor),
## "decline". Kept as helpers for tests and scripted play; the UI uses propose().
func serve(action: String) -> void:
	var c: Dictionary = current_customer()
	if c.is_empty():
		return
	if action == "decline":
		var vid: String = c["v"]
		var name_d: Dictionary = Content.person(vid)["short"]
		_add_rel(vid, -1)
		if Content.person(vid)["needy"] and can_serve(c):
			s["trust"] -= 1
			_clamp_trust()
		add_log("Você recusou %s." % name_d["pt"], "You turned %s away." % name_d["en"])
		_finish_customer(c, "decline")
		return
	if not can_serve(c):
		return
	var fl := price_floor(c["good"])
	if action == "friend":
		propose(fl)
		return
	var ask := get_ask(c["good"])
	for p in [ask, int(round((ask + fl) / 2.0)), fl]:
		var r := propose(p)
		if r == "accepted" or r == "left":
			return


func customers_left() -> bool:
	return s["cust_idx"] < s["customers"].size()


func _make_market() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s["season_id"], s["day"], "market"])
	var sc := scarce_good()
	var others: Array = Content.GOODS.filter(func(g): return g != sc)
	var cheap: String = others[rng.randi() % others.size()]
	var plain: String = others[rng.randi() % others.size()]
	var scarce_good_id: String = sc if sc != "" else others[0]
	return [
		{"peer": 0, "kind": "sell", "good": cheap, "qty": 2 + rng.randi() % 2,
			"unit": int(round(Content.BUY_PRICE[cheap] * supplier_index(s["day"]))), "done": false},
		{"peer": 1, "kind": "buy", "good": scarce_good_id, "qty": 1 + rng.randi() % 3,
			"unit": int(round(Content.SELL_PRICE[scarce_good_id] * 1.6)), "done": false},
		{"peer": 2, "kind": "buy", "good": plain, "qty": 1 + rng.randi() % 2,
			"unit": int(round(Content.SELL_PRICE[plain] * 0.9)), "done": false},
	]


func can_take_offer(o: Dictionary) -> bool:
	if o["done"]:
		return false
	if o["kind"] == "sell":
		return s["cash"] >= o["unit"] * o["qty"]
	return s["stock"][o["good"]] >= o["qty"]


func take_offer(i: int) -> void:
	var o: Dictionary = s["market"][i]
	if not can_take_offer(o):
		return
	var total: int = o["unit"] * o["qty"]
	var q := _both(o["good"], o["qty"])
	var peer: Dictionary = Content.PEERS[o["peer"]]
	if o["kind"] == "sell":
		s["cash"] -= total
		_stock_in(o["good"], o["qty"], total)
		add_log("Comprou %s de %s por %d moedas." % [q["pt"], peer["pt"], total], "Bought %s from %s for %d coins." % [q["en"], peer["en"], total])
	else:
		s["cash"] += total
		_stock_out(o["good"], o["qty"])
		_count_sale(o["good"], o["qty"], total)
		add_log("Vendeu %s a %s por %d moedas." % [q["pt"], peer["pt"], total], "Sold %s to %s for %d coins." % [q["en"], peer["en"], total])
	o["done"] = true
	_commit()


## Takes goods and coins out of the player's hands while a trade with another player is open (T-068). Returns what was
## held (to give back or to settle), or {} when the player does not have it. Nothing changes in that case.
func market_hold(good: String, qty: int, coins: int) -> Dictionary:
	if coins < 0 or qty < 0 or coins > int(s["cash"]):
		return {}
	var piece := qty > 0 and Content.is_piece(good)
	if piece and (qty != 1 or not decor_owned(good)):
		return {}
	if qty > 0 and not piece and int(s["stock"].get(good, 0)) < qty:
		return {}
	var cost := 0.0
	if piece:
		_decor_had()[good] = true
		var was_shown := piece_shown(good)
		s["decor"].erase(good)
		if was_shown:
			_uncover(good)
	elif qty > 0:
		cost = avg_cost(good) * qty
		_stock_out(good, qty)
	s["cash"] -= coins
	return {"good": good, "qty": qty, "coins": coins, "cost": cost}


## Gives back what market_hold took, at the cost it had.
func market_release(held: Dictionary) -> void:
	if int(held.get("qty", 0)) > 0 and Content.is_piece(str(held["good"])):
		_receive_piece(str(held["good"]))
	elif int(held.get("qty", 0)) > 0:
		_stock_in(str(held["good"]), int(held["qty"]), float(held.get("cost", 0.0)))
	s["cash"] += int(held.get("coins", 0))


## Goods that arrive from a trade with another player, bought for `paid` coins in all.
func market_receive_goods(good: String, qty: int, paid: int) -> void:
	if Content.is_piece(good):
		_receive_piece(good)
		return
	_stock_in(good, qty, float(paid))


## A piece enters the shop from the market; its one-time trust is given only the first time the player has it.
func _receive_piece(id: String) -> void:
	s["decor"][id] = true
	if not _decor_had().has(id):
		_decor_had()[id] = true
		s["trust"] += int(Content.DECOR_BONUS[id].get("trust", 0))
		_clamp_trust()
	place_piece(id)


## Coins that arrive from selling goods to another player; they count in the day's sales list.
func market_receive_coins(good: String, qty: int, coins: int) -> void:
	s["cash"] += coins
	if not Content.is_piece(good):
		_count_sale(good, qty, coins)


func _count_sale(good: String, qty: int, coins: int) -> void:
	var row: Dictionary = s["day_sales"].get(good, {"qty": 0, "coins": 0})
	row["qty"] = int(row["qty"]) + qty
	row["coins"] = int(row["coins"]) + coins
	s["day_sales"][good] = row


func end_afternoon() -> void:
	if s["day"] == Content.BROKER["day"] and not s["marks"].has("scam"):
		s["phase"] = "broker"
		_see_concept("scam", "seen")
	else:
		s["phase"] = "night"
	_commit()


# ---------- night ----------

func night_def() -> Dictionary:
	return Content.NIGHTS[day_in_week() - 1]


func night_text() -> String:
	var n: Dictionary = night_def()
	var args := {"scarce": Content.scarce_name(scarce_good())}
	var parts: Array = []
	if chapter() > 1:
		parts.append(Loc.s(Content.WEEK_ECHO[chapter()]))
	parts.append(Loc.s(n["text"], args))
	for v in n["variants"]:
		if s["flags"].has(v["flag"]):
			parts.append(Loc.s(v["text"], args))
	return "\n\n".join(parts)


## Each choice with `enabled` and the text to show.
func night_choices() -> Array:
	var out: Array = []
	var args := {"scarce": Content.scarce_name(scarce_good())}
	for c in night_def()["choices"]:
		var enabled := true
		if c.has("need"):
			for g in c["need"]:
				if s["stock"][g] < c["need"][g]:
					enabled = false
		var fx: Dictionary = c["fx"]
		var sealed := _needs_omen(fx) and scarce_good() == ""
		if sealed:
			enabled = false
		if c.has("need_any"):
			enabled = false
			for g in c["need_any"]:
				if s["stock"][g] >= c["need_any"][g]:
					enabled = true
		if sealed:
			enabled = false
		var hint := Loc.s(c["hint"], args)
		if not sealed and _needs_omen(fx):
			hint += " " + Loc.p("Você tem %d.", "You have %d.") % s["stock"][scarce_good()]
		out.append({"id": c["id"], "label": Loc.s(c["label"], args), "hint": hint, "enabled": enabled, "missing": "" if enabled else (Loc.p("Esperando o presságio desta noite chegar.", "Waiting for tonight's omen to arrive.") if sealed else _missing_text(c))})
	return out


## Whether a choice moves the night's scarce good, which is unknown until the omen arrives.
func _needs_omen(fx: Dictionary) -> bool:
	return ["give_scarce", "sell_scarce", "sell_scarce_double", "gain_scarce"].any(func(k): return fx.has(k))


## What a locked night choice still lacks, with the player's own count ("Missing: 3 flasks of oil (you have 1)").
func _missing_text(c: Dictionary) -> String:
	var parts: Array = []
	var need: Dictionary = c["need"] if c.has("need") else c.get("need_any", {})
	for g in need:
		parts.append(Loc.p("%s (você tem %d)", "%s (you have %d)") % [Content.good_qty(g, int(need[g])), int(s["stock"].get(g, 0))])
	if parts.is_empty():
		return ""
	var joiner := Loc.p(" ou ", " or ") if c.has("need_any") else Loc.p(" e ", " and ")
	return Loc.p("Falta: ", "Missing: ") + joiner.join(parts)


func _condition_holds(cond: Dictionary) -> bool:
	if cond.has("trust_ge") and s["trust"] < cond["trust_ge"]:
		return false
	return true


func choose(choice_id: String) -> void:
	var def: Dictionary = {}
	var idx := 0
	for i in night_def()["choices"].size():
		if night_def()["choices"][i]["id"] == choice_id:
			def = night_def()["choices"][i]
			idx = i
	if def.is_empty():
		return
	var fx: Dictionary = def["fx"]
	if def.has("alt") and _condition_holds(def["alt"]["if"]):
		fx = def["alt"]["fx"]
	if _needs_omen(fx) and scarce_good() == "":
		return
	var extra: Array = _apply_fx(fx)
	s["night_choice"] = choice_id
	s["night_extra"] = extra
	s["done_days"] = maxi(s["done_days"], s["day"])
	if not season_ended() and int(s["day"]) <= Content.DAYS:   # later chapters are played off chain
		Chain.record_night(s["day"], idx)
	_commit()


func night_result() -> String:
	if s["night_choice"] == "":
		return ""
	var def: Dictionary = {}
	for c in night_def()["choices"]:
		if c["id"] == s["night_choice"]:
			def = c
	var res: Dictionary = def["result"]
	if def.has("alt") and s["flags"].has(def["alt"]["fx"].get("flags", [""])[0]):
		res = def["alt"]["result"]
	var parts: Array = [Loc.s(res)]
	for e in s["night_extra"]:
		parts.append(Loc.s(e))
	return "\n\n".join(parts)


func _apply_fx(fx: Dictionary) -> Array:
	var extra: Array = []
	var sc := scarce_good()
	if fx.has("take"):
		for g in fx["take"]:
			_stock_out(g, fx["take"][g])
	if fx.has("take_any"):
		for g in fx["take_any"]:
			if s["stock"][g] >= fx["take_any"][g]:
				_stock_out(g, fx["take_any"][g])
				var q := _both(g, fx["take_any"][g])
				extra.append({"pt": "Você usou %s." % q["pt"], "en": "You used %s." % q["en"]})
				break
	if fx.has("give_scarce"):
		var n := mini(fx["give_scarce"], s["stock"][sc])
		_stock_out(sc, n)
		if n > 0:
			var q := _both(sc, n)
			extra.append({"pt": "Você deu %s." % q["pt"], "en": "You gave away %s." % q["en"]})
		else:
			extra.append({"pt": "Você não tinha nada para dar.", "en": "You had nothing to give."})
	for key in ["sell_scarce", "sell_scarce_double"]:
		if fx.has(key):
			var n := mini(fx[key], s["stock"][sc])
			var mult := 2 if key == "sell_scarce_double" else 1
			var earned: int = n * Content.SELL_PRICE[sc] * mult
			_stock_out(sc, n)
			s["cash"] += earned
			if n > 0:
				var q := _both(sc, n)
				extra.append({"pt": "Você vendeu %s por %d moedas." % [q["pt"], earned], "en": "You sold %s for %d coins." % [q["en"], earned]})
			else:
				extra.append({"pt": "Você não tinha nada para vender.", "en": "You had nothing to sell."})
	if fx.has("gain_scarce"):
		_stock_in(sc, fx["gain_scarce"], 0)
	if fx.has("gain_all"):
		for g in Content.GOODS:
			_stock_in(g, fx["gain_all"], 0)
		extra.append({"pt": "A loja ganhou %d de cada item." % fx["gain_all"], "en": "The shop gained %d of each item." % fx["gain_all"]})
	if fx.has("cash"):
		s["cash"] += fx["cash"]
	if fx.has("trust"):
		s["trust"] += fx["trust"]
		_clamp_trust()
	if fx.has("rel"):
		for v in fx["rel"]:
			_add_rel(v, fx["rel"][v])
	if fx.has("flags"):
		for f in fx["flags"]:
			_set_flag(f)
	return extra


func _set_flag(f: String) -> void:
	if not s["flags"].has(f):
		s["flag_order"].append(f)
	s["flags"][f] = true


func memory_of_tonight() -> Dictionary:
	if s["night_choice"] == "":
		return {}
	for c in night_def()["choices"]:
		if c["id"] == s["night_choice"]:
			var flags: Array = c["fx"].get("flags", [])
			if c.has("alt") and _condition_holds_for_record(c):
				flags = c["alt"]["fx"].get("flags", [])
			for f in flags:
				if s["flags"].has(f) and Content.MEMORY.has(f):
					return Content.MEMORY[f]
	return {}


func _condition_holds_for_record(c: Dictionary) -> bool:
	# After the fact: the alt branch ran if its flag is set.
	for f in c["alt"]["fx"].get("flags", []):
		if s["flags"].has(f):
			return true
	return false


func to_summary() -> void:
	_charge_expense()
	_resolve_broker()
	if s["day"] == 2:
		_see_concept("margin", "seen")
		_notebook_add("margin_first")
	if s["day"] == Content.DAYS:
		_see_concept("margin", "lived")
		_notebook_add("margin_end")
	if s["day"] == 4:
		_notebook_add("inflation_first")
	if s["day"] == Content.DAYS:
		_see_concept("inflation", "lived")
		_notebook_add("inflation_end")
	if s["day"] == Content.DAYS:
		_planning_and_risk()
	if s["day"] == Content.DAYS and (s["vault"] > 0.0 or s["vault_in"] > 0.0):
		_see_concept("compound", "lived")
		_notebook_add("compound_end")
	s["phase"] = "summary"
	_commit()


## Last-day Notebook entries for the two concepts that are about how the whole season was played.
func _planning_and_risk() -> void:
	var left := 0
	for g in Content.GOODS:
		left += int(s["stock"][g])
	if left >= PLANNING_LEFTOVER:
		_see_concept("planning", "seen")
		_notebook_add("planning_waste")
	else:
		_see_concept("planning", "lived")
		_notebook_add("planning_ok")
	var ways := 0
	for k in ["vault", "term", "pot"]:
		ways += 1 if s["used"].get(k, false) else 0
	if ways >= 2:
		_see_concept("risk", "lived")
		_notebook_add("risk_spread")
	elif ways == 1:
		_see_concept("risk", "seen")
		_notebook_add("risk_one")


# ---------- unexpected costs and the Caderno ----------

func _see_concept(id: String, level: String) -> void:
	var cur: String = s["concepts"].get(id, "")
	if level == "lived" or cur == "":
		s["concepts"][id] = level


func _notebook_def(id: String) -> Dictionary:
	for table in [Content.NOTEBOOK, Content.NOTEBOOK_VAULT, Content.NOTEBOOK_TERM, Content.NOTEBOOK_POT, Content.NOTEBOOK_PLAN, Content.NOTEBOOK_RISK, Content.NOTEBOOK_INFLATION, Content.NOTEBOOK_SCAM, Content.NOTEBOOK_MARGIN]:
		if table.has(id):
			return table[id]
	return {}


## `facts` are the figures of the event that wrote the entry (T-062); an entry text names them as {key}.
func _notebook_add(id: String, facts: Dictionary = {}) -> void:
	for n in s["notebook"]:
		if n["id"] == id and n["day"] == s["day"]:
			return
	var entry := {"id": id, "day": s["day"]}
	if not facts.is_empty():
		entry["facts"] = facts
	s["notebook"].append(entry)
	_see_concept(_notebook_def(id)["concept"], "seen")


## The running tally of the choices the epilogue lists (T-063). Created on demand so that an older save has one.
func _ledger() -> Dictionary:
	if typeof(s.get("ledger")) != TYPE_DICTIONARY:
		s["ledger"] = {}
	var l: Dictionary = s["ledger"]
	for k in ["gave_up", "donated", "stake", "broker_lost"]:
		l[k] = int(l.get(k, 0))
	l["broker"] = str(l.get("broker", ""))
	return l


## What the player did, as plain facts for the epilogue. Every figure is read from the save, never computed from a lesson.
func choices_summary() -> Array:
	var l := _ledger()
	var out: Array = []
	var saved := vault_whole() + term_total() + pot_total()
	out.append({"pt": "Guardado no fim: %d moedas (cofre %d, a prazo %d, vaquinha %d)." % [saved, vault_whole(), term_total(), pot_total()],
		"en": "Saved at the end: %d coins (vault %d, term %d, pot %d)." % [saved, vault_whole(), term_total(), pot_total()]})
	out.append({"pt": "Doado às obras: %d moedas." % l["donated"], "en": "Given to the works: %d coins." % l["donated"]})
	if l["gave_up"] > 0:
		out.append({"pt": "Rendimentos e taxas cedidos às obras por sair antes: %d moedas." % l["gave_up"],
			"en": "Yield and fees given to the works for leaving early: %d coins." % l["gave_up"]})
	else:
		out.append({"pt": "Você não saiu antes de nenhum cofre nem da vaquinha: nada foi cedido.", "en": "You left no vault or pot early: nothing was given up."})
	match l["broker"]:
		"gave":
			if l["broker_lost"] > 0:
				out.append({"pt": "Você deu %d moedas ao Corretor da Maré e não as viu de volta." % l["stake"], "en": "You gave %d coins to the Tide Broker and never saw them again." % l["stake"]})
			else:
				out.append({"pt": "Você deu %d moedas ao Corretor da Maré." % l["stake"], "en": "You gave %d coins to the Tide Broker." % l["stake"]})
		"declined":
			out.append({"pt": "Você recusou o Corretor da Maré.", "en": "You turned the Tide Broker away."})
	if int(s["liquidated_loss"]) > 0:
		out.append({"pt": "Estoque vendido pela metade do preço para cobrir imprevistos: %d moedas a menos." % int(s["liquidated_loss"]),
			"en": "Stock sold at half price to cover surprises: %d coins less." % int(s["liquidated_loss"])})
	else:
		out.append({"pt": "Você cobriu todos os imprevistos com caixa, sem vender estoque às pressas.", "en": "You covered every surprise with cash, without selling stock in a hurry."})
	return out


## The lines of a notebook entry in the current language, with its facts written in. An entry from an older save has no
## facts, and its figures read "?".
func notebook_lines(n: Dictionary) -> Array:
	var facts: Dictionary = n.get("facts", {})
	var out: Array = []
	for line in _notebook_def(n["id"])["lines"][Loc.lang]:
		var t := str(line)
		for k in facts:
			t = t.replace("{%s}" % k, str(facts[k]))
		var re := RegEx.new()
		re.compile("\\{[a-z_]+\\}")
		out.append(re.sub(t, "?", true))
	return out


func notebook_today() -> Array:
	var out: Array = []
	for n in s["notebook"]:
		if n["day"] == s["day"]:
			out.append(_notebook_def(n["id"]))
	return out


## Pays the day's unexpected cost, selling stock at half the sell price if cash is short.
func broker_marta_warns() -> bool:
	return int(s["rel"].get("marta", 0)) >= 3


## Stake 0 declines. The stake is lost on day 6 (never paid back). No trust penalty.
func broker_decide(stake: int) -> bool:
	if s["phase"] != "broker" or stake < 0 or stake > Content.BROKER["max_stake"] or stake > s["cash"]:
		return false
	s["cash"] -= stake
	s["broker_stake"] = stake
	s["marks"]["scam"] = stake > 0
	_ledger()["broker"] = "gave" if stake > 0 else "declined"
	_ledger()["stake"] = stake
	_see_concept("scam", "lived")
	if stake > 0:
		add_log("Você deu %d moedas ao Corretor da Maré." % stake, "You gave %d coins to the Tide Broker." % stake)
	else:
		add_log("Você recusou o Corretor da Maré.", "You turned the Tide Broker away.")
	_notebook_add("scam_flags")
	s["phase"] = "night"
	_commit()
	return true


func _resolve_broker() -> void:
	if s["day"] == Content.BROKER["loss_day"] and s["broker_stake"] > 0:
		add_log("O Corretor sumiu com as suas %d moedas." % s["broker_stake"], "The Broker vanished with your %d coins." % s["broker_stake"])
		_ledger()["broker_lost"] = int(s["broker_stake"])
		s["broker_stake"] = 0
		_notebook_add("scam_loss")


func _charge_expense() -> void:
	var ex: Dictionary = Content.EXPENSES.get(s["day"], {})
	if ex.is_empty() or s["marks"].has("reserve_%d" % s["day"]):
		return
	var cost: int = ex["cost"]
	var covered: bool = s["cash"] >= cost
	s["marks"]["reserve_%d" % s["day"]] = covered
	var lost := 0
	if not covered:
		var goods: Array = Content.CATALOGUE.duplicate()
		goods.sort_custom(func(a, b): return Content.SELL_PRICE[a] < Content.SELL_PRICE[b])
		for g in goods:
			while s["cash"] < cost and int(s["stock"].get(g, 0)) > 0:
				var price: int = maxi(1, int(Content.SELL_PRICE[g] * Content.LIQUIDATION_SHARE))
				s["cash"] += price
				lost += Content.SELL_PRICE[g] - price
				_stock_out(g, 1)
		s["liquidated_loss"] += lost
	var paid: int = mini(cost, s["cash"])
	s["cash"] -= paid
	var title: Dictionary = ex["title"]
	if covered:
		add_log("%s: -%d moedas." % [title["pt"], paid], "%s: -%d coins." % [title["en"], paid])
	elif paid < cost:
		add_log("%s: faltaram %d moedas, mesmo vendendo o estoque." % [title["pt"], cost - paid], "%s: %d coins short even after selling stock." % [title["en"], cost - paid])
	else:
		add_log("%s: -%d moedas, com estoque vendido por metade do preço (perda de %d)." % [title["pt"], paid, lost], "%s: -%d coins, with stock sold at half price (lost %d)." % [title["en"], paid, lost])
	var first: bool = not s["marks"].has("reserve_3") or s["day"] == 3
	var id := ("reserve_ok" if covered else "reserve_short") if first else ("reserve_again_ok" if covered else "reserve_again_short")
	_see_concept("reserve", "lived")
	_notebook_add(id)


# ---------- free vault ----------

func vault_whole() -> int:
	return int(floor(s["vault"] + 0.000001))


func vault_deposit(amount: int) -> bool:
	if amount <= 0 or amount > s["cash"]:
		return false
	if not s["marks"].has("vault_day"):
		s["marks"]["vault_day"] = s["day"]
	s["cash"] -= amount
	s["vault"] += amount
	s["vault_in"] += amount
	s["used"]["vault"] = true
	_see_concept("compound", "seen")
	_notebook_add("compound_first")
	_commit()
	return true


func vault_withdraw(amount: int) -> bool:
	if amount <= 0 or amount > vault_whole():
		return false
	var before: float = s["vault"]
	s["vault"] -= amount
	s["cash"] += amount
	s["vault_in"] = maxf(0.0, s["vault_in"] - amount * (s["vault_in"] / before if before > 0.0 else 0.0))
	_commit()
	return true


## One world day of interest.
func vault_accrue() -> void:
	s["vault"] *= 1.0 + vault_rate()


func _record_vault(day: int = -1) -> void:
	var d: int = s["day"] if day < 0 else day
	var point := {"day": d, "vault": s["vault"], "plain": s["vault_in"]}
	for i in s["vault_hist"].size():
		if int(s["vault_hist"][i]["day"]) == d:
			s["vault_hist"][i] = point
			return
	s["vault_hist"].append(point)


# ---------- behavior marks (a mirror for the player; INV-12) ----------

## Four marks: reserve before each unexpected cost, the day of the first vault deposit (0 = never), and the scam.
func behavior_marks() -> Dictionary:
	return {
		"reserve_3": bool(s["marks"].get("reserve_3", false)),
		"reserve_5": bool(s["marks"].get("reserve_5", false)),
		"vault_day": int(s["marks"].get("vault_day", 0)),
		"scam": bool(s["marks"].get("scam", false)),
	}


## Shares the marks anonymously. Only after the player asks, only at the epilogue, only once per
## season, and only on the testnet backend. The on-chain write arrives with T-008 and T-009.
func share_marks() -> bool:
	var waiting: bool = s.get("marks_shared", false) and not Chain.marks_failed()
	if s["phase"] != "epilogue" or waiting or Chain.marks_shared_on_chain() or Chain.backend != "testnet":
		return false
	Chain.record_marks(behavior_marks())
	s["marks_shared"] = true
	_commit()
	return true


func concepts_lived() -> int:
	var n := 0
	for k in s["concepts"]:
		if s["concepts"][k] == "lived":
			n += 1
	return n


func concepts_seen() -> int:
	return s["concepts"].size()


# ---------- after the night ----------

func is_last_day() -> bool:
	return day_in_week() >= Content.DAYS


func can_start_next_day() -> bool:
	return day_open(int(s["day"]) + 1)


func next_day() -> void:
	vault_accrue()
	_terms_accrue(is_last_day())
	if is_last_day():
		_pots_payout()
	if not is_last_day():
		_villagers_work()
	if is_last_day():
		_record_vault(s["day"] + 1)
		var out := vault_whole()
		if out > 0:
			s["cash"] += out
			add_log("O cofre foi pago: +%d moedas." % out, "The vault was paid out: +%d coins." % out)
		s["vault"] = 0.0
		s["phase"] = "epilogue"
		_commit()
		return
	_begin_day(s["day"] + 1)
	s["phase"] = "morning" if day_open(int(s["day"])) else "waiting"
	_commit()


func check_waiting() -> void:
	if s["phase"] == "waiting" and day_open(int(s["day"])):
		s["phase"] = "morning"
		_commit()


# ---------- village works (T-011) ----------

func work_progress(id: String) -> int:
	return int(s["fund"].get(id, 0))


# ---------- scenes (T-047) ----------

## The scenes the engine reads. Tests may replace it.
var scenes: Array = Content.SCENES


## 1 for days 1 to DAYS, 2 for the next DAYS, and so on.
func chapter() -> int:
	return 1 + (int(s["day"]) - 1) / Content.DAYS


func scene_seen(id: String) -> bool:
	return id in s["seen_scenes"]


func _scene_open(sc: Dictionary) -> bool:
	var w: Dictionary = sc.get("when", {})
	for vid in w.get("rel", {}):
		if int(s["rel"].get(vid, 2)) < int(w["rel"][vid]):
			return false
	if w.has("season") and Chain.season() != int(w["season"]):
		return false
	if w.has("day") and int(s["day"]) != int(w["day"]):
		return false
	if w.has("day_min") and int(s["day"]) < int(w["day_min"]):
		return false
	if w.has("chapter") and chapter() < int(w["chapter"]):
		return false
	if w.has("work") and not work_built(w["work"]):
		return false
	if w.has("piece") and not decor_owned(w["piece"]):
		return false
	return true


## Test helper: is this scene open today (the same rule scene_offer uses).
func scene_open_for_test(sc: Dictionary) -> bool:
	return _scene_open(sc)


## The scene offered today, or {}. Nothing is offered once a scene was played today; a scene is never forced.
func scene_offer() -> Dictionary:
	if int(s["scene_day"]) == int(s["day"]) and int(s["scene_day"]) > 0:
		return {}
	for kind in Content.SCENE_KIND_ORDER:
		for sc in scenes:
			if sc.get("kind", "resident") == kind and not scene_seen(sc["id"]) and _scene_open(sc):
				return sc
	return {}


## Plays the scene offered today by id: marks it seen, applies its effects and keeps its memory.
func play_scene(id: String) -> bool:
	var sc := scene_offer()
	if sc.is_empty() or sc["id"] != id:
		return false
	s["seen_scenes"].append(id)
	s["scene_day"] = int(s["day"])
	var fx: Dictionary = sc.get("fx", {})
	for v in fx.get("rel", {}):
		_add_rel(v, int(fx["rel"][v]))
	for f in fx.get("flags", []):
		_set_flag(f)
	if sc.get("grant", "") == "pack_s1":
		pack_s1 = true
		for p in Content.PACK_S1:
			place_piece(p["id"])
		save_profile()
	_commit()
	return true


## True once the player has the season-1 decoration pack (DEC-042).
func has_pack() -> bool:
	return pack_s1


## True when the player has the piece: bought, or part of the season-1 pack.
func piece_owned(id: String) -> bool:
	for p in Content.PACK_S1:
		if p["id"] == id:
			return pack_s1
	return decor_owned(id)


## Owned pieces that hang on the same spot as `id` (so only one of them can be shown).
func piece_conflicts(id: String) -> Array:
	var out := []
	for o in Content.piece_ids():
		if piece_owned(o) and Content.pieces_overlap(id, o):
			out.append(o)
	return out


func piece_shown(id: String) -> bool:
	_settle_pieces()
	return piece_owned(id) and not decor_off.has(id)


## Pieces owned without being placed (an older save, a pack granted before this existed) still never share a spot:
## the first piece in the list keeps it. Choices the player made are already consistent, so this leaves them alone.
func _settle_pieces() -> void:
	var kept := []
	for id in Content.piece_ids():
		if not piece_owned(id) or decor_off.has(id):
			continue
		var clash := false
		for k in kept:
			if Content.pieces_overlap(id, k):
				clash = true
		if clash:
			decor_off.append(id)
		else:
			kept.append(id)


## Shows `id` and puts away every owned piece on the same spot. Only the picture changes: ownership and bonuses stay.
func place_piece(id: String) -> bool:
	if not piece_owned(id):
		return false
	decor_off.erase(id)
	for o in piece_conflicts(id):
		if not decor_off.has(o):
			decor_off.append(o)
	save_profile()
	return true


## `gone` left the shop: the owned pieces it covered are shown again, one for each spot.
func _uncover(gone: String) -> void:
	for id in piece_conflicts(gone):
		if not piece_conflicts(id).any(func(o): return not decor_off.has(o)):
			decor_off.erase(id)
	save_profile()


func work_built(id: String) -> bool:
	return bool(s["built"].get(id, false))


func works_built() -> Array:
	var out: Array = []
	for id in Content.WORK_ORDER:
		if work_built(id):
			out.append(id)
	return out


func _add_to_work(id: String, amount: int) -> int:
	var room: int = Content.WORKS[id]["cost"] - work_progress(id)
	var put := mini(amount, room)
	if put <= 0:
		return 0
	s["fund"][id] = work_progress(id) + put
	if work_progress(id) >= Content.WORKS[id]["cost"]:
		_complete_work(id)
	return put


func _complete_work(id: String) -> void:
	s["built"][id] = true
	var nm: Dictionary = Content.WORKS[id]["name"]
	add_log("%s foi reconstruído(a)." % nm["pt"], "%s was rebuilt." % nm["en"])
	if id == "school":
		s["trust"] += 1
		_clamp_trust()


## Simulated villagers add their coins to the first unfinished work.
func _villagers_work() -> void:
	for id in Content.WORK_ORDER:
		if not work_built(id):
			_add_to_work(id, Content.VILLAGER_DAILY)
			return


## The player gives coins to a work. Capped at what the work still needs.
func donate(id: String, amount: int) -> bool:
	if not Content.WORKS.has(id) or work_built(id) or amount <= 0 or amount > s["cash"]:
		return false
	var put := _add_to_work(id, amount)
	s["cash"] -= put
	_ledger()["donated"] += put
	_commit()
	return put > 0


## Test and dev helper: fills a work without spending coins.
func dev_donate(id: String, amount: int) -> void:
	_add_to_work(id, amount)
	_commit()


# ---------- decoration store (T-037) ----------

func decor_def(id: String) -> Dictionary:
	for d in Content.DECOR:
		if d["id"] == id:
			return d
	return {}


func decor_owned(id: String) -> bool:
	return bool(s["decor"].get(id, false))


## The day rate over the season's reference rate, in millionths. Day 1 is 1.0. On the local backend the
## oracle is simulated (a declared mock): each day moves a seeded step inside the 15% band.
func decor_local_ppm(day: int) -> int:
	var ppm := 1000000
	for d in range(2, day + 1):
		var step := 851 + absi(hash([s["season_id"], "decor", d])) % 299   # 0.851 .. 1.149
		ppm = (ppm * step + 500) / 1000
	return ppm


## The day rate over the reference, in millionths; -1 when the day has no rate. Local: simulated; testnet: the contract's.
func decor_index_ppm(day: int) -> int:
	var r := Chain.decor_rate(day)
	if r.is_empty():
		return -1
	return int(round(float(r[0]) * 1000000.0 / float(r[1])))


## The world day a piece is priced for: the chain's current day on the testnet (the contract sells at today's rate only).
func decor_day() -> int:
	return Chain.world_day() if Chain.backend == "testnet" else int(s["day"])


## Coins a piece costs today, rounded up with the contract's integer rule; -1 for an unknown piece or a day without a rate.
func decor_price(id: String) -> int:
	var d := decor_def(id)
	var r := Chain.decor_rate(decor_day())
	if d.is_empty() or r.is_empty():
		return -1
	return (int(d["base"]) * int(r[0]) + int(r[1]) - 1) / int(r[1])


## Pieces the player has had this season: the store sells each only once, as the `world` contract does.
func _decor_had() -> Dictionary:
	if typeof(s.get("decor_had")) != TYPE_DICTIONARY:
		s["decor_had"] = {}
	return s["decor_had"]


## False when the player has or had the piece, or one is on its way from another player.
func store_sells(id: String) -> bool:
	return not decor_owned(id) and not _decor_had().has(id) and not load("res://scripts/quay_market.gd").incoming(id)


## Buys a piece once: coins out, half the price (rounded down) to the first unfinished works, then its bonus.
func buy_decor(id: String) -> bool:
	var price := decor_price(id)
	if price < 0 or not store_sells(id) or price > s["cash"]:
		return false
	s["cash"] -= price
	s["decor"][id] = true
	_decor_had()[id] = true
	place_piece(id)   # the newest piece is the one shown; the panel switches back
	var rest := int(floor(price * Content.DECOR_SHARE))
	for w in Content.WORK_ORDER:
		if rest <= 0:
			break
		if not work_built(w):
			rest -= _add_to_work(w, rest)
	s["trust"] += int(Content.DECOR_BONUS[id].get("trust", 0))
	_clamp_trust()
	if Chain.backend == "testnet":
		Chain.buy_decor(decor_day(), id, price)
	var nm: Dictionary = decor_def(id)["name"]
	add_log("Você comprou: %s (%d moedas)." % [nm["pt"], price], "You bought: %s (%d coins)." % [nm["en"], price])
	_commit()
	return true


func _decor_bonus(key: String) -> float:
	var sum := 0.0
	for id in s["decor"]:
		if decor_owned(id) and Content.DECOR_BONUS.has(id):
			sum += float(Content.DECOR_BONUS[id].get(key, 0.0))
	return sum


func vault_rate() -> float:
	return Content.VAULT_RATE + _decor_bonus("vault_rate")


func term_rate() -> float:
	return Content.TERM_RATE + _decor_bonus("term_rate")


func supplier_inflation() -> float:
	return Content.SUPPLIER_INFLATION + _decor_bonus("supplier_inflation")


func pot_dividend() -> float:
	return Content.POT_DIVIDEND + _decor_bonus("pot_dividend")


func pot_exit_fee() -> float:
	return Content.POT_EXIT_FEE + _decor_bonus("pot_exit_fee")


# ---------- previews (T-061, DEC-047): the figures a money screen shows before the choice ----------
# Each one is built from the same rates and rules the game applies afterwards (literacy_test.gd checks that).

## What `amount` in the free vault is worth after `days` days of interest.
func preview_vault(amount: int, days: int) -> Dictionary:
	var v := float(amount) * pow(1.0 + vault_rate(), days)
	return {"value": v, "gain": v - amount, "days": days}


## What `amount` locked in the term vault pays on the day it matures (the game pays whole coins).
func preview_term(amount: int) -> Dictionary:
	var v := float(amount) * pow(1.0 + term_rate(), Content.TERM_DAYS)
	var out := int(floor(v + 0.000001))
	return {"payout": out, "gain": out - amount, "days": Content.TERM_DAYS}


## Leaving term vault `i` early: the principal comes back whole, the yield so far goes to the works.
func preview_term_early(i: int) -> Dictionary:
	if i < 0 or i >= s["terms"].size():
		return {"back": 0, "forfeited": 0}
	var tm: Dictionary = s["terms"][i]
	return {"back": int(tm["principal"]), "forfeited": maxi(0, int(floor(tm["value"] - tm["principal"] + 0.000001)))}


## Putting `amount` in the pot for `work`: the bonus if the work is built by the last day, and what leaving early returns.
func preview_pot(work: String, amount: int) -> Dictionary:
	var fee := int(ceil(amount * pot_exit_fee() - 0.000001))
	var bonus := int(round(amount * pot_dividend() * (Content.DAYS - day_in_week())))
	return {"bonus": bonus, "fee": fee, "back": amount - fee, "work": work}


# ---------- term vault (T-012) ----------

func term_total() -> int:
	var n := 0
	for tm in s["terms"]:
		n += int(tm["principal"])
	return n


func term_deposit(amount: int) -> bool:
	if amount <= 0 or amount > s["cash"]:
		return false
	s["cash"] -= amount
	s["terms"].append({"principal": amount, "value": float(amount), "age": 0})
	s["used"]["term"] = true
	_see_concept("liquidity", "seen")
	_notebook_add("liquidity_first")
	_commit()
	return true


## Early exit: the principal comes back whole (INV-05), the yield so far goes to the village works.
func term_withdraw(i: int) -> bool:
	if i < 0 or i >= s["terms"].size():
		return false
	var tm: Dictionary = s["terms"][i]
	s["terms"].remove_at(i)
	s["cash"] += tm["principal"]
	var forfeited := int(floor(tm["value"] - tm["principal"] + 0.000001))
	_ledger()["gave_up"] += maxi(0, forfeited)
	if forfeited > 0:
		_villagers_give(forfeited)
	_see_concept("liquidity", "lived")
	_notebook_add("liquidity_early", {"back": int(tm["principal"]), "gave": forfeited})
	add_log("Saque antecipado: o rendimento (%d) foi para as obras da vila." % forfeited, "Early withdrawal: the yield (%d) went to the village works." % forfeited)
	_commit()
	return true


func _villagers_give(amount: int) -> void:
	for id in Content.WORK_ORDER:
		if not work_built(id):
			amount -= _add_to_work(id, amount)
			if amount <= 0:
				return


## One world day of interest; terms that reach their length (or the end of the season) are paid out whole.
func _terms_accrue(season_end: bool) -> void:
	var keep: Array = []
	for tm in s["terms"]:
		tm["value"] *= 1.0 + term_rate()
		tm["age"] += 1
		if tm["age"] >= Content.TERM_DAYS or season_end:
			var out := int(floor(tm["value"] + 0.000001))
			s["cash"] += out
			add_log("O cofre a prazo foi pago: +%d moedas." % out, "The term vault was paid out: +%d coins." % out)
			if tm["age"] >= Content.TERM_DAYS:
				_see_concept("liquidity", "lived")
				_notebook_add("liquidity_matured", {"payout": out, "principal": int(tm["principal"]), "gain": out - int(tm["principal"])})
		else:
			keep.append(tm)
	s["terms"] = keep


# ---------- group pot "Vaquinha do farol" (T-013) ----------

func pot_total() -> int:
	var n := 0
	for po in s["pots"]:
		n += int(po["amount"])
	return n


## Locks coins in a work. They count as progress; they come back on the last day (plus a dividend if the work got built).
func pot_in(id: String) -> int:
	var n := 0
	for po in s["pots"]:
		if po["work"] == id:
			n += int(po["amount"])
	return n


## How many more coins this player may lock in a work (half of its cost in total).
func pot_room(id: String) -> int:
	if not Content.WORKS.has(id) or work_built(id):
		return 0
	return maxi(0, int(floor(Content.WORKS[id]["cost"] * Content.POT_MAX_SHARE)) - pot_in(id))


func pot_contribute(id: String, amount: int) -> bool:
	if not Content.WORKS.has(id) or work_built(id) or amount <= 0 or amount > s["cash"] or amount > pot_room(id):
		return false
	var put := _add_to_work(id, amount)
	if put <= 0:
		return false
	s["cash"] -= put
	s["pots"].append({"work": id, "amount": put, "day": day_in_week()})
	s["used"]["pot"] = true
	_see_concept("cooperation", "seen")
	_notebook_add("coop_first")
	_commit()
	return true


## Early exit: principal minus 20%, the fee goes to the works. Progress from this contribution is taken back from an unfinished work.
func pot_exit(i: int) -> bool:
	if i < 0 or i >= s["pots"].size():
		return false
	var po: Dictionary = s["pots"][i]
	s["pots"].remove_at(i)
	var fee := int(ceil(po["amount"] * pot_exit_fee() - 0.000001))
	s["cash"] += po["amount"] - fee
	if not work_built(po["work"]):
		s["fund"][po["work"]] = maxi(0, work_progress(po["work"]) - po["amount"])
	_villagers_give(fee)
	_ledger()["gave_up"] += fee
	_notebook_add("coop_early", {"fee": fee, "amount": int(po["amount"]), "pct": int(round(pot_exit_fee() * 100.0))})
	add_log("Você saiu da vaquinha: %d moedas foram para as obras." % fee, "You left the pot: %d coins went to the works." % fee)
	_commit()
	return true


## Last day: principal back; with the dividend (2% per day it stayed locked) when the work was built.
func _pots_payout() -> void:
	var met := false
	var missed := false
	var met_amount := 0
	var met_bonus := 0
	for po in s["pots"]:
		var out: int = po["amount"]
		if work_built(po["work"]):
			var bonus := int(round(po["amount"] * pot_dividend() * (Content.DAYS - po["day"])))
			out += bonus
			met_amount += int(po["amount"])
			met_bonus += bonus
			met = true
		else:
			missed = true
		s["cash"] += out
		add_log("A vaquinha foi paga: +%d moedas." % out, "The pot was paid out: +%d coins." % out)
	if met:
		_see_concept("cooperation", "lived")
		_notebook_add("coop_met", {"payout": met_amount + met_bonus, "amount": met_amount, "bonus": met_bonus})
	elif missed:
		_see_concept("cooperation", "lived")
		_notebook_add("coop_missed")
	s["pots"] = []


# ---------- ending ----------

func ending_key() -> String:
	if s["trust"] >= 8 or work_built("lantern"):
		return "light"
	if s["trust"] <= 3:
		return "alone"
	return "dim"


func villager_fate(vid: String) -> String:
	var rel: int = s["rel"][vid]
	var idx := 2 if rel >= 4 else (0 if rel <= 1 else 1)
	return Loc.s(Content.VILLAGERS[vid]["fate"][idx])


func memories() -> Array:
	var out: Array = []
	for f in s["flag_order"]:
		if Content.MEMORY.has(f):
			out.append(Loc.s(Content.MEMORY[f]))
	for d in Content.DECOR:   # objects tell (DEC-035)
		if decor_owned(d["id"]) and Content.DECOR_STORY.has(d["id"]):
			out.append(Loc.s(Content.DECOR_STORY[d["id"]]))
	return out
