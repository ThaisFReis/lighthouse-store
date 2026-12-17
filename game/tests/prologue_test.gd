extends SceneTree
## T-020: prologue "A carta do Farol". Run: godot --headless --path game --script res://tests/prologue_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	# a throwaway profile file so the real one is never touched
	game.profile_path = "user://test_profile_prologue.cfg"
	DirAccess.remove_absolute(game.profile_path)
	game.load_profile()

	# five pages, each with an image that exists and text in both languages (INV-09)
	var pages: Array = content.PROLOGUE_PAGES
	check(pages.size() == 5, "five prologue pages")
	for i in pages.size():
		var pg: Dictionary = pages[i]
		check(ResourceLoader.exists(pg["image"]), "page %d image exists" % (i + 1))
		for k in ["title", "text"]:
			for l in ["pt", "en"]:
				check(String(pg[k].get(l, "")).strip_edges() != "", "page %d %s has %s" % [i + 1, k, l])
	check(String(pages[0]["text"]["pt"]).contains("Olavo") and String(pages[0]["text"]["en"]).contains("Olavo"), "the letter is signed by Olavo")
	# honest claims (SPEC 2): the letter promises nothing about returns
	for l in ["pt", "en"]:
		var t := String(pages[0]["text"][l]).to_lower()
		check(not t.contains("garant") and not t.contains("guarantee") and not t.contains("%"), "letter %s makes no guarantee or number" % l)

	# first playthrough: no skip, reading to the end unlocks it
	check(not game.prologue_seen and not game.can_skip_prologue(), "first time: skip is not available")
	game.start_season(100000, 7)
	game.show_prologue()
	game.skip_prologue()
	check(game.s["phase"] == "prologue", "skip is refused on the first playthrough")
	game.end_prologue()
	check(game.s["phase"] == "morning" and game.s["day"] == 1, "finishing the prologue leads to the first morning")
	check(game.prologue_seen and game.can_skip_prologue(), "finishing the prologue unlocks skip")

	# the flag survives a restart and is independent from the season save (a new season wipes `s`)
	game.prologue_seen = false
	game.load_profile()
	check(game.prologue_seen, "the flag is read back from the profile file")
	game.reset()
	check(game.prologue_seen, "starting over keeps the flag")

	# second playthrough: skip lands in the same state as reading everything
	game.start_season(100000, 7)
	game.show_prologue()
	var before: Dictionary = game.s.duplicate(true)
	game.skip_prologue()
	check(game.s["phase"] == "morning" and game.s["day"] == 1, "skip leads to the first morning")
	game.start_season(100000, 7)
	game.show_prologue()
	game.end_prologue()
	check(game.s["cash"] == before["cash"] and game.s["trust"] == before["trust"] and game.s["stock"] == before["stock"], "skip and reading give the same starting state")
	check(game.s["phase"] == "morning", "reading to the end also lands on the first morning")

	DirAccess.remove_absolute(game.profile_path)
	print("prologue: checks ", checks, ", failures ", failures)
	quit(1 if failures > 0 else 0)
