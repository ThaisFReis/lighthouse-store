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
var morning_room := "stock"    # the morning starts in the stock room; the shop is the last step
var _last_phase := ""
var shelf_pick := ""          # the good chosen on the counter, waiting for a shelf slot
var morning_panel := ""       # which object panel is open in the morning ("" = none)
var wood_cache := {}
var top_left: Label
var top_mid: Label
var top_right: Label
var stock_strip: PanelContainer
var stock_row: HBoxContainer
var content: Control
var wait_label: Label
var day_len_choice := 120
var use_testnet_choice := false
var show_details := false
var compact := false
var vw := 1280.0
var offer_unit := 0
var offer_key := ""
var _tick := 0.0


func _ready() -> void:
	if not OS.has_feature("web"):
		DisplayServer.window_set_min_size(Vector2i(960, 540))
	theme = _make_theme()
	RenderingServer.set_default_clear_color(Color("3a2f2c"))
	title_bg = TextureRect.new()
	title_bg.texture = load("res://assets/scenes/title_bg.png")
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
	shop_bg = TextureRect.new()
	shop_bg.texture = load("res://assets/scenes/shop_shelf.webp")
	shop_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shop_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shop_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_bg.visible = false
	add_child(shop_bg)
	stock_bg = TextureRect.new()
	stock_bg.texture = _tex("res://assets/scenes/stock_room.webp")
	stock_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stock_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stock_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stock_bg.visible = false
	add_child(stock_bg)
	scene_view = SceneView.new()
	add_child(scene_view)
	scene_view.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	scene_view.offset_bottom = 230
	_build_top_bar()
	_build_stock_strip()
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
	if OS.has_feature("web"):
		use_testnet_choice = false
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
	content.offset_right = -12 if compact else -36
	stock_strip.offset_top = 116 if compact else 238
	stock_strip.offset_bottom = 156 if compact else 278
	stock_strip.offset_left = 12 if compact else 36
	stock_strip.offset_right = -12 if compact else -36
	var bar: Control = top_left.get_parent()
	bar.offset_left = 10 if compact else 24
	bar.offset_right = -10 if compact else -24
	bar.offset_top = 6 if compact else 10
	top_left.visible = not compact and Game.s.get("phase", "title") != "title"


func _process(delta: float) -> void:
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
	if Game.s["phase"] in ["title", "waiting"]:
		_render()
	elif Chain.backend == "testnet" and Game.s["phase"] in ["summary", "epilogue"]:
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
	th.set_color("font_color", "Label", INK)
	th.set_stylebox("panel", "PanelContainer", _box(Color(PAPER, 0.97), EDGE, 14, 2, 16))
	th.set_stylebox("normal", "Button", _box(PAPER_DARK, EDGE, 10, 2, 10))
	th.set_stylebox("hover", "Button", _box(Color("f0dcae"), ACCENT, 10, 2, 10))
	th.set_stylebox("pressed", "Button", _box(Color("d9c08a"), ACCENT_DARK, 10, 2, 10))
	th.set_stylebox("disabled", "Button", _box(Color("e4dccb"), Color("d3c8b2"), 10, 2, 10))
	th.set_stylebox("focus", "Button", _box(Color.TRANSPARENT, ACCENT, 10, 2, 10))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		th.set_color(c, "Button", INK)
	th.set_color("font_disabled_color", "Button", Color("9a8d7c"))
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


func _label(text: String, size: int = 18, color: Color = INK, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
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
	if primary:
		b.add_theme_stylebox_override("normal", _box(ACCENT, ACCENT_DARK, 10, 2, 10))
		b.add_theme_stylebox_override("hover", _box(Color("e79a4e"), ACCENT_DARK, 10, 2, 10))
		b.add_theme_stylebox_override("pressed", _box(ACCENT_DARK, ACCENT_DARK, 10, 2, 10))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
	return b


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
	b.add_theme_stylebox_override("disabled", _wood_style("pressed", width))
	b.add_theme_font_size_override("font_size", font)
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

func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = 10
	bar.offset_bottom = 54
	add_child(bar)
	top_left = _outlined(Label.new(), 18)
	top_mid = _outlined(Label.new(), 20)
	top_mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_right = _outlined(Label.new(), 20)
	top_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var lang := _button("EN" if Loc.lang == "pt" else "PT", func(): Loc.set_lang("en" if Loc.lang == "pt" else "pt"))
	lang.custom_minimum_size = Vector2(56, 36)
	lang.name = "LangButton"
	var home := _button(Loc.p("Início", "Home"), Game.go_title)
	home.custom_minimum_size = Vector2(90, 36)
	home.name = "HomeButton"
	bar.add_child(top_left)
	bar.add_child(top_mid)
	bar.add_child(top_right)
	bar.add_child(home)
	bar.add_child(lang)


func _build_stock_strip() -> void:
	stock_strip = PanelContainer.new()
	stock_strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	stock_strip.offset_left = 36
	stock_strip.offset_right = -36
	stock_strip.offset_top = 238
	stock_strip.offset_bottom = 278
	stock_strip.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.92), EDGE, 12, 2, 6))
	stock_row = HBoxContainer.new()
	stock_row.add_theme_constant_override("separation", 14)
	stock_strip.add_child(stock_row)
	add_child(stock_strip)


