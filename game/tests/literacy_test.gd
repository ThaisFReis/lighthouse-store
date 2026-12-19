extends SceneTree
## T-061 (DEC-047): the figure a money screen shows before a choice is the figure the game applies afterwards.
## Run: godot --headless --path game --script res://tests/literacy_test.gd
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
	game.save_path = "user://test_save_lit.json"

	# free vault: preview over n days equals n real accruals
	game.start_season(21)
	game.dev_set_cash(100)
	var pv: Dictionary = game.preview_vault(40, 3)
	game.vault_deposit(40)
	for i in 3:
		game.vault_accrue()
	check(absf(pv["value"] - game.s["vault"]) < 0.0001, "vault preview equals three accruals (%s vs %s)" % [pv["value"], game.s["vault"]])
	check(absf(pv["gain"] - (game.s["vault"] - 40.0)) < 0.0001, "vault gain is value minus the deposit")

	# term vault: preview equals the payout on maturity, early exit equals the real exit
	game.start_season(21)
	game.dev_set_cash(100)
	var pt: Dictionary = game.preview_term(30)
	check(pt["days"] == content.TERM_DAYS, "term preview names the term length")
	game.term_deposit(30)
	var cash_after_lock: int = game.s["cash"]
	for i in content.TERM_DAYS:
		_day(game)
	check(game.s["cash"] - cash_after_lock == pt["payout"], "term payout equals the preview (%d vs %d)" % [game.s["cash"] - cash_after_lock, pt["payout"]])
	check(pt["gain"] == pt["payout"] - 30, "term gain is payout minus principal")

	game.start_season(21)
	game.dev_set_cash(100)
	game.term_deposit(30)
	_day(game)
	_day(game)
	var pe: Dictionary = game.preview_term_early(0)
	var cash_before: int = game.s["cash"]
	game.term_withdraw(0)
	check(game.s["cash"] - cash_before == pe["back"] and pe["back"] == 30, "early exit returns the principal as previewed")
	check(pe["forfeited"] >= 0, "forfeited yield is never negative")

	# group pot: preview of the exit equals the real exit; the bonus equals the payout on the last day
	game.start_season(8)
	game.dev_set_cash(100)
	var pp: Dictionary = game.preview_pot("quay", 10)
	check(pp["fee"] == int(ceil(10 * game.pot_exit_fee() - 0.000001)) and pp["back"] == 10 - pp["fee"], "pot exit preview is principal minus fee")
	game.pot_contribute("quay", 10)
	var c0: int = game.s["cash"]
	game.pot_exit(0)
	check(game.s["cash"] - c0 == pp["back"], "real pot exit equals the preview (%d vs %d)" % [game.s["cash"] - c0, pp["back"]])

	game.start_season(8)
	game.dev_set_cash(100)
	var pb: Dictionary = game.preview_pot("quay", 15)
	game.pot_contribute("quay", 15)
	for i in 6:
		_day(game)
	game.s["phase"] = "summary"
	game.next_day()
	check(game.s["cash"] == 85 + 15 + pb["bonus"], "bonus on the last day equals the preview (%d vs %d)" % [game.s["cash"], 85 + 15 + pb["bonus"]])

	print("literacy_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
