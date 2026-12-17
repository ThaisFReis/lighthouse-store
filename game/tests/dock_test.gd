extends SceneTree
## T-027: the supplier dock (old sailor, small talk while buying). Run: godot --headless --path game --script res://tests/dock_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var content = root.get_node("Content")
	var kinds := ["greet", "buy", "buy_scarce", "broke", "empty", "bye"]
	var moods := ["calm", "smile", "grumpy"]
	check(content.SUPPLIER_NAME.has("pt") and content.SUPPLIER_NAME.has("en") and content.SUPPLIER_NAME["pt"] != "" and content.SUPPLIER_NAME["en"] != "", "the seller has a pt and an en name")
	for k in kinds:
		check(content.SUPPLIER_LINES.has(k), "lines exist for '%s'" % k)
		var arr: Array = content.SUPPLIER_LINES.get(k, [])
		check(arr.size() >= 3, "'%s' has at least three lines" % k)
		var seen := {}
		for ln in arr:
			check(ln.get("pt", "") != "" and ln.get("en", "") != "", "'%s' line has pt and en" % k)
			check(ln.get("mood", "") in moods, "'%s' line has a known mood" % k)
			check(not seen.has(ln.get("pt", "")), "'%s' has no repeated line" % k)
			seen[ln.get("pt", "")] = true
	# the pick is a pure function of (kind, n, day): same input, same line; the next n gives another line
	for k in kinds:
		var a: Dictionary = content.supplier_line(k, 0, 1)
		var b: Dictionary = content.supplier_line(k, 0, 1)
		check(a == b, "supplier_line('%s') is deterministic" % k)
		check(content.supplier_line(k, 1, 1)["pt"] != a["pt"], "'%s': the next n gives another line" % k)
		check(content.supplier_line(k, 0, 2)["pt"] != "" and content.supplier_line(k, 99, 7)["en"] != "", "'%s' works for any n and day" % k)
	check(content.supplier_line("nope", 0, 1)["pt"] != "", "an unknown kind falls back to a greeting")
	for m in moods:
		check(ResourceLoader.exists("res://assets/ui/seller_%s.png" % m), "portrait for mood %s exists" % m)
	check(ResourceLoader.exists("res://assets/scenes/supplier_dock.webp"), "the dock scene exists")
	print("dock test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
