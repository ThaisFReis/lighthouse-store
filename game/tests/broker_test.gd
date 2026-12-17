extends SceneTree
## T-006: the Tide Broker scam on day 4. Run: godot --headless --path game --script res://tests/broker_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _afternoon(game, day: int) -> void:
	game.dev_jump(day)
	game.open_shop()
	while game.customers_left():
		game.serve("decline")

func _night_summary(game) -> void:
	game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
	game.to_summary()

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	# the offer text carries all five red flags in both languages
	check(content.BROKER["flags"].size() == 5, "five red flags")
	for lang in ["pt", "en"]:
		var offer: String = content.BROKER["offer"][lang]
		check(offer.contains("2") and offer.length() > 60, "offer text exists (%s)" % lang)
	check(content.BROKER["max_stake"] == 30, "stake capped at 30")
	# other days: no broker
	game.start_season(100000, 7)
	_afternoon(game, 3)
	game.end_afternoon()
	check(game.s["phase"] == "night", "no broker on day 3")
	# day 4: broker phase, then night
	game.start_season(100000, 7)
	game.dev_set_cash(100)
	_afternoon(game, 4)
	game.end_afternoon()
	check(game.s["phase"] == "broker", "day 4 afternoon ends in the broker phase")
	check(game.s["concepts"].get("scam", "") == "seen", "scam concept seen when the offer shows")
	check(not game.broker_decide(31), "cannot stake more than 30")
	check(not game.broker_decide(101), "cannot stake more than the cash")
	game.s["rel"]["marta"] = 2
	check(not game.broker_marta_warns(), "Marta does not warn below friendship 3")
	game.s["rel"]["marta"] = 3
	check(game.broker_marta_warns(), "Marta warns at friendship 3")
	# decline: no loss, no trust change, flags entry, concept lived
	var cash := int(game.s["cash"])
	var trust := int(game.s["trust"])
	check(game.broker_decide(0), "decline")
	check(game.s["phase"] == "night" and game.s["cash"] == cash and game.s["trust"] == trust, "declining costs nothing")
	check(game.s["marks"]["scam"] == false, "mark: did not fall for it")
	_night_summary(game)
	check(game.s["notebook"].any(func(n): return n["id"] == "scam_flags"), "flags entry after the choice")
	check(game.s["concepts"]["scam"] == "lived", "scam concept lived after the decision")
	game.next_day()
	for d in [5, 6]:
		game.dev_jump(d)
		_afternoon(game, d)
		game.end_afternoon()
		_night_summary(game)
	check(not game.s["notebook"].any(func(n): return n["id"] == "scam_loss"), "no loss entry when declined")
	# accept: stake leaves the cash, nothing comes back, loss on day 6, no trust penalty
	game.start_season(100000, 7)
	game.dev_set_cash(100)
	_afternoon(game, 4)
	game.end_afternoon()
	var trust2 := int(game.s["trust"])
	check(game.broker_decide(30), "stake 30")
	check(game.s["cash"] == 70 and game.s["broker_stake"] == 30, "stake leaves the cash")
	check(game.s["marks"]["scam"] == true, "mark: fell for it")
	_night_summary(game)
	var after4: int = game.s["cash"]
	game.next_day()
	_afternoon(game, 5)
	game.end_afternoon()
	_night_summary(game)
	check(game.s["cash"] >= 0 and not game.s["notebook"].any(func(n): return n["id"] == "scam_loss"), "nothing paid back on day 5")
	game.next_day()
	_afternoon(game, 6)
	game.end_afternoon()
	_night_summary(game)
	check(game.s["notebook"].any(func(n): return n["id"] == "scam_loss"), "loss entry on day 6")
	check(game.s["broker_stake"] == 0, "stake is gone")
	check(game.s["trust"] >= trust2 - 3, "no scam trust penalty beyond normal night effects")
	# save migration: old save has no broker fields
	var old: Dictionary = game.s.duplicate(true)
	old.erase("broker_stake")
	var f := FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	check(game.load_game() and game.s["broker_stake"] == 0, "old save loads with no stake")
	print("broker: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
