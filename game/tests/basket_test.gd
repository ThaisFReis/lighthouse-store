extends SceneTree
## T-050 (stage 2, DEC-037): anonymous customer groups and basket orders (1 to 3 different goods per customer).
## Run: godot --headless --path game --script res://tests/basket_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_basket.json"

	# anonymous groups: neighbours, fishermen, children; no relationship level, pt and en names, wants agree with DEMAND
	for gid in ["neighbours", "fishermen", "children"]:
		check(content.WALKERS.has(gid), "group " + gid)
		if not content.WALKERS.has(gid):
			continue
		var w: Dictionary = content.WALKERS[gid]
		check(w["short"].has("pt") and w["short"].has("en"), gid + ": bilingual name")
		check(w["lines"].size() == 3, gid + ": three arrival lines")
		for l in w["lines"]:
			check(String(l["pt"]).contains("{item}") and String(l["en"]).contains("{item}"), gid + ": line names the item")
		for g in w["wants"]:
			check(g in content.CATALOGUE and gid in content.DEMAND[g], "%s wants %s and the demand table agrees" % [gid, g])
		check(not content.VILLAGERS.has(gid), gid + " is not a resident")
	check(content.person("marta") == content.VILLAGERS["marta"] and content.person("neighbours") == content.WALKERS["neighbours"], "person() finds both")

	# queues over many seasons: 4 people a day, 1 to 3 different goods each, follow-ups belong to the same person
	var lines_hist := {1: 0, 2: 0, 3: 0}
	var orders := {}
	for g in content.CATALOGUE:
		orders[g] = 0
	var walkers_seen := {}
	for season in range(1, 161):
		for d in [2, 4, 5, 6, 16]:
			game.reset(7)
			game.s["season_id"] = season * 104729
			game.s["day"] = d
			game.s["built"] = {"bakery": true, "school": true}
			game.s["phase"] = "morning"
			game.open_shop()
			var cs: Array = game.s["customers"]
			var people := 0
			var i := 0
			while i < cs.size():
				var c: Dictionary = cs[i]
				check(not c.get("follow", false), "a queue never starts a person with a follow-up")
				people += 1
				var goods := [c["good"]]
				var j := i + 1
				while j < cs.size() and cs[j].get("follow", false):
					check(cs[j]["v"] == c["v"], "a follow-up belongs to the same person")
					check(not cs[j]["good"] in goods, "a basket has different goods")
					goods.append(cs[j]["good"])
					j += 1
				check(goods.size() >= 1 and goods.size() <= 3, "a basket has 1 to 3 goods (%d)" % goods.size())
				lines_hist[goods.size()] += 1
				for k in range(i, j):
					orders[cs[k]["good"]] += 1
					check(int(cs[k]["qty"]) >= 1 and int(cs[k]["qty"]) <= 4, "1 to 4 units a line")
				if content.WALKERS.has(c["v"]):
					walkers_seen[c["v"]] = true
				i = j
			check(people == game.CUSTOMERS_PER_DAY, "4 people a day (%d)" % people)
	check(lines_hist[2] > 0 and lines_hist[3] > 0, "baskets of two and of three goods do happen")
	check(lines_hist[1] > lines_hist[2] and lines_hist[2] > lines_hist[3], "most customers take one good, fewer take two, fewest three")
	check(walkers_seen.size() == 3, "all three anonymous groups come (%d)" % walkers_seen.size())
	for g in content.CATALOGUE:
		check(int(orders[g]) >= 5, "%s gets orders over the sample (%d)" % [g, orders[g]])

	# a follow-up only comes if the customer was served: a refusal sends the person away
	game.reset(7)
	game.s["season_id"] = 31337
	var found := false
	for season in range(1, 200):
		game.s["season_id"] = season * 7
		game.s["day"] = 2
		game.s["phase"] = "morning"
		game.open_shop()
		var cs2: Array = game.s["customers"]
		if cs2.size() > 4 and cs2[1].get("follow", false):
			found = true
			var before: int = cs2.size()
			game.s["cust_idx"] = 0
			var n_follow := 0
			var k := 1
			while k < cs2.size() and cs2[k].get("follow", false):
				n_follow += 1
				k += 1
			game.serve("decline")
			check(game.s["cust_idx"] == 1 + n_follow, "declining the first line skips the person's follow-ups")
			check(game.s["customers"].size() == before, "the queue keeps its entries")
			break
	check(found, "a basket customer exists in the sample")

	for f in ["user://test_save_basket.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("basket: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
