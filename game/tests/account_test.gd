extends SceneTree
## T-066 / T-074 / T-096: when the page offers a sign-in (Pollar) the player signs in or chooses to play as a guest;
## without a way to sign in the guest key plays.
## Run: godot --headless --path game --script res://tests/account_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _initialize() -> void:
	var game = root.get_node("Game")
	var chain = root.get_node("Chain")
	var loc = root.get_node("Loc")
	game.save_path = "user://test_save_acct.json"

	# the helpers
	check(chain.short_address("GCGEJ5QPXOMMAMGYPVXEPTCUH73ANJLQI5AAE5OPKDXAYBSHPGQW4R4D") == "GCGEJ5…W4R4D", "short address")
	check(chain.short_address("GABC") == "GABC", "a short string stays whole")
	chain.web = {}
	check(not chain.auth_available() and not chain.signed_in() and chain.auth().is_empty(), "no page, no account")
	chain.web = {"auth": {"available": true, "mode": "pollar", "address": "G1"}}
	check(chain.auth_available() and chain.signed_in(), "signed in when the page says so")
	chain.web = {"auth": {"available": true, "mode": "guest"}}
	check(chain.auth_available() and not chain.signed_in(), "a guest is not signed in")
	# calls with no web bridge do nothing and do not fail
	chain.sign_in("google")
	chain.verify_code("123456")
	chain.sign_out()

	# the gate: when the title must wait for a sign-in
	chain.web_ready = false
	chain.web = {"auth": {"available": true, "checked": true, "mode": "guest"}}
	check(chain.login_gate() == "", "no page bridge (desktop build): no gate, the guest key plays")
	chain.web_ready = true
	chain.web = {"auth": {"available": false, "checked": false, "mode": "guest"}}
	check(chain.login_gate() == "checking", "the page is still looking for a saved session")
	chain.web = {"auth": {"available": false, "checked": true, "mode": "guest"}}
	check(chain.login_gate() == "", "Pollar could not start here: no gate, the guest key plays")
	chain.web = {"auth": {"available": true, "checked": true, "mode": "guest"}}
	check(chain.login_gate() == "login", "Pollar is there and nobody is signed in: sign in first")
	chain.web = {"auth": {"available": true, "checked": true, "mode": "pollar", "address": "G1"}}
	check(chain.login_gate() == "", "signed in: no gate")

	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "title"
	main.show_details = false
	chain.web_ready = true
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		chain.guest_chosen = false
		var play_words := ["Jogar", "Continuar"] if lang == "pt" else ["Play", "Continue"]
		# still checking: neither the login nor Play
		chain.web = {"auth": {"available": false, "checked": false, "mode": "guest", "step": "idle"}}
		main._render()
		await process_frame
		check(main.find_child("LoginPanel", true, false) == null and not _has_button(main, play_words), "checking: nothing to press yet (%s)" % lang)
		# not signed in: the login comes first, Play is not offered
		chain.web = {"auth": {"available": true, "checked": true, "mode": "guest", "step": "idle", "address": "", "email": "", "error": ""}}
		main._render()
		await process_frame
		check(main.find_child("LoginPanel", true, false) != null, "the title opens on the sign-in (%s)" % lang)
		check(main.find_child("SignInGoogle", true, false) != null and main.find_child("SignInEmail", true, false) != null, "two ways in, nothing else (%s)" % lang)
		check(main.find_child("EmailField", true, false) == null and main.find_child("AccountBox", true, false) == null, "the e-mail field opens only when asked (%s)" % lang)
		check(not _has_button(main, ["Detalhes"] if lang == "pt" else ["Details"]), "no Details button before signing in (%s)" % lang)
		main._set_login_email(true)
		await process_frame
		check(main.find_child("EmailField", true, false) != null and main.find_child("SendCode", true, false) != null and main.find_child("LoginBack", true, false) != null, "the e-mail field, Send code and Back (%s)" % lang)
		main._set_login_email(false)
		await process_frame
		check(not _has_button(main, play_words), "no Play or Continue before signing in (%s)" % lang)
		check(main.find_child("CodeField", true, false) == null, "no code field before the code was sent (%s)" % lang)
		main._new_season()
		check(game.s["phase"] == "title", "starting is refused while signed out (%s)" % lang)
		# T-096: playing without an account is a choice on the sign-in, and it can be undone
		var guest = main.find_child("PlayGuest", true, false)
		check(guest != null, "the sign-in offers Play as guest (%s)" % lang)
		if guest != null:
			guest.pressed.emit()
			await process_frame
			check(chain.login_gate() == "", "a guest passes the gate (%s)" % lang)
			check(main.find_child("LoginPanel", true, false) == null and _has_button(main, [play_words[0]]), "a guest is offered Play (%s)" % lang)
			# a game that belongs to an account is not the guest's to continue
			game.s["owner"] = "GCGEJ5QPXOMMAMGYPVXEPTCUH73ANJLQI5AAE5OPKDXAYBSHPGQW4R4D"
			game.save_game()
			main._render()
			await process_frame
			check(game.other_account_save() and not game.has_save() and not _has_button(main, [play_words[1]]), "a guest does not continue an account's game (%s)" % lang)
			game.s.erase("owner")
			game.save_game()
			var back = main.find_child("SignInTitle", true, false)
			check(back != null, "a guest can go to the sign-in (%s)" % lang)
			if back != null:
				back.pressed.emit()
				await process_frame
				check(chain.login_gate() == "login" and main.find_child("LoginPanel", true, false) != null, "back on the sign-in (%s)" % lang)
		# a saved game left mid-day is parked on the title, then resumes where it was
		game.s["phase"] = "afternoon"
		main._render()
		await process_frame
		check(game.s["phase"] == "title" and game.gated_phase == "afternoon", "a saved game does not open past the sign-in (%s)" % lang)
		# waiting for the code
		chain.web["auth"]["step"] = "entering_code"
		main._render()
		await process_frame
		check(main.find_child("CodeField", true, false) != null and main.find_child("VerifyCode", true, false) != null, "code field after sending (%s)" % lang)
		# an error is shown
		chain.web["auth"]["error"] = "ORIGIN_NOT_ALLOWED"
		main._render()
		await process_frame
		var found := false
		for l in main.find_children("*", "Label", true, false):
			if l.text.find("ORIGIN_NOT_ALLOWED") >= 0:
				found = true
		check(found, "an auth error is visible (%s)" % lang)
		# signed in: Play is back and the login panel is gone
		chain.web["auth"] = {"available": true, "checked": true, "mode": "pollar", "step": "authenticated", "address": "GCGEJ5QPXOMMAMGYPVXEPTCUH73ANJLQI5AAE5OPKDXAYBSHPGQW4R4D", "email": "", "error": ""}
		main._render()
		await process_frame
		check(main.find_child("LoginPanel", true, false) == null and _has_button(main, [play_words[0]]), "signed in: Play is offered (%s)" % lang)
		check(_has_button(main, [play_words[1]]) or not game.has_save(), "signed in: Continue is offered with a save (%s)" % lang)
		game.resume()
		check(game.s["phase"] == "afternoon" and game.gated_phase == "", "Continue returns to the phase the game was left in (%s)" % lang)
		game.s["phase"] = "title"
		main.show_details = true
		main._render()
		await process_frame
		var who = main.find_child("AccountWho", true, false)
		check(who != null and who.text.find("GCGEJ5…W4R4D") >= 0, "Details shows the short address (%s)" % lang)
		check(main.find_child("SignOut", true, false) != null and main.find_child("SignInGoogle", true, false) == null, "Details offers sign out (%s)" % lang)
		main.show_details = false
		# a sign-out button in plain view on the title, and in the menu during the game
		main._render()
		await process_frame
		check(main.find_child("SignOutTitle", true, false) != null, "the title offers Sign out without opening Details (%s)" % lang)
		chain.guest_chosen = true
		main._toggle_menu()
		await process_frame
		check(main.find_child("MenuSignOut", true, false) != null and main.find_child("MenuAccount", true, false) != null, "the menu shows the account and Sign out (%s)" % lang)
		main.find_child("MenuSignOut", true, false).pressed.emit()
		await process_frame
		check(not chain.guest_chosen, "signing out goes back to the sign-in, not to guest play (%s)" % lang)
		check(game.s["phase"] == "title" and (main.menu_layer == null or not is_instance_valid(main.menu_layer) or main.menu_layer.is_queued_for_deletion()), "Sign out closes the menu and goes to the title (%s)" % lang)
		# no way to sign in here (Pollar did not start): the guest key plays
		chain.web = {"auth": {"available": false, "checked": true, "mode": "guest", "step": "idle"}}
		main._render()
		await process_frame
		check(main.find_child("LoginPanel", true, false) == null and _has_button(main, [play_words[0]]), "without Pollar the guest can play (%s)" % lang)
		check(main.find_child("SignOutTitle", true, false) == null, "a guest has no Sign out (%s)" % lang)
	# what sharing the marks says it is linked to: a signed-in player's wallet is not a throw-away key
	for lang in [["pt", "descartável", "carteira"], ["en", "throw-away", "wallet"]]:
		root.get_node("Loc").set_lang(lang[0])
		for mode in ["pollar", "guest"]:
			chain.web = {"auth": {"available": true, "checked": true, "mode": mode, "address": "G1"}}
			var box: Control = main._share_box()
			var text := ""
			for c in box.get_children():
				if c is Label:
					text += c.text
			box.free()
			check(text.contains(lang[2]) == (mode == "pollar") and text.contains(lang[1]) == (mode == "guest"), "share note names what a %s result is linked to (%s)" % [mode, lang[0]])
	print("account_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _has_button(n: Node, words: Array) -> bool:
	if n is Button and n.text in words:
		return true
	for c in n.get_children():
		if _has_button(c, words):
			return true
	return false
