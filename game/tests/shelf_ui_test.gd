extends SceneTree
## T-030: the shelf screen (focus, drops, slot panel, keys, hints, top bar). Run: godot --headless --path game --script res://tests/shelf_ui_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e

func _put(game: Object, spec: Array) -> void:   # [[good, qty], ...]
	for i in 6:
		game.s["shelf"][i] = {"good": spec[i][0], "qty": spec[i][1]} if i < spec.size() else {"good": "", "qty": 0}

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_shelfui.json"
	game.profile_path = "user://test_profile_shelfui.cfg"
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["oil"] = 7
	game.s["stock"]["blanket"] = 1
	main._render()
	main._go_room("shop")
	await process_frame
	check(main.morning_room == "shop", "in the shop")

	# the top bar: day, coins, hearts
	loc.set_lang("pt")
	main._render()
	check(main.hud_day.visible and main.hud_coin.visible and main.hud_trust.visible, "the plaques show in the morning")
	check(main.hud_coin_label.text == str(game.s["cash"]), "the coin plaque shows the coins")
	check(main.hud_day_title.text.contains("1"), "the day plaque shows the day")
	var full := 0
	for h in main.hud_hearts.get_children():
		if h.texture.resource_path.ends_with("heart_on.png"):
			full += 1
	check(full == game.s["trust"] or main.compact, "one full heart per trust point")
	# the menu holds Home and the language; Esc or a choice closes it
	check(main.menu_btn.visible and main.menu_layer == null, "the menu button shows and the menu is closed")
	check(main.find_child("HomeButton", true, false) == null, "no loose Home button in the top bar")
	main._toggle_menu()
	check(main.menu_layer != null and main.find_child("MenuHome", true, false) != null and main.find_child("MenuLang_en", true, false) != null and main.find_child("MenuResume", true, false) != null, "the menu opens with Resume, the language and Home")
	check(not main.find_child("MenuLang_pt", true, false).disabled and not main.find_child("MenuLang_en", true, false).disabled, "both language buttons stay enabled; the current one is drawn lit (T-040)")
	main._unhandled_key_input(_key(KEY_ESCAPE))
	check(main.menu_layer == null, "Esc closes the menu")
	main._toggle_menu()
	main._toggle_menu()
	check(main.menu_layer == null, "the button closes an open menu")
	main._toggle_menu()
	main.find_child("MenuLang_en", true, false).pressed.emit()
	check(main.menu_layer == null and loc.lang == "en", "choosing the language switches it and closes the menu")
	main._toggle_menu()
	main.find_child("MenuResume", true, false).pressed.emit()
	check(main.menu_layer == null, "Resume closes the menu")
	loc.set_lang("pt")
	game.go_title()
	await process_frame
	check(not main.hud_day.visible and not main.hud_coin.visible and not main.menu_btn.visible, "no top bar items or menu button on the title screen")
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["oil"] = 7
	game.s["stock"]["blanket"] = 1
	main._render()
	main._go_room("shop")

	# a good dragged from the counter fills a slot (up to five); the slot is then selected
	check(game.slot_good(4) == "", "slot 4 is free")
	main._drop_on_slot(4, {"good": "oil"})
	check(game.slot_good(4) == "oil" and game.slot_qty(4) == 5, "dropping oil fills the slot with five")
	check(main.shelf_sel == 4, "the slot is selected so its price can be set")
	main._drop_on_slot(5, {"good": "oil"})
	check(game.slot_qty(5) == 2 and game.shelf_count("oil") == 7, "the rest of the oil goes to the next slot")
	main._drop_on_slot(0, {"good": "oil"})
	check(game.slot_good(0) == "bread" and main.shelf_sel == -1, "no free oil: the drop changes nothing and selects nothing")

	# a pile dragged from one slot to another moves, merges or swaps
	_put(game, [["bread", 2], ["candle", 2], ["", 0], ["", 0], ["", 0], ["", 0]])
	main._drop_on_slot(1, {"from": 0, "good": "bread"})
	check(game.slot_good(0) == "candle" and game.slot_good(1) == "bread", "dropping on another good swaps")
	main._drop_on_slot(3, {"from": 1, "good": "bread"})
	check(game.slot_good(1) == "" and game.slot_good(3) == "bread" and game.slot_qty(3) == 2, "dropping on a free slot moves the pile")
	main._drop_on_slot(2, {})
	check(game.shelf_count("bread") == 2 and game.shelf_count("candle") == 2, "a drop with no data changes nothing")

	# clicking a slot opens and closes its panel; with a good picked it fills the slot
	main.shelf_sel = -1
	main._slot_pressed(3)
	check(main.shelf_sel == 3, "clicking a filled slot opens its panel")
	main._slot_pressed(3)
	check(main.shelf_sel == -1, "clicking it again closes the panel")
	main._slot_pressed(5)
	check(main.shelf_sel == -1, "clicking a free slot does not open a panel")
	main.shelf_pick = "bread"
	main._slot_pressed(5)
	check(game.slot_good(5) == "bread" and game.slot_qty(5) == 2 and main.shelf_sel == 5, "picked bread puts the two free breads in the free slot and selects it")
	game.s["stock"]["bread"] = 9
	main.shelf_pick = ""
	main._slot_pressed(3)
	game.place_on_shelf(3, "bread", 1)
	check(game.slot_qty(3) == 3, "the slot panel's plus adds one")
	game.take_from_shelf(3, 3)
	check(game.slot_good(3) == "", "emptying a slot leaves no good in it")
	main._render()
	check(main.shelf_sel == -1 or game.slot_good(main.shelf_sel) != "", "a selected slot that was emptied is let go")

	# clicking the shelf focuses it; keys work only then; Esc steps back one layer at a time
	main._set_shelf_focus(false)
	check(not main.shelf_focus, "the shop opens unfocused")
	main._unhandled_key_input(_key(KEY_1))
	check(main.shelf_pick == "", "keys 1-4 do nothing before the shelf is focused")
	main._set_shelf_focus(true)
	check(main.shelf_focus and main.shop_bg.scale.x > 1.2, "the shelf is focused and the picture is zoomed")
	main._unhandled_key_input(_key(KEY_1))
	check(main.shelf_pick == content.GOODS[0], "key 1 picks the first good")
	main.shelf_sel = 5
	main._unhandled_key_input(_key(KEY_ESCAPE))
	check(main.shelf_pick == "" and main.shelf_focus and main.shelf_sel == 5, "Esc lets go of the pick first")
	main._unhandled_key_input(_key(KEY_ESCAPE))
	check(main.shelf_sel == -1 and main.shelf_focus, "then closes the slot panel")
	main._unhandled_key_input(_key(KEY_ESCAPE))
	check(not main.shelf_focus and main.shop_bg.scale == Vector2.ONE, "then leaves the focus and the picture goes back to normal")
	main._unhandled_key_input(_key(KEY_5))
	check(main.shelf_pick == "", "key 5 does nothing (four goods)")
	main._set_shelf_focus(true)
	main.shelf_sel = 5
	main._go_room("stock")
	check(not main.shelf_focus and main.shelf_sel == -1 and main.shop_bg.scale == Vector2.ONE, "leaving the shop drops the focus and the selection")
	main._go_room("shop")

	# hints: one per state, pt and en
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		_put(game, [])
		main.shelf_pick = ""
		main.shelf_focus = false
		main.tips_seen = {}
		var h_empty: String = main._shop_hint()
		_put(game, [["bread", 1]])
		var h_idle: String = main._shop_hint()
		main.shelf_focus = true
		var h_focus: String = main._shop_hint()
		main.shelf_pick = "bread"
		var h_pick: String = main._shop_hint()
		main.shelf_pick = ""
		check(h_empty != "" and h_idle != "" and h_pick != "", "%s: a hint for every state" % lang)
		check(h_empty != h_idle and h_idle != h_focus and h_focus != h_pick and h_empty != h_pick, "%s: the hints differ by state" % lang)
		check(not "%s" in h_pick, "%s: the picked good's name is filled in" % lang)
	loc.set_lang("pt")

	# how-to hints are earned one at a time: a line shows until the player has done that thing once
	_put(game, [["bread", 2]])
	main.tips_seen = {}
	main.shelf_pick = ""
	main.shelf_focus = false
	var long_idle: String = main._shop_hint()
	main._set_shelf_focus(true)
	var tip_drag: String = main._shop_hint()
	main._drop_on_slot(2, {"good": "bread"})
	var tip_dropped: String = main._shop_hint()
	main.tips_seen = {"focus": true, "drop": true}
	main.shelf_sel = -1
	var tip_click: String = main._shop_hint()
	main._slot_pressed(2)
	var tip_clicked: String = main._shop_hint()
	main._set_shelf_focus(false)
	var short_idle: String = main._shop_hint()
	check(tip_drag != tip_click and tip_click != tip_clicked and tip_drag != tip_clicked, "the focus hints move on: drag, then adjust, then leave")
	check(tip_dropped == tip_clicked, "a drop opens the slot panel, so it counts as the adjust step too")
	check(short_idle != long_idle and short_idle.length() < long_idle.length(), "the shelf hint gets shorter once the player has opened the shelf")
	# the detail shows on hover, not on the panel
	main._set_shelf_focus(true)
	main._slot_pressed(2)
	var tips_found := false
	for c in main.find_children("*", "PanelContainer", true, false):
		if c.tooltip_text.contains("%d" % game.market_price("bread")) and c.tooltip_text != "":
			tips_found = true
	check(tips_found, "cost, market and floor are in the slot panel's tooltip")
	# clickable things show a hand, draggable goods a grab cursor
	var any_hand := false
	for c in main.find_children("Slot_*", "Button", true, false):
		any_hand = any_hand or c.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND
	check(any_hand, "the shelf slots show a pointing hand")
	check(main.find_child("Drawer_bread", true, false).mouse_default_cursor_shape == Control.CURSOR_DRAG, "a good with free units shows the grab cursor")
	main._set_shelf_focus(false)

	# tooltips are an opaque, light-on-dark tag (the engine default is see-through grey and unreadable on the dark scenes)
	var tt: Theme = main.theme
	var tip_bg: StyleBoxFlat = tt.get_stylebox("panel", "TooltipPanel")
	check(tip_bg != null and tip_bg.bg_color.a >= 0.99 and tip_bg.bg_color.get_luminance() < 0.2, "the tooltip background is opaque and dark")
	check(tt.get_color("font_color", "TooltipLabel").get_luminance() > 0.8, "the tooltip text is light")

	# T-032: less clutter, and wooden controls instead of paper ones
	check(tt.get_stylebox("normal", "Button") is StyleBoxTexture and tt.get_stylebox("hover", "Button") is StyleBoxTexture, "plain buttons are wooden planks")
	check(not main.top_left.visible, "the title label is out of the top bar (the mode moved into the menu)")
	check(main.hud_trust_label.visible and main.hud_hearts.get_child_count() == 1, "trust is one heart and the number")
	game.s["phase"] = "morning"
	main._refresh_chrome()
	check(main.hud_day.tooltip_text == main._omen_line() and main._omen_line() != "", "the day plaque's tooltip carries the omen (no omen card on the scene)")
	main._go_room("stock")
	main._render()
	check(main.find_children("*", "Label", true, false).all(func(l): return not l.text.begins_with("Como jogar") and not l.text.begins_with("How to play") and not l.text.begins_with("O mar anda")), "the stock room shows no how-to text and no omen card")
	# the tutorial: steps, back, start; closing counts as seen; the menu reopens it
	game.tutorial_seen = false
	main._show_tutorial()
	check(main.find_child("TutorialBoard", true, false) != null and main.find_child("TutorialBack", true, false).disabled, "the tutorial opens on its first step")
	var steps: int = main.TUTORIAL.size()
	for i in steps - 1:
		main.find_child("TutorialNext", true, false).pressed.emit()
	check(main.find_child("TutorialNext", true, false).text in ["Começar", "Start"], "the last step ends with Start")
	main.find_child("TutorialNext", true, false).pressed.emit()
	check(game.tutorial_seen and main.tutorial_layer == null, "finishing the tutorial marks it seen and closes it")
	game.tutorial_seen = false
	main._show_tutorial()
	main._close_tutorial()
	check(game.tutorial_seen, "closing it early counts as seen too")
	main._toggle_menu()
	main.find_child("MenuTutorial", true, false).pressed.emit()
	check(main.menu_layer == null and main.tutorial_layer != null, "the menu's How to play button opens the tutorial")
	main._close_tutorial()
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		for d in main.TUTORIAL:
			check(d[0] != "" and d[1] != "" and d[2] != "" and d[3] != "" and d[2] != d[3], "%s: every tutorial step has both languages" % lang)
	loc.set_lang("pt")
	main._toggle_menu()
	check(main.find_child("MenuBoard", true, false).find_children("*", "Label", true, false).any(func(l): return l.text == main.get_node("/root/Chain").backend_label()), "the menu shows the mode (local or testnet)")
	main._close_menu()
	check(main.menu_layer == null, "the menu closes")

	# not outside the morning
	game.s["phase"] = "day"
	main.shelf_focus = false
	main._unhandled_key_input(_key(KEY_2))
	check(main.shelf_pick == "", "keys do nothing outside the morning")

	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.profile_path)
	# T-100: goods beyond the four staples are listed, picked and placed like any other
	game.reset(11)
	game.s["phase"] = "morning"
	for slot in game.s["shelf"].size():
		game.s["shelf"][slot] = {"good": "", "qty": 0}
	for g in ["salt", "matches"]:
		game.s["stock"][g] = 3
	loc.set_lang("pt")
	main._go_room("shop")
	main._set_shelf_focus(true)
	await process_frame
	var seen := ""
	for l in main.find_children("*", "Label", true, false):
		seen += l.text + "\n"
	check(seen.contains("Sal grosso") and seen.contains("Caixas de fósforos"), "the drawer names salt and matches")
	main._pick_good("salt")
	await process_frame
	check(main._shop_hint().contains("sal grosso"), "the hint names the picked good")
	print("shelf ui: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
