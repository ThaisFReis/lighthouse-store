extends SceneTree
## Manual check (needs a window): hover a drawer good and a slot panel, save what the tooltip looks like.
## Run: godot --path game --script res://tests/tooltip_shot.gd -- --out=/some/dir
func _initialize() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	root.size = Vector2i(1280, 720)
	var game := root.get_node("Game")
	game.reset(11)
	var main: Control = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.s["phase"] = "morning"
	main._render()
	main._go_room("shop")
	main._set_shelf_focus(true)
	await process_frame
	await process_frame
	var item: Control = main.find_child("Drawer_bread", true, false)
	var pos: Vector2 = item.get_global_transform() * (item.size / 2.0)
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	root.push_input(e)
	await create_timer(1.2).timeout
	root.push_input(e)
	await create_timer(0.4).timeout
	root.get_texture().get_image().save_png(out + "/tooltip.png")
	quit()
