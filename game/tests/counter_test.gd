extends SceneTree
## T-033/T-034: the afternoon screen seen from behind the counter, with the villager portraits.
## Run: godot --headless --path game --script res://tests/counter_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

## The texture the customer is drawn with: the standing figure behind the counter (or the bust as a fallback).
func _tex_of(who: Node) -> Texture2D:
	if who == null:
		return null
	var fig = who.find_child("Figure", true, false)
	if fig is TextureRect:
		return fig.texture
	return who.texture if who is TextureRect else null

func _all_text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	if n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _all_text(c)
	return out

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_counter.json"
	game.profile_path = "user://test_profile_counter.cfg"
	# every villager has the three expressions (cold, neutral, warm)
	for vid in content.VILLAGERS:
		for k in 3:
			var path := "res://assets/villagers/%s_%d.png" % [vid, k]
			check(ResourceLoader.exists(path), "portrait " + path)
			var body := "res://assets/villagers/%s_body_%d.png" % [vid, k]
			check(ResourceLoader.exists(body), "standing figure " + body)
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["stock"]["bread"] = 8
	game.s["stock"]["oil"] = 8
	game.s["stock"]["candle"] = 8
	game.s["stock"]["blanket"] = 8
	game.open_shop()
	await process_frame
	check(game.s["phase"] == "afternoon" and game.customers_left(), "a customer is waiting")
	check(main._counter_mode(), "counter mode while a customer waits")
	check(main.counter_bg.visible, "counter scene is the background")
	check(not main.scene_view.visible, "the old sea strip is hidden")
	check(main.content.offset_top == 0, "the content fills the window")
	check(main.bg_fill.visible and main.bg_fill.texture == main.counter_bg.texture and main.bg_fill.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED, "a darkened copy of the room fills the bars of a wide or tall window")
	# step 1: the customer arrives and talks; no price controls and no clutter yet
	check(main.serve_step == 0, "the visit starts with the greeting")
	check(main.find_child("CustomerDialogue", true, false) != null, "dialogue box with the first line")
	check(main.find_child("Propose", true, false) == null and main.find_child("CounterControls", true, false) == null, "no price controls during the greeting")
	check(not main.stock_strip.visible, "the stock strip is hidden at the counter")
	var texts := _all_text(main)
	check(not ("Cliente 1 de" in texts) and not ("Seu preço" in texts) and not ("Amizade" in texts), "no counters or price recap on screen")
	# Space advances to the price step
	var sp := InputEventKey.new()
	sp.keycode = KEY_SPACE
	sp.pressed = true
	main._unhandled_key_input(sp)
	await process_frame
	check(main.serve_step == 1, "Space moves to the price step")
	check(main.find_child("CustomerDialogue", true, false) == null, "the dialogue box gives way to the price controls")
	check(main.find_child("OrderBalloon", true, false) != null, "order balloon with the item and your stock")
	# the offer is a number input, not a slider
	var oi = main.find_child("OfferInput", true, false)
	check(oi is SpinBox and main.find_child("OfferSlider", true, false) == null, "the offer is a number input")
	if oi is SpinBox:
		var cc: Dictionary = game.current_customer()
		var flr: int = game.price_floor(cc["good"])
		check(int(oi.min_value) == flr and int(oi.value) == main.offer_unit, "input starts at the asking price, floor is the minimum")
		oi.value = flr + 1 if oi.max_value > flr else flr
		check(main.offer_unit == int(oi.value), "typing a number sets the offer")
		oi.value = 0
		check(main.offer_unit == flr, "a number below the floor becomes the floor")
	check(main.find_child("OfferMinus", true, false) is Button and main.find_child("OfferPlus", true, false) is Button, "big minus and plus buttons around the field")
	if oi is SpinBox and oi.max_value > oi.min_value:
		var before_v: int = main.offer_unit
		main.find_child("OfferPlus", true, false).pressed.emit()
		check(main.offer_unit == mini(before_v + 1, int(oi.max_value)), "plus raises the offer")
		main.find_child("OfferMinus", true, false).pressed.emit()
		check(main.offer_unit == before_v, "minus lowers it again")
	check(not ("Proposta: " in _all_text(main.find_child("CounterControls", true, false))), "the label does not repeat the number")
	check(main.find_child("TicketRange", true, false) != null, "the order ticket shows cost and what the village pays")
	var ot = main.find_child("OfferTotal", true, false)
	var cq: Dictionary = game.current_customer()
	check(ot is Label and str(main.offer_unit * int(cq["qty"])) in ot.text, "the total is on its own line")
	check(not ("Preço cada: " in _all_text(main.find_child("CounterControls", true, false))), "the label does not repeat the number")
	check(not ("Velas" in _all_text(main)) and main.find_child("Patience", true, false) == null, "patience stays hidden before the first counter-offer")
	for l in ["pt", "en"]:
		loc.set_lang(l)
		main._render()
		await process_frame
		var c: Dictionary = game.current_customer()
		var who = main.find_child("Customer", true, false)
		check(_tex_of(who) != null, "customer is art (" + l + ")")
		check(who is Control and who.clip_contents, "the figure is clipped by the counter (" + l + ")")
		var rel: int = game.s["rel"][c["v"]]
		var k := 2 if rel >= 4 else (0 if rel <= 1 else 1)
		check(who != null and _tex_of(who).resource_path.ends_with("%s_body_%d.png" % [c["v"], k]), "portrait follows friendship (" + l + ")")
		check(main.find_child("Propose", true, false) is Button, "Propose button (" + l + ")")
		check(main.find_child("LetGo", true, false) is Button, "Let go button (" + l + ")")
		check(main.find_child("CustomerSpeech", true, false) != null and main.find_child("OrderBalloon", true, false) != null, "speech and order balloons (" + l + ")")
	loc.set_lang("pt")
	# stock in the back but nothing on the shelf: the ticket says why Offer is greyed out
	var cg: Dictionary = game.current_customer()
	if not cg.is_empty():
		game.s["stock"][cg["good"]] = int(cg["qty"]) + 2
		for sl in game.s["shelf"]:
			sl["good"] = ""
			sl["qty"] = 0
		main._render()
		await process_frame
		check(main.find_child("ShelfShort", true, false) != null and main.find_child("Propose", true, false).disabled, "an empty shelf is explained on the ticket")
	# a warmer friendship shows another expression
	var c2: Dictionary = game.current_customer()
	game.s["rel"][c2["v"]] = 5
	main._render()
	await process_frame
	check(_tex_of(main.find_child("Customer", true, false)).resource_path.ends_with("%s_body_2.png" % c2["v"]), "friend shows the warm portrait")
	game.s["rel"][c2["v"]] = 0
	main._render()
	await process_frame
	check(_tex_of(main.find_child("Customer", true, false)).resource_path.ends_with("%s_body_0.png" % c2["v"]), "cold friendship shows the cold portrait")
	# the answer buttons still work
	var before: int = game.s["cust_idx"]
	main.find_child("LetGo", true, false).pressed.emit()
	await process_frame
	check(game.s["cust_idx"] == before + 1 or not game.customers_left(), "Let go moves to the next customer")
	# after the last customer the old market layout comes back
	while game.customers_left():
		game.serve("decline")
	await process_frame
	check(not main._counter_mode(), "no counter mode without customers")
	check(main.counter_bg.visible and main.counter_bg.texture.resource_path.ends_with("day_scene.webp") and not main.scene_view.visible, "the market is set in the daytime shop")
	check(main.stock_strip.visible, "the stock strip stays visible on the market")
	# T-039: the market is a set of wooden offer cards in two columns, with a seal that judges the price
	for nm in ["market_card", "market_seal_good", "market_seal_ok", "market_seal_bad", "market_arrow_buy", "market_arrow_sell"]:
		check(ResourceLoader.exists("res://assets/ui/%s.png" % nm), "market art " + nm)
	var cards: Array = main.find_children("OfferCard*", "", true, false)
	check(cards.size() == game.s["market"].size() and cards.size() > 0, "one card per market offer")
	check(main.find_child("MarketSells", true, false) != null and main.find_child("MarketBuys", true, false) != null, "sell and buy offers in two columns")
	var mtxt := _all_text(main)
	check(not ("[custo médio" in mtxt) and not ("[avg cost" in mtxt), "no bracketed jargon on the cards")
	check(main.find_children("Seal*", "", true, false).size() == cards.size(), "each card carries a verdict seal")
	check(main.find_child("WaitNight", true, false) is Button, "the wait-for-night button is there")
	check(main.find_child("LegendOfSeals", true, false) != null, "the seals have a legend")
	check(not ("order book" in mtxt), "no English jargon in the pt market text")
	loc.set_lang("en")
	main._render()
	await process_frame
	mtxt = _all_text(main)
	check("Sell to you" in mtxt or "Selling to you" in mtxt, "english column title")
	loc.set_lang("pt")
	# a sale answers with a visible "+N" and it survives the re-render
	main._sale_feedback(12)
	main._render()
	await process_frame
	var sf = main.find_child("SaleFloat", true, false)
	check(sf is Label and sf.text == "+12", "a sale floats its takings over the counter")
	print("counter: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
