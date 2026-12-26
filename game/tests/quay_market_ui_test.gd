extends SceneTree
## T-068: the quay market screen: villagers always there and marked simulated, real offers marked as real players,
## the form to post an offer, and a clear note when the player is offline.
## Run: godot --headless --path game --script res://tests/quay_market_ui_test.gd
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

const ME := "GME000000000000000000000000000000000000000000000000000ME"
const OTHER := "GOTHER0000000000000000000000000000000000000000000000OTHER"

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var loc = root.get_node("Loc")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_quayui.json"
	game.profile_path = "user://test_profile_quayui.cfg"
	game.reset(5)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	loc.set_lang("en")
	game.reset(5)
	game._stock_in("bread", 5, 15.0)
	game.s["cash"] = 100
	game.s["phase"] = "afternoon"
	game.s["customers"] = []
	game.s["market"] = game._make_market()
	var bread: int = content.CATALOGUE.find("bread")
	var web := func(book: Array) -> void:
		chain.web = {"player": ME, "day": 7, "season": 1, "days": 7, "omens": [1, 1, 1, 1, 1, 1, 1], "commits": ["", "", "", "", "", "", ""], "market": {"enabled": true, "ledger": 100, "book": book, "watched": {}, "results": {}, "error": ""}}
	chain.backend = "testnet"
	web.call([])
	main.market_tab = "village"
	main._render()
	await process_frame

	# the villagers: present with no other player, and marked as simulated
	check(main.find_child("MarketTab_village", true, false) != null and main.find_child("MarketTab_players", true, false) != null, "two tabs: village and players")
	check(main.find_child("OfferCard0", true, false) != null and main.find_child("OfferCard2", true, false) != null, "the three villager offers are shown")
	var txt: String = _all_text(main)
	check(txt.contains("simulated") and txt.contains("even when no other player is online"), "villager offers say they are simulated")
	check(main.find_child("TagOfferCard0", true, false).text.ends_with("simulated"), "each villager card carries the simulated tag")

	# the players tab with nobody online
	main.market_tab = "players"
	main._render()
	await process_frame
	check(main.find_child("PlayersEmpty", true, false) != null, "no real offers: a plain note, not an error")
	check(main.find_child("PostOffer", true, false) != null and not main.find_child("PostOffer", true, false).disabled, "the player can still post an offer")
	main.market_tab = "village"
	main._render()
	await process_frame
	check(main.find_child("OfferCard1", true, false) != null, "and the villagers are still there")

	# real offers, marked as real players
	web.call([{"id": "7", "poster": OTHER, "side": 0, "good": bread, "qty": 2, "unit": 3, "expires": 1000, "status": 0, "taker": ""},
		{"id": "8", "poster": OTHER, "side": 1, "good": bread, "qty": 1, "unit": 9, "expires": 1000, "status": 0, "taker": ""}])
	main.market_tab = "players"
	main._render()
	await process_frame
	var tag = main.find_child("TagPlayerOffer7", true, false)
	check(tag != null and tag.text.ends_with("real player"), "a real offer is tagged as a real player")
	var who = main.find_child("WhoPlayerOffer7", true, false)
	check(who != null and who.text.begins_with("Player GOTHER"), "and shows who posted it")
	var acc = main.find_child("PlayerAccept7", true, false)
	check(acc != null and not acc.disabled, "accepting a seller's offer is possible with the coins")
	acc.pressed.emit()
	await process_frame
	check(game.s["cash"] == 94, "accepting holds the coins at once")
	check(main.find_child("PlayerOffer7", true, false) == null, "the offer being taken leaves the screen")
	check(main.find_child("PlayerAccept8", true, false) != null, "the other offer is still there")

	# the form
	main.find_child("PostOffer", true, false).pressed.emit()
	await process_frame
	check(main.market_tab == "post" and main.find_child("OfferForm", true, false) != null, "the form opens")
	check(main.find_child("FormPublish", true, false) != null and not main.find_child("FormPublish", true, false).disabled, "a sale of stock can be published")
	main._form_set_side(1)
	await process_frame
	main.mk_qty = 3
	main.mk_price = 400
	main._render()
	await process_frame
	check(main.find_child("FormPublish", true, false).disabled and main.find_child("FormWhy", true, false) != null, "wanting more than you can pay: disabled, with the reason")
	main.mk_price = 4
	main._render()
	await process_frame
	check(not main.find_child("FormPublish", true, false).disabled, "a price you can pay is accepted")
	var cash0: int = game.s["cash"]
	main.find_child("FormPublish", true, false).pressed.emit()
	await process_frame
	check(game.s["cash"] == cash0 - 12 and main.market_tab == "players", "publishing holds the coins and goes back to the list")
	check(main.find_child("OwnOffers", true, false) != null and _all_text(main.find_child("OwnOffers", true, false)).contains("sending"), "the new offer is listed while it is sent")

	# decorations in the players' market (T-085)
	main.market_tab = "players"
	game.s["cash"] = 100
	game.s["decor"]["clock"] = true
	web.call([{"id": "9", "poster": OTHER, "side": 0, "good": content.CATALOGUE.size() + 2, "qty": 1, "unit": 8, "expires": 1000, "status": 0, "taker": ""}])
	main._render()
	await process_frame
	var piece = main.find_child("PlayerOffer9", true, false)
	check(piece != null and _all_text(piece).contains("Fern"), "a decoration offer names the piece")
	main._open_market_form()
	await process_frame
	check(main._form_goods().has("clock"), "an owned piece can be offered for sale")
	main.mk_good = "clock"
	main._set_form_defaults()
	main._render()
	await process_frame
	check(main.mk_qty == 1 and main.mk_max_qty() == 1, "one piece per offer")
	check(_all_text(main.find_child("OfferForm", true, false)).contains("Wall clock"), "the form names the piece")
	check(main.mk_price == 15, "with no rate today the suggested price is the piece's base price, not 1 coin")
	main._form_set_side(1)
	await process_frame
	check(main._form_goods().has("rug") and not main._form_goods().has("clock"), "only pieces not owned can be asked for")
	# a piece the store no longer sells says where it can still be had (T-086)
	game.s["decor_had"] = {"rug": true}
	var panel: Control = main._decor_panel()
	check(panel.find_child("DecorBuy_rug", true, false).text == "Market only", "a sold piece: the button says it is only at the market")
	panel.free()
	main.market_tab = "players"

	# Portuguese, and offline
	loc.set_lang("pt")
	main._render()
	await process_frame
	check(_all_text(main).contains("Vende"), "the own offers read in Portuguese")
	main.market_tab = "village"
	main._render()
	await process_frame
	check(main.find_child("TagOfferCard0", true, false).text.ends_with("simulado"), "villagers are marked simulado in Portuguese")
	chain.backend = "local"
	chain.web = {}
	main.market_tab = "players"
	main._render()
	await process_frame
	check(main.find_child("PlayersOffline", true, false) != null, "offline: the tab explains where the offers come from")
	check(main.find_child("OfferCard0", true, false) == null and main.find_child("MarketTab_village", true, false) != null, "and the village tab is one click away")
	print("quay market ui: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
