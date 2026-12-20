extends SceneTree
## T-039: the night event seen in the shop at night, with choices as wooden cards.
## Run: godot --headless --path game --script res://tests/night_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _all_text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	if n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _all_text(c)
	return out

func _initialize() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_night.json"
	game.profile_path = "user://test_profile_night.cfg"
	check(ResourceLoader.exists("res://assets/scenes/night_scene.webp"), "night scene art exists")
	game.reset(11)
	game.s["phase"] = "morning"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "night"
	game.s["stock"]["oil"] = 5
	game.s["stock"][game.scarce_good()] = 5
	main._render()
	await process_frame
	var storm: bool = game.night_def()["id"] == "storm"
	check(main.counter_bg.visible and main.counter_bg.texture.resource_path.ends_with("night_storm_scene.webp" if storm else "night_scene.webp"), "the night scene is the background")
	game.s["day"] = 2
	main._refresh_chrome()
	check(game.night_def()["id"] != "storm" and main.counter_bg.texture.resource_path.ends_with("night_scene.webp"), "a calm night uses the calm scene")
	game.s["day"] = 1
	main._refresh_chrome()
	check(game.night_def()["id"] == "storm" and main.counter_bg.texture.resource_path.ends_with("night_storm_scene.webp"), "the storm night uses the storm scene")
	check(not main.scene_view.visible and not main.stock_strip.visible, "no sea strip or stock strip at night")
	for k in ["coin", "give", "lock", "lantern", "listen", "work"]:
		check(ResourceLoader.exists("res://assets/ui/night_%s.png" % k), "icon " + k)
	check(main.find_child("NightStory", true, false) != null, "story plank")
	var choices: Array = game.night_choices()
	for i in choices.size():
		var b = main.find_child("NightChoice%d" % i, true, false)
		check(b is Button, "choice %d is a button" % i)
		if b is Button:
			check(choices[i]["label"] in _all_text(b) and choices[i]["hint"] in _all_text(b), "choice %d shows its label and hint" % i)
			check(is_equal_approx(b.custom_minimum_size.y, main.NIGHT_CARD_H), "choice %d has the common card height" % i)
			check(b.disabled == not choices[i]["enabled"], "choice %d disabled state follows the game" % i)
			if not choices[i]["enabled"]:
				check(choices[i]["missing"] != "" and choices[i]["missing"] in _all_text(b), "locked choice %d says what is missing" % i)
			else:
				check(choices[i]["missing"] == "", "an open choice has no missing line")
	check(main.find_child("NightResult", true, false) == null and main.find_child("ToSummary", true, false) == null, "no result before choosing")
	for l in ["pt", "en"]:
		loc.set_lang(l)
		main._render()
		await process_frame
		check(main.find_child("NightStory", true, false) != null and _all_text(main.find_child("NightStory", true, false)).length() > 20, "story text (" + l + ")")
	loc.set_lang("pt")
	main._render()
	await process_frame
	var pick := -1
	for i in choices.size():
		if choices[i]["enabled"]:
			pick = i
			break
	check(pick >= 0, "at least one choice is available")
	game.add_log("Teste vendeu algo.", "Test sold something.")
	game.s["day_sales"] = {"bread": {"qty": 2, "coins": 16}, "oil": {"qty": 1, "coins": 7}}
	game.s["day_tips"] = 2
	main.find_child("NightChoice%d" % pick, true, false).pressed.emit()
	await process_frame
	check(game.s["night_choice"] == choices[pick]["id"], "pressing a choice chooses it")
	check(main.find_child("NightResult", true, false) != null, "the result is shown")
	check(main.find_child("ToSummary", true, false) is Button, "a button leads to the summary")
	check(main.find_child("NightChoice0", true, false) == null, "the choices give way to the result")
	main.find_child("ToSummary", true, false).pressed.emit()
	await process_frame
	check(game.s["phase"] == "summary" and main.counter_bg.visible and main.counter_bg.texture.resource_path.ends_with("night_scene.webp"), "the summary is set in the shop at night")
	check(not main.scene_view.visible, "no sea strip on the summary")
	check(main.find_child("SummaryLedger", true, false) != null, "paper ledger with the day's numbers")
	check(main.find_child("SummaryMemory", true, false) != null, "the sentence about what the shop remembers")
	check(main.find_child("NextDay", true, false) is Button, "a button goes on to the next day")
	var stxt := _all_text(main)
	check("Balanço do dia 1" in stxt, "the title is there")
	check(not ("Moedas" in stxt) and not ("Confiança" in stxt) and not ("→" in stxt), "no coin or trust change on the page")
	for g in ["bread", "oil"]:
		var art = main.find_child("SaleRow_" + g, true, false).find_child("ItemArt", true, false)
		check(art is TextureRect and art.texture != null and art.texture.resource_path.ends_with("%s.png" % g), "the row shows the picture of " + g)
	check(main.find_child("SaleRow_bread", true, false) != null and main.find_child("SaleRow_oil", true, false) != null, "a row for each good sold")
	check(main.find_child("SaleRow_candle", true, false) == null, "no row for a good that was not sold")
	check(main.find_child("SummaryTotal", true, false) != null and "25" in _all_text(main.find_child("SummaryTotal", true, false)), "the total sold is 25 (16 + 7 + 2 in tips = 25)")
	check("Gorjetas" in stxt, "tips get their own line")
	check(not game.s["log"].is_empty(), "the day has a log")
	# decluttered: the log, the vault, the notebook and the stock strip are one click away, not on the page
	for e in game.s["log"]:
		check(not (loc.s(e) in stxt), "log line hidden at first: " + loc.s(e).substr(0, 20))
	check(not ("sem multa" in stxt) and not ("Poder de compra" in stxt), "no vault or purchasing power on the first view")
	check(main.find_child("SummaryTabVault", true, false) == null and main.find_child("SummaryTabNote", true, false) == null, "vault and notebook live in the stock room, not here")
	check(not main.stock_strip.visible, "no stock strip on the summary")
	check(main.find_child("SummaryTabLog", true, false) == null and not ("Detalhes" in stxt), "no details button")
	check(main.find_child("SummaryDetail", true, false) == null, "no detail panel")
	# the text of every night's cards fits inside the card, in both languages, with and without stock
	for stocked in [true, false]:
		for lang in ["pt", "en"]:
			loc.set_lang(lang)
			for d in range(1, 22):
				game.s["day"] = d
				game.s["night_choice"] = ""
				game.s["phase"] = "night"
				for g in game.s["stock"]:
					game.s["stock"][g] = 1 if stocked else 0
				main._render()
				await process_frame
				await process_frame
				for k in 4:
					var cb = main.find_child("NightChoice%d" % k, true, false)
					if cb == null:
						continue
					var room: float = cb.size.y - 22.0 - 26.0
					var need: float = cb.get_child(0).get_combined_minimum_size().y
					check(need <= room + 0.5, "day %d %s card %d text fits (%.0f of %.0f px, stock %s)" % [d, lang, k, need, room, str(stocked)])
	loc.set_lang("pt")
	print("night: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
