extends SceneTree
## T-028: the village works screen (master builder, small talk while donating). Run: godot --headless --path game --script res://tests/works_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var content = root.get_node("Content")
	var kinds := ["greet", "donate", "pot", "built", "broke", "done", "bye"]
	var moods := ["calm", "smile", "worried"]
	check(content.BUILDER_NAME["pt"] != "" and content.BUILDER_NAME["en"] != "", "the builder has a pt and an en name")
	for k in kinds:
		var arr: Array = content.BUILDER_LINES.get(k, [])
		check(arr.size() >= 3, "'%s' has at least three lines" % k)
		var seen := {}
		for ln in arr:
			check(ln.get("pt", "") != "" and ln.get("en", "") != "", "'%s' line has pt and en" % k)
			check(ln.get("mood", "") in moods, "'%s' line has a known mood" % k)
			check(not seen.has(ln.get("pt", "")), "'%s' has no repeated line" % k)
			seen[ln.get("pt", "")] = true
		var a: Dictionary = content.builder_line(k, 0, 1)
		check(a == content.builder_line(k, 0, 1), "builder_line('%s') is deterministic" % k)
		check(content.builder_line(k, 1, 1)["pt"] != a["pt"], "'%s': the next n gives another line" % k)
	check(content.builder_line("nope", 0, 1)["pt"] != "", "an unknown kind falls back to a greeting")
	for m in moods:
		check(ResourceLoader.exists("res://assets/ui/builder_%s.png" % m), "portrait for mood %s exists" % m)
	check(ResourceLoader.exists("res://assets/scenes/works_site.webp"), "the works scene exists")
	# the sailor still works the same way after the refactor
	check(content.supplier_line("greet", 0, 1)["pt"] != "", "supplier_line still works")
	print("works test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
