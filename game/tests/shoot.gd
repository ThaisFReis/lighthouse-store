extends Node
## Developer tool: plays a short scripted run and saves a screenshot per screen.
## Run: godot --path game res://tests/shoot.tscn -- --dir=/some/dir --lang=pt

var out_dir := "/tmp"


func _ready() -> void:
	var lang := "pt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			out_dir = a.substr(6)
		if a.begins_with("--lang="):
			lang = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out_dir)
	Loc.set_lang(lang)
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await _run(main)
	get_tree().quit()


func _shot(main, name: String) -> void:
	main.scene_view.snap()
	await get_tree().create_timer(0.35).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("saved ", name)


func _run(main) -> void:
	Game.reset()
	Game.go_title()
	await _shot(main, "01_title")
	# prologue pages (T-020); the profile flag is only read here, never written
	Game.profile_path = "user://shoot_profile.cfg"
	Game.prologue_seen = false
	Game.start_season(100000, 3)
	Game.show_prologue()
	for i in Content.PROLOGUE_PAGES.size():
		main.prologue_page = i
		main._render()
		await _shot(main, "01b_prologue_%d" % (i + 1))
	Game.prologue_seen = true
	main.prologue_page = 1
	main._render()
	await _shot(main, "01c_prologue_skip")
	Game.prologue_seen = false
	Game.start_season(100000, 3)
	Game.buy("bread", 3)
	Game.buy("oil", 1)
	await _shot(main, "02_morning")
	# the shop shelf (T-023): pick a good, a filled shelf, and the object panels
	Game.buy("oil", 1)
	main._go_room("shop")
	await _shot(main, "02a_shop")
	main.shelf_pick = "oil"
	main._render()
	await _shot(main, "02b_morning_pick")
	main.shelf_pick = ""
	Game.place_on_shelf(4, "oil")
	main._go_room("stock")
	for id in ["supplier", "works", "vault", "term", "ledger"]:
		main.morning_panel = id
		main._render()
		await _shot(main, "02c_morning_%s" % id)
	main.morning_panel = ""
	main._go_room("shop")
	Game.open_shop()
	await _shot(main, "03_customer")
	Game.serve("friend")
	Game.serve("sell")
	Game.serve("decline")
	Game.serve("sell")
	await _shot(main, "04_market")
	Game.take_offer(1)
	Game.end_afternoon()
	await _shot(main, "05_night")
	Game.choose("b")
	await _shot(main, "06_night_result")
	Game.to_summary()
	await _shot(main, "07_summary")
	# play through to the end quickly, always the generous choice when possible
	for d in range(2, 8):
		Chain.skip_wait()
		Game.next_day()
		Game.open_shop()
		while Game.customers_left():
			Game.serve("friend" if Game.can_serve(Game.current_customer()) else "decline")
		Game.end_afternoon()
		for c in Game.night_choices():
			if c["enabled"]:
				Game.choose(c["id"])
				break
		Game.to_summary()
	Game.next_day()
	await _shot(main, "08_epilogue")
	# the waiting screen
	Chain.new_local_season(300, 5)
	Game.reset()
	Game.start_season(300, 5)
	Game.open_shop()
	while Game.customers_left():
		Game.serve("decline")
	Game.end_afternoon()
	Game.choose("c")
	Game.to_summary()
	Game.next_day()
	await _shot(main, "09_waiting")
