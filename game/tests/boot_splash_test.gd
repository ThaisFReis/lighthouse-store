extends SceneTree
## T-059: the game opens with its own splash and icon instead of the engine logo.
## Run: godot --headless --path game --script res://tests/boot_splash_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var img_path := "res://assets/ui/boot_splash.png"
	var icon_path := "res://assets/ui/icon.png"
	check(ProjectSettings.get_setting("application/boot_splash/image", "") == img_path, "boot splash image is ours")
	check(bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)), "boot splash image is shown")
	check(int(ProjectSettings.get_setting("application/boot_splash/minimum_display_time", 0)) >= 1000, "the splash stays at least 1 s")
	check(not bool(ProjectSettings.get_setting("application/boot_splash/use_filter", true)), "pixel art is not smoothed")
	check(ProjectSettings.get_setting("application/config/icon", "") == icon_path, "window icon is ours")
	for p in [img_path, icon_path]:
		check(ResourceLoader.exists(p), p + " exists")
		if ResourceLoader.exists(p):
			var im: Image = (load(p) as Texture2D).get_image()
			if p == img_path:
				check(im.get_width() == 1280 and im.get_height() == 720, p + " is 1280x720")
			else:
				check(im.get_width() == im.get_height() and im.get_width() >= 128, p + " is a square icon, at least 128 px")
	print("boot_splash_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
