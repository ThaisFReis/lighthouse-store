extends SceneTree
## T-051: art for the new goods (counter view and shelf view). Run: godot --headless --path game --script res://tests/goods_art_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var ids := ["salt", "matches", "biscuit", "rope", "yarn", "tea", "hooks", "flour", "notebook", "paint", "lamp", "lanterns"]
	for id in ids:
		for suffix in ["", "_shelf"]:
			var path := "res://assets/goods/%s%s.png" % [id, suffix]
			check(ResourceLoader.exists(path), path + " exists")
			if not ResourceLoader.exists(path):
				continue
			var tex: Texture2D = load(path)
			var im := tex.get_image()
			check(im.get_width() <= 360 and im.get_height() <= 360 and im.get_width() >= 100 and im.get_height() >= 100, path + " has a sensible size")
			check(im.get_pixel(0, 0).a == 0.0 and im.get_pixel(im.get_width() - 1, im.get_height() - 1).a == 0.0, path + " is transparent at the corners")
			# no magenta key left on the opaque pixels
			var bad := 0
			for y in range(0, im.get_height(), 3):
				for x in range(0, im.get_width(), 3):
					var p := im.get_pixel(x, y)
					if p.a > 0.9 and p.r > 0.85 and p.b > 0.85 and p.g < 0.35:
						bad += 1
			check(bad == 0, path + " has no magenta left (%d)" % bad)
	# avatars of the passing characters: three busts (cold, neutral, warm) and three full-body figures each
	for vid in ["lena", "helena", "caio", "ruth", "vidal", "berenice", "neighbours", "fishermen", "children"]:
		for mood in 3:
			for pre in ["%s_%d", "%s_body_%d"]:
				var path: String = "res://assets/villagers/" + (pre % [vid, mood]) + ".png"
				check(ResourceLoader.exists(path), path + " exists")
				if not ResourceLoader.exists(path):
					continue
				var im: Image = (load(path) as Texture2D).get_image()
				var body: bool = "_body_" in path
				check(im.get_height() == (480 if body else 384), path + " has the standard height")
				check(im.get_pixel(0, 0).a == 0.0 or not body, path + " keeps a clear corner")
	print("goods art: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
