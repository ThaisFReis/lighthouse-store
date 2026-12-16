extends SceneTree
## T-012: 3-day term vault with early-withdrawal penalty. Run: godot --headless --path game --script res://tests/term_test.gd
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
	check(is_equal_approx(content.TERM_RATE, 0.035) and content.TERM_DAYS == 3, "3 days at 3.5% a day")
	check(absf(100.0 * pow(1.0 + content.TERM_RATE, content.TERM_DAYS) - 110.87) < 0.01, "100 becomes 110.87 over the term")
	# maturity
	game.start_season(100000, 4)
	game.dev_set_cash(100)
	check(not game.term_deposit(0) and not game.term_deposit(101), "rejects zero and more than cash")
	check(game.term_deposit(100) and game.s["cash"] == 0 and game.term_total() == 100, "deposit moves cash into the term vault")
	check(game.s["concepts"].get("liquidity", "") == "seen", "liquidity concept seen at the first deposit")
	_day(game)
	_day(game)
	check(game.s["cash"] == 0 and game.s["terms"].size() == 1, "still locked after two days")
	_day(game)
	check(game.s["cash"] == 110 and game.term_total() == 0, "paid out whole coins at maturity (%d)" % game.s["cash"])
	check(game.s["concepts"].get("liquidity", "") == "lived", "liquidity lived at maturity")
	# early withdrawal
	game.start_season(100000, 4)
	game.dev_set_cash(40)
	game.term_deposit(40)
	_day(game)
	var fund_before: int = game.work_progress("quay") - content.VILLAGER_DAILY
	check(game.term_withdraw(0), "early withdrawal works")
	check(game.s["cash"] == 40, "early withdrawal returns exactly the principal (INV-05)")
	check(game.work_progress("quay") == fund_before + content.VILLAGER_DAILY + 1, "forfeited yield (1) went to the village works (%d)" % game.work_progress("quay"))
	check(game.term_total() == 0 and not game.term_withdraw(0), "term gone, nothing left to withdraw")
	var seen := false
	for n in game.s["notebook"]:
		if n["id"] == "liquidity_early":
			seen = true
	check(seen, "notebook entry on liquidity after an early exit")
	# principal is never lost on any day
	for d in 3:
		game.start_season(100000, 4)
		game.dev_set_cash(50)
		game.term_deposit(50)
		for i in d:
			_day(game)
		if game.term_total() > 0:
			game.term_withdraw(0)
		check(game.s["cash"] >= 50, "principal intact when leaving after %d days" % d)
	# open term at the end of the season is paid at its accrued value, no penalty
	game.start_season(100000, 4)
	game.dev_jump(7)
	game.dev_set_cash(100)
	game.term_deposit(100)
	game.s["phase"] = "summary"
	game.next_day()
	check(game.s["phase"] == "epilogue" and game.s["cash"] >= 103 and game.term_total() == 0, "season end pays an open term (%d)" % game.s["cash"])
	# save round trip and old save
	game.start_season(100000, 4)
	game.dev_set_cash(30)
	game.term_deposit(30)
	game.save_game()
	check(game.load_game() and game.term_total() == 30, "terms survive save/load")
	var old: Dictionary = game.s.duplicate(true)
	old.erase("terms")
	game.s = old
	game.save_game()
	check(game.load_game() and game.term_total() == 0, "old save migrates")
	print("term: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
