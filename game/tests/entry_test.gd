extends SceneTree
## T-002: the entry screen has a primary Play button, hides technical details until asked,
## and shows the simulator notice. Run: godot --headless --path game --script res://tests/entry_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _texts(n: Node, out: Array) -> void:
	if n is Label or n is Button:
		out.append(n.text)
	for c in n.get_children():
		_texts(c, out)

func _initialize() -> void:
	var game = root.get_node("Game")
	game.go_title()
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.3).timeout
	for lang in ["pt", "en"]:
		root.get_node("Loc").set_lang(lang)
		main.show_details = false
		main._render()
		await create_timer(0.1).timeout
		var t: Array = []
		_texts(main, t)
		var all := "\n".join(t)
		check(all.contains("Jogar") or all.contains("Play"), "Play button (%s)" % lang)
		check(not all.contains("testnet") and not all.contains("Stellar"), "no chain jargon before Details (%s)" % lang)
		check(not all.contains("conselho financeiro") and not all.contains("financial advice"), "no notice card on the title (%s)" % lang)
		check(main.find_child("TitleTagline", true, false) == null and main.find_child("TitleNote", true, false) == null, "no tagline or note cards (%s)" % lang)
		main.show_details = true
		main._render()
		await create_timer(0.1).timeout
		t = []
		_texts(main, t)
		check("\n".join(t).contains("testnet"), "Details reveals the clock source (%s)" % lang)
		check("\n".join(t).contains("conselho financeiro") or "\n".join(t).contains("financial advice"), "Details keeps the simulator notice (%s)" % lang)
	root.get_node("Loc").set_lang("pt")
	game.start_season(4)
	main.show_details = false
	main._render()
	await create_timer(0.1).timeout
	var t2: Array = []
	_texts(main, t2)
	var s := "\n".join(t2)
	# T-032: how to play is a tutorial (menu / first run), not a text line on the scene
	check(not s.contains("Como jogar:"), "no how-to line on the day 1 scene")
	main._show_tutorial()
	var tut: Label = null
	for n in main.find_child("TutorialBoard", true, false).find_children("*", "Label", true, false):
		if n.text.begins_with("O dia começa"):
			tut = n
	check(tut != null and tut.get_theme_color("font_color").get_luminance() > 0.6 or (tut != null and tut.has_theme_color_override("font_color") and tut.get_theme_color("font_color").get_luminance() > 0.6), "tutorial text is light on the dark board")
	main._close_tutorial()
	check(not s.contains("compromisso"), "no commitment hash in the morning banner by default")
	print("entry: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
