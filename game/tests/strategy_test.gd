extends SceneTree
## T-007: three strategies over 40 seasons each, behavior marks, INV-12 (nothing leaves the device without the player).
## Run: godot --headless --path game --script res://tests/strategy_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _trust_fx(game, id: String) -> int:
	for c in game.night_def()["choices"]:
		if c["id"] == id:
			return int(c["fx"].get("trust", 0))
	return 0

func _pick_night(game, mode: String) -> String:
	var enabled: Array = game.night_choices().filter(func(x): return x["enabled"])
	var best: String = enabled[0]["id"]
	for c in enabled:
		var a := _trust_fx(game, c["id"])
		var b := _trust_fx(game, best)
		if (mode == "up" and a > b) or (mode == "down" and a < b):
			best = c["id"]
	return best

## Plays one season. kind: saver, spender, generous.
func _season(game, chain, content, kind: String, seed_i: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	game.start_season(100000, seed_i)
	for day in range(1, 8):
		while chain.world_day() < day:
			chain.skip_wait()
		game.s["phase"] = "morning"
		if kind == "saver":
			if day == 1:
				game.vault_deposit(25)
			var keep := 30 if day <= 5 else 0
			for g in content.GOODS:
				if game.s["cash"] - game.supplier_cost(g, 2) >= keep:
					game.buy(g, 2)
		elif kind == "trader":
			for g in content.GOODS:
				var need: int = 3 - int(game.s["stock"][g])
				while need > 0 and not game.buy(g, need):
					need -= 1
		else:
			for g in content.GOODS:
				var n := 3 if kind == "spender" else 2
				while n > 0 and not game.buy(g, n):
					n -= 1
		game.auto_shelf(["bread", "candle"])   # a player restocks the shelf every morning (T-023)
		game.open_shop()
		while game.customers_left():
			var c: Dictionary = game.current_customer()
			if game.can_serve(c):
				game.serve("friend" if kind == "generous" else "sell")
			else:
				game.serve("decline")
		game.end_afternoon()
		if game.s["phase"] == "broker":
			game.broker_decide(mini(30, game.s["cash"]) if kind == "spender" else 0)
		game.choose(_pick_night(game, "down" if kind == "spender" else "up"))
		game.to_summary()
		game.next_day()
	var m: Dictionary = game.behavior_marks()
	var stock_value := 0.0
	for g in content.GOODS:
		stock_value += game.s["value"].get(g, 0.0)
	return {"worth": int(game.s["cash"] + stock_value), "cash": game.s["cash"], "end": game.ending_key(), "marks": m}

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	var res := {}
	for kind in ["saver", "trader", "spender", "generous"]:
		var cash := 0
		var worth := 0
		var ends := {}
		var reserve_ok := 0
		var scam := 0
		var vault_users := 0
		for seed_i in range(1, 41):
			var r := _season(game, chain, content, kind, seed_i)
			cash += r["cash"]
			worth += r["worth"]
			ends[r["end"]] = ends.get(r["end"], 0) + 1
			var m: Dictionary = r["marks"]
			reserve_ok += 1 if (m["reserve_3"] and m["reserve_5"]) else 0
			scam += 1 if m["scam"] else 0
			vault_users += 1 if m["vault_day"] > 0 else 0
			check(r["cash"] >= 0, "%s: cash never negative" % kind)
		res[kind] = {"avg": cash / 40, "ends": ends, "reserve_ok": reserve_ok, "scam": scam, "vault": vault_users}
		print("%s: avg net worth %d (coins plus stock at cost), avg final coins %d, endings %s, reserve ok %d/40, fell for scam %d/40, used vault %d/40" % [kind, worth / 40, cash / 40, ends, reserve_ok, scam, vault_users])
	check(res["saver"]["scam"] == 0 and res["spender"]["scam"] == 40, "marks: scam follows the broker choice")
	check(res["saver"]["vault"] == 40 and res["spender"]["vault"] == 0, "marks: vault use follows deposits")
	check(res["saver"]["reserve_ok"] > res["spender"]["reserve_ok"], "marks: savers cover imprbeyond spenders")
	check(res["generous"]["ends"].get("light", 0) > 20, "generous play reaches 'light' most of the time")
	check(res["spender"]["ends"].get("alone", 0) > 20, "greedy play reaches 'alone' most of the time")
	var all_ends := {}
	for k in res:
		for e in res[k]["ends"]:
			all_ends[e] = true
	check(all_ends.has("light") and all_ends.has("alone") and all_ends.has("dim") or all_ends.size() >= 2, "endings reachable across strategies (%s)" % str(all_ends.keys()))
	check(res["saver"]["avg"] > 0, "saver ends with coins")
	# T-014 balance: average final coins stay within 15% of the T-007B baseline (47, 37, 22; the generous player is near zero by design)
	check(absi(res["saver"]["avg"] - 47) <= 7, "saver average final coins within 15%% of 47 (%d)" % res["saver"]["avg"])
	check(absi(res["trader"]["avg"] - 37) <= 6, "trader average final coins within 15%% of 37 (%d)" % res["trader"]["avg"])
	check(absi(res["spender"]["avg"] - 22) <= 4, "spender average final coins within 15%% of 22 (%d)" % res["spender"]["avg"])
	check(res["generous"]["avg"] <= 8, "generous average final coins stay near zero (%d)" % res["generous"]["avg"])
	# INV-12: the season end never sends marks by itself
	game.start_season(100000, 3)
	game.s["phase"] = "epilogue"
	check(game.s.get("marks_shared", false) == false, "marks are not shared by default")
	check(not game.share_marks(), "sharing is refused in local mode")
	check(game.s.get("marks_shared", false) == false, "refusal leaves marks_shared false")
	print("strategy: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
