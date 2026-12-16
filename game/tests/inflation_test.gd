extends SceneTree
## T-005: inflation (supplier +1.5% per day, customers +0.5% per day), purchasing power, Caderno entries.
## Run: godot --headless --path game --script res://tests/inflation_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _play_day(game) -> void:
	game.open_shop()
	while game.customers_left():
		game.serve("decline")
	game.end_afternoon()
	game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
	game.to_summary()

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	check(is_equal_approx(content.SUPPLIER_INFLATION, 0.015) and is_equal_approx(content.CUSTOMER_INFLATION, 0.005), "rates 1.5% and 0.5%")
	game.start_season(100000, 6)
	check(is_equal_approx(game.supplier_index(1), 1.0), "index is 1 on day 1")
	check(absf(game.supplier_index(7) - pow(1.015, 6)) < 1e-9, "supplier index on day 7 = 1.015^6")
	check(absf(game.customer_index(7) - pow(1.005, 6)) < 1e-9, "customer index on day 7 = 1.005^6")
	check(game.supplier_index(7) > game.customer_index(7), "supplier inflation outruns customers")
	# the same good, same variation: unit price follows the index
	var g := "blanket"
	game.dev_jump(1)
	var base1: float = game.supplier_unit(g)
	check(absf(base1 - (content.BUY_PRICE[g] + int(hash([game.s["season_id"], 1, g]) % 2)) * (2.0 if g == game.scarce_good() else 1.0)) < 0.001, "day 1 unit price = base + variation")
	game.dev_jump(7)
	var v7: int = int(hash([game.s["season_id"], 7, g]) % 2)
	var expect: float = (content.BUY_PRICE[g] + v7) * (2.0 if g == game.scarce_good() else 1.0) * pow(1.015, 6)
	check(absf(game.supplier_unit(g) - expect) < 0.001, "day 7 unit price = base x 1.015^6")
	# buying charges whole coins, never less than 1 per purchase
	game.dev_set_cash(100)
	var before: int = game.s["cash"]
	var cg := "candle" if game.scarce_good() != "candle" else "bread"
	check(game.buy(cg, 3), "buy works")
	check(before - game.s["cash"] == maxi(1, int(round(game.supplier_unit(cg) * 3.0))), "cost is the rounded total")
	# purchasing power meter
	var p1: float = game.power_for(1)
	var p7: float = game.power_for(7)
	check(p1 > p7 and absf(p1 - 100.0 / 3.0) < 0.01, "100 coins buy fewer breads on day 7 (%.1f vs %.1f)" % [p1, p7])
	# customers: offers grow slowly with the customer index
	game.start_season(100000, 6)
	game.dev_jump(7)
	game.open_shop()
	for c in game.s["customers"]:
		var floor_price: float = content.SELL_PRICE[c["good"]] * c["qty"] * (0.6 if content.VILLAGERS[c["v"]]["needy"] else 1.0)
		check(c["price"] >= int(round(floor_price)), "offers never fall below the base price")
	# Caderno entries on days 4 and 7, concept lived at the end
	game.start_season(100000, 6)
	for d in range(1, 8):
		game.dev_jump(d)
		_play_day(game)
		var ids: Array = game.s["notebook"].filter(func(n): return n["day"] == d).map(func(n): return n["id"])
		if d == 4:
			check("inflation_first" in ids, "day 4 entry")
			check(game.s["concepts"].get("inflation", "") == "seen", "inflation seen on day 4")
		if d == 7:
			check("inflation_end" in ids, "day 7 entry")
			check(game.s["concepts"].get("inflation", "") == "lived", "inflation lived on day 7")
		if d < 7:
			game.next_day()
	print("inflation: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
