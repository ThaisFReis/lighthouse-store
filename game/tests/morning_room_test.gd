extends SceneTree
## T-079: the morning opens in the shop, on every new day. Run: godot --headless --path game --script res://tests/morning_room_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	game.save_path = "user://test_save_morningroom.json"
	game.profile_path = "user://test_profile_morningroom.cfg"
	game.reset(11)
	game.s["phase"] = "title"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.morning_room == "shop", "a fresh game starts in the shop")
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	check(main.morning_room == "shop", "the first morning opens in the shop")
	main._go_room("stock")
	check(main.morning_room == "stock", "the door leads to the stock room")
	game.s["phase"] = "afternoon"
	main._render()
	game.s["phase"] = "morning"
	main._render()
	await process_frame
	check(main.morning_room == "shop", "the next morning opens in the shop again")
	print("morning_room: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
