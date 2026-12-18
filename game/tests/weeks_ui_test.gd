extends SceneTree
## T-041: the epilogue offers "The lighthouse goes on" until day 21; the HUD counts to 21.
## Run: godot --headless --path game --script res://tests/weeks_ui_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_weeksui.json"
	game.profile_path = "user://test_profile_weeksui.cfg"
	game.reset(11)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.start_season(11)
	game.prologue_seen = true
	loc.set_lang("en")
	game.dev_jump(3)
	main._render()
	await process_frame
	check((main.hud_day_title.text.contains("of 21") or main.hud_day_title.text.contains("/21")), "the HUD counts to 21 (%s)" % main.hud_day_title.text)
	# the epilogue of chapter 1 offers to go on
	game.s["day"] = 7
	game.s["phase"] = "epilogue"
	main._render()
	await process_frame
	var go = main.find_child("ContinueStory", true, false)
	check(go != null, "the epilogue of chapter 1 offers to go on")
	if go != null:
		go.pressed.emit()
		await process_frame
		check(game.s["day"] == 8 and game.s["phase"] == "morning", "pressing it opens day 8")
		check(main.hud_day_title.text.contains("8"), "the HUD shows day 8 (%s)" % main.hud_day_title.text)
	# the end of the story has no continue button
	game.s["day"] = 21
	game.s["phase"] = "epilogue"
	main._render()
	await process_frame
	check(main.find_child("ContinueStory", true, false) == null, "no continue button after day 21")
	for f in ["user://test_save_weeksui.json", "user://test_profile_weeksui.cfg"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("weeks ui: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