func _refresh_chrome() -> void:
	var ph: String = Game.s["phase"]
	_layout_chrome()
	title_bg.visible = ph == "title"
	prologue_bg.visible = ph == "prologue"
	shop_bg.visible = ph == "morning" and morning_room == "shop"
	stock_bg.visible = ph == "morning" and morning_room == "stock"
	scene_view.visible = not ph in ["title", "prologue", "morning"]
	if ph in ["title", "prologue", "morning"]:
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
	if ph in ["title", "epilogue", "prologue"]:
		top_mid.text = ""
	else:
		top_mid.text = (Loc.p("Dia %d/%d", "Day %d/%d") % [Game.s["day"], Content.DAYS] if compact else Loc.p("Dia %d de %d", "Day %d of %d") % [Game.s["day"], Content.DAYS]) + "  ·  " + phase_names[ph]
	top_right.text = "" if ph in ["title", "prologue"] else (Loc.p("%d moedas · conf. %d/10", "%d coins · trust %d/10") if compact else Loc.p("Moedas %d   Confiança %d/10", "Coins %d   Trust %d/10")) % [Game.s["cash"], Game.s["trust"]]
	top_mid.add_theme_font_size_override("font_size", 15 if compact else 20)
	top_right.add_theme_font_size_override("font_size", 15 if compact else 20)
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
			for st in ["normal", "hover", "pressed", "focus"]:
				lang.remove_theme_stylebox_override(st)
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				lang.remove_theme_color_override(c)
	var home: Button = find_child("HomeButton", true, false)
	if home:
		home.text = Loc.p("Início", "Home")
		home.visible = ph != "title"
	stock_strip.visible = ph in ["afternoon", "broker", "night", "summary"]
	_clear(stock_row)
	if not compact:
		stock_row.add_child(_label(Loc.p("Estoque:", "Stock:"), 16, MUTED, false))
	for g in Content.GOODS:
		var item := _hbox(4)
		item.add_child(GoodIcon.new(g, 22 if compact else 26))
		item.add_child(_label("%s ×%d" % [_cap(Content.good_name(g, 2)).substr(0, 4) if compact else _cap(Content.good_name(g, 2)), Game.s["stock"][g]], 14 if compact else 16, INK, false))
		if Game.s["stock"][g] > 0 and not compact:
			item.add_child(_label(Loc.p("(custo médio %s)", "(avg cost %s)") % _fmt(Game.avg_cost(g)), 13, MUTED, false))
		stock_row.add_child(item)



# ---------- screen routing ----------

func _render() -> void:
	if Game.s["phase"] == "morning" and _last_phase != "morning":
		morning_room = "stock"
	_last_phase = Game.s["phase"]
	_refresh_chrome()
	_clear(content)
	wait_label = null
	if Game.s["phase"] != "morning":
		morning_panel = ""
		shelf_pick = ""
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
	margin.add_theme_constant_override("margin_bottom", 16)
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
	var sub := _outlined(Label.new(), 16)
	sub.text = Loc.p("Uma lojinha cozy numa costa isolada. De dia você vende; de noite, escolhe o que perder.",
		"A cozy little shop on a remote coast. By day you sell; by night you choose what to lose.")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = sign_w
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var go := _vbox(2)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.add_child(_wood_button(Loc.p("Jogar", "Play"), _new_season, 250, 24))
	if Game.has_save() and not use_testnet_choice:
		go.add_child(_wood_button(Loc.p("Continuar", "Continue"), Game.resume, 250, 24))
	go.add_child(_wood_button(Loc.p("Detalhes", "Details") + (" ▴" if show_details else " ▾"), _toggle_details, 250, 24))
	col.add_child(go)
	if show_details:
		var p := _panel()
		p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.94), EDGE, 12, 2, 10))
		var v := _vbox(8)
		p.add_child(v)
		var row := _flow(8)
		row.add_child(_label(Loc.p("Duração do dia do mundo:", "World day length:"), 16, INK, false))
		for opt in [[60, Loc.p("1 min (demo)", "1 min (demo)")], [120, Loc.p("2 min (demo)", "2 min (demo)")], [86400, Loc.p("24 h (real)", "24 h (real)")]]:
			row.add_child(_button(opt[1], _set_len.bind(opt[0]), day_len_choice == opt[0]))
		v.add_child(row)
		var src := _flow(8)
		src.add_child(_label(Loc.p("Relógio do mundo:", "World clock:"), 16, INK, false))
		src.add_child(_button(Loc.p("Local (simulado)", "Local (simulated)"), _set_source.bind(false), not use_testnet_choice))
		var tb := _button("Stellar testnet", _set_source.bind(true), use_testnet_choice)
		tb.disabled = not Chain.web_ready
		src.add_child(tb)
		if not Chain.web_ready:
			src.add_child(_label(Loc.p("(só na versão web, com o contrato publicado)", "(web build only, with the contract published)"), 14, MUTED, false))
		v.add_child(src)
		if use_testnet_choice:
			var err := Chain.web_error()
			var info := Loc.p("Contrato: ", "Contract: ") + str(Chain.web.get("contract", "?")) + "  ·  " + Loc.p("dia do mundo ", "world day ") + str(Chain.world_day())
			v.add_child(_label(info + ("\n" + err if err != "" else ""), 13, WARN_RED if err != "" else MUTED))
		p.custom_minimum_size.x = sign_w
		col.add_child(p)
	var note := _outlined(Label.new(), 13)
	note.text = Loc.p("Simulador educativo de lojinha: as moedas e os preços são de brincadeira e não são conselho financeiro.",
		"An educational shop simulator: coins and prices are make-believe and not financial advice.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = sign_w
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)


func _toggle_details() -> void:
	show_details = not show_details
	_render()


func _set_len(n: int) -> void:
	day_len_choice = n
	_render()


