extends SceneTree
## T-078: text stays inside its box on every screen, in both languages. Two checks over the live node tree:
##  - a control placed by hand (its parent is not a container) lies inside its parent;
##  - text laid out inside a button or card is not larger than the room its anchors and margins gave it (a bigger size
##    means the text needed more room than the frame leaves: the night cards in Portuguese);
##  - visible text does not leave the window, unless a scroll area is meant to hold it.
## Run: godot --headless --path game --script res://tests/layout_fit_test.gd
var failures := 0
var checks := 0
var seen := {}

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		if not seen.has(m):
			seen[m] = true
			printerr("FAIL: ", m)

func _has_text(n: Node) -> bool:
	if (n is Label and n.text != "") or (n is Button and n.text != ""):
		return true
	for c in n.get_children():
		if _has_text(c):
			return true
	return false

func _under_scroll(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false

func _scan(n: Node, tag: String, win: Rect2) -> void:
	if n is Control and n.is_visible_in_tree() and n.size.x > 0 and n.size.y > 0:
		var c := n as Control
		var par := n.get_parent()
		if par is Control and not (par is Container) and _has_text(c) and not c.name.begins_with("@") and not (par is ScrollContainer):
			var pr := Rect2(Vector2.ZERO, (par as Control).size).grow(2.0)
			check(pr.encloses(Rect2(c.position, c.size)), "%s: '%s' (%s) leaves its parent '%s' (%s in %s)" % [tag, c.name, c.get_class(), par.name, str(Rect2(c.position, c.size)), str((par as Control).size)])
		if par is Button and _has_text(c):   # text laid out inside a card or button: the frame art leaves a fixed room
			var ps := (par as Control).size
			var want := Vector2(ps.x * (c.anchor_right - c.anchor_left) + c.offset_right - c.offset_left, ps.y * (c.anchor_bottom - c.anchor_top) + c.offset_bottom - c.offset_top)
			check(want.x <= 0.0 or want.y <= 0.0 or (c.size.x <= want.x + 1.5 and c.size.y <= want.y + 1.5), "%s: '%s' (%s) needs %s but its box gives %s" % [tag, c.name, c.get_class(), str(c.size), str(want)])
		if ((n is Label and n.text != "") or (n is Button and n.text != "")) and not _under_scroll(n):
			var g := c.get_global_rect()
			check(win.grow(2.0).encloses(g), "%s: text '%s' of '%s' is outside the window %s" % [tag, (n.text as String).substr(0, 28), c.name, str(g)])
	for k in n.get_children():
		_scan(k, tag, win)

func _initialize() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_fit.json"
	game.profile_path = "user://test_profile_fit.cfg"
	game.reset(7)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var win := Rect2(Vector2.ZERO, Vector2(1280, 720))
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		for stocked in [true, false]:
			game.start_season(7)
			game.prologue_seen = true
			game.s["cash"] = 60 if stocked else 3
			for g in game.s["stock"]:
				game.s["stock"][g] = 3 if stocked else 0
			# title
			game.s["phase"] = "title"
			main._render()
			await process_frame
			await process_frame
			_scan(main, "%s title" % lang, win)
			# the morning rooms
			game.s["phase"] = "morning"
			for room in ["stock", "dock", "works", "vault", "term", "ledger", "shop"]:
				main.morning_room = room
				main._render()
				await process_frame
				await process_frame
				_scan(main, "%s morning %s stock=%s" % [lang, room, str(stocked)], win)
			# the counter, then the quay market tabs
			game.s["phase"] = "afternoon"
			game.open_shop()
			main._render()
			await process_frame
			await process_frame
			_scan(main, "%s counter" % lang, win)
			game.s["customers"] = []
			game.s["market"] = game._make_market()
			for tab in ["village", "players"]:
				main.market_tab = tab
				main._render()
				await process_frame
				await process_frame
				_scan(main, "%s market %s" % [lang, tab], win)
			# each night of the week
			for d in range(1, 8):
				game.s["day"] = d
				game.s["phase"] = "night"
				game.s["night_choice"] = ""
				main._render()
				await process_frame
				await process_frame
				_scan(main, "%s night %d" % [lang, d], win)
			game.s["phase"] = "summary"
			main._render()
			await process_frame
			await process_frame
			_scan(main, "%s summary" % lang, win)
			# the screens that only show up in play: the broker, the prologue, the three endings, waiting, details
			game.s["phase"] = "broker"
			main._render()
			await process_frame
			await process_frame
			_scan(main, "%s broker" % lang, win)
			game.s["phase"] = "prologue"
			for pg in content.PROLOGUE_PAGES.size():
				main.prologue_page = pg
				main._render()
				await process_frame
				await process_frame
				_scan(main, "%s prologue %d" % [lang, pg], win)
			for trust in [2, 5, 9]:
				game.s["trust"] = trust
				game.s["phase"] = "epilogue"
				main._render()
				await process_frame
				await process_frame
				_scan(main, "%s epilogue trust %d" % [lang, trust], win)
			# every story scene that can be offered, every line: the others are marked as seen so each one is offered in turn
			game.s["phase"] = "summary"
			for vid in game.s["rel"]:
				game.s["rel"][vid] = 5
			var shown := 0
			for sc in content.SCENES:
				var others: Array = []
				for o in content.SCENES:
					if o["id"] != sc["id"]:
						others.append(o["id"])
				game.s["seen_scenes"] = others
				game.s["scene_day"] = 0
				if game.scene_offer().is_empty() or game.scene_offer()["id"] != sc["id"]:
					continue
				shown += 1
				for ln in sc["lines"].size():
					main.scene_open = sc["id"]
					main.scene_line = ln
					main._render()
					await process_frame
					await process_frame
					_scan(main, "%s scene %s line %d" % [lang, sc["id"], ln], win)
				main.scene_open = ""
			check(shown >= 12, "%s: at least 12 scenes could be opened one by one (%d)" % [lang, shown])
			game.s["seen_scenes"] = []
			main._render()
			await process_frame
			main._toggle_menu()
			await process_frame
			await process_frame
			_scan(main, "%s menu" % lang, win)
			main._close_menu()
			main._show_tutorial()
			await process_frame
			await process_frame
			_scan(main, "%s tutorial" % lang, win)
			main._close_tutorial()
			await process_frame
			game.s["phase"] = "waiting"
			main._render()
			await process_frame
			_scan(main, "%s waiting" % lang, win)
			game.s["phase"] = "title"
			main.show_details = true
			main._render()
			await process_frame
			await process_frame
			_scan(main, "%s title with details" % lang, win)
			main.show_details = false
	print("layout fit: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
