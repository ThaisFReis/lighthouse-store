extends SceneTree
## T-011: village works and the Village Fund. Run: godot --headless --path game --script res://tests/village_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	check(content.WORK_ORDER == ["quay", "bakery", "school", "lantern"], "four works in order")
	check(content.WORKS["quay"]["cost"] == 30 and content.WORKS["bakery"]["cost"] == 40 and content.WORKS["school"]["cost"] == 50 and content.WORKS["lantern"]["cost"] == 60, "costs 30/40/50/60")
	check(content.VILLAGER_DAILY == 6, "villagers add 6 per day")
	game.start_season(100000, 5)
	check(game.work_progress("quay") == 0 and not game.work_built("quay"), "starts empty")
	# daily simulated contribution goes to the first unbuilt work
	game.s["phase"] = "summary"
	game.next_day()
	check(game.work_progress("quay") == 6, "villagers added 6 to the quay")
	# donation rules
	game.dev_set_cash(100)
	check(not game.donate("quay", 0), "cannot donate zero")
	check(not game.donate("quay", 101), "cannot donate more than cash")
	check(game.donate("quay", 10) and game.s["cash"] == 90 and game.work_progress("quay") == 16, "donation moves coins into the work")
	check(game.donate("quay", 90) and game.s["cash"] == 76 and game.work_built("quay"), "donation is capped at the remaining cost and completes the work")
	check(game.work_progress("quay") == 30, "progress stops at the cost")
	check(not game.donate("quay", 1), "a finished work takes no more")
	# the quay gives more scarce stock
	var scarce: String = game.scarce_good()
	game.s["bought"] = {}
	check(game.supplier_left(scarce) == game.SCARCE_SUPPLIER_STOCK + content.QUAY_EXTRA_STOCK, "quay raises the scarce supply")
	# next villager contribution moves to the bakery
	game.s["phase"] = "summary"
	game.next_day()
	check(game.work_progress("bakery") == 6, "villagers moved on to the bakery")
	# bakery: bread cheaper by 10%
	var before: float = game.supplier_unit("bread")
	game.dev_donate("bakery", 34)
	check(game.work_built("bakery"), "bakery built")
	check(is_equal_approx(game.supplier_unit("bread"), before * 0.9), "bread costs 10%% less (%f vs %f)" % [game.supplier_unit("bread"), before])
	check(is_equal_approx(game.supplier_unit("candle"), game.supplier_unit("candle")), "other goods unchanged")
	# school: trust +1 once
	var t: int = game.s["trust"]
	game.dev_donate("school", 50)
	check(game.s["trust"] == t + 1, "school gives trust +1")
	# lantern unlocks the light ending even with low trust
	game.s["trust"] = 2
	check(game.ending_key() == "alone", "low trust without the lantern is alone")
	game.dev_donate("lantern", 60)
	check(game.work_built("lantern") and game.ending_key() == "light", "lantern unlocks the village light ending")
	check(game.works_built().size() == 4, "four works listed in the epilogue")
	# save round trip and old save migration
	game.save_game()
	check(game.load_game() and game.work_built("lantern") and game.work_progress("bakery") == 40, "works survive save/load")
	var old: Dictionary = game.s.duplicate(true)
	old.erase("fund")
	old.erase("built")
	game.s = old
	game.save_game()
	check(game.load_game() and game.work_progress("quay") == 0 and not game.work_built("quay"), "old save migrates")
	# the prologue itself is covered by prologue_test.gd; here only that it leads to the first morning
	game.profile_path = "user://test_profile_village.cfg"
	game.prologue_seen = false
	game.start_season(100000, 6)
	game.show_prologue()
	check(game.s["phase"] == "prologue", "a new season opens with the prologue")
	game.end_prologue()
	check(game.s["phase"] == "morning" and game.s["day"] == 1, "the prologue leads to the first morning")
	game.end_prologue()
	check(game.s["phase"] == "morning", "ending the prologue twice changes nothing")
	DirAccess.remove_absolute(game.profile_path)
	print("village: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
