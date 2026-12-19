extends SceneTree
## T-059: whole-story simulation. Many seasons are played for 21 days with four different play styles (all goods, only
## staples, stingy, generous) through scenes, baskets, rotating goods, works, nights, epilogues and save/load. Checks that
## nothing sticks and that the invariants of the numbers, the scenes and the goods hold on every day.
## Run: godot --headless --path game --script res://tests/sim21_test.gd
var failures := 0
var checks := 0
var scenes_seen_by_style := {}

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		if failures <= 40:
			printerr("FAIL: ", m)

func _invariants(game, content, tag: String) -> void:
	check(int(game.s["cash"]) >= 0, tag + ": cash never negative")
	check(int(game.s["trust"]) >= 0 and int(game.s["trust"]) <= content.MAX_TRUST, tag + ": trust in range")
	for g in game.s["stock"]:
		check(int(game.s["stock"][g]) >= 0, tag + ": stock of %s not negative" % g)
	for v in game.s["rel"]:
		check(int(game.s["rel"][v]) >= 0 and int(game.s["rel"][v]) <= 5, tag + ": relationship of %s in 0..5" % v)
	var seen: Array = game.s["seen_scenes"]
	var uniq := {}
	for id in seen:
		uniq[id] = true
	check(uniq.size() == seen.size(), tag + ": no scene seen twice")
	for w in game.s["built"]:
		check(content.WORKS.has(w), tag + ": built work is known: " + str(w))

func _day(game, content, style: String, rng: RandomNumberGenerator, tag: String) -> void:
	game.s["phase"] = "morning"
	# the story scene of the day, if one is offered (never forced; the styles skip some)
	var sc: Dictionary = game.scene_offer()
	if not sc.is_empty():
		check(game.scene_open_for_test(sc), tag + ": the offered scene is open: " + str(sc["id"]))
		var w: Dictionary = sc.get("when", {})
		if w.has("day"):
			check(int(game.s["day"]) == int(w["day"]), tag + ": %s is offered on its day" % sc["id"])
		if style != "skip" and (style != "stingy" or rng.randf() < 0.6):
			check(game.play_scene(sc["id"]), tag + ": scene plays: " + str(sc["id"]))
	# buying
	var goods: Array = game.goods_open()
	# a good that is not on sale today cannot be bought
	for g in content.CATALOGUE:
		if not goods.has(g) and int(game.s["stock"].get(g, 0)) == 0:
			check(not game.buy(g, 1), tag + ": %s is not on sale today and cannot be bought" % g)
	var want: Array = []
	if style == "staples":
		want = ["bread", "candle"]
	else:
		want = goods.duplicate()
		want.shuffle()
		want = want.slice(0, 5)
	for g in want:
		var q := 3 if style != "stingy" else 1
		while q > 0 and not game.buy(g, q):
			q -= 1
	game.auto_shelf(want)
	# works
	if style == "generous" or (style == "all" and rng.randf() < 0.3):
		for wid in content.WORK_ORDER:
			if not game.work_built(wid) and int(game.s["cash"]) > 40:
				game.donate(wid, 10)
	game.open_shop()
	var guard := 0
	while game.customers_left() and guard < 80:
		guard += 1
		var c: Dictionary = game.current_customer()
		if c.is_empty():
			break
		var act := "sell" if game.can_serve(c) else "decline"
		if style == "stingy" and rng.randf() < 0.2:
			act = "decline"
		game.serve(act)
	check(guard < 80, tag + ": the customer queue ends")
	game.end_afternoon()
	if game.s["phase"] == "broker":
		game.broker_decide(0)
	var ch: Array = game.night_choices().filter(func(x): return x["enabled"])
	check(ch.size() > 0, tag + ": a night always has an enabled choice")
	game.choose(ch[rng.randi() % ch.size()]["id"])
	game.to_summary()
	_invariants(game, content, tag)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_sim21.json"
	game.profile_path = "user://test_profile_sim21.cfg"
	var rng := RandomNumberGenerator.new()
	var styles := ["all", "staples", "stingy", "generous", "skip"]
	var totals := {}
	for seed_i in range(1, 41):
		var style: String = styles[seed_i % styles.size()]
		rng.seed = seed_i * 7919
		game.pack_s1 = false
		game.start_season(seed_i * 31)
		game.prologue_seen = true
		var tag := "seed %d %s" % [seed_i, style]
		var day_now := 1
		var guard := 0
		while guard < 40:
			guard += 1
			day_now = int(game.s["day"])
			_day(game, content, style, rng, tag)
			if game.s["phase"] == "summary" and day_now < 21 and not game.is_last_day():
				game.next_day()
			elif game.is_last_day():
				game.next_day()
				check(game.s["phase"] == "epilogue", tag + ": a last day of a week ends in the epilogue (day %d, %s)" % [day_now, game.s["phase"]])
				# save and load round trip at the chapter break
				game.save_game()
				var before: String = JSON.stringify(game.s)
				check(game.load_game(), tag + ": the save loads")
				check(int(game.s["day"]) == day_now, tag + ": the save keeps the day")
				if game.is_story_end():
					break
				check(game.continue_story(), tag + ": the story goes on after day %d" % day_now)
			else:
				check(false, tag + ": stuck in phase " + str(game.s["phase"]))
				break
		check(int(game.s["day"]) == 21 and game.is_story_end(), tag + ": the story reaches day 21 (day %d)" % int(game.s["day"]))
		check(game.s["phase"] == "epilogue", tag + ": ends in the epilogue")
		var n: int = game.s["seen_scenes"].size()
		totals[style] = int(totals.get(style, 0)) + n
		scenes_seen_by_style[style] = n
		if style == "stingy":
			check(game.pack_s1 == game.s["seen_scenes"].has("inauguration"), tag + ": the pack goes with the scene")
		elif style != "skip":
			check(game.s["seen_scenes"].has("inauguration") and game.pack_s1, tag + ": inauguration seen on day 2 of season 1, pack granted")
		else:
			check(n == 0, tag + ": a player who skips scenes sees none")
	print("scenes seen, summed per style: ", totals)
	for st in ["all", "staples", "generous"]:
		check(int(totals.get(st, 0)) >= 8 * 6, "style %s sees a good share of the scenes (%d)" % [st, int(totals.get(st, 0))])
	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.profile_path)
	print("sim21: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
