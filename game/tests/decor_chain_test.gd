extends SceneTree
## T-037: on the testnet backend the decoration prices come from the contract's day rates, with the same
## integer rounding as the contract, and a purchase is also sent to the chain.
## Run: godot --headless --path game --script res://tests/decor_chain_test.gd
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
	game.save_path = "user://test_save_decorchain.json"
	game.profile_path = "user://test_profile_decorchain.cfg"
	# local backend: simulated, no chain call
	game.start_season(100000, 8)
	check(chain.decor_source() == "simulated", "the local backend says simulated")
	check(chain.decor_rate(1) == [1000000, 1000000], "local day 1 rate is 1.0 over 1.0")
	# a fake testnet snapshot: rates have 14 decimals and come as strings
	chain.backend = "testnet"
	chain.web = {"day": 4, "season": 2, "rate_ref": "10000000000000", "rates": {"1": "10000000000000", "2": "11500000000000", "3": "9775000000000", "4": "11000000000000"}, "decor": 0}
	check(chain.decor_source() == "oracle", "the testnet backend says oracle")
	check(chain.decor_rate(2) == [11500000000000, 10000000000000], "day 2 rate over the reference, as integers")
	check(chain.decor_rate(5).is_empty(), "a day without a rate has none")
	check(chain.decor_rate(0).is_empty(), "day 0 has none")
	game.reset(8)
	chain.web["day"] = 2   # on the testnet backend the price is the one of the chain's current world day
	game.s["phase"] = "morning"
	game.dev_set_cash(500)
	check(game.decor_index_ppm(2) == 1150000, "the index in millionths comes from the rates")
	# same integer rule as the contract tests: 20 -> 23, fern 10 -> 12, bottle 25 at 1.10 -> 28
	check(game.decor_price("painting") == 23, "painting at 1.15 costs 23")
	check(game.decor_price("fern") == 12, "fern at 1.15 rounds 11.5 up to 12")
	chain.web["day"] = 3
	check(game.decor_price("painting") == 20 and game.decor_price("lights") == 30, "at 0.9775 prices round up to 20 and 30")
	chain.web["day"] = 4
	check(game.decor_price("bottle") == 28, "bottle at 1.10 costs 28")
	# no rate yet for the day: no price, no purchase
	chain.web["day"] = 5
	check(game.decor_price("painting") == -1, "no rate, no price")
	var cash: int = game.s["cash"]
	check(not game.buy_decor("painting") and game.s["cash"] == cash and not game.decor_owned("painting"), "cannot buy without a day rate")
	# buying on the testnet backend records the call for the chain
	chain.web["day"] = 4
	check(game.buy_decor("bottle") and game.s["cash"] == cash - 28, "bought at the chain price")
	check(chain.decor_bought.has("bottle") and chain.decor_bought["bottle"] == {"day": 4, "paid": 28, "index": 3}, "the purchase is queued for the chain with day, price and contract index")
	# the chain's own list of owned pieces is read back (bit i = piece i)
	chain.web["decor"] = (1 << 3) | (1 << 0)
	check(chain.decor_on_chain("bottle") and chain.decor_on_chain("painting") and not chain.decor_on_chain("rug"), "owned pieces read back from the snapshot")
	# the local backend never queues anything
	chain.backend = "local"
	chain.decor_bought = {}
	game.start_season(100000, 8)
	game.dev_set_cash(100)
	check(game.buy_decor("rug") and chain.decor_bought.is_empty(), "local purchases stay local")
	print("decor chain: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
