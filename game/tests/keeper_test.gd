extends SceneTree
## T-029: the vault keeper (vault and term vault screens). Run: godot --headless --path game --script res://tests/keeper_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var content = root.get_node("Content")
	var kinds := ["greet", "save", "take", "lock", "early", "broke", "bye"]
	var moods := ["calm", "smile", "stern"]
	check(content.KEEPER_NAME["pt"] != "" and content.KEEPER_NAME["en"] != "", "the builder has a pt and an en name")
	for k in kinds:
		var arr: Array = content.KEEPER_LINES.get(k, [])
		check(arr.size() >= 3, "'%s' has at least three lines" % k)
		var seen := {}
		for ln in arr:
			check(ln.get("pt", "") != "" and ln.get("en", "") != "", "'%s' line has pt and en" % k)
			check(ln.get("mood", "") in moods, "'%s' line has a known mood" % k)
			check(not seen.has(ln.get("pt", "")), "'%s' has no repeated line" % k)
			seen[ln.get("pt", "")] = true
		var a: Dictionary = content.keeper_line(k, 0, 1)
		check(a == content.keeper_line(k, 0, 1), "keeper_line('%s') is deterministic" % k)
		check(content.keeper_line(k, 1, 1)["pt"] != a["pt"], "'%s': the next n gives another line" % k)
	check(content.keeper_line("nope", 0, 1)["pt"] != "", "an unknown kind falls back to a greeting")
	for m in moods:
		check(ResourceLoader.exists("res://assets/ui/keeper_%s.png" % m), "portrait for mood %s exists" % m)
	check(ResourceLoader.exists("res://assets/scenes/vault_room.webp"), "the vault scene exists")
	check(ResourceLoader.exists("res://assets/scenes/term_room.webp"), "the term vault scene exists")
	check(ResourceLoader.exists("res://assets/scenes/notebook_desk.webp"), "the notebook scene exists")
	# the sailor still works the same way after the refactor
	check(content.supplier_line("greet", 0, 1)["pt"] != "", "supplier_line still works")
	print("keeper test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
