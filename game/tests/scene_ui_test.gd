extends SceneTree
## T-048: the scene screen and the first scene (Marta, "The dough that won't rise"). A scene is offered on the day's
## summary, never forced; it plays line by line and leaves a relationship step and a memory.
## Run: godot --headless --path game --script res://tests/scene_ui_test.gd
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
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_sceneui.json"
	game.profile_path = "user://test_profile_sceneui.cfg"
	game.reset(11)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.prologue_seen = true
	loc.set_lang("en")

	# the first scene exists, in both languages, with a speaker who has a portrait
	var sc: Dictionary = {}
	for x in content.SCENES:
		if x["id"] == "marta_1":
			sc = x
	check(not sc.is_empty(), "the scene marta_1 exists")
	if sc.is_empty():
		print("scene ui: checks %d, failures %d" % [checks, failures])
		quit(1)
		return
	check(sc["kind"] == "resident" and sc["when"]["rel"]["marta"] == 3, "it opens at relationship 3 with Marta")
	check(sc["lines"].size() >= 4 and sc["lines"].size() <= 8, "a short scene: 4 to 8 lines")
	check(ResourceLoader.exists("res://assets/villagers/marta_1.png"), "Marta has a portrait for the placeholder")

	# not offered: wrong phase, or relationship too low
	game.s["phase"] = "morning"
	game.s["rel"]["marta"] = 3
	main._render()
	await process_frame
	check(main.find_child("SceneOffer", true, false) == null, "no offer in the morning")
	game.s["phase"] = "summary"
	game.s["rel"]["marta"] = 2
	main._render()
	await process_frame
	check(main.find_child("SceneOffer", true, false) == null, "no offer at relationship 2")

	# offered on the summary, and not forced: the day can go on without it
	game.s["rel"]["marta"] = 3
	main._render()
	await process_frame
	var offer = main.find_child("SceneOffer", true, false)
	check(offer != null, "the summary offers the scene")
	check(offer != null and offer.text.contains("Marta"), "the offer names Marta")
	check(main.find_child("NextDay", true, false) != null and not main.find_child("NextDay", true, false).disabled, "the next day button is still there")
	check(main.find_child("SceneCard", true, false) == null, "nothing is open before the player asks")

	# close early: nothing is lost, the scene stays unseen
	offer.pressed.emit()
	await process_frame
	check(main.find_child("SceneCard", true, false) != null, "the scene opens")
	check(main.find_child("SceneBackdrop", true, false) != null and main.find_child("SceneFigure", true, false) == null, "the first line shows the scene's own picture")
	check(main.find_child("SceneTitle", true, false) != null, "the opening shows the scene's title")
	main.find_child("SceneClose", true, false).pressed.emit()
	await process_frame
	check(main.find_child("SceneCard", true, false) == null and not game.scene_seen("marta_1"), "closing early leaves it unseen")
	check(main.find_child("SceneOffer", true, false) != null, "it can be opened again")

	# Space goes on, Escape leaves it for later
	main.find_child("SceneOffer", true, false).pressed.emit()
	await process_frame
	var sp := InputEventKey.new()
	sp.keycode = KEY_SPACE
	sp.pressed = true
	main._unhandled_key_input(sp)
	await process_frame
	check(main.scene_line == 1 and main.find_child("SceneFigure", true, false) != null, "Space goes to the next line, in the shop")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main._unhandled_key_input(esc)
	await process_frame
	check(main.find_child("SceneCard", true, false) == null and not game.scene_seen("marta_1"), "Escape leaves the talk for later")

	# play it line by line, in English then in Portuguese
	main.find_child("SceneOffer", true, false).pressed.emit()
	await process_frame
	var n: int = sc["lines"].size()
	for i in n:
		var t = main.find_child("SceneText", true, false)
		check(t != null and t.text == sc["lines"][i]["en"], "line %d is shown in English" % (i + 1))
		if i == 1:
			loc.set_lang("pt")
			await process_frame
			t = main.find_child("SceneText", true, false)
			check(t != null and t.text == sc["lines"][i]["pt"], "line 2 switches to Portuguese")
			loc.set_lang("en")
			await process_frame
		if i >= 1:
			var fg = main.find_child("SceneFigure", true, false)
			check(fg != null, "Marta stands in the shop on line %d" % (i + 1))
			if sc["lines"][i]["who"] == "marta":
				check(main.find_child("SceneSpeaker", true, false) != null, "her name shows when she speaks (line %d)" % (i + 1))
		var nxt = main.find_child("SceneNext", true, false)
		check(nxt != null, "a continue button on line %d" % (i + 1))
		nxt.pressed.emit()
		await process_frame
	check(main.find_child("SceneCard", true, false) == null, "the scene closes after its last line")
	check(game.scene_seen("marta_1"), "it is seen")
	check(game.s["rel"]["marta"] == 4, "Marta's relationship went up one step")
	check(game.s["flags"].get("marta_starter_lost", false), "the scene left its memory")
	check(main.find_child("SceneOffer", true, false) == null, "one scene a day: no second offer today")
	game.s["phase"] = "summary"
	main._render()
	await process_frame
	check(main.find_child("SceneOffer", true, false) == null, "a seen scene is not offered again")

	DirAccess.remove_absolute(game.save_path)
	print("scene ui: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
