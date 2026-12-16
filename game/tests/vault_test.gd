extends SceneTree
## T-004: free vault with 2% per day compound interest. Run: godot --headless --path game --script res://tests/vault_test.gd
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
	check(is_equal_approx(content.VAULT_RATE, 0.02), "vault rate 2%")
	game.start_season(100000, 9)
	game.dev_set_cash(100)
	check(not game.vault_deposit(101), "cannot deposit more than cash")
	check(not game.vault_deposit(0), "cannot deposit zero")
	check(game.vault_deposit(100), "deposit 100")
	check(game.s["cash"] == 0 and is_equal_approx(game.s["vault"], 100.0), "cash moved to the vault")
	check(game.s["concepts"].get("compound", "") == "seen", "compound concept seen at the first deposit")
	check(not game.vault_withdraw(101), "cannot withdraw more than the balance")
	# 7 accruals: 100 -> 114.87
	for i in 7:
		game.vault_accrue()
	check(absf(game.s["vault"] - 114.87) < 0.01, "100 becomes 114.87 after 7 days (%f)" % game.s["vault"])
	check(game.vault_withdraw(game.vault_whole()), "withdraw everything whole")
	check(game.s["cash"] == 114, "withdrew 114 whole coins")
	check(game.vault_whole() == 0, "fraction below one coin stays")
	# a real season: deposit on day 1, nothing else, interest accrues once per day passed
	game.start_season(100000, 9)
	game.dev_set_cash(100)
	game.vault_deposit(40)
	var plain := 40
	for day in range(1, 8):
		game.dev_jump(day)
		game.open_shop()
		while game.customers_left():
			game.serve("decline")
		game.end_afternoon()
		game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
		game.to_summary()
		game.next_day()
	check(game.s["phase"] == "epilogue", "season ended")
	check(game.s["vault"] < 0.01, "the vault is paid out when the season ends")
	check(game.s["concepts"].get("compound", "") == "lived", "compound concept lived after holding to the end")
	check(game.s["vault_hist"].size() >= 7, "history recorded for the chart")
	# INV-05 property: whole withdrawals never return less than the principal
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for trial in 50:
		game.start_season(100000, 20 + trial)
		game.dev_set_cash(500)
		var put := 0
		var got := 0
		for step in 12:
			var r := rng.randi() % 3
			if r == 0:
				var a := 1 + rng.randi() % 60
				if game.vault_deposit(a):
					put += a
			elif r == 1:
				var a := 1 + rng.randi() % 40
				if game.vault_withdraw(a):
					got += a
			else:
				game.vault_accrue()
		got += game.vault_whole()
		game.vault_withdraw(game.vault_whole())
		check(got >= put, "INV-05: out %d >= in %d (trial %d)" % [got, put, trial])
	# save roundtrip with vault
	game.start_season(100000, 9)
	game.dev_set_cash(50)
	game.vault_deposit(30)
	game.save_game()
	game.load_game()
	check(is_equal_approx(game.s["vault"], 30.0), "vault survives save/load")
	print("vault: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
