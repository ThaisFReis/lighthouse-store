extends Node
## The world clock and the shared nightly "omen" (which good runs short).
##
## Two backends share one interface:
##  - "local":   a simulation that follows the same commit-reveal rules as the Soroban
##               contract in contracts/world. Works offline; nothing leaves the machine.
##  - "testnet": reads the deployed contract through web/chain.js (web export only).

signal updated

const DAYS := 7
const OMENS := 4
const SAVE_PATH := "user://season.json"
const POLL_SECONDS := 4.0

var backend := "local"
var day_len := 120                 # seconds per world day (demo default; 86400 in production)
var start_unix := 0.0
var omens: Array = []              # local backend only
var salts: Array = []              # local backend only (hex)
var commits: Array = []            # hex
var recorded: Dictionary = {}      # day -> choice index, as recorded for this player

var web: Dictionary = {}
var web_stamp := 0.0
var web_ready := false
var _poll := 0.0


func _ready() -> void:
	_load_local()
	if OS.has_feature("web"):
		web_ready = bool(JavaScriptBridge.eval("typeof window.StellarWorld !== 'undefined'", true))


func _process(delta: float) -> void:
	if backend != "testnet":
		return
	_poll -= delta
	if _poll <= 0.0 or (seconds_to_next_day() == 0 and world_day() < DAYS and _poll < POLL_SECONDS - 1.0):
		_poll = POLL_SECONDS
		refresh_web()


# ---------- local season ----------

func new_local_season(length_seconds: int, rng_seed: int = 0) -> void:
	backend = "local"
	day_len = length_seconds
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
		"day_len": day_len, "start": start_unix, "omens": omens, "salts": salts,
		"commits": commits, "recorded": recorded,
	}))


func _load_local() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or not data.has("omens"):
		return
	day_len = int(data.get("day_len", 120))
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


func world_day() -> int:
	if backend == "testnet":
		var d := int(web.get("day", 0))
		if d < DAYS and web.has("next_in") and seconds_to_next_day() == 0 and int(web.get("next_in", 1)) > 0:
			return d + 1   # the next day began since the last poll
		return d
	var now := Time.get_unix_time_from_system()
	if now < start_unix or day_len <= 0:
		return 0
	return mini(DAYS, int((now - start_unix) / day_len) + 1)


func seconds_to_next_day() -> int:
	if backend == "testnet":
		if not web.has("next_in"):
			return 0
		var left := int(web["next_in"]) - int(Time.get_unix_time_from_system() - web_stamp)
		return maxi(0, left)
	if world_day() >= DAYS:
		return 0
	var now := Time.get_unix_time_from_system()
	var next_start := start_unix + float(world_day()) * float(day_len)
	return maxi(0, int(ceil(next_start - now)))


## The revealed omen (index into Content.GOODS) of a day, or -1 while it is still sealed.
func omen(day: int) -> int:
	if day < 1 or day > DAYS or world_day() < day:
		return -1
	if backend == "testnet":
		var arr: Array = web.get("omens", [])
		return int(arr[day - 1]) if day - 1 < arr.size() else -1
	return int(omens[day - 1]) if has_season() else -1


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
	if backend != "testnet" or not recorded.has(day):
		return {}
	var counts: Dictionary = web.get("counts", {})
	var row: Array = counts.get(str(day), [])
	var total := 0
	for n in row:
		total += int(n)
	var idx: int = recorded[day]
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
	if day < 1 or day > DAYS:
		return []
	if backend == "testnet":
		var rates: Dictionary = web.get("rates", {})
		if not rates.has(str(day)) or not web.has("rate_ref"):
			return []
		var num := str(rates[str(day)]).to_int()
		var den := str(web["rate_ref"]).to_int()
		return [num, den] if num > 0 and den > 0 else []
	return [Game.decor_local_ppm(day), 1000000]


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


## Demo helper, local backend only: start the next world day right now.
func skip_wait() -> bool:
	if backend != "local" or world_day() >= DAYS:
		return false
	var target := world_day() + 1
	start_unix = Time.get_unix_time_from_system() - float(target - 1) * float(day_len)
	_save_local()
	updated.emit()
	return true


func backend_label() -> String:
	return Loc.p("Stellar testnet", "Stellar testnet") if backend == "testnet" else Loc.p("Local (simulado)", "Local (simulated)")


# ---------- testnet (web export) ----------

func use_testnet() -> bool:
	if not web_ready:
		return false
	backend = "testnet"
	web = {}
	_poll = 0.0
	refresh_web()
	return true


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
		updated.emit()


func web_error() -> String:
	return str(web.get("error", ""))
