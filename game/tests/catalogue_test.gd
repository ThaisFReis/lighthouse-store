extends SceneTree
## T-050 (stage 1, DEC-037): the 16-good catalogue, the demand groups, and the supplier rotation.
## Run: godot --headless --path game --script res://tests/catalogue_test.gd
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
	game.save_path = "user://test_save_catalogue.json"

	# the catalogue: 16 goods, the 4 staples first and unchanged (the omen index 0..3 and the contract do not change)
	check(content.CATALOGUE.size() == 16, "16 goods in the catalogue (%d)" % content.CATALOGUE.size())
	check(content.GOODS == ["bread", "candle", "oil", "blanket"], "the four staples keep their order")
	for i in 4:
		check(content.CATALOGUE[i] == content.GOODS[i], "staple %d leads the catalogue" % i)
	var seen := {}
	for g in content.CATALOGUE:
		check(not seen.has(g), "good id is unique: " + str(g))
		seen[g] = true
		check(content.BUY_PRICE.has(g) and content.SELL_PRICE.has(g), "prices for " + str(g))
		check(int(content.SELL_PRICE[g]) > int(content.BUY_PRICE[g]), "sell price above buy price for " + str(g))
		var info: Dictionary = content.GOOD[g]
		check(info["pt"].size() == 2 and info["en"].size() == 2, "singular and plural, pt and en: " + str(g))
		check(info.has("color"), "color for " + str(g))
		check(content.SUPPLY.has(g), "supply rule for " + str(g))

	# demand: every good is wanted by at least 3 customer groups (no good has a single buyer), and the groups are known
	for g in content.CATALOGUE:
		var groups: Array = content.DEMAND[g]
		check(groups.size() >= 3, "%s is wanted by at least 3 groups (%d)" % [g, groups.size()])
		for grp in groups:
			check(grp in content.CUSTOMER_GROUPS, "known customer group %s for %s" % [grp, g])
	# a resident never wants a good the table does not list for them
	for vid in content.VILLAGERS:
		for g in content.VILLAGERS[vid]["wants"]:
			check(g in content.CATALOGUE and vid in content.DEMAND[g], "%s wants %s and the demand table agrees" % [vid, g])

	# the supplier: staples and "always" goods every day; unlocked goods only with their work, day or chapter
	game.reset(7)
	game.s["season_id"] = 12345
	for d in range(1, 8):
		game.s["day"] = d
		var open: Array = game.goods_open()
		for g in content.GOODS:
			check(g in open, "staple %s on sale on day %d" % [g, d])
		for g in content.CATALOGUE:
			if content.SUPPLY[g]["mode"] == "always":
				check(g in open, "always-goods %s on day %d" % [g, d])
			if content.SUPPLY[g]["mode"] in ["work", "festival", "day_min"]:
				check(not g in open, "locked good %s is not on sale on day %d" % [g, d])
	# works and days unlock goods
	game.s["day"] = 3
	game.s["built"]["bakery"] = true
	check("flour" in game.goods_open(), "flour once the bakery is built")
	game.s["built"]["school"] = true
	check("notebook" in game.goods_open(), "notebook and pencil once the school is built")
	game.s["day"] = 8
	check("paint" in game.goods_open(), "lime and paint from day 8")
	game.s["day"] = 3
	check(not "paint" in game.goods_open(), "no lime and paint before day 8")
	game.s["day"] = 16
	check("lanterns" in game.goods_open(), "paper lanterns on festival days of chapter 3")
	game.s["day"] = 10
	check(not "lanterns" in game.goods_open(), "no paper lanterns in chapter 2")

	# rotation: a pure function of season, day and good (the same market for every player, INV-01); varies between days
	game.reset(7)
	game.s["season_id"] = 999
	var a: Array = []
	var b: Array = []
	for d in range(1, 8):
		game.s["day"] = d
		a.append(game.goods_open())
	game.reset(8)
	game.s["season_id"] = 999
	for d in range(1, 8):
		game.s["day"] = d
		b.append(game.goods_open())
	check(a == b, "the same season shows the same market on every day")
	var rotating: Array = content.CATALOGUE.filter(func(g): return content.SUPPLY[g]["mode"] == "rotating")
	check(rotating.size() >= 5, "at least 5 rotating goods (%d)" % rotating.size())
	var offered := {}
	for g in rotating:
		offered[g] = 0
	for season in range(1, 41):
		game.reset(7)
		game.s["season_id"] = season * 7919
		for d in range(1, 8):
			game.s["day"] = d
			var open2: Array = game.goods_open()
			for g in rotating:
				if g in open2:
					offered[g] += 1
	for g in rotating:
		var share := float(offered[g]) / (40.0 * 7.0)
		if content.SUPPLY[g].get("rare", false):
			check(share > 0.05 and share < 0.35, "rare good %s is offered now and then (%.2f)" % [g, share])
		else:
			check(share > 0.4 and share < 0.8, "rotating good %s is offered most days but not all (%.2f)" % [g, share])

	# buying: only what the supplier offers today; every catalogue good has a stock slot from the first day
	game.reset(7)
	game.s["season_id"] = 5
	game.s["day"] = 1
	game.s["phase"] = "morning"
	for g in content.CATALOGUE:
		check(game.s["stock"].has(g), "stock slot for " + str(g))
	var locked := "flour"
	check(game.supplier_left(locked) == 0, "no supply of a locked good")
	check(not game.buy(locked, 1), "cannot buy a locked good")
	check(game.buy("salt", 1), "can buy an always-on good")

	for f in ["user://test_save_catalogue.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("catalogue: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
