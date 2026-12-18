extends SceneTree
## T-047: the scene engine (DEC-035). A scene is data; it opens by relationship, day, chapter, work or piece;
## at most one a day, once each, never forced, and it never touches the omen or a price.
## Run: godot --headless --path game --script res://tests/scene_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _scene(id: String, who: String, when: Dictionary, fx: Dictionary = {}) -> Dictionary:
	return {
		"id": id, "kind": "resident", "who": who, "when": when,
		"title": {"pt": "T " + id, "en": "T " + id},
		"lines": [{"who": who, "pt": "Olá " + id, "en": "Hello " + id}],
		"fx": fx,
	}

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var chain = root.get_node("Chain")
	game.save_path = "user://test_save_scene.json"

	# every real scene is well formed: ids unique, pt and en everywhere, effects only on relation and flags (INV-01)
	var ids := {}
	for sc in content.SCENES:
		check(not ids.has(sc["id"]), "scene id is unique: " + str(sc["id"]))
		ids[sc["id"]] = true
		check(sc["title"].has("pt") and sc["title"].has("en"), "bilingual title: " + str(sc["id"]))
		check(sc["lines"].size() > 0, "scene has lines: " + str(sc["id"]))
		for l in sc["lines"]:
			check(String(l["pt"]) != "" and String(l["en"]) != "", "bilingual line in " + str(sc["id"]))
			check(l["who"] == "narrator" or content.VILLAGERS.has(l["who"]) or sc["who"] == l["who"], "known speaker in " + str(sc["id"]))
		for k in sc.get("fx", {}):
			check(k in ["rel", "flags"], "scene effect %s is only relationship or memory (%s)" % [k, sc["id"]])
		for k in sc:
			check(not k in ["quiz", "answer", "correct", "lesson"], "no quiz or lesson in " + str(sc["id"]))

	# every memory a scene leaves has a text, so the epilogue can recall it (Unpacking: what you keep tells who you are)
	for sc in content.SCENES:
		for f in sc.get("fx", {}).get("flags", []):
			check(content.MEMORY.has(f) and content.MEMORY[f].has("pt") and content.MEMORY[f].has("en"), "memory text for " + str(f))

	# resident arcs (DEC-035): three scenes each for Marta, Captain Rui (id olavo) and Nael, opened by relationship 3, 4 and 5;
	# the third also needs the resident's work (bakery, lantern, quay)
	var arcs := {"marta": "bakery", "olavo": "lantern", "nael": "quay"}
	for who in arcs:
		var mine: Array = content.SCENES.filter(func(x): return x["who"] == who and x["kind"] == "resident")
		check(mine.size() == 3, "three scenes in the arc of " + who)
		var rels: Array = mine.map(func(x): return int(x["when"]["rel"][who]))
		check(rels == [3, 4, 5], "%s: relationship 3, 4, 5 (got %s)" % [who, str(rels)])
		if mine.size() == 3:
			check(mine[2]["when"].get("work", "") == arcs[who], "%s: the last scene needs the %s" % [who, arcs[who]])
			check(not mine[0]["when"].has("work") and not mine[1]["when"].has("work"), who + ": the first two need no work")

	# the arcs of Dona Iris and Tino (point 2 of DEC-038): three scenes at relationship 3, 4 and 5; Tino's last one needs the school
	for who in ["iris", "tino"]:
		var mine2: Array = content.SCENES.filter(func(x): return x["who"] == who and x["kind"] == "resident")
		check(mine2.size() == 3, "three scenes in the arc of " + who)
		var rels2: Array = mine2.map(func(x): return int(x["when"]["rel"][who]))
		check(rels2 == [3, 4, 5], "%s: relationship 3, 4, 5 (got %s)" % [who, str(rels2)])
	var tino3: Array = content.SCENES.filter(func(x): return x["id"] == "tino_3")
	check(tino3.size() == 1 and tino3[0]["when"].get("work", "") == "school", "Tino's last scene needs the school")

	# objects tell (DEC-035): every decoration piece has a memory, shown in the epilogue once the piece is owned
	for d in content.DECOR:
		var st: Dictionary = content.DECOR_STORY.get(d["id"], {})
		check(st.has("pt") and st.has("en"), "story for the piece " + str(d["id"]))
	game.reset(5)
	game.s["decor"] = {}
	var before: int = game.memories().size()
	game.s["decor"]["painting"] = true
	check(game.decor_owned("painting"), "the painting counts as owned")
	check(game.memories().size() == before + 1, "an owned piece adds one memory")
	game.s["decor"] = {}

	# chapters 2 and 3 (DEC-038): passing visitors on fixed days and the chapter closes; no two day-fixed scenes share a day, so
	# none of them hides another (the engine offers one scene a day)
	var days2 := {"berenice_books": 8, "lena_letters_2": 10, "broker_returns": 11, "ruth_wreck": 13, "lena_letters_3": 16,
		"stranger_returns": 17, "vidal_tourists": 19}
	for id in days2:
		var vs2: Array = content.SCENES.filter(func(x): return x["id"] == id)
		check(vs2.size() == 1, "visitor scene " + id)
		if vs2.size() == 1:
			check(vs2[0]["kind"] == "visitor" and int(vs2[0]["when"].get("day", 0)) == days2[id], id + ": visitor on day " + str(days2[id]))
	var closes2 := {"close_ch2": 14, "festival_light": 20, "close_ch3": 21}
	for id in closes2:
		var cs3: Array = content.SCENES.filter(func(x): return x["id"] == id)
		check(cs3.size() == 1 and cs3[0]["kind"] == "close" and int(cs3[0]["when"].get("day", 0)) == closes2[id], "close scene %s on day %d" % [id, closes2[id]])
	var taken := {}
	for sc in content.SCENES:
		if sc["kind"] != "resident" and sc["kind"] != "work" and sc["when"].has("day"):
			var dd: int = int(sc["when"]["day"])
			check(not taken.has(dd), "day %d holds only one day-fixed scene (%s and %s)" % [dd, str(taken.get(dd, "")), sc["id"]])
			taken[dd] = sc["id"]

	# the four works open one scene each (DEC-035); the village picture changes with them
	for w in ["quay", "bakery", "school", "lantern"]:
		var ws: Array = content.SCENES.filter(func(x): return x["kind"] == "work" and x["when"].get("work", "") == w)
		check(ws.size() == 1, "one work scene for the " + w)
		if ws.size() == 1:
			check(ws[0]["lines"].size() >= 3 and ws[0]["lines"].size() <= 6, w + ": 3 to 6 lines")

	# passing visitors come on a fixed day and have no relationship gate; the first chapter ends with a close scene on day 7
	var visits := {"lena_letters": 3, "caio_painter": 9, "helena_doctor": 12}
	for id in visits:
		var vs: Array = content.SCENES.filter(func(x): return x["id"] == id)
		check(vs.size() == 1, "visitor scene " + id)
		if vs.size() == 1:
			check(vs[0]["kind"] == "visitor" and int(vs[0]["when"].get("day", 0)) == visits[id], id + ": visitor on day " + str(visits[id]))
			check(not vs[0]["when"].has("rel"), id + ": no relationship gate")
	var closes: Array = content.SCENES.filter(func(x): return x["kind"] == "close" and int(x["when"].get("day", 0)) == 7)
	check(closes.size() == 1, "one close scene for chapter 1")

	# the gates
	game.start_season(21)
	game.scenes = [
		_scene("r4", "marta", {"rel": {"marta": 4}}),
		_scene("d3", "nael", {"day_min": 3}),
		_scene("ch2", "iris", {"chapter": 2}),
		_scene("bak", "marta", {"work": "bakery"}),
		_scene("pic", "tino", {"piece": "painting"}),
	]
	check(chain.open_days() == 7, "local season is open")
	check(game.chapter() == 1, "day 1 is chapter 1")
	check(game.scene_offer().is_empty(), "nothing opens on day 1 with relation 2")
	game.s["rel"]["marta"] = 3
	check(game.scene_offer().is_empty(), "relation 3 is not enough for a relation-4 scene")
	game.s["rel"]["marta"] = 4
	check(game.scene_offer().get("id", "") == "r4", "relation 4 opens it")
	game.s["rel"]["marta"] = 2
	game.s["day"] = 3
	check(game.scene_offer().get("id", "") == "d3", "day 3 opens the day-3 scene")
	game.s["day"] = 2
	check(game.scene_offer().is_empty(), "day 2 does not")
	game.s["built"]["bakery"] = true
	check(game.scene_offer().get("id", "") == "bak", "a finished work opens its scene")
	game.s["built"]["bakery"] = false
	game.s["decor"]["painting"] = true
	check(game.scene_offer().get("id", "") == "pic", "an owned piece opens its scene")
	game.s["decor"]["painting"] = false
	game.s["day"] = 8
	check(game.chapter() == 2, "day 8 is chapter 2")
	check(game.scene_offer().get("id", "") in ["d3", "ch2"], "chapter 2 opens its scene on day 8")

	# once each, one a day, never forced
	game.s["day"] = 3
	var phase_before: String = game.s["phase"]
	game.s["rel"]["marta"] = 4
	game.scenes = [_scene("a", "marta", {"rel": {"marta": 4}}), _scene("b", "marta", {"rel": {"marta": 4}})]
	check(game.scene_offer().get("id", "") == "a", "the first eligible scene in order is offered")
	check(game.s["phase"] == phase_before, "offering a scene does not change the phase")
	check(not game.scene_seen("a"), "not seen before playing")
	check(game.play_scene("a"), "a scene plays")
	check(game.scene_seen("a"), "seen after playing")
	check(game.scene_offer().is_empty(), "only one scene a day")
	check(not game.play_scene("b"), "a second scene the same day is refused")
	game.s["day"] = 4
	check(game.scene_offer().get("id", "") == "b", "the next day offers the next scene")
	check(game.play_scene("b"), "second scene plays on another day")
	game.s["day"] = 5
	check(game.scene_offer().is_empty(), "no scene is offered twice")
	check(not game.play_scene("a"), "a seen scene cannot play again")
	check(not game.play_scene("nope"), "an unknown scene is refused")

	# priority: visitor, then work, then resident
	game.start_season(21)
	game.scenes = [
		_scene("res", "marta", {"day_min": 1}),
		{"id": "wrk", "kind": "work", "who": "narrator", "when": {"work": "quay"}, "title": {"pt": "o", "en": "o"}, "lines": [{"who": "narrator", "pt": "x", "en": "x"}], "fx": {}},
		{"id": "vis", "kind": "visitor", "who": "narrator", "when": {"day": 1}, "title": {"pt": "o", "en": "o"}, "lines": [{"who": "narrator", "pt": "x", "en": "x"}], "fx": {}},
	]
	game.s["built"]["quay"] = true
	check(game.scene_offer().get("id", "") == "vis", "a visitor on its day comes first")
	game.s["day"] = 2
	check(game.scene_offer().get("id", "") == "wrk", "then the work scene")
	game.play_scene("wrk")
	game.s["day"] = 3
	check(game.scene_offer().get("id", "") == "res", "then the resident scene")

	# effects: relationship is clamped, memory is kept
	game.start_season(21)
	game.scenes = [_scene("fx", "nael", {}, {"rel": {"nael": 9, "marta": -9}, "flags": ["met_nael"]})]
	game.play_scene("fx")
	check(game.s["rel"]["nael"] == 5 and game.s["rel"]["marta"] == 0, "relationship stays between 0 and 5")
	check(game.s["flags"].get("met_nael", false), "the scene leaves a memory flag")

	# a scene never moves the omen or any price (INV-01)
	game.start_season(22)
	game.scenes = [_scene("calm", "tino", {"day_min": 1}, {"rel": {"tino": 1}})]
	var omens_before := []
	for d in range(1, 8):
		omens_before.append(chain.omen(d))
	var sp: float = game.supplier_price("bread")
	var mp: int = game.market_price("bread")
	game.play_scene("calm")
	var omens_after := []
	for d in range(1, 8):
		omens_after.append(chain.omen(d))
	check(omens_before == omens_after, "the omens do not change")
	check(game.supplier_price("bread") == sp and game.market_price("bread") == mp, "prices do not change")

	# the same season and the same choices give the same scenes
	var runs := []
	for k in 2:
		game.start_season(23)
		game.scenes = [_scene("s1", "marta", {"day_min": 2}), _scene("s2", "nael", {"day_min": 3}), _scene("s3", "iris", {"day_min": 5})]
		var seen := []
		for d in range(1, 8):
			game.s["day"] = d
			var o: Dictionary = game.scene_offer()
			if not o.is_empty():
				game.play_scene(o["id"])
				seen.append("%d:%s" % [d, o["id"]])
		runs.append(seen)
	check(runs[0] == runs[1] and runs[0].size() == 3, "the same season shows the same scenes (%s)" % str(runs[0]))

	# the save keeps seen scenes, and an old save without the key loads
	game.start_season(24)
	game.scenes = [_scene("keep", "marta", {"day_min": 1})]
	game.play_scene("keep")
	game.save_game()
	game.s["seen_scenes"] = []
	check(game.load_game(), "the save loads")
	check(game.scene_seen("keep"), "seen scenes survive a save and a load")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	raw.erase("seen_scenes")
	raw.erase("scene_day")
	var f := FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	check(game.load_game(), "an old save without scene keys loads")
	check(not game.scene_seen("keep") and game.s["seen_scenes"] == [], "an old save starts with no scene seen")

	DirAccess.remove_absolute(game.save_path)
	print("scene: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
