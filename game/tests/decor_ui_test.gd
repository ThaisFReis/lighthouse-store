extends SceneTree
## T-037: the decoration store screen. Owned pieces are drawn in the shop at their painted spots, and a panel
## lists the six pieces with the day's price, what each gives, and a Buy button.
## Run: godot --headless --path game --script res://tests/decor_ui_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _decor_nodes(main: Node) -> Array:
	var out := []
	for n in main.find_children("Decor_*", "TextureRect", true, false):
		out.append(n)
	return out

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_decorui.json"
	game.profile_path = "user://test_profile_decorui.cfg"
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "morning"
	loc.set_lang("en")

	# where each piece hangs: the design-space rects (1920x1080) painted by the art stream
	var f := FileAccess.open("res://assets/decor/layout.json", FileAccess.READ)
	check(f != null, "layout.json is readable")
	var layout: Dictionary = JSON.parse_string(f.get_as_text()) if f != null else {}
	for d in content.DECOR:
		var id: String = d["id"]
		check(content.DECOR_RECTS.has(id), "a spot for " + id)
		var r: Rect2 = content.DECOR_RECTS[id]
		check(r.position.x >= 0 and r.position.y >= 0 and r.end.x <= 1920 and r.end.y <= 1080, id + " is inside the scene")
		if layout.has(id):
			var l: Array = layout[id]
			check(absf(r.position.x - l[0]) < 0.5 and absf(r.position.y - l[1]) < 0.5 and absf(r.size.x - l[2]) < 0.5 and absf(r.size.y - l[3]) < 0.5, id + " matches layout.json")

	# nothing owned: nothing drawn; the shop has a Decorate button, the stock room has none
	main._render()
	main._go_room("stock")
	await process_frame
	check(_decor_nodes(main).is_empty() and main.find_child("DecorButton", true, false) == null, "stock room: no decorations and no Decorate button")
	main._go_room("shop")
	await process_frame
	check(_decor_nodes(main).is_empty(), "shop with nothing bought draws no decorations")
	var open_btn = main.find_child("DecorButton", true, false)
	check(open_btn != null and not open_btn.disabled, "the shop has a Decorate button")

	# the panel
	open_btn.pressed.emit()
	await process_frame
	check(main.morning_panel == "decor", "the button opens the decoration panel")
	var rate = main.find_child("DecorRate", true, false)
	var idx: float = float(game.decor_index_ppm(game.s["day"])) / 1000000.0
	check(rate != null and rate.text.contains("%.2f" % idx) and rate.text.to_lower().contains("simulated"), "the day rate is shown and marked as simulated (%s)" % (rate.text if rate != null else "none"))
	var rows: Array = main.find_children("DecorRow_*", "", true, false)
	check(rows.size() == content.DECOR.size(), "six rows")
	for d in content.DECOR:
		var id: String = d["id"]
		var row = main.find_child("DecorRow_" + id, true, false)
		check(row != null, "a row for " + id)
		if row == null:
			continue
		var price: int = game.decor_price(id)
		var all_text := ""
		for l in row.find_children("*", "Label", true, false):
			all_text += l.text + "|"
		check(all_text.contains(d["name"]["en"]) and all_text.contains(d["note"]["en"]), id + ": name and bonus in English")
		check(all_text.contains(str(price)), id + ": the price of the day is shown (%d)" % price)
		var buy = main.find_child("DecorBuy_" + id, true, false)
		check(buy != null and not buy.disabled, id + ": can buy with 90 coins at day 1 prices" if price <= game.s["cash"] else id + ": too dear")

	# buying: coins out, the plaque follows, the row turns into Owned
	var cash0: int = game.s["cash"]
	var price_p: int = game.decor_price("painting")
	main.find_child("DecorBuy_painting", true, false).pressed.emit()
	await process_frame
	check(game.decor_owned("painting") and game.s["cash"] == cash0 - price_p, "buying the painting spends its price")
	check(main.hud_coin_label.text == str(game.s["cash"]), "the coin plaque follows")
	check(main.morning_panel == "decor", "the panel stays open after a purchase")
	var again = main.find_child("DecorBuy_painting", true, false)
	check(again != null and again.disabled and again.text == "Owned", "an owned piece shows a disabled Owned button")
	# a piece that costs more than the coins left cannot be bought
	game.dev_set_cash(3)
	main._render()
	await process_frame
	var dear = main.find_child("DecorBuy_lights", true, false)
	check(dear != null and dear.disabled, "not enough coins: the button is off")
	# language
	loc.set_lang("pt")
	main._render()
	await process_frame
	var buy_pt = main.find_child("DecorBuy_fern", true, false)
	check(buy_pt != null and buy_pt.text == "Comprar", "Portuguese button text")
	check(main.find_child("DecorRow_fern", true, false).find_children("*", "Label", true, false).any(func(l): return l.text.contains(content.DECOR[2]["name"]["pt"])), "Portuguese name")
	var rate_pt = main.find_child("DecorRate", true, false)
	check(rate_pt != null and rate_pt.text.contains(("%.2f" % idx).replace(".", ",")) and rate_pt.text.to_lower().contains("simulada"), "Portuguese rate line")
	loc.set_lang("en")
	# Close
	main.find_child("DecorClose", true, false).pressed.emit()
	await process_frame
	check(main.morning_panel == "", "Close shuts the panel")

	# owned pieces hang in the shop where they were painted
	game.dev_set_cash(500)
	game.buy_decor("lights")
	game.buy_decor("rug")
	main._render()
	await process_frame
	var ids := []
	for n in _decor_nodes(main):
		ids.append(String(n.name).trim_prefix("Decor_"))
	ids.sort()
	check(ids == ["lights", "painting", "rug"], "only the owned pieces are drawn (%s)" % str(ids))
	var painting: TextureRect = main.find_child("Decor_painting", true, false)
	var pr: Rect2 = content.DECOR_RECTS["painting"]
	check(painting.texture != null and painting.texture.resource_path.ends_with("decor/painting.png"), "the painting uses its art")
	check(painting.mouse_filter == Control.MOUSE_FILTER_IGNORE, "decorations do not eat clicks")
	check(painting.position.distance_to(pr.position * (2.0 / 3.0)) < 0.5 and painting.size.distance_to(pr.size * (2.0 / 3.0)) < 0.5, "the painting sits on its spot")
	# a shelf with goods speaks for itself: no card over the counter; an empty one still says what to do
	check(main.find_child("ShopGuide", true, false) == null, "no card over the counter once the shelf is ready")
	var shelf_was: Variant = game.s["shelf"].duplicate(true)
	for slot in game.s["shelf"].size():
		game.s["shelf"][slot] = {"good": "", "qty": 0}
	main._render()
	await process_frame
	var hint: Label = null
	for l in main.find_children("*", "Label", true, false):
		if l.text == main._shop_hint() and l.text != "":
			hint = l
	var lr: Rect2 = content.DECOR_RECTS["lights"]
	check(game.shelf_goods().is_empty() and hint != null and hint.position.y + hint.size.y <= lr.position.y * (2.0 / 3.0) + 0.5, "the empty-shelf hint does not overlap the string lights")
	game.s["shelf"] = shelf_was
	main._render()
	await process_frame
	# the shelf still works under the decorations, and the shop is the only room that shows them
	main._set_shelf_focus(true)
	await process_frame
	var fr: Rect2 = main._fx(pr, true)
	var painting_f: TextureRect = main.find_child("Decor_painting", true, false)
	check(painting_f != null and painting_f.position.distance_to(fr.position * (2.0 / 3.0)) < 0.5, "in shelf focus the pieces follow the zoom")
	check(main.find_child("DecorButton", true, false) == null, "no Decorate button while arranging the shelf")
	main._set_shelf_focus(false)
	main._go_room("stock")
	await process_frame
	check(_decor_nodes(main).is_empty(), "the stock room shows no decorations")
	main._go_room("shop")
	await process_frame
	# a new season starts without pieces
	game.reset(12)
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	check(_decor_nodes(main).is_empty(), "a new season has no decorations")
	# testnet backend: the rate is the oracle's, and a day without a rate pauses buying
	var chain = root.get_node("Chain")
	chain.backend = "testnet"
	chain.web = {"day": 2, "season": 2, "omens": [0, 1, 2, 3, 0, 1, 2], "commits": ["", "", "", "", "", "", ""], "rate_ref": "10000000000000", "rates": {"1": "10000000000000", "2": "11500000000000"}, "decor": 0}
	game.reset(12)
	game.s["phase"] = "morning"
	game.dev_set_cash(500)
	main._render()
	main._go_room("shop")
	main._open_morning_panel("decor")
	await process_frame
	var orate = main.find_child("DecorRate", true, false)
	check(orate != null and orate.text.contains("Reflector") and orate.text.contains("1.15") and not orate.text.to_lower().contains("simulated"), "testnet panel names the oracle and shows its rate (%s)" % (orate.text if orate != null else "none"))
	var obuy = main.find_child("DecorBuy_painting", true, false)
	check(obuy != null and not obuy.disabled, "buying works with an oracle rate")
	obuy.pressed.emit()
	await process_frame
	check(game.decor_owned("painting") and game.s["cash"] == 500 - 23 and chain.decor_bought.has("painting"), "the purchase uses the oracle price and goes to the chain")
	chain.web["day"] = 3   # no rate for day 3 yet
	main._render()
	await process_frame
	var nrate = main.find_child("DecorRate", true, false)
	check(nrate != null and nrate.text.contains("No rate"), "a day without a rate says so (%s)" % (nrate.text if nrate != null else "none"))
	for d in content.DECOR:
		var nb = main.find_child("DecorBuy_" + d["id"], true, false)
		check(nb != null and nb.disabled, d["id"] + ": buying is paused without a rate")
	check(not game.buy_decor("clock"), "the game refuses too")
	chain.backend = "local"
	chain.web = {}
	chain.decor_bought = {}
	print("decor ui: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
