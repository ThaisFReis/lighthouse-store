extends SceneTree
## T-014: nine concepts, INV-05 property over 40 seasons, new strategies, balance bounds.
## Run: godot --headless --path game --script res://tests/m3_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _buy_some(game, content, n: int) -> void:
	for g in content.GOODS:
		var k := n
		while k > 0 and not game.buy(g, k):
			k -= 1

func _sell_all(game) -> void:
	game.open_shop()
	while game.customers_left():
		var c: Dictionary = game.current_customer()
		game.serve("sell" if game.can_serve(c) else "decline")
	game.end_afternoon()
	if game.s["phase"] == "broker":
		game.broker_decide(0)

## A builder who uses all the savings vehicles and donates a little.
func _builder(game, chain, content, seed_i: int) -> Dictionary:
	game.start_season(100000, seed_i)
	for day in range(1, 8):
		while chain.world_day() < day:
			chain.skip_wait()
		game.s["phase"] = "morning"
		if day == 1:
			game.vault_deposit(10)
			game.term_deposit(15)
			game.pot_contribute("quay", 15)
		if day == 2:
			game.donate("quay", 5)
		_buy_some(game, content, 2)
		game.auto_shelf(game.s["stock"].keys().filter(func(g): return int(game.s["stock"][g]) > 0))   # sales come only from the shelf (T-023)
		_sell_all(game)
		game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
		game.to_summary()
		game.next_day()
	return {"cash": game.s["cash"], "lived": game.concepts_lived(), "seen": game.concepts_seen(), "end": game.ending_key()}

## A planner: buys only the displayed goods, only up to what the day can sell, and uses the free vault and the pot.
func _planner(game, chain, content, seed_i: int) -> Dictionary:
	game.start_season(100000, seed_i)
	for day in range(1, 8):
		while chain.world_day() < day:
			chain.skip_wait()
		game.s["phase"] = "morning"
		if day == 1:
			game.vault_deposit(10)
			game.pot_contribute("quay", 15)
		for g in ["bread", "candle"]:
			var need: int = 3 - int(game.s["stock"][g])
			while need > 0 and not game.buy(g, need):
				need -= 1
		game.auto_shelf(["bread", "candle"])   # the shelf is restocked every morning (T-023)
		_sell_all(game)
		game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
		game.to_summary()
		game.next_day()
	return {"cash": game.s["cash"], "lived": game.concepts_lived(), "end": game.ending_key()}

## INV-05 property: random savings actions, no buying. Cash can only be lost to documented pot exit fees and gifts.
func _property(game, chain, seed_i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	game.start_season(100000, seed_i)
	var fees := 0
	var start: int = game.s["cash"]
	for day in range(1, 8):
		while chain.world_day() < day:
			chain.skip_wait()
		game.s["phase"] = "morning"
		match rng.randi_range(0, 4):
			0:
				game.vault_deposit(rng.randi_range(1, 20))
			1:
				game.term_deposit(rng.randi_range(1, 20))
			2:
				var id: String = ["quay", "bakery", "school", "lantern"][rng.randi_range(0, 3)]
				game.pot_contribute(id, rng.randi_range(1, 12))
			3:
				if game.s["terms"].size() > 0:
					game.term_withdraw(0)
				if game.s["pots"].size() > 0:
					var amount: int = game.s["pots"][0]["amount"]
					if game.pot_exit(0):
						fees += int(ceil(amount * 0.2 - 0.000001))
			4:
				game.vault_withdraw(game.vault_whole())
		game.s["phase"] = "summary"
		game.next_day()
	check(game.s["cash"] >= start - fees, "property seed %d: cash %d >= start %d minus exit fees %d" % [seed_i, game.s["cash"], start, fees])

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	check(content.CONCEPTS.size() == 9, "nine concepts defined")
	# builder: the three vehicles, 40 seasons
	var cash := 0
	var lived_max := 0
	var ends := {}
	var lived_union := {}
	for seed_i in range(1, 41):
		var r := _builder(game, chain, content, seed_i)
		cash += r["cash"]
		lived_max = maxi(lived_max, r["lived"])
		ends[r["end"]] = ends.get(r["end"], 0) + 1
		check(r["cash"] >= 0, "builder cash never negative")
		for k in game.s["concepts"]:
			if game.s["concepts"][k] == "lived":
				lived_union[k] = true
	print("builder: avg final coins %d, endings %s, most concepts lived in one season %d, union %s" % [cash / 40, ends, lived_max, str(lived_union.keys())])
	check(lived_union.has("liquidity") and lived_union.has("cooperation") and lived_union.has("risk"), "builder lives liquidity, cooperation and risk")
	var pcash := 0
	var planner_lives := 0
	for seed_i in range(1, 41):
		var r := _planner(game, chain, content, seed_i)
		pcash += r["cash"]
		if game.s["concepts"].get("planning", "") == "lived":
			planner_lives += 1
		for k in game.s["concepts"]:
			if game.s["concepts"][k] == "lived":
				lived_union[k] = true
	print("planner: avg final coins %d, lived planning in %d/40 seasons" % [pcash / 40, planner_lives])
	check(planner_lives > 20, "buying only what the display sells lives 'planning' (%d/40)" % planner_lives)
	check(lived_union.size() == 9, "all nine concepts are lived by some strategy (%d: %s)" % [lived_union.size(), str(lived_union.keys())])
	var pavg := pcash / 40
	# planning is rewarded (that is the lesson) but does not run away: at most about 1.5x the starting cash
	check(pavg > cash / 40 and pavg <= 135, "planner (%d) beats the builder (%d) without running away" % [pavg, cash / 40])
	# the baseline from T-007B was a saver at 47 coins and a trader at 37; the builder must stay near that range (no dominant path).
	# DEC-031: the ceiling went from 62 to 70 because a shelf slot now holds 5 units (DEC-030), so a full shelf sells more.
	var avg := cash / 40
	check(avg >= 30 and avg <= 70, "builder average final coins %d stays within the baseline range (30 to 70)" % avg)
	# all nine concepts can be lived across play styles: planning needs a low leftover, risk needs two vehicles
	for seed_i in range(1, 41):
		_property(game, chain, seed_i)
	# a single player can live eight or nine concepts when they use everything
	check(lived_max >= 6, "one careful season lives at least six concepts (%d)" % lived_max)
	print("m3: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