func _set_source(testnet: bool) -> void:
	if testnet:
		use_testnet_choice = Chain.use_testnet()
	else:
		use_testnet_choice = false
		Chain.use_local()
	_render()


func _skip_wait() -> void:
	Chain.skip_wait()
	Game.check_waiting()
	_render()


func _cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _new_season() -> void:
	if use_testnet_choice and Chain.backend == "testnet":
		Game.start_testnet_season()
	else:
		Chain.use_local()
		Game.start_season(day_len_choice)
	prologue_page = 0
	Game.show_prologue()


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
	if Game.s["phase"] != "prologue" or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		if _prologue_last():
			Game.end_prologue()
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
	v.add_child(_label(Loc.s(page["title"]), 24, Color("ffd9a0")))
	v.add_child(_label(Loc.s(page["text"]), 16 if compact else 20, cream))
	if last:
		v.add_child(_label(Loc.p("Como jogar: de manhã compre no fornecedor e escolha a vitrine; à tarde atenda os clientes e negocie o preço; à noite decida. Cada escolha custa algo. Moradores simulados reconstroem a vila um pouco por dia; as moedas que você doar às obras aceleram o trabalho, mas saem do seu caixa.",
			"How to play: in the morning buy from the supplier and pick the display; in the afternoon serve customers and haggle; at night decide. Every choice costs something. Simulated villagers rebuild the village a little each day; coins you donate to the works speed things up, but come out of your cash."), 14 if compact else 15, dim))
	var row := _hbox(10)
	v.add_child(row)
	row.add_child(_label("%d / %d" % [prologue_page + 1, pages.size()], 14, dim, false))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	if prologue_page > 0:
		row.add_child(_wood_button(Loc.p("Voltar", "Back"), _prologue_back, 130, 20))
	if Game.can_skip_prologue() and not last:
		row.add_child(_wood_button(Loc.p("Pular", "Skip"), Game.skip_prologue, 130, 20))
	if last:
		row.add_child(_wood_button(Loc.p("Abrir o armazém", "Open the store"), Game.end_prologue, 260, 22))
	else:
		row.add_child(_wood_button(Loc.p("Continuar", "Continue"), _prologue_next, 190, 20))


# ---------- morning ----------

func _omen_line() -> String:
	var sc := Game.scarce_good()
	var day: int = Game.s["day"]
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


func _shop_xf() -> Array:
	var vr := get_viewport_rect().size
	var k := maxf(vr.x / 1920.0, vr.y / 1080.0)
	return [k, Vector2((vr.x - 1920.0 * k) / 2.0, (vr.y - 1080.0 * k) / 2.0)]


func _place(ctrl: Control, r: Rect2) -> void:
	var xf := _shop_xf()
	var k: float = xf[0]
	var off: Vector2 = xf[1]
	ctrl.position = off + r.position * k
	ctrl.size = r.size * k


func _tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _screen_morning() -> void:
	var vr := get_viewport_rect().size
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stage)
	var in_stock := morning_room == "stock"
	if in_stock:
		for o in STOCK_OBJECTS:
			_hotspot(stage, "", o[1], Loc.p(o[2], o[3]), _open_morning_panel.bind(o[0]), o[0])
		_hotspot(stage, "", STOCK_DOOR, Loc.p("Loja", "Shop"), _go_room.bind("shop"), "door")
	else:
		_build_shelf(stage)
		_hotspot(stage, "", STOCK_DOOR, Loc.p("Estoque", "Stock room"), _go_room.bind("stock"), "door")
		for i in Content.GOODS.size():
			var card := _good_card(Content.GOODS[i])
			_place(card, Rect2(440 + i * 262, 722, 252, 214))
			stage.add_child(card)
		var open_btn := _wood_button(Loc.p("Abrir a loja", "Open the shop"), Game.open_shop, 260, 22)
		open_btn.position = Vector2(vr.x / 2.0 - 130.0, vr.y - 66.0)
		stage.add_child(open_btn)
	# the omen of the day and how to play this room
	var banner := _panel()
	banner.add_theme_stylebox_override("panel", _box(Color("fbe9c6", 0.96), ACCENT, 12, 2, 8))
	banner.add_child(_label(_omen_line(), 15, INK))
	_place(banner, Rect2(480, 84, 960, 70))
	stage.add_child(banner)
	var how := _outlined(Label.new(), 14)
	if in_stock:
		how.text = Loc.p("Como jogar: de manhã arrume tudo no estoque: compre no Fornecedor, cuide do dinheiro nos cofres e na Obra e anote no Caderno. Depois passe pela porta para arrumar a vitrine e abrir a loja.",
			"How to play: in the morning set everything up in the stock room: buy from the Supplier, look after your money in the vaults and the Works, and write in the Notebook. Then go through the door to arrange the shelf and open the shop.")
	else:
		how.text = Loc.p("Escolha um produto na bancada e clique numa vaga da estante. Clique num item da estante para tirá-lo. Só o que está na estante é vendido. Falta algo? A porta leva ao estoque.",
			"Pick a good on the counter, then click a shelf slot. Click a shelf item to take it off. Only what is on the shelf is sold. Need something? The door leads to the stock room.")
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(how, Rect2(400, 204, 1120, 70))
	stage.add_child(how)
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


func _go_room(room: String) -> void:
	morning_room = room
	morning_panel = ""
	shelf_pick = ""
	_render()


