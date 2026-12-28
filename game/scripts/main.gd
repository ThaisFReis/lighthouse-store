extends Control
## UI controller. Rebuilds the content area from Game.s whenever the state changes.

const INK := Color("3a2c24")
const PAPER := Color("f5ecd9")
const PAPER_DARK := Color("e8d3a8")
const EDGE := Color("c9a96b")
const ACCENT := Color("d9893b")
const ACCENT_DARK := Color("a85f1f")
const MUTED := Color("5e4f43")
const GOOD_GREEN := Color("5d8a5a")
const WARN_RED := Color("b4533a")

## Title post (assets/ui/title_post.png, stored size) and the title sign: where the two iron rings and the two sign ropes sit,
## so the ropes hang from the rings at any size. Measured on the files, in their own pixels.
const POST_SIZE := Vector2(724.0, 1023.0)
const POST_RING_X := 313.0
const POST_RING_GAP := 253.25
const POST_RING_Y := 126.0
const SIGN_PX := 984.0
const SIGN_ROPE_X := 198.0
const SIGN_ROPE_GAP := 577.0

var scene_view: SceneView
var title_bg: TextureRect
var prologue_bg: TextureRect
var prologue_page := 0
var shop_bg: TextureRect
var stock_bg: TextureRect
var counter_bg: TextureRect
var dock_bg: TextureRect
var works_bg: TextureRect
var bg_src := {}      # background TextureRect -> its picture ("" = the shop room composed from layers); loaded when shown
var _bg_warm: Array = []   # hidden backgrounds that are still loaded, oldest first
const BG_WARM := 2         # how many hidden backgrounds stay loaded, so going back is instant
var room_bgs := {}   # vault, term, ledger: full-screen scenes of the stock-room objects
var scene_box: Control          # the fitted 1280x720 box holding the morning scene's objects
var dock_kind := "greet"      # which kind of line the sailor says now (T-027)
var dock_n := 0               # lines shown this visit, so a new one comes up each time
var morning_room := "shop"    # the morning opens in the shop; the door leads to the stock room
var _last_phase := ""
var shelf_focus := false      # the shop is zoomed on the shelf: the goods are shown and can be placed
var shelf_sel := -1           # the slot whose price and amount are being adjusted
var serve_step := 0               # 0 = the customer greets, 1 = the price step
var step_key := ""
var works_mode := "give"            # village works: "give" (donate) or "pot" (the group pot)
var works_help := false
var keeper_help := false           # the vault keeper screens: rules shown on request
var guide_open := false            # the counter notebook (villagers, prices, news)
var guide_tab := 0
var guide_seen_day := 0           # the day whose notebook page the player last opened (drives the badge)
var _cust_scene: Control = null
var shelf_pick := ""          # the good chosen on the counter, waiting for a shelf slot
var tips_seen := {}          # the how-to hints already earned this session: "focus", "drop", "slot"
var morning_panel := ""       # which object panel is open in the morning ("" = none)
var _town_sig := ""          # what the town works panel last drew
var scene_open := ""          # the id of the scene being read on the summary ("" = none), T-048
var scene_line := 0
var wood_cache := {}
var top_left: Label
var menu_btn: Button
var tutorial_layer: Control
var menu_layer: Control
var hud_day: PanelContainer
var hud_day_icon: TextureRect
var hud_day_title: Label
var hud_day_phase: Label
var hud_coin: PanelContainer
var hud_coin_label: Label
var hud_trust: PanelContainer
var hud_hearts: HBoxContainer
var hud_trust_label: Label
var content: Control
var _view_drawn := ""         # which screen the content shows, so a redraw of the same one keeps the player's place
var wait_label: Label
var use_testnet_choice := false
var title_note := ""           # a short line under the title buttons (for example while the testnet answers)
const TESTNET_WAIT_SECONDS := 25.0
const TownWorks = preload("res://scripts/town_works.gd")
const QuayMarket := preload("res://scripts/quay_market.gd")
var market_tab := "village"    # the quay market: "village" (simulated villagers), "players" (real offers) or "post" (the form)
var mk_side := 0               # the form: 0 sell, 1 buy
var mk_good := ""
var mk_qty := 1
var mk_price := 3
var _mk_sig := ""              # what the players' tab last showed, so a refresh re-draws only when it changed
var show_details := false
var compact := false
var vw := 1280.0
var offer_unit := 0
var offer_key := ""
var _tick := 0.0
var _last_vr := Vector2.ZERO
const NIGHT_CARD_H := 196.0         # tall enough for a two-line title, three lines of hint and a "missing" line
var login_email_open := false     # the e-mail field of the sign-in is open
var title_confirm_new := false    # Play was pressed once over a saved game: the next press replaces it
var title_confirm_here := false   # "Continue from here" was pressed once while the account has another game
var bg_fill: TextureRect          # fills the bars beside a 16:9 room picture in wider or taller windows
var _tex_cache := {}          # path -> Texture2D (or null): the same few pictures are asked for on every redraw


func _ready() -> void:
	if not OS.has_feature("web"):
		DisplayServer.window_set_min_size(Vector2i(960, 540))
	theme = _make_theme()
	get_viewport().size_changed.connect(_fit_scene_box.call_deferred)
	RenderingServer.set_default_clear_color(Color("3a2f2c"))
	title_bg = TextureRect.new()
	bg_src[title_bg] = "res://assets/scenes/title_bg.png"
	title_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	title_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title_bg)
	prologue_bg = TextureRect.new()
	prologue_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prologue_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	prologue_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prologue_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prologue_bg.visible = false
	add_child(prologue_bg)
	# behind every 16:9 room picture: the same picture, enlarged to cover the window and darkened, so a window wider
	# (or taller) than 16:9 shows a soft continuation of the room instead of empty bars at the sides
	bg_fill = TextureRect.new()
	bg_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_fill.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_fill.modulate = Color(0.38, 0.36, 0.4)
	bg_fill.visible = false
	add_child(bg_fill)
	shop_bg = TextureRect.new()
	bg_src[shop_bg] = ""   # "" = the room composed from layers
	shop_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shop_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shop_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_bg.visible = false
	add_child(shop_bg)
	stock_bg = TextureRect.new()
	bg_src[stock_bg] = "res://assets/scenes/stock_room.webp"
	stock_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stock_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stock_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stock_bg.visible = false
	add_child(stock_bg)
	counter_bg = TextureRect.new()
	counter_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	counter_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	counter_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	counter_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_bg.visible = false
	add_child(counter_bg)
	dock_bg = TextureRect.new()
	bg_src[dock_bg] = "res://assets/scenes/supplier_dock.webp"
	dock_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dock_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dock_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_bg.visible = false
	add_child(dock_bg)
	works_bg = TextureRect.new()
	bg_src[works_bg] = "res://assets/scenes/works_site.webp"
	works_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	works_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	works_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	works_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	works_bg.visible = false
	add_child(works_bg)
	for rb in ["vault", "term", "ledger"]:
		var bgr := TextureRect.new()
		bg_src[bgr] = "res://assets/scenes/%s.webp" % {"vault": "vault_room", "term": "term_room", "ledger": "notebook_desk"}[rb]
		bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bgr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bgr.visible = false
		add_child(bgr)
		room_bgs[rb] = bgr
	scene_view = SceneView.new()
	add_child(scene_view)
	scene_view.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	scene_view.offset_bottom = 230
	_build_top_bar()
	content = Control.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_top = 286
	content.offset_left = 36
	content.offset_right = -36
	content.offset_bottom = -16
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	move_child(top_left.get_parent(), get_child_count() - 1)   # the top bar stays above full-screen scenes
	if OS.is_debug_build() and not OS.has_feature("web"):
		add_child(load("res://scripts/dev_panel.gd").new())
	get_window().size_changed.connect(_on_resize)
	_apply_scale()
	Game.changed.connect(_render)
	Loc.language_changed.connect(_render)
	Chain.updated.connect(_on_chain_updated)
	# on the web the season is played against the testnet contract unless the player picks the local one in Details
	if Chain.web_ready:
		use_testnet_choice = Chain.use_testnet()
	_render()
	scene_view.snap()


## Keeps one virtual pixel close to one CSS pixel and switches to a stacked layout on narrow windows.
func _apply_scale() -> bool:
	var win := get_window()
	var dpr := 1.0
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("window.devicePixelRatio || 1", true)
		dpr = maxf(1.0, float(v))
	var css_w := float(win.size.x) / dpr
	vw = clampf(css_w, 420.0, 1600.0)
	var vh := float(win.size.y) / maxf(0.1, float(win.size.x) / vw)
	win.content_scale_size = Vector2i(int(vw), 400)
	var was := compact
	compact = vw < 1150.0 or vh < 860.0
	_layout_chrome()
	return was != compact


func _on_resize() -> void:
	if _apply_scale():
		_render()


func _layout_chrome() -> void:
	scene_view.offset_bottom = 110 if compact else 230
	content.offset_top = 170 if compact else 286
	content.offset_left = 12 if compact else 36
	var full: bool = Game.s.get("phase", "title") in ["title", "prologue", "morning"] or _stage_mode()
	if full:
		# full-screen screens: the content fills the window (resizing used to push it down and right)
		content.offset_top = 0
		content.offset_left = 0
	content.offset_right = 0 if full else (-12 if compact else -36)
	content.offset_bottom = 0 if full else (-8 if compact else -16)
	var bar: Control = top_left.get_parent()
	bar.offset_left = 10 if compact else 24
	bar.offset_right = -10 if compact else -24
	bar.offset_top = 6 if compact else 10
	top_left.visible = false   # the title and the mode (local or testnet) live in the menu now


func _process(delta: float) -> void:
	# refit only when the window changes size (it used to run every frame)
	var vr := get_viewport_rect().size
	if vr != _last_vr:
		_last_vr = vr
		_fit_scene_box()
	_tick += delta
	if _tick < 0.5:
		return
	_tick = 0.0
	if Game.s["phase"] == "waiting" or Game.s["phase"] == "summary":
		if Game.s["phase"] == "waiting":
			Game.check_waiting()
		if is_instance_valid(wait_label):
			wait_label.text = _wait_text()


func _on_chain_updated() -> void:
	if Game.s["phase"] == "title" and get_viewport().gui_get_focus_owner() is LineEdit:
		return   # the player is typing an e-mail or a code: a refresh would drop it
	if Game.s["phase"] in ["title", "waiting"]:
		_render()
	elif Game.s["phase"] == "morning" and morning_panel == "town":
		if _town_signature() != _town_sig:
			_render()
	elif Chain.backend == "testnet" and Game.s["phase"] in ["summary", "epilogue"]:
		_render()
	elif Game.s["phase"] == "afternoon" and Chain.market_enabled() and not Game.customers_left() and market_tab != "village":
		var sig := JSON.stringify([Chain.market_book(), Chain.market_ledger() / 60, QuayMarket.own().size(), Game.s["cash"]])
		if sig != _mk_sig:
			_render()


# ---------- theme and small builders ----------

func _box(bg: Color, border: Color = Color.TRANSPARENT, radius: int = 12, bw: int = 0, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(bw)
	sb.set_content_margin_all(pad)
	return sb


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 18
	th.default_font = _body_font()
	th.set_color("font_color", "Label", INK)
	# tooltips: the engine default is a see-through grey that vanishes over the dark scenes; an opaque wooden tag instead
	th.set_stylebox("panel", "TooltipPanel", _box(Color("3b2616"), Color("d9a84e"), 8, 2, 12))
	th.set_color("font_color", "TooltipLabel", Color("fff3d6"))
	th.set_color("font_outline_color", "TooltipLabel", Color("1c1008"))
	th.set_constant("outline_size", "TooltipLabel", 0)
	th.set_font_size("font_size", "TooltipLabel", 17)
	th.set_stylebox("panel", "PanelContainer", _box(Color(PAPER, 0.97), EDGE, 14, 2, 16))
	# every plain button is a small wooden plank (the paper-card buttons looked out of place on the dark scenes)
	th.set_stylebox("normal", "Button", _plate("plate_hud_clean", 12, 14, 8))
	th.set_stylebox("hover", "Button", _plate("plate_hud_clean", 12, 14, 8, Color(1.28, 1.16, 1.02)))
	th.set_stylebox("pressed", "Button", _plate("plate_hud_clean", 12, 14, 8, Color(0.72, 0.66, 0.6)))
	th.set_stylebox("disabled", "Button", _plate("plate_hud_clean", 12, 14, 8, Color(0.55, 0.5, 0.47, 0.8)))
	th.set_stylebox("focus", "Button", _box(Color.TRANSPARENT, Color("ffd24a"), 6, 2, 0))
	th.set_color("font_color", "Button", CREAM)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color("e8c98d"))
	th.set_color("font_focus_color", "Button", CREAM)
	th.set_color("font_disabled_color", "Button", Color("8f7f6a"))
	th.set_constant("separation", "VBoxContainer", 10)
	th.set_constant("separation", "HBoxContainer", 10)
	return th


func _fmt(x: float) -> String:
	var s := "%.1f" % x
	return s.replace(".", ",") if Loc.lang == "pt" else s


func _verdict_text(good: String, unit: float) -> String:
	var base := Game.avg_cost(good) if Game.s["stock"][good] > 0 else float(Content.BUY_PRICE[good])
	var v := Game.price_verdict(good, unit)
	var head := Loc.p("Seu custo médio: %s por unidade. ", "Your average cost: %s per unit. ") % _fmt(base) if Game.s["stock"][good] > 0 \
		else Loc.p("Sem estoque; preço do fornecedor: %s. ", "No stock; supplier price: %s. ") % _fmt(base)
	match v:
		"bad": return head + Loc.p("Esse preço (%s/un.) dá prejuízo.", "This price (%s/unit) loses money.") % _fmt(unit)
		"ok": return head + Loc.p("Esse preço (%s/un.) é razoável, margem pequena.", "This price (%s/unit) is fair, thin margin.") % _fmt(unit)
	return head + Loc.p("Esse preço (%s/un.) é bom.", "This price (%s/unit) is good.") % _fmt(unit)


func _verdict_word(good: String, unit: float) -> String:
	match Game.price_verdict(good, unit):
		"bad": return Loc.p("prejuízo", "loss")
		"ok": return Loc.p("razoável", "fair")
	return Loc.p("bom", "good")


func _verdict_color(good: String, unit: float) -> Color:
	match Game.price_verdict(good, unit):
		"bad": return WARN_RED
		"ok": return Color("9a7b2a")
	return GOOD_GREEN


## A row of round pips, `filled` of `total` lit. Drawn, not typed: the fonts have no round-bullet glyphs.
func _pips(filled: int, total: int, d: int, color: Color) -> HBoxContainer:
	var row := _hbox(4)
	row.name = "Pips"
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in total:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(d, d)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var on := i < filled
		dot.add_theme_stylebox_override("panel", _box(color if on else Color(0, 0, 0, 0), color, d / 2, 2, 0))
		row.add_child(dot)
	return row


