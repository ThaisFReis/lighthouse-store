extends SceneTree
## Plays whole seasons headlessly with random choices and checks the rules' invariants.
## Run: godot --headless --path game --script res://tests/smoke_test.gd

var failures := 0
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	var endings := {}
	var cash_total := 0
	for seed_i in range(1, 41):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_i
		game.start_season(seed_i)
		for day in range(1, 8):
			check(game.s["phase"] in ["morning", "waiting"], "day %d starts in the morning (seed %d)" % [day, seed_i])
			game.s["phase"] = "morning"
			check(game.scarce_good() != "", "omen revealed on day %d" % day)
			check(chain.is_verified(day), "omen of day %d matches its commitment" % day)
			for g in content.GOODS:
				var n := rng.randi() % 4
				if n > 0:
					game.buy(g, n)
			game.set_display([content.GOODS[rng.randi() % 4], content.GOODS[rng.randi() % 4]])
			game.open_shop()
			var people: int = game.s["customers"].filter(func(c): return not c.get("follow", false)).size()
			check(people == 4 and game.s["customers"].size() <= 12, "4 people a day, each with a basket of up to 3 goods")
			while game.customers_left():
				var c: Dictionary = game.current_customer()
				var actions := ["decline"]
				if game.can_serve(c):
					actions = ["sell", "friend", "decline"]
				game.serve(actions[rng.randi() % actions.size()])
			for i in game.s["market"].size():
				if rng.randf() < 0.6:
					game.take_offer(i)
			game.end_afternoon()
			var choices: Array = game.night_choices()
			var enabled := choices.filter(func(x): return x["enabled"])
			check(enabled.size() >= 1, "a night always has an available choice (day %d)" % day)
			var pick: Dictionary = enabled[rng.randi() % enabled.size()]
			game.choose(pick["id"])
			check(game.night_result() != "", "night result text")
			game.to_summary()
			_invariants(game, content, seed_i, day)
			game.next_day()
		check(game.s["phase"] == "epilogue", "season ends in the epilogue")
		endings[game.ending_key()] = endings.get(game.ending_key(), 0) + 1
		cash_total += game.s["cash"]
		game.save_game()
		var before: Dictionary = game.s.duplicate(true)
		game.load_game()
		check(game.s["cash"] == before["cash"] and game.s["trust"] == before["trust"], "save/load roundtrip")
	print("checks: %d, failures: %d" % [checks, failures])
	print("endings over 40 random seasons: ", endings)
	print("average final cash: ", cash_total / 40)
	var salt := PackedByteArray()
	for i in 32:
		salt.append(7)
	print("commit vector day=1 omen=2 salt=0x07*32: ", chain._hash_hex(1, 2, salt))
	quit(1 if failures > 0 else 0)


func _invariants(game, content, seed_i: int, day: int) -> void:
	for g in content.GOODS:
		check(game.s["stock"][g] >= 0, "stock %s >= 0 (seed %d day %d)" % [g, seed_i, day])
	check(game.s["cash"] >= 0, "cash >= 0 (seed %d day %d, cash %d)" % [seed_i, day, game.s["cash"]])
	check(game.s["trust"] >= 0 and game.s["trust"] <= 10, "trust in range")
	for v in game.s["rel"]:
		check(game.s["rel"][v] >= 0 and game.s["rel"][v] <= 5, "relation in range")
