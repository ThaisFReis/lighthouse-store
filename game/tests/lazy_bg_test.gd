extends SceneTree
## T-084: the big room pictures are loaded when shown, and only the visible one and the last two hidden ones stay in memory.
## Run: godot --headless --path game --script res://tests/lazy_bg_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _loaded(main) -> int:
	var n := 0
	for r in main.bg_src:
		if r.texture != null:
			n += 1
	return n

func _initialize() -> void:
	var game = root.get_node("Game")
	game.save_path = "user://test_save_lazybg.json"
	game.profile_path = "user://test_profile_lazybg.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save_lazybg.json"))   # a fresh start, whatever an earlier run saved
	game.reset(11)
	game.s["phase"] = "title"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "title"
	main._render()
	await process_frame
	check(main.title_bg.texture != null and _loaded(main) == 1, "at the start only the title picture is loaded (%d)" % _loaded(main))
	check(main.stock_bg.texture == null and main.dock_bg.texture == null and main.counter_bg.texture == null, "the rooms are not loaded yet")

	game.start_season(11)
	game.prologue_seen = true
	game.s["phase"] = "morning"
	var rooms := ["stock", "dock", "works", "vault", "term", "ledger", "shop", "stock"]
	var max_loaded := 0
	for room in rooms:
		main.morning_room = room
		main._render()
		await process_frame
		var shown = {"stock": main.stock_bg, "dock": main.dock_bg, "works": main.works_bg, "shop": main.shop_bg}.get(room, main.room_bgs.get(room))
		check(shown.visible and shown.texture != null, "%s: the picture of the room in view is loaded" % room)
		max_loaded = maxi(max_loaded, _loaded(main))
	check(max_loaded <= 1 + main.BG_WARM + 1, "at most the visible one, %d warm ones and the title one are loaded (peak %d)" % [main.BG_WARM, max_loaded])
	check(main.title_bg.texture == null or main._bg_warm.has(main.title_bg), "the title picture is dropped once the game is on")
	# going back to a room that was just left needs no reload (it is still warm)
	main.morning_room = "shop"
	main._render()
	await process_frame
	var shop_tex = main.shop_bg.texture
	main.morning_room = "stock"
	main._render()
	await process_frame
	main.morning_room = "shop"
	main._render()
	await process_frame
	check(main.shop_bg.texture == shop_tex, "the room just left is still loaded when the player comes back")

	# the stage backgrounds: one at a time, and the enlarged copy does not keep a picture that is gone
	game.s["phase"] = "night"
	game.s["night_choice"] = ""
	main._render()
	await process_frame
	check(main.counter_bg.visible and main.counter_bg.texture != null and main.bg_fill.texture == main.counter_bg.texture, "the night picture is loaded and shared with the fill")
	var night_path: String = main.counter_bg.texture.resource_path
	game.s["phase"] = "summary"
	main._render()
	await process_frame
	check(main.counter_bg.texture != null, "the summary has its picture")
	game.s["phase"] = "morning"
	main.morning_room = "stock"
	main._render()
	await process_frame
	var in_view = null
	for b in main.bg_src:
		if b.visible:
			in_view = b
	check(in_view != null and main.bg_fill.texture == in_view.texture, "in a room the fill is that room's picture")
	game.s["phase"] = "prologue"
	main._render()
	await process_frame
	check(not main.bg_fill.visible and main.bg_fill.texture == null, "with no room in view the fill holds no picture")
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	check(main.prologue_bg.texture == null, "the prologue picture is dropped outside the prologue")
	check(night_path != "", "the night picture had a path")
	print("lazy bg: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
