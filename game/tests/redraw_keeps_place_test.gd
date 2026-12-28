extends SceneTree
## T-098: every change to the game redraws the screen. The redraw keeps the player's place: how far each list
## was scrolled, and what was typed in the sign-in fields. A different screen starts at the top.
## Run: godot --headless --path game --script res://tests/redraw_keeps_place_test.gd
var failures := 0
var checks := 0

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame

## The scroll areas of the screen that have something to scroll.
func _scrolls(main: Node) -> Array:
	return main.content.find_children("*", "ScrollContainer", true, false).filter(func(s):
		var bar: VScrollBar = s.get_v_scroll_bar()
		return bar.max_value - bar.page > 20.0)

func _initialize() -> void:
	var game = root.get_node("Game")
	var content = root.get_node("Content")
	root.size = Vector2i(1280, 720)
	game.save_path = "user://test_save_place.json"
	game.profile_path = "user://test_profile_place.cfg"
	game.reset(11)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	game.reset(11)
	game.s["phase"] = "morning"
	game.s["cash"] = 500
	game.s["day"] = 20   # the whole catalogue is open: the supplier list is long

	main._go_room("stock")
	main.morning_panel = "supplier"
	main._render()
	await _frames()
	var list: ScrollContainer = main.content.find_child("SupplierScroll", true, false)
	check(list != null, "a long supplier list scrolls")
	if list != null:
		list.scroll_vertical = 90
		await _frames()
		var at := list.scroll_vertical
		check(at > 0, "the list can be scrolled down")
		var good: String = game.goods_open()[5]
		var had: int = game.s["stock"][good]
		game.buy(good, 1)   # redraws the screen, as pressing +1 does
		check(game.s["stock"][good] == had + 1, "one was bought")
		await _frames()
		list = main.content.find_child("SupplierScroll", true, false)
		check(list.scroll_vertical == at, "after buying, the list stays where it was (%d, expected %d)" % [list.scroll_vertical, at])

		# another screen, then back: the list opens at the top
		main._close_morning_panel()
		await _frames()
		main.morning_panel = "supplier"
		main._render()
		await _frames()
		list = main.content.find_child("SupplierScroll", true, false)
		check(list.scroll_vertical == 0, "a panel opened again starts at the top")

	# every panel with something to scroll keeps its place through a redraw
	for panel in ["works", "vault", "term", "ledger", "decor", "town"]:
		main.morning_panel = panel
		main._render()
		await _frames()
		var found := _scrolls(main)
		if found.is_empty():
			continue
		found[0].scroll_vertical = 40
		await _frames()
		var y: int = found[0].scroll_vertical
		game.changed.emit()
		await _frames()
		var again := _scrolls(main)
		check(not again.is_empty() and again[0].scroll_vertical == y, "%s keeps its scroll" % panel)

	# a narrow window: the whole screen scrolls
	root.size = Vector2i(480, 320)
	await _frames()
	main.morning_panel = ""
	main._go_room("shop")
	game.s["phase"] = "title"
	main._render()
	await _frames()
	var page := _scrolls(main)
	check(not page.is_empty(), "a small window scrolls the title")
	if not page.is_empty():
		page[0].scroll_vertical = 30
		await _frames()
		var y: int = page[0].scroll_vertical
		main._render()
		await _frames()
		var after := _scrolls(main)
		check(not after.is_empty() and after[0].scroll_vertical == y, "the title keeps its scroll (%d, expected %d)" % [after[0].scroll_vertical if not after.is_empty() else -1, y])

	# the sign-in fields keep what was typed
	main.login_email_open = true
	var chain = root.get_node("Chain")
	var box := VBoxContainer.new()
	var field := LineEdit.new()
	field.name = "EmailField"
	box.add_child(field)
	main.content.add_child(box)
	field.text = "ana@example"
	field.grab_focus()
	field.caret_column = 3
	var place: Dictionary = main._typed_now()
	main._clear(main.content)
	var fresh := LineEdit.new()
	fresh.name = "EmailField"
	main.content.add_child(fresh)
	main._typed_back(place)
	await _frames()
	check(fresh.text == "ana@example", "the typed e-mail survives a redraw")
	check(fresh.has_focus() and fresh.caret_column == 3, "and so do the focus and the cursor")

	print("redraw keeps place: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
