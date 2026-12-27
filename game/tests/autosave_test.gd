extends SceneTree
## T-093: the game saves by itself and nothing is lost by going back, reloading or a broken file; "sent" is only said
## when the chain has the result; a sealed omen breaks nothing.
## Run: godot --headless --path game --script res://tests/autosave_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _texts(n: Node) -> String:
	var out := ""
	if n is Label or n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_auto.json"
	game.profile_path = "user://test_profile_auto.cfg"
	for f in [game.save_path, game.save_path + ".bak", game.save_path + ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	root.get_node("Loc").set_lang("pt")

	# every change is on disk at once
	game.start_season(3)
	game.s["phase"] = "morning"
	game.commit()
	game.s["cash"] = 123
	game.commit()
	check(game.load_game() and game.s["cash"] == 123, "a change is saved as soon as it is made")
	check(FileAccess.file_exists(game.save_path + ".bak"), "the save before the last one is kept")
	var f := FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string("{\"stock\": {\"bre")
	f.close()
	game.s = {}
	check(game.load_game() and game.s.has("stock"), "a save cut in half falls back to its copy")

	# going back to the start, or a sign-in gate, keeps the point of the day, also after a reload
	game.start_season(3)
	game.s["phase"] = "afternoon"
	game.commit()
	game.go_title()
	game.s = {}
	game.load_game()
	game.resume()
	check(game.s["phase"] == "afternoon", "Back to the start, reload, Continue: the same point (%s)" % game.s["phase"])
	game.go_title()
	game.go_title()
	game.resume()
	check(game.s["phase"] == "afternoon", "going back twice does not forget it")
	game.park_for_login()
	game.commit()   # the market may save while the sign-in is open
	game.s = {}
	game.load_game()
	game.resume()
	check(game.s["phase"] == "afternoon", "parked for sign-in, reload, Continue: the same point (%s)" % game.s["phase"])

	# Play asks before it replaces a saved game
	game.go_title()
	main.title_confirm_new = false
	main._render()
	await process_frame
	var before: int = game.s["season_id"]
	main._play_pressed()
	await process_frame
	check(game.s["phase"] == "title" and game.s["season_id"] == before, "the first press of Play changes nothing")
	check(_texts(main).contains("apaga o jogo salvo"), "and says what it would replace")
	main._play_pressed()
	await process_frame
	check(game.s["phase"] != "title", "the second press starts the new game")

	# a result is only "sent" when the chain has it
	chain.backend = "testnet"
	chain.web = {"season": 1, "day": 1, "contract": "C"}
	game.start_testnet_season()
	game.s["phase"] = "epilogue"
	check(game.share_marks(), "sharing is accepted")
	var box: Control = main._share_box()
	check(_texts(box).contains("Enviando") and not _texts(box).contains("Resultado enviado"), "while the chain does not have it: sending")
	check(not game.share_marks(), "not asked twice while it is on its way")
	chain.web["marks_failed"] = true
	var box2: Control = main._share_box()
	check(_texts(box2).contains("não foi aceito") and not _texts(box2).contains("Resultado enviado"), "a refused result says so")
	check(game.share_marks(), "and can be asked again")
	chain.web["marks_failed"] = false
	chain.web["marks_done"] = true
	var box3: Control = main._share_box()
	check(_texts(box3).contains("Resultado enviado"), "on the chain: sent")
	box.free()
	box2.free()
	box3.free()

	# the choice counts come back after a reload (the page knows what this player played)
	chain.recorded = {}
	chain.web["played"] = {"1": 1}
	chain.web["counts"] = {"1": [2, 5, 0, 0]}
	check(chain.choice_stats(1).get("same", -1) == 5, "counts after a reload")

	# a night whose omen is still sealed: no error, and the choices that need it wait
	chain.web = {"season": 1, "day": 1, "contract": "C", "omens": [-1, -1, -1, -1, -1, -1, -1]}
	game.start_testnet_season()
	check(game.scarce_good() == "", "the omen is unknown")
	check(content.scarce_name("") != "", "there is a name to show meanwhile")
	game.s["phase"] = "night"
	game.night_text()
	var open := 0
	for c in game.night_choices():
		if c["enabled"]:
			open += 1
	check(open >= 1, "there is always something to choose")
	check(not game.night_choices()[0]["enabled"], "selling the scarce good waits for the omen")
	game.choose(game.night_choices()[0]["id"])
	check(game.s["night_choice"] == "", "a waiting choice cannot be taken")
	chain.use_local()

	# a new game withdraws the offers of the old one
	game.start_season(3)
	game.s["mk"] = {"contract": "CM", "posting": {}, "taking": {}, "n": 1, "mine": {"4": {"side": 0, "good": "bread", "qty": 1, "unit": 5, "held": {}, "cancel": false}}}
	check(load("res://scripts/quay_market.gd").offers_to_withdraw() == ["4"], "open offers are withdrawn before the save is replaced")

	for f2 in [game.save_path, game.save_path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f2))
	print("autosave: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
