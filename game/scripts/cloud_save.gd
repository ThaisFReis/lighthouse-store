extends RefCounted
## The account's saved game (T-094, DEC-053). With a signed-in account the run is also written to the `world` contract,
## compressed and readable by anyone, when the day moves on and when the player goes back to the start. Another device
## signed into the same account is offered it. Guests keep the game on this device only: their key lives here too.

const MAX_BYTES := 16384   # the contract's limit

static var _read_data := ""
static var _read_game: Dictionary = {}


static func pack() -> PackedByteArray:
	var d: Dictionary = Game.s.duplicate(true)
	if typeof(d.get("town")) == TYPE_DICTIONARY:
		d["town"].erase("pending")   # asked with this device's key: another device could not ask about it
	d["profile"] = {"pack_s1": Game.pack_s1, "prologue_seen": Game.prologue_seen, "tutorial_seen": Game.tutorial_seen}
	return JSON.stringify(d).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)


## The run inside the account's bytes, or {} when there is none or they are not a save.
static func _unpack(data: String) -> Dictionary:
	if data == _read_data:
		return _read_game
	_read_data = data
	_read_game = {}
	var raw := Marshalls.base64_to_raw(data) if data != "" else PackedByteArray()
	if raw.size() < 2 or raw[0] != 0x1f or raw[1] != 0x8b:
		return _read_game
	var json := JSON.new()
	if json.parse(raw.decompress_dynamic(400000, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()) == OK:
		var d = json.data
		if typeof(d) == TYPE_DICTIONARY and d.has("stock"):
			_read_game = d
	return _read_game


## Whether a run belongs to the season the contract is playing now.
static func _current(run: Dictionary) -> bool:
	return str(run.get("backend", "local")) == "testnet" and int(run.get("chain_season", 0)) == Chain.season() \
		and str(run.get("chain_contract", "")) == Chain.contract_id()


## The account's run, when it is one to offer on this device: there is none here, or the account's is further on.
static func offer() -> Dictionary:
	if not Chain.cloud_ready():
		return {}
	var run := _unpack(Chain.cloud_data())
	if run.is_empty() or not _current(run):
		return {}
	var mine: bool = str(Game.s.get("owner", "")) in ["", Chain.player_address()]
	if mine and Game.s.has("point") and _current(Game.s) and float(Game.s.get("progress_at", 0)) >= float(run.get("progress_at", 0)):
		return {}
	return run


## Sends the run when it reached a new point. Called before each save.
static func push() -> void:
	if not Chain.cloud_ready() or not Game.s.has("point") or not _current(Game.s):
		return
	var me := Chain.player_address()
	if not str(Game.s.get("owner", "")) in ["", me]:
		return   # another account's game
	if not offer().is_empty():
		return   # the account has a later one: the player has not chosen yet
	var point := "%s|%s|%s|%s" % [me, Game.s.get("season_id", 0), Game.s["point"], Game.s["phase"] == "title"]
	if point == Game.cloud_point:
		return
	Game.s["owner"] = me
	var bytes := pack()
	if bytes.size() <= MAX_BYTES:
		Game.cloud_point = point
		Chain.cloud_put(Marshalls.raw_to_base64(bytes))


## Replaces this device's run with the account's and goes on from where it was.
static func take() -> bool:
	var run := offer().duplicate(true)
	if run.is_empty():
		return false
	var profile: Dictionary = run.get("profile", {})
	run.erase("profile")
	Game.s = run
	Game.save_game()
	Game.load_game()   # the same reading of numbers and older fields as any saved game
	Game.pack_s1 = Game.pack_s1 or bool(profile.get("pack_s1", false))
	Game.prologue_seen = Game.prologue_seen or bool(profile.get("prologue_seen", false))
	Game.tutorial_seen = Game.tutorial_seen or bool(profile.get("tutorial_seen", false))
	Game.save_profile()
	Game.s["owner"] = Chain.player_address()
	Chain.recorded = {}
	Game.resume()
	return true
