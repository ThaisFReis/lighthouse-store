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
	add_child(content)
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
	scene_view.visible = ph != "title" and ph != "prologue"
	if ph == "title" or ph == "prologue":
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
	stock_strip.visible = ph in ["morning", "afternoon", "broker", "night", "summary"]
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
	_refresh_chrome()
	_clear(content)
	wait_label = null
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


func _screen_morning() -> void:
	var v := _vbox(8)
	_mount(v)
	var banner := _panel()
	banner.add_theme_stylebox_override("panel", _box(Color("fbe9c6"), ACCENT, 12, 2, 10))
	var brow := _cols(16)
	brow.add_child(_label(_omen_line(), 16, INK))
	brow.add_child(_vault_panel(false))
	banner.add_child(brow)
	v.add_child(banner)
	v.add_child(_works_panel())
	v.add_child(_term_panel())
	if Game.s["day"] == 1:
		v.add_child(_label(Loc.p("Como jogar: de manhã compre no fornecedor e escolha a vitrine; à tarde atenda os clientes; à noite decida. Cada escolha custa algo.",
			"How to play: in the morning buy from the supplier and pick the display; in the afternoon serve customers; at night decide. Every choice costs something."), 15, PAPER))
	var cols := _cols(12)
	cols.size_flags_vertical = Control.SIZE_FILL if compact else Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	# supplier
	var sup := _panel()
	sup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sv := _vbox(6)
	sup.add_child(sv)
	sv.add_child(_label(Loc.p("Fornecedor", "Supplier"), 22))
	for g in Content.GOODS:
		var row := _hbox(8)
		row.add_child(GoodIcon.new(g, 34))
		var nm := _label(_cap(Content.good_name(g, 2)), 17, INK, false)
		nm.custom_minimum_size.x = 96 if compact else 150
		row.add_child(nm)
		var scarce: bool = g == Game.scarce_good()
		row.add_child(_label(Loc.p("%s moedas · restam %d", "%s coins · %d left") % [_fmt(Game.supplier_price(g)), Game.supplier_left(g)], 15, WARN_RED if scarce else MUTED, false))
		row.add_child(_spacer())
		for n in [1, 3]:
			var b := _button("+%d" % n, Game.buy.bind(g, n))
			b.custom_minimum_size = Vector2(52, 36)
			b.disabled = Game.supplier_left(g) < n or Game.supplier_cost(g, n) > Game.s["cash"]
			row.add_child(b)
		sv.add_child(row)
	cols.add_child(sup)
	# window display
	var win := _panel()
	win.custom_minimum_size.x = 0 if compact else 440
	var wv := _vbox(6)
	win.add_child(wv)
	wv.add_child(_label(Loc.p("Vitrine (escolha 2)", "Window display (pick 2)"), 20))
	var grid := _flow(6)
	for g in Content.GOODS:
		var on: bool = g in Game.s["display"]
		var b := _button(_cap(Content.good_name(g, 2)), _toggle_display.bind(g), on, 0)
		b.add_theme_font_size_override("font_size", 14)
		grid.add_child(b)
	wv.add_child(grid)
	wv.add_child(_label(Loc.p("Seus preços de venda", "Your selling prices"), 20))
	for g in Content.GOODS:
		var pr := _flow(6)
		var pn := _label(_cap(Content.good_name(g, 2)), 15, INK, false)
		pn.custom_minimum_size.x = 92
		pr.add_child(pn)
		var fl := Game.price_floor(g)
		var ceil_p := maxi(Game.market_price(g), fl)
		var ask := Game.get_ask(g)
		var minus := _button("−", _change_ask.bind(g, -1), false, 0)
		minus.custom_minimum_size = Vector2(34, 32)
		minus.disabled = ask <= fl
		var plus := _button("+", _change_ask.bind(g, 1), false, 0)
		plus.custom_minimum_size = Vector2(34, 32)
		plus.disabled = ask >= ceil_p
		var val := _label(str(ask), 17, INK, false)
		val.custom_minimum_size.x = 30
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pr.add_child(minus)
		pr.add_child(val)
		pr.add_child(plus)
		pr.add_child(_label(Loc.p("custo %s · mercado %d", "cost %s · market %d") % [_fmt(Game.avg_cost(g) if Game.s["stock"][g] > 0 else float(Content.BUY_PRICE[g])), Game.market_price(g)], 13, MUTED, false))
		wv.add_child(pr)
	cols.add_child(win)
	var foot := _hbox()
	foot.add_child(_spacer())
	foot.add_child(_button(Loc.p("Abrir a loja", "Open the shop"), Game.open_shop, true, 220))
	v.add_child(foot)


func _change_ask(g: String, delta: int) -> void:
	Game.set_ask(g, Game.get_ask(g) + delta)


func _toggle_display(g: String) -> void:
	var d: Array = Game.s["display"].duplicate()
	if g in d:
		if d.size() > 1:
			d.erase(g)
	else:
		d.append(g)
		if d.size() > 2:
			d.pop_front()
	Game.set_display(d)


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
	v.add_child(_label(Loc.p("Cofre a prazo (%d dias, %.1f%% ao dia; sair antes devolve o principal e manda o rendimento para as obras)",
		"Term vault (%d days, %.1f%% a day; leaving early returns the principal and sends the yield to the works)") % [Content.TERM_DAYS, Content.TERM_RATE * 100.0], 15, INK))
	var row := _flow(8)
	for a in [10, 25]:
		var b := _button(Loc.p("Trancar %d", "Lock %d") % a, _term_put.bind(a), false, 0)
		b.disabled = Game.s["cash"] < a
		row.add_child(b)
	v.add_child(row)
	for i in Game.s["terms"].size():
		var tm: Dictionary = Game.s["terms"][i]
		var r := _flow(8)
		r.add_child(_label(Loc.p("%d moedas, dia %d de %d, valendo %.1f", "%d coins, day %d of %d, worth %.1f") % [tm["principal"], tm["age"] + 1, Content.TERM_DAYS, tm["value"]], 14, INK, false))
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
	row.add_child(_label(Loc.p("Cofre da vila (2%% ao dia, sem multa): %.1f moedas", "Village vault (2%% per day, no penalty): %.1f coins") % bal, 16, INK, false))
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
