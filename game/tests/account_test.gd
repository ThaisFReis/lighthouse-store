extends SceneTree
## T-066 (DEC-046): optional sign-in. Guest play stays the default; the account block shows only when the page offers it.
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
	check(chain.auth_available() and not chain.signed_in(), "guest by default")
	# calls with no web bridge do nothing and do not fail
	chain.sign_in("google")
	chain.verify_code("123456")
	chain.sign_out()

	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "title"
	main.show_details = true
	main.use_testnet_choice = true
	for lang in ["pt", "en"]:
		loc.set_lang(lang)
		# the page offers no sign-in: no account block
		chain.web = {"contract": "C1"}
		main._render()
		await process_frame
		check(main.find_child("AccountBox", true, false) == null, "no account block without the bundle (%s)" % lang)
		# guest, idle
		chain.web = {"contract": "C1", "auth": {"available": true, "mode": "guest", "step": "idle", "address": "", "email": "", "error": ""}}
		main._render()
		await process_frame
		check(main.find_child("AccountBox", true, false) != null, "account block for a guest (%s)" % lang)
		check(main.find_child("SignInGoogle", true, false) != null and main.find_child("EmailField", true, false) != null and main.find_child("SendCode", true, false) != null, "Google and e-mail entries (%s)" % lang)
		check(main.find_child("CodeField", true, false) == null, "no code field before the code was sent (%s)" % lang)
		# waiting for the code
		chain.web["auth"]["step"] = "entering_code"
		main._render()
		await process_frame
		check(main.find_child("CodeField", true, false) != null and main.find_child("VerifyCode", true, false) != null, "code field after sending (%s)" % lang)
		# signed in
		chain.web["auth"] = {"available": true, "mode": "pollar", "step": "authenticated", "address": "GCGEJ5QPXOMMAMGYPVXEPTCUH73ANJLQI5AAE5OPKDXAYBSHPGQW4R4D", "email": "", "error": ""}
		main._render()
		await process_frame
		var who = main.find_child("AccountWho", true, false)
		check(who != null and who.text.find("GCGEJ5…W4R4D") >= 0, "the signed-in line shows the short address (%s)" % lang)
		check(main.find_child("SignOut", true, false) != null and main.find_child("SignInGoogle", true, false) == null, "sign out replaces sign in (%s)" % lang)
		# an error is shown
		chain.web["auth"]["error"] = "ORIGIN_NOT_ALLOWED"
		main._render()
		await process_frame
		var found := false
		for l in main.find_children("*", "Label", true, false):
			if l.text.find("ORIGIN_NOT_ALLOWED") >= 0:
				found = true
		check(found, "an auth error is visible (%s)" % lang)
	print("account_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
