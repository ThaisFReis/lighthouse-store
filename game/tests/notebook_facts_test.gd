extends SceneTree
## T-062 (DEC-047): notebook entries name what happened in this player's season, with the figures from the save's own events.
## Run: godot --headless --path game --script res://tests/notebook_facts_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _day(game) -> void:
	game.s["phase"] = "summary"
	game.next_day()

func _entry(game, id: String) -> Dictionary:
	for n in game.s["notebook"]:
		if n["id"] == id:
			return n
	return {}

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_nbf.json"

	# early exit from the term vault: the yield given up is in the entry
	game.start_season(31)
	game.dev_set_cash(100)
	game.term_deposit(40)
	_day(game)
	_day(game)
	var pe: Dictionary = game.preview_term_early(0) if game.has_method("preview_term_early") else {"forfeited": -1}
	game.term_withdraw(0)
	var n := _entry(game, "liquidity_early")
	check(not n.is_empty() and n.has("facts"), "the early exit entry carries facts")
	var text := " ".join(game.notebook_lines(n))
	check(text.find("{") < 0, "no placeholder is left in: " + text)
	check(text.find(str(int(n["facts"]["gave"]))) >= 0 and text.find("40") >= 0, "the entry names the principal and the yield given up: " + text)

	# matured term: payout, principal and gain
	game.start_season(31)
	game.dev_set_cash(100)
	game.term_deposit(40)
	for i in content.TERM_DAYS:
		_day(game)
	n = _entry(game, "liquidity_matured")
	check(not n.is_empty() and int(n["facts"]["payout"]) == int(n["facts"]["principal"]) + int(n["facts"]["gain"]), "matured entry: payout equals principal plus gain")
	check(" ".join(game.notebook_lines(n)).find("{") < 0, "matured entry has no placeholder")

	# leaving the pot early: the fee and the contribution
	game.start_season(8)
	game.dev_set_cash(100)
	game.pot_contribute("quay", 10)
	game.pot_exit(0)
	n = _entry(game, "coop_early")
	check(not n.is_empty() and int(n["facts"]["fee"]) == int(ceil(10 * game.pot_exit_fee() - 0.000001)) and int(n["facts"]["amount"]) == 10, "pot exit entry: fee and amount from the event")
	check(" ".join(game.notebook_lines(n)).find("{") < 0, "pot exit entry has no placeholder")

	# pot payout: the bonus
	game.start_season(8)
	game.dev_set_cash(100)
	game.pot_contribute("quay", 15)
	for i in 6:
		_day(game)
	game.s["phase"] = "summary"
	game.next_day()
	n = _entry(game, "coop_met")
	check(not n.is_empty() and int(n["facts"]["payout"]) == int(n["facts"]["amount"]) + int(n["facts"]["bonus"]), "pot payout entry: payout equals amount plus bonus")

	# an entry without facts (an older save) still renders, in both languages, without raw braces
	for lang in ["pt", "en"]:
		loc.lang = lang
		var old := {"id": "liquidity_early", "day": 1}
		check(" ".join(game.notebook_lines(old)).find("{") < 0, "old entry renders without braces in " + lang)
	loc.lang = "pt"
	# every placeholder used in the tables is a key that a call site provides
	var allowed := {"liquidity_early": ["back", "gave"], "liquidity_matured": ["payout", "principal", "gain"], "coop_early": ["fee", "amount", "pct"], "coop_met": ["payout", "amount", "bonus"]}
	for id in allowed:
		for lang in ["pt", "en"]:
			var re := RegEx.new()
			re.compile("\\{([a-z_]+)\\}")
			for line in game._notebook_def(id)["lines"][lang]:
				for m in re.search_all(line):
					check(m.get_string(1) in allowed[id], "placeholder %s is provided for %s" % [m.get_string(1), id])
	print("notebook_facts_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
