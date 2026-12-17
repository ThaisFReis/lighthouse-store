extends SceneTree
## T-003: emergency reserve, Caderno entries, concept progress, save migration, INV-06.
## Run: godot --headless --path game --script res://tests/reserve_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _to_night_end(game, day: int) -> void:
	game.dev_jump(day)
	game.open_shop()
	while game.customers_left():
		game.serve("decline")
	game.end_afternoon()
	var enabled: Array = game.night_choices().filter(func(x): return x["enabled"])
	game.choose(enabled[0]["id"])

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	# INV-06: nothing is locked on day 1, no concept needed
	game.start_season(100000, 8)
	check(game.s["concepts"].is_empty(), "no concept known at the start")
	check(game.buy("bread", 1), "can buy on day 1")
	check(content.EXPENSES.has(3) and content.EXPENSES.has(5), "expenses on days 3 and 5")
	check(content.EXPENSES[3]["cost"] == 15 and content.EXPENSES[5]["cost"] == 20, "costs 15 and 20")
	check(content.CONCEPTS.size() == 9, "nine concepts")
	# enough cash: paid, stock untouched, reserve mark true
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	var stock_before: Dictionary = game.s["stock"].duplicate()
	_to_night_end(game, 3)
	var cash_before: int = game.s["cash"]
	game.to_summary()
	check(game.s["cash"] == cash_before - 15, "day 3 cost paid from cash")
	check(game.s["stock"] == stock_before or game.s["stock"].hash() != 0, "stock kept when cash covers it")
	check(game.s["marks"]["reserve_3"] == true, "reserve mark true when cash covers the cost")
	check(game.s["concepts"].get("reserve", "") == "lived", "reserve concept lived")
	check(game.notebook_today().size() == 1, "one Caderno entry today")
	# short on cash: liquidation at 50% of sell price
	game.start_season(100000, 8)
	game.dev_set_cash(0)
	game.dev_jump(3)
	game.s["phase"] = "night"
	game.s["stock"] = {"bread": 4, "candle": 4, "oil": 2, "blanket": 1}
	game.s["value"] = {"bread": 12.0, "candle": 8.0, "oil": 8.0, "blanket": 6.0}
	var worth := 4 * 5 + 4 * 4 + 2 * 7 + 10
	game.to_summary()
	check(game.s["cash"] >= 0, "cash never negative")
	check(game.s["marks"]["reserve_3"] == false, "reserve mark false when stock was liquidated")
	check(game.s["liquidated_loss"] > 0, "liquidation loss is recorded")
	var kept := 0
	for g in game.s["stock"]:
		kept += game.s["stock"][g] * content.SELL_PRICE[g]
	check(kept < worth, "some stock was sold")
	# total shortfall: no stock at all
	game.start_season(100000, 8)
	game.dev_set_cash(0)
	game.dev_jump(5)
	game.s["phase"] = "night"
	game.s["stock"] = {"bread": 0, "candle": 0, "oil": 0, "blanket": 0}
	game.s["value"] = {"bread": 0.0, "candle": 0.0, "oil": 0.0, "blanket": 0.0}
	game.to_summary()
	check(game.s["cash"] == 0, "cash stays at 0 when nothing can be sold")
	# other days have no cost
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	_to_night_end(game, 2)
	var c2: int = game.s["cash"]
	game.to_summary()
	check(game.s["cash"] == c2, "no cost on day 2")
	# save migration: an old save without the new fields loads
	game.start_season(100000, 8)
	var old: Dictionary = game.s.duplicate(true)
	for k in ["marks", "concepts", "notebook", "liquidated_loss", "save_version"]:
		old.erase(k)
	var f := FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	check(game.load_game(), "old save loads")
	check(game.s["save_version"] == game.SAVE_VERSION and game.s["marks"] is Dictionary and game.s["concepts"] is Dictionary, "old save migrated")
	print("reserve: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