func _label(text: String, size: int = 18, color: Color = INK, wrap: bool = true) -> Label:
	size = maxi(size, MIN_TEXT)
	var l := Label.new()
	l.text = text
	if size >= TITLE_FROM:
		l.add_theme_font_override("font", _title_font())
		l.add_theme_font_size_override("font_size", size)
	else:
		l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, cb: Callable, primary: bool = false, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(min_w, 44)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		b.add_theme_stylebox_override("normal", _plate("plate_hud_clean", 12, 14, 8, Color(1.32, 1.1, 0.78)))
		b.add_theme_stylebox_override("hover", _plate("plate_hud_clean", 12, 14, 8, Color(1.5, 1.28, 0.95)))
		b.add_theme_stylebox_override("pressed", _plate("plate_hud_clean", 12, 14, 8, Color(0.95, 0.78, 0.55)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
	return b


## A wooden button shown as selected: lit wood and a gold label (it stays enabled, so it never looks disabled).
func _light_button(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxTexture = _wood_style("hover", int(b.custom_minimum_size.x)).duplicate()
		sb.modulate_color = Color(1.35, 1.2, 0.85)
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("ffe08a"))


## The wooden button art, scaled once to `width` and cached. Corners stay fixed, the middle stretches (9-slice).
func _wood_style(state: String, width: int) -> StyleBoxTexture:
	var key := "%s_%d" % [state, width]
	if not wood_cache.has(key):
		var src: Texture2D = load("res://assets/ui/button_%s.png" % state)
		var img: Image = src.get_image()
		var h := int(round(float(img.get_height()) * width / img.get_width()))
		img.resize(width, h, Image.INTERPOLATE_LANCZOS)
		var sb := StyleBoxTexture.new()
		sb.texture = ImageTexture.create_from_image(img)
		var mx := int(round(width * 0.11))
		var my := int(round(h * 0.28))
		sb.texture_margin_left = mx
		sb.texture_margin_right = mx
		sb.texture_margin_top = my
		sb.texture_margin_bottom = my
		sb.content_margin_left = mx
		sb.content_margin_right = mx
		sb.content_margin_top = my * 0.6
		sb.content_margin_bottom = my * 0.6
		wood_cache[key] = sb
	return wood_cache[key]


func _wood_button(text: String, cb: Callable, width: int = 230, font: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(width, 0)
	b.add_theme_stylebox_override("normal", _wood_style("normal", width))
	b.add_theme_stylebox_override("hover", _wood_style("hover", width))
	b.add_theme_stylebox_override("pressed", _wood_style("pressed", width))
	b.add_theme_stylebox_override("focus", _wood_style("hover", width))
	var dis: StyleBoxTexture = _wood_style("normal", width).duplicate()
	dis.modulate_color = Color(0.62, 0.56, 0.52)   # greyed but with its outline still visible
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_color_override("font_disabled_color", Color("c9b998"))
	_pixel(b, font)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("fff3d6"))
	b.add_theme_color_override("font_outline_color", Color("2e1d10"))
	b.add_theme_constant_override("outline_size", 6)
	return b


## The speech-card frame art (assets/ui/card_frame.png) as a 9-slice: the ornamented corners keep their size, the edges and the
## middle stretch. Content margins keep the text clear of the corner ornaments.
func _card_style() -> StyleBoxTexture:
	if not wood_cache.has("card"):
		var sb := StyleBoxTexture.new()
		sb.texture = load("res://assets/ui/card_frame.png")
		for side in ["left", "right", "top", "bottom"]:
			sb.set("texture_margin_" + side, 64)
		sb.content_margin_left = 60
		sb.content_margin_right = 60
		sb.content_margin_top = 40
		sb.content_margin_bottom = 40
		wood_cache["card"] = sb
	return wood_cache["card"]


func _panel(min_size: Vector2 = Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	return p


func _vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


## Two columns on wide windows, stacked on narrow ones.
func _cols(sep: int = 12) -> BoxContainer:
	var b: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


func _flow(sep: int = 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", 4)
	return f


## Puts a screen into the content area: scrollable on narrow windows, full rect otherwise.
func _mount(node: Control) -> void:
	if compact:
		var sc := ScrollContainer.new()
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(node)
		content.add_child(sc)
	else:
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_child(node)


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _outlined(l: Label, size: int = 20) -> Label:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 5)
	return l


# ---------- fixed chrome ----------

## Jersey 10 draws smaller than the usual UI fonts, so every font size in the game goes through this one factor.
const FONT_K := 1.3
## Three fonts (all SIL OFL, see docs/SOURCES.md): Nunito for running text; Jersey 10, a pixel font with clear digits, for
## numbers, plaques, menu and buttons; Pixelify Sans for titles (its 5 looks like an S and its 7 like a 1, so no digits there).
## Pixel fonts are for short text only: they are tiring to read in paragraphs.
const MIN_TEXT := 15     # no text below this size (the minimum for readability at 1280x720)
const TITLE_FROM := 22   # `_label` uses the title font from this size up


func _fz(size: int) -> int:
	return int(round(size * FONT_K))


var _fonts := {}


func _body_font() -> Font:
	if not _fonts.has("body"):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Nunito.ttf")
		# a variable font: ask for the weight axis by its OpenType tag number (the string key is not applied)
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 600}
		_fonts["body"] = fv
	return _fonts["body"]


func _title_font() -> Font:
	if not _fonts.has("title"):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/PixelifySans.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 600}
		_fonts["title"] = fv
	return _fonts["title"]


func _display_font() -> Font:
	if not _fonts.has("display"):
		_fonts["display"] = load("res://assets/fonts/Jersey10-Regular.ttf")
	return _fonts["display"]


## The pixel font at `size` (before the Jersey scale) on a label or button.
func _pixel(c: Control, size: int) -> void:
	c.add_theme_font_override("font", _display_font())
	c.add_theme_font_size_override("font_size", _fz(size))


const CREAM := Color("fff3d6")
const HUD_BG := Color("2b1d14")
const HUD_EDGE := Color("c79a5b")


## A 9-slice of one of the wooden plates (assets/ui/plate_*.png): `m` is the border kept at its size, `cx`/`cy` the text margins.
func _plate(name: String, m: int, cx: float, cy: float, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/%s.png" % name)
	sb.set_texture_margin_all(m)
	sb.content_margin_left = cx
	sb.content_margin_right = cx
	sb.content_margin_top = cy
	sb.content_margin_bottom = cy
	sb.modulate_color = tint
	return sb


## The wooden plaque of the top bar: the HUD plate without its inner gold trim, so no frame shows around the content.
func _hud_box(pad := 6) -> StyleBox:
	return _plate("plate_hud_clean", 12, 16, float(pad) + 2.0)


func _icon(name: String, px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/icon_%s.png" % name)
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


func _hud_label(size: int, color := CREAM, pixel := true) -> Label:
	size = maxi(size, 14)
	var l := Label.new()
	if pixel:
		_pixel(l, size)
	else:
		l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The top bar: the day and the time of day, the coins and the trust (hearts), then a menu button that holds Home and the language.
func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = 10
	bar.offset_bottom = 54
	bar.add_theme_constant_override("separation", 14)
	add_child(bar)
	top_left = _outlined(Label.new(), 18)
	top_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(top_left)
	# day plaque: a sun or moon, "Day 1 of 7", and the time of day
	hud_day = PanelContainer.new()
	hud_day.add_theme_stylebox_override("panel", _hud_box())
	var dh := _hbox(8)
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_day.add_child(dh)
	hud_day_icon = _icon("sun", 30)
	dh.add_child(hud_day_icon)
	var dv := _vbox(0)
	dh.add_child(dv)
	hud_day_title = _hud_label(18)
	hud_day_phase = _hud_label(14, Color("e8c98d"))
	dv.add_child(hud_day_title)
	dv.add_child(hud_day_phase)
	hud_day.custom_minimum_size = Vector2(250, 0)   # the same width in pt and en
	bar.add_child(hud_day)
	# coins plaque: a gold coin and the amount
	hud_coin = PanelContainer.new()
	hud_coin.add_theme_stylebox_override("panel", _hud_box())
	var ch := _hbox(8)
	hud_coin.add_child(ch)
	ch.add_child(_icon("coin", 26))
	hud_coin_label = _hud_label(22)
	ch.add_child(hud_coin_label)
	hud_coin.custom_minimum_size = Vector2(112, 0)
	bar.add_child(hud_coin)
	# trust plaque: ten small hearts (compact windows: one heart and the number)
	hud_trust = PanelContainer.new()
	hud_trust.add_theme_stylebox_override("panel", _hud_box())
	var th := _hbox(6)
	hud_trust.add_child(th)
	hud_hearts = _hbox(1)
	hud_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(hud_hearts)
	hud_trust_label = _hud_label(17, Color("e8c98d"))
	th.add_child(hud_trust_label)
	hud_trust.custom_minimum_size = Vector2(104, 0)
	bar.add_child(hud_trust)
	# a spacer pushes the menu to the right edge, whatever the window width
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	# the title screen keeps its own wooden language button; every other screen has the menu button
	var lang := _button("EN" if Loc.lang == "pt" else "PT", func(): Loc.set_lang("en" if Loc.lang == "pt" else "pt"))
	lang.custom_minimum_size = Vector2(84, 44)
	lang.name = "LangButton"
	bar.add_child(lang)
	menu_btn = Button.new()
	menu_btn.name = "MenuButton"
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.custom_minimum_size = Vector2(52, 38)
	for st in ["normal", "pressed", "focus"]:
		menu_btn.add_theme_stylebox_override(st, _plate("plate_hud_clean", 12, 10, 4, Color(0.75, 0.7, 0.66) if st == "pressed" else Color.WHITE))
	menu_btn.add_theme_stylebox_override("hover", _plate("plate_hud_clean", 12, 10, 4, Color(1.25, 1.15, 1.0)))
	menu_btn.tooltip_text = Loc.p("Menu", "Menu")
	menu_btn.pressed.connect(_toggle_menu)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var bar_line := Panel.new()
		bar_line.custom_minimum_size = Vector2(26, 5)
		bar_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_line.add_theme_stylebox_override("panel", _box(CREAM, Color(0.22, 0.12, 0.05), 2, 1, 0))
		bars.add_child(bar_line)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(bars)
	menu_btn.add_child(centre)
	bar.add_child(menu_btn)


## The menu board's look: the menu art (assets/ui/menu_board.png) when it exists, else the card frame.
func _menu_style() -> StyleBoxTexture:
	if ResourceLoader.exists("res://assets/ui/menu_board.png"):
		return _plate("menu_board", 84, 104, 96)
	return _plate("plate_card", 24, 44, 40)


## The menu opens in the middle of the screen over a dimmed scene: a wooden board with a title banner, Resume, the
## language (two choices, the current one pressed in) and Back to the start. A click outside the board, Esc or Resume closes it.
func _toggle_menu() -> void:
	if menu_layer != null and is_instance_valid(menu_layer):
		_close_menu()
		return
	menu_layer = Control.new()
	menu_layer.name = "MenuLayer"
	menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_menu())
	menu_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(centre)
	var board := PanelContainer.new()
	board.name = "MenuBoard"
	board.add_theme_stylebox_override("panel", _menu_style())
	board.custom_minimum_size = Vector2(520, 0)
	centre.add_child(board)
	var v := _vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	board.add_child(v)
	# the title banner
	var banner := Control.new()
	banner.custom_minimum_size = Vector2(0, 58)
	var banner_tex := TextureRect.new()
	banner_tex.texture = load("res://assets/ui/menu_banner.png") if ResourceLoader.exists("res://assets/ui/menu_banner.png") else load("res://assets/ui/plate_price.png")
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(banner_tex)
	var title := _label(Loc.p("Menu", "Menu"), 26, Color("fff3d6"), false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.add_child(title)
	v.add_child(banner)
	v.add_child(_menu_gap(6))
	var resume := _wood_button(Loc.p("Continuar", "Resume"), _close_menu, 300, 24)
	resume.name = "MenuResume"
	v.add_child(resume)
	var how_btn := _wood_button(Loc.p("Como jogar", "How to play"), func(): _close_menu(); _show_tutorial(), 300, 22)
	how_btn.name = "MenuTutorial"
	v.add_child(how_btn)
	v.add_child(_menu_rule())
	var lang_title := _label(Loc.p("Idioma", "Language"), 18, Color("f0dcaa"), false)
	lang_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lang_title)
	var row := _hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for code in ["pt", "en"]:
		var b := _wood_button("Português" if code == "pt" else "English", func(): _close_menu(); Loc.set_lang(code), 144, 20)
		b.name = "MenuLang_" + code
		if Loc.lang == code:
			_light_button(b)   # the current language is lit, not greyed out
		row.add_child(b)
	v.add_child(row)
	v.add_child(_menu_rule())
	var mode_row := _hbox(4)
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_child(_label(Chain.backend_label(), 16, Color("e0cfa5"), false))
	var saves := _label(Loc.p("· salva sozinho", "· saves by itself"), 16, Color("e0cfa5"), false)
	saves.name = "MenuAutosave"
	mode_row.add_child(saves)
	v.add_child(mode_row)
	v.add_child(_sound_row(Color("ffe6b8")))
	if Chain.signed_in():
		var au: Dictionary = Chain.auth()
		var who := _label(Loc.p("Conectado: ", "Signed in: ") + Chain.short_address(str(au.get("address", ""))), 15, Color("e0cfa5"), false)
		who.name = "MenuAccount"
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(who)
		var out := _wood_button(Loc.p("Sair da conta", "Sign out"), _sign_out, 300, 22)
		out.name = "MenuSignOut"
		v.add_child(out)
	var home := _wood_button(Loc.p("Voltar ao início", "Back to the start"), func(): _close_menu(); Game.go_title(), 300, 22)
	home.name = "MenuHome"
	v.add_child(home)
	v.add_child(_menu_gap(6))
	menu_layer.modulate.a = 0.0
	create_tween().tween_property(menu_layer, "modulate:a", 1.0, 0.12)


func _menu_gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## A thin gold line between the menu's groups.
func _menu_rule() -> Control:
	var line := ColorRect.new()
	line.color = Color("c79a5b", 0.55)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## The first time the prologue ends the how-to-play tutorial opens over the first morning.
func _leave_prologue(skip: bool) -> void:
	if skip:
		Game.skip_prologue()
	else:
		Game.end_prologue()
	if not Game.tutorial_seen and Game.s["phase"] == "morning":
		_show_tutorial()


## The how-to-play steps: [title pt, title en, text pt, text en].
const TUTORIAL := [
	["De manhã, o estoque", "Morning: the stock room",
		"O dia começa na loja; a porta leva ao estoque. Cada objeto de lá abre uma área: o Fornecedor para comprar, os cofres e a Obra para cuidar do dinheiro, o Caderno para anotar.",
		"The day starts in the shop; the door leads to the stock room. Each object there opens an area: the Supplier to buy, the vaults and the Works to look after your money, the Notebook to write in."],
	["A vitrine", "The shelf",
		"Na loja, clique na estante. Arraste os produtos para as vagas (cabem 5 de cada) e ajuste o preço. Só o que está na estante é vendido.",
		"In the shop, click the shelf. Drag goods onto the slots (each holds 5) and set the price. Only what is on the shelf is sold."],
	["À tarde, os clientes", "Afternoon: the customers",
		"Abra a loja. Os clientes chegam um a um: proponha um preço ou deixe o cliente ir. A confiança da vila, nos corações do alto, mostra como você está indo.",
		"Open the shop. Customers arrive one by one: propose a price or let them go. The village's trust, the hearts at the top, shows how you are doing."],
	["O mar", "The sea",
		"Todo dia o mar deixa um produto em falta no cais. Passe o mouse sobre o dia, no alto, para ver qual, e compre antes no Fornecedor.",
		"Every day the sea leaves one good short at the quay. Hover over the day at the top to see which, and buy it beforehand at the Supplier."],
]


## The tutorial: a wooden board over a dimmed scene, one step at a time. Closing it (Esc, outside click or the last button) counts as seen.
func _show_tutorial(step := 0) -> void:
	_close_menu()
	if tutorial_layer != null and is_instance_valid(tutorial_layer):
		remove_child(tutorial_layer)
		tutorial_layer.queue_free()
	var last: bool = step >= TUTORIAL.size() - 1
	var d: Array = TUTORIAL[step]
	tutorial_layer = Control.new()
	tutorial_layer.name = "TutorialLayer"
	tutorial_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(tutorial_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_tutorial())
	tutorial_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_layer.add_child(centre)
	var board := PanelContainer.new()
	board.name = "TutorialBoard"
	board.add_theme_stylebox_override("panel", _menu_style())
	board.custom_minimum_size = Vector2(560, 0)
	centre.add_child(board)
	var v := _vbox(14)
	board.add_child(v)
	var banner := Control.new()
	banner.custom_minimum_size = Vector2(0, 58)
	var banner_tex := TextureRect.new()
	banner_tex.texture = load("res://assets/ui/menu_banner.png")
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(banner_tex)
	var title := _label(Loc.p(d[0], d[1]), 24, Color("fff3d6"), false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(title)
	v.add_child(banner)
	var body := _label(Loc.p(d[2], d[3]), 21, Color("fff3d6"), false)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(430, 150)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(body)
	var count := _label("%d / %d" % [step + 1, TUTORIAL.size()], 16, Color("e8c98d"), false)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(count)
	var row := _hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back := _wood_button(Loc.p("Anterior", "Back"), _show_tutorial.bind(step - 1), 150, 20)
	back.name = "TutorialBack"
	back.disabled = step == 0
	row.add_child(back)
	var nxt := _wood_button(Loc.p("Começar", "Start") if last else Loc.p("Próximo", "Next"), _close_tutorial if last else _show_tutorial.bind(step + 1), 170, 22)
	nxt.name = "TutorialNext"
	row.add_child(nxt)
	v.add_child(row)
	v.add_child(_menu_gap(6))
	tutorial_layer.modulate.a = 0.0
	create_tween().tween_property(tutorial_layer, "modulate:a", 1.0, 0.12)


func _close_tutorial() -> void:
	Game.mark_tutorial_seen()
	if tutorial_layer != null and is_instance_valid(tutorial_layer):
		remove_child(tutorial_layer)
		tutorial_layer.queue_free()
	tutorial_layer = null


func _close_menu() -> void:
	if menu_layer != null and is_instance_valid(menu_layer):
		menu_layer.queue_free()
	menu_layer = null


## Fills the plaques for the current phase.
func _refresh_hud(ph: String, phase_name: String) -> void:
	var show_day := not ph in ["title", "prologue", "epilogue"]
	var show_money := not ph in ["title", "prologue"]
	hud_day.visible = show_day
	hud_coin.visible = show_money
	hud_trust.visible = show_money
	hud_day.tooltip_text = _omen_line() if ph in ["morning", "afternoon", "broker"] else ""
	hud_day_title.text = Loc.p("Dia %d de %d", "Day %d of %d") % [Game.s["day"], Content.DAYS * Content.CHAPTERS]
	hud_day_phase.text = phase_name
	if compact and phase_name != "":
		hud_day_title.text = Loc.p("Dia %d/%d", "Day %d/%d") % [Game.s["day"], Content.DAYS * Content.CHAPTERS] + " · " + phase_name
	hud_day_phase.visible = not compact
	var icon_name := "sun"
	if ph == "broker":
		icon_name = "dusk"
	elif ph in ["night", "summary", "waiting"]:
		icon_name = "moon"
	hud_day_icon.texture = load("res://assets/ui/icon_%s.png" % icon_name)
	hud_coin_label.text = str(Game.s["cash"])
	hud_coin_label.tooltip_text = Loc.p("Moedas", "Coins")
	hud_coin.tooltip_text = Loc.p("Moedas", "Coins")
	hud_trust.tooltip_text = Loc.p("Confiança da vila: %d de 10. Sobe quando você ajuda quem precisa; cai quando recusa ou cobra demais.", "Village trust: %d of 10. It rises when you help people in need and falls when you turn them away or overcharge.") % Game.s["trust"]
	_clear(hud_hearts)
	var n: int = clampi(int(Game.s["trust"]), 0, 10)
	if true:   # one heart and the number: ten hearts made the bar busy
		var h := TextureRect.new()
		h.texture = load("res://assets/ui/heart_on.png")
		h.custom_minimum_size = Vector2(18, 18)
		h.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		h.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hud_hearts.add_child(h)
		hud_trust_label.text = "%d/10" % n
	else:
		for i in 10:
			var h := TextureRect.new()
			h.texture = load("res://assets/ui/heart_on.png" if i < n else "res://assets/ui/heart_off.png")
			h.custom_minimum_size = Vector2(17, 17)
			h.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			h.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hud_hearts.add_child(h)
		hud_trust_label.text = ""
	hud_trust_label.visible = true


## The darkened, enlarged copy of whichever room picture is showing (see `bg_fill`).
## Shows or hides a background. A picture is loaded the first time it is shown; hidden ones stay loaded only while they
## are among the last BG_WARM, so the eight big room pictures are not all in memory at once.
func _bg_show(rect: TextureRect, on: bool) -> void:
	rect.visible = on
	if on:
		_bg_warm.erase(rect)
		if rect.texture == null and bg_src.has(rect):
			var path: String = bg_src[rect]
			rect.texture = _shop_texture() if path == "" else load(path)
	elif rect.texture != null and not _bg_warm.has(rect):
		_bg_warm.append(rect)
		while _bg_warm.size() > BG_WARM:
			var old: TextureRect = _bg_warm.pop_front()
			if not old.visible:
				old.texture = null


func _update_bg_fill() -> void:
	var src: TextureRect = null
	for b in [shop_bg, stock_bg, counter_bg, dock_bg, works_bg] + room_bgs.values():
		if b != null and b.visible:
			src = b
	bg_fill.visible = src != null
	bg_fill.texture = src.texture if src != null else null   # no copy kept of a picture that is no longer shown


func _refresh_chrome() -> void:
	var ph: String = Game.s["phase"]
	_layout_chrome()
	_bg_show(title_bg, ph == "title")
	prologue_bg.visible = ph == "prologue"
	if ph != "prologue":
		prologue_bg.texture = null
	_bg_show(shop_bg, ph == "morning" and morning_room == "shop")
	_apply_focus_zoom()
	_bg_show(stock_bg, ph == "morning" and morning_room == "stock")
	_bg_show(dock_bg, ph == "morning" and morning_room == "dock")
	_bg_show(works_bg, ph == "morning" and morning_room == "works")
	for rb in room_bgs:
		_bg_show(room_bgs[rb], ph == "morning" and morning_room == rb)
	if _stage_mode():
		var bg := "counter_scene"
		if ph == "summary":
			bg = "night_scene"
		elif ph == "night":
			bg = "night_storm_scene" if Game.night_def()["id"] == "storm" else "night_scene"
		elif not _counter_mode():
			bg = "day_scene"
		var bg_path := "res://assets/scenes/%s.webp" % bg
		if bg_src.get(counter_bg, "") != bg_path:
			bg_src[counter_bg] = bg_path
			counter_bg.texture = null   # another picture: load it below
	_bg_show(counter_bg, _stage_mode())
	_update_bg_fill()
	scene_view.visible = not ph in ["title", "prologue", "morning"] and not _stage_mode()
	if ph in ["title", "prologue", "morning"] or _stage_mode():
		content.offset_top = 0
		content.offset_left = 0
		content.offset_right = 0
		content.offset_bottom = 0
	scene_view.set_phase(ph)
	top_left.text = Loc.p("Armazém do Farol", "The Lighthouse Store") + ("" if ph == "title" else "  ·  " + Chain.backend_label())
	var phase_names := {
		"title": "", "prologue": "", "morning": Loc.p("Manhã", "Morning"), "afternoon": Loc.p("Tarde", "Afternoon"), "broker": Loc.p("Entardecer", "Dusk"),
		"night": Loc.p("Noite", "Night"), "summary": Loc.p("Balanço", "Summary"),
		"waiting": Loc.p("Espera", "Waiting"), "epilogue": Loc.p("Epílogo", "Epilogue"),
	}
	_refresh_hud(ph, phase_names[ph])
	var lang: Button = find_child("LangButton", true, false)
	if lang:
		lang.text = "EN" if Loc.lang == "pt" else "PT"
		if ph == "title":
			for st in ["normal", "hover", "pressed", "focus"]:
				lang.add_theme_stylebox_override(st, _wood_style("hover" if st in ["hover", "focus"] else st, 80))
			lang.add_theme_color_override("font_color", Color("fff3d6"))
			lang.add_theme_color_override("font_hover_color", Color("fff3d6"))
			lang.add_theme_color_override("font_pressed_color", Color("fff3d6"))
		else:
			pass
		lang.visible = ph == "title"
	menu_btn.visible = ph != "title"
	if ph == "title":
		_close_menu()



# ---------- screen routing ----------

func _render() -> void:
	_follow_town()
	if Chain.login_gate() != "":
		Game.park_for_login()   # a saved game must not open past the sign-in
	if Game.s["phase"] == "morning" and _last_phase != "morning":
		morning_room = "shop"
		shelf_focus = false
		shelf_sel = -1
	_last_phase = Game.s["phase"]
	_refresh_chrome()
	var view := _view_id()
	var same := view == _view_drawn
	var scrolled := _scrolled_now() if same else {}
	var typed := _typed_now() if same else {}
	_clear(content)
	wait_label = null
	if Game.s["phase"] != "morning":
		morning_panel = ""
		shelf_pick = ""
	if Game.s["phase"] != "summary":
		scene_open = ""
	match Game.s["phase"]:
		"title": _screen_title()
		"prologue": _screen_prologue()
		"morning": _screen_morning()
		"afternoon": _screen_afternoon()
		"broker": _screen_broker()
		"night": _screen_night()
		"summary": _screen_summary()
		"waiting": _screen_waiting()
		"epilogue": _screen_epilogue()
	if scene_open != "":
		_scene_overlay()
	_view_drawn = view
	_scrolled_back(scrolled)
	_typed_back(typed)


# ---------- the player's place (T-098) ----------
# Every change to the game rebuilds the content, so what the player did to a screen has to be carried over.

## Which screen is showing: a different one starts fresh.
func _view_id() -> String:
	return str([Game.s["phase"], morning_room, morning_panel, works_help, keeper_help, works_mode, market_tab, show_details, login_email_open, shelf_focus, scene_open, compact])


func _scrolled_now() -> Dictionary:
	var out := {}
	var areas := content.find_children("*", "ScrollContainer", true, false)
	for i in areas.size():
		var y: int = (areas[i] as ScrollContainer).scroll_vertical
		if y > 0:
			out[i] = y
	return out


func _scrolled_back(kept: Dictionary) -> void:
	if kept.is_empty():
		return
	var areas := content.find_children("*", "ScrollContainer", true, false)
	for i in kept:
		if i < areas.size():
			_scroll_to(areas[i], kept[i])


## A new list has no height until it is laid out: give its bar the room now, and set it again after the layout.
func _scroll_to(area: ScrollContainer, y: int) -> void:
	var bar := area.get_v_scroll_bar()
	bar.max_value = y + bar.page
	area.scroll_vertical = y
	await get_tree().process_frame
	if is_instance_valid(area):
		area.scroll_vertical = y


func _typed_now() -> Dictionary:
	var out := {}
	for f: LineEdit in content.find_children("*Field", "LineEdit", true, false):
		out[String(f.name)] = [f.text, f.caret_column, f.has_focus()]
	return out


func _typed_back(kept: Dictionary) -> void:
	for f: LineEdit in content.find_children("*Field", "LineEdit", true, false):
		if not kept.has(String(f.name)):
			continue
		var was: Array = kept[String(f.name)]
		f.text = was[0]
		if was[2]:
			f.grab_focus()
		f.caret_column = was[1]


# ---------- scenes (T-048) ----------

func _open_scene(id: String) -> void:
	scene_open = id
	scene_line = 0
	_render()


func _close_scene() -> void:
	scene_open = ""
	_render()


func _next_scene_line() -> void:
	var sc := Game.scene_offer()
	if sc.is_empty() or sc["id"] != scene_open:
		_close_scene()
		return
	scene_line += 1
	if scene_line >= sc["lines"].size():
		Game.play_scene(scene_open)
		scene_open = ""
	_render()


## The scene card over the summary: a picture (the speaker's portrait until the art exists), who speaks, the line,
## and Continue. Closing early loses nothing: the scene stays unseen and can be opened again.
func _scene_overlay() -> void:
	var sc := Game.scene_offer()
	if sc.is_empty() or sc["id"] != scene_open:
		scene_open = ""
		return
	var talker: String = str(sc["who"])
	if Content.VILLAGERS.has(talker) and ResourceLoader.exists("res://assets/villagers/%s_body_1.png" % talker):
		_scene_talk(sc, talker)   # a villager: the talk happens in the shop, with them standing at the counter
		return
	var dim := ColorRect.new()
	dim.name = "SceneDim"
	dim.color = Color(0.02, 0.03, 0.08, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.add_child(dim)
	var card := _panel()
	card.name = "SceneCard"
	card.add_theme_stylebox_override("panel", _card_style())
	var row := _hbox(18)
	card.add_child(row)
	var art := TextureRect.new()
	art.name = "ScenePortrait"
	var pic := "res://assets/scenes/story/%s.webp" % sc["id"]
	var portrait := "res://assets/villagers/%s_1.png" % sc["who"]
	art.texture = _tex(pic) if ResourceLoader.exists(pic) else _tex(portrait)
	art.custom_minimum_size = Vector2(220, 260)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(art)
	var col := _vbox(10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(_label(Loc.s(sc["title"]), 24, Color("ffd9a0")))
	var line: Dictionary = sc["lines"][clampi(scene_line, 0, sc["lines"].size() - 1)]
	var speaker: String = line["who"]
	if speaker != "narrator" and Content.VILLAGERS.has(speaker):
		col.add_child(_label(Loc.s(Content.VILLAGERS[speaker]["short"]), 18, Color("e0cfa5")))
	var text := _label(Loc.s(line), 20, Color("f3ead6"))
	text.name = "SceneText"
	text.custom_minimum_size.y = 110
	col.add_child(text)
	var btns := _hbox(12)
	var last: bool = scene_line >= sc["lines"].size() - 1
	var nx := _button(Loc.p("Fechar a conversa", "End the talk") if last else Loc.p("Continuar", "Continue"), _next_scene_line, true, 200)
	nx.name = "SceneNext"
	btns.add_child(nx)
	var cl := _button(Loc.p("Deixar para depois", "Leave it for later"), _close_scene, false, 200)
	cl.name = "SceneClose"
	btns.add_child(cl)
	col.add_child(btns)
	_center(card, 860)


## A talk with a villager, in the shop (T-077): they stand in the doorway as they do at the counter, the line is in a
## dialogue box at the bottom, and a click or Space goes on. The first line shows the scene's own picture instead, as
## the establishing shot; the later lines are in the shop. The quiet "leave it for later" stays one button away.
func _scene_talk(sc: Dictionary, vid: String) -> void:
	var layer := Control.new()
	layer.name = "SceneTalk"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(layer)
	var pic := "res://assets/scenes/story/%s.webp" % sc["id"]
	var opening: bool = scene_line == 0 and ResourceLoader.exists(pic)
	var bg_tex: Texture2D = _tex(pic) if opening else _tex("res://assets/scenes/counter_scene.webp")
	# the same picture, enlarged and darkened, fills the bars of a wide or tall window
	var fill := TextureRect.new()
	fill.texture = bg_tex
	fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fill.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.modulate = Color(0.38, 0.36, 0.4)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fill)
	var box := _scene_box()
	layer.add_child(box)
	var bg := TextureRect.new()
	bg.name = "SceneBackdrop"
	bg.texture = bg_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.size = Vector2(1280, 720)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not opening:
		bg.modulate = Color(0.82, 0.84, 0.95)   # the evening, when the talks happen
	box.add_child(bg)
	if not opening:
		var rel: int = int(Game.s["rel"].get(vid, 2))
		var fig := _counter_figure(vid, 2 if rel >= 4 else (0 if rel <= 1 else 1))
		fig.name = "SceneFigure"
		box.add_child(fig)
	else:
		var ttl := _plank(Color(0.7, 0.58, 0.5))
		ttl.name = "SceneTitle"
		ttl.position = Vector2(520, 20)
		ttl.add_child(_label(Loc.s(sc["title"]), 24, Color("ffd9a0"), false))
		box.add_child(ttl)
	var line: Dictionary = sc["lines"][clampi(scene_line, 0, sc["lines"].size() - 1)]
	var speaker: String = line["who"]
	var dlg := _plank(Color(0.7, 0.58, 0.5))
	dlg.name = "SceneCard"
	dlg.mouse_filter = Control.MOUSE_FILTER_STOP
	dlg.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dlg.position = Vector2(250, 540)
	dlg.custom_minimum_size = Vector2(700, 150)
	dlg.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_next_scene_line())
	box.add_child(dlg)
	var dv := _vbox(4)
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg.add_child(dv)
	if speaker != "narrator" and Content.VILLAGERS.has(speaker):
		var nm := _label(Loc.s(Content.VILLAGERS[speaker]["short"]), 22, Color("ffd9a0"))
		nm.name = "SceneSpeaker"
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dv.add_child(nm)
	var text := _label(Loc.s(line), 20, CREAM)
	text.name = "SceneText"
	text.custom_minimum_size.y = 84
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(text)
	var last: bool = scene_line >= sc["lines"].size() - 1
	var nx := _wood_button(Loc.p("Fechar a conversa", "End the talk") if last else Loc.p("Continuar", "Continue"), _next_scene_line, 230, 20)
	nx.name = "SceneNext"
	nx.position = Vector2(990, 556)
	box.add_child(nx)
	var cl := _wood_button(Loc.p("Deixar para depois", "Leave it for later"), _close_scene, 230, 18)
	cl.name = "SceneClose"
	cl.position = Vector2(990, 624)
	box.add_child(cl)


func _center(panel: Control, width: int) -> void:
	var box := CenterContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.custom_minimum_size.x = minf(float(width), vw - 24.0)
	box.add_child(panel)
	content.add_child(box)


# ---------- title ----------

func _screen_title() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side := 24 if compact else int(vw * 0.07)
	# the gallows post needs room on the left and a taller window; small windows keep the plain sign
	var post_on := vw >= 1000.0
	var sign_w := 400 if post_on else int(minf(440.0, vw - 2.0 * side))
	var ss := sign_w / SIGN_PX
	var kp := ss * SIGN_ROPE_GAP / POST_RING_GAP
	var side_left := side
	if post_on:
		side_left = int(POST_RING_X * kp - SIGN_ROPE_X * ss) + 20
	margin.add_theme_constant_override("margin_left", side_left)
	margin.add_theme_constant_override("margin_right", side)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 30)
	scroll.add_child(margin)
	var col := _vbox(10)
	col.alignment = BoxContainer.ALIGNMENT_BEGIN if post_on else BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if (post_on or not compact) else Control.SIZE_SHRINK_CENTER
	margin.add_child(col)
	if post_on:
		# leave room above the sign for the post; its top stub runs off the screen edge, which saves height
		var lift := Control.new()
		lift.custom_minimum_size.y = int(POST_RING_Y * kp) - 38
		col.add_child(lift)
	var sign := TextureRect.new()
	sign.texture = load("res://assets/ui/title_sign.png")
	sign.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sign.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	sign.custom_minimum_size = Vector2(sign_w, sign_w * 652.0 / 984.0)
	col.add_child(sign)
	if post_on:
		var post := TextureRect.new()
		post.texture = load("res://assets/ui/title_post.png")
		post.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		post.stretch_mode = TextureRect.STRETCH_SCALE
		post.mouse_filter = Control.MOUSE_FILTER_IGNORE
		post.show_behind_parent = true
		post.size = POST_SIZE * kp
		post.position = Vector2(SIGN_ROPE_X * ss - POST_RING_X * kp, -POST_RING_Y * kp)
		sign.add_child(post)
	var title := _outlined(Label.new(), 34 if sign_w > 360 else 26)
	title.text = Loc.p("Armazém do Farol", "The Lighthouse Store")
	title.add_theme_color_override("font_color", Color("fff3d6"))
	title.add_theme_color_override("font_outline_color", Color("2e1d10"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_left = sign_w * 0.12
	title.offset_right = -sign_w * 0.12
	sign.add_child(title)
	var gate := Chain.login_gate()
	var go := _vbox(2)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if gate == "":
		go.add_child(_wood_button(Loc.p("Começar de novo", "Start over") if title_confirm_new else Loc.p("Jogar", "Play"), _play_pressed, 250, 24))
		if title_confirm_new:
			var warn := _text_backing(_label(Loc.p("Começar de novo apaga o jogo salvo.", "Starting over erases the saved game."), 16, CREAM))
			warn.name = "NewGameWarning"
			go.add_child(warn)
		var cloud: Dictionary = Game.cloud_offer()
		if not cloud.is_empty():
			var cb := _wood_button(Loc.p("Continuar da conta (dia %d)", "Continue from account (day %d)") % int(cloud.get("day", 1)), _continue_cloud, 250, 20)
			cb.name = "ContinueCloud"
			go.add_child(cb)
		if Game.has_save():
			var here := Loc.p("Continuar", "Continue") if cloud.is_empty() else Loc.p("Continuar daqui", "Continue from here")
			if title_confirm_here and not cloud.is_empty():
				here = Loc.p("Substituir o da conta", "Replace the account's")
			go.add_child(_wood_button(here, _continue_saved, 250, 24))
			if title_confirm_here and not cloud.is_empty():
				var over := _text_backing(_label(Loc.p("Isso substitui o jogo da conta (dia %d) por este.", "This replaces the account's game (day %d) with this one.") % int(cloud.get("day", 1)), 16, CREAM))
				over.name = "ReplaceCloudWarning"
				go.add_child(over)
		go.add_child(_wood_button(Loc.p("Detalhes", "Details"), _toggle_details, 250, 24))
		if Chain.signed_in() and Game.cloud_offer().is_empty():   # with two games to pick from it stays in Details, so all fits
			var so := _wood_button(Loc.p("Sair da conta", "Sign out"), _sign_out, 250, 20)
			so.name = "SignOutTitle"
			go.add_child(so)
		elif Chain.guest_chosen and not Chain.signed_in():
			var si := _wood_button(Loc.p("Entrar na conta", "Sign in"), _set_guest.bind(false), 250, 20)
			si.name = "SignInTitle"
			go.add_child(si)
	if gate == "checking":
		col.add_child(_text_backing(_label(Loc.p("Verificando sua sessão…", "Checking your session…"), 18, CREAM)))
	elif gate == "login":
		# the game opens on the sign-in: nothing starts until the player is signed in. Only the way in is shown.
		var lp := _vbox(2)
		lp.name = "LoginPanel"
		lp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var guest := _wood_button(Loc.p("Jogar sem conta", "Play as guest"), _set_guest.bind(true), 250, 24)
		guest.name = "PlayGuest"
		lp.add_child(guest)
		_login_block(lp)
		col.add_child(lp)
	col.add_child(go)
	if title_note != "" and gate == "":
		var tn := _text_backing(_label(title_note, 16, CREAM))
		tn.name = "TitleNote"
		col.add_child(tn)
	if show_details and gate == "":
		_details_modal()


## Volume: a slider and a mute box, in the menu and in the title's details.
func _sound_row(ink: Color = INK) -> Control:
	var row := _hbox(10)
	row.name = "SoundRow"
	row.add_child(_label(Loc.p("Som", "Sound"), 17, ink, false))
	var sl := HSlider.new()
	sl.name = "VolumeSlider"
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = 0.0 if Sfx.muted else Sfx.volume
	sl.custom_minimum_size = Vector2(160, 30)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.add_theme_stylebox_override("slider", _box(Color("8a6a45"), EDGE, 6, 2, 4))
	sl.add_theme_stylebox_override("grabber_area", _box(Color("e0913a"), EDGE, 6, 2, 4))
	sl.add_theme_stylebox_override("grabber_area_highlight", _box(Color("ffb04f"), EDGE, 6, 2, 4))
	var pct := _label("", 16, ink, false)
	pct.name = "VolumeValue"
	pct.custom_minimum_size.x = 48
	pct.text = "%d%%" % roundi(sl.value * 100.0)
	sl.value_changed.connect(func(x: float) -> void:
		if x > 0.0 and Sfx.muted:
			Sfx.set_muted(false)
		Sfx.set_volume(x)
		pct.text = "%d%%" % roundi(x * 100.0))
	row.add_child(sl)
	row.add_child(pct)
	return row


## The title's details as a window over the picture: where the season runs, the account, and the simulator notice.
func _details_modal() -> void:
	var vr := get_viewport_rect().size
	var layer := Control.new()
	layer.name = "DetailsModal"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_toggle_details())
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var frame := _panel()
	frame.add_theme_stylebox_override("panel", _box(PAPER, EDGE, 14, 4, 22))
	var width := int(minf(660.0, vr.x - 24.0))
	frame.custom_minimum_size.x = width
	center.add_child(frame)
	var v := _vbox(10)
	frame.add_child(v)
	var title := _label(Loc.p("Detalhes", "Details"), 26, ACCENT_DARK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var body := _vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var season := _details_section(body, Loc.p("Onde a temporada roda", "Where the season runs"))
	var src := _hbox(10)
	src.alignment = BoxContainer.ALIGNMENT_CENTER
	var lb := _button(Loc.p("Local (simulado)", "Local (simulated)"), _set_source.bind(false), not use_testnet_choice, 200)
	src.add_child(lb)
	var tb := _button("Stellar testnet", _set_source.bind(true), use_testnet_choice, 200)
	tb.disabled = not Chain.web_ready
	src.add_child(tb)
	season.add_child(src)
	if not Chain.web_ready:
		season.add_child(_label(Loc.p("A testnet só na versão web, com o contrato publicado.", "Testnet is in the web build only, with the contract published."), 14, MUTED))
	if use_testnet_choice:
		var err := Chain.web_error()
		var info := Loc.p("Contrato: ", "Contract: ") + Chain.short_address(str(Chain.web.get("contract", "?"))) + "  ·  " + Loc.p("dia ", "day ") + str(Chain.world_day()) + "/30"
		var il := _label(info + ("\n" + err if err != "" else ""), 14, WARN_RED if err != "" else MUTED)
		il.tooltip_text = str(Chain.web.get("contract", ""))
		il.mouse_filter = Control.MOUSE_FILTER_PASS
		season.add_child(il)
	if Chain.signed_in():
		_details_section(body, Loc.p("Sua conta", "Your account")).add_child(_account_box(width - 80))
	_details_section(body, Loc.p("Som do jogo", "Game sound")).add_child(_sound_row())
	body.add_child(_label(Loc.p("Simulador de lojinha: as moedas e os preços são de brincadeira e não são conselho financeiro.",
		"A shop simulator: coins and prices are make-believe and not financial advice."), 14, MUTED))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(body)
	v.add_child(sc)
	_fit_height.call_deferred(sc, body, vr.y - 190.0)
	var foot := _hbox()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	var close := _wood_button(Loc.p("Fechar", "Close"), _toggle_details, 200, 20)
	close.name = "DetailsClose"
	foot.add_child(close)
	v.add_child(foot)


## A list as tall as what it holds, up to `most`: then it scrolls. The wrapped text knows its height after a layout.
func _fit_height(area: ScrollContainer, held: Control, most: float) -> void:
	for i in 2:
		if not is_instance_valid(area) or not is_instance_valid(held):
			return
		area.custom_minimum_size.y = minf(held.get_combined_minimum_size().y, most)
		await get_tree().process_frame


## One titled card inside the details window.
func _details_section(into: Control, title: String) -> VBoxContainer:
	var card := _panel()
	card.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.45), Color(EDGE, 0.45), 10, 2, 14))
	var v := _vbox(8)
	card.add_child(v)
	v.add_child(_label(title, 18, ACCENT_DARK))
	into.add_child(card)
	return v


## The sign-in on the title screen: two wooden buttons; the e-mail field and the code field open only when needed.
func _login_block(box: VBoxContainer) -> void:
	var au: Dictionary = Chain.auth()
	var step := str(au.get("step", "idle"))
	if step == "entering_code" or step == "verifying_code":
		box.add_child(_text_backing(_label(Loc.p("Enviamos um código para o seu e-mail.", "We sent a code to your e-mail."), 16, CREAM)))
		var code := LineEdit.new()
		code.name = "CodeField"
		code.placeholder_text = Loc.p("código", "code")
		code.custom_minimum_size = Vector2(250, 44)
		code.alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.text_submitted.connect(func(t): Chain.verify_code(t))
		box.add_child(code)
		var go := _wood_button(Loc.p("Verificar", "Verify"), func(): Chain.verify_code(code.text), 250, 24)
		go.name = "VerifyCode"
		box.add_child(go)
	elif login_email_open:
		var mail := LineEdit.new()
		mail.name = "EmailField"
		mail.placeholder_text = Loc.p("seu e-mail", "your e-mail")
		mail.custom_minimum_size = Vector2(250, 44)
		mail.alignment = HORIZONTAL_ALIGNMENT_CENTER
		mail.text_submitted.connect(func(t): Chain.sign_in("email", t))
		box.add_child(mail)
		var send := _wood_button(Loc.p("Enviar código", "Send code"), func(): Chain.sign_in("email", mail.text), 250, 24)
		send.name = "SendCode"
		box.add_child(send)
		var back := _wood_button(Loc.p("Voltar", "Back"), _set_login_email.bind(false), 250, 24)
		back.name = "LoginBack"
		box.add_child(back)
	else:
		var g := _wood_button(Loc.p("Entrar com Google", "Sign in with Google"), Chain.sign_in.bind("google"), 250, 24)
		g.name = "SignInGoogle"
		box.add_child(g)
		var e := _wood_button(Loc.p("Entrar com e-mail", "Sign in with e-mail"), _set_login_email.bind(true), 250, 24)
		e.name = "SignInEmail"
		box.add_child(e)
	if step in ["creating_session", "opening_oauth", "authenticating", "sending_email"]:
		box.add_child(_text_backing(_label(Loc.p("Aguardando o login…", "Waiting for the login…"), 15, CREAM)))
	if str(au.get("error", "")) != "":
		box.add_child(_text_backing(_label(str(au.get("error", "")), 14, Color("ffb4a0"))))


## Playing without an account, or going back to the sign-in (T-096).
func _set_guest(on: bool) -> void:
	Chain.guest_chosen = on
	login_email_open = false
	title_confirm_new = false
	title_confirm_here = false
	show_details = false
	_render()


func _set_login_email(on: bool) -> void:
	login_email_open = on
	_render()


## The account block in the title screen's details: who is signed in, and how to sign out.
## Signs out of the account and goes back to the sign-in; the save stays in this browser.
func _sign_out() -> void:
	title_confirm_here = false
	_close_menu()
	Chain.sign_out()
	Game.go_title()


func _account_box(w: int) -> Control:
	var au: Dictionary = Chain.auth()
	var box := _vbox(6)
	box.name = "AccountBox"
	var who := Loc.p("Conectado: ", "Signed in: ") + Chain.short_address(str(au.get("address", "")))
	if str(au.get("email", "")) != "":
		who += "  ·  " + str(au.get("email", ""))
	var l := _label(who, 15, INK)
	l.name = "AccountWho"
	box.add_child(l)
	if Chain.cloud_ready():
		var note := _label(Loc.p("O jogo salvo desta conta também vai para a testnet, para abrir em outro aparelho. Ele é público: moedas e estoque podem ser lidos por qualquer um.",
			"This account's saved game also goes to the testnet, to open on another device. It is public: anyone can read its coins and stock."), 13, MUTED)
		note.name = "CloudNote"
		box.add_child(note)
	box.add_child(_label(Loc.p("Suas ações no contrato são assinadas pela sua carteira Pollar, na testnet. O login é feito pelo Pollar (Google ou e-mail); o jogo não guarda seu e-mail.", "Your actions on the contract are signed by your Pollar wallet, on testnet. The login is done by Pollar (Google or e-mail); the game does not keep your e-mail."), 13, MUTED))
	var out := _button(Loc.p("Sair", "Sign out"), Chain.sign_out)
	out.name = "SignOut"
	box.add_child(out)
	box.custom_minimum_size.x = w - 24
	return box


## A dark, soft plate behind text that sits on a busy picture, so it stays readable.
func _text_backing(l: Label) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.07, 0.55)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(l)
	return pc


