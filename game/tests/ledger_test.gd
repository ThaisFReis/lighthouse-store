extends SceneTree
## T-063 (DEC-047): the epilogue lists the player's own choices; every figure comes from a save field fed by the event itself.
## Run: godot --headless --path game --script res://tests/ledger_test.gd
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

func _text(game) -> String:
	var out := ""
	for l in game.choices_summary():
		out += l["pt"] + " | " + l["en"] + "\n"
	return out

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	game.save_path = "user://test_save_ledger.json"

	game.start_season(41)
	game.dev_set_cash(200)
	check(game.s["ledger"]["gave_up"] == 0 and game.s["ledger"]["donated"] == 0, "a new season starts with an empty ledger")

	# donations
	var before: int = game.s["cash"]
	game.donate("quay", 7)
	check(game.s["ledger"]["donated"] == before - game.s["cash"] and game.s["ledger"]["donated"] == 7, "donated equals what left the cash")

	# leaving the term vault early gives up the yield
	game.term_deposit(40)
	_day(game)
	_day(game)
	var pe: Dictionary = game.s["terms"][0]
	var forfeited := int(floor(pe["value"] - pe["principal"] + 0.000001))
	game.term_withdraw(0)
	check(game.s["ledger"]["gave_up"] == forfeited, "gave up the yield of the term vault (%d)" % forfeited)

	# leaving the pot early gives up the fee
	game.pot_contribute("bakery", 10)
	var g0: int = game.s["ledger"]["gave_up"]
	game.pot_exit(0)
	check(game.s["ledger"]["gave_up"] == g0 + int(ceil(10 * game.pot_exit_fee() - 0.000001)), "gave up the pot exit fee")

	# broker
	game.start_season(41)
	game.s["cash"] = 100
	game.s["phase"] = "broker"
	game.broker_decide(0)
	check(game.s["ledger"]["broker"] == "declined", "declining the broker is written")
	game.start_season(41)
	game.s["cash"] = 100
	game.s["phase"] = "broker"
	game.broker_decide(20)
	check(game.s["ledger"]["broker"] == "gave" and game.s["ledger"]["stake"] == 20, "giving to the broker is written")
	game.s["day"] = content.BROKER["loss_day"]
	game._resolve_broker()
	check(game.s["ledger"]["broker_lost"] == 20, "the loss is written when the broker vanishes")

	# the summary lines
	var t := _text(game)
	check(t.find("20") >= 0 and t.find("{") < 0, "the summary names the broker loss: " + t)
	check(game.choices_summary().size() >= 3, "at least three lines")
	for l in game.choices_summary():
		check(l.has("pt") and l.has("en") and l["pt"] != "" and l["en"] != "", "both languages")

	# an old save without a ledger loads and summarises without error
	game.s.erase("ledger")
	check(game.choices_summary().size() >= 1, "a save without a ledger still summarises")

	# every ending has the summary
	for key in ["light", "dim", "alone"]:
		game.s["trust"] = 9 if key == "light" else (2 if key == "alone" else 5)
		check(game.choices_summary().size() >= 1, "summary exists for " + key)
	# the epilogue screen shows the summary in both languages and still fits the window
	var loc = root.get_node("Loc")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(41)
	game.s["phase"] = "epilogue"
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		main._render()
		await process_frame
		await process_frame
		var box = main.find_child("ChoicesSummary", true, false)
		check(box != null and box.get_child_count() >= 4, "the epilogue shows the summary in " + lang)
		check(main.content.get_combined_minimum_size().y <= 720.0, "the epilogue fits 720 px high in %s (%s)" % [lang, main.content.get_combined_minimum_size().y])
	print("ledger_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
