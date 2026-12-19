extends SceneTree
## T-052/T-058: story scene illustrations. Run: godot --headless --path game --script res://tests/story_scenes_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var ids := ["marta_1", "marta_2", "marta_3", "olavo_1", "olavo_2", "olavo_3", "nael_1", "nael_2", "nael_3",
		"work_quay", "work_bakery", "work_school", "work_lantern", "lena_letters", "caio_painter", "helena_doctor", "close_ch1", "inauguration",
		# chapter 2 and 3 scenes (Ponto 2)
		"iris_1", "iris_2", "iris_3", "tino_1", "tino_2", "tino_3", "berenice_books", "lena_letters_2", "broker_returns",
		"ruth_wreck", "lena_letters_3", "stranger_returns", "vidal_tourists", "close_ch2", "festival_light", "close_ch3"]
	# autoloads are not available to --script runs, so read the scene ids from the source
	var src := FileAccess.get_file_as_string("res://autoload/content.gd")
	var known := {}
	var rx := RegEx.new()
	rx.compile("\"id\": \"([a-z0-9_]+)\", \"kind\"")
	for m in rx.search_all(src):
		known[m.get_string(1)] = true
	for id in ids:
		check(known.has(id), id + " is a scene id in content.gd")
		var path := "res://assets/scenes/story/%s.webp" % id
		check(ResourceLoader.exists(path), path + " exists")
		if not ResourceLoader.exists(path):
			continue
		var im: Image = (load(path) as Texture2D).get_image()
		check(im.get_width() == 1920 and im.get_height() == 1080, path + " is 1920x1080")
	print("story_scenes_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