func _toggle_details() -> void:
	show_details = not show_details
	_render()


func _set_source(testnet: bool) -> void:
	if testnet:
		use_testnet_choice = Chain.use_testnet()
	else:
		use_testnet_choice = false
		Chain.use_local()
	_render()


func _cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _new_season() -> void:
	if Chain.login_gate() != "":
		return   # signing in comes first
	if use_testnet_choice and Chain.backend == "testnet":
		if not Chain.testnet_ready():
			# the contract has not answered yet: wait a little, then play the local season instead of staying stuck
			if Chain.web_error() == "" and Chain.testnet_wait_seconds() < TESTNET_WAIT_SECONDS:
				title_note = Loc.p("Conectando à testnet da Stellar… tente de novo em instantes.", "Connecting to the Stellar testnet… try again in a moment.")
				_render()
				return
			use_testnet_choice = false
			Chain.use_local()
			Game.start_season()
			Game.add_log("A testnet não respondeu; esta é a temporada local.", "The testnet did not answer; this is the local season.")
		else:
			Game.start_testnet_season()
	else:
		Chain.use_local()
		Game.start_season()
	title_note = ""
	prologue_page = 0
	Game.show_prologue()


## Play: over a saved game the first press only asks.
func _play_pressed() -> void:
	title_confirm_here = false
	if (Game.has_save() or Game.other_account_save() or not Game.cloud_offer().is_empty()) and not title_confirm_new:
		title_confirm_new = true
		_render()
		return
	title_confirm_new = false
	_new_season()


## Continue the account's game, saved from another device.
func _continue_cloud() -> void:
	title_confirm_new = false
	title_confirm_here = false
	use_testnet_choice = true
	Game.take_cloud()


## Continue the saved game on the backend it was played on.
func _continue_saved() -> void:
	title_confirm_new = false
	if not Game.cloud_offer().is_empty():
		if not title_confirm_here:
			title_confirm_here = true
			_render()
			return
		Game.keep_local()
	title_confirm_here = false
	if Game.saved_backend() == "testnet":
		use_testnet_choice = Chain.backend == "testnet" or Chain.use_testnet()
	else:
		use_testnet_choice = false
		Chain.use_local()
	Game.resume()


# ---------- prologue ----------

func _prologue_last() -> bool:
	return prologue_page >= Content.PROLOGUE_PAGES.size() - 1


func _prologue_next() -> void:
	if not _prologue_last():
		prologue_page += 1
		_render()


func _prologue_back() -> void:
	if prologue_page > 0:
		prologue_page -= 1
		_render()


## Click anywhere, Enter, Space or Right arrow turns the page; on the last page only the button opens the store.
func _unhandled_key_input(event: InputEvent) -> void:
	if tutorial_layer != null and is_instance_valid(tutorial_layer) and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close_tutorial()
		return
	if menu_layer != null and is_instance_valid(menu_layer) and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close_menu()
		return
	if show_details and Game.s["phase"] == "title" and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_toggle_details()
		return
	if scene_open != "" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			_next_scene_line()
			return
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_scene()
			return
	if _counter_mode() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			_close_guide() if guide_open else _open_guide()
			return
		if event.keycode == KEY_ESCAPE and guide_open:
			get_viewport().set_input_as_handled()
			_close_guide()
			return
	if _counter_mode() and not guide_open and serve_step == 0 and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		_advance_serve()
		return
	if Game.s["phase"] == "morning" and morning_room == "shop" and event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if shelf_focus and n >= 0 and n < Game.stock_goods().size():
			get_viewport().set_input_as_handled()
			_pick_good(Game.stock_goods()[n])
		elif event.keycode == KEY_ESCAPE and shelf_focus:
			get_viewport().set_input_as_handled()
			if shelf_pick != "":
				shelf_pick = ""
				_render()
			elif shelf_sel >= 0:
				shelf_sel = -1
				_render()
			else:
				_set_shelf_focus(false)
		return
	if Game.s["phase"] != "prologue" or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		if _prologue_last():
			_leave_prologue(false)
		else:
			_prologue_next()
	elif event.keycode == KEY_LEFT:
		get_viewport().set_input_as_handled()
		_prologue_back()


func _screen_prologue() -> void:
	var pages: Array = Content.PROLOGUE_PAGES
	prologue_page = clampi(prologue_page, 0, pages.size() - 1)
	var page: Dictionary = pages[prologue_page]
	var last := _prologue_last()
	prologue_bg.texture = load(page["image"])
	var cream := Color("f3ead6")
	var dim := Color("c9bfa8")
	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.pressed.connect(_prologue_next)
	content.add_child(hit)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24 if not compact else 12)
	margin.add_theme_constant_override("margin_top", 64)
	content.add_child(margin)
	var col := _vbox(0)
	col.alignment = BoxContainer.ALIGNMENT_END
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)
	var box := _panel()
	box.add_theme_stylebox_override("panel", _card_style())
	box.custom_minimum_size.x = minf(1000.0, vw - 48.0)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(box)
	var v := _vbox(10)
	box.add_child(v)
	var head := _hbox(12)
	var ptitle := _label(Loc.s(page["title"]), 24, Color("ffd9a0"))
	ptitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ptitle)
	if Game.can_skip_prologue() and not last:
		# Skip is a small link in the corner, away from Back and Continue
		var skip := Button.new()
		skip.name = "PrologueSkip"
		skip.text = Loc.p("Pular", "Skip")
		skip.flat = true
		skip.focus_mode = Control.FOCUS_NONE
		skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		skip.add_theme_font_size_override("font_size", 17)
		skip.add_theme_color_override("font_color", Color("e0cfa5"))
		skip.add_theme_color_override("font_hover_color", Color("ffe08a"))
		skip.pressed.connect(_leave_prologue.bind(true))
		head.add_child(skip)
	v.add_child(head)
	v.add_child(_label(Loc.s(page["text"]), 17 if compact else 20, cream))
	if last:
		v.add_child(_label(Loc.p("Como jogar: de manhã compre no fornecedor e escolha a vitrine; à tarde atenda os clientes e negocie o preço; à noite decida. Cada escolha custa algo. Moradores simulados reconstroem a vila um pouco por dia; as moedas que você doar às obras aceleram o trabalho, mas saem do seu caixa.",
			"How to play: in the morning buy from the supplier and pick the display; in the afternoon serve customers and haggle; at night decide. Every choice costs something. Simulated villagers rebuild the village a little each day; coins you donate to the works speed things up, but come out of your cash."), 16 if compact else 17, Color("e3d9c0")))
	var row := _hbox(14)
	v.add_child(row)
	row.add_child(_label("%d / %d" % [prologue_page + 1, pages.size()], 16, Color("d8cdb2"), false))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	if prologue_page > 0:
		row.add_child(_wood_button(Loc.p("Voltar", "Back"), _prologue_back, 190, 20))
	if last:
		row.add_child(_wood_button(Loc.p("Abrir o armazém", "Open the store"), _leave_prologue.bind(false), 260, 22))
	else:
		row.add_child(_wood_button(Loc.p("Continuar", "Continue"), _prologue_next, 190, 20))


# ---------- morning ----------

func _omen_line() -> String:
	var sc := Game.scarce_good()
	var day: int = Game.s["day"]
	if sc == "":
		return Loc.p("O presságio de hoje ainda não chegou.", "Today's omen has not arrived yet.")
	if day > Content.DAYS:   # chapters 2 and 3 are played off chain (DEC-038)
		return Loc.p("O mar anda inquieto: hoje falta %s no cais.", "The sea is restless: %s is short at the quay today.") % Content.scarce_name(sc) \
			+ "\n" + Loc.p("Sorteio do capítulo %d, derivado dos compromissos da temporada (fora da cadeia)", "Chapter %d draw, derived from the season's commitments (off chain)") % Game.chapter()
	var c := Chain.commitment(day)
	var short := c.substr(0, 10) + "…" if c != "" else "?"
	var tail := Loc.p(" (compromisso ", " (commitment ") + short + ")" if show_details else ""
	return Loc.p("O mar anda inquieto: hoje falta %s no cais.", "The sea is restless: %s is short at the quay today.") % Content.scarce_name(sc) \
		+ "\n" + Loc.p("Sorteio do dia %d ", "Day %d draw ") % day + (Loc.p("revelado e verificado", "revealed and verified") if Chain.is_verified(day) else Loc.p("revelado", "revealed")) \
		+ tail


## The morning is the shop itself: the empty-shelf scene (assets/scenes/shop_shelf.webp, 1920x1080 design space), six shelf
## slots, a counter with the four goods and their selling prices, and five objects that open the other areas as panels.
const SHELF_RECTS := [Rect2(656, 317, 173, 149), Rect2(864, 317, 202, 149), Rect2(1089, 317, 178, 149),
	Rect2(656, 494, 173, 154), Rect2(864, 494, 202, 154), Rect2(1089, 494, 178, 154)]
## The stock room objects: id, texture, design rect, name pt, name en. The doors join the stock room and the shop.
const STOCK_OBJECTS := [
	["works", Rect2(1375, 390, 260, 245.7), "Obra da vila", "Village works"],
	["ledger", Rect2(974.3, 599.3, 297.1, 145), "Caderno", "Notebook"],
	["term", Rect2(559.3, 804.3, 228.6, 150), "Cofre a prazo", "Term vault"],
	["vault", Rect2(291.4, 702.9, 276.4, 207.1), "Cofre", "Vault"],
	["supplier", Rect2(1424.3, 615, 310.7, 288.6), "Fornecedor", "Supplier"],
]
## The doors: in the stock room the door is painted in the scene (its outline sprites are named "door"),
## in the shop a sprite is placed over it.
const STOCK_DOOR := Rect2(34, 301, 238, 649)
## The shop door sprite (assets/shop/door.png, placed at the layout.json "door" rect) with 8 px around it for the outline (assets/objects/outline/door_shop_*, made by scripts/make_door_outline.py).
const SHOP_DOOR := Rect2(42, 308, 249, 625)


## The shop scenes live in a 1280x720 box that is scaled to fit the window (never cropped, never stretched), so
## objects, cards and text keep their proportions at any window size. Rects are given in a 1920x1080 design space.
func _scene_box() -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size = Vector2(1280, 720)
	scene_box = box
	_fit_scene_box()
	return box


## Keeps the scene box fitted to the window. Called when the box is built and whenever the window is resized,
## so the objects, outlines and cards stay on top of the (also fitted) background.
func _fit_scene_box() -> void:
	if shop_bg != null and is_instance_valid(shop_bg):
		_apply_focus_zoom()
	if scene_box == null or not is_instance_valid(scene_box):
		return
	var vr := get_viewport_rect().size
	var k := minf(vr.x / 1280.0, vr.y / 720.0)
	scene_box.scale = Vector2(k, k)
	scene_box.position = (vr - Vector2(1280, 720) * k) / 2.0


func _place(ctrl: Control, r: Rect2) -> void:
	ctrl.position = r.position * (2.0 / 3.0)
	ctrl.size = r.size * (2.0 / 3.0)


func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	# the big painted scenes are not kept: they are several MB each and only one is on screen at a time
	if not path.begins_with("res://assets/scenes/"):
		_tex_cache[path] = t
	return t


## The shop room: composed from the layers in assets/shop/ (T-056); the old painted picture stays as the fallback.
func _shop_texture() -> Texture2D:
	var composed: Texture2D = ShopLayers.compose()
	return composed if composed != null else load("res://assets/scenes/shop_shelf.webp")