## The goods on the shelf, then one button per slot on top of them.
func _build_shelf(stage: Control) -> void:
	for i in Content.SHELF_SLOTS:
		var g: String = Game.s["shelf"][i]
		var r: Rect2 = SHELF_RECTS[i]
		if g != "":
			var tex: Texture2D = load("res://assets/goods/%s.png" % g)
			var sc := minf(0.4, minf(r.size.x * 0.6 / tex.get_width(), r.size.y * 0.6 / tex.get_height()))
			var item := TextureRect.new()
			item.texture = tex
			item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			item.stretch_mode = TextureRect.STRETCH_SCALE
			item.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sz := Vector2(tex.get_width(), tex.get_height()) * sc
			_place(item, Rect2(r.position.x + (r.size.x - sz.x) / 2.0, r.position.y + r.size.y - sz.y + 2.0, sz.x, sz.y))
			stage.add_child(item)
		var slot := Button.new()
		slot.focus_mode = Control.FOCUS_NONE
		var lit := shelf_pick != ""
		var calm := _box(Color(1, 0.85, 0.5, 0.10 if lit else 0.0), Color("ffd9a0", 0.55) if lit else Color.TRANSPARENT, 6, 2 if lit else 0, 0)
		var hot := _box(Color(1, 0.85, 0.5, 0.22), Color("ffd9a0"), 6, 2, 0)
		for st in ["normal", "pressed", "focus"]:
			slot.add_theme_stylebox_override(st, calm)
		slot.add_theme_stylebox_override("hover", hot)
		if shelf_pick != "":
			slot.tooltip_text = Loc.p("Pôr o produto escolhido aqui", "Put the chosen good here")
		elif g != "":
			slot.tooltip_text = Loc.p("Tirar da estante", "Take off the shelf")
		slot.pressed.connect(_slot_pressed.bind(i))
		_place(slot, r)
		stage.add_child(slot)


func _good_card(g: String) -> PanelContainer:
	var free: int = int(Game.s["stock"][g]) - Game.shelf_count(g)
	var picked: bool = shelf_pick == g
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.clip_contents = true
	p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.96), ACCENT if picked else EDGE, 10, 4 if picked else 2, 5))
	p.tooltip_text = Loc.p("Clique e depois escolha uma vaga na estante", "Click, then choose a slot on the shelf") if free > 0 else Loc.p("Sem unidades livres: compre no fornecedor", "No free units: buy at the supplier")
	if free <= 0:
		p.modulate = Color(1, 1, 1, 0.78)
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_pick_good(g))
	var v := _vbox(2)
	p.add_child(v)
	var top := _hbox(6)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/goods/%s.png" % g)
	tr.custom_minimum_size = Vector2(46, 40)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(tr)
	var nm := _label(_cap(Content.GOOD[g]["scarce"][Loc.lang]), 15, INK, false)   # the short name
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.custom_minimum_size.x = 10
	top.add_child(nm)
	v.add_child(top)
	v.add_child(_label(Loc.p("Estante %d · Estoque %d", "Shelf %d · Stock %d") % [Game.shelf_count(g), Game.s["stock"][g]], 12, MUTED, false))
	var pr := _hbox(4)
	pr.alignment = BoxContainer.ALIGNMENT_CENTER
	var fl := Game.price_floor(g)
	var ceil_p := maxi(Game.market_price(g), fl)
	var ask := Game.get_ask(g)
	var minus := _button("−", _change_ask.bind(g, -1), false, 0)
	minus.custom_minimum_size = Vector2(30, 28)
	minus.disabled = ask <= fl
	var plus := _button("+", _change_ask.bind(g, 1), false, 0)
	plus.custom_minimum_size = Vector2(30, 28)
	plus.disabled = ask >= ceil_p
	var val := _label(Loc.p("Preço %d", "Price %d") % ask, 15, INK, false)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pr.add_child(minus)
	pr.add_child(val)
	pr.add_child(plus)
	v.add_child(pr)
	v.add_child(_label(Loc.p("custo %s · mercado %d", "cost %s · market %d") % [_fmt(Game.avg_cost(g) if Game.s["stock"][g] > 0 else float(Content.BUY_PRICE[g])), Game.market_price(g)], 12, MUTED, false))
	return p


func _pick_good(g: String) -> void:
	if int(Game.s["stock"][g]) - Game.shelf_count(g) <= 0:
		shelf_pick = ""
	else:
		shelf_pick = "" if shelf_pick == g else g
	_render()


func _slot_pressed(i: int) -> void:
	if shelf_pick == "":
		Game.take_from_shelf(i)
		return
	var g := shelf_pick
	var same: bool = Game.s["shelf"][i] == g
	if int(Game.s["stock"][g]) - Game.shelf_count(g) <= (0 if same else 1):
		shelf_pick = ""
	if not Game.place_on_shelf(i, g):
		shelf_pick = ""
		_render()


func _open_morning_panel(id: String) -> void:
	morning_panel = id
	shelf_pick = ""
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
		"term": ["Cofre a prazo", "Term vault"], "ledger": ["Caderno do Farol", "Lighthouse notebook"]}
	v.add_child(_label(Loc.p(titles[morning_panel][0], titles[morning_panel][1]), 24, INK, false))
	var inner: Control
	match morning_panel:
		"supplier": inner = _supplier_panel()
		"works": inner = _works_panel()
		"vault": inner = _vault_panel(true)
		"term": inner = _term_panel()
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
	foot.add_child(_wood_button(Loc.p("Fechar", "Close"), _close_morning_panel, 200, 20))
	v.add_child(foot)


