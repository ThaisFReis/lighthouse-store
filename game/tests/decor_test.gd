extends SceneTree
## T-037: decoration store. Prices follow a day rate, half of each price goes to the works,
## and each piece gives one small bonus (DEC-032).
## Run: godot --headless --path game --script res://tests/decor_test.gd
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
	# the catalogue matches the contract: same order and base prices
	var ids := []
	var bases := []
	for d in content.DECOR:
		ids.append(d["id"])
		bases.append(d["base"])
	check(ids == ["painting", "clock", "fern", "bottle", "rug", "lights"], "decoration ids, in contract order")
	check(bases == [20, 15, 10, 25, 15, 30], "base prices match the contract")
	check(is_equal_approx(content.DECOR_BAND, 0.15), "the day rate moves at most 15%")
	for d in content.DECOR:
		check(ResourceLoader.exists("res://assets/decor/%s.png" % d["id"]), "art exists for " + d["id"])
		check(d["name"].has("pt") and d["name"].has("en") and d["note"].has("pt") and d["note"].has("en"), "bilingual name and note for " + d["id"])

	# the local day rate: starts at 1.0 and stays inside the band, same season = same rates
	game.start_season(100000, 8)
	check(game.decor_index_ppm(1) == 1000000, "day 1 is the reference rate")
	var first := []
	for day in range(1, 8):
		first.append(game.decor_index_ppm(day))
	for day in range(2, 8):
		var ratio: float = float(first[day - 1]) / float(first[day - 2])
		check(ratio >= 0.85 - 0.000001 and ratio <= 1.15 + 0.000001, "day %d rate is within 15%% of the day before (%f)" % [day, ratio])
	game.start_season(100000, 8)
	var again := []
	for day in range(1, 8):
		again.append(game.decor_index_ppm(day))
	check(first == again, "the same season gives the same rates")
	game.start_season(100000, 9)
	var other := []
	for day in range(1, 8):
		other.append(game.decor_index_ppm(day))
	check(first != other, "another season gives other rates")

	# price = ceil(base * rate), never under the cost
	game.start_season(100000, 8)
	for d in content.DECOR:
		check(game.decor_price(d["id"]) == d["base"], "day 1 price is the base for " + d["id"])
	for day in range(2, 8):
		game.s["day"] = day
		for d in content.DECOR:
			var exact: float = float(d["base"]) * float(game.decor_index_ppm(day)) / 1000000.0
			var p: int = game.decor_price(d["id"])
			check(p >= exact - 0.000001 and p < exact + 1.0, "day %d price of %s is the rounded-up cost (%d vs %f)" % [day, d["id"], p, exact])
	check(game.decor_price("nope") == -1, "unknown piece has no price")

	# buying: spends coins, half the price (rounded down) goes to the first unfinished work
	game.start_season(100000, 8)
	game.dev_set_cash(200)
	check(not game.decor_owned("painting"), "nothing owned at the start")
	check(game.buy_decor("painting"), "buy the painting")
	check(game.s["cash"] == 180 and game.decor_owned("painting"), "paid 20 (%d)" % game.s["cash"])
	check(game.work_progress("quay") == 10, "half of 20 went to the quay (%d)" % game.work_progress("quay"))
	check(not game.buy_decor("painting") and game.s["cash"] == 180, "one of each piece")
	check(game.buy_decor("clock") and game.work_progress("quay") == 17, "15 coins: 7 to the works, the odd coin stays with the shop")
	check(not game.buy_decor("nope"), "unknown piece is refused")
	game.dev_set_cash(5)
	check(not game.buy_decor("fern") and game.s["cash"] == 5 and not game.decor_owned("fern"), "not enough coins")
	# when every work is built the whole price stays with the shop
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	for id in content.WORK_ORDER:
		game.dev_donate(id, content.WORKS[id]["cost"])
	var before: Dictionary = game.s["fund"].duplicate()
	check(game.buy_decor("lights") and game.s["cash"] == 70 and game.s["fund"] == before, "no work left to fund")

	# bonuses: one small, fixed effect per piece
	game.start_season(100000, 8)
	check(is_equal_approx(game.pot_dividend(), 0.02) and is_equal_approx(game.pot_exit_fee(), 0.2), "pot rates without decorations")
	check(is_equal_approx(game.vault_rate(), 0.02) and is_equal_approx(game.term_rate(), 0.035), "vault and term rates without decorations")
	check(is_equal_approx(game.supplier_inflation(), 0.015), "supplier inflation without decorations")
	game.dev_set_cash(300)
	var trust0: int = game.s["trust"]
	game.buy_decor("lights")
	check(is_equal_approx(game.pot_dividend(), 0.025), "lights: pot dividend +0.5 point")
	game.buy_decor("rug")
	check(is_equal_approx(game.pot_exit_fee(), 0.19), "rug: pot exit fee -1 point")
	game.buy_decor("clock")
	check(is_equal_approx(game.vault_rate(), 0.021), "clock: vault rate +0.1 point")
	game.buy_decor("fern")
	check(is_equal_approx(game.term_rate(), 0.036), "fern: term rate +0.1 point")
	game.buy_decor("bottle")
	check(is_equal_approx(game.supplier_inflation(), 0.014), "bottle: supplier inflation -0.1 point")
	game.buy_decor("painting")
	check(game.s["trust"] == trust0 + 1, "painting: +1 trust once")
	check(game.s["trust"] <= content.MAX_TRUST, "trust stays in range")
	# the bonuses really drive the rules
	game.s["vault"] = 100.0
	game.vault_accrue()
	check(absf(game.s["vault"] - 102.1) < 0.0001, "the vault accrues at the bonus rate (%f)" % game.s["vault"])
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.s["trust"] = content.MAX_TRUST
	game.buy_decor("painting")
	check(game.s["trust"] == content.MAX_TRUST, "painting cannot push trust past the maximum")

	# owned pieces survive save and load; an old save without them loads empty
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	game.buy_decor("rug")
	game.save_game()
	check(game.load_game() and game.decor_owned("rug") and not game.decor_owned("fern"), "decorations survive save/load")
	check(is_equal_approx(game.pot_exit_fee(), 0.19), "the bonus is back after a load")
	var old: Dictionary = game.s.duplicate(true)
	old.erase("decor")
	game.s = old
	game.save_game()
	check(game.load_game() and not game.decor_owned("rug"), "old save migrates to no decorations")
	print("decor: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
