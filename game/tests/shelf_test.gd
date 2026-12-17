extends SceneTree
## T-023: the shop shelf (6 slots). Run: godot --headless --path game --script res://tests/shelf_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _customer(good: String, qty: int) -> Dictionary:
	return {"v": "marta", "good": good, "qty": qty, "ref": 1000.0, "tries": 3, "reply": "", "done": false, "outcome": ""}

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_shelf.json"
	game.profile_path = "user://test_profile_shelf.cfg"
	game.reset(11)
	game.s["phase"] = "morning"

	# a fresh shop: 6 slots, never more units on the shelf than in stock
	check(content.SHELF_SLOTS == 6, "six shelf slots")
	check(game.s["shelf"].size() == 6, "shelf has six entries")
	check(not game.s.has("display"), "the old display field is gone")
	for g in content.GOODS:
		check(game.shelf_count(g) <= game.s["stock"][g], "shelf never holds more %s than stock" % g)
	check(game.shelf_count("bread") == 2 and game.shelf_count("candle") == 2, "start shelf: two bread, two candles")
	check(game.shelf_goods().has("bread") and not game.shelf_goods().has("oil"), "shelf_goods lists what is on the shelf")

	# placing
	check(game.place_on_shelf(4, "oil"), "place oil in slot 4")
	check(game.place_on_shelf(5, "oil"), "place a second oil")
	check(game.shelf_count("oil") == 2, "two oil on the shelf")
	check(not game.place_on_shelf(0, "oil"), "no third oil: only two in stock")
	check(game.s["shelf"][0] == "bread", "a refused placement leaves the slot as it was")
	check(not game.place_on_shelf(-1, "bread") and not game.place_on_shelf(6, "bread"), "slots outside 0..5 are refused")
	check(not game.place_on_shelf(0, "gold"), "unknown good refused")
	check(game.place_on_shelf(0, "candle"), "placing on an occupied slot replaces it")
	check(game.shelf_count("bread") == 1 and game.shelf_count("candle") == 3, "the replaced bread went back to the back room")
	game.s["phase"] = "afternoon"
	check(not game.place_on_shelf(1, "blanket") and not game.take_from_shelf(1), "the shelf is arranged in the morning only")
	game.s["phase"] = "morning"
	check(game.take_from_shelf(4), "take oil off slot 4")
	check(game.s["shelf"][4] == "" and game.shelf_count("oil") == 1, "slot 4 is empty, one oil left on the shelf")
	check(not game.take_from_shelf(4), "taking from an empty slot does nothing")

	# customers buy only from the shelf
	game.s["phase"] = "afternoon"
	game.s["customers"] = [_customer("oil", 1), _customer("blanket", 1)]
	game.s["cust_idx"] = 0
	check(game.can_serve(game.current_customer()), "oil is on the shelf: can serve")
	game.s["customers"][1]["good"] = "blanket"
	check(game.s["stock"]["blanket"] == 1 and game.shelf_count("blanket") == 0, "blanket is in stock but not on the shelf")
	var save_cust: Array = game.s["customers"]
	game.s["cust_idx"] = 1
	check(not game.can_serve(game.current_customer()), "a good that is only in the back room cannot be sold")
	game.s["cust_idx"] = 0

	# a sale takes units off the shelf and out of stock
	var bread_before: int = game.s["stock"]["bread"]
	game.s["customers"] = [_customer("candle", 2)]
	var stock_c: int = game.s["stock"]["candle"]
	var shelf_c: int = game.shelf_count("candle")
	check(game.propose(1) == "accepted", "the offer is accepted")
	check(game.s["stock"]["candle"] == stock_c - 2, "two candles left stock")
	check(game.shelf_count("candle") == shelf_c - 2, "two candles left the shelf")
	check(game.s["stock"]["bread"] == bread_before, "other goods are untouched")

	# other uses of stock (events, liquidation) never leave the shelf holding units that do not exist
	game.reset(11)
	game.s["phase"] = "morning"
	game._stock_out("candle", 3)
	check(game.s["stock"]["candle"] == 1 and game.shelf_count("candle") == 1, "stock 1: the shelf trims to one candle")
	game._stock_out("candle", 1)
	check(game.shelf_count("candle") == 0, "out of stock: none on the shelf")
	for g in content.GOODS:
		check(game.shelf_count(g) <= game.s["stock"][g], "invariant holds for %s" % g)

	# customers prefer what the shelf shows (INV-01: same seed, same shelf, same customers)
	game.reset(11)
	game.s["phase"] = "morning"
	game.auto_shelf(["blanket"])
	check(game.shelf_goods() == ["blanket"], "auto shelf with one good")
	game.s["season_id"] = 5
	game.open_shop()
	var a: Array = game.s["customers"].duplicate(true)
	for c in a:
		if content.VILLAGERS[c["v"]]["wants"].has("blanket"):
			check(c["good"] == "blanket", "a villager who wants blankets asks for the one on the shelf")
	game.s["phase"] = "morning"
	game.open_shop()
	check(game.s["customers"] == a, "same shelf, same day, same customers")

	# the old save: two displayed goods become slots
	var sh: Array = game.shelf_from_display(["bread", "candle"], {"bread": 4, "candle": 1, "oil": 2, "blanket": 1})
	check(sh.size() == 6, "migrated shelf has six slots")
	check(sh.count("bread") == 3 and sh.count("candle") == 1, "migration: up to three of each, never more than stock")

	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.profile_path)
	print("shelf: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