func _supplier_panel() -> Control:
	var sup := _vbox(6)
	for g in Content.GOODS:
		var row := _hbox(8)
		row.add_child(GoodIcon.new(g, 34))
		var nm := _label(_cap(Content.good_name(g, 2)), 17, INK, false)
		nm.custom_minimum_size.x = 120
		row.add_child(nm)
		var scarce: bool = g == Game.scarce_good()
		row.add_child(_label(Loc.p("%s moedas · restam %d · você tem %d", "%s coins · %d left · you have %d") % [_fmt(Game.supplier_price(g)), Game.supplier_left(g), Game.s["stock"][g]], 15, WARN_RED if scarce else MUTED, false))
		row.add_child(_spacer())
		for n in [1, 3]:
			var b := _button("+%d" % n, Game.buy.bind(g, n))
			b.custom_minimum_size = Vector2(52, 36)
			b.disabled = Game.supplier_left(g) < n or Game.supplier_cost(g, n) > Game.s["cash"]
			row.add_child(b)
		sup.add_child(row)
	return sup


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
		for line in entry["lines"][Loc.lang]:
			nv.add_child(_label(line, 14, INK))
		v.add_child(nb)
	if not any:
		v.add_child(_label(Loc.p("Ainda em branco. As primeiras linhas aparecem depois do primeiro dia.", "Still blank. The first lines appear after the first day."), 16, INK))
	return v


func _change_ask(g: String, delta: int) -> void:
	Game.set_ask(g, Game.get_ask(g) + delta)


# ---------- afternoon ----------

func _screen_afternoon() -> void:
	var v := _vbox(8)
	_mount(v)
	if Game.customers_left():
		_customer_card(v)
	else:
		_market_card(v)


func _customer_card(v: VBoxContainer) -> void:
	var c: Dictionary = Game.current_customer()
	var vil: Dictionary = Content.VILLAGERS[c["v"]]
	var rel: int = Game.s["rel"][c["v"]]
	var p := _panel()
	var h := _cols(18)
	p.add_child(h)
	h.add_child(Portrait.new(vil["color"], 2 if rel >= 4 else (0 if rel <= 1 else 1), 90 if compact else 150))
	var col := _vbox(8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(col)
	col.add_child(_label(Loc.p("Cliente %d de %d", "Customer %d of %d") % [Game.s["cust_idx"] + 1, Game.s["customers"].size()], 14, MUTED))
	col.add_child(_label(Loc.s(vil["name"]) + "   " + Loc.p("Amizade %d/5", "Friendship %d/5") % rel, 22))
	col.add_child(_label("\"" + Game.customer_line(c) + "\"", 19))
	var req := _flow(8)
	req.add_child(GoodIcon.new(c["good"], 34))
	var ask: int = Game.get_ask(c["good"])
	req.add_child(_label(Loc.p("Pede %s. Seu preço: %d por unidade (%d no total).", "Asks for %s. Your price: %d each (%d in total).") % [Content.good_qty(c["good"], c["qty"]), ask, ask * c["qty"]], 17, INK, false))
	col.add_child(req)
	var mood := "●".repeat(c["tries"]) + "○".repeat(Content.NEGOTIATION_TRIES - c["tries"])
	var reply := ""
	if c["reply"] == "almost":
		reply = Loc.p("\"Hmm… está um pouco caro.\"", "\"Hmm... that's a bit steep.\"")
	elif c["reply"] == "no":
		reply = Loc.p("\"Isso é caro demais!\"", "\"That's far too expensive!\"")
	col.add_child(_label(Loc.p("Paciência: %s   %s", "Patience: %s   %s") % [mood, reply], 15, WARN_RED if c["reply"] == "no" else MUTED))
	var can := Game.can_serve(c)
	if not can:
		col.add_child(_label(Loc.p("Você não tem estoque suficiente para este pedido.", "You don't have enough stock for this order."), 15, WARN_RED))
	var fl := Game.price_floor(c["good"])
	if str(Game.s["day"]) + ":" + str(Game.s["cust_idx"]) != offer_key:
		offer_key = str(Game.s["day"]) + ":" + str(Game.s["cust_idx"])
		offer_unit = ask
	offer_unit = clampi(offer_unit, fl, maxi(ask, fl))
	var sl := _cols(10)
	var offer_label := _label(Loc.p("Proposta: %d por unidade", "Offer: %d each") % offer_unit, 16, INK, false)
	offer_label.custom_minimum_size.x = 210
	var slider := HSlider.new()
	slider.min_value = fl
	slider.max_value = maxi(ask, fl + 1)
	slider.step = 1
	slider.value = offer_unit
	slider.editable = can and ask > fl
	slider.custom_minimum_size = Vector2(220, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size.x = 0
	slider.value_changed.connect(func(x):
		offer_unit = int(x)
		offer_label.text = Loc.p("Proposta: %d por unidade", "Offer: %d each") % offer_unit)
	sl.add_child(offer_label)
	sl.add_child(slider)
	col.add_child(sl)
	var btns := _flow(10)
	var b1 := _button(Loc.p("Propor", "Offer"), _propose, true, 150)
	b1.disabled = not can
	btns.add_child(b1)
	btns.add_child(_button(Loc.p("Deixar ir", "Let go"), Game.serve.bind("decline"), false, 130))
	col.add_child(btns)
	v.add_child(p)


func _propose() -> void:
	Game.propose(offer_unit)


func _market_card(v: VBoxContainer) -> void:
	var p := _panel()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pv := _vbox(8)
	p.add_child(pv)
	pv.add_child(_label(Loc.p("Mercado: outras lojas", "Market: other shops"), 22))
	pv.add_child(_label(Loc.p("Ofertas simuladas. Na versão com contrato, elas vêm de outros jogadores pelo order book da Stellar.", "Simulated offers. With the contract version, these come from other players through the Stellar order book."), 14, MUTED))
	for i in Game.s["market"].size():
		var o: Dictionary = Game.s["market"][i]
		var peer: String = Loc.s(Content.PEERS[o["peer"]])
		var row := _hbox(10)
		row.add_child(GoodIcon.new(o["good"], 32))
		var total: int = o["unit"] * o["qty"]
		var text := ""
		if o["kind"] == "sell":
			text = Loc.p("%s vende %s por %d moedas.", "%s sells %s for %d coins.") % [peer, Content.good_qty(o["good"], o["qty"]), total]
		else:
			text = Loc.p("%s compra %s por %d moedas.", "%s buys %s for %d coins.") % [peer, Content.good_qty(o["good"], o["qty"]), total]
		if o["good"] == Game.scarce_good():
			text += "  " + Loc.p("(falta no cais)", "(short at the quay)")
		if o["kind"] == "buy":
			text += "  [" + Loc.p("custo médio %s, %s/un.: %s", "avg cost %s, %s/unit: %s") % [_fmt(Game.avg_cost(o["good"])), _fmt(o["unit"]), _verdict_word(o["good"], o["unit"])] + "]"
		else:
			text += "  [" + Loc.p("%s/un. (fornecedor cobra %s)", "%s/unit (supplier asks %s)") % [_fmt(o["unit"]), _fmt(Game.supplier_price(o["good"]))] + "]"
		row.add_child(_label(text, 16, MUTED if o["done"] else INK))
		var lbl := Loc.p("Aceitar", "Accept") if not o["done"] else Loc.p("Feito", "Done")
		var b := _button(lbl, Game.take_offer.bind(i), false, 110)
		b.disabled = not Game.can_take_offer(o)
		row.add_child(b)
		pv.add_child(row)
	pv.add_child(_spacer())
	var foot := _hbox()
	foot.add_child(_spacer())
	foot.add_child(_button(Loc.p("Esperar a noite", "Wait for night"), Game.end_afternoon, true, 220))
	pv.add_child(foot)
	v.add_child(p)


# ---------- night ----------

func _screen_night() -> void:
	var n: Dictionary = Game.night_def()
	var p := _panel()
	p.add_theme_stylebox_override("panel", _box(Color(0.12, 0.13, 0.22, 0.94), Color("6b78a8"), 14, 2, 16))
	_mount(p)
	var v := _vbox(8)
	p.add_child(v)
	var cream := Color("f3ead6")
	v.add_child(_label(Loc.s(n["title"]), 26, Color("ffd9a0")))
	v.add_child(_label(Game.night_text(), 17, cream))
	if Game.s["night_choice"] == "":
		for c in Game.night_choices():
			var b := _button(c["label"] + "\n" + c["hint"], Game.choose.bind(c["id"]), false, 0)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size = Vector2(0, 52)
			b.disabled = not c["enabled"]
			v.add_child(b)
	else:
		var res := _panel()
		res.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.08), Color("6b78a8"), 10, 1, 12))
		res.add_child(_label(Game.night_result(), 17, cream))
		v.add_child(res)
		v.add_child(_spacer())
		var foot := _hbox()
		foot.add_child(_spacer())
		foot.add_child(_button(Loc.p("Ver o balanço", "See the summary"), Game.to_summary, true, 220))
		v.add_child(foot)


