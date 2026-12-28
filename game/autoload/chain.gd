extends Node
## The world clock and the shared nightly "omen" (which good runs short).
##
## Two backends share one interface:
##  - "local":   a simulation that follows the same commit-reveal rules as the Soroban
##               contract in contracts/world. Works offline; nothing leaves the machine.
##  - "testnet": reads the deployed contract through web/chain.js (web export only).

signal updated

const DAYS := 7
const WINDOW_DAYS := 30   # rate days of a season window on the contract (DEC-034)
const OMENS := 4
const SAVE_PATH := "user://season.json"
const POLL_SECONDS := 4.0

var backend := "local"
var start_unix := 0.0
var omens: Array = []              # local backend only
var salts: Array = []              # local backend only (hex)
var commits: Array = []            # hex
var recorded: Dictionary = {}      # day -> choice index, as recorded for this player

var web: Dictionary = {}
var web_stamp := 0.0
var web_ready := false
var town: Dictionary = {}           # the town works as the page reports them (T-088)
var town_live := false              # true while the town works panel is open (T-089): read more often
var _town_poll := 0.0
const TOWN_POLL_SECONDS := 1.5
var _poll := 0.0
var _roll_wait := 0.0
const ROLL_RETRY_SECONDS := 30.0   # a day without a rate is retried now and then (the oracle may have no fresh price)


func _ready() -> void:
	_load_local()
	if OS.has_feature("web"):
		web_ready = bool(JavaScriptBridge.eval("typeof window.StellarWorld !== 'undefined'", true))


var _title_poll := 0.0


func _process(delta: float) -> void:
	if backend != "testnet":
		# on the title screen the page's sign-in state still has to be read (the game opens on it)
		if web_ready and str(Game.s.get("phase", "")) == "title":
			_title_poll -= delta
			if _title_poll <= 0.0:
				_title_poll = 1.0
				refresh_web()
		return
	if town_live or not str(Game.s.get("town", {}).get("pending", "")).is_empty():
		_town_poll -= delta
		if _town_poll <= 0.0 and web_ready:
			_town_poll = TOWN_POLL_SECONDS
			_refresh_town()
			updated.emit()
	_poll -= delta
	if _poll <= 0.0 or (seconds_to_next_day() == 0 and world_day() < WINDOW_DAYS and _poll < POLL_SECONDS - 1.0):
		_poll = POLL_SECONDS
		refresh_web()
	_roll_wait -= delta
	if _roll_wait <= 0.0 and open_days() > 0 and decor_rate(world_day()).is_empty():
		_roll_wait = ROLL_RETRY_SECONDS
		roll_rate(world_day())


# ---------- local season ----------

func new_local_season(rng_seed: int = 0) -> void:
	backend = "local"
	start_unix = Time.get_unix_time_from_system()
	var rng := RandomNumberGenerator.new()
	if rng_seed == 0:
		rng.randomize()
	else:
		rng.seed = rng_seed
	omens = []
	salts = []
	commits = []
	recorded = {}
	for d in range(1, DAYS + 1):
		var omen := rng.randi() % OMENS
		var salt := PackedByteArray()
		for i in 32:
			salt.append(rng.randi() % 256)
		omens.append(omen)
		salts.append(salt.hex_encode())
		commits.append(_hash_hex(d, omen, salt))
	_save_local()
	updated.emit()


func _hash_hex(day: int, omen: int, salt: PackedByteArray) -> String:
	# Same preimage as the contract: day (4 bytes BE) | omen (4 bytes BE) | salt (32 bytes).
	var b := PackedByteArray()
	for v in [day, omen]:
		b.append((v >> 24) & 255)
		b.append((v >> 16) & 255)
		b.append((v >> 8) & 255)
		b.append(v & 255)
	b.append_array(salt)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(b)
	return ctx.finish().hex_encode()


func _save_local() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"start": start_unix, "omens": omens, "salts": salts,
		"commits": commits, "recorded": recorded,
	}))


