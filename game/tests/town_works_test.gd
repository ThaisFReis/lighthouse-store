extends SceneTree
## T-088: the town works, shared by every player (Project Thruput). Coins live in the save; the chain only counts.
## Run: godot --headless --path game --script res://tests/town_works_test.gd
var failures := 0
var checks := 0
var game
var chain
var TW

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	for c in n.get_children():
		out += _text(c)
	return out

func town(round: int, left: int, mine: int, results := {}, status := "ready") -> void:
	chain.town = {"status": status, "round": round, "left": left, "raised": 30 - left, "mine": mine, "rounds": 40, "results": results}

func _initialize() -> void:
	game = root.get_node("Game")
	chain = root.get_node("Chain")
	var loc = root.get_node("Loc")
	TW = load("res://scripts/town_works.gd")
	game.save_path = "user://test_save_town.json"
	game.profile_path = "user://test_profile_town.cfg"
	game.reset(5)
	game.s["phase"] = "morning"
	chain.backend = "testnet"
	chain.web = {}
	check(not chain.town_enabled(), "no contract in the page: no town works")
	chain.web = {"town": "CTOWN"}
	check(chain.town_enabled(), "the page names the contract")

	game.s["cash"] = 12
	town(0, 30, 0, {}, "loading")
	check(not TW.can_donate(5), "not while connecting")
	town(0, 30, 0)
	check(TW.can_donate(5) and not TW.can_donate(13) and not TW.can_donate(0), "only coins the player has")
	town(0, 3, 0)
	check(not TW.can_donate(5) and TW.can_donate(3), "never more than the work needs")

	town(0, 30, 0)
	check(TW.donate(5), "donating")
	check(game.s["cash"] == 7 and not TW.pending().is_empty(), "coins are held while it is sent")
	check(not TW.can_donate(1), "one donation at a time")
	var key: String = TW.pending()["key"]
	town(0, 30, 0, {key: {"pending": true}})
	TW.sync()
	check(game.s["cash"] == 7 and not TW.pending().is_empty(), "still on its way")
	town(0, 25, 5, {key: {"pending": false, "ok": true}})
	TW.sync()
	check(game.s["cash"] == 7 and TW.pending().is_empty(), "counted: the coins are spent")
	TW.sync()
	check(game.s["cash"] == 7, "syncing again changes nothing")

	check(TW.donate(4), "a second donation")
	var key2: String = TW.pending()["key"]
	check(key2 != key and int(TW.pending()["before"]) == 5, "it remembers what the chain already had")
	town(0, 25, 5, {key2: {"pending": false, "ok": false}})
	TW.sync()
	check(game.s["cash"] == 7 and TW.pending().is_empty(), "not counted: the coins come back")

	# a reload loses the page's answer; the coins stay held until the page has read the chain
	town(0, 25, 5)
	TW.donate(2)
	check(game.load_game() and not TW.pending().is_empty(), "the pending donation is saved")
	town(0, 25, 5)
	TW.sync()
	check(game.s["cash"] == 5 and not TW.pending().is_empty(), "no answer yet: nothing is decided")

	# a new contract address: what was held for the old one comes back
	chain.web = {"town": "CNEW"}
	TW.sync()
	check(game.s["cash"] == 7 and TW.pending().is_empty(), "a new contract: the held coins come back")

	# a finished work is announced once; rounds seen for the first time are not
	game.reset(5)
	game.s["phase"] = "morning"
	town(6, 50, 0)
	TW.sync()
	check(game.s["log"].is_empty(), "arriving late: no announcement")
	town(7, 60, 0)
	TW.sync()
	TW.sync()
	check(game.s["log"].size() == 1 and str(game.s["log"][0]).contains("7"), "a work finished while playing is announced once")

	# the village bonus (T-097): a cash register for who helped, once the four works of that village are done
	chain.web = {"town": "CTOWN"}
	game.reset(5)
	game.s["phase"] = "morning"
	game.s["cash"] = 90
	town(9, 40, 0)
	TW.sync()
	check(not game.has_register() and not TW.waiting_register(), "looking at a village is not helping it")
	TW.donate(5)   # work 10, in the third village (works 9 to 12)
	var k3: String = TW.pending()["key"]
	town(9, 35, 5, {k3: {"pending": false, "ok": false}})
	TW.sync()
	check(not TW.waiting_register(), "a gift that was not counted is not help")
	TW.donate(5)
	k3 = TW.pending()["key"]
	town(9, 35, 5, {k3: {"pending": false, "ok": true}})
	TW.sync()
	check(TW.waiting_register() and not game.has_register(), "helped: waiting for the village")
	town(11, 60, 0)
	TW.sync()
	check(not game.has_register(), "the last work of the village is not done yet")
	town(12, 30, 0)
	TW.sync()
	TW.sync()
	check(game.has_register() and not TW.waiting_register(), "the village is done: the register is yours")
	check(game.s["log"].filter(func(l): return str(l).contains("cash register")).size() == 1, "and it is announced once")
	check(game.load_game() and game.has_register(), "it is saved")

	# what the register does (T-097)
	game.reset(5)
	game.s["phase"] = "morning"
	var market: int = game.market_price("bread")
	check(game.accept_limit(20.0) == 20 and game.price_ceiling("bread") == maxi(market, game.price_floor("bread")), "without it, nothing changes")
	game.set_ask("bread", market + 5)
	check(game.get_ask("bread") == market, "and no asking above the market")
	game.s["town"] = {"register": true}
	check(game.accept_limit(20.0) == 22 and game.accept_limit(3.0) == 4, "customers take 10 percent more, at least one coin")
	check(game.price_ceiling("bread") > market, "and the price may be set above the market")
	game.set_ask("bread", market + 50)
	check(game.get_ask("bread") == game.price_ceiling("bread"), "up to the new ceiling")

	# the register is seen on the counter: selling, in the shop and arranging the shelf (T-097)
	chain.backend = "offline"
	var shown: Node = load("res://main.tscn").instantiate()
	root.add_child(shown)
	await process_frame
	game.start_season(5)
	game.s["town"] = {"register": true}
	var views := {"shop": func(): shown.morning_room = "shop"; shown.shelf_focus = false, "shelf": func(): shown.shelf_focus = true,
		"selling": func(): game.open_shop(); shown.serve_step = 1}
	for view in views:
		views[view].call()
		shown._render()
		await process_frame
		var till: Control = shown.find_child("CashRegister", true, false)
		check(till != null and Rect2(0, 0, 1280, 720).encloses(Rect2(till.position, till.size)), "the register is on screen: " + view)
		var side := "register.png" if view == "selling" else "register_back.png"
		check(till != null and till.texture.resource_path.ends_with(side), "the side the player sees: " + view)
	shown.queue_free()
	await process_frame
	chain.backend = "testnet"

	# the screen
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	loc.set_lang("en")
	game.reset(5)
	game.s["phase"] = "morning"
	game.s["cash"] = 8
	chain.web = {}
	main._render()
	await process_frame
	check(main.find_child("TownButton", true, false) == null, "no contract: no button")
	chain.web = {"town": "CTOWN"}
	town(1, 40, 3)
	main._render()
	await process_frame
	check(main.find_child("TownButton", true, false) != null, "the shop has the button")
	main._open_morning_panel("town")
	await process_frame
	var panel = main.find_child("TownPanel", true, false)
	check(panel != null and main.find_child("TownGive5", true, false) != null and not main.find_child("TownGive5", true, false).disabled, "the panel offers to give")
	check(main.find_child("TownGive10", true, false).disabled, "10 is more than the player has")
	main.find_child("TownGive5", true, false).pressed.emit()
	await process_frame
	check(game.s["cash"] == 3 and main.find_child("TownSending", true, false) != null, "giving holds the coins and says it is being sent")
	check(chain.town_live, "while the panel is open the count is followed closely")
	main._close_morning_panel()
	await process_frame
	check(not chain.town_live, "closed: the usual pace again")
	main._open_morning_panel("town")
	await process_frame
	# the wall and the ranking (T-090), read from the contract's events by the page
	town(1, 40, 3)
	main._render()
	await process_frame
	check(main.find_child("TownQuiet", true, false) != null and main.find_child("TownFeed", true, false) == null, "nobody yet: one plain line")
	town(1, 40, 3)
	chain.town.merge({"givers": 4, "rank": 2,
		"feed": [{"who": "7Cb…Ak", "amount": 5, "you": false}, {"who": "9Sn…qT", "amount": 3, "you": true}],
		"top": [{"who": "7Cb…Ak", "total": 12, "you": false}, {"who": "9Sn…qT", "total": 8, "you": true}]})
	main._render()
	await process_frame
	var feed = main.find_child("TownFeed", true, false)
	var top = main.find_child("TownTop", true, false)
	check(feed != null and _text(feed).contains("7Cb…Ak") and _text(feed).contains("you"), "the wall names who gave last, and says which is you")
	check(top != null and _text(top).find("12") < _text(top).find("8") and _text(top).contains("4"), "the ranking is in order and counts the people")
	town(1, 40, 3, {}, "error")
	main._render()
	await process_frame
	check(main.find_child("TownOffline", true, false) != null, "the network is away: a plain note")
	loc.set_lang("pt")

	print("town works: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
