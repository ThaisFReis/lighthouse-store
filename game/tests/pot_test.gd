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
	check(is_equal_approx(content.POT_DIVIDEND, 0.05) and is_equal_approx(content.POT_EXIT_FEE, 0.2), "5% a day dividend, 20% exit fee")
	# goal met: the contribution counts toward the work, the work gets built, dividend on the last day
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	check(not game.pot_contribute("bakery", 0) and not game.pot_contribute("bakery", 101), "rejects zero and more than cash")
	check(game.pot_contribute("bakery", 40), "contribute the whole bakery on day 1")
	check(game.s["cash"] == 60 and game.work_built("bakery") and game.pot_total() == 40, "cash locked, work built by the pot")
	check(game.s["concepts"].get("cooperation", "") == "seen", "cooperation seen at the first contribution")
	check(not game.pot_contribute("bakery", 5), "a built work takes no more")
	game.dev_jump(7)
	game.s["phase"] = "summary"
	game.next_day()
	# 40 locked on day 1: 6 days x 5% = 30% -> +12
	check(game.s["phase"] == "epilogue" and game.s["cash"] == 60 + 40 + 12 and game.pot_total() == 0, "principal plus dividend on the last day (%d)" % game.s["cash"])
	check(game.s["concepts"].get("cooperation", "") == "lived", "cooperation lived when the goal is met")
	# goal missed: principal back, no dividend
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.pot_contribute("lantern", 20)
	game.dev_jump(7)
	game.s["phase"] = "summary"
	game.next_day()
	check(game.s["cash"] == 100 and not game.work_built("lantern"), "goal missed: principal back (%d)" % game.s["cash"])
	# early exit: principal minus 20%, the fee goes to the works
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.pot_contribute("quay", 20)
	check(game.work_progress("quay") == 20, "contribution is progress")
	check(game.pot_exit(0), "early exit")
	check(game.s["cash"] == 80 + 16, "got back principal minus 20%% (%d)" % game.s["cash"])
	check(game.work_progress("quay") == 4, "progress is the fee only (%d)" % game.work_progress("quay"))
	check(game.pot_total() == 0 and not game.pot_exit(0), "pot gone")
	var seen := false
	for n in game.s["notebook"]:
		if n["id"] == "coop_early":
			seen = true
	check(seen, "notebook entry on leaving the group")
	# INV-05: apart from the documented fee, no path returns less than the principal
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
	game.pot_contribute("quay", 30)
	game.save_game()
	check(game.load_game() and game.pot_total() == 30, "pots survive save/load")
	var old: Dictionary = game.s.duplicate(true)
	old.erase("pots")
	game.s = old
	game.save_game()
	check(game.load_game() and game.pot_total() == 0, "old save migrates")
	print("pot: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
