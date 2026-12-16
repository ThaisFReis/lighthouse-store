extends PanelContainer
## Debug-only developer panel (SPEC T-001). F1 toggles it. It is never created in release exports.
## Strings are English on purpose: they are not player-facing.

var day_box: SpinBox
var cash_box: SpinBox
var trust_box: SpinBox


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -250
	offset_right = -12
	offset_top = 62
	var v := VBoxContainer.new()
	add_child(v)
	var title := Label.new()
	title.text = "Dev panel (F1)"
	v.add_child(title)
	day_box = _row(v, "Day", 1, Content.DAYS, Game.s["day"], func(x): Game.dev_jump(int(x)))
	cash_box = _row(v, "Coins", 0, 999, Game.s["cash"], func(x): Game.dev_set_cash(int(x)))
	trust_box = _row(v, "Trust", 0, Content.MAX_TRUST, Game.s["trust"], func(x): Game.dev_set_trust(int(x)))
	var works := Button.new()
	works.text = "Fill next work"
	works.pressed.connect(func():
		for id in Content.WORK_ORDER:
			if not Game.work_built(id):
				Game.dev_donate(id, Content.WORKS[id]["cost"])
				break)
	v.add_child(works)
	var skip := Button.new()
	skip.text = "Skip wait (local)"
	skip.pressed.connect(func():
		Chain.skip_wait()
		Game.check_waiting())
	v.add_child(skip)
	Game.changed.connect(_sync)


func _row(parent: Control, label: String, lo: int, hi: int, value: int, on_apply: Callable) -> SpinBox:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 56
	h.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.value = value
	h.add_child(sb)
	var b := Button.new()
	b.text = "Set"
	b.pressed.connect(func(): on_apply.call(sb.value))
	h.add_child(b)
	parent.add_child(h)
	return sb


func _sync() -> void:
	if not visible:
		return
	if not day_box.get_line_edit().has_focus():
		day_box.set_value_no_signal(Game.s["day"])
	if not cash_box.get_line_edit().has_focus():
		cash_box.set_value_no_signal(Game.s["cash"])
	if not trust_box.get_line_edit().has_focus():
		trust_box.set_value_no_signal(Game.s["trust"])


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		visible = not visible
		_sync()
		get_viewport().set_input_as_handled()