func _screen_morning() -> void:
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	var scene := _scene_box()
	stage.add_child(scene)
	if morning_room == "dock":
		_screen_dock(scene)
		return
	if morning_room == "works":
		_screen_works(scene)
		return
	if morning_room == "vault" or morning_room == "term":
		_screen_vaults(scene)
		return
	if morning_room == "ledger":
		_screen_notebook(scene)
		return
	var in_stock := morning_room == "stock"
	if in_stock:
		for o in STOCK_OBJECTS:
			_hotspot(scene, "", o[1], Loc.p(o[2], o[3]), _go_room.bind("dock" if o[0] == "supplier" else o[0]), o[0])
		_hotspot(scene, "", STOCK_DOOR, Loc.p("Loja", "Shop"), _go_room.bind("shop"), "door")
	else:
		_build_decor(scene, shelf_focus)
		_build_shelf(scene, shelf_focus)
		if shelf_focus:
			_stock_drawer(scene)
			var done_btn := _wood_button(Loc.p("Pronto", "Done"), _set_shelf_focus.bind(false), 260, 22)
			done_btn.position = Vector2(640.0 - 130.0, 720.0 - 66.0)
			scene.add_child(done_btn)
			var fill_btn := _button(Loc.p("Organizar", "Arrange"), Game.fill_shelf, false, 150)
			fill_btn.tooltip_text = Loc.p("Reparte o estoque pelas vagas, um pouco de cada produto", "Shares the stock among the slots, a little of each good")
			fill_btn.position = Vector2(640.0 - 130.0 - 170.0, 720.0 - 58.0)
			scene.add_child(fill_btn)
			var clear_btn := _button(Loc.p("Limpar", "Clear"), Game.clear_shelf, false, 150)
			clear_btn.tooltip_text = Loc.p("Tira tudo da estante (o estoque fica guardado)", "Takes everything off the shelf (the stock is kept)")
			clear_btn.position = Vector2(640.0 + 130.0 + 20.0, 720.0 - 58.0)
			clear_btn.disabled = Game.shelf_goods().is_empty()
			scene.add_child(clear_btn)
		else:
			_hotspot_shelf(scene)
			_hotspot(scene, "", SHOP_DOOR, Loc.p("Estoque", "Stock room"), _go_room.bind("stock"), "door_shop")
			var open_btn := _wood_button(Loc.p("Abrir a loja", "Open the shop"), Game.open_shop, 260, 22)
			open_btn.position = Vector2(640.0 - 130.0, 720.0 - 66.0)
			scene.add_child(open_btn)
			var decor_btn := _button(Loc.p("Decorar", "Decorate"), _open_morning_panel.bind("decor"), false, 150)
			decor_btn.name = "DecorButton"
			decor_btn.tooltip_text = Loc.p("Compre enfeites para a loja: cada um dá um pequeno bônus", "Buy decorations for the shop: each gives a small bonus")
			decor_btn.position = Vector2(640.0 + 130.0 + 20.0, 720.0 - 58.0)
			scene.add_child(decor_btn)
			if Chain.town_enabled():
				var town_btn := _button(Loc.p("Mutirão", "Town works"), _open_town, false, 150)
				town_btn.name = "TownButton"
				town_btn.tooltip_text = Loc.p("Uma obra que todos os jogadores financiam juntos", "One work that every player funds together")
				town_btn.position = Vector2(640.0 - 130.0 - 170.0, 720.0 - 58.0)
				scene.add_child(town_btn)
	# the omen of the day is in the day plaque's tooltip and at the supplier; how to play is the tutorial (menu), not text on the scene
	var how := _outlined(Label.new(), 14)
	how.name = "ShopHint"
	if in_stock:
		how.text = ""
	else:
		how.text = _shop_hint()
		if Game.shelf_goods().is_empty() and shelf_pick == "":
			how.add_theme_color_override("font_color", Color("ffd08a"))
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if morning_room == "shop" and not shelf_focus and not Game.shelf_goods().is_empty():
		how.free()   # a ready shelf speaks for itself: no card over the counter
	elif morning_room == "shop" and not shelf_focus:
		# outside the shelf view the guidance sits on a plank over the empty counter: readable, and clear of the lights
		var hp := _plank()
		hp.name = "ShopGuide"
		_place(hp, Rect2(360, 770, 1200, 10))
		hp.custom_minimum_size = Vector2(800, 0)
		var hv := _vbox(2)
		hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp.add_child(hv)
		var goal := _label(_shop_goal(), 17, Color("ffd9a0"))
		goal.name = "ShopGoal"
		goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hv.add_child(goal)
		var hl := _label(how.text, 15, CREAM)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hv.add_child(hl)
		scene.add_child(hp)
	else:
		if morning_room == "shop" and (shelf_focus or Game.decor_owned("lights")):   # the string lights hang where the hint usually sits
			_place(how, Rect2(420, 92, 1180, 40))
		else:
			_place(how, Rect2(400, 204, 1120, 70))
		scene.add_child(how)
	if morning_panel != "":
		_morning_modal(stage)


## A picture the player can click (an object or a door), with a name under it and a glow on hover.
## A picture the player can click (an object or a door), with a name under it and a glow on hover.
## For an object painted into the scene, `outline` names the outline sprites that follow its shape: a faint
## outline is always visible, a bold one with a soft glow shows on hover, and only the object's own pixels click.
func _hotspot(stage: Control, path: String, r: Rect2, label: String, cb: Callable, outline := "") -> void:
	var btn := TextureButton.new()
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_SCALE
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(cb)
	_place(btn, r)
	stage.add_child(btn)
	var cap := _outlined(Label.new(), 15)
	cap.text = label
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(cap, Rect2(r.position.x - 20, r.position.y + r.size.y + 2, r.size.x + 40, 24))
	if outline == "":
		btn.texture_normal = _tex(path)
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.mouse_entered.connect(func(): btn.modulate = Color(1.3, 1.22, 1.08))
		btn.mouse_exited.connect(func(): btn.modulate = Color.WHITE)
		stage.add_child(cap)
		return
	var base := "res://assets/objects/outline/%s_" % outline
	btn.texture_normal = _tex(base + "soft.png")
	btn.texture_hover = _tex(base + "bold.png")
	btn.texture_pressed = _tex(base + "bold.png")
	var mask_tex := _tex(base + "mask.png")
	if mask_tex != null:
		var bm := BitMap.new()
		bm.create_from_image_alpha(mask_tex.get_image())
		btn.texture_click_mask = bm
	cap.visible = false
	stage.add_child(cap)
	btn.mouse_entered.connect(func(): cap.visible = true)
	btn.mouse_exited.connect(func(): cap.visible = false)


## A bottom card with a character: portrait in a frame, name plate, one line of small talk. Returns the right-hand column,
## where the caller adds what the player can do. Used by the quay (sailor) and the village works (master builder).
func _npc_card(scene: Control, name: Dictionary, art: String, line: Dictionary, width: float = 860.0) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style())
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -width / 2.0
	card.offset_right = width / 2.0
	card.offset_top = -12
	card.offset_bottom = -12
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	scene.add_child(card)
	var row := _hbox(18)
	card.add_child(row)
	var left := _vbox(6)
	left.custom_minimum_size.x = 150
	row.add_child(left)
	var frame := _panel()
	frame.add_theme_stylebox_override("panel", _box(Color("2a1b12"), ACCENT, 8, 3, 3))
	var pic := TextureRect.new()
	pic.texture = _tex("res://assets/ui/%s_%s.png" % [art, line["mood"]])
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(140, 138)
	frame.add_child(pic)
	left.add_child(frame)
	var plate := _panel()
	plate.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 8, 2, 4))
	var nm := _label(Loc.s(name), 16, INK, false)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(nm)
	left.add_child(plate)
	var col := _vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var say := _label("\"" + Loc.p(line["pt"], line["en"]) + "\"", 17, Color("f4e4c4"))
	say.custom_minimum_size.y = 40
	col.add_child(say)
	return col


## The supplier: an old sailor on his boat at the quay. A card with his portrait, a line of small talk and the goods.
func _screen_dock(scene: Control) -> void:
	var col := _npc_card(scene, Content.SUPPLIER_NAME, "seller", Content.supplier_line(dock_kind, dock_n, int(Game.s["day"])))
	col.add_child(_supplier_panel(true))
	var foot := _hbox(8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(_wood_button(Loc.p("Voltar ao estoque", "Back to the stock room"), _leave_dock, 250, 18))
	col.add_child(foot)


## The village works: the master builder at the building sites; donations and the pot, with her comments.
func _screen_works(scene: Control) -> void:
	var col := _npc_card(scene, Content.BUILDER_NAME, "builder", Content.builder_line(dock_kind, dock_n, int(Game.s["day"])), 1140.0)
	if works_help:
		col.add_child(_works_help_panel())
	else:
		col.add_child(_works_dock_panel())
	var foot := _hbox(10)
	var help := _wood_button(Loc.p("? Ajuda", "? Help"), func(): works_help = true; _render(), 150, 18)
	help.name = "WorksHelp"
	help.visible = not works_help
	foot.add_child(help)
	foot.add_child(_spacer())
	foot.add_child(_wood_button(Loc.p("Voltar ao estoque", "Back to the stock room"), _leave_dock, 250, 18))
	col.add_child(foot)


func _works_set_mode(m: String) -> void:
	works_mode = m
	_render()


## The works as four calm rows: name and benefit, progress, two amounts. The rules sit behind the help button.
func _works_dock_panel() -> Control:
	var ink := Color("f4e4c4")
	var dim := Color("d3c19b")
	var v := _vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var modes := _hbox(12)
	var give := _wood_button(Loc.p("Doar", "Give"), _works_set_mode.bind("give"), 150, 20)
	give.name = "WorksModeGive"
	give.tooltip_text = Loc.p("As moedas vão para a obra e não voltam.", "The coins go to the work and do not come back.")
	var pot := _wood_button(Loc.p("Vaquinha", "Pot"), _works_set_mode.bind("pot"), 150, 20)
	pot.name = "WorksModePot"
	pot.tooltip_text = Loc.p("As moedas ficam trancadas até o dia %d e voltam com bônus se a obra ficar pronta.", "The coins stay locked until day %d and come back with a bonus if the work is finished.") % (Game.chapter() * Content.DAYS)
	if works_mode == "give":
		_light_button(give)
	else:
		_light_button(pot)
	modes.add_child(give)
	modes.add_child(pot)
	v.add_child(modes)
	for id in Content.WORK_ORDER:
		var w: Dictionary = Content.WORKS[id]
		var done := Game.work_built(id)
		var row := _hbox(16)
		row.name = "WorkRow_" + id
		row.custom_minimum_size.y = 50
		var nv := _vbox(2)
		nv.custom_minimum_size.x = 300
		nv.add_child(_label(Loc.s(w["name"]), 21, ink, false))
		nv.add_child(_label(Loc.s(w["effect"]), 15, dim, false))
		row.add_child(nv)
		var bar := ProgressBar.new()
		bar.max_value = w["cost"]
		bar.value = Game.work_progress(id)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(200, 20)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", _box(Color("1b1410"), Color("7a5a38"), 6, 2, 0))
		bar.add_theme_stylebox_override("fill", _box(Color("ffd27a"), Color.TRANSPARENT, 6, 0, 0))
		row.add_child(bar)
		var cnt := _label(Loc.p("Pronta", "Built") if done else "%d/%d" % [Game.work_progress(id), w["cost"]], 18, Color("ffd27a") if done else ink, false)
		cnt.custom_minimum_size.x = 70
		cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cnt)
		row.add_child(_spacer())
		if not done:
			for a in [5, 10]:
				var b := _wood_button("+%d" % a, (_works_donate if works_mode == "give" else _works_pot).bind(id, a), 100, 20)
				b.name = "Work_%s_%d" % [id, a]
				b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				b.disabled = Game.s["cash"] < a or (works_mode == "pot" and Game.pot_room(id) < a)
				row.add_child(b)
		v.add_child(row)
	if works_mode == "pot":
		for i in Game.s["pots"].size():
			var po: Dictionary = Game.s["pots"][i]
			var r := _hbox(12)
			r.add_child(_label(Loc.p("%d moedas em %s, desde o dia %d", "%d coins in %s, since day %d") % [po["amount"], Loc.s(Content.WORKS[po["work"]]["name"]), po["day"]], 16, ink, false))
			var lv := _wood_button(Loc.p("Sair (−%s%%)", "Leave (−%s%%)") % _fmt(Game.pot_exit_fee() * 100.0), _pot_out.bind(i), 170, 16)
			lv.name = "PotLeave%d" % i
			r.add_child(lv)
			v.add_child(r)
	return v


## The full rules, shown only when asked for.
func _works_help_panel() -> Control:
	var v := _vbox(8)
	v.name = "WorksHelpPanel"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_label(Loc.p("Como funciona", "How it works"), 22, Color("ffd9a0"), false))
	var lines := [
		Loc.p("Cada obra precisa de moedas para ficar pronta. A barra mostra quanto já tem.", "Each work needs coins to be finished. The bar shows how many it has."),
		Loc.p("Doar: as moedas vão para a obra e não voltam.", "Give: the coins go to the work and do not come back."),
		Loc.p("Vaquinha: as moedas ficam trancadas até o dia %d e contam para a obra. Obra pronta: elas voltam com +%s%% por dia trancado (um bônus do jogo, não um investimento real). Obra não pronta: voltam só as suas. Sair antes custa %s%%.", "Pot: the coins stay locked until day %d and count toward the work. Work done: they come back with +%s%% per locked day (a game bonus, not a real investment). Work not done: only yours come back. Leaving early costs %s%%.") % [Game.chapter() * Content.DAYS, _fmt(Game.pot_dividend() * 100.0), _fmt(Game.pot_exit_fee() * 100.0)],
		Loc.p("Cada pessoa pode trancar até metade do custo de uma obra. O resto depende dos moradores.", "Each person may lock up to half of a work's cost. The rest depends on the villagers."),
		Loc.p("Os moradores simulados somam %d moedas por dia às obras.", "Simulated villagers add %d coins a day to the works.") % Content.VILLAGER_DAILY,
	]
	for l in lines:
		v.add_child(_label("• " + l, 16, Color("f4e4c4")))
	var ok := _wood_button(Loc.p("Entendi", "Got it"), func(): works_help = false; _render(), 160, 20)
	ok.name = "WorksHelpClose"
	ok.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(ok)
	return v


## The vault keeper: both vault rooms share his card; the player sees what he can do and the keeper comments.
func _screen_vaults(scene: Control) -> void:
	var col := _npc_card(scene, Content.KEEPER_NAME, "keeper", Content.keeper_line(dock_kind, dock_n, int(Game.s["day"])), 940.0)
	if keeper_help:
		col.add_child(_keeper_help_panel())
	else:
		col.add_child(_vault_dock_panel() if morning_room == "vault" else _term_dock_panel())
	var foot := _hbox(10)
	var help := _wood_button(Loc.p("? Ajuda", "? Help"), func(): keeper_help = true; _render(), 150, 18)
	help.name = "KeeperHelp"
	help.visible = not keeper_help
	foot.add_child(help)
	foot.add_child(_spacer())
	foot.add_child(_wood_button(Loc.p("Voltar ao estoque", "Back to the stock room"), _leave_dock, 250, 18))
	col.add_child(foot)


## A headline (what is in the vault), the actions, and the chart only when there is something to draw.
func _vault_dock_panel() -> Control:
	var v := _vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _vbox(2)
	var bal := _label(Loc.p("Guardado: %s moedas", "Saved: %s coins") % _fmt(Game.s["vault"]), 22, Color("ffd9a0"), false)
	bal.name = "VaultBalance"
	head.add_child(bal)
	head.add_child(_label(_vault_fact(), 16, Color("d3c19b"), false))
	v.add_child(head)
	var row := _hbox(12)
	for a in [10, 25]:
		var b := _wood_button(Loc.p("Guardar %d", "Save %d") % a, _keeper_act.bind("save", Game.vault_deposit.bind(a)), 170, 20)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	var w := _wood_button(Loc.p("Tirar tudo", "Take all"), _keeper_act.bind("take", func() -> bool: return Game.vault_withdraw(Game.vault_whole())), 170, 20)
	w.disabled = Game.vault_whole() <= 0
	row.add_child(w)
	v.add_child(row)
	if Game.s["vault_hist"].size() >= 2:
		var cp := _panel()
		cp.add_theme_stylebox_override("panel", _box(Color("fbe9c6", 0.95), ACCENT, 8, 2, 4))
		var ch := VaultChart.new()
		ch.custom_minimum_size.y = 100
		cp.add_child(ch)
		v.add_child(cp)
	return v


func _term_dock_panel() -> Control:
	var ink := Color("f4e4c4")
	var v := _vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _vbox(2)
	var ttl := _label(Loc.p("Cofre a prazo", "Term vault"), 22, Color("ffd9a0"), false)
	ttl.name = "TermTitle"
	head.add_child(ttl)
	head.add_child(_label(_term_fact(), 16, Color("d3c19b"), false))
	v.add_child(head)
	var row := _hbox(12)
	for a in [10, 25]:
		var b := _wood_button(Loc.p("Trancar %d", "Lock %d") % a, _keeper_act.bind("lock", Game.term_deposit.bind(a)), 170, 20)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	v.add_child(row)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 96
	var list := _vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in Game.s["terms"].size():
		var tm: Dictionary = Game.s["terms"][i]
		var r := _hbox(12)
		r.add_child(_label(Loc.p("%d moedas · dia %d de %d · vale %s", "%d coins · day %d of %d · worth %s") % [tm["principal"], tm["age"] + 1, Content.TERM_DAYS, _fmt(tm["value"])] + _term_early_fact(i), 17, ink, false))
		var lv := _wood_button(Loc.p("Sair antes", "Leave early"), _keeper_act.bind("early", Game.term_withdraw.bind(i)), 170, 18)
		lv.name = "TermLeave%d" % i
		r.add_child(lv)
		list.add_child(r)
	sc.add_child(list)
	v.add_child(sc)
	return v


## T-061: the figures a money screen shows before the choice, from the same functions the game applies.
func _vault_fact() -> String:
	var pv: Dictionary = Game.preview_vault(25, Content.TERM_DAYS)
	return Loc.p("Rende %s%% ao dia, sem multa. 25 moedas viram %s em %d dias.", "Earns %s%% a day, no penalty. 25 coins become %s in %d days.") % [_fmt(Game.vault_rate() * 100.0), _fmt(pv["value"]), Content.TERM_DAYS]


func _term_fact() -> String:
	var pt: Dictionary = Game.preview_term(25)
	return Loc.p("%d dias, rende %s%% ao dia. 25 moedas pagam %d no fim (+%d).", "%d days, earns %s%% a day. 25 coins pay %d at the end (+%d).") % [Content.TERM_DAYS, _fmt(Game.term_rate() * 100.0), pt["payout"], pt["gain"]]


## What leaving term vault `i` early gives back and gives up, as a short tail for its row.
func _term_early_fact(i: int) -> String:
	var pe: Dictionary = Game.preview_term_early(i)
	return Loc.p(" · sair antes: volta %d, rendimento %d", " · leave early: %d back, %d yield given up") % [pe["back"], pe["forfeited"]]


func _pot_fact() -> String:
	var pp: Dictionary = Game.preview_pot("quay", 10)
	return Loc.p("Com 10 moedas: se a obra sair, +%d de bônus; sair antes devolve %d.", "With 10 coins: if the work is built, +%d bonus; leaving early returns %d.") % [pp["bonus"], pp["back"]]


func _keeper_help_panel() -> Control:
	var v := _vbox(10)
	v.name = "KeeperHelpPanel"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lines: Array
	if morning_room == "vault":
		v.add_child(_label(Loc.p("Cofre da vila", "Village vault"), 22, Color("ffd9a0"), false))
		lines = [
			Loc.p("Guarde moedas e elas rendem 2% ao dia, sem multa. Você tira quando quiser.", "Save coins and they earn 2% a day, with no penalty. Take them out whenever you like."),
			Loc.p("O rendimento de hoje também rende amanhã (juros compostos). Aqui o tempo está comprimido; na vida real as taxas são bem menores.", "Today's yield earns again tomorrow (compound interest). Time is compressed here; in real life the rates are much lower."),
			Loc.p("O gráfico compara o cofre com o mesmo dinheiro parado.", "The chart compares the vault with the same money left idle."),
		]
	else:
		v.add_child(_label(Loc.p("Cofre a prazo", "Term vault"), 22, Color("ffd9a0"), false))
		lines = [
			Loc.p("Você tranca moedas por %d dias e elas rendem %s%% ao dia, mais que no cofre da vila.", "You lock coins for %d days and they earn %s%% a day, more than in the village vault.") % [Content.TERM_DAYS, _fmt(Content.TERM_RATE * 100.0)],
			Loc.p("Sair antes devolve só o que você pôs. O rendimento vai para as obras da vila.", "Leaving early returns only what you put in. The yield goes to the village works."),
			Loc.p("Só tranque o que você não vai precisar nesses dias.", "Only lock what you will not need in those days."),
		]
	for l in lines:
		v.add_child(_label("• " + l, 16, Color("f4e4c4")))
	var ok := _wood_button(Loc.p("Entendi", "Got it"), func(): keeper_help = false; _render(), 160, 20)
	ok.name = "KeeperHelpClose"
	ok.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(ok)
	return v


## Runs a vault action, then lets the keeper comment on it.
func _keeper_act(kind: String, act: Callable) -> void:
	if act.call():
		dock_kind = kind
		dock_n += 1
	_render()


## The notebook: an open book on a desk; the entries are written on its two pages.
## The ruled lines of assets/scenes/notebook_desk.webp: one every 34 px (1920x1080 design space) from y = 200.
const NOTE_PITCH := 34.0 * 2.0 / 3.0
const NOTE_FIRST_LINE := 234.0 * 2.0 / 3.0
const NOTE_INK := Color("2b2a4a")
const NOTE_INK_HEAD := Color("7a2a1c")


## Handwriting for the notebook when the font file is there; the reading font otherwise.
func _hand_font() -> Font:
	if not _fonts.has("hand"):
		var path := "res://assets/fonts/Handwriting.ttf"
		_fonts["hand"] = load(path) if ResourceLoader.exists(path) else _body_font_fallback()
	return _fonts["hand"]


func _body_font_fallback() -> Font:
	return ThemeDB.fallback_font


## One page of the notebook: a single rich text whose line height equals the ruling, so every line of writing sits on a line.
func _note_page(name_: String, rect: Rect2, bbcode: String) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = name_
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var font := _hand_font()
	var fs := 23 if ResourceLoader.exists("res://assets/fonts/Handwriting.ttf") else 19   # Caveat draws small
	var rt := RichTextLabel.new()
	rt.name = name_ + "Text"
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_override("normal_font", font)
	rt.add_theme_font_size_override("normal_font_size", fs)
	rt.add_theme_color_override("default_color", NOTE_INK)
	rt.add_theme_constant_override("line_separation", int(round(NOTE_PITCH - font.get_height(fs))))
	rt.text = bbcode
	var ascent := font.get_ascent(fs)
	# the first baseline rests on the second ruled line; the page starts a little above the ruling
	var top := NOTE_FIRST_LINE - rect.position.y * 2.0 / 3.0 - ascent + 1.0
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", int(round(top)))
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(rt)
	sc.add_child(pad)
	_place(sc, rect)
	return sc


func _screen_notebook(scene: Control) -> void:
	var entries: Array = Game.s["notebook"]
	var head := "#%s" % NOTE_INK_HEAD.to_html(false)
	var pages := ["", ""]
	pages[0] = "[color=%s]%s[/color]\n%s" % [head, Loc.p("Caderno do Farol", "Lighthouse Notebook"), Loc.p("O que vi e vivi na loja, longe das moedas.", "What I saw and lived in the shop, apart from the coins.")]
	var idx := 0
	for n in entries:
		var entry: Dictionary = Game._notebook_def(n["id"])
		var k := idx % 2
		idx += 1
		var chunk := "[color=%s]%s[/color]" % [head, (Loc.p("Dia %d: ", "Day %d: ") % int(n["day"]) + Loc.s(entry["title"])).replace("[", "(")]
		for line in Game.notebook_lines(n):
			chunk += "\n" + str(line).replace("[", "(")
		pages[k] += ("\n\n" if pages[k] != "" else "") + chunk
	if entries.is_empty():
		pages[0] += "\n\n" + Loc.p("Ainda em branco. As primeiras linhas aparecem depois do primeiro dia.", "Still blank. The first lines appear after the first day.")
	scene.add_child(_note_page("NotebookLeft", Rect2(410, 190, 490, 750), pages[0]))
	scene.add_child(_note_page("NotebookRight", Rect2(1062, 190, 450, 750), pages[1]))
	var back := _wood_button(Loc.p("Voltar ao estoque", "Back to the stock room"), _leave_dock, 250, 18)
	back.position = Vector2(640.0 - 125.0, 720.0 - 76.0)
	scene.add_child(back)


func _works_donate(id: String, a: int) -> void:
	if Game.donate(id, mini(a, Content.WORKS[id]["cost"] - Game.work_progress(id))):
		dock_n += 1
		dock_kind = "built" if Game.work_built(id) else "donate"
		var all := true
		for w in Content.WORK_ORDER:
			all = all and Game.work_built(w)
		if all:
			dock_kind = "done"
		elif Game.s["cash"] < 5 and dock_kind == "donate":
			dock_kind = "broke"
	_render()


func _works_pot(id: String, a: int) -> void:
	if Game.pot_contribute(id, mini(a, Game.pot_room(id))):
		dock_n += 1
		dock_kind = "pot"
	_render()


func _buy_from_sailor(g: String, n: int) -> void:
	var scarce: bool = g == Game.scarce_good()
	if Game.buy(g, n):
		dock_n += 1
		dock_kind = "buy_scarce" if scarce else "buy"
		var cheapest := 1000000.0
		var any_left := false
		for k in Game.goods_open():
			if Game.supplier_left(k) > 0:
				any_left = true
				cheapest = minf(cheapest, Game.supplier_cost(k, 1))
		if not any_left:
			dock_kind = "empty"
		elif cheapest > Game.s["cash"]:
			dock_kind = "broke"
	_render()


func _leave_dock() -> void:
	dock_kind = "bye"
	dock_n += 1
	_go_room("stock")


func _go_room(room: String) -> void:
	if room != "stock" and room != "shop":
		dock_kind = "greet"
		dock_n = 0
	morning_room = room
	works_help = false
	morning_panel = ""
	shelf_pick = ""
	shelf_sel = -1
	shelf_focus = false
	_render()


func _set_shelf_focus(on: bool) -> void:
	shelf_focus = on
	if on:
		tips_seen["focus"] = true
	shelf_pick = ""
	shelf_sel = -1
	_render()


## The goal of the morning in one line, with the two numbers that decide it: what is on show and what is in the back.
func _shop_goal() -> String:
	var stock := 0
	for g in Game.stock_goods():
		stock += int(Game.s["stock"][g])
	var on_show := Game.shelf_goods().size()
	var state := Loc.p("Arrume a estante, depois abra a loja", "Arrange the shelf, then open the shop")
	if on_show > 0:
		state = Loc.p("Estante pronta: abra a loja quando quiser", "Shelf ready: open the shop when you like")
	return Loc.p("%s  ·  À venda: %d tipos  ·  No estoque: %d", "%s  ·  On sale: %d kinds  ·  In stock: %d") % [state, on_show, stock]


