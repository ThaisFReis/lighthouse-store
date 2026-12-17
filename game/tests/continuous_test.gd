extends SceneTree
## T-040: continuous play (DEC-033). The player sets the pace; only a season that has not opened makes them wait.
## Run: godot --headless --path game --script res://tests/continuous_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _play_day(game) -> void:
	game.open_shop()
	while game.customers_left():
		game.serve("decline")
	game.end_afternoon()
	if game.s["phase"] == "broker":
		game.broker_decide(0)
	game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
	game.to_summary()

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	# the old waiting machinery is gone
	check(not chain.has_method("skip_wait"), "no skip_wait: there is nothing to skip")
	check(not chain.has_method("new_local_season") or chain.get_method_list().filter(func(m): return m["name"] == "new_local_season")[0]["args"].size() == 1, "a local season takes only a seed")

	# local: every omen is revealed at once and the week plays back to back
	game.start_season(11)
	check(chain.open_days() == 7, "local: seven days open")
	for d in range(1, 8):
		check(chain.omen(d) >= 0, "local: the omen of day %d is already revealed" % d)
	for d in range(1, 8):
		check(game.s["phase"] == "morning", "day %d starts in the morning, never in a waiting phase" % d)
		_play_day(game)
		if d < 7:
			check(game.can_start_next_day(), "day %d: the next day can start at once" % d)
			game.next_day()
	check(game.is_last_day(), "the week reached its last day")
	check(chain.recorded.size() == 7, "seven nights were recorded in order")

	# testnet, season not open yet: the only waiting left
	chain.backend = "testnet"
	chain.web = {"day": 0, "season": 3, "omens": [], "commits": [], "next_in": 90}
	chain.web_stamp = Time.get_unix_time_from_system()
	check(chain.open_days() == 0, "testnet: nothing is open before the season opens")
	check(chain.omen(1) == -1, "testnet: the omens are sealed before the opening")
	game.start_testnet_season()
	check(game.s["phase"] == "waiting", "testnet: waiting only for the season to open")
	check(not game.can_start_next_day(), "testnet: no day before the opening")

	# testnet, season open: the clock may say day 12 of 30 and the whole story is still open
	chain.web = {"day": 12, "season": 3, "omens": [2, 0, 3, 1, 1, 0, 2], "commits": [], "next_in": 3600}
	chain.web_stamp = Time.get_unix_time_from_system()
	check(chain.open_days() == 7, "testnet: seven story days open on rate day 12")
	check(chain.world_day() == 12, "testnet: the rate day still counts to 30")
	check(chain.omen(7) == 2, "testnet: the last omen is readable on rate day 12")
	game.check_waiting()
	check(game.s["phase"] == "morning", "testnet: the opening ends the wait")
	check(game.decor_day() == 12, "the decoration store prices by the rate day")
	chain.web = {"day": 30, "season": 3, "omens": [2, 0, 3, 1, 1, 0, 2], "commits": [], "next_in": 0}
	check(chain.world_day() == 30 and chain.open_days() == 7, "the window caps at 30 rate days and the story stays open")

	print("continuous: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
