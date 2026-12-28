extends Node
## Audio for the whole game (T-029): button clicks, cues for money, friendship, customers and phases, and
## two looping beds (music and sea ambience). It hooks in through the scene tree and `Game.changed`, so no
## screen has to call it. M mutes or unmutes everywhere; the choice is kept in user://audio.cfg.
## Every file in res://assets/audio/ is synthesised by scripts/make_audio.py (no third-party audio).

const DIR := "res://assets/audio/"
const CUES := ["click", "coin", "buy", "error", "chime", "swish", "night", "heart", "gull"]
const BEDS := {"day": ["music_day", "amb_sea"], "night": ["music_night", "amb_night"]}
const CUE_DB := {"click": -15.0, "coin": -3.0, "buy": -4.0, "error": -5.0, "chime": -4.0, "swish": -9.0, "night": -3.0, "heart": -5.0, "gull": -10.0}
const MUSIC_DB := -14.0
const AMBIENCE_DB := -9.0
const SILENT_DB := -60.0
const MIN_GAP_MS := 60

var muted := false
var volume := 0.7        # the player's level, 0 to 1, set in the menu
var settings_path := "user://audio.cfg"
## The last cue and bed requested, so tests and a curious human can see what the game decided to play.
var last_cue := ""
var bed := ""

var _cues := {}
var _pool: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _ambience := AudioStreamPlayer.new()
var _last_ms := {}
var _snap := {}
var _tweens := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for cue in CUES:
		var st = load(DIR + cue + ".ogg")
		if st:
			_cues[cue] = st
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for p in [_music, _ambience]:
		p.volume_db = SILENT_DB
		add_child(p)
	_load_settings()
	get_tree().node_added.connect(_on_node_added)
	Game.changed.connect(_on_game_changed)
	_on_game_changed()


## Lets go of every stream and tween so the engine exits without leaked resources (gate G5 treats that as an error).
func _exit_tree() -> void:
	for tw in _tweens.values():
		if tw is Tween and tw.is_valid():
			tw.kill()
	_tweens.clear()
	for p in _pool + [_music, _ambience]:
		p.stop()
		p.stream = null
	_cues.clear()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		set_muted(not muted)
		if not muted:
			play("click")


## Headless runs (tests, gates, exports) use the Dummy audio driver, which keeps playbacks alive until exit and
## makes the engine report leaked resources. There is nothing to hear there, so only the state is tracked.
func _can_play() -> bool:
	return AudioServer.get_driver_name() != "Dummy"


func set_muted(value: bool, persist := true) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)
	if persist:
		_save_settings()


func set_volume(value: float, persist := true) -> void:
	volume = clampf(snappedf(value, 0.05), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	if persist:
		_save_settings()


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "muted", muted)
	cf.set_value("audio", "volume", volume)
	cf.save(settings_path)


func _load_settings() -> void:
	var cf := ConfigFile.new()
	var found := cf.load(settings_path) == OK
	set_volume(float(cf.get_value("audio", "volume", 0.7)) if found else 0.7, false)
	if found:
		set_muted(bool(cf.get_value("audio", "muted", false)), false)


## Plays a cue by name. Unknown names and rapid repeats of the same cue are ignored.
func play(cue: String, delay := 0.0) -> void:
	if not _cues.has(cue):
		return
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play.bind(cue))
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(cue, -1000)) < MIN_GAP_MS:
		return
	_last_ms[cue] = now
	last_cue = cue
	if not _can_play():
		return
	var player: AudioStreamPlayer = _pool[0]
	for p in _pool:
		if not p.playing:
			player = p
			break
	player.stream = _cues[cue]
	player.volume_db = float(CUE_DB.get(cue, -5.0))
	player.play()


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_on_button_pressed):
		node.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play("click")


func _bed_for(phase: String) -> String:
	return "night" if phase in ["night", "broker"] else "day"


func _on_game_changed() -> void:
	var st: Dictionary = Game.s
	if st.is_empty():
		return
	var phase := str(st.get("phase", "title"))
	_set_bed(_bed_for(phase))
	var key := "%s/%s" % [st.get("season_id", ""), st.get("day", 0)]
	var now := {"key": key, "phase": phase, "cash": int(st.get("cash", 0)), "trust": int(st.get("trust", 0)), "cust": int(st.get("cust_idx", 0))}
	if not _snap.is_empty():
		if _snap["key"] == key and _snap["phase"] == phase:
			_cues_for_change(now)
		elif _snap["phase"] != phase:
			match phase:
				"night":
					play("night")
				"morning":
					play("chime")
					play("gull", 0.9)
				"afternoon":
					play("gull")
				"epilogue":
					play("chime")
	_snap = now


func _cues_for_change(now: Dictionary) -> void:
	var moved := false
	if now["cash"] > _snap["cash"]:
		play("coin")
		moved = true
	elif now["cash"] < _snap["cash"]:
		play("buy")
		moved = true
	if now["trust"] > _snap["trust"]:
		play("heart", 0.18 if moved else 0.0)
		moved = true
	elif now["trust"] < _snap["trust"]:
		play("error", 0.18 if moved else 0.0)
		moved = true
	if not moved and now["cust"] != _snap["cust"]:
		play("swish")


func _set_bed(name: String) -> void:
	if name == bed:
		return
	bed = name
	var files: Array = BEDS[name]
	_crossfade(_music, files[0], MUSIC_DB)
	_crossfade(_ambience, files[1], AMBIENCE_DB)


## Fades the current loop out, swaps the stream and fades the new loop in.
func _crossfade(player: AudioStreamPlayer, file: String, target_db: float) -> void:
	if not _can_play():
		return
	var stream = load(DIR + file + ".ogg")
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	if _tweens.has(player) and _tweens[player].is_valid():
		_tweens[player].kill()
	var tw := create_tween()
	_tweens[player] = tw
	if player.playing:
		tw.tween_property(player, "volume_db", SILENT_DB, 0.8)
	tw.tween_callback(func():
		player.stream = stream
		player.play())
	tw.tween_property(player, "volume_db", target_db, 1.6).from(SILENT_DB)