# ---------- summary ----------

func _wait_text() -> String:
	var secs := Chain.seconds_to_next_day()
	var nxt: int = Game.s["day"] + 1
	if Game.s["phase"] == "waiting":
		nxt = Game.s["day"]
	if Chain.world_day() >= nxt:
		return Loc.p("O dia %d do mundo já começou.", "World day %d has begun.") % nxt
	var m := secs / 60
	var h := m / 60
	var when := "%dh %02dmin" % [h, m % 60] if h > 0 else "%d:%02d" % [m, secs % 60]
	return Loc.p("O dia %d do mundo começa em %s.", "World day %d begins in %s.") % [nxt, when]


func _screen_summary() -> void:
	var p := _panel()
	_mount(p)
	var h := _cols(16)
	p.add_child(h)
	var left := _vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(left)
	left.add_child(_label(Loc.p("Balanço do dia %d", "Day %d summary") % Game.s["day"], 24))
	var dc: int = Game.s["cash"] - Game.s["cash_at_dawn"]
	var dt: int = Game.s["trust"] - Game.s["trust_at_dawn"]
	left.add_child(_label(Loc.p("Moedas: %d → %d (%+d)", "Coins: %d → %d (%+d)") % [Game.s["cash_at_dawn"], Game.s["cash"], dc], 18))
	left.add_child(_label(Loc.p("Confiança: %d → %d (%+d)", "Trust: %d → %d (%+d)") % [Game.s["trust_at_dawn"], Game.s["trust"], dt], 18))
	left.add_child(_label(Loc.p("Poder de compra: 100 moedas compravam %s pães no dia 1; hoje compram %s.", "Purchasing power: 100 coins bought %s breads on day 1; today they buy %s.") % [_fmt(Game.power_for(1)), _fmt(Game.power_for(Game.s["day"]))], 15, MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 120 if compact else 0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lv := _vbox(3)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lv)
	for e in Game.s["log"]:
		lv.add_child(_label("• " + Loc.s(e), 15, MUTED))
	left.add_child(scroll)
	left.add_child(_vault_panel(true))
	var right := _vbox(8)
	right.custom_minimum_size.x = 0 if compact else 420
	h.add_child(right)
	var rscroll := ScrollContainer.new()
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscroll.custom_minimum_size.y = 160 if compact else 0
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var info := _vbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.add_child(info)
	right.add_child(rscroll)
	var mem := Game.memory_of_tonight()
	info.add_child(_label(Loc.p("A loja lembra", "The shop remembers"), 20))
	info.add_child(_label(Loc.s(mem) if not mem.is_empty() else "…", 17))
	if Chain.backend == "testnet":
		info.add_child(_label(_readback_text(Game.s["day"]), 15, ACCENT_DARK))
	for entry in Game.notebook_today():
		var nb := _panel()
		nb.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 10, 2, 8))
		var nv := _vbox(3)
		nb.add_child(nv)
		nv.add_child(_label(Loc.s(entry["title"]), 15, ACCENT_DARK))
		for line in entry["lines"][Loc.lang]:
			nv.add_child(_label(line, 14, INK))
		if entry == Content.NOTEBOOK_SCAM["scam_flags"]:
			for fl in Content.BROKER["flags"]:
				nv.add_child(_label("• " + Loc.s(fl), 13, ACCENT_DARK))
		info.add_child(nb)
	if not Game.is_last_day() and show_details:
		var tomorrow: int = Game.s["day"] + 1
		var c := Chain.commitment(tomorrow)
		info.add_child(_label(Loc.p("O sorteio de amanhã já está selado: ", "Tomorrow's draw is already sealed: ") + (c.substr(0, 14) + "…" if c != "" else "?"), 14, MUTED))
	if Game.is_last_day():
		right.add_child(_button(Loc.p("Ver o epílogo", "See the epilogue"), Game.next_day, true, 240))
	elif Game.can_start_next_day():
		right.add_child(_button(Loc.p("Amanhã", "Tomorrow"), Game.next_day, true, 240))
	else:
		wait_label = _label(_wait_text(), 16, INK)
		right.add_child(wait_label)
		right.add_child(_button(Loc.p("Seguir e esperar", "Continue and wait"), Game.next_day, true, 240))
		if Chain.backend == "local":
			right.add_child(_button(Loc.p("Pular a espera (só demo)", "Skip the wait (demo only)"), _skip_wait, false, 240))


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
	if Chain.marks_shared_on_chain() or Game.s.get("marks_shared", false):
		var sm: Dictionary = Chain.marks_summary()
		var n := int(sm.get("players", 0))
		if n > 0:
			box.add_child(_label(Loc.p("Resultado anônimo enviado. Entre %d jogadores que compartilharam: %d%% tinham reserva no dia 3, %d%% usaram o cofre, %d%% caíram no golpe.",
				"Anonymous result sent. Among %d players who shared: %d%% had a reserve on day 3, %d%% used the vault, %d%% fell for the scam.") % [n, 100 * int(sm.get("reserve_3", 0)) / n, 100 * int(sm.get("vault", 0)) / n, 100 * int(sm.get("scam", 0)) / n], 14, INK))
		else:
			box.add_child(_label(Loc.p("Resultado anônimo enviado. Lendo a contagem…", "Anonymous result sent. Reading the count…"), 14, INK))
	else:
		box.add_child(_label(Loc.p("Opcional: enviar estas quatro marcas, sem nome, para a Stellar testnet. Ficam públicas e permanentes, ligadas só a uma chave descartável.",
			"Optional: send these four marks, with no name, to Stellar testnet. They are public and permanent, linked only to a throw-away key."), 13, MUTED))
		box.add_child(_button(Loc.p("Compartilhar meu resultado anônimo", "Share my anonymous result"), Game.share_marks, false, 0))
	return box