func _load_local() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or not data.has("omens"):
		return
	start_unix = float(data.get("start", 0.0))
	omens = (data["omens"] as Array).map(func(x): return int(x))
	salts = data.get("salts", [])
	commits = data.get("commits", [])
	recorded = {}
	for k in data.get("recorded", {}):
		recorded[int(k)] = int(data["recorded"][k])


# ---------- shared interface ----------

func has_season() -> bool:
	return omens.size() == DAYS


## The rate day of the season window, 1..30 (0 before the season opens). It prices the decoration store; it never
## limits the story: the player sets the pace of the seven days (DEC-033).
func world_day() -> int:
	if backend == "testnet":
		var d := int(web.get("day", 0))
		if d < WINDOW_DAYS and web.has("next_in") and seconds_to_next_day() == 0 and int(web.get("next_in", 1)) > 0:
			return d + 1   # the next rate day began since the last poll
		return d
	return open_days()


## How many story days the player may play right now: all seven once the season is open, none before.
func open_days() -> int:
	if backend == "testnet":
		return DAYS if int(web.get("day", 0)) >= 1 else 0
	return DAYS if has_season() else 0


func seconds_to_next_day() -> int:
	if backend == "testnet":
		if not web.has("next_in"):
			return 0
		var left := int(web["next_in"]) - int(Time.get_unix_time_from_system() - web_stamp)
		return maxi(0, left)
	return 0


## The revealed omen (index into Content.GOODS) of a day, or -1 while it is still sealed.
func omen(day: int) -> int:
	if day < 1 or day > DAYS or open_days() < day:
		return -1
	if backend == "testnet":
		var arr: Array = web.get("omens", [])
		return int(arr[day - 1]) if day - 1 < arr.size() else -1
	return int(omens[day - 1]) if has_season() else -1


## The omen of day `day` (1..7) in chapter `week`. Week 1 is the revealed omen of the contract. Later weeks are played off chain
## (DEC-038): the omen is sha256(commitment of that day | week as u32 BE)[0] % 4. The commitments are public, so every player of
## the season sees the same market, and the contract and the frozen preimage do not change.
func omen_week(week: int, day: int) -> int:
	if week <= 1:
		return omen(day)
	if day < 1 or day > DAYS or open_days() < day:
		return -1
	var c: String = commitment(day)
	if c == "":
		return -1
	var b: PackedByteArray = c.hex_decode()
	b.append((week >> 24) & 255)
	b.append((week >> 16) & 255)
	b.append((week >> 8) & 255)
	b.append(week & 255)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(b)
	return int(ctx.finish()[0]) % 4


func commitment(day: int) -> String:
	if backend == "testnet":
		var arr: Array = web.get("commits", [])
		return str(arr[day - 1]) if day - 1 < arr.size() else ""
	return str(commits[day - 1]) if day - 1 < commits.size() else ""


## True when the revealed omen matches its earlier commitment.
func is_verified(day: int) -> bool:
	var o := omen(day)
	if o < 0:
		return false
	if backend == "testnet":
		return true   # the contract itself rejects a reveal that does not match its commitment
	return _hash_hex(day, o, (salts[day - 1] as String).hex_decode()) == commitment(day)


func record_night(day: int, choice_index: int) -> void:
	recorded[day] = choice_index
	if backend == "testnet":
		if web_ready:
			JavaScriptBridge.eval("window.StellarWorld.recordNight(%d, %d)" % [day, choice_index], true)
	else:
		_save_local()
	updated.emit()


## The contract's season number (1 for the local simulation).
func season() -> int:
	return int(web.get("season", 0)) if backend == "testnet" else 1


## How many players made the same choice as this player on a night: {"same": n, "total": t}.
## Empty until the player's own choice is on chain and read back.
func choice_stats(day: int) -> Dictionary:
	var played: Dictionary = web.get("played", {})
	if backend != "testnet" or not (recorded.has(day) or played.has(str(day))):
		return {}
	var counts: Dictionary = web.get("counts", {})
	var row: Array = counts.get(str(day), [])
	var total := 0
	for n in row:
		total += int(n)
	var idx: int = int(played.get(str(day), recorded.get(day, 0)))
	if total == 0 or idx >= row.size() or int(row[idx]) == 0:
		return {}
	return {"same": int(row[idx]), "total": total}


