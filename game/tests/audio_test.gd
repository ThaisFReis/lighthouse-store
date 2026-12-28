extends SceneTree
## T-029: audio kit. Run: godot --headless --path game --script res://tests/audio_test.gd
## Files exist and load, loops are loops, the mute switch works, beds follow the phase, cues follow the state
## and any button gives a click. Nothing here writes to the real save or the real audio settings.
var failures := 0
var checks := 0


func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)


func _initialize() -> void:
	_run()


# autoloads are ready only after the first frame when a test runs as a script
func _run() -> void:
	await process_frame
	var game = root.get_node("Game")
	var sfx = root.get_node_or_null("Sfx")
	check(sfx != null, "the Sfx autoload is registered")
	if sfx == null:
		quit(1)
		return
	game.save_path = "user://test_save_audio.json"
	sfx.settings_path = "user://test_audio.cfg"
	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(sfx.settings_path)
	_files(sfx)
	_mute(sfx)
	_beds_and_cues(game, sfx)
	_buttons(sfx)
	_volume(sfx)
	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(sfx.settings_path)
	print("audio: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _volume(sfx) -> void:
	sfx.set_volume(0.4)
	check(is_equal_approx(sfx.volume, 0.4) and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.4)), "the menu level sets the master volume")
	sfx.set_volume(5.0)
	check(is_equal_approx(sfx.volume, 1.0), "never above full")
	sfx.set_volume(0.25)
	sfx.volume = 0.9
	sfx._load_settings()
	check(is_equal_approx(sfx.volume, 0.25), "the level is remembered")
	check("gull" in sfx.CUES and load(sfx.DIR + "gull.ogg") != null, "there is a gull")


func _files(sfx) -> void:
	for cue in sfx.CUES:
		var st = load(sfx.DIR + cue + ".ogg")
		check(st is AudioStreamOggVorbis, "cue %s loads as Ogg Vorbis" % cue)
		if st:
			var len: float = st.get_length()
			check(len > 0.03 and len < 3.5, "cue %s is a short sound (%.2f s)" % [cue, len])
	for bed in sfx.BEDS.values():
		for f in bed:
			var st = load(sfx.DIR + f + ".ogg")
			check(st is AudioStreamOggVorbis, "loop %s loads as Ogg Vorbis" % f)
			if st:
				var len: float = st.get_length()
				check(len >= 20.0 and len <= 40.0, "loop %s is long enough to not feel repetitive (%.1f s)" % [f, len])
	# the default is sound on: nothing is muted until the player asks
	check(not sfx.muted, "sound is on by default")


func _mute(sfx) -> void:
	sfx.set_muted(true, false)
	check(AudioServer.is_bus_mute(0), "mute silences the master bus")
	sfx.set_muted(false, false)
	check(not AudioServer.is_bus_mute(0), "unmute restores it")
	sfx.set_muted(true, true)
	var cf := ConfigFile.new()
	check(cf.load(sfx.settings_path) == OK and cf.get_value("audio", "muted", false) == true, "the mute choice is saved")
	sfx.set_muted(false, true)
	check(cf.load(sfx.settings_path) == OK and cf.get_value("audio", "muted", true) == false, "and the unmute too")


func _beds_and_cues(game, sfx) -> void:
	game.start_season(7)
	game.s["phase"] = "morning"
	game.s["cash"] = 50
	game.s["trust"] = 5
	game.changed.emit()
	check(sfx.bed == "day", "morning uses the day bed")
	sfx.last_cue = ""
	game.s["phase"] = "night"
	game.changed.emit()
	check(sfx.bed == "night", "night uses the night bed")
	check(sfx.last_cue == "night", "entering the night gives the night sting")
	game.s["phase"] = "broker"
	game.changed.emit()
	check(sfx.bed == "night", "the broker scene keeps the tense bed")
	sfx.last_cue = ""
	game.s["phase"] = "morning"
	game.changed.emit()
	check(sfx.bed == "day" and sfx.last_cue == "chime", "a new morning goes back to the day bed with a chime")
	# money and friendship on the same screen
	sfx._last_ms.clear()
	game.s["cash"] = 60
	game.changed.emit()
	check(sfx.last_cue == "coin", "more coins: coin cue")
	sfx._last_ms.clear()
	game.s["cash"] = 40
	game.changed.emit()
	check(sfx.last_cue == "buy", "fewer coins: buy cue")
	sfx._last_ms.clear()
	game.s["cust_idx"] = int(game.s.get("cust_idx", 0)) + 1
	game.changed.emit()
	check(sfx.last_cue == "swish", "a new customer with no money change: swish")
	# an unknown cue and a rapid repeat do nothing and do not crash
	sfx.last_cue = ""
	sfx.play("does_not_exist")
	check(sfx.last_cue == "", "an unknown cue is ignored")
	sfx._last_ms.clear()
	sfx.play("coin")
	sfx.last_cue = ""
	sfx.play("coin")
	check(sfx.last_cue == "", "the same cue twice within the minimum gap plays once")


func _buttons(sfx) -> void:
	var b := Button.new()
	root.add_child(b)
	sfx._last_ms.clear()
	sfx.last_cue = ""
	b.pressed.emit()
	check(sfx.last_cue == "click", "any button added to the tree clicks when pressed")
	b.queue_free()
