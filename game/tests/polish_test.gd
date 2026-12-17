extends SceneTree
## T-040: UI polish (minimum text size, steady HUD, readable stock strip, clear active/disabled states, item pictures).
## Run: godot --headless --path game --script res://tests/polish_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _texts(n: Node) -> String:
	var s := ""
	if n is Label or n is Button:
		s += n.text + "\n"
	for c in n.get_children():
		s += _texts(c)
	return s


func _labels(n: Node, out: Array) -> void:
	if n is Label:
		out.append(n)
	for c in n.get_children():
		_labels(c, out)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_polish.json"
	game.profile_path = "user://test_profile_polish.cfg"
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# text never goes below the minimum size
	var tiny: Label = main._label("x", 10)
	check(tiny.get_theme_font_size("font_size") >= 15, "labels are at least 15px")
	check(main._hud_label(9).get_theme_font_size("font_size") >= 14, "HUD labels are at least 14px")
	# item pictures: the real art, not the drawn placeholder
	for g in content.GOODS:
		var gi = load("res://scripts/good_icon.gd").new(g, 40)
		check(gi.tex != null, "item picture for " + g)
	# the HUD does not change width with the language
	game.reset(11)
	game.s["phase"] = "afternoon"
	game.s["stock"]["bread"] = 8
	main._render()
	await process_frame
	await process_frame
	loc.set_lang("pt")
	main._render()
	await process_frame
	await process_frame
	var w_day_pt: float = main.hud_day.size.x
	var w_coin_pt: float = main.hud_coin.size.x
	var w_trust_pt: float = main.hud_trust.size.x
	loc.set_lang("en")
	main._render()
	await process_frame
	await process_frame
	check(is_equal_approx(main.hud_day.size.x, w_day_pt) and is_equal_approx(main.hud_coin.size.x, w_coin_pt) and is_equal_approx(main.hud_trust.size.x, w_trust_pt), "HUD plaques keep their width in pt and en")
	check(main.hud_day.size.x >= 240 and main.hud_coin.size.x >= 100, "HUD plaques have room for their text")
	# the stock strip shows full names or only counts, never fragments like 'Loav'
	var ls: Array = []
	_labels(main.stock_row, ls)
	var bad := false
	var rx := RegEx.new()
	rx.compile("^[A-Za-zÀ-ÿ]{2,4} ×")
	for l in ls:
		if rx.search(l.text) != null:
			bad = true
	check(not bad, "no truncated names in the stock strip")
	loc.set_lang("pt")
	# counter notebook: the active tab is lit, not disabled; the dim is dark enough to hide what is behind
	for g in content.GOODS:
		game.s["stock"][g] = 8
	game.open_shop()
	await process_frame
	main._advance_serve()
	main._open_guide(1)
	await process_frame
	var guide = main.find_child("Guide", true, false)
	check(guide != null, "guide opens")
	var active: Button = null
	var tabs: Array = []
	for c in guide.find_children("*", "Button", true, false):
		tabs.append(c)
	for t in tabs:
		if t.text == "Preços":
			active = t
	check(active != null and not active.disabled, "the active tab is not drawn as disabled")
	var dimrect: ColorRect = null
	for c in guide.get_children():
		if c is ColorRect:
			dimrect = c
	check(dimrect != null and dimrect.color.a >= 0.8, "the dim behind the notebook hides the balloons")
	# the menu lights the current language instead of greying it out
	main._toggle_menu()
	await process_frame
	var lp = main.find_child("MenuLang_pt", true, false)
	var le = main.find_child("MenuLang_en", true, false)
	check(lp is Button and le is Button and not lp.disabled and not le.disabled, "both language buttons stay enabled")
	main._close_menu()
	# prologue: Skip is a link in the corner, Back and Continue match
	game.prologue_seen = true
	game.s["phase"] = "prologue"
	main.prologue_page = 1
	main._render()
	await process_frame
	var skip = main.find_child("PrologueSkip", true, false)
	check(skip is Button and skip.flat, "Skip is a small link")
	var cont: Button = null
	var back: Button = null
	for b in main.find_children("*", "Button", true, false):
		if b.text == "Continuar":
			cont = b
		elif b.text == "Voltar":
			back = b
	check(cont != null and back != null and skip != null and skip.get_parent() != cont.get_parent(), "Skip is not in the button row")
	check(cont != null and back != null and is_equal_approx(back.custom_minimum_size.x, cont.custom_minimum_size.x), "Back and Continue are the same width")
	# title screen: the tagline and the note sit on soft plates; the language toggle is a real target
	game.s["phase"] = "title"
	main._render()
	await process_frame
	check(main.find_child("TitleTagline", true, false) != null and main.find_child("TitleNote", true, false) != null, "title text has backing plates")
	var lb = main.find_child("LangButton", true, false)
	check(lb != null and lb.custom_minimum_size.y >= 40 and lb.custom_minimum_size.x >= 80, "the language toggle is at least 40px tall")
	# notebook: the writing has the same line height as the ruled paper
	game.reset(11)
	game.prologue_seen = true
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	main._go_room("ledger")
	main._render()
	await process_frame
	await process_frame
	var pg = main.find_child("NotebookLeftText", true, false)
	check(pg is RichTextLabel, "notebook page text exists")
	if pg is RichTextLabel:
		var f: Font = pg.get_theme_font("normal_font")
		var fsz: int = pg.get_theme_font_size("normal_font_size")
		var pitch: float = f.get_height(fsz) + pg.get_theme_constant("line_separation")
		check(absf(pitch - 34.0 * 2.0 / 3.0) < 0.6, "writing line height matches the ruling (%f)" % pitch)
	# works screen: one simple row per work, two modes, help on demand
	game.reset(11)
	game.prologue_seen = true
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	main._go_room("works")
	await process_frame
	check(main.find_child("WorksHelp", true, false) is Button, "works: there is a help button")
	check(main.find_child("WorksModeGive", true, false) is Button and main.find_child("WorksModePot", true, false) is Button, "works: give and pot modes")
	var nbtn := 0
	for b in main.find_children("Work_*", "Button", true, false):
		nbtn += 1
	check(nbtn == 8, "works: two amount buttons per work, not three (%d)" % nbtn)
	var wt := _texts(main)
	check(not ("Moradores simulados" in wt) and not ("Vaquinha do farol" in wt), "works: the long rules are not on the main view")
	var cash0: int = game.s["cash"]
	main.find_child("Work_quay_5", true, false).pressed.emit()
	await process_frame
	check(game.s["cash"] == cash0 - 5 and game.work_progress("quay") >= 5, "works: giving 5 pays 5 into the work")
	main.find_child("WorksModePot", true, false).pressed.emit()
	await process_frame
	var cash1: int = game.s["cash"]
	main.find_child("Work_quay_5", true, false).pressed.emit()
	await process_frame
	check(game.s["pots"].size() == 1 and game.s["cash"] == cash1 - 5, "works: the pot mode locks the coins")
	check(main.find_child("PotLeave0", true, false) is Button, "works: a locked pot can be left")
	main.find_child("WorksHelp", true, false).pressed.emit()
	await process_frame
	check(main.find_child("WorksHelpPanel", true, false) != null and main.find_child("WorksHelpClose", true, false) is Button, "works: help opens")
	main.find_child("WorksHelpClose", true, false).pressed.emit()
	await process_frame
	check(main.find_child("WorksHelpPanel", true, false) == null, "works: help closes")
	# keeper screens: a headline, the buttons, and the rules behind a help button
	main._go_room("vault")
	await process_frame
	var vt := _texts(main)
	check(main.find_child("KeeperHelp", true, false) is Button, "vault: help button")
	check(not ("sem multa): " in vt) and not ("O gráfico aparece" in vt), "vault: no long caption and no empty chart")
	check(main.find_child("VaultBalance", true, false) != null, "vault: the balance is the headline")
	main.find_child("KeeperHelp", true, false).pressed.emit()
	await process_frame
	check(main.find_child("KeeperHelpPanel", true, false) != null, "vault: help opens")
	main.find_child("KeeperHelpClose", true, false).pressed.emit()
	await process_frame
	main._go_room("term")
	await process_frame
	check(main.find_child("KeeperHelp", true, false) is Button and main.find_child("TermTitle", true, false) != null, "term: help button and title")
	check(not ("manda o rendimento" in _texts(main)), "term: the long rule is only in the help")
	check(main.find_child("WorksModeNote", true, false) == null, "works: no explanatory sentence under the modes")
	print("polish: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
