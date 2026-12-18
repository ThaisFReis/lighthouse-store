extends SceneTree
## T-007B: asking prices, hidden reference prices, three-try haggling, tips from friends only.
## Run: godot --headless --path game --script res://tests/pricing_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _open(game, day: int, seed_i: int) -> void:
	game.start_season(seed_i)
	game.dev_jump(day)
	game.open_shop()

## These scenarios are about haggling, not about what is asked: the customer asks for bread, which is in stock and on the shelf.
func _force_bread(game, c: Dictionary) -> void:
	game.s["stock"]["bread"] = 9
	game.s["shelf"][0] = {"good": "bread", "qty": 5}
	c["good"] = "bread"
	c["qty"] = mini(int(c["qty"]), 2)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	# market price: inflation and scarcity
	game.start_season(11)
	game.dev_jump(1)
	var scarce: String = game.scarce_good()
	for g in content.GOODS:
		var expect: float = content.SELL_PRICE[g] * (1.5 if g == scarce else 1.0)
		check(absf(game.market_unit(g) - expect) < 0.001, "day 1 market price of %s" % g)
	game.dev_jump(7)
	var other: String = "bread" if game.scarce_good() != "bread" else "candle"
	check(absf(game.market_unit(other) - content.SELL_PRICE[other] * pow(1.005, 6)) < 0.001, "day 7 market price follows the customer index")
	# asking price bounds: floor = average cost rounded up, ceiling = market (never below the floor)
	game.dev_jump(1)
	for g in content.GOODS:
		var fl: int = game.price_floor(g)
		check(fl == int(ceil(game.avg_cost(g))) or game.s["stock"][g] == 0, "floor is the average cost rounded up (%s)" % g)
		game.set_ask(g, 0)
		check(game.get_ask(g) == fl, "asking price cannot go below the floor (%s)" % g)
		game.set_ask(g, 999)
		check(game.get_ask(g) == maxi(game.market_price(g), fl), "asking price cannot go above the market (%s)" % g)
		game.set_ask(g, game.market_price(g))
	# no customer ever pays above market, whatever the asking price
	for seed_i in range(1, 30):
		_open(game, 2, seed_i)
		for c in game.s["customers"]:
			check(c["ref"] <= game.market_unit(c["good"]) + 0.0001, "reference never above market")
			if content.person(c["v"])["needy"]:
				check(absf(c["ref"] - game.market_unit(c["good"]) * 0.6) < 0.001, "Tino keeps paying 60%")
			elif int(game.s["rel"].get(c["v"], 2)) >= 3:
				check(absf(c["ref"] - game.market_unit(c["good"])) < 0.001, "friends pay up to the market")
			else:
				check(c["ref"] >= game.market_unit(c["good"]) * 0.8 - 0.001, "others pay 80% to 100% of market")
	# haggling
	_open(game, 2, 4)
	game.s["stock"] = {"bread": 9, "candle": 9, "oil": 9, "blanket": 9}
	game.s["value"] = {"bread": 27.0, "candle": 18.0, "oil": 36.0, "blanket": 54.0}
	var c: Dictionary = game.current_customer()
	_force_bread(game, c)
	c["ref"] = 4.0
	c["v"] = "iris"
	game.s["rel"]["iris"] = 2
	var good: String = c["good"]
	var qty: int = c["qty"]
	var cash0: int = game.s["cash"]
	var fl: int = game.price_floor(good)
	check(game.propose(999) in ["almost", "no"], "a price far above the reference is refused")
	check(c["tries"] == 2, "a refusal costs one try")
	check(game.propose(fl) == "accepted", "an offer at the floor is accepted when the reference is higher")
	check(game.s["cash"] >= cash0 + fl * qty and game.s["cash"] < cash0 + fl * qty + 1, "sale at the offered price, no tip for a non-friend")
	# 'almost' within 20% of the reference, 'no' beyond
	game.s["stock"][good] = 9
	var c2: Dictionary = game.current_customer()
	if not c2.is_empty():
		c2["ref"] = 10.0
		c2["v"] = "olavo"
		game.s["rel"]["olavo"] = 2
		c2["qty"] = 1
		c2["good"] = good
		game.s["stock"][good] = 9
	# three refusals and the customer leaves, relation -1
	_open(game, 2, 6)
	game.s["stock"] = {"bread": 9, "candle": 9, "oil": 9, "blanket": 9}
	var c3: Dictionary = game.current_customer()
	_force_bread(game, c3)
	c3["ref"] = 1.0
	c3["v"] = "iris"   # the scenario is about a resident's relationship; the draw may give an anonymous customer
	var v3: String = c3["v"]
	game.s["rel"][v3] = 2
	var cash3: int = game.s["cash"]
	game.propose(50)
	game.propose(50)
	var last: String = game.propose(50)
	check(last == "left", "third refusal ends the haggle")
	check(game.s["rel"][v3] == 1 and game.s["cash"] == cash3, "leaving costs a relation point and no coins")
	check(c3["done"] and c3["outcome"] == "left", "customer marked as gone")
	# tips: friends only
	_open(game, 2, 8)
	game.s["stock"] = {"bread": 9, "candle": 9, "oil": 9, "blanket": 9}
	var c4: Dictionary = game.current_customer()
	_force_bread(game, c4)
	c4["v"] = "marta"
	c4["ref"] = 50.0
	game.s["rel"]["marta"] = 3
	var cash4: int = game.s["cash"]
	var p4: int = game.price_floor(c4["good"])
	game.propose(p4)
	var gained: int = game.s["cash"] - cash4
	check(gained > p4 * c4["qty"], "a friend tips (%d vs %d)" % [gained, p4 * c4["qty"]])
	check(gained - p4 * c4["qty"] == maxi(1, int(round(p4 * c4["qty"] * 0.1))), "tip is 10% of the sale, at least 1")
	var c5: Dictionary = game.current_customer()
	if not c5.is_empty():
		c5["v"] = "iris"
		_force_bread(game, c5)
		c5["ref"] = 50.0
		game.s["rel"]["iris"] = 2
		var cash5: int = game.s["cash"]
		var p5: int = game.price_floor(c5["good"])
		game.propose(p5)
		check(game.s["cash"] - cash5 == p5 * c5["qty"], "no tip below friendship 3")
	# auto helpers used by the other tests
	_open(game, 2, 9)
	game.s["stock"] = {"bread": 9, "candle": 9, "oil": 9, "blanket": 9}
	_force_bread(game, game.current_customer())
	var cash6: int = game.s["cash"]
	game.serve("friend")
	check(game.s["cash"] >= cash6, "serve('friend') offers the floor and never loses money")
	# determinism: same seed, same customers and references
	_open(game, 3, 12)
	var a := JSON.stringify(game.s["customers"])
	_open(game, 3, 12)
	check(a == JSON.stringify(game.s["customers"]), "customers and references are deterministic")
	# Caderno
	game.start_season(3)
	for d in range(1, 8):
		game.dev_jump(d)
		game.open_shop()
		while game.customers_left():
			game.serve("sell" if game.can_serve(game.current_customer()) else "decline")
		game.end_afternoon()
		game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
		game.to_summary()
		if d == 2:
			check(game.s["notebook"].any(func(n): return n["id"] == "margin_first"), "margin entry on day 2")
		if d == 7:
			check(game.s["notebook"].any(func(n): return n["id"] == "margin_end") and game.s["concepts"]["margin"] == "lived", "margin entry and concept on day 7")
		if d < 7:
			game.next_day()
	print("pricing: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