## One short line about what to do now in the shop, by state (flavor and help only).
func _shop_hint() -> String:
	if not shelf_focus:
		if Game.shelf_goods().is_empty():
			return Loc.p("A estante está vazia: sem produtos à vista, ninguém compra. Clique na estante para arrumá-la.",
				"The shelf is empty: with nothing on show nobody buys. Click the shelf to arrange it.")
		if not tips_seen.has("focus"):
			return Loc.p("Clique na estante para arrumá-la. Só o que está nela é vendido. Falta algo? A porta leva ao estoque.",
				"Click the shelf to arrange it. Only what is on it is sold. Need something? The door leads to the stock room.")
		return Loc.p("Clique na estante para arrumá-la.", "Click the shelf to arrange it.")
	if shelf_pick != "":
		return Loc.p("Agora clique numa vaga da estante para pôr %s. Esc desfaz a escolha.", "Now click a shelf slot to put %s there. Esc cancels the choice.") % Content.good_name(shelf_pick, 2).to_lower()
	# each how-to line shows until the player has done that thing once, then gives way to the next
	if not tips_seen.has("drop"):
		return Loc.p("Arraste um produto para uma vaga (cabem 5 de cada).", "Drag a good to a slot (it holds 5 of a kind).")
	if not tips_seen.has("slot") and not Game.shelf_goods().is_empty():
		return Loc.p("Clique numa vaga para ajustar o preço e a quantidade.", "Click a slot to adjust its price and amount.")
	return Loc.p("Esc sai da estante.", "Esc leaves the shelf.")


## The whole shelf as one clickable object (a soft outline, a name on hover) that zooms in on it.
func _hotspot_shelf(scene: Control) -> void:
	var u := SHELF_RECTS[0].merge(SHELF_RECTS[5]).grow(14.0)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	var calm := _box(Color(1, 0.85, 0.5, 0.0), Color("ffd9a0", 0.35), 10, 2, 0)
	var hot := _box(Color(1, 0.85, 0.5, 0.12), Color("ffd9a0"), 10, 3, 0)
	for st in ["normal", "pressed", "focus"]:
		btn.add_theme_stylebox_override(st, calm)
	btn.add_theme_stylebox_override("hover", hot)
	btn.tooltip_text = Loc.p("Arrumar a estante", "Arrange the shelf")
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(_set_shelf_focus.bind(true))
	_place(btn, u)
	scene.add_child(btn)
	var cap := _outlined(Label.new(), 15)
	cap.text = Loc.p("Arrumar a estante", "Arrange the shelf")
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.visible = false
	_place(cap, Rect2(u.position.x, u.end.y + 4.0, u.size.x, 24.0))
	scene.add_child(cap)
	btn.mouse_entered.connect(func(): cap.visible = true)
	btn.mouse_exited.connect(func(): cap.visible = false)


## Zoom on the shelf: the shelf's rect in the design space and where its centre goes (in the 1280x720 box).
const FOCUS_K := 1.6
const FOCUS_TO := Vector2(640.0, 268.0)


func _shelf_center_box() -> Vector2:
	return SHELF_RECTS[0].merge(SHELF_RECTS[5]).get_center() * (2.0 / 3.0)


## A design-space rect as it is drawn when the shop is zoomed on the shelf (unchanged otherwise).
func _fx(r: Rect2, focus: bool) -> Rect2:
	if not focus:
		return r
	var pos := (FOCUS_TO + FOCUS_K * (r.position * (2.0 / 3.0) - _shelf_center_box())) * 1.5
	return Rect2(pos, r.size * FOCUS_K)


## Scales the shop picture around the point that keeps the shelf's centre where `FOCUS_TO` says; resets it otherwise.
func _apply_focus_zoom() -> void:
	var on: bool = shelf_focus and Game.s["phase"] == "morning" and morning_room == "shop"
	if not on:
		shop_bg.scale = Vector2.ONE
		return
	var vr := get_viewport_rect().size
	var kf := minf(vr.x / 1280.0, vr.y / 720.0)
	var origin := (vr - Vector2(1280, 720) * kf) / 2.0
	var pb := (FOCUS_TO - FOCUS_K * _shelf_center_box()) / (1.0 - FOCUS_K)
	shop_bg.pivot_offset = origin + pb * kf
	shop_bg.scale = Vector2(FOCUS_K, FOCUS_K)


## The little sprite that follows the mouse while a good is dragged.
func _drag_ghost(g: String) -> Control:
	var holder := Control.new()
	var tr := TextureRect.new()
	tr.texture = load("res://assets/goods/%s.png" % g)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size = Vector2(78, 78)
	tr.position = Vector2(-39, -39)
	tr.modulate = Color(1, 1, 1, 0.9)
	holder.add_child(tr)
	return holder


## A good dropped on a slot: from the counter (fills the slot, up to five) or from another slot (moves, merges or swaps).
func _drop_on_slot(i: int, data: Dictionary) -> void:
	shelf_pick = ""
	var ok := false
	if data.has("from"):
		ok = Game.move_on_shelf(int(data["from"]), i)
	elif data.has("good"):
		ok = Game.place_on_shelf(i, String(data["good"]))
	if ok:
		tips_seen["drop"] = true
		tips_seen["slot"] = true   # the slot's panel opens by itself after a drop
	shelf_sel = i if ok else -1
	_render()


## Where each unit of a pile sits in its slot: x as a share of the slot width, and the row (0 front, 1 behind).
const PILE := [
	[], [[0.5, 0]], [[0.3, 0], [0.7, 0]], [[0.2, 0], [0.5, 0], [0.8, 0]],
	[[0.2, 0], [0.5, 0], [0.8, 0], [0.5, 1]], [[0.2, 0], [0.5, 0], [0.8, 0], [0.35, 1], [0.65, 1]],
]


## The goods on the shelf as piles of up to five, with a shadow, a price plaque and the amount; and in focus one
## button per slot on top (clicks, drops, drags to move or swap, a right click to take the pile off).
func _build_shelf(stage: Control, focus := false) -> void:
	if shelf_sel >= 0 and (shelf_sel >= Content.SHELF_SLOTS or Game.slot_good(shelf_sel) == ""):
		shelf_sel = -1
	var zk := FOCUS_K if focus else 1.0
	for i in Content.SHELF_SLOTS:
		var g: String = Game.slot_good(i)
		var n: int = Game.slot_qty(i)
		var r: Rect2 = _fx(SHELF_RECTS[i], focus)
		if g != "":
			_pile(stage, g, n, r, zk)
		if not focus:
			if g != "":
				_price_plaque(stage, g, n, r, zk)
			continue
		var slot := Button.new()
		slot.name = "Slot_%d" % i
		slot.focus_mode = Control.FOCUS_NONE
		var lit := shelf_pick != ""
		var calm := _box(Color(1, 0.85, 0.5, 0.10 if lit else 0.0), Color("ffd9a0", 0.55) if lit else Color.TRANSPARENT, 6, 2 if lit else 0, 0)
		if i == shelf_sel:
			calm = _box(Color(1, 0.85, 0.5, 0.10), Color("ffd24a"), 6, 4, 0)
		var hot := _box(Color(1, 0.85, 0.5, 0.22), Color("ffd9a0"), 6, 2, 0)
		for st in ["normal", "pressed", "focus"]:
			slot.add_theme_stylebox_override(st, calm)
		slot.add_theme_stylebox_override("hover", hot)
		if shelf_pick != "":
			slot.tooltip_text = Loc.p("Pôr o produto escolhido aqui", "Put the chosen good here")
		elif g != "":
			slot.tooltip_text = Loc.p("Clique para ajustar preço e quantidade (ou arraste para outra vaga)", "Click to adjust price and amount (or drag to another slot)")
		else:
			slot.tooltip_text = Loc.p("Vaga livre: arraste um produto até aqui", "Free slot: drag a good here")
		slot.pressed.connect(_slot_pressed.bind(i))
		# a hand over a slot you can click, "can drop" while a good is being carried
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				if shelf_sel == i:
					shelf_sel = -1
				Game.take_from_shelf(i))
		slot.set_drag_forwarding(
			func(_pos: Vector2) -> Variant:
				var cur: String = Game.slot_good(i)
				if cur == "":
					return null
				slot.set_drag_preview(_drag_ghost(cur))
				return {"from": i, "good": cur},
			func(_pos: Vector2, data: Variant) -> bool:
				return data is Dictionary and (data.has("from") or data.has("good")),
			func(_pos: Vector2, data: Variant) -> void:
				_drop_on_slot(i, data))
		_place(slot, r)
		stage.add_child(slot)
		if g == "" and shelf_pick != "":
			# a faint preview of the chosen good in each free slot while one is picked
			var ghost := Control.new()
			ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ghost.modulate = Color(1, 1, 1, 0.0)
			stage.add_child(ghost)
			_pile(ghost, shelf_pick, mini(Content.SHELF_CAP, int(Game.s["stock"][shelf_pick]) - Game.shelf_count(shelf_pick)), r, zk)
			slot.mouse_entered.connect(func(): ghost.modulate.a = 0.42)
			slot.mouse_exited.connect(func(): ghost.modulate.a = 0.0)
		if g != "":
			_price_plaque(stage, g, n, r, zk)
	if focus and shelf_sel >= 0:
		_slot_panel(stage, shelf_sel)


## `n` units of a good drawn as a small pile in the slot rect `r` (design space), with one shadow under it.
func _pile(stage: Control, g: String, n: int, r: Rect2, zk: float) -> void:
	if n <= 0:
		return
	var tex: Texture2D = load("res://assets/goods/%s.png" % g)
	var layout: Array = PILE[clampi(n, 1, Content.SHELF_CAP)]
	var two_rows: bool = n >= 4
	var wshare: float = [0.62, 0.44, 0.34, 0.34, 0.34][clampi(n, 1, 5) - 1]
	var sc := minf(wshare * r.size.x / tex.get_width(), (0.46 if two_rows else 0.62) * r.size.y / tex.get_height())
	var sz := Vector2(tex.get_width(), tex.get_height()) * sc
	var base_y := r.end.y + 2.0
	var first_x := r.position.x + r.size.x * float(layout[0][0]) - sz.x / 2.0
	var last_x := r.position.x + r.size.x * float(layout[layout.size() - 1 if n < 4 else 2][0]) + sz.x / 2.0
	var shadow := Panel.new()
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.28), Color.TRANSPARENT, 40, 0, 0))
	_place(shadow, Rect2(first_x, base_y - 9.0 * zk, last_x - first_x, 12.0 * zk))
	stage.add_child(shadow)
	for row in [1, 0]:   # the back row first, so the front row covers it
		for k in layout.size():
			if int(layout[k][1]) != row:
				continue
			var item := TextureRect.new()
			item.texture = tex
			item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			item.stretch_mode = TextureRect.STRETCH_SCALE
			item.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var jx: float = [-3.0, 2.0, -1.0, 3.0, -2.0][k % 5] * zk
			_place(item, Rect2(r.position.x + r.size.x * float(layout[k][0]) - sz.x / 2.0 + jx, base_y - sz.y - (sz.y * 0.42 if row == 1 else 0.0), sz.x, sz.y))
			stage.add_child(item)


## The wooden price plaque hanging at the front of a slot, with the price and the amount on the shelf.
func _price_plaque(stage: Control, g: String, n: int, r: Rect2, zk: float) -> void:
	var z := 1.0 if zk <= 1.0 else 1.3
	var w := 132.0 * z
	var h := w * 187.0 / 256.0
	var sign := TextureRect.new()
	sign.texture = load("res://assets/ui/plate_price.png")
	sign.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sign.stretch_mode = TextureRect.STRETCH_SCALE
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := r.end.y - h * 0.1
	_place(sign, Rect2(r.position.x + (r.size.x - w) / 2.0, top, w, h))
	stage.add_child(sign)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_icon("coin", 14.0 * z))
	var pl := _hud_label(int(15 * z), Color("fff3d6"))
	pl.text = str(Game.get_ask(g))
	hb.add_child(pl)
	var qn := _hud_label(int(12 * z), Color("f0dcae"))
	qn.text = "×%d" % n
	hb.add_child(qn)
	_place(hb, Rect2(r.position.x + (r.size.x - w) / 2.0, top + h * 0.40, w, h * 0.48))
	stage.add_child(hb)


## The panel on the right of the shelf for the selected slot: the amount, the price and the profit.
func _slot_panel(stage: Control, i: int) -> void:
	var g: String = Game.slot_good(i)
	if g == "":
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _plate("plate_card", 24, 32, 26))
	var v := _vbox(6)
	panel.add_child(v)
	var head := _hbox(8)
	var ic := TextureRect.new()
	ic.texture = load("res://assets/goods/%s.png" % g)
	ic.custom_minimum_size = Vector2(40, 40)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	var nm := _hud_label(18)
	nm.text = _cap(Content.good_name(g, 2))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(nm)
	var close := _button("×", func(): shelf_sel = -1; _render(), false, 0)
	close.custom_minimum_size = Vector2(32, 30)
	close.tooltip_text = Loc.p("Fechar (Esc)", "Close (Esc)")
	head.add_child(close)
	v.add_child(head)
	var n: int = Game.slot_qty(i)
	var free: int = int(Game.s["stock"][g]) - Game.shelf_count(g)
	v.add_child(_stepper_row(Loc.p("Na vaga", "In the slot"), "×%d" % n,
		func(): Game.take_from_shelf(i, 1), n <= 1 and false,
		func(): Game.place_on_shelf(i, g, 1), n >= Content.SHELF_CAP or free <= 0))
	var ask := Game.get_ask(g)
	var fl := Game.price_floor(g)
	var ceil_p := Game.price_ceiling(g)
	v.add_child(_stepper_row(Loc.p("Preço", "Price"), str(ask), _change_ask.bind(g, -1), ask <= fl, _change_ask.bind(g, 1), ask >= ceil_p))
	var cost: float = Game.avg_cost(g) if Game.s["stock"][g] > 0 else float(Content.BUY_PRICE[g])
	var margin := float(ask) - cost
	var col := Color("9fd89a") if margin > 0.0 else Color("f0a08c")
	var l1 := _hud_label(17, col, false)
	l1.text = Loc.p("Lucro por unidade: %s", "Profit per unit: %s") % (("+" if margin > 0.0 else "") + _fmt(margin))
	v.add_child(l1)
	var l2 := _hud_label(15, col, false)
	l2.text = Loc.p("Esta vaga: %s", "This slot: %s") % (("+" if margin > 0.0 else "") + _fmt(margin * n))
	v.add_child(l2)
	# the cost, market and floor are the detail: they show on hover (layered information), not on the panel
	panel.tooltip_text = Loc.p("Custo médio %s\nMercado %d\nPiso (o menor preço permitido) %d", "Average cost %s\nMarket %d\nFloor (the lowest price allowed) %d") % [_fmt(cost), Game.market_price(g), fl]
	v.add_child(_button(Loc.p("Tirar tudo da vaga", "Take it all off"), func(): shelf_sel = -1; Game.take_from_shelf(i), false, 0))
	_place(panel, Rect2(1520, 150, 380, 400))
	stage.add_child(panel)


## "Label  [-] value [+]" in the slot panel.
func _stepper_row(label: String, value: String, minus_cb: Callable, minus_off: bool, plus_cb: Callable, plus_off: bool) -> HBoxContainer:
	var row := _hbox(6)
	var l := _hud_label(16, Color("e8c98d"))
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var m := _button("−", minus_cb, false, 0)
	m.custom_minimum_size = Vector2(34, 30)
	m.disabled = minus_off
	row.add_child(m)
	var val := _hud_label(18)
	val.text = value
	val.custom_minimum_size.x = 44
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(val)
	var pl := _button("+", plus_cb, false, 0)
	pl.custom_minimum_size = Vector2(34, 30)
	pl.disabled = plus_off
	row.add_child(pl)
	return row


## The stock as a drawer on the left: a big picture of each good with its name and how many are free to put on the shelf.
## What is in stock, what is on the shelf and the cost are in the tooltip.
func _stock_drawer(scene: Control) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _plate("plate_card", 24, 22, 30))
	var col := _vbox(6)
	frame.add_child(col)
	var title := _hud_label(15, Color("e8c98d"))
	title.text = Loc.p("Estoque", "Stock")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	for g in Game.stock_goods():
		col.add_child(_drawer_item(g))
	_place(frame, Rect2(21, 105, 372, 10))
	scene.add_child(frame)


## One good in the drawer. Dragging it (or clicking it, then a slot) puts it on the shelf; dropping a shelf pile on it takes the pile off.
func _drawer_item(g: String) -> PanelContainer:
	var stock: int = int(Game.s["stock"].get(g, 0))
	var on_shelf: int = Game.shelf_count(g)
	var free: int = stock - on_shelf
	var picked: bool = shelf_pick == g
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_DRAG if free > 0 else Control.CURSOR_ARROW
	var idle := _box(Color(1, 0.85, 0.5, 0.0), Color.TRANSPARENT, 10, 0, 4)
	var hot := _box(Color(1, 0.85, 0.5, 0.14), Color("ffd9a0", 0.6), 10, 2, 4)
	var sel := _box(Color(1, 0.85, 0.5, 0.2), Color("ffd24a"), 10, 3, 4)
	p.add_theme_stylebox_override("panel", sel if picked else idle)
	if not picked:
		p.mouse_entered.connect(func(): p.add_theme_stylebox_override("panel", hot))
		p.mouse_exited.connect(func(): p.add_theme_stylebox_override("panel", idle))
	var cost: float = Game.avg_cost(g) if stock > 0 else float(Content.BUY_PRICE[g])
	var tip := Loc.p("Clique ou arraste para uma vaga da estante", "Click or drag to a shelf slot") if free > 0 else Loc.p("Sem unidades livres: compre no fornecedor", "No free units: buy at the supplier")
	p.tooltip_text = tip + "\n" + Loc.p("Estoque %d · na estante %d\nCusto médio %s · mercado %d", "Stock %d · on the shelf %d\nAverage cost %s · market %d") % [stock, on_shelf, _fmt(cost), Game.market_price(g)]
	if free <= 0:
		p.modulate = Color(1, 1, 1, 0.6)
	p.name = "Drawer_" + g
	# a click picks the good when the button is let go: picking on the press would redraw the screen and
	# destroy this control before a drag could start
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_pick_good(g))
	p.set_drag_forwarding(
		func(_pos: Vector2) -> Variant:
			if int(Game.s["stock"][g]) - Game.shelf_count(g) <= 0:
				return null
			p.set_drag_preview(_drag_ghost(g))
			return {"good": g},
		func(_pos: Vector2, data: Variant) -> bool:
			return data is Dictionary and data.has("from"),
		func(_pos: Vector2, data: Variant) -> void:
			Game.take_from_shelf(int(data["from"])))
	var h := _hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/goods/%s.png" % g)
	tr.custom_minimum_size = Vector2(76, 76)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tr)
	var v := _vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var nm := _hud_label(16)
	nm.text = _cap(Content.good_name(g, 2))
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(nm)
	var q := _hud_label(28, Color("ffd24a") if free > 0 else Color("a89878"))
	q.text = "×%d" % free
	v.add_child(q)
	return p


func _pick_good(g: String) -> void:
	shelf_sel = -1
	if int(Game.s["stock"][g]) - Game.shelf_count(g) <= 0:
		shelf_pick = ""
	else:
		shelf_pick = "" if shelf_pick == g else g
	_render()


## A click on a slot: with a good picked it fills the slot (up to five); otherwise it opens or closes the
## price and amount panel of that slot.
func _slot_pressed(i: int) -> void:
	if shelf_pick != "":
		var g := shelf_pick
		var ok := Game.place_on_shelf(i, g)
		if int(Game.s["stock"][g]) - Game.shelf_count(g) <= 0 or not ok:
			shelf_pick = ""
		if ok:
			tips_seen["drop"] = true
			tips_seen["slot"] = true
		shelf_sel = i if ok else -1
		_render()
		return
	shelf_sel = -1 if (shelf_sel == i or Game.slot_good(i) == "") else i
	if shelf_sel >= 0:
		tips_seen["slot"] = true
	_render()


func _open_morning_panel(id: String) -> void:
	morning_panel = id
	shelf_pick = ""
	_render()


func _open_town() -> void:
	Chain.town_open()
	_open_morning_panel("town")


func _follow_town() -> void:
	Chain.town_live = Game.s.get("phase", "") == "morning" and morning_panel == "town"


func _town_signature() -> String:
	return JSON.stringify([Chain.town, Game.s["cash"], TownWorks.pending(), Game.has_register(), TownWorks.waiting_register()])


func _town_panel() -> Control:
	var v := _vbox(8)
	v.name = "TownPanel"
	_town_sig = _town_signature()
	v.add_child(_label(Loc.p("Todos os jogadores financiam a mesma obra. Quatro obras fazem uma vila.", "Every player funds the same work. Four works make a village."), 16, INK))
	var bonus := _label(Loc.p("A máquina registradora é sua: os clientes aceitam pagar um pouco mais.", "The cash register is yours: customers accept paying a little more.") if Game.has_register() else (Loc.p("Você ajudou: quando a vila ficar pronta, a máquina registradora vai para o seu balcão.", "You helped: when the village is finished, the cash register goes on your counter.") if TownWorks.waiting_register() else Loc.p("Quem ajuda a terminar uma vila ganha uma máquina registradora: os clientes aceitam pagar um pouco mais.", "Who helps finish a village gets a cash register: customers accept paying a little more.")), 16, ACCENT_DARK)
	bonus.name = "TownBonus"
	v.add_child(bonus)
	var status := str(Chain.town.get("status", "loading"))
	if status != "ready":
		var note := _label(Loc.p("A rede do mutirão não respondeu. O resto do jogo segue normal.", "The town works network did not answer. The rest of the game goes on.") if status == "error" else Loc.p("Conectando…", "Connecting…"), 16, INK)
		note.name = "TownOffline" if status == "error" else "TownLoading"
		v.add_child(note)
	elif int(Chain.town.get("round", 0)) >= int(Chain.town.get("rounds", 0)):
		v.add_child(_label(Loc.p("Todas as obras do mutirão estão prontas.", "All the town works are finished."), 18, INK))
	else:
		var round_id := int(Chain.town.get("round", 0))
		var left := int(Chain.town.get("left", 0))
		var cost := int(Chain.town.get("raised", 0)) + left
		var nm: Dictionary = Content.WORKS[Content.WORK_ORDER[round_id % Content.WORK_ORDER.size()]]["name"]
		v.add_child(_label(Loc.p("Obra %d: %s", "Work %d: %s") % [round_id + 1, Loc.s(nm)], 20, INK, false))
		var bar := ProgressBar.new()
		bar.max_value = maxi(1, cost)
		bar.value = cost - left
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 16)
		v.add_child(bar)
		v.add_child(_label(Loc.p("%d de %d moedas · você deu %d · prontas: %d", "%d of %d coins · you gave %d · finished: %d") % [cost - left, cost, int(Chain.town.get("mine", 0)), round_id], 16, INK))
		var sending := TownWorks.pending()
		if not sending.is_empty():
			var s := _label(Loc.p("Enviando %d moedas… ficam reservadas até a rede responder (pode levar um minuto).", "Sending %d coins… they are held until the network answers (it can take a minute).") % int(sending["amount"]), 16, INK)
			s.name = "TownSending"
			v.add_child(s)
		var h := _hbox(8)
		for n in [1, 5, 10]:
			var give: int = mini(n, maxi(1, left))
			var b := _button(Loc.p("Dar %d", "Give %d") % give, _town_give.bind(give), false, 110)
			b.name = "TownGive%d" % n
			b.disabled = not TownWorks.can_donate(give)
			h.add_child(b)
		v.add_child(h)
	if status == "ready":
		_town_wall(v)
	v.add_child(_label(Loc.p("Project Thruput, rede de teste Futurenet: é uma prévia e pode ser reiniciada. Usa uma chave descartável deste navegador.", "Project Thruput, Futurenet test network: a preview that can be reset. Uses a throw-away key of this browser."), 13, MUTED))
	return v


## Who gave last (any work) and who gave most to the current one, as the page read it from the contract's events.
func _town_wall(v: VBoxContainer) -> void:
	var feed: Array = Chain.town.get("feed", [])
	if feed.is_empty():
		var quiet := _label(Loc.p("Ninguém apareceu no mural ainda.", "Nobody on the wall yet."), 15, MUTED)
		quiet.name = "TownQuiet"
		v.add_child(quiet)
		return
	var row := _hbox(28)
	var left := _vbox(2)
	left.name = "TownFeed"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_label(Loc.p("Mural", "Wall"), 16, ACCENT_DARK, false))
	for g in feed:
		var who := Loc.p("você", "you") if bool(g.get("you", false)) else str(g.get("who", ""))
		left.add_child(_label(Loc.p("%s deu %d", "%s gave %d") % [who, int(g.get("amount", 0))], 15, INK, false))
	row.add_child(left)
	var right := _vbox(2)
	right.name = "TownTop"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_label(Loc.p("Quem mais deu nesta obra (%d pessoas)", "Top givers to this work (%d people)") % int(Chain.town.get("givers", 0)), 16, ACCENT_DARK, false))
	var place := 0
	for g in Chain.town.get("top", []):
		place += 1
		var who := Loc.p("você", "you") if bool(g.get("you", false)) else str(g.get("who", ""))
		right.add_child(_label("%d. %s: %d" % [place, who, int(g.get("total", 0))], 15, INK, false))
	var rank := int(Chain.town.get("rank", 0))
	if rank > place:
		right.add_child(_label(Loc.p("Você está em %dº.", "You are number %d.") % rank, 15, INK, false))
	row.add_child(right)
	v.add_child(row)


