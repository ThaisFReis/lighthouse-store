extends SceneTree
## T-041 (DEC-038): the story goes on after the first week. Chapters 2 and 3 are weeks 2 and 3 of seven days, played off
## chain: the omen of a later week is derived from the season's public commitments, so the contract does not change.
## Run: godot --headless --path game --script res://tests/weeks_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _play_day(game, content) -> void:
	game.s["phase"] = "morning"
	for g in ["bread", "candle"]:
		var need: int = 3 - int(game.s["stock"][g])
		while need > 0 and not game.buy(g, need):
			need -= 1
	game.auto_shelf(["bread", "candle"])
	game.open_shop()
	while game.customers_left():
		var c: Dictionary = game.current_customer()
		game.serve("sell" if game.can_serve(c) else "decline")
	game.end_afternoon()
	if game.s["phase"] == "broker":
		game.broker_decide(0)
	game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
	game.to_summary()
	game.next_day()

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var chain = root.get_node("Chain")
	game.save_path = "user://test_save_weeks.json"

	check(content.CHAPTERS == 3 and content.DAYS == 7, "three chapters of seven days")

	# omens of later weeks: from the public commitments; week 1 is the contract's own omen
	game.start_season(21)
	for d in range(1, 8):
		check(chain.omen_week(1, d) == chain.omen(d), "week 1 uses the revealed omen (day %d)" % d)
		for k in [2, 3]:
			var o: int = chain.omen_week(k, d)
			check(o >= 0 and o <= 3, "week %d day %d omen is 0..3" % [k, d])
			check(o == chain.omen_week(k, d), "week %d day %d omen is repeatable" % [k, d])
	var seen := {}
	var differs := 0
	for seed_i in range(1, 60):
		game.start_season(seed_i)
		for d in range(1, 8):
			seen[chain.omen_week(2, d)] = true
			if chain.omen_week(2, d) != chain.omen_week(3, d):
				differs += 1
	check(seen.size() == 4, "all four staples can run short in week 2 (%d)" % seen.size())
	check(differs > 50, "week 3 is not a copy of week 2 (%d)" % differs)

	# helpers on the story day
	game.start_season(33)
	game.s["day"] = 10
	check(game.day_in_week() == 3 and game.chapter() == 2, "day 10 is day 3 of chapter 2")
	game.s["day"] = 21
	check(game.day_in_week() == 7 and game.chapter() == 3 and game.is_last_day(), "day 21 closes chapter 3")
	game.s["day"] = 14
	check(game.is_last_day() and not game.is_story_end(), "day 14 closes a week, not the story")
	game.s["day"] = 21
	check(game.is_story_end(), "day 21 ends the story")

	# playing week 1 to its epilogue; then the story goes on
	game.start_season(33)
	game.dev_jump(1)
	for day in range(1, 8):
		_play_day(game, content)
	check(game.s["phase"] == "epilogue" and game.s["day"] == 7, "week 1 ends in the epilogue")
	check(game.can_continue(), "the epilogue offers to go on")
	var cash: int = game.s["cash"]
	var rel_before: Dictionary = game.s["rel"].duplicate()
	var seen_before: Array = game.s["seen_scenes"].duplicate()
	var built_before: Dictionary = game.s["built"].duplicate()
	check(game.continue_story(), "continue_story works from the epilogue")
	check(game.s["day"] == 8 and game.s["phase"] == "morning" and game.chapter() == 2, "day 8, morning, chapter 2")
	check(game.s["cash"] == cash, "the shop keeps its coins")
	check(game.s["rel"] == rel_before and game.s["seen_scenes"] == seen_before and game.s["built"] == built_before, "relations, scenes and works carry over")
	check(game.scarce_good() in content.GOODS, "a scarce staple on day 8 (%s)" % game.scarce_good())
	check(game.night_def()["id"] == content.NIGHTS[0]["id"], "week 2 night 1 reuses the first night")
	check(game.night_text().begins_with(Loc_week_prefix(content, 2)), "the night opens with the week-2 echo line")
	check(not game.continue_story(), "cannot continue outside the epilogue")

	# week 2 and week 3
	for day in range(8, 15):
		check(game.s["day"] == day, "day %d reached" % day)
		check(game.scarce_good() in content.GOODS, "scarce staple on day %d" % day)
		_play_day(game, content)
	check(game.s["phase"] == "epilogue" and game.s["day"] == 14 and game.can_continue(), "week 2 ends in an epilogue that offers to go on")
	check(game.continue_story() and game.s["day"] == 15 and game.chapter() == 3, "chapter 3 starts on day 15")
	for day in range(15, 22):
		_play_day(game, content)
	check(game.s["phase"] == "epilogue" and game.s["day"] == 21, "the story ends on day 21")
	check(not game.can_continue(), "nothing to continue after day 21")

	# a saved game in week 2 loads with its day
	game.start_season(34)
	game.dev_jump(1)
	for day in range(1, 8):
		_play_day(game, content)
	game.continue_story()
	for day in range(8, 11):
		_play_day(game, content)
	game.save_game()
	game.reset(0)
	check(game.load_game() and game.s["day"] == 11 and game.chapter() == 2, "week 2 save loads on day 11")

	# the finance cycles close at the end of each week: the free vault pays out on day 14
	game.start_season(35)
	game.dev_jump(1)
	for day in range(1, 8):
		_play_day(game, content)
	game.continue_story()
	game.s["cash"] = 100
	game.vault_deposit(40)
	for day in range(8, 14):
		_play_day(game, content)
	check(game.s["vault"] > 0.0, "the vault still holds coins before the end of the week")
	_play_day(game, content)
	check(game.s["day"] == 14 and game.s["phase"] == "epilogue" and game.s["vault"] == 0.0, "the vault is paid out at the end of week 2")

	for f in ["user://test_save_weeks.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("weeks: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)

func Loc_week_prefix(content, week: int) -> String:
	return String(content.WEEK_ECHO[week]["pt" if root.get_node("Loc").lang == "pt" else "en"])
