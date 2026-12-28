extends SceneTree
## T-094: with an account, the saved game follows the player to another device (public, on the testnet).
## Run: godot --headless --path game --script res://tests/account_save_test.gd
var failures := 0
var checks := 0
var game
var chain

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _texts(n: Node) -> String:
	var out := ""
	if n is Label or n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out

func page(address: String, data: String = "", at: int = 0, available: bool = true) -> void:
	chain.backend = "testnet"
	chain.web = {"season": 1, "day": 1, "contract": "C", "player": address, "omens": [1, 1, 1, 1, 1, 1, 1],
		"auth": {"mode": "pollar", "checked": true, "available": true, "address": address},
		"cloud": {"available": available, "data": data, "at": at}}

## Forget everything on this "device".
func new_device() -> void:
	for f in [game.save_path, game.save_path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	game.pack_s1 = false
	game.reset()
	chain.cloud_sent = ""

func _initialize() -> void:
	game = root.get_node("Game")
	chain = root.get_node("Chain")
	game.save_path = "user://test_save_cloud.json"
	game.profile_path = "user://test_profile_cloud.cfg"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	root.get_node("Loc").set_lang("pt")

	page("GAAA")
	new_device()
	check(chain.cloud_sent == "", "nothing is sent before a game exists")
	game.start_testnet_season()
	check(chain.cloud_sent != "", "a new game is sent to the account")
	chain.cloud_sent = ""
	game.s["cash"] = 77
	game.commit()
	check(chain.cloud_sent == "", "not every change is sent")
	game.pack_s1 = true
	game.s["phase"] = "afternoon"
	game.commit()
	check(chain.cloud_sent != "", "a new part of the day is sent")
	check(chain.cloud_sent.length() < 16000, "and it is small (%d)" % chain.cloud_sent.length())
	game.s["cash"] = 81
	chain.cloud_sent = ""
	game.go_title()
	check(chain.cloud_sent != "", "Back to the start sends where the player is")
	var sent: String = chain.cloud_sent
	var at := int(Time.get_unix_time_from_system())

	# another device
	new_device()
	page("GAAA", sent, at)
	var offer: Dictionary = game.cloud_offer()
	check(int(offer.get("cash", 0)) == 81, "the other device is offered the account's game")
	main._render()
	await process_frame
	check(_texts(main).contains("Continuar da conta"), "and the title says so")
	game.commit()   # the market may save while the title is open
	check(chain.cloud_sent == "", "the fresh device does not overwrite it")
	check(game.take_cloud(), "taking it")
	check(game.s["cash"] == 81 and game.s["phase"] == "afternoon", "same coins, same point (%s %s)" % [game.s["cash"], game.s["phase"]])
	check(typeof(game.s["cash"]) == TYPE_INT and game.pack_s1, "numbers and the decoration pack come back")
	check(game.cloud_offer().is_empty(), "nothing more to offer once taken")

	# the same device, already up to date, is not asked
	page("GAAA", sent, at)
	game.go_title()
	check(game.cloud_offer().is_empty(), "no offer when this device is not behind")

	# keeping the local game when the account has a later one: asked first (T-095)
	game.s["progress_at"] = 1.0
	check(not game.cloud_offer().is_empty(), "a later game in the account is offered")
	chain.cloud_sent = ""
	chain.web_ready = true   # the title offers "Continue" for a testnet save only in the web page
	main.title_confirm_here = false
	main._continue_saved()
	check(game.s["phase"] == "title" and main.title_confirm_here and chain.cloud_sent == "", "Continue from here asks before replacing it")
	main._render()
	await process_frame
	check(_texts(main).contains("substitui o jogo da conta"), "and says what will be replaced")
	main._continue_saved()
	check(game.s["phase"] != "title" and chain.cloud_sent != "", "the second press keeps this one and sends it")
	check(game.cloud_offer().is_empty(), "choosing the local one settles it")
	chain.web_ready = false

	# further on beats a later clock (T-095)
	new_device()
	page("GAAA")
	game.start_testnet_season()
	game.s["day"] = 5
	game.s["phase"] = "night"
	game.commit()
	var far: String = chain.cloud_sent
	var run_id: int = game.s["season_id"]
	game.s["day"] = 1
	game.s["phase"] = "morning"
	game.s["point"] = "1:morning"
	game.s["progress_at"] = 9.0e12   # this device's clock says it is the latest
	game.go_title()
	page("GAAA", far, at)
	chain.cloud_sent = ""
	check(int(game.cloud_offer().get("day", 0)) == 5 and game.s["season_id"] == run_id, "the same game, further on in the account, is offered")
	game.commit()
	check(chain.cloud_sent == "", "and is not overwritten by the earlier point")

	# a different game in the account is never replaced without a choice
	new_device()
	page("GAAA")
	game.start_testnet_season()
	game.go_title()
	game.s["progress_at"] = 9.0e12
	page("GAAA", far, at)
	chain.cloud_sent = ""
	game.commit()
	check(not game.cloud_offer().is_empty() and chain.cloud_sent == "", "another game with a later clock does not replace it")

	# starting over was already confirmed by Play: the new game goes to the account
	game.start_testnet_season()
	check(chain.cloud_sent != "" and game.cloud_offer().is_empty(), "a new game replaces the account's")

	# another account in the same browser does not get this one's game (T-095)
	new_device()
	page("GAAA")
	game.start_testnet_season()
	game.go_title()
	chain.web_ready = true
	check(game.has_save(), "its owner can continue")
	page("GBBB")
	check(not game.has_save(), "another account is not offered it")
	main.title_confirm_new = false
	main._play_pressed()
	check(main.title_confirm_new and game.s["phase"] == "title", "and Play still asks before erasing it")
	chain.web_ready = false

	# a town donation still waiting: the account copy waits too (T-095)
	new_device()
	page("GAAA")
	game.start_testnet_season()
	chain.cloud_sent = ""
	game.s["town"] = {"n": 1, "pending": {"key": "d1", "at": game._now_ms()}}
	game.s["phase"] = "afternoon"
	game.commit()
	check(chain.cloud_sent == "", "nothing is sent while the donation is undecided")
	game.s["town"].erase("pending")
	game.commit()
	check(chain.cloud_sent != "", "it is sent once decided")
	chain.cloud_sent = ""
	game.s["town"] = {"n": 2, "pending": {"key": "d2", "at": game._now_ms() - 3600000}}
	game.s["phase"] = "night"
	game.commit()
	check(chain.cloud_sent != "", "a donation that never answers does not stop saving")

	# what is never offered or sent
	new_device()
	page("GAAA", sent, at)
	chain.web["season"] = 2
	check(game.cloud_offer().is_empty(), "a game of a season that is gone is not offered")
	page("GAAA", "bm90IGEgc2F2ZQ==", at)
	check(game.cloud_offer().is_empty(), "bytes that are not a save are ignored")
	page("GAAA", "", 0, false)
	game.start_testnet_season()
	check(chain.cloud_sent == "", "no account save on the contract: nothing is sent")
	page("GBBB")
	game.s["owner"] = "GAAA"
	game.s["phase"] = "night"
	game.commit()
	check(chain.cloud_sent == "", "another account's game is not sent to this one")

	# Play asks first when the account has a game, even on a device without one
	new_device()
	page("GAAA", sent, at)
	main.title_confirm_new = false
	main._play_pressed()
	check(game.s["phase"] == "title" and main.title_confirm_new, "Play asks before replacing the account's game")

	new_device()
	chain.use_local()
	print("account save: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