func _town_give(amount: int) -> void:
	TownWorks.donate(amount)
	_render()


func _close_morning_panel() -> void:
	morning_panel = ""
	_render()


func _morning_modal(stage: Control) -> void:
	var vr := get_viewport_rect().size
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_close_morning_panel())
	stage.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(center)
	var frame := _panel()
	frame.custom_minimum_size.x = minf(760.0, vr.x - 60.0)
	center.add_child(frame)
	var v := _vbox(8)
	frame.add_child(v)
	var titles := {"supplier": ["Fornecedor", "Supplier"], "works": ["Obra da vila", "Village works"], "vault": ["Cofre da vila", "Village vault"],
		"term": ["Cofre a prazo", "Term vault"], "ledger": ["Caderno do Farol", "Lighthouse notebook"], "decor": ["Decoração", "Decorations"], "town": ["Mutirão da vila", "Town works"]}
	v.add_child(_label(Loc.p(titles[morning_panel][0], titles[morning_panel][1]), 24, INK, false))
	var inner: Control
	match morning_panel:
		"supplier": inner = _supplier_panel()
		"works": inner = _works_panel()
		"vault": inner = _vault_panel(true)
		"term": inner = _term_panel()
		"decor": inner = _decor_panel()
		"town": inner = _town_panel()
		_: inner = _ledger_panel()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# the supplier list has no wrapping text, so its height is known; the others get the room they may need
	sc.custom_minimum_size.y = minf(inner.get_combined_minimum_size().y + 4.0, vr.y - 200.0) if morning_panel == "supplier" else minf(430.0, vr.y - 200.0)
	sc.add_child(inner)
	v.add_child(sc)
	var foot := _hbox()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	var close_btn := _wood_button(Loc.p("Fechar", "Close"), _close_morning_panel, 200, 20)
	close_btn.name = "DecorClose" if morning_panel == "decor" else "PanelClose"
	foot.add_child(close_btn)
	v.add_child(foot)


func _supplier_panel(dock := false) -> Control:
	var sup := _vbox(4 if Game.goods_open().size() > 6 else 6)
	for g in Game.goods_open():
		var row := _hbox(8)
		row.add_child(GoodIcon.new(g, 34))
		var nm := _label(_cap(Content.good_name(g, 2)), 16 if dock else 17, Color("f4e4c4") if dock else INK, false)
		nm.custom_minimum_size.x = 120
		row.add_child(nm)
		var scarce: bool = g == Game.scarce_good()
		row.add_child(_label(Loc.p("%s moedas · restam %d · você tem %d", "%s coins · %d left · you have %d") % [_fmt(Game.supplier_price(g)), Game.supplier_left(g), Game.s["stock"][g]], 14 if dock else 15, (Color("ff9a84") if scarce else Color("c9b48f")) if dock else (WARN_RED if scarce else MUTED), false))
		row.add_child(_spacer())
		for n in [1, 3]:
			var b := _button("+%d" % n, _buy_from_sailor.bind(g, n) if dock else Game.buy.bind(g, n))
			b.custom_minimum_size = Vector2(52, 32 if dock else 36)
			b.disabled = Game.supplier_left(g) < n or Game.supplier_cost(g, n) > Game.s["cash"]
			row.add_child(b)
		sup.add_child(row)
	# with the wider catalogue (DEC-037) the list can be long: it scrolls inside a fixed height
	if Game.goods_open().size() > 5:
		sup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scroll := ScrollContainer.new()
		scroll.name = "SupplierScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(0, 236 if dock else 360)
		scroll.add_child(sup)
		return scroll
	return sup


## Where the cash register stands (T-097), inside the counter's painted top: in the selling scene (1280x720) behind
## the price controls, to the customer's left hand; in the shop (1920x1080 design space) near the counter's right
## end, clear of the shelf slots.
const REGISTER_COUNTER := Rect2(828, 414, 170, 162)
const REGISTER_SHOP := Rect2(1270, 590, 140, 140)


## The owned decorations, drawn in the shop at the spots they were painted for. In shelf focus they follow the zoom.
func _build_decor(stage: Control, focus: bool) -> void:
	for d in Content.DECOR:
		if not Game.piece_shown(d["id"]):
			continue
		var tr := TextureRect.new()
		tr.name = "Decor_" + d["id"]
		tr.texture = _tex("res://assets/decor/%s.png" % d["id"])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(tr, _fx(Content.DECOR_RECTS[d["id"]], focus))
		stage.add_child(tr)
	if Game.has_pack():
		for p in Content.PACK_S1:
			if not Game.piece_shown(p["id"]):
				continue
			var pc := _pack_piece(p, 120)
			pc.name = "Decor_" + p["id"]
			_place(pc, _fx(p["rect"], focus))
			stage.add_child(pc)
	if Game.has_register():
		var till := _register_picture("register_back", REGISTER_SHOP)
		_place(till, _fx(Rect2(till.position, till.size), focus))
		stage.add_child(till)
	# the ceiling lantern is its own layer, above every decoration, so they hang behind it
	if ShopLayers.available():
		var lantern := TextureRect.new()
		lantern.name = "ShopLantern"
		lantern.texture = ShopLayers.lantern_texture()
		lantern.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lantern.stretch_mode = TextureRect.STRETCH_SCALE
		lantern.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(lantern, _fx(ShopLayers.lantern_rect(), focus))
		stage.add_child(lantern)


## One piece of the season-1 pack: its picture when the art exists, otherwise a small gold tag with a letter.
func _pack_piece(p: Dictionary, tag_size: int) -> Control:
	var tex := _tex("res://assets/decor/%s.png" % p["id"])
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _box(Color("e8c06a"), ACCENT_DARK, 10, 2, 6))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(String(p["tag"]), 26, INK, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(l)
	return pc


## The decoration store: the day's rate, and the six pieces with their price today, what each gives and a Buy button.
func _decor_panel() -> Control:
	var v := _vbox(8)
	var ppm := Game.decor_index_ppm(Game.decor_day())
	var idx := float(ppm) / 1000000.0
	var shown := ("%.2f" % idx).replace(".", Loc.p(",", "."))
	var rate_text: String
	if ppm < 0:
		rate_text = Loc.p("Ainda não há cotação para hoje: ela é fixada quando o oráculo tem um preço novo. Compras em pausa.",
				"No rate for today yet: it is fixed once the oracle has a fresh price. Buying is paused.")
	elif Chain.decor_source() == "oracle":
		rate_text = Loc.p("Cotação do dia: %s× a referência da temporada (oráculo Reflector, testnet). O preço em moedas acompanha a cotação.",
				"Today's rate: %s× the season's reference (Reflector oracle, testnet). The price in coins follows the rate.") % shown
	else:
		rate_text = Loc.p("Cotação do dia: %s× a referência da temporada (simulada). O preço em moedas acompanha a cotação.",
				"Today's rate: %s× the season's reference (simulated). The price in coins follows the rate.") % shown
	var rate := _label(rate_text, 14, MUTED)
	rate.name = "DecorRate"
	v.add_child(rate)
	v.add_child(_label(Loc.p("Metade do que você paga vai para as obras da vila.", "Half of what you pay goes to the village works."), 14, MUTED))
	for d in Content.DECOR:
		var id: String = d["id"]
		var row := _panel()
		row.name = "DecorRow_" + id
		row.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), EDGE, 10, 2, 8))
		var h := _hbox(10)
		row.add_child(h)
		var pic := TextureRect.new()
		pic.texture = _tex("res://assets/decor/%s.png" % id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(64, 64)
		h.add_child(pic)
		var col := _vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dname := _label(Loc.s(d["name"]), 17, INK, false)
		dname.mouse_filter = Control.MOUSE_FILTER_PASS
		if Content.DECOR_STORY.has(id):
			dname.tooltip_text = Loc.s(Content.DECOR_STORY[id])   # the piece's memory (DEC-035)
		col.add_child(dname)
		col.add_child(_label(Loc.s(d["note"]), 14, MUTED))
		h.add_child(col)
		var price: int = Game.decor_price(id)
		h.add_child(_label("—" if price < 0 else Loc.p("%d moedas", "%d coins") % price, 16, ACCENT_DARK, false))
		var owned: bool = Game.decor_owned(id)
		var sells: bool = Game.store_sells(id)
		var buy := _button(Loc.p("Comprada", "Owned") if owned else (Loc.p("Comprar", "Buy") if sells else Loc.p("Só no mercado", "Market only")), _buy_decor.bind(id), sells, 110)
		buy.name = "DecorBuy_" + id
		buy.disabled = not sells or price < 0 or price > Game.s["cash"]
		h.add_child(buy)
		_add_switch(h, id)
		v.add_child(row)
	if Game.has_pack():
		var head := _label(Loc.p("Edição da temporada 1: raras, dadas só na noite da inauguração (não estão à venda)",
				"Season 1 edition: rare, given only on inauguration night (not for sale)"), 15, ACCENT_DARK)
		head.name = "PackHead"
		v.add_child(head)
		for p in Content.PACK_S1:
			var row := _panel()
			row.name = "PackRow_" + p["id"]
			row.add_theme_stylebox_override("panel", _box(Color("f4dca0"), EDGE, 10, 2, 8))
			var h := _hbox(10)
			row.add_child(h)
			var pic := _pack_piece(p, 64)
			pic.custom_minimum_size = Vector2(64, 64)
			h.add_child(pic)
			var col := _vbox(2)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var nm := _label(Loc.s(p["name"]), 17, INK, false)
			nm.mouse_filter = Control.MOUSE_FILTER_PASS
			nm.tooltip_text = Loc.s(p["story"])
			col.add_child(nm)
			col.add_child(_label(Loc.s(p["story"]), 13, MUTED))
			h.add_child(col)
			_add_switch(h, p["id"])
			v.add_child(row)
	return v


## Where an owned piece shares its spot with another owned piece, a button chooses which of the two is shown.
func _add_switch(h: HBoxContainer, id: String) -> void:
	if not Game.piece_owned(id):
		return
	var others: Array = Game.piece_conflicts(id)
	others.erase(id)
	if others.is_empty():
		return
	var shown: bool = Game.piece_shown(id)
	var b := _button(Loc.p("Em exibição", "On show") if shown else Loc.p("Exibir", "Show"), _show_piece.bind(id), not shown, 110)
	b.name = "DecorShow_" + id
	b.disabled = shown
	var names := []
	for o in others:
		names.append(Loc.s(_piece_name(o)))
	b.tooltip_text = Loc.p("No mesmo lugar que: %s", "Same spot as: %s") % ", ".join(names)
	h.add_child(b)


func _piece_name(id: String) -> Dictionary:
	for p in Content.PACK_S1:
		if p["id"] == id:
			return p["name"]
	return Game.decor_def(id).get("name", {"pt": id, "en": id})


func _show_piece(id: String) -> void:
	Game.place_piece(id)
	_render()


func _buy_decor(id: String) -> void:
	Game.buy_decor(id)


func _ledger_panel() -> Control:
	var v := _vbox(6)
	v.add_child(_label(Loc.p("O Caderno registra o que você viu e viveu na loja, separado das moedas.", "The Notebook records what you saw and lived in the shop, apart from the coins."), 15, MUTED))
	var any := false
	for n in Game.s["notebook"]:
		any = true
		var entry: Dictionary = Game._notebook_def(n["id"])
		var nb := _panel()
		nb.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 10, 2, 8))
		var nv := _vbox(3)
		nb.add_child(nv)
		nv.add_child(_label(Loc.p("Dia %d: ", "Day %d: ") % int(n["day"]) + Loc.s(entry["title"]), 15, ACCENT_DARK))
		for line in Game.notebook_lines(n):
			nv.add_child(_label(line, 14, INK))
		v.add_child(nb)
	if not any:
		v.add_child(_label(Loc.p("Ainda em branco. As primeiras linhas aparecem depois do primeiro dia.", "Still blank. The first lines appear after the first day."), 16, INK))
	return v


func _change_ask(g: String, delta: int) -> void:
	Game.set_ask(g, Game.get_ask(g) + delta)


# ---------- afternoon ----------

func _screen_afternoon() -> void:
	if Game.customers_left():
		_customer_scene()
		_guide_layer()
		return
	guide_open = false
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	var scene := _scene_box()
	stage.add_child(scene)
	var v := _vbox(8)
	v.position = Vector2(40, 110)
	v.custom_minimum_size = Vector2(1200, 0)
	scene.add_child(v)
	_market_card(v)


## True while a customer is at the counter: the screen is the shop seen from behind the counter.
func _counter_mode() -> bool:
	return Game.s.get("phase", "") == "afternoon" and Game.customers_left()


## True when a full-window painted scene is the background (the counter, or the shop at night).
func _stage_mode() -> bool:
	return _counter_mode() or Game.s.get("phase", "") in ["night", "afternoon", "summary"]


## A dark wooden plank to hold text that sits on the scene (cream text, no outline).
func _plank(tint := Color(0.78, 0.66, 0.56)) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _plate("plate_hud_clean", 12, 18, 12, tint))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


## A villager standing in the doorway, on the far side of the counter: the body art clipped at the counter top, or
## the bust, or a plain portrait when there is no art. `mood_i`: 0 cold, 1 neutral, 2 warm.
func _counter_figure(vid: String, mood_i: int) -> Control:
	var who_tex := _tex("res://assets/villagers/%s_%d.png" % [vid, mood_i])
	var body_tex := _tex("res://assets/villagers/%s_body_%d.png" % [vid, mood_i])
	var who: Control
	if body_tex != null:
		# standing behind the counter: the figure is clipped at the far edge of the counter top
		var clip := Control.new()
		clip.name = "Customer"
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.position = Vector2(330, 120)
		clip.size = Vector2(620, 436)
		var fig := TextureRect.new()
		fig.name = "Figure"
		fig.texture = body_tex
		fig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		fig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fh := 480.0
		var fw := fh * body_tex.get_width() / body_tex.get_height()
		fig.size = Vector2(fw, fh)
		fig.position = Vector2(310.0 - fw / 2.0, 70.0)
		clip.add_child(fig)
		who = clip
	elif who_tex != null:
		var tr := TextureRect.new()
		tr.texture = who_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		who = tr
		who.position = Vector2(498, 270)   # the bust is cut flat at the bottom, so it rests on the far edge of the counter
		who.size = Vector2(284, 288)
	else:
		who = Portrait.new(Content.person(vid)["color"], mood_i, 220)
		who.position = Vector2(530, 338)
		who.size = Vector2(220, 220)
	return who


## The village bonus on the counter (T-097).
## `rect` is in the space of the node it goes on; the machine stands on the rect's bottom edge. The shopkeeper sees
## the keys ("register"); from the shop floor the customers' side shows ("register_back").
func _register_picture(art_id: String, rect: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "CashRegister"
	tr.texture = _tex("res://assets/objects/%s.png" % art_id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var art := tr.texture.get_size()
	var drawn := art * minf(rect.size.x / art.x, rect.size.y / art.y)
	tr.position = rect.position + Vector2((rect.size.x - drawn.x) / 2.0, rect.size.y - drawn.y)
	tr.size = drawn
	tr.mouse_filter = Control.MOUSE_FILTER_PASS
	tr.tooltip_text = Loc.p("Máquina registradora: os clientes aceitam pagar um pouco mais.", "Cash register: customers accept paying a little more.")
	return tr


func _customer_scene() -> void:
	var c: Dictionary = Game.current_customer()
	var vil: Dictionary = Content.person(c["v"])
	var rel: int = int(Game.s["rel"].get(c["v"], 2))
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	var scene := _scene_box()
	stage.add_child(scene)
	_cust_scene = scene
	# the customer stands in the doorway, on the far side of the counter
	var mood_i := 2 if rel >= 4 else (0 if rel <= 1 else 1)
	var who: Control = _counter_figure(c["v"], mood_i)
	who.name = "Customer"
	scene.add_child(who)
	if Game.has_register():
		scene.add_child(_register_picture("register", REGISTER_COUNTER))
	var can := Game.can_serve(c)
	var ask: int = Game.get_ask(c["good"])
	var key := str(Game.s["day"]) + ":" + str(Game.s["cust_idx"])
	if key != step_key:
		step_key = key
		serve_step = 0
	var reply := ""
	if c["reply"] == "almost":
		reply = Loc.p("\"Hmm… está um pouco caro.\"", "\"Hmm... that's a bit steep.\"")
	elif c["reply"] == "no":
		reply = Loc.p("\"Isso é caro demais!\"", "\"That's far too expensive!\"")
	if serve_step == 0:
		# the greeting: one line in a dialogue box on the counter, a click (or Space) goes on
		var box := _plank(Color(0.7, 0.58, 0.5))
		box.name = "CustomerDialogue"
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box.position = Vector2(300, 566)
		box.custom_minimum_size = Vector2(680, 0)
		box.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_advance_serve())
		scene.add_child(box)
		var dv := _vbox(4)
		dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(dv)
		var nm := _label(Loc.s(vil["name"]), 22, Color("ffd9a0"))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dv.add_child(nm)
		var ln := _label("\"" + Game.customer_line(c) + "\"", 20, CREAM)
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dv.add_child(ln)
		var more := _label(Loc.p("clique ou Espaço", "click or Space"), 14, Color("e8c98d"))
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		more.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dv.add_child(more)
		return
	# the price step: what they ask for (left balloon), what they say (right), the price on the counter
	var order := _plank()
	order.name = "OrderBalloon"
	order.position = Vector2(118, 300)
	order.custom_minimum_size = Vector2(300, 0)
	scene.add_child(order)
	var ov := _vbox(4)
	order.add_child(ov)
	var req := _hbox(10)
	req.add_child(GoodIcon.new(c["good"], 40))
	req.add_child(_label(Content.good_qty(c["good"], c["qty"]), 21, CREAM))
	ov.add_child(req)
	var have: int = Game.s["stock"][c["good"]]
	var on_shelf: int = Game.shelf_count(c["good"])
	if can or on_shelf >= have:
		ov.add_child(_label(Loc.p("Você tem %d", "You have %d") % have, 15, Color("ffb4a0") if not can else Color("e8c98d")))
	else:
		# only what is on the shelf can be sold: say so, instead of a greyed button with no reason
		var why := _label(Loc.p("Na estante: %d (estoque: %d). Só se vende o que está na estante; arrume-a de manhã.", "On the shelf: %d (stock: %d). Only the shelf is sold; arrange it in the morning.") % [on_shelf, have], 15, Color("ffb4a0"))
		why.name = "ShelfShort"
		ov.add_child(why)
	# the ticket keeps everything needed to price this order in one place (no memory, no second screen)
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, 0.22)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(rule)
	var tk := _label(Loc.p("Seu custo: %d  ·  Preço de mercado: %d", "Your cost: %d  ·  Market price: %d") % [Game.price_floor(c["good"]), Game.market_price(c["good"])], 14, Color("e8c98d"))
	tk.name = "TicketRange"
	ov.add_child(tk)
	var say := _plank()
	say.name = "CustomerSpeech"
	say.position = Vector2(822, 300)
	say.custom_minimum_size = Vector2(330, 0)
	scene.add_child(say)
	var sv := _vbox(6)
	say.add_child(sv)
	sv.add_child(_label(Loc.s(vil["name"]), 20, Color("ffd9a0")))
	sv.add_child(_label(reply if reply != "" else "\"" + Game.customer_line(c) + "\"", 18, Color("ffb4a0") if c["reply"] == "no" else CREAM))
	if c["tries"] < Content.NEGOTIATION_TRIES:
		var pat := _hbox(4)
		pat.name = "Patience"
		pat.add_child(_pips(int(c["tries"]), Content.NEGOTIATION_TRIES, 12, Color("e8c98d")))
		sv.add_child(pat)
	var fl := Game.price_floor(c["good"])
	if key != offer_key:
		offer_key = key
		offer_unit = ask
	var top := Game.price_ceiling(c["good"]) if Game.has_register() else maxi(ask, fl)
	offer_unit = clampi(offer_unit, fl, top)
	var bench := _plank(Color(0.62, 0.5, 0.42))
	bench.name = "CounterControls"
	bench.position = Vector2(340, 574)
	bench.custom_minimum_size = Vector2(600, 0)
	scene.add_child(bench)
	var bv := _vbox(6)
	bench.add_child(bv)
	var sl := _hbox(12)
	sl.alignment = BoxContainer.ALIGNMENT_CENTER
	var offer_label := _label(_offer_text(c), 18, CREAM, false)
	offer_label.custom_minimum_size.x = 170
	var total_label := _label(_total_text(c), 16, Color("ffd9a0"))
	total_label.name = "OfferTotal"
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var spin := SpinBox.new()
	spin.name = "OfferInput"
	spin.min_value = fl
	spin.max_value = top
	spin.step = 1
	spin.value = offer_unit
	spin.editable = can and top > fl
	spin.custom_minimum_size = Vector2(110, 44)
	spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin.get_line_edit().add_theme_font_size_override("font_size", 24)
	# the tiny spin arrows are hidden: the - and + buttons around the field are the big targets
	var none := PlaceholderTexture2D.new()
	none.size = Vector2(1, 1)
	spin.add_theme_icon_override("updown", none)
	spin.value_changed.connect(func(x):
		offer_unit = int(x)
		offer_label.text = _offer_text(c)
		total_label.text = _total_text(c))
	spin.get_line_edit().text_submitted.connect(func(txt):
		spin.apply()
		offer_unit = clampi(int(spin.value), fl, top)
		if can:
			_propose())
	var minus := _wood_button("−", func(): spin.value = spin.value - 1, 52, 26)
	minus.name = "OfferMinus"
	minus.focus_mode = Control.FOCUS_NONE
	minus.disabled = not (can and top > fl)
	var plus := _wood_button("+", func(): spin.value = spin.value + 1, 52, 26)
	plus.name = "OfferPlus"
	plus.focus_mode = Control.FOCUS_NONE
	plus.disabled = not (can and top > fl)
	sl.add_child(offer_label)
	sl.add_child(minus)
	sl.add_child(spin)
	sl.add_child(plus)
	bv.add_child(sl)
	bv.add_child(total_label)
	var btns := _hbox(14)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var b1 := _button(Loc.p("Propor", "Offer"), _propose, true, 170)
	b1.name = "Propose"
	b1.disabled = not can
	if not can:
		b1.tooltip_text = Loc.p("Não há o suficiente na estante.", "There is not enough on the shelf.")
	btns.add_child(b1)
	var b2 := _button(Loc.p("Deixar ir", "Let go"), Game.serve.bind("decline"), false, 150)
	b2.name = "LetGo"
	btns.add_child(b2)
	bv.add_child(btns)


func _offer_text(_c: Dictionary) -> String:
	# the field is always the price of one unit; the total sits on its own line below
	return Loc.p("Preço cada", "Price each")


func _total_text(c: Dictionary) -> String:
	var total: int = offer_unit * int(c["qty"])
	if int(c["qty"]) > 1:
		return Loc.p("%d × %d = %d moedas no total", "%d × %d = %d coins in total") % [int(c["qty"]), offer_unit, total]
	return Loc.p("Você recebe %d moedas", "You receive %d coins") % total


## The counter notebook: a button on the counter, and (when open) a paper panel with three tabs.
## It only shows what the game already knows (INV-01: nothing here is drawn at random).
func _open_guide(tab: int = -1) -> void:
	guide_open = true
	guide_seen_day = int(Game.s["day"])   # opening the notebook reads today's page: the badge goes away
	if tab >= 0:
		guide_tab = clampi(tab, 0, 2)
	_render()


func _close_guide() -> void:
	guide_open = false
	_render()


func _guide_layer() -> void:
	var scene := _cust_scene
	if scene == null or not is_instance_valid(scene):
		return
	var gb := _wood_button(Loc.p("Caderno (Tab)", "Notebook (Tab)"), _open_guide, 190, 18)
	gb.name = "GuideButton"
	gb.focus_mode = Control.FOCUS_NONE
	gb.position = Vector2(24, 650)
	scene.add_child(gb)
	if guide_seen_day != int(Game.s["day"]) and not guide_open:
		# a new day has a new page (prices, news): a small gold dot says so, like the phone icon in a cozy sim
		var dot := Panel.new()
		dot.name = "GuideBadge"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", _box(Color("ffd25a"), Color("5a3410"), 9, 2, 0))
		dot.position = Vector2(190, 640)
		dot.size = Vector2(18, 18)
		scene.add_child(dot)
	if not guide_open:
		return
	var layer := Control.new()
	layer.name = "Guide"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_guide())
	layer.add_child(dim)
	var paper := _panel()
	paper.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 12, 3, 14))
	paper.position = Vector2(200, 60)
	paper.custom_minimum_size = Vector2(880, 600)
	layer.add_child(paper)
	var v := _vbox(10)
	paper.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	var names := [Loc.p("Moradores", "Villagers"), Loc.p("Preços", "Prices"), Loc.p("Notícias", "News")]
	for i in 3:
		var tb := _wood_button(names[i], _open_guide.bind(i), 170, 20)
		tb.focus_mode = Control.FOCUS_NONE
		if i == guide_tab:
			_light_button(tb)   # the open tab is lit, not greyed out
		tabs.add_child(tb)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(sp)
	var cb := _wood_button(Loc.p("Fechar", "Close"), _close_guide, 130, 20)
	cb.focus_mode = Control.FOCUS_NONE
	tabs.add_child(cb)
	v.add_child(tabs)
	match guide_tab:
		0: v.add_child(_guide_villagers())
		1: v.add_child(_guide_prices())
		_: v.add_child(_guide_news())
	scene.add_child(layer)


