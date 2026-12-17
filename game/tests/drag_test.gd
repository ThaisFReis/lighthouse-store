extends SceneTree
## T-030: real mouse drags on the shelf screen (press, move, release through the viewport).
## Run: godot --headless --path game --script res://tests/drag_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _center(c: Control) -> Vector2:
	return c.get_global_transform() * (c.size / 2.0)

func _mouse(pos: Vector2, pressed: bool, mask: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = mask
	return e

func _move(pos: Vector2, rel: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e

func _drag(from: Vector2, to: Vector2) -> void:
	root.push_input(_move(from, Vector2.ZERO))
	await process_frame
	root.push_input(_mouse(from, true, MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	var steps := 12
	var last := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		root.push_input(_move(p, p - last))
		last = p
		await process_frame
	root.push_input(_mouse(to, false, 0))
	await process_frame
	await process_frame

func _initialize() -> void:
	var game = root.get_node("Game")
	game.save_path = "user://test_save_drag.json"
	game.profile_path = "user://test_profile_drag.cfg"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["stock"]["oil"] = 7
	main._render()
	main._go_room("shop")
	main._set_shelf_focus(true)
	await process_frame
	await process_frame

	var oil: Control = main.find_child("Drawer_oil", true, false)
	var slot4: Control = main.find_child("Slot_4", true, false)
	check(oil != null and slot4 != null, "the drawer item and the slot exist")
	if oil == null or slot4 == null:
		quit(1)
		return
	check(game.slot_good(4) == "", "slot 4 starts empty")
	await _drag(_center(oil), _center(slot4))
	check(game.slot_good(4) == "oil" and game.slot_qty(4) == 5, "dragging oil from the drawer onto a slot fills it with five")

	# a pile dragged to another slot moves
	var from_slot: Control = main.find_child("Slot_4", true, false)
	var to_slot: Control = main.find_child("Slot_5", true, false)
	await _drag(_center(from_slot), _center(to_slot))
	check(game.slot_good(5) == "oil" and game.slot_good(4) == "", "dragging a pile to a free slot moves it")

	# a pile dragged back to the drawer is taken off
	var back: Control = main.find_child("Drawer_oil", true, false)
	await _drag(_center(main.find_child("Slot_5", true, false)), _center(back))
	check(game.slot_good(5) == "", "dragging a pile back to the drawer takes it off the shelf")

	# a plain click on a drawer item still picks it, and a click on a slot then fills it
	back = main.find_child("Drawer_oil", true, false)
	var c := _center(back)
	root.push_input(_mouse(c, true, MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	root.push_input(_mouse(c, false, 0))
	await process_frame
	check(main.shelf_pick == "oil", "a click on a drawer item picks the good")

	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(game.profile_path)
	print("drag: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
