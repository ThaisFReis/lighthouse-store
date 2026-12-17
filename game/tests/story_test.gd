extends SceneTree
## T-046: story rules. The lighthouse captain is Captain Rui (DEC-036); only the prologue letter names Olavo.
## Run: godot --headless --path game --script res://tests/story_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

## Every string value (not dictionary keys) under `v`, depth first.
func _strings(v, out: Array) -> void:
	match typeof(v):
		TYPE_STRING:
			out.append(v)
		TYPE_ARRAY:
			for x in v:
				_strings(x, out)
		TYPE_DICTIONARY:
			for k in v:
				_strings(v[k], out)

func _initialize() -> void:
	var content = root.get_node("Content")
	var consts: Dictionary = content.get_script().get_script_constant_map()
	var olavo_in: Array = []
	var total := 0
	for name in consts:
		if name == "PROLOGUE_PAGES":
			continue
		var strs: Array = []
		_strings(consts[name], strs)
		total += strs.size()
		for s in strs:
			if String(s).contains("Olavo"):
				olavo_in.append("%s: %s" % [name, String(s).left(60)])
	check(total > 100, "the walk saw the game's strings (%d)" % total)
	check(olavo_in.is_empty(), "no villager-facing string names Olavo outside the prologue: %s" % str(olavo_in))
	# the captain is Rui in both languages, by name and by short name
	var v: Dictionary = content.VILLAGERS["olavo"]
	check(String(v["name"]["pt"]) == "Capitão Rui" and String(v["name"]["en"]) == "Captain Rui", "the captain's full name is Capitão Rui / Captain Rui")
	check(v["short"]["pt"] == "Rui" and v["short"]["en"] == "Rui", "the captain's short name is Rui")
	var lines_ok := false
	for l in v["lines"]:
		if String(l["pt"]).contains("Capitão Rui") and String(l["en"]).contains("Captain Rui"):
			lines_ok = true
	check(lines_ok, "the captain introduces himself as Rui in both languages")
	# the letter still comes from Olavo, a different person (DEC-036)
	var p0: Dictionary = content.PROLOGUE_PAGES[0]["text"]
	check(String(p0["pt"]).contains("Olavo") and String(p0["en"]).contains("Olavo"), "the letter is still signed by Olavo")
	check(not String(p0["pt"]).contains("Rui") and not String(p0["en"]).contains("Rui"), "the letter does not mention Rui")
	print("story: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