func _guide_villagers() -> Control:
	var box := _vbox(8)
	box.add_child(_label(Loc.p("O que você sabe de cada morador. O resto você descobre atendendo.", "What you know about each villager. You learn the rest by serving them."), 15, MUTED))
	for vid in Content.VILLAGERS:
		var vil: Dictionary = Content.VILLAGERS[vid]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var tex := _tex("res://assets/villagers/%s_1.png" % vid)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			tr.custom_minimum_size = Vector2(72, 72)
			row.add_child(tr)
		var col := _vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rel: int = Game.s["rel"].get(vid, 2)
		var who_row := _hbox(10)
		who_row.add_child(_label(Loc.s(vil["name"]), 20, INK, false))
		who_row.add_child(_pips(rel, 5, 13, Color("a8641e")))
		col.add_child(who_row)
		var sold: Dictionary = Game.s["sold"].get(vid, {})
		if sold.is_empty():
			col.add_child(_label(Loc.p("Ainda não sei o que costuma pedir.", "I don't know yet what they usually ask for."), 15, MUTED))
		else:
			var q: int = int(sold.get("qty", 1))
			var what := Content.good_qty(sold["good"], q)
			col.add_child(_label(Loc.p("Levou %s a %d cada (dia %d).", "Took %s at %d each (day %d).") % [what, int(sold["unit"]), int(sold["day"])], 15, INK))
		row.add_child(col)
		box.add_child(row)
	return box


func _guide_prices() -> Control:
	var box := _vbox(8)
	box.add_child(_label(Loc.p("Seus números de hoje. Venda acima do custo e abaixo do que a vila paga.", "Your numbers today. Sell above cost and below what the village pays."), 15, MUTED))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	for h in [Loc.p("Item", "Item"), Loc.p("Estoque", "Stock"), Loc.p("custo médio", "avg cost"), Loc.p("piso", "floor"), Loc.p("mercado", "market"), Loc.p("fornecedor", "supplier")]:
		grid.add_child(_label(h, 14, MUTED))
	for g in Game.stock_goods():
		var nm := HBoxContainer.new()
		nm.add_theme_constant_override("separation", 8)
		nm.add_child(GoodIcon.new(g, 34))
		nm.custom_minimum_size = Vector2(230, 0)
		var gname := Content.good_name(g, 2)
		nm.add_child(_label(gname.substr(0, 1).to_upper() + gname.substr(1), 18, INK))
		grid.add_child(nm)
		var have: int = Game.s["stock"][g]
		grid.add_child(_label(str(have), 20, INK))
		grid.add_child(_label(_fmt(Game.avg_cost(g)) if have > 0 else "—", 20, INK))
		grid.add_child(_label(str(Game.price_floor(g)), 20, INK))
		grid.add_child(_label(str(Game.market_price(g)), 20, INK))
		grid.add_child(_label(_fmt(Game.supplier_price(g)), 20, INK))
	box.add_child(grid)
	box.add_child(_label(Loc.p("piso: o menor preço que você pode pedir (o custo médio, arredondado para cima). mercado: o que a vila paga hoje.", "floor: the lowest price you can ask (average cost, rounded up). market: what the village pays today."), 14, MUTED))
	return box


func _guide_news() -> Control:
	var box := _vbox(8)
	box.add_child(_label(Loc.p("Notícias do cais", "News from the quay"), 20, ACCENT_DARK))
	box.add_child(_label(_omen_line(), 17, INK))
	var sc := Game.scarce_good()
	if sc != "":
		box.add_child(_label(Loc.p("Quando falta %s, o fornecedor cobra mais por ele e a vila paga mais também.", "When %s is short, the supplier charges more for it and the village pays more too.") % Content.scarce_name(sc), 15, MUTED))
	return box


## Greeting done: show the price step.
func _advance_serve() -> void:
	if serve_step == 0 and _counter_mode():
		serve_step = 1
		_render()


func _propose() -> void:
	var before: int = int(Game.s["cash"])
	var res: String = Game.propose(offer_unit)
	if res == "accepted":
		_sale_feedback(int(Game.s["cash"]) - before)


## A sale answers with something you can see: the takings rise from the counter and the coin plaque pulses.
## The label lives on the root, so it survives the re-render that brings the next customer.
func _sale_feedback(gain: int) -> void:
	var fl := _outlined(Label.new(), 34)
	fl.name = "SaleFloat"
	fl.text = "+%d" % gain
	fl.add_theme_color_override("font_color", Color("ffd25a"))
	fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.position = Vector2(size.x * 0.5 - 30.0, size.y * 0.74)
	fl.z_index = 50
	add_child(fl)
	var tw := fl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fl, "position:y", fl.position.y - 120.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(fl, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tw.chain().tween_callback(fl.queue_free)
	if hud_coin != null:
		var pulse := hud_coin.create_tween()
		hud_coin.pivot_offset = hud_coin.size / 2.0
		pulse.tween_property(hud_coin, "scale", Vector2(1.18, 1.18), 0.12)
		pulse.tween_property(hud_coin, "scale", Vector2.ONE, 0.18)


func _market_card(v: VBoxContainer) -> void:
	var board := _plank(Color(0.5, 0.42, 0.38))
	board.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var pv := _vbox(8)
	board.add_child(pv)
	var head := _hbox(14)
	head.add_child(_label(Loc.p("Mercado do cais", "Quay market"), 22, Color("ffd9a0")))
	head.add_child(_spacer())
	for t in [["village", Loc.p("Vila", "Village")], ["players", Loc.p("Jogadores", "Players")]]:
		var tb := _button(t[1], _set_market_tab.bind(t[0]), market_tab == t[0] or (t[0] == "players" and market_tab == "post"), 120)
		tb.name = "MarketTab_" + t[0]
		head.add_child(tb)
	pv.add_child(head)
	if market_tab == "village":
		_market_village(pv)
	elif market_tab == "players":
		_market_players(pv)
	else:
		_market_form(pv)
	var foot := _hbox()
	foot.add_child(_spacer())
	var wn := _wood_button(Loc.p("Esperar a noite", "Wait for night"), Game.end_afternoon, 260, 22)
	wn.name = "WaitNight"
	foot.add_child(wn)
	pv.add_child(foot)
	v.add_child(board)


func _set_market_tab(tab: String) -> void:
	market_tab = tab
	_render()


## The simulated villagers: always there, with or without other players (INV-13), and marked as simulated.
func _market_village(pv: VBoxContainer) -> void:
	pv.add_child(_label(Loc.p("Ofertas simuladas dos moradores: estão sempre aqui, mesmo sem outros jogadores.", "Simulated offers from the villagers: always here, even when no other player is online."), 14, Color("e8c98d")))
	var cols := _hbox(18)
	var sells := _vbox(8)
	sells.name = "MarketSells"
	sells.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var buys := _vbox(8)
	buys.name = "MarketBuys"
	buys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sells.add_child(_market_head("market_arrow_buy", Loc.p("Vendem para você", "Sell to you")))
	buys.add_child(_market_head("market_arrow_sell", Loc.p("Compram de você", "Buy from you")))
	for i in Game.s["market"].size():
		var o: Dictionary = Game.s["market"][i]
		(sells if o["kind"] == "sell" else buys).add_child(_offer_card(i, o))
	cols.add_child(sells)
	cols.add_child(buys)
	pv.add_child(cols)
	# the seals explained once, under the cards
	var legend := _hbox(18)
	legend.name = "LegendOfSeals"
	for sv in [["good", Loc.p("bom preço", "good price")], ["ok", Loc.p("preço razoável", "fair price")], ["bad", Loc.p("preço ruim", "poor price")]]:
		var lg := _hbox(6)
		var lt := TextureRect.new()
		lt.texture = load("res://assets/ui/market_seal_%s.png" % sv[0])
		lt.custom_minimum_size = Vector2(26, 26)
		lt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lg.add_child(lt)
		lg.add_child(_label(sv[1], 15, Color("e8c98d"), false))
		legend.add_child(lg)
	pv.add_child(legend)


func _market_head(arrow: String, text: String) -> Control:
	var h := _hbox(8)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/%s.png" % arrow)
	tr.custom_minimum_size = Vector2(32, 32)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(tr)
	h.add_child(_label(text, 20, CREAM))
	return h


## One offer as a hanging wooden card: the good, who offers what, the total and unit price, a verdict seal, and Accept.
## `names` are the node names ("OfferCard%d" style) so tests and the two kinds of offer do not clash.
func _offer_view(names: Array, good: String, qty: int, unit: int, who: String, tag: String, kind: String, done: bool, can: bool, accept: Callable) -> Control:
	var card := PanelContainer.new()
	card.name = names[0]
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/market_card.png")
	sb.set_texture_margin_all(34)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 26
	sb.content_margin_bottom = 30
	sb.modulate_color = Color(1, 1, 1, 0.55) if done else Color.WHITE
	card.add_theme_stylebox_override("panel", sb)
	var row := _hbox(12)
	card.add_child(row)
	row.add_child(GoodIcon.new(good, 40))
	var col := _vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var who_label := _label(who, 17, Color("ffd9a0"))
	who_label.name = "Who" + str(names[0])
	col.add_child(who_label)
	var total: int = unit * qty
	col.add_child(_label(Content.good_qty(good, qty) + " · " + Loc.p("%d moedas", "%d coins") % total, 17, CREAM))
	var piece: bool = Content.is_piece(good)
	var sub := Loc.p("decoração", "decoration") if piece else Loc.p("%s por unidade", "%s per unit") % _fmt(unit)
	if good == Game.scarce_good():
		sub += " · " + Loc.p("falta no cais", "short at the quay")
	var tag_label := _label(sub + " · " + tag, 14, Color("e8c98d"))
	tag_label.name = "Tag" + str(names[0])
	col.add_child(tag_label)
	row.add_child(col)
	# the seal: for an offer to buy, the price against your cost; for an offer to sell, the price against the supplier's
	var verdict := "ok"
	var store: int = Game.decor_price(good) if piece else -1
	if piece:
		var better := unit - store if kind == "buy" else store - unit
		verdict = "ok" if store < 0 or better == 0 else ("good" if better > 0 else "bad")
	elif kind == "buy":
		verdict = Game.price_verdict(good, unit)
	else:
		var sup := Game.supplier_price(good)
		verdict = "good" if unit < sup - 0.001 else ("ok" if unit <= sup + 0.001 else "bad")
	var seal := TextureRect.new()
	seal.name = names[1]
	seal.texture = load("res://assets/ui/market_seal_%s.png" % verdict)
	seal.custom_minimum_size = Vector2(46, 46)
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.tooltip_text = Loc.p("Preço contra %s: %s", "Price against %s: %s") % [Loc.p("o preço da loja de decoração", "the decoration store price") if piece else (Loc.p("o seu custo", "your cost") if kind == "buy" else Loc.p("o fornecedor", "the supplier")), {"good": Loc.p("bom", "good"), "ok": Loc.p("razoável", "fair"), "bad": Loc.p("ruim", "poor")}[verdict]]
	seal.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(seal)
	var b := _wood_button(Loc.p("Aceitar", "Accept") if not done else Loc.p("Feito", "Done"), accept, 128, 20)
	b.name = names[2]
	b.disabled = not can
	row.add_child(b)
	return card


func _offer_card(i: int, o: Dictionary) -> Control:
	var who := Loc.s(Content.PEERS[o["peer"]])
	return _offer_view(["OfferCard%d" % i, "Seal%d" % i, "Accept%d" % i], o["good"], o["qty"], o["unit"], who, Loc.p("simulado", "simulated"), o["kind"], o["done"], Game.can_take_offer(o), Game.take_offer.bind(i))


## Offers of real players on the testnet book, with the same card, marked as real players.
func _player_offer_card(o: Dictionary) -> Control:
	var id := str(o["id"])
	var kind := "sell" if int(o["side"]) == QuayMarket.SELLS else "buy"
	var who := Loc.p("Jogador ", "Player ") + Chain.short_address(str(o["poster"]))
	return _offer_view(["PlayerOffer" + id, "PlayerSeal" + id, "PlayerAccept" + id], QuayMarket.good_of(o), int(o["qty"]), int(o["unit"]), who, Loc.p("jogador real", "real player"), kind, false, QuayMarket.can_accept(o), _accept_player_offer.bind(o))


func _accept_player_offer(o: Dictionary) -> void:
	QuayMarket.accept(o)
	_render()


const MARKET_ROWS := 2   # offers shown per column; the rest are counted


func _market_players(pv: VBoxContainer) -> void:
	if not Chain.market_enabled():
		var off := _label(Loc.p("As ofertas de outros jogadores aparecem aqui quando você joga online, na testnet da Stellar. Os moradores continuam na aba Vila.", "Offers from other players appear here when you play online, on the Stellar testnet. The villagers stay in the Village tab."), 16, CREAM)
		off.name = "PlayersOffline"
		pv.add_child(off)
		return
	var intro := _label(Loc.p("Ofertas reais de outros jogadores · testnet, sem valor real", "Real offers from other players · testnet, no real value"), 15, Color("e8c98d"))
	intro.tooltip_text = Loc.p("Cada troca é registrada na cadeia; as moedas e os bens ficam no jogo de cada um.", "Each trade is recorded on the chain; coins and goods stay in each player's game.")
	intro.mouse_filter = Control.MOUSE_FILTER_PASS
	pv.add_child(intro)
	var any := not (QuayMarket.offers(QuayMarket.SELLS).is_empty() and QuayMarket.offers(QuayMarket.WANTS).is_empty())
	if any:
		var cols := _hbox(18)
		for side in [QuayMarket.SELLS, QuayMarket.WANTS]:
			var col := _vbox(8)
			col.name = "PlayerSells" if side == QuayMarket.SELLS else "PlayerBuys"
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_child(_market_head("market_arrow_buy" if side == QuayMarket.SELLS else "market_arrow_sell", Loc.p("Vendem para você", "Sell to you") if side == QuayMarket.SELLS else Loc.p("Compram de você", "Buy from you")))
			var list: Array = QuayMarket.offers(side)
			for k in mini(MARKET_ROWS, list.size()):
				col.add_child(_player_offer_card(list[k]))
			if list.size() > MARKET_ROWS:
				col.add_child(_label(Loc.p("+ %d ofertas", "+ %d more offers") % (list.size() - MARKET_ROWS), 14, Color("e8c98d")))
			cols.add_child(col)
		pv.add_child(cols)
	else:
		var none := _market_note(Loc.p("Nenhum jogador tem uma oferta aberta agora. Publique a sua: quem entrar depois a verá.", "No player has an open offer right now. Post yours: whoever comes next will see it."))
		none.name = "PlayersEmpty"
		pv.add_child(none)
	_own_offers(pv)
	var err := Chain.market_error()
	if err != "":
		pv.add_child(_label(Loc.p("Não consegui ler o mercado agora; tento de novo em instantes.", "Could not read the market just now; trying again shortly."), 14, Color("e8a090")))
	_mk_sig = JSON.stringify([Chain.market_book(), Chain.market_ledger() / 60, QuayMarket.own().size(), Game.s["cash"]])


## The player's own open offers, each with its state and a way to withdraw it, and the button that opens the form.
func _own_offers(pv: VBoxContainer) -> void:
	var box := _vbox(8)
	box.name = "OwnOffers"
	var head := _hbox(12)
	var title := _label(Loc.p("Suas ofertas", "Your offers"), 20, Color("ffd9a0"), false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var post := _wood_button(Loc.p("Publicar oferta", "Post an offer"), _open_market_form, 230, 20)
	post.name = "PostOffer"
	post.disabled = QuayMarket.open_count() >= QuayMarket.MAX_OPEN
	if post.disabled:
		head.add_child(_label(Loc.p("No máximo %d abertas.", "At most %d open.") % QuayMarket.MAX_OPEN, 14, Color("e8c98d"), false))
	head.add_child(post)
	box.add_child(head)
	var mine: Array = QuayMarket.own()
	for e in mine:
		var rec: Dictionary = e["rec"]
		var card := _market_note("")
		var r := _hbox(12)
		card.add_child(r)
		r.add_child(GoodIcon.new(str(rec["good"]), 34))
		var verb := Loc.p("Vende", "Selling") if int(rec["side"]) == QuayMarket.SELLS else Loc.p("Compra", "Buying")
		var line := _label("%s %s · %d × %d = %s" % [verb, Content.good_qty(str(rec["good"]), int(rec["qty"])), int(rec["qty"]), int(rec["unit"]), Loc.p("%d moedas", "%d coins") % (int(rec["qty"]) * int(rec["unit"]))], 17, CREAM)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(line)
		var state := ""
		var tone := Color("e8c98d")
		match str(e["state"]):
			"waiting":
				state = Loc.p("enviando… leva alguns segundos, pode continuar jogando", "sending… takes a few seconds, you can keep playing")
			"withdrawing":
				state = Loc.p("retirando…", "withdrawing…")
			_:
				state = Loc.p("aberta no cais", "open at the quay")
				tone = Color("a9e08a")
		var sl := _label(state, 14, tone, false)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(sl)
		if str(e["state"]) == "open":
			var cb := _button(Loc.p("Retirar", "Withdraw"), _withdraw_offer.bind(str(e["id"])), false, 110)
			cb.name = "Withdraw" + str(e["id"])
			r.add_child(cb)
		box.add_child(card)
	if mine.is_empty():
		box.add_child(_label(Loc.p("Você não tem ofertas abertas.", "You have no open offers."), 15, Color("e8c98d")))
	pv.add_child(box)


## A quiet framed strip of the market board: with a line of text, or empty for what the caller puts in it.
func _market_note(text: String) -> PanelContainer:
	var pc := _panel()
	pc.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.24), Color("e8c98d", 0.3), 10, 2, 14))
	if text != "":
		var l := _label(text, 16, CREAM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pc.add_child(l)
	return pc


func _withdraw_offer(id: String) -> void:
	QuayMarket.cancel(id)
	_render()


func _open_market_form() -> void:
	market_tab = "post"
	mk_side = 0
	mk_good = ""
	mk_qty = 1
	_set_form_defaults()
	_render()


## The goods the form can name: for a sale, what is in stock; for a purchase, the whole shop catalogue.
func _form_goods() -> Array:
	if mk_side == QuayMarket.SELLS:
		return QuayMarket.item_ids().filter(func(g): return Game.decor_owned(g) if Content.is_piece(g) else int(Game.s["stock"].get(g, 0)) > 0)
	return Game.shop_goods() + Content.DECOR.map(func(d): return d["id"]).filter(func(id): return not Game.decor_owned(id))


func _set_form_defaults() -> void:
	var goods := _form_goods()
	if not goods.has(mk_good):
		mk_good = goods[0] if not goods.is_empty() else ""
	if mk_good != "":
		var ref: int = Game.decor_price(mk_good) if Content.is_piece(mk_good) else Game.market_price(mk_good)
		if Content.is_piece(mk_good) and ref < 0:
			ref = int(Game.decor_def(mk_good)["base"])   # no rate today
		mk_price = clampi(ref, 1, QuayMarket.MAX_PRICE)
		mk_qty = clampi(mk_qty, 1, mk_max_qty())


func mk_max_qty() -> int:
	if Content.is_piece(mk_good):
		return 1
	if mk_side == QuayMarket.SELLS and mk_good != "":
		return clampi(int(Game.s["stock"].get(mk_good, 0)), 1, QuayMarket.MAX_QTY)
	return QuayMarket.MAX_QTY


func _form_set_side(side: int) -> void:
	mk_side = side
	mk_good = ""
	_set_form_defaults()
	_render()


func _form_cycle_good(delta: int) -> void:
	var goods := _form_goods()
	if goods.is_empty():
		return
	mk_good = goods[posmod(goods.find(mk_good) + delta, goods.size())]
	_set_form_defaults()
	_render()


func _form_change(what: String, delta: int) -> void:
	if what == "qty":
		mk_qty = clampi(mk_qty + delta, 1, mk_max_qty())
	else:
		mk_price = clampi(mk_price + delta, 1, QuayMarket.MAX_PRICE)
	_render()


func _form_publish() -> void:
	if QuayMarket.post(mk_side, mk_good, mk_qty, mk_price):
		market_tab = "players"
	_render()


func _market_form(pv: VBoxContainer) -> void:
	if mk_good == "":
		_set_form_defaults()
	var form := _vbox(8)
	form.name = "OfferForm"
	form.custom_minimum_size.x = 560
	form.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	form.add_child(_label(Loc.p("Publicar uma oferta", "Post an offer"), 20, CREAM))
	var sides := _hbox(10)
	for sd in [[QuayMarket.SELLS, Loc.p("Quero vender", "I want to sell")], [QuayMarket.WANTS, Loc.p("Quero comprar", "I want to buy")]]:
		var sb := _button(sd[1], _form_set_side.bind(sd[0]), mk_side == sd[0], 190)
		sb.name = "FormSide%d" % sd[0]
		sides.add_child(sb)
	form.add_child(sides)
	if mk_good == "":
		form.add_child(_label(Loc.p("Você não tem nada em estoque para vender.", "You have nothing in stock to sell."), 16, CREAM))
	else:
		var goods := _form_goods()
		form.add_child(_stepper_row(Loc.p("Item", "Item") if Content.is_piece(mk_good) else Loc.p("Bem", "Good"), Content.good_name(mk_good, 1), _form_cycle_good.bind(-1), goods.size() < 2, _form_cycle_good.bind(1), goods.size() < 2))
		form.add_child(_stepper_row(Loc.p("Quantidade", "Quantity"), str(mk_qty), _form_change.bind("qty", -1), mk_qty <= 1, _form_change.bind("qty", 1), mk_qty >= mk_max_qty()))
		form.add_child(_stepper_row(Loc.p("Preço por unidade", "Price per unit"), str(mk_price), _form_change.bind("price", -1), mk_price <= 1, _form_change.bind("price", 1), mk_price >= QuayMarket.MAX_PRICE))
		var total := mk_qty * mk_price
		var held := Loc.p("%s", "%s") % Content.good_qty(mk_good, mk_qty) if mk_side == QuayMarket.SELLS else Loc.p("%d moedas", "%d coins") % total
		form.add_child(_label(Loc.p("Você recebe %d moedas se alguém aceitar. Fica reservado até lá: %s.", "You receive %d coins if someone accepts. Held until then: %s.") % [total, held] if mk_side == QuayMarket.SELLS else Loc.p("Você paga %d moedas se alguém aceitar. Fica reservado até lá: %s.", "You pay %d coins if someone accepts. Held until then: %s.") % [total, held], 15, Color("e8c98d")))
		var store: int = Game.decor_price(mk_good) if Content.is_piece(mk_good) else -1
		var reference := Loc.p("Referência: loja de decoração %s", "Reference: decoration store %s") % ("—" if store < 0 else str(store)) if Content.is_piece(mk_good) else Loc.p("Referência: mercado %d · seu custo %s · fornecedor %s", "Reference: market %d · your cost %s · supplier %s") % [Game.market_price(mk_good), _fmt(Game.price_floor(mk_good)), _fmt(Game.supplier_price(mk_good))]
		form.add_child(_label(reference, 14, Color("e8c98d")))
	var why := QuayMarket.why_not_post(mk_side, mk_good, mk_qty, mk_price) if mk_good != "" else "stock"
	if why != "":
		var texts := {"offline": Loc.p("Entre online para publicar.", "Go online to post."), "limit": Loc.p("Você já tem %d ofertas abertas.", "You already have %d open offers.") % QuayMarket.MAX_OPEN, "stock": Loc.p("Falta estoque.", "Not enough stock."), "coins": Loc.p("Faltam moedas para reservar.", "Not enough coins to hold."), "qty": Loc.p("Quantidade de 1 a %d.", "Quantity from 1 to %d.") % QuayMarket.MAX_QTY, "price": Loc.p("Preço de 1 a %d.", "Price from 1 to %d.") % QuayMarket.MAX_PRICE, "good": "", "pending": Loc.p("Essa peça já tem uma oferta.", "That piece already has an offer."), "owned": Loc.p("Você já tem essa peça.", "You already have that piece.")}
		var wl := _label(str(texts.get(why, "")), 15, Color("e8a090"))
		wl.name = "FormWhy"
		form.add_child(wl)
	var btns := _hbox(12)
	var pub := _wood_button(Loc.p("Publicar", "Post"), _form_publish, 200, 20)
	pub.name = "FormPublish"
	pub.disabled = why != ""
	btns.add_child(pub)
	var back := _wood_button(Loc.p("Voltar", "Back"), _set_market_tab.bind("players"), 160, 20)
	back.name = "FormBack"
	btns.add_child(back)
	form.add_child(btns)
	pv.add_child(form)


# ---------- night ----------

func _screen_night() -> void:
	var n: Dictionary = Game.night_def()
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	var scene := _scene_box()
	stage.add_child(scene)
	# the story and what can be done about it, one block in the middle of the screen, over a dimmed room
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.42)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(dim)
	stage.move_child(dim, 0)
	var middle := CenterContainer.new()
	middle.position = Vector2(0, 40)
	middle.size = Vector2(1280, 680)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(middle)
	var block := _vbox(18)
	block.name = "NightBlock"
	block.alignment = BoxContainer.ALIGNMENT_CENTER
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(block)
	var story := _plank(Color(0.62, 0.5, 0.45))
	story.name = "NightStory"
	story.custom_minimum_size = Vector2(880, 0)
	story.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	block.add_child(story)
	var sv := _vbox(8)
	story.add_child(sv)
	var heading := _label(Loc.s(n["title"]), 30, Color("ffd9a0"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(heading)
	var tx := _label(Game.night_text(), 19, CREAM)
	tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tx.custom_minimum_size.x = 820
	sv.add_child(tx)
	if Game.s["night_choice"] == "":
		var choices: Array = Game.night_choices()
		var gap := 16
		var cw := minf(400.0, (1248.0 - gap * (choices.size() - 1)) / choices.size())
		var cards := _hbox(gap)
		cards.alignment = BoxContainer.ALIGNMENT_CENTER
		cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.add_child(cards)
		for i in choices.size():
			var c: Dictionary = choices[i]
			var b := Button.new()
			b.name = "NightChoice%d" % i
			b.custom_minimum_size = Vector2(cw, NIGHT_CARD_H)   # every card has the same height
			b.disabled = not c["enabled"]
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				b.add_theme_stylebox_override(st, _night_card_style(st))
			var inner := _hbox(14)
			inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			inner.offset_left = 40
			inner.offset_right = -36
			inner.offset_top = 22
			inner.offset_bottom = -26
			inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon := _night_icon(c["id"], n["choices"][i])
			if icon != null:
				var ir := TextureRect.new()
				ir.texture = icon
				ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ir.custom_minimum_size = Vector2(60, 60)
				ir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ir.modulate = Color(1, 1, 1, 0.55) if not c["enabled"] else Color.WHITE
				inner.add_child(ir)
			var col := _vbox(4)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ttl := _label(c["label"], 20, Color("ffd9a0") if c["enabled"] else Color("a39279"))
			ttl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(ttl)
			var hint := _label(c["hint"], 15, CREAM if c["enabled"] else Color("a39279"))
			hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(hint)
			if str(c.get("missing", "")) != "":
				var miss := _label(c["missing"], 14, Color("ffb4a0"))
				miss.name = "Missing"
				miss.mouse_filter = Control.MOUSE_FILTER_IGNORE
				col.add_child(miss)
			inner.add_child(col)
			b.add_child(inner)
			if not c["enabled"]:
				b.tooltip_text = str(c.get("missing", "")) if str(c.get("missing", "")) != "" else Loc.p("Você não tem o que precisa para isso.", "You don't have what this needs.")
			b.pressed.connect(Game.choose.bind(c["id"]))
			cards.add_child(b)
	else:
		var res := _plank(Color(0.62, 0.5, 0.45))
		res.name = "NightResult"
		res.custom_minimum_size = Vector2(880, 0)
		res.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		block.add_child(res)
		var rl := _label(Game.night_result(), 19, CREAM)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rl.custom_minimum_size.x = 820
		res.add_child(rl)
		var go := _wood_button(Loc.p("Ver o balanço", "See the summary"), Game.to_summary, 260, 22)
		go.name = "ToSummary"
		go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		block.add_child(go)


## A choice card: the hanging wooden frame of the market, lit up when hovered, dim when unavailable.
func _night_card_style(state: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/market_card.png")
	sb.set_texture_margin_all(34)
	sb.content_margin_left = 40
	sb.content_margin_right = 36
	sb.content_margin_top = 30
	sb.content_margin_bottom = 34
	match state:
		"hover", "focus": sb.modulate_color = Color(1.3, 1.15, 0.95)
		"pressed": sb.modulate_color = Color(0.85, 0.75, 0.65)
		"disabled": sb.modulate_color = Color(0.5, 0.45, 0.45, 0.8)
	return sb


## The medallion for a choice, by what it does. Returns null while the art is missing.
func _night_icon(_id: String, def: Dictionary) -> Texture2D:
	var fx: Dictionary = def.get("fx", {})
	var kind := "lantern"
	if fx.has("sell_scarce") or fx.has("sell_scarce_double") or fx.has("gain_all"):
		kind = "coin"
	elif fx.has("give_scarce"):
		kind = "give"
	elif fx.is_empty() or (fx.size() == 1 and fx.has("flags")):
		kind = "lock"
	elif fx.has("rel"):
		kind = "listen"
	var path := "res://assets/ui/night_%s.png" % kind
	return load(path) if ResourceLoader.exists(path) else null


# ---------- summary ----------

func _wait_text() -> String:
	var secs := Chain.seconds_to_next_day()
	if Chain.open_days() >= 1:
		return Loc.p("A temporada já abriu.", "The season has opened.")
	var m := secs / 60
	var h := m / 60
	var when := "%dh %02dmin" % [h, m % 60] if h > 0 else "%d:%02d" % [m, secs % 60]
	return Loc.p("A temporada abre em %s.", "The season opens in %s.") % when


func _screen_summary() -> void:
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	# the night scene, dimmed, so the paper and the buttons stand apart from the wood
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(dim)
	var scene := _scene_box()
	stage.add_child(scene)
	var paper := _panel()
	paper.name = "SummaryLedger"
	paper.add_theme_stylebox_override("panel", _box(Color("f4e4bf"), Color("6b4a30"), 10, 4, 22))
	paper.position = Vector2(300, 104)
	paper.custom_minimum_size = Vector2(680, 0)
	scene.add_child(paper)
	var left := _vbox(8)
	paper.add_child(left)
	left.add_child(_label(Loc.p("Balanço do dia %d", "Day %d summary") % Game.s["day"], 26, Color("4a2f1c")))
	# what was sold, by good (like the end-of-day list of a farm game)
	var total := 0
	var any := false
	for g in Content.CATALOGUE:
		var row_d: Dictionary = Game.s["day_sales"].get(g, {})
		if row_d.is_empty():
			continue
		any = true
		total += int(row_d["coins"])
		var row := _hbox(12)
		row.name = "SaleRow_" + g
		var art := TextureRect.new()
		art.name = "ItemArt"
		art.texture = load("res://assets/goods/%s.png" % g)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2(72, 56)
		row.add_child(art)
		var nm := _label(Content.good_qty(g, int(row_d["qty"])), 20, INK)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(nm)
		row.add_child(_amount_label(int(row_d["coins"]), 21))
		row.add_child(_icon("coin", 22))
		left.add_child(row)
	var tips: int = int(Game.s["day_tips"])
	if tips > 0:
		any = true
		total += tips
		var tr := _hbox(12)
		tr.name = "SaleRow_tips"
		var spc := Control.new()
		spc.custom_minimum_size = Vector2(72, 0)
		tr.add_child(spc)
		var tl := _label(Loc.p("Gorjetas", "Tips"), 19, INK)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.add_child(tl)
		tr.add_child(_amount_label(tips, 21))
		tr.add_child(_icon("coin", 22))
		left.add_child(tr)
	if not any:
		left.add_child(_label(Loc.p("Nenhuma venda hoje.", "No sales today."), 18, MUTED))
	left.add_child(HSeparator.new())
	var tot := _hbox(12)
	tot.name = "SummaryTotal"
	var tt := _label(Loc.p("Total vendido", "Total sold"), 20, Color("4a2f1c"))
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot.add_child(tt)
	tot.add_child(_amount_label(total, 21))
	tot.add_child(_icon("coin", 24))
	left.add_child(tot)
	var mem := Game.memory_of_tonight()
	var ml := _label("\"" + Loc.s(mem) + "\"" if not mem.is_empty() else "…", 17, Color("6b4a30"))
	ml.name = "SummaryMemory"
	ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ml.custom_minimum_size.x = 630
	left.add_child(ml)
	# how to go on: the one bright button, and the wait under the paper
	var go: Button
	var by := 0.0
	if Game.is_last_day():
		go = _button(Loc.p("Ver o epílogo", "See the epilogue"), Game.next_day, true, 320)
	else:
		go = _button(Loc.p("Amanhã", "Tomorrow"), Game.next_day, true, 320)
	go.name = "NextDay"
	go.add_theme_font_size_override("font_size", 20)
	go.position = Vector2(300, 640)
	scene.add_child(go)
	var offered := Game.scene_offer()
	if not offered.is_empty():
		var who: String = offered["who"]
		var name_s: String = Loc.s(Content.VILLAGERS[who]["short"]) if Content.VILLAGERS.has(who) else Loc.s(offered["title"])
		var so := _button(Loc.p("Uma conversa com %s", "A talk with %s") % name_s, _open_scene.bind(offered["id"]), false, 260)
		so.name = "SceneOffer"
		so.position = Vector2(660, 640)
		scene.add_child(so)


## A right-aligned amount of coins on the ledger.
func _amount_label(n: int, size: int) -> Label:
	var l := _label("%d" % n, size, Color("4a2f1c"))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = 64
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


func _screen_broker() -> void:
	var p := _panel()
	var v := _vbox(10)
	p.add_child(v)
	v.add_child(_label(Loc.s(Content.BROKER["name"]), 28, ACCENT_DARK))
	v.add_child(_label(Loc.s(Content.BROKER["offer"]), 18, INK))
	if Game.broker_marta_warns():
		var w := _panel()
		w.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 10, 2, 8))
		w.add_child(_label(Loc.s(Content.BROKER["marta_warns"]), 16, INK))
		v.add_child(w)
	v.add_child(_label(Loc.p("Você tem %d moedas. Pode entregar até %d.", "You have %d coins. You can hand over up to %d.") % [Game.s["cash"], Content.BROKER["max_stake"]], 15, MUTED))
	var row := _hbox(8)
	for a in [10, 20, 30]:
		var b := _button(Loc.p("Entregar %d", "Hand over %d") % a, _broker.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	row.add_child(_button(Loc.p("Recusar", "Decline"), _broker.bind(0), true, 160))
	v.add_child(row)
	_center(p, 820)


func _broker(stake: int) -> void:
	Game.broker_decide(stake)


func _share_box() -> Control:
	var box := _vbox(4)
	var asked: bool = Game.s.get("marks_shared", false) and not Chain.marks_failed()
	if Chain.marks_shared_on_chain():
		var sm: Dictionary = Chain.marks_summary()
		var n := int(sm.get("players", 0))
		if n > 0:
			box.add_child(_label(Loc.p("Resultado enviado. Entre %d jogadores que compartilharam: %d%% tinham reserva no dia 3, %d%% usaram o cofre, %d%% caíram no golpe.",
				"Result sent. Among %d players who shared: %d%% had a reserve on day 3, %d%% used the vault, %d%% fell for the scam.") % [n, 100 * int(sm.get("reserve_3", 0)) / n, 100 * int(sm.get("vault", 0)) / n, 100 * int(sm.get("scam", 0)) / n], 14, INK))
		else:
			box.add_child(_label(Loc.p("Resultado enviado. Lendo a contagem…", "Result sent. Reading the count…"), 14, INK))
	elif asked:
		box.add_child(_label(Loc.p("Enviando seu resultado… Ele fica guardado e é enviado mesmo se a rede demorar.",
			"Sending your result… It is kept and sent even if the network is slow."), 14, INK))
	else:
		if Chain.marks_failed():
			box.add_child(_label(Loc.p("O resultado não foi aceito pela rede (alguma noite desta temporada não está gravada).",
				"The network did not accept the result (a night of this season is not recorded)."), 13, INK))
		var linked := Loc.p("ligadas ao endereço da carteira da sua conta", "linked to your account's wallet address") if Chain.signed_in() else Loc.p("ligadas só a uma chave descartável", "linked only to a throw-away key")
		box.add_child(_label(Loc.p("Opcional: enviar estas quatro marcas, sem nome, para a Stellar testnet. Ficam públicas e permanentes, %s.",
			"Optional: send these four marks, with no name, to Stellar testnet. They are public and permanent, %s.") % linked, 13, MUTED))
		box.add_child(_button(Loc.p("Compartilhar meu resultado", "Share my result"), Game.share_marks, false, 0))
	return box


func _readback_text(day: int) -> String:
	if Game.season_ended():
		return Loc.p("A temporada do mundo mudou; sua escolha desta noite não foi gravada.", "The world season changed; tonight's choice was not recorded.")
	var st: Dictionary = Chain.choice_stats(day)
	if not st.is_empty():
		return Loc.p("Nesta noite, %d de %d jogadores fizeram a mesma escolha que você.", "Tonight, %d of %d players made the same choice as you.") % [st["same"], st["total"]]
	if Chain.is_recorded_on_chain(day):
		return Loc.p("Sua escolha está na Stellar testnet. Lendo a contagem…", "Your choice is on Stellar testnet. Reading the count…")
	if not Chain.can_write():
		return Loc.p("A carteira de teste ainda não está pronta. Sua escolha fica guardada e é enviada assim que der.",
			"The test wallet is not ready yet. Your choice is kept and sent as soon as it can be.")
	return Loc.p("Gravando sua escolha na Stellar testnet…", "Recording your choice on Stellar testnet…")


func _marks_text() -> String:
	var m: Dictionary = Game.behavior_marks()
	var yes := Loc.p("tinha caixa para cobrir", "had cash to cover it")
	var no := Loc.p("vendeu estoque às pressas", "sold stock in a hurry")
	var lines: Array = [Loc.p("Seu espelho (sem nota, só para você olhar):", "Your mirror (no score, just for you to look at):")]
	lines.append(Loc.p("• Imprevisto do dia 3: %s. Dia 5: %s.", "• Day 3 surprise: %s. Day 5: %s.") % [yes if m["reserve_3"] else no, yes if m["reserve_5"] else no])
	lines.append(Loc.p("• Cofre: começou no dia %d.", "• Vault: started on day %d.") % m["vault_day"] if m["vault_day"] > 0 else Loc.p("• Cofre: não usou.", "• Vault: not used."))
	lines.append(Loc.p("• Corretor da Maré: entregou moedas.", "• Tide Broker: handed over coins.") if m["scam"] else Loc.p("• Corretor da Maré: recusou.", "• Tide Broker: declined."))
	return "\n".join(lines)


func _works_panel(dock := false) -> Control:
	var p := _panel()
	if dock:
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.95), EDGE, 12, 2, 8))
	var v := _vbox(4)
	p.add_child(v)
	var ink := Color("f4e4c4") if dock else INK
	var dim := Color("c9b48f") if dock else MUTED
	if not dock:
		v.add_child(_label(Loc.p("Obras da vila (moradores simulados somam %d moedas por dia)", "Village works (simulated villagers add %d coins a day)") % Content.VILLAGER_DAILY, 15, ink))
	for id in Content.WORK_ORDER:
		var w: Dictionary = Content.WORKS[id]
		var row: Container = _hbox(8) if dock else _flow(8)
		var nm := _label(Loc.s(w["name"]), 15, ink, false)
		nm.custom_minimum_size.x = 90
		if dock:
			# name and effect stacked, so each work fits one row
			var nv := _vbox(0)
			nv.custom_minimum_size.x = 250
			nv.add_child(nm)
			nv.add_child(_label(Loc.s(w["effect"]), 12, dim, false))
			row.add_child(nv)
		else:
			row.add_child(nm)
		var bar := ProgressBar.new()
		bar.max_value = w["cost"]
		bar.value = Game.work_progress(id)
		bar.show_percentage = false
		if dock:
			bar.add_theme_stylebox_override("background", _box(Color("1b1410"), Color("7a5a38"), 6, 2, 0))
			bar.add_theme_stylebox_override("fill", _box(Color("ffd27a"), Color.TRANSPARENT, 6, 0, 0))
		bar.custom_minimum_size = Vector2(90 if compact else 160, 16)
		row.add_child(bar)
		var done := Game.work_built(id)
		row.add_child(_label(Loc.p("pronta", "built") if done else "%d/%d" % [Game.work_progress(id), w["cost"]], 14, (Color("ffd27a") if dock else ACCENT_DARK) if done else dim, false))
		if not dock:
			row.add_child(_label(Loc.s(w["effect"]), 13, dim, false))
		if dock:
			row.add_child(_spacer())
		if not done:
			for a in [5, 10]:
				var b := _button(Loc.p("Doar %d", "Give %d") % a, (_works_donate if dock else _donate).bind(id, a), false, 0)
				b.disabled = Game.s["cash"] < a
				row.add_child(b)
			var amt := mini(10, Game.pot_room(id))
			var pb := _button(Loc.p("Vaquinha %d", "Pot %d") % amt, (_works_pot if dock else _pot_put).bind(id, amt), false, 0)
			pb.disabled = amt <= 0 or Game.s["cash"] < amt
			row.add_child(pb)
		v.add_child(row)
	if dock:
		v.add_child(_label(Loc.p("Moradores simulados somam %d moedas por dia.", "Simulated villagers add %d coins a day.") % Content.VILLAGER_DAILY, 13, dim))
	v.add_child(_label(Loc.p("Vaquinha do farol: as moedas ficam trancadas até o dia %d e contam para a obra. Cada pessoa pode trancar até metade do custo da obra; o resto depende dos moradores. Meta batida: você recebe de volta mais %s%% por dia trancado (um bônus do jogo, não um investimento real). Meta perdida: só o seu dinheiro. Sair antes custa %s%%.",
		"Lighthouse pot: coins stay locked until day %d and count toward the work. Each person may lock up to half of a work's cost; the rest depends on the villagers. Goal met: you get them back plus %s%% per locked day (a game bonus, not a real investment). Goal missed: only your money. Leaving early costs %s%%.") % [Game.chapter() * Content.DAYS, _fmt(Game.pot_dividend() * 100.0), _fmt(Game.pot_exit_fee() * 100.0)], 13, dim))
	v.add_child(_label(_pot_fact(), 13, dim))
	for i in Game.s["pots"].size():
		var po: Dictionary = Game.s["pots"][i]
		var r := _flow(8)
		r.add_child(_label(Loc.p("Vaquinha: %d moedas em %s (desde o dia %d)", "Pot: %d coins in %s (since day %d)") % [po["amount"], Loc.s(Content.WORKS[po["work"]]["name"]), po["day"]], 14, ink, false))
		r.add_child(_button(Loc.p("Sair (−%s%%)", "Leave (−%s%%)") % _fmt(Game.pot_exit_fee() * 100.0), _pot_out.bind(i), false, 0))
		v.add_child(r)
	return p