func _readback_text(day: int) -> String:
	if Game.season_ended():
		return Loc.p("A temporada do mundo mudou; sua escolha desta noite não foi gravada.", "The world season changed; tonight's choice was not recorded.")
	var st: Dictionary = Chain.choice_stats(day)
	if not st.is_empty():
		return Loc.p("Nesta noite, %d de %d jogadores fizeram a mesma escolha que você.", "Tonight, %d of %d players made the same choice as you.") % [st["same"], st["total"]]
	if Chain.is_recorded_on_chain(day):
		return Loc.p("Sua escolha está na Stellar testnet. Lendo a contagem…", "Your choice is on Stellar testnet. Reading the count…")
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


func _works_panel() -> Control:
	var p := _panel()
	p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.95), EDGE, 12, 2, 8))
	var v := _vbox(4)
	p.add_child(v)
	v.add_child(_label(Loc.p("Obras da vila (moradores simulados somam %d moedas por dia)", "Village works (simulated villagers add %d coins a day)") % Content.VILLAGER_DAILY, 15, INK))
	for id in Content.WORK_ORDER:
		var w: Dictionary = Content.WORKS[id]
		var row := _flow(8)
		var nm := _label(Loc.s(w["name"]), 15, INK, false)
		nm.custom_minimum_size.x = 90
		row.add_child(nm)
		var bar := ProgressBar.new()
		bar.max_value = w["cost"]
		bar.value = Game.work_progress(id)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(90 if compact else 160, 16)
		row.add_child(bar)
		var done := Game.work_built(id)
		row.add_child(_label(Loc.p("pronta", "built") if done else "%d/%d" % [Game.work_progress(id), w["cost"]], 14, ACCENT_DARK if done else MUTED, false))
		row.add_child(_label(Loc.s(w["effect"]), 13, MUTED, false))
		if not done:
			for a in [5, 10]:
				var b := _button(Loc.p("Doar %d", "Give %d") % a, _donate.bind(id, a), false, 0)
				b.disabled = Game.s["cash"] < a
				row.add_child(b)
			var amt := mini(10, Game.pot_room(id))
			var pb := _button(Loc.p("Vaquinha %d", "Pot %d") % amt, _pot_put.bind(id, amt), false, 0)
			pb.disabled = amt <= 0 or Game.s["cash"] < amt
			row.add_child(pb)
		v.add_child(row)
	v.add_child(_label(Loc.p("Vaquinha do farol: as moedas ficam trancadas até o dia %d e contam para a obra. Cada pessoa pode trancar até metade do custo da obra; o resto depende dos moradores. Meta batida: você recebe de volta mais 2%% por dia trancado (um bônus do jogo, não um investimento real). Meta perdida: só o seu dinheiro. Sair antes custa 20%%.",
		"Lighthouse pot: coins stay locked until day %d and count toward the work. Each person may lock up to half of a work's cost; the rest depends on the villagers. Goal met: you get them back plus 2%% per locked day (a game bonus, not a real investment). Goal missed: only your money. Leaving early costs 20%%.") % Content.DAYS, 13, MUTED))
	for i in Game.s["pots"].size():
		var po: Dictionary = Game.s["pots"][i]
		var r := _flow(8)
		r.add_child(_label(Loc.p("Vaquinha: %d moedas em %s (desde o dia %d)", "Pot: %d coins in %s (since day %d)") % [po["amount"], Loc.s(Content.WORKS[po["work"]]["name"]), po["day"]], 14, INK, false))
		r.add_child(_button(Loc.p("Sair (−20%)", "Leave (−20%)"), _pot_out.bind(i), false, 0))
		v.add_child(r)
	return p


