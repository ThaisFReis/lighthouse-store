extends SceneTree
## T-054 (DEC-042): the inauguration night is offered only in season 1, on day 2, once and never forced, and it
## grants four cosmetic pieces that cost nothing, change no number and stay in the player's profile for good.
## Run: godot --headless --path game --script res://tests/inauguration_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _numbers(game) -> Array:
	return [game.vault_rate(), game.term_rate(), game.supplier_inflation(), game.pot_exit_fee(), game.pot_dividend(), int(game.s["trust"]), int(game.s["cash"])]

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var chain = root.get_node("Chain")
	game.save_path = "user://test_save_inaug.json"
	game.profile_path = "user://test_profile_inaug.cfg"
	DirAccess.remove_absolute(game.profile_path)
	game.load_profile()

	# the data
	var sc: Dictionary = {}
	for x in content.SCENES:
		if x["id"] == "inauguration":
			sc = x
	check(not sc.is_empty(), "the scene exists")
	check(sc.get("kind", "") == "close" and sc["when"] == {"season": 1, "day": 2}, "season 1, day 2, a closing scene")
	check(sc.get("grant", "") == "pack_s1", "the scene grants the season-1 pack")
	check(sc["fx"].keys() == ["flags"] or sc["fx"].keys() == ["rel", "flags"], "effects are only relationship and memory (INV-01)")
	check(content.MEMORY.has("inauguration"), "the scene leaves a memory text")
	var speakers := {}
	for l in sc["lines"]:
		speakers[l["who"]] = true
	for v in ["marta", "olavo", "iris", "tino", "nael"]:
		check(speakers.has(v), "%s is in the scene" % v)
	check(content.PACK_S1.size() == 5, "five pieces (DEC-043)")
	var ids := []
	for p in content.PACK_S1:
		ids.append(p["id"])
	check(ids == ["pack_lanterns", "pack_mural", "pack_banner", "pack_plaque", "pack_ledge"], "the five pieces of DEC-043: " + str(ids))
	for i in content.PACK_S1.size():
		var a: Rect2 = content.PACK_S1[i]["rect"]
		check(Rect2(0, 0, 1920, 1080).encloses(a), "inside the scene: " + str(content.PACK_S1[i]["id"]))
		var art: Texture2D = load("res://assets/decor/%s.png" % content.PACK_S1[i]["id"])
		check(art != null and absf(art.get_width() - a.size.x) < 1.0 and absf(art.get_height() - a.size.y) < 1.0, "drawn at the art's own size: " + str(content.PACK_S1[i]["id"]))
		check(ResourceLoader.exists("res://assets/decor/%s.png" % content.PACK_S1[i]["id"]), "has art: " + str(content.PACK_S1[i]["id"]))
		for j in range(i + 1, content.PACK_S1.size()):
			check(not a.intersects(content.PACK_S1[j]["rect"]), "pack pieces do not overlap: %s %s" % [content.PACK_S1[i]["id"], content.PACK_S1[j]["id"]])
	for p in content.PACK_S1:
		check(p.has("id") and p.has("rect") and p["name"].has("pt") and p["name"].has("en") and p["story"].has("pt") and p["story"].has("en"), "piece is well formed: " + str(p.get("id")))
		check(not p.has("base") and not p.has("bonus") and not content.DECOR_BONUS.has(p["id"]), "no price and no bonus: " + str(p.get("id")))
	for x in content.SCENES:
		if x["id"] != "inauguration" and x.get("when", {}).has("day"):
			check(int(x["when"]["day"]) != 2, "no other scene is fixed on day 2: " + str(x["id"]))

	# season 1: offered on day 2 and not before, never forced, once
	game.start_season(11)
	check(chain.season() == 1, "the local season is season 1")
	check(not game.has_pack(), "no pack before the scene")
	check(game.scene_offer().get("id", "") != "inauguration", "not offered on day 1")
	game.dev_jump(2)
	check(game.scene_offer().get("id", "") == "inauguration", "offered on day 2")
	var before := _numbers(game)
	check(game.s["phase"] != "scene", "offering does not start it (never forced)")
	check(not game.has_pack(), "offering grants nothing")
	check(game.play_scene("inauguration"), "played")
	check(game.has_pack(), "the pack is granted")
	var after := _numbers(game)
	check(before == after, "no number changed: " + str(before) + " vs " + str(after))
	check(game.scene_offer().get("id", "") != "inauguration", "not offered twice")
	check(not game.play_scene("inauguration"), "cannot be played twice")

	# kept for good: it is in the profile file, apart from the season save
	game.start_season(12)
	check(game.has_pack(), "a new season keeps the pack")
	game.pack_s1 = false
	game.load_profile()
	check(game.has_pack(), "the pack is read back from the profile file")

	# the screens: the pieces hang in the shop and the decoration panel lists them as not for sale
	game.pack_s1 = true
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.prologue_seen = true
	game.tutorial_seen = true
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	main._open_morning_panel("decor")
	await process_frame
	check(main.find_child("PackHead", true, false) != null, "the decoration panel has the season-1 edition")
	for p in content.PACK_S1:
		check(main.find_child("PackRow_" + p["id"], true, false) != null, "listed: " + p["id"])
		check(main.find_child("DecorBuy_" + p["id"], true, false) == null, "no Buy button for " + p["id"])
	game.pack_s1 = false
	main._render()
	await process_frame
	main._open_morning_panel("decor")
	await process_frame
	check(main.find_child("PackHead", true, false) == null, "without the pack the panel has no such section")
	main.queue_free()
	game.pack_s1 = true
	game.save_profile()

	# any other season: not offered
	DirAccess.remove_absolute(game.profile_path)
	game.load_profile()
	game.start_season(13)
	game.dev_jump(2)
	chain.web["season"] = 2
	chain.backend = "testnet"
	check(chain.season() == 2, "season 2 is season 2")
	check(game.scene_offer().get("id", "") != "inauguration", "not offered in season 2")
	check(not game.has_pack(), "no pack without the scene")
	chain.backend = "local"

	DirAccess.remove_absolute(game.profile_path)
	DirAccess.remove_absolute(game.save_path)
	print("inauguration: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