func _pot_put(id: String, a: int) -> void:
	Game.pot_contribute(id, mini(a, Game.pot_room(id)))


func _pot_out(i: int) -> void:
	Game.pot_exit(i)


func _term_panel(dock := false) -> Control:
	var p := _panel()
	if dock:
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.95), EDGE, 12, 2, 8))
	var ink := Color("f4e4c4") if dock else INK
	var v := _vbox(4)
	p.add_child(v)
	var head := _label(Loc.p("Cofre a prazo. ", "Term vault. ") + _term_fact(), 15, ink)
	var row := _flow(8)
	for a in [10, 25]:
		var b := _button(Loc.p("Trancar %d", "Lock %d") % a, _keeper_act.bind("lock", Game.term_deposit.bind(a)) if dock else _term_put.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	v.add_child(head)
	v.add_child(row)
	var list := _vbox(4)
	for i in Game.s["terms"].size():
		var tm: Dictionary = Game.s["terms"][i]
		var r := _flow(8)
		r.add_child(_label(Loc.p("%d moedas, dia %d de %d, valendo %s", "%d coins, day %d of %d, worth %s") % [tm["principal"], tm["age"] + 1, Content.TERM_DAYS, _fmt(tm["value"])] + _term_early_fact(i), 14, ink, false))
		r.add_child(_button(Loc.p("Sair antes", "Leave early"), _keeper_act.bind("early", Game.term_withdraw.bind(i)) if dock else _term_out.bind(i), false, 0))
		list.add_child(r)
	if dock:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = 84
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		v.add_child(sc)
	else:
		v.add_child(list)
	return p


func _term_put(a: int) -> void:
	Game.term_deposit(a)


func _term_out(i: int) -> void:
	Game.term_withdraw(i)


func _donate(id: String, a: int) -> void:
	Game.donate(id, mini(a, Content.WORKS[id]["cost"] - Game.work_progress(id)))


func _vault_panel(with_chart: bool, dock := false) -> Control:
	var box := _vbox(4)
	var row: Container = _hbox(8) if dock else _flow(8)
	if not dock:
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_END
	var bal: float = Game.s["vault"]
	row.add_child(_label(Loc.p("Cofre da vila: %s moedas. ", "Village vault: %s coins. ") % _fmt(bal) + _vault_fact(), 16, Color("f4e4c4") if dock else INK, false))
	if dock:
		row.add_child(_spacer())
	for a in [10, 25]:
		var b := _button(Loc.p("Guardar %d", "Save %d") % a, _keeper_act.bind("save", Game.vault_deposit.bind(a)) if dock else _vault_put.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	var w := _button(Loc.p("Tirar tudo", "Take all"), _keeper_act.bind("take", func() -> bool: return Game.vault_withdraw(Game.vault_whole())) if dock else _vault_take_all, false, 0)
	w.disabled = Game.vault_whole() <= 0
	row.add_child(w)
	box.add_child(row)
	if with_chart:
		if dock:
			var cp := _panel()
			cp.add_theme_stylebox_override("panel", _box(Color("fbe9c6", 0.95), ACCENT, 8, 2, 4))
			var ch := VaultChart.new()
			ch.custom_minimum_size.y = 88
			cp.add_child(ch)
			box.add_child(cp)
		else:
			box.add_child(VaultChart.new())
	return box


func _vault_put(a: int) -> void:
	Game.vault_deposit(a)


func _vault_take_all() -> void:
	Game.vault_withdraw(Game.vault_whole())


func _screen_waiting() -> void:
	var p := _panel()
	var v := _vbox(12)
	p.add_child(v)
	v.add_child(_label(Loc.p("O mar descansa.", "The sea rests."), 28))
	wait_label = _label(_wait_text(), 20)
	v.add_child(wait_label)
	v.add_child(_label(Loc.p("Quando a temporada abre, os sete dias ficam à sua espera e você joga no seu ritmo.", "When the season opens, all seven days wait for you and you play at your own pace."), 15, MUTED))
	_center(p, 760)


# ---------- epilogue ----------

func _continue_story() -> void:
	Game.continue_story()
	_render()


func _screen_epilogue() -> void:
	var end: Dictionary = Content.ENDINGS[Game.ending_key()]
	var p := _panel()
	_mount(p)
	var h := _cols(16)
	p.add_child(h)
	var left := _vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(left)
	left.add_child(_label(Loc.s(end["title"]), 30, ACCENT_DARK))
	left.add_child(_label(Loc.s(end["text"]), 17))
	left.add_child(_label(Loc.p("Moedas finais: %d   Confiança: %d/10", "Final coins: %d   Trust: %d/10") % [Game.s["cash"], Game.s["trust"]], 16, MUTED))
	left.add_child(_label(Loc.p("Caderno do Farol: %d de %d ideias vividas, %d vistas. É um registro do que você viu, separado das moedas.",
		"Lighthouse Notebook: %d of %d ideas lived, %d seen. It records what you met, apart from your coins.") % [Game.concepts_lived(), Content.CONCEPTS.size(), Game.concepts_seen()], 15, INK))
	var built: Array = Game.works_built()
	var names: Array = []
	for id in built:
		names.append(Loc.s(Content.WORKS[id]["name"]))
	left.add_child(_label(Loc.p("Obras da vila reconstruídas: %s", "Village works rebuilt: %s") % (", ".join(names) if not names.is_empty() else Loc.p("nenhuma", "none")), 15, INK))
	left.add_child(_label(_marks_text(), 15, INK))
	var cv := _vbox(2)
	cv.name = "ChoicesSummary"
	cv.add_child(_label(Loc.p("O que você escolheu", "What you chose"), 16, ACCENT_DARK))
	for line in Game.choices_summary():
		cv.add_child(_label("• " + Loc.s(line), 14, INK))
	left.add_child(cv)
	if Chain.backend == "testnet" and Game.chapter() == 1:   # the marks are recorded once, for the week played on chain
		left.add_child(_share_box())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 120 if compact else 0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var mv := _vbox(3)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(mv)
	mv.add_child(_label(Loc.p("O que a loja lembra", "What the shop remembers"), 18))
	for m in Game.memories():
		mv.add_child(_label("• " + m, 16, MUTED))
	mv.add_child(_menu_gap(18))   # room under the last line
	left.add_child(scroll)
	var right := _vbox(6)
	right.custom_minimum_size.x = 0 if compact else 470
	h.add_child(right)
	right.add_child(_label(Loc.p("A vila", "The village"), 18))
	for vid in Content.VILLAGERS:
		var row := _hbox(8)
		var rel: int = Game.s["rel"][vid]
		row.add_child(Portrait.new(Content.VILLAGERS[vid]["color"], 2 if rel >= 4 else (0 if rel <= 1 else 1), 54))
		row.add_child(_label(Game.villager_fate(vid), 16))
		right.add_child(row)
	right.add_child(_spacer())
	var foot := _hbox()
	if Game.can_continue():
		var go := _button(Loc.p("O Farol continua", "The lighthouse goes on"), _continue_story, true, 240)
		go.name = "ContinueStory"
		foot.add_child(go)
	foot.add_child(_button(Loc.p("Nova temporada", "New season"), _new_season, Game.can_continue() == false, 200))
	foot.add_child(_button(Loc.p("Início", "Home"), Game.go_title, false, 120))
	right.add_child(foot)
