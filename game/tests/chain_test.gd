extends SceneTree
## T-009, T-040: testnet read-back helpers (fed with a fake snapshot), marks packing, no waiting between days.
## Run: godot --headless --path game --script res://tests/chain_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	# marks packing mirrors the contract: bit 0 reserve day 3, bit 1 reserve day 5, bit 2 scam, bits 3+ vault day
	check(chain.pack_marks({"reserve_3": true, "reserve_5": false, "vault_day": 3, "scam": true}) == 29, "pack: 1 + 4 + (3 << 3)")
	check(chain.pack_marks({"reserve_3": false, "reserve_5": false, "vault_day": 0, "scam": false}) == 0, "pack: all false")
	check(chain.pack_marks({"reserve_3": true, "reserve_5": true, "vault_day": 7, "scam": false}) == 1 + 2 + 56, "pack: day 7 vault")
	# a fake testnet snapshot
	chain.backend = "testnet"
	chain.web = {"day": 3, "season": 4, "counts": {"1": [2, 5, 0, 0], "2": [0, 0, 0, 0]}, "played": {"1": 1}, "summary": {"players": 10, "reserve_3": 6, "reserve_5": 5, "vault": 4, "scam": 3}, "marks_done": false}
	check(chain.season() == 4, "season from the snapshot")
	chain.recorded = {1: 1}
	var st: Dictionary = chain.choice_stats(1)
	check(st.get("same", -1) == 5 and st.get("total", -1) == 7, "5 of 7 players chose the same")
	check(chain.choice_stats(2).is_empty(), "no stats while nobody has played that night")
	check(chain.choice_stats(3).is_empty(), "no stats for an unrecorded night")
	check(chain.marks_summary().get("players", 0) == 10, "summary read-back")
	# sharing needs the testnet backend, the epilogue and a single write (INV-12)
	game.start_season(3)
	game.s["phase"] = "epilogue"
	chain.backend = "local"
	check(not game.share_marks(), "refused on the local backend")
	# T-092: season numbers belong to one contract. A save from another one is over, even with the same number.
	chain.backend = "testnet"
	chain.web = {"season": 1, "day": 1, "contract": "CNEW"}
	game.start_testnet_season()
	check(str(game.s.get("chain_contract", "")) == "CNEW" and not game.season_ended(), "a new run remembers its contract")
	game.s["chain_contract"] = "COLD"
	check(game.season_ended(), "same season number on another contract is over")
	game.s.erase("chain_contract")
	check(game.season_ended(), "a save from before the contract was recorded is over")
	chain.use_local()
	# no waiting (DEC-033): the whole week is open from the first morning, nothing is lost by taking time
	game.start_season(5)
	var cash := int(game.s["cash"])
	var trust := int(game.s["trust"])
	check(chain.open_days() == 7, "all seven days are open from the start")
	check(game.s["cash"] == cash and game.s["trust"] == trust, "taking time changes nothing")
	for d in range(1, 6):
		game.s["phase"] = "morning"
		game.open_shop()
		while game.customers_left():
			game.serve("decline")
		game.end_afternoon()
		if game.s["phase"] == "broker":
			game.broker_decide(0)
		game.choose(game.night_choices().filter(func(x): return x["enabled"])[0]["id"])
		game.to_summary()
		check(game.can_start_next_day(), "day %d can be followed by the next one without waiting" % d)
		if d < 5:
			game.next_day()
			check(game.s["phase"] == "morning", "the next day starts in the morning of day %d" % (d + 1))
	check(chain.recorded.size() == 5, "all five nights were recorded")
	print("chain: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
