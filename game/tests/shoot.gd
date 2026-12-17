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
	Game.start_season(3)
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
	Game.start_season(3)
	Game.buy("bread", 3)
	Game.buy("oil", 1)
	await _shot(main, "02_morning")
	# the shop shelf (T-023): pick a good, a filled shelf, and the object panels
	Game.buy("oil", 1)
	main._go_room("shop")
	await _shot(main, "02a_shop")
	main._toggle_menu()
	await _shot(main, "02a1_menu")
	main._close_menu()
	main._show_tutorial(1)
	await _shot(main, "02a1b_tutorial")
	main._close_tutorial()
	main._set_shelf_focus(true)
	await _shot(main, "02a2_shelf_focus")
	Game.s["stock"]["bread"] = 9
	Game.place_on_shelf(1, "bread", 5)
	main.shelf_sel = 1
	main._render()
	await _shot(main, "02a3_slot_panel")
	main.shelf_sel = -1
	main.shelf_pick = "oil"
	main._render()
	await _shot(main, "02b_morning_pick")
	main.shelf_pick = ""
	main._set_shelf_focus(false)
	var kept: Array = Game.s["shelf"].duplicate()
	Game.clear_shelf()
	await _shot(main, "02b2_shop_empty")
	Game.s["shelf"] = kept
	Game.place_on_shelf(4, "oil")
	await _shot(main, "02b3_shop_full")
	main._go_room("stock")
	# resizing the window must keep the objects on the scene
	main._go_room("stock")
	main.get_window().size = Vector2i(1000, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	await _shot(main, "02g_resized_stock")
	main.get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	main._go_room("dock")
	await _shot(main, "02d_dock_greet")
	main._buy_from_sailor("bread", 1)
	await _shot(main, "02e_dock_bought")
	main._buy_from_sailor(Game.scarce_good(), 1)
	await _shot(main, "02f_dock_scarce")
	main._go_room("works")
	await _shot(main, "02h_works_greet")
	main._works_donate("quay", 10)
	await _shot(main, "02i_works_donated")
	main._works_set_mode("pot")
	main._works_pot("bakery", 5)
	await _shot(main, "02i2_works_pot")
	main.works_help = true
	main._render()
	await _shot(main, "02i3_works_help")
	main.works_help = false
	main._works_set_mode("give")
	main._go_room("vault")
	await _shot(main, "02j_vault")
	main._keeper_act("save", Game.vault_deposit.bind(10))
	await _shot(main, "02k_vault_saved")
	main._go_room("term")
	await _shot(main, "02l_term")
	main._keeper_act("lock", Game.term_deposit.bind(10))
	await _shot(main, "02m_term_locked")
	main._go_room("ledger")
	await _shot(main, "02n_ledger")
	main._go_room("stock")
	for id in []:
		main.morning_panel = id
		main._render()
		await _shot(main, "02c_morning_%s" % id)
	main.morning_panel = ""
	main._go_room("shop")
	Game.open_shop()
	await _shot(main, "03a_greeting")
	main._advance_serve()
	await _shot(main, "03_customer")
	for gi in 3:
		main._open_guide(gi)
		await _shot(main, "03g%d_guide" % gi)
	main._close_guide()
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
	Game.start_season(5)
	Game.open_shop()
	while Game.customers_left():
		Game.serve("decline")
	Game.end_afternoon()
	Game.choose("c")
	Game.to_summary()
	Game.next_day()
	await _shot(main, "09_waiting")
