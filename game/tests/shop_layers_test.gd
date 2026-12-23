extends SceneTree
## T-056: the shop room is built from layers (assets/shop/): an empty shell, furniture and objects composed into one
## picture, and the ceiling lantern kept as its own layer above the decoration.
## Run: godot --headless --path game --script res://tests/shop_layers_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var lay: Dictionary = ShopLayers.layout()
	check(not lay.is_empty(), "layout.json is readable")
	check(ShopLayers.available(), "the shell and every layer exist")
	for id in ShopLayers.order() + ShopLayers.top():
		check(lay.has(id), id + " is in the layout")
		var l: Dictionary = lay.get(id, {})
		var r := Rect2(l.get("x", -1), l.get("y", -1), l.get("w", 0), l.get("h", 0))
		check(r.position.x >= 0 and r.position.y >= 0 and r.end.x <= 1920 and r.end.y <= 1080, id + " is inside the scene")
	check(ShopLayers.order().find("counter") > ShopLayers.order().find("shelf_unit"), "the counter is drawn in front of the shelf unit")
	check(ShopLayers.top() == ["lantern_ceiling"], "the ceiling lantern is the top layer")

	var tex: Texture2D = ShopLayers.compose()
	check(tex != null, "compose returns a texture")
	var im: Image = tex.get_image()
	check(im.get_width() == 1920 and im.get_height() == 1080, "the composed room is 1920x1080")
	var shell: Image = (load("res://assets/shop/shell.webp") as Texture2D).get_image()
	shell.convert(Image.FORMAT_RGBA8)
	im.convert(Image.FORMAT_RGBA8)
	# furniture changes the shell where it stands ...
	var counter: Dictionary = lay["counter"]
	var cx := int(counter["x"]) + int(counter["w"]) / 2
	var cy := int(counter["y"]) + int(counter["h"]) / 2
	check(im.get_pixel(cx, cy) != shell.get_pixel(cx, cy), "the counter is drawn on the shell")
	# ... and the lantern is NOT baked in: it stays a separate layer
	var lr: Rect2 = ShopLayers.lantern_rect()
	var lx := int(lr.position.x + lr.size.x / 2.0)
	var ly := int(lr.position.y + lr.size.y * 0.8)
	check(im.get_pixel(lx, ly) == shell.get_pixel(lx, ly), "the ceiling lantern is not baked into the picture")
	check(ShopLayers.lantern_texture() != null, "the lantern has its own texture")
	check(lr.size.x > 0 and lr.size.y > 0 and lr.end.y <= 1080, "the lantern rect is inside the scene")
	check(ShopLayers.compose() == tex, "the composed picture is cached")

	# the game: the shop background is the composed room and the lantern sits above the decoration
	var game = root.get_node("Game")
	game.save_path = "user://test_save_shoplayers.json"
	game.profile_path = "user://test_profile_shoplayers.cfg"
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "morning"
	main.morning_room = "shop"
	main._render()   # the background is loaded when the room is shown
	await process_frame
	check(main.shop_bg.texture == tex, "the shop background uses the composed room")
	var lantern: Node = main.find_child("ShopLantern", true, false)
	check(lantern != null, "the ceiling lantern is a node in the shop scene")
	if lantern != null:
		var parent: Node = lantern.get_parent()
		var last_decor := -1
		for i in parent.get_child_count():
			if String(parent.get_child(i).name).begins_with("Decor_"):
				last_decor = i
		check(lantern.get_index() > last_decor, "the lantern is above every decoration piece")
	# T-080: the shop door's outlines follow the door's own shape and fit its click rect
	var dr: Rect2 = main.SHOP_DOOR
	for part in ["soft", "bold", "mask"]:
		var ot: Texture2D = load("res://assets/objects/outline/door_shop_%s.png" % part)
		check(ot != null, "door_shop_%s outline exists" % part)
		if ot != null:
			check(absf(float(ot.get_width()) / ot.get_height() - dr.size.x / dr.size.y) < 0.01, "door_shop_%s has the aspect of SHOP_DOOR" % part)
	var dl: Dictionary = ShopLayers.layout()["door"]
	var door_rect := Rect2(dl["x"], dl["y"], dl["w"], dl["h"])
	check(dr.encloses(door_rect), "the door's click rect encloses the door sprite")
	print("shop_layers_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