## Packs the four behavior marks like the contract: bit 0 reserve day 3, bit 1 reserve day 5,
## bit 2 scam, bits 3 and up the day of the first vault deposit.
func pack_marks(m: Dictionary) -> int:
	return (1 if m["reserve_3"] else 0) | ((1 if m["reserve_5"] else 0) << 1) | ((1 if m["scam"] else 0) << 2) | (int(m["vault_day"]) << 3)


## Writes the packed marks once, after the player asked for it (see Game.share_marks).
func record_marks(m: Dictionary) -> void:
	if backend == "testnet" and web_ready:
		JavaScriptBridge.eval("window.StellarWorld.recordMarks(%d)" % pack_marks(m), true)


func marks_shared_on_chain() -> bool:
	return bool(web.get("marks_done", false))


## The contract refused the result (for example a night is missing): it was not sent.
func marks_failed() -> bool:
	return bool(web.get("marks_failed", false))


# ---------- the account's saved game (T-094) ----------

var cloud_sent := ""   # the last save handed to the page


func _cloud() -> Dictionary:
	var c = web.get("cloud", {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


## Signed in, on the testnet, and the contract keeps saves.
func cloud_ready() -> bool:
	return backend == "testnet" and signed_in() and bool(_cloud().get("available", false))


func cloud_data() -> String:
	return str(_cloud().get("data", ""))


func cloud_put(data: String) -> void:
	cloud_sent = data
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.putSave(%s)" % JSON.stringify(data), true)


## False while the page has no funded test wallet yet; what the player does is kept and sent later.
func can_write() -> bool:
	return bool(web.get("ready", true))


func marks_summary() -> Dictionary:
	var s = web.get("summary", {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


## Decoration purchases already sent to the chain this session: piece id -> {day, paid, index}.
var decor_bought: Dictionary = {}


## Where the decoration day rate comes from: the contract's oracle rate on the testnet, a seeded simulation locally.
func decor_source() -> String:
	return "oracle" if backend == "testnet" else "simulated"


## The day rate over the season's reference rate as [numerator, denominator] integers, or [] when the day has no
## rate (yet). The testnet rates have 14 decimals and arrive as strings; the local ones are millionths.
func decor_rate(day: int) -> Array:
	if day < 1 or day > WINDOW_DAYS:
		return []
	if backend == "testnet":
		var rates: Dictionary = web.get("rates", {})
		if not rates.has(str(day)) or not web.has("rate_ref"):
			return []
		var num := str(rates[str(day)]).to_int()
		var den := str(web["rate_ref"]).to_int()
		return [num, den] if num > 0 and den > 0 else []
	return [Game.decor_local_ppm(day), 1000000]


## Asks the contract to fix the rate of a day that has none; anyone may call it (the web export only).
func roll_rate(day: int) -> void:
	if backend == "testnet" and web_ready and day >= 1:
		JavaScriptBridge.eval("window.StellarWorld.rollRate(%d)" % day, true)


## Sends a decoration purchase to the contract (the web export only). The game's own state stays the source of truth.
func buy_decor(day: int, id: String, paid: int) -> void:
	var index := -1
	for i in Content.DECOR.size():
		if Content.DECOR[i]["id"] == id:
			index = i
	decor_bought[id] = {"day": day, "paid": paid, "index": index}
	if backend == "testnet" and web_ready and index >= 0:
		JavaScriptBridge.eval("window.StellarWorld.buyDecor(%d, %d, %d)" % [day, index, paid], true)
	updated.emit()


## Whether the contract lists this piece as owned by the player (bit i is piece i).
func decor_on_chain(id: String) -> bool:
	for i in Content.DECOR.size():
		if Content.DECOR[i]["id"] == id:
			return (int(web.get("decor", 0)) >> i) & 1 == 1
	return false


func is_recorded_on_chain(day: int) -> bool:
	if backend == "testnet":
		var played: Dictionary = web.get("played", {})
		return played.has(str(day))
	return false


func backend_label() -> String:
	return Loc.p("Stellar testnet", "Stellar testnet") if backend == "testnet" else Loc.p("Local (simulado)", "Local (simulated)")


# ---------- testnet (web export) ----------

func use_testnet() -> bool:
	if not web_ready:
		return false
	backend = "testnet"
	web = {}
	_poll = 0.0
	_testnet_since = Time.get_ticks_msec()
	refresh_web()
	return true


var _testnet_since := 0

## Seconds since the testnet backend was chosen; the game falls back to the local season when the chain stays silent.
func testnet_wait_seconds() -> float:
	return (Time.get_ticks_msec() - _testnet_since) / 1000.0


## True when the contract has answered: its season is known, so a season can start against it.
func testnet_ready() -> bool:
	return backend == "testnet" and int(web.get("season", 0)) > 0


func use_local() -> void:
	backend = "local"
	updated.emit()


func refresh_web() -> void:
	if not web_ready:
		return
	var raw = JavaScriptBridge.eval("window.StellarWorld.snapshot()", true)
	if typeof(raw) != TYPE_STRING or raw == "":
		return
	var data = JSON.parse_string(raw)
	if typeof(data) == TYPE_DICTIONARY:
		web = data
		web_stamp = Time.get_unix_time_from_system()
		if market_enabled():
			load("res://scripts/quay_market.gd").sync()
		_refresh_town()
		updated.emit()


# ---------- town works on Project Thruput (T-088) ----------
# A separate test network with its own throw-away key; the page loads its bridge (thruput.js) only when needed.

## The contract the page was configured with ("" when none).
func town_contract() -> String:
	return str(web.get("town", ""))


func town_enabled() -> bool:
	return backend == "testnet" and town_contract() != ""


## Loads the bridge, once.
func town_open() -> void:
	if not web_ready or not town_enabled():
		return
	JavaScriptBridge.eval("(function(a){if(window.__town)return;window.__town='loading';window.LighthouseTownContract=a;var s=document.createElement('script');s.src='thruput.js';s.onerror=function(){window.__town='error';s.remove()};document.head.appendChild(s)})(%s)" % JSON.stringify(town_contract()), true)


func town_donate(key: String, round_id: int, amount: int) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.LighthouseTown&&window.LighthouseTown.donate(%s,%d,%d)" % [JSON.stringify(key), round_id, amount], true)


func town_check(key: String, round_id: int, before: int, amount: int) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.LighthouseTown&&window.LighthouseTown.check(%s,%d,%d,%d)" % [JSON.stringify(key), round_id, before, amount], true)


func _refresh_town() -> void:
	if not town_enabled():
		return
	var works = load("res://scripts/town_works.gd")
	if not works.pending().is_empty() or works.waiting_register():
		town_open()
	var raw = JavaScriptBridge.eval("window.LighthouseTown?window.LighthouseTown.snapshot():(window.__town==='error'?'{\"status\":\"error\"}':'')", true)
	var data = JSON.parse_string(raw) if typeof(raw) == TYPE_STRING and raw != "" else null
	town = data if typeof(data) == TYPE_DICTIONARY else {"status": "loading"}
	works.sync()


# ---------- optional sign-in (T-066) ----------
# Guest play is the default. When the page carries the Pollar bundle and a key (web/config.json), the player may sign in
# with Google or an e-mail code: the Pollar wallet then plays and signs, and the game never sees a secret key.

## What the page says about the account: {available, mode ("guest" or "pollar"), step, address, email, error}.
func auth() -> Dictionary:
	var a = web.get("auth", {})
	return a if typeof(a) == TYPE_DICTIONARY else {}


func auth_available() -> bool:
	return bool(auth().get("available", false))


## Whether the title screen must wait for a sign-in before the player can start or continue.
## "checking": the page is still looking for a saved session. "login": Pollar is there and nobody is signed in.
## "": no gate (signed in, the player chose to play as a guest, or no login is possible here: a desktop build, or Pollar
## could not start), so the guest key plays.
var guest_chosen := false   # "Play as guest" on the sign-in (T-096, DEC-055); not stored

func login_gate() -> String:
	if not web_ready:
		return ""
	var a := auth()
	if not bool(a.get("checked", false)):
		return "checking"
	if not bool(a.get("available", false)):
		return ""
	if not signed_in():
		return "" if guest_chosen else "login"
	return "" if bool(_cloud().get("checked", true)) else "checking"   # first look for the account's saved game"


func signed_in() -> bool:
	return str(auth().get("mode", "guest")) == "pollar"


func sign_in(provider: String, email: String = "") -> void:
	guest_chosen = false
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.signIn(%s, %s)" % [JSON.stringify(provider), JSON.stringify(email)], true)


func verify_code(code: String) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.verifyCode(%s)" % JSON.stringify(code), true)


func sign_out() -> void:
	guest_chosen = false
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.signOut()", true)
		_poll = 0.5   # read the page's new state soon, so the title shows the sign-in without a long wait


## "GCGEJ5…W4R4D": enough to recognise the account without filling the screen.
func short_address(a: String) -> String:
	return a if a.length() <= 13 else a.substr(0, 6) + "…" + a.substr(a.length() - 5)


func web_error() -> String:
	return str(web.get("error", ""))


# ---------- quay market between players (T-068) ----------
# The page reads the `market` contract's open book and writes posts, accepts and cancels. The contract records who
# offered what; goods and coins stay in each player's save (QuayMarket holds them while an offer is open).

func _market() -> Dictionary:
	var m = web.get("market", {})
	return m if typeof(m) == TYPE_DICTIONARY else {}


## True when the player is on the testnet backend and the page knows the market contract.
## The market contract the page talks to ("" when unknown).
## The world contract the page is using ("" outside the web page).
func contract_id() -> String:
	return str(web.get("contract", ""))


func market_id() -> String:
	var m = web.get("market", {})
	return str(m.get("id", "")) if typeof(m) == TYPE_DICTIONARY else ""


func market_enabled() -> bool:
	return backend == "testnet" and bool(_market().get("enabled", false))


func market_book() -> Array:
	var b = _market().get("book", [])
	return b if typeof(b) == TYPE_ARRAY else []


## The offers this player watches (own posts and own accepts), by id, as the contract has them now.
func market_watched() -> Dictionary:
	var w = _market().get("watched", {})
	return w if typeof(w) == TYPE_DICTIONARY else {}


## The outcome of each write the game asked for, by the key the game gave it: {pending} or {ok, id} or {ok: false, error}.
func market_results() -> Dictionary:
	var r = _market().get("results", {})
	return r if typeof(r) == TYPE_DICTIONARY else {}


func market_ledger() -> int:
	return int(_market().get("ledger", 0))


func market_error() -> String:
	return str(_market().get("error", ""))


func player_address() -> String:
	return str(web.get("player", ""))


func market_post(key: String, side: int, good_index: int, qty: int, unit: int) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.marketPost(%s, %d, %d, %d, %d)" % [JSON.stringify(key), side, good_index, qty, unit], true)


func market_accept(key: String, id: String) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.marketAccept(%s, %s)" % [JSON.stringify(key), JSON.stringify(id)], true)


func market_cancel(key: String, id: String) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.marketCancel(%s, %s)" % [JSON.stringify(key), JSON.stringify(id)], true)


func market_watch(ids: Array) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.marketWatch(%s)" % JSON.stringify(",".join(ids)), true)


func market_ack(key: String) -> void:
	if web_ready:
		JavaScriptBridge.eval("window.StellarWorld.marketAck(%s)" % JSON.stringify(key), true)
