extends SceneTree
## Guards for SPEC invariants INV-01 (determinism) and INV-09 (every string has pt and en),
## plus the dev-panel helpers of T-001.
## Run: godot --headless --path game --script res://tests/guards_test.gd

var failures := 0
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var content = root.get_node("Content")
	_i18n(content)
	_locale(root.get_node("Loc"))
	_golden(chain)
	_determinism(game, chain, content)
	_dev_jump(game, chain)
	print("guards: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)


# INV-04: the commitment preimage matches the golden vector shared with Rust and JavaScript.
func _golden(chain) -> void:
	var salt := PackedByteArray()
	for i in 32:
		salt.append(7)
	check(chain._hash_hex(1, 2, salt) == "eb73adf21459d2d2959ac61e1c76343653bc06487765c0cfa2e29ff08ddbaea0", "GDScript commitment matches the golden vector")
	check(chain._hash_hex(1, 3, salt) != chain._hash_hex(1, 2, salt), "a different omen changes the hash")


func _locale(loc) -> void:
	check(loc.detect("pt") == "pt" and loc.detect("pt_BR") == "pt" and loc.detect("PT") == "pt", "Portuguese locales pick pt")
	check(loc.detect("en") == "en" and loc.detect("es") == "en" and loc.detect("") == "en" and loc.detect("fr") == "en", "other locales pick English")


# INV-09: every dictionary that carries a language key carries both, and neither is empty.
func _i18n(content) -> void:
	var walked := [0]
	for name in ["GOOD", "VILLAGERS", "MEMORY", "NIGHTS", "ENDINGS", "PEERS", "EXPENSES", "CONCEPTS", "NOTEBOOK", "NOTEBOOK_VAULT", "NOTEBOOK_INFLATION", "BROKER", "NOTEBOOK_SCAM", "NOTEBOOK_MARGIN", "WORKS", "PROLOGUE_PAGES", "NOTEBOOK_TERM", "NOTEBOOK_POT", "NOTEBOOK_PLAN", "NOTEBOOK_RISK"]:
		_walk(content.get(name), name, walked)
	check(walked[0] > 100, "i18n walk visited the content tables (%d text pairs)" % walked[0])


func _walk(node, path: String, walked: Array) -> void:
	if node is Dictionary:
		if node.has("pt") or node.has("en"):
			walked[0] += 1
			check(node.has("pt") and node.has("en"), "%s has both pt and en" % path)
			for lang in ["pt", "en"]:
				if node.has(lang):
					var v = node[lang]
					if v is String:
						check(v.strip_edges() != "", "%s.%s is not empty" % [path, lang])
					elif v is Array:
						check(v.size() > 0, "%s.%s is not an empty list" % [path, lang])
			return
		for k in node:
			_walk(node[k], "%s.%s" % [path, str(k)], walked)
	elif node is Array:
		for i in node.size():
			_walk(node[i], "%s[%d]" % [path, i], walked)


# INV-01: same seed and same choices give the same final state.
func _determinism(game, chain, content) -> void:
	for seed_i in [3, 17, 29]:
		var a := _play(game, chain, content, seed_i)
		var b := _play(game, chain, content, seed_i)
		check(a == b, "season %d is deterministic" % seed_i)
		var c := _play(game, chain, content, seed_i + 1)
		check(a != c, "different seeds differ (%d)" % seed_i)


func _play(game, chain, content, seed_i: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	game.start_season(100000, seed_i)
	for day in range(1, 8):
		while chain.world_day() < day:
			chain.skip_wait()
		game.s["phase"] = "morning"
		for g in content.GOODS:
			game.buy(g, rng.randi() % 3)
		game.open_shop()
		while game.customers_left():
			var c: Dictionary = game.current_customer()
			game.serve("sell" if game.can_serve(c) else "decline")
		game.end_afternoon()
		var enabled: Array = game.night_choices().filter(func(x): return x["enabled"])
		game.choose(enabled[rng.randi() % enabled.size()]["id"])
		game.to_summary()
		game.next_day()
	return JSON.stringify([game.s["cash"], game.s["trust"], game.s["stock"], game.s["rel"], game.s["flags"], game.ending_key()])


# T-001: dev helpers jump to a day in local mode and set coins and trust.
func _dev_jump(game, chain) -> void:
	game.start_season(100000, 5)
	check(game.dev_jump(5), "dev_jump(5) works in local mode")
	check(game.s["day"] == 5 and game.s["phase"] == "morning", "dev_jump lands on the morning of day 5")
	check(chain.omen(5) >= 0, "the omen of day 5 is revealed after the jump")
	game.dev_set_cash(200)
	check(game.s["cash"] == 200, "dev_set_cash")
	game.dev_set_trust(99)
	check(game.s["trust"] == 10, "dev_set_trust clamps to the maximum")
	check(not game.dev_jump(9) or game.s["day"] == 7, "dev_jump clamps to the season length")
