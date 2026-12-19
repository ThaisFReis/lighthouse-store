extends SceneTree
## T-057: two decorations never hang on top of each other. Pieces that share a spot are a choice: the player picks
## which one is shown (the newest one is shown first). Hiding changes nothing but the picture: ownership, bonuses and the
## save stay as they are; the choice lives in the profile file.
## Run: godot --headless --path game --script res://tests/decor_overlap_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _shown_pairs_overlap(game, content) -> String:
	var ids: Array = content.piece_ids()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if game.piece_shown(ids[i]) and game.piece_shown(ids[j]) and content.pieces_overlap(ids[i], ids[j]):
				return "%s and %s" % [ids[i], ids[j]]
	return ""

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_overlap.json"
	game.profile_path = "user://test_profile_overlap.cfg"
	DirAccess.remove_absolute(game.profile_path)
	game.load_profile()
	game.reset(11)

	var ids: Array = content.piece_ids()
	check(ids.size() == 11, "eleven pieces: six to buy and five from the pack")
	check(content.pieces_overlap("painting", "pack_plaque"), "the painting and the plaque share a spot")
	check(content.pieces_overlap("clock", "pack_mural"), "the clock and the mural share a spot")
	check(content.pieces_overlap("lights", "pack_lanterns"), "the lights and the lanterns share a spot")
	check(not content.pieces_overlap("rug", "pack_ledge"), "the rug and the ledge do not")
	check(not content.pieces_overlap("rug", "rug"), "a piece does not overlap itself")
	check(content.pieces_overlap("clock", "pack_mural") == content.pieces_overlap("pack_mural", "clock"), "overlap is symmetric")

	# nothing owned: nothing shown
	check(game.piece_conflicts("painting").is_empty(), "no conflict with nothing owned")
	check(not game.piece_shown("painting"), "an unowned piece is not shown")
	check(not game.place_piece("painting"), "an unowned piece cannot be placed")

	# buy the painting: shown; then the pack arrives: the pack wins the spot, the painting is kept but hidden
	game.s["cash"] = 100000
	game.s["decor"]["painting"] = true
	check(game.place_piece("painting"), "the painting is placed")
	check(game.piece_shown("painting"), "the painting is shown")
	var trust_before: int = int(game.s["trust"])
	game.pack_s1 = true
	for p in content.PACK_S1:
		game.place_piece(p["id"])
	check(game.piece_shown("pack_plaque") and game.piece_shown("pack_banner"), "the pack pieces are shown")
	check(not game.piece_shown("painting"), "the painting gives way to the pack")
	check(game.decor_owned("painting"), "the painting is still owned")
	check(game.piece_conflicts("painting").has("pack_plaque") and game.piece_conflicts("painting").has("pack_banner"), "the painting knows what it shares a spot with")
	check(int(game.s["trust"]) == trust_before, "hiding changes no number")
	check(_shown_pairs_overlap(game, content) == "", "no two shown pieces overlap: " + _shown_pairs_overlap(game, content))

	# the player chooses the painting back: the plaque and the banner are the ones that give way
	check(game.place_piece("painting"), "choosing the painting")
	check(game.piece_shown("painting"), "the painting is shown again")
	check(not game.piece_shown("pack_plaque") and not game.piece_shown("pack_banner"), "the plaque and the banner give way")
	check(game.piece_shown("pack_lanterns") and game.piece_shown("pack_mural") and game.piece_shown("pack_ledge"), "pieces elsewhere stay")
	check(game.has_pack(), "the pack is still owned")
	check(_shown_pairs_overlap(game, content) == "", "still no overlap: " + _shown_pairs_overlap(game, content))

	# every piece owned, placed in any order: never two on the same spot
	for d in content.DECOR:
		game.s["decor"][d["id"]] = true
	for round in 3:
		for id in ids:
			game.place_piece(id)
			check(game.piece_shown(id), "the piece just placed is shown: " + id)
			check(_shown_pairs_overlap(game, content) == "", "no overlap after placing " + id + ": " + _shown_pairs_overlap(game, content))
		ids.reverse()

	# the choice is kept in the profile file, not in the season save
	game.place_piece("clock")
	var off_before: Array = game.decor_off.duplicate()
	check(off_before.has("pack_mural"), "the mural gave way to the clock")
	game.decor_off = []
	game.load_profile()
	check(game.decor_off == off_before, "the choice is read back from the profile")
	check(not game.s.has("decor_off"), "the season save has no new key")

	# the screens: only the shown pieces hang in the shop; the panel offers a switch where two share a spot
	var keep_off: Array = game.decor_off.duplicate()
	var keep_decor: Dictionary = game.s["decor"].duplicate()
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.pack_s1 = true
	game.prologue_seen = true
	game.tutorial_seen = true
	game.decor_off = keep_off
	game.s["decor"] = keep_decor
	game.s["phase"] = "morning"
	main._render()
	main._go_room("shop")
	await process_frame
	await process_frame
	for id in ids:
		var node = main.find_child("Decor_" + id, true, false)
		check((node != null) == game.piece_shown(id), "hangs in the shop only when shown: %s (node %s, shown %s, off %s)" % [id, node != null, game.piece_shown(id), game.decor_off])
	main._open_morning_panel("decor")
	await process_frame
	var btn = main.find_child("DecorShow_pack_mural", true, false)
	check(btn != null, "the mural has a switch (it shares a spot with the clock)")
	check(main.find_child("DecorShow_rug", true, false) == null, "the rug shares nothing, so no switch")
	check(main.find_child("DecorShow_clock", true, false) != null, "the clock has a switch too")
	if btn != null:
		check(not btn.disabled, "the hidden mural can be chosen")
		btn.pressed.emit()
		await process_frame
		await process_frame
		for id in ids:
			check((main.find_child("Decor_" + id, true, false) != null) == game.piece_shown(id), "after the switch the shop follows: " + id)
		check(game.piece_shown("pack_mural") and not game.piece_shown("clock"), "pressing it swaps the mural in")
	print("decor_overlap_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
