extends SceneTree
## T-036: the counter notebook (villagers, prices, news) opened from the counter.
## Run: godot --headless --path game --script res://tests/guide_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _all_text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	if n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _all_text(c)
	return out

func _key(main: Node, code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	main._unhandled_key_input(e)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_guide.json"
	game.profile_path = "user://test_profile_guide.cfg"
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	for g in content.GOODS:
		game.s["stock"][g] = 8
	check(game.s.has("sold") and game.s["sold"].is_empty(), "no sale is remembered at the start")
	game.open_shop()
	await process_frame
	main._advance_serve()
	await process_frame
	check(main.find_child("GuideButton", true, false) is Button, "a Notebook button sits at the counter")
	check(main.find_child("Guide", true, false) == null, "the notebook starts closed")
	check(main.find_child("GuideBadge", true, false) != null, "a new day's page shows a badge on the button")
	# open with the button, close with Escape; Tab toggles
	main.find_child("GuideButton", true, false).pressed.emit()
	await process_frame
	check(main.find_child("Guide", true, false) != null, "the button opens the notebook")
	check(main.find_child("GuideBadge", true, false) == null, "opening the notebook clears the badge")
	_key(main, KEY_ESCAPE)
	await process_frame
	check(main.find_child("Guide", true, false) == null, "Escape closes it")
	_key(main, KEY_TAB)
	await process_frame
	check(main.find_child("Guide", true, false) != null, "Tab opens it")
	_key(main, KEY_TAB)
	await process_frame
	check(main.find_child("Guide", true, false) == null, "Tab closes it")
	# the tabs
	main._open_guide(1)
	await process_frame
	var txt: String = _all_text(main.find_child("Guide", true, false))
	var g0: String = content.GOODS[0]
	check("Preços" in txt, "tab 'Preços' exists")
	for g in content.GOODS:
		check(content.good_name(g, 2).to_lower() in txt.to_lower(), "prices list " + g)
	check("custo médio" in txt and "piso" in txt and "mercado" in txt and "fornecedor" in txt, "prices show cost, floor, market and supplier")
	check(("%s" % main._fmt(game.avg_cost(g0))) in txt, "average cost value shown")
	check(str(game.price_floor(g0)) in txt and str(game.market_price(g0)) in txt, "floor and market values shown")
	main._open_guide(2)
	await process_frame
	txt = _all_text(main.find_child("Guide", true, false))
	check(main._omen_line().split("\n")[0] in txt, "news tab repeats the day's omen line")
	main._open_guide(0)
	await process_frame
	txt = _all_text(main.find_child("Guide", true, false))
	for vid in content.VILLAGERS:
		check(content.VILLAGERS[vid]["short"]["pt"] in txt, "villager listed: " + vid)
	check("Ainda não sei" in txt, "unknown habits stay hidden before a sale")
	# a sale records what the villager took and at which price
	var c: Dictionary = game.current_customer()
	var vid: String = c["v"]
	game.propose(game.price_floor(c["good"]))
	check(game.s["sold"].has(vid) and game.s["sold"][vid]["good"] == c["good"] and int(game.s["sold"][vid]["unit"]) > 0, "a sale is remembered per villager")
	check(int(game.s["sold"][vid]["day"]) == game.s["day"], "with the day of the sale")
	# T-039: the day's sales by good, for the end-of-day list
	check(game.s.has("day_sales") and game.s["day_sales"].has(c["good"]), "the sale is counted under its good")
	check(int(game.s["day_sales"][c["good"]]["qty"]) == int(c["qty"]) and int(game.s["day_sales"][c["good"]]["coins"]) == int(game.s["sold"][vid]["unit"]) * int(c["qty"]), "with quantity and coins")
	var other: Dictionary = {}
	for o in game.s["market"]:
		if o["kind"] == "buy" and game.can_take_offer(o):
			other = o
			break
	if not other.is_empty():
		var before: int = int(game.s["day_sales"].get(other["good"], {}).get("coins", 0))
		game.take_offer(game.s["market"].find(other))
		check(int(game.s["day_sales"][other["good"]]["coins"]) == before + other["unit"] * other["qty"], "selling to another shop counts too")
	main._open_guide(0)
	await process_frame
	txt = _all_text(main.find_child("Guide", true, false))
	check(content.good_name(c["good"], 1).to_lower() in txt.to_lower(), "the villager's usual good appears after a sale")
	# english
	loc.set_lang("en")
	main._open_guide(1)
	await process_frame
	txt = _all_text(main.find_child("Guide", true, false))
	check("Prices" in txt and "avg cost" in txt and "floor" in txt, "english labels")
	loc.set_lang("pt")
	# an old save without the field loads
	game.s.erase("sold")
	game.s.erase("day_sales")
	game.s.erase("day_tips")
	game._commit()
	check(game.load_game() and game.s.has("sold") and game.s.has("day_sales") and game.s.has("day_tips"), "old saves get empty sold, day_sales and day_tips")
	# closing
	main._close_guide()
	await process_frame
	check(main.find_child("Guide", true, false) == null, "_close_guide closes it")
	game._begin_day(game.s["day"] + 1)
	check(game.s["day_sales"].is_empty() and int(game.s["day_tips"]) == 0, "a new day starts with no sales")
	print("guide: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
