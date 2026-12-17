extends SceneTree
## T-013: group pot "Vaquinha do farol". Run: godot --headless --path game --script res://tests/pot_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _day(game) -> void:
	game.s["phase"] = "summary"
	game.next_day()

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	check(is_equal_approx(content.POT_DIVIDEND, 0.02) and is_equal_approx(content.POT_EXIT_FEE, 0.2) and is_equal_approx(content.POT_MAX_SHARE, 0.5), "2% a day dividend, 20% exit fee, half-cost cap")
	# the cap: half of each work's cost per player
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	check(game.pot_room("quay") == 15 and game.pot_room("bakery") == 20 and game.pot_room("school") == 25 and game.pot_room("lantern") == 30, "room is half the cost")
	check(not game.pot_contribute("quay", 0) and not game.pot_contribute("quay", 101), "rejects zero and more than cash")
	check(not game.pot_contribute("quay", 16), "rejects more than the cap")
	check(game.pot_contribute("quay", 10) and game.pot_room("quay") == 5, "cap is shared across contributions")
	check(game.pot_contribute("quay", 5) and game.pot_room("quay") == 0 and not game.pot_contribute("quay", 1), "cap reached")
	check(not game.work_built("quay"), "the cap means the player alone cannot finish a work")
	check(game.s["concepts"].get("cooperation", "") == "seen", "cooperation seen at the first contribution")
	# goal met only with the villagers: 15 locked + 6 a day reaches 30 on day 4
	for i in 6:
		_day(game)
	check(game.s["day"] == 7 and game.work_built("quay"), "the villagers finished the quay")
	game.s["phase"] = "summary"
	game.next_day()
	# 15 locked on day 1: 6 days x 2% = 12% -> 1.8 -> 2
	check(game.s["phase"] == "epilogue" and game.s["cash"] == 85 + 15 + 2 and game.pot_total() == 0, "principal plus dividend on the last day (%d)" % game.s["cash"])
	check(game.s["concepts"].get("cooperation", "") == "lived", "cooperation lived when the goal is met")
	# goal missed: the villagers never reach the lantern, principal back, no dividend
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.pot_contribute("lantern", 30)
	for i in 6:
		_day(game)
	game.s["phase"] = "summary"
	game.next_day()
	check(game.s["cash"] == 100 and not game.work_built("lantern"), "goal missed: principal back (%d)" % game.s["cash"])
	var missed := false
	for n in game.s["notebook"]:
		if n["id"] == "coop_missed":
			missed = true
	check(missed, "notebook entry when the goal is missed")
	# early exit: principal minus 20%, the fee goes to the works
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.pot_contribute("quay", 15)
	check(game.work_progress("quay") == 15, "contribution is progress")
	check(game.pot_exit(0), "early exit")
	check(game.s["cash"] == 85 + 12, "got back principal minus 20%% (%d)" % game.s["cash"])
	check(game.work_progress("quay") == 3, "progress is the fee only (%d)" % game.work_progress("quay"))
	check(game.pot_total() == 0 and not game.pot_exit(0), "pot gone")
	var seen := false
	for n in game.s["notebook"]:
		if n["id"] == "coop_early":
			seen = true
	check(seen, "notebook entry on leaving the group")
	# INV-05: apart from the documented fee, holding to the end never returns less than the principal
	for d in [1, 3, 5]:
		game.start_season(100000, 8)
		game.dev_jump(d)
		game.dev_set_cash(50)
		game.pot_contribute("school", 25)
		game.dev_jump(7)
		game.s["phase"] = "summary"
		game.next_day()
		check(game.s["cash"] >= 50, "held to the end from day %d: never below the principal" % d)
	# save round trip, old save
	game.start_season(100000, 8)
	game.dev_set_cash(30)
	game.pot_contribute("quay", 15)
	game.save_game()
	check(game.load_game() and game.pot_total() == 15, "pots survive save/load")
	var old: Dictionary = game.s.duplicate(true)
	old.erase("pots")
	game.s = old
	game.save_game()
	check(game.load_game() and game.pot_total() == 0, "old save migrates")
	print("pot: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
