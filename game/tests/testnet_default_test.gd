extends SceneTree
## T-079: on the web, "Play" starts the testnet season by default; a saved game continues on the backend it was played
## on; and the game falls back to the local season when the contract stays silent.
## Run: godot --headless --path game --script res://tests/testnet_default_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_tnd.json"
	game.profile_path = "user://test_profile_tnd.cfg"
	loc.set_lang("en")
	game.start_season(3)
	check(game.saved_backend() == "local" and game.has_save(), "a local season: saved as local, can be continued")
	game.s.erase("backend")
	check(game.saved_backend() == "local", "a save from before the field is a local save")

	# a testnet save continues only on the page, in a season the contract still runs
	var fake := {"season": 4, "day": 1, "days": 7, "omens": [1, 1, 1, 1, 1, 1, 1], "commits": ["", "", "", "", "", "", ""], "auth": {"available": true, "checked": true, "mode": "pollar", "step": "authenticated"}}
	chain.backend = "testnet"
	chain.web = fake.duplicate(true)
	check(chain.testnet_ready(), "the contract has answered: ready")
	game.start_testnet_season()
	check(game.saved_backend() == "testnet" and int(game.s["chain_season"]) == 4, "a testnet season is saved as testnet, with its season number")
	check(not game.has_save(), "off the page (no bridge) a testnet save cannot be continued")
	chain.web_ready = true
	check(game.has_save(), "on the page, a testnet save of the running season can be continued")
	chain.web["season"] = 5
	check(game.season_ended() and not game.has_save(), "once the contract moved to another season, it cannot")
	chain.web_ready = false

	# the title: Play with a silent contract waits, then falls back to the local season
	game.reset(5)
	game.s["phase"] = "title"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.s["phase"] = "title"
	chain.backend = "testnet"
	chain.web = {}
	chain._testnet_since = Time.get_ticks_msec()
	main.use_testnet_choice = true
	check(not chain.testnet_ready(), "no answer from the contract yet")
	main._new_season()
	await process_frame
	check(game.s["phase"] == "title" and main.title_note != "", "Play before the contract answers: stays on the title with a note")
	check(main.find_child("TitleNote", true, false) != null, "and the note is on screen")
	chain._testnet_since = Time.get_ticks_msec() - 30000
	main._new_season()
	await process_frame
	check(game.s["phase"] == "prologue" and chain.backend == "local" and not main.use_testnet_choice, "silent for 25 s: the local season starts instead")
	check(game.saved_backend() == "local" and main.title_note == "", "and it is saved as local")

	# the contract answers: Play starts the testnet season
	game.s["phase"] = "title"
	chain.backend = "testnet"
	chain.web = fake.duplicate(true)
	main.use_testnet_choice = true
	main._new_season()
	await process_frame
	check(game.saved_backend() == "testnet" and game.s["phase"] == "prologue", "Play against an answering contract starts the testnet season")

	# Continue keeps the backend of the save
	game.s["phase"] = "title"
	chain.backend = "local"
	main.use_testnet_choice = false
	game.s["backend"] = "testnet"
	chain.web_ready = true
	chain.web = fake.duplicate(true)
	main._continue_saved()
	check(chain.backend == "testnet" and main.use_testnet_choice, "continuing a testnet save puts the game back on the testnet backend")
	chain.web_ready = false
	print("testnet default: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