func _pot_put(id: String, a: int) -> void:
	Game.pot_contribute(id, mini(a, Game.pot_room(id)))


func _pot_out(i: int) -> void:
	Game.pot_exit(i)


func _term_panel() -> Control:
	var p := _panel()
	p.add_theme_stylebox_override("panel", _box(Color(PAPER, 0.95), EDGE, 12, 2, 8))
	var v := _vbox(4)
	p.add_child(v)
	v.add_child(_label(Loc.p("Cofre a prazo (%d dias, %s%% ao dia; sair antes devolve o principal e manda o rendimento para as obras)",
		"Term vault (%d days, %s%% a day; leaving early returns the principal and sends the yield to the works)") % [Content.TERM_DAYS, _fmt(Content.TERM_RATE * 100.0)], 15, INK))
	var row := _flow(8)
	for a in [10, 25]:
		var b := _button(Loc.p("Trancar %d", "Lock %d") % a, _term_put.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	v.add_child(row)
	for i in Game.s["terms"].size():
		var tm: Dictionary = Game.s["terms"][i]
		var r := _flow(8)
		r.add_child(_label(Loc.p("%d moedas, dia %d de %d, valendo %s", "%d coins, day %d of %d, worth %s") % [tm["principal"], tm["age"] + 1, Content.TERM_DAYS, _fmt(tm["value"])], 14, INK, false))
		r.add_child(_button(Loc.p("Sair antes", "Leave early"), _term_out.bind(i), false, 0))
		v.add_child(r)
	return p


func _term_put(a: int) -> void:
	Game.term_deposit(a)


func _term_out(i: int) -> void:
	Game.term_withdraw(i)


func _donate(id: String, a: int) -> void:
	Game.donate(id, mini(a, Content.WORKS[id]["cost"] - Game.work_progress(id)))


func _vault_panel(with_chart: bool) -> Control:
	var box := _vbox(4)
	var row := _flow(8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_END
	var bal: float = Game.s["vault"]
	row.add_child(_label(Loc.p("Cofre da vila (2%% ao dia, sem multa): %s moedas", "Village vault (2%% per day, no penalty): %s coins") % _fmt(bal), 16, INK, false))
	for a in [10, 25]:
		var b := _button(Loc.p("Guardar %d", "Save %d") % a, _vault_put.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	var w := _button(Loc.p("Tirar tudo", "Take all"), _vault_take_all, false, 0)
	w.disabled = Game.vault_whole() <= 0
	row.add_child(w)
	box.add_child(row)
	if with_chart:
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
	v.add_child(_label(Loc.p("O jogo só avança até o dia atual do mundo. Quem espera encontra o sorteio do dia já revelado.", "You can only play up to the current world day. Those who wait find the day's draw already revealed."), 15, MUTED))
	if Chain.backend == "local":
		v.add_child(_button(Loc.p("Pular a espera (só demo)", "Skip the wait (demo only)"), _skip_wait, false, 260))
	_center(p, 760)


# ---------- epilogue ----------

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
	left.add_child(_label(_marks_text(), 14, INK))
	if Chain.backend == "testnet":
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
		mv.add_child(_label("• " + m, 15, MUTED))
	left.add_child(scroll)
	var right := _vbox(6)
	right.custom_minimum_size.x = 0 if compact else 470
	h.add_child(right)
	right.add_child(_label(Loc.p("A vila", "The village"), 18))
	for vid in Content.VILLAGERS:
		var row := _hbox(8)
		var rel: int = Game.s["rel"][vid]
		row.add_child(Portrait.new(Content.VILLAGERS[vid]["color"], 2 if rel >= 4 else (0 if rel <= 1 else 1), 54))
		row.add_child(_label(Game.villager_fate(vid), 14))
		right.add_child(row)
	right.add_child(_spacer())
	var foot := _hbox()
	foot.add_child(_button(Loc.p("Nova temporada", "New season"), _new_season, true, 200))
	foot.add_child(_button(Loc.p("Início", "Home"), Game.go_title, false, 120))
	right.add_child(foot)
