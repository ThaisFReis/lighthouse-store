extends SceneTree
## T-023/T-030: the shop shelf: 6 slots, each holds one good, up to 5 units. Run: godot --headless --path game --script res://tests/shelf_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _customer(good: String, qty: int) -> Dictionary:
	return {"v": "marta", "good": good, "qty": qty, "ref": 1000.0, "tries": 3, "reply": "", "done": false, "outcome": ""}

func _slots(g: Object) -> Array:   # [[good, qty], ...] for easy comparison
	var out: Array = []
	for i in 6:
		out.append([g.slot_good(i), g.slot_qty(i)])
	return out

func _put(g: Object, spec: Array) -> void:   # spec: [[good, qty], ...] written straight into the slots
	for i in 6:
		g.s["shelf"][i] = {"good": spec[i][0], "qty": spec[i][1]} if i < spec.size() else {"good": "", "qty": 0}

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_shelf.json"
	game.profile_path = "user://test_profile_shelf.cfg"
	game.reset(11)
	game.s["phase"] = "morning"

	# a fresh shop: 6 slots, each one good and a count, never more units on the shelf than in stock
	check(content.SHELF_SLOTS == 6 and content.SHELF_CAP == 5, "six slots, five units each")
	check(game.s["shelf"].size() == 6, "shelf has six entries")
	check(not game.s.has("display"), "the old display field is gone")
	for g in content.GOODS:
		check(game.shelf_count(g) <= game.s["stock"][g], "shelf never holds more %s than stock" % g)
	check(game.shelf_count("bread") == 2 and game.shelf_count("candle") == 2, "start shelf: two bread, two candles")
	check(game.slot_good(0) == "bread" and game.slot_qty(0) == 2, "slot 0 holds the two breads together")
	check(game.shelf_goods() == ["bread", "candle"], "shelf_goods lists what is on the shelf, in slot order")
	game.reset(11)
	game.s["shelf"][0]["qty"] = 1
	game.reset(11)
	check(game.slot_qty(0) == 2, "a new game never shares the start shelf with an earlier one")
	game.s["phase"] = "morning"

	# placing: a slot takes up to 5 of one good, as many as there are free units
	game.s["stock"]["oil"] = 7
	check(game.place_on_shelf(4, "oil"), "place oil in slot 4")
	check(game.slot_qty(4) == 5, "a slot is filled to five when the stock has them")
	check(game.place_on_shelf(5, "oil"), "the other two oil go to slot 5")
	check(game.slot_qty(5) == 2 and game.shelf_count("oil") == 7, "all seven oil on the shelf")
	check(not game.place_on_shelf(3, "oil"), "no free oil left")
	check(game.slot_good(3) == "" , "a refused placement leaves the slot as it was")
	check(game.place_on_shelf(3, "bread", 1) and game.slot_qty(3) == 1, "place a given number of units")
	check(game.place_on_shelf(3, "bread", 1) and game.slot_qty(3) == 2, "placing the same good adds to the slot")
	check(not game.place_on_shelf(3, "bread") or game.slot_qty(3) <= 5, "a slot never goes past five")
	check(game.shelf_count("bread") <= game.s["stock"]["bread"], "never more bread than stock")
	check(not game.place_on_shelf(-1, "bread") and not game.place_on_shelf(6, "bread"), "slots outside 0..5 are refused")
	check(not game.place_on_shelf(0, "gold"), "unknown good refused")
	game.s["stock"]["bread"] = 9
	game.s["stock"]["candle"] = 9
	_put(game, [["bread", 5], ["candle", 2]])
	check(game.place_on_shelf(1, "bread", 2) and game.slot_good(1) == "bread" and game.slot_qty(1) == 2, "placing another good on an occupied slot replaces it")
	check(game.shelf_count("candle") == 0, "the replaced candles went back to the back room")
	check(not game.place_on_shelf(0, "bread"), "a full slot takes no more")
	game.s["phase"] = "afternoon"
	check(not game.place_on_shelf(2, "blanket") and not game.take_from_shelf(1), "the shelf is arranged in the morning only")
	game.s["phase"] = "morning"
	_put(game, [["bread", 4], ["candle", 3]])
	check(game.take_from_shelf(0, 1) and game.slot_qty(0) == 3, "take one unit off a slot")
	check(game.take_from_shelf(0) and game.slot_good(0) == "" and game.slot_qty(0) == 0, "take the rest: the slot is empty and has no good")
	check(not game.take_from_shelf(0), "taking from an empty slot does nothing")
	check(game.take_from_shelf(1, 9) and game.slot_qty(1) == 0 and game.slot_good(1) == "", "taking more than there is just empties the slot")

	# customers buy only from the shelf
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["oil"] = 2
	game.place_on_shelf(4, "oil")
	game.s["phase"] = "afternoon"
	game.s["customers"] = [_customer("oil", 1), _customer("blanket", 1)]
	game.s["cust_idx"] = 0
	check(game.can_serve(game.current_customer()), "oil is on the shelf: can serve")
	check(game.s["stock"]["blanket"] == 1 and game.shelf_count("blanket") == 0, "blanket is in stock but not on the shelf")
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

	# a sale across two slots of the same good empties the last slot first
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["bread"] = 8
	_put(game, [["bread", 5], ["bread", 3]])
	game.s["phase"] = "afternoon"
	game._stock_out("bread", 4, true)
	check(_slots(game)[0] == ["bread", 4] and _slots(game)[1] == ["", 0] and game.shelf_count("bread") == 4, "units leave the last slot first, and an empty slot loses its good")

	# other uses of stock (events, liquidation) never leave the shelf holding units that do not exist
	game.reset(11)
	game.s["phase"] = "morning"
	game._stock_out("candle", 3)
	check(game.s["stock"]["candle"] == 1 and game.shelf_count("candle") == 1, "stock 1: the shelf trims to one candle")
	game._stock_out("candle", 1)
	check(game.shelf_count("candle") == 0 and game.slot_good(1) == "", "out of stock: none on the shelf, the slot is empty")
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
		if content.person(c["v"])["wants"].has("blanket") and not c.get("follow", false):
			check(c["good"] == "blanket", "a villager who wants blankets asks for the one on the shelf")
	game.s["phase"] = "morning"
	game.open_shop()
	check(game.s["customers"] == a, "same shelf, same day, same customers")

	# moving things around the shelf (drag and drop)
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["bread"] = 8
	_put(game, [["bread", 3], ["candle", 2], ["", 0], ["", 0], ["", 0], ["bread", 4]])
	check(game.move_on_shelf(0, 4), "move a slot into an empty slot")
	check(_slots(game) == [["", 0], ["candle", 2], ["", 0], ["", 0], ["bread", 3], ["bread", 4]], "the whole stack moved")
	check(game.move_on_shelf(1, 5), "dropping on a slot with another good swaps the two")
	check(_slots(game)[1] == ["bread", 4] and _slots(game)[5] == ["candle", 2], "swap result")
	check(game.move_on_shelf(4, 1), "dropping on the same good merges")
	check(_slots(game)[1] == ["bread", 5] and _slots(game)[4] == ["bread", 2], "merge stops at five and leaves the rest")
	check(not game.move_on_shelf(4, 1) and game.slot_qty(1) == 5 and game.slot_qty(4) == 2, "a full slot takes no more")
	check(not game.move_on_shelf(0, 3), "nothing to move from an empty slot")
	check(not game.move_on_shelf(2, 2), "moving a slot onto itself does nothing")
	check(not game.move_on_shelf(-1, 2) and not game.move_on_shelf(2, 6), "slots outside 0..5 are refused")
	game.s["phase"] = "day"
	check(not game.move_on_shelf(1, 0), "no rearranging outside the morning")
	game.s["phase"] = "morning"
	check(game.shelf_count("bread") == 7 and game.shelf_count("candle") == 2, "moving never changes how many units are on the shelf")
	game.clear_shelf()
	check(_slots(game) == [["", 0], ["", 0], ["", 0], ["", 0], ["", 0], ["", 0]], "clear_shelf empties every slot")
	check(game.s["stock"]["bread"] == 8, "clearing the shelf keeps the stock")
	game.s["phase"] = "day"
	_put(game, [["bread", 2]])
	game.clear_shelf()
	check(game.slot_good(0) == "bread", "no clearing outside the morning")
	game.s["phase"] = "morning"

	# one-click arrangement
	game.s["stock"] = {"bread": 0, "candle": 0, "oil": 0, "blanket": 0}
	game.fill_shelf()
	check(game.shelf_goods().is_empty(), "fill_shelf with nothing in stock leaves the shelf empty")
	game.s["stock"] = {"bread": 7, "candle": 0, "oil": 0, "blanket": 0}
	game.fill_shelf()
	check(game.shelf_count("bread") == 7 and game.slot_qty(0) == 5 and game.slot_qty(1) == 2, "fill_shelf stacks bread five and two")
	game.s["stock"] = {"bread": 4, "candle": 3, "oil": 2, "blanket": 1}
	game.fill_shelf()
	check(game.shelf_goods().size() == 4, "four goods in stock: all four are shown")
	for g in content.GOODS:
		check(game.shelf_count(g) == game.s["stock"][g], "everything in stock fits: all %s on the shelf" % g)
	game.s["stock"] = {"bread": 30, "candle": 30, "oil": 30, "blanket": 30}
	game.fill_shelf()
	check(game.shelf_goods().size() == 4, "plenty of everything: every good is still shown")
	for i in 6:
		check(game.slot_qty(i) <= 5 and (game.slot_qty(i) > 0) == (game.slot_good(i) != ""), "slot %d: at most five, and a good only when it has units" % i)
	game.auto_shelf(["bread"])
	check(game.shelf_goods() == ["bread"] and game.shelf_count("bread") == 30, "auto_shelf with one good fills all six slots with it")

	# the old saves: strings per slot (v9) and the display list (v8)
	game.reset(11)
	var f := FileAccess.open(game.save_path, FileAccess.WRITE)
	var old: Dictionary = game.s.duplicate(true)
	old["shelf"] = ["bread", "bread", "candle", "", "", ""]
	old["save_version"] = 9
	f.store_string(JSON.stringify(old))
	f.close()
	check(game.load_game(), "an old v9 save loads")
	check(game.slot_good(0) == "bread" and game.slot_qty(0) == 1 and game.slot_good(3) == "" and game.slot_qty(3) == 0, "v9: each old slot keeps its one unit")
	check(game.s["save_version"] == game.SAVE_VERSION and game.SAVE_VERSION == 10, "the save is now version 10")
	old = game.s.duplicate(true)
	old.erase("shelf")
	old["display"] = ["bread", "candle"]
	f = FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	check(game.load_game() and game.shelf_goods() == ["bread", "candle"], "v8: the displayed goods become slots")
	for g in content.GOODS:
		check(game.shelf_count(g) <= game.s["stock"][g], "a migrated shelf never holds more %s than stock" % g)
	game.save_game()
	check(game.load_game() and game.slot_qty(0) is int, "a saved and loaded shelf keeps whole numbers")

	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.profile_path)
	print("shelf: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
