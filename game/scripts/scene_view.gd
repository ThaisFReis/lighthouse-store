class_name SceneView
extends Control
## The lighthouse coast, drawn in code. The sky follows the phase of the day.

var k := 0.0            # 0 dawn, 0.5 afternoon, 1 night (smoothed)
var target := 0.0
var t := 0.0
var stars: Array = []
var clouds: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the strip animates every frame, so it must not run while it is hidden (most screens)
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 45:
		stars.append(Vector3(rng.randf(), rng.randf() * 0.5, rng.randf_range(0.8, 2.0)))
	for i in 4:
		clouds.append(Vector3(rng.randf(), rng.randf_range(0.1, 0.35), rng.randf_range(0.6, 1.3)))


func set_phase(phase: String) -> void:
	match phase:
		"morning": target = 0.0
		"afternoon": target = 0.5
		"night", "summary", "waiting": target = 1.0
		"epilogue": target = 0.15
		_: target = 0.25


func snap() -> void:
	k = target


func _process(delta: float) -> void:
	t += delta
	k = move_toward(k, target, delta * 0.6)
	queue_redraw()


func _night() -> float:
	return clampf((k - 0.5) / 0.5, 0.0, 1.0)


func _sky(top: bool) -> Color:
	var morning := Color("eba98a") if top else Color("f8dfb0")
	var noon := Color("86c3e6") if top else Color("e3f1f1")
	var night := Color("141a36") if top else Color("2e3d6b")
	if k < 0.5:
		return morning.lerp(noon, k / 0.5)
	return noon.lerp(night, (k - 0.5) / 0.5)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var n := _night()
	# sky
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([_sky(true), _sky(true), _sky(false), _sky(false)]))
	# stars
	for st in stars:
		var twinkle := 0.6 + 0.4 * sin(t * 2.0 + st.x * 40.0)
		draw_circle(Vector2(st.x * w, st.y * h), st.z, Color(1, 1, 0.9, n * twinkle))
	# sun and moon
	var sun_a := 1.0 - n
	draw_circle(Vector2(w * 0.18, h * (0.32 - 0.1 * clampf(k * 2.0, 0, 1))), 26, Color(1.0, 0.92, 0.62, sun_a))
	draw_circle(Vector2(w * 0.18, h * 0.24), 22, Color(0.95, 0.95, 0.85, n))
	draw_circle(Vector2(w * 0.18 + 8, h * 0.24 - 4), 20, _sky(true).lerp(_sky(false), 0.3) * Color(1, 1, 1, n))
	# clouds
	for c in clouds:
		var cx := fmod(c.x * w + t * 8.0 * c.z, w + 200.0) - 100.0
		var col := Color(1, 1, 1, 0.55 * (1.0 - n * 0.7))
		draw_circle(Vector2(cx, c.y * h), 22, col)
		draw_circle(Vector2(cx + 26, c.y * h + 4), 18, col)
		draw_circle(Vector2(cx - 24, c.y * h + 6), 16, col)
	# sea
	var sea_top := Color("5b9bb0").lerp(Color("1d2c50"), n)
	var sea_bot := Color("3a7791").lerp(Color("131f3b"), n)
	var horizon := h * 0.64
	draw_polygon(PackedVector2Array([Vector2(0, horizon), Vector2(w, horizon), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([sea_top, sea_top, sea_bot, sea_bot]))
	for row in 5:
		var y0 := horizon + 10 + row * ((h - horizon) / 5.0)
		var pts := PackedVector2Array()
		for i in range(0, int(w) + 16, 16):
			pts.append(Vector2(i, y0 + sin(i * 0.03 + t * 1.2 + row) * 2.5))
		draw_polyline(pts, Color(1, 1, 1, 0.16 - 0.08 * n), 1.5)
	# boat
	var by := h * 0.76 + sin(t * 1.1) * 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.26, by), Vector2(w * 0.32, by), Vector2(w * 0.31, by + 9), Vector2(w * 0.27, by + 9)]), Color("5a3a2a"))
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.29, by - 28), Vector2(w * 0.29, by - 2), Vector2(w * 0.325, by - 2)]), Color("f3ead6").darkened(0.5 * n))
	# cliff
	var rock := Color("7b6a5a").lerp(Color("2a2430"), n)
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.5, h), Vector2(w * 0.54, h * 0.82), Vector2(w * 0.6, h * 0.7), Vector2(w * 0.78, h * 0.65),
		Vector2(w, h * 0.62), Vector2(w, h)]), rock)
	# the shop
	var sx := w * 0.66
	var sy := h * 0.66
	var wall := Color("dcb88c").lerp(Color("5f5048"), n)
	draw_rect(Rect2(sx, sy - 58, 124, 58), wall)
	draw_colored_polygon(PackedVector2Array([Vector2(sx - 10, sy - 58), Vector2(sx + 62, sy - 98), Vector2(sx + 134, sy - 58)]), Color("93503d").lerp(Color("3a2530"), n))
	draw_rect(Rect2(sx + 12, sy - 44, 34, 28), Color("a9cfe0").lerp(Color("ffd27a"), n))
	draw_rect(Rect2(sx + 12, sy - 44, 34, 28), Color("3a2c24"), false, 2.0)
	draw_rect(Rect2(sx + 80, sy - 40, 26, 40), Color("6a432f"))
	if n > 0.01:
		draw_circle(Vector2(sx + 29, sy - 30), 40, Color(1.0, 0.8, 0.4, 0.14 * n))
	draw_rect(Rect2(sx + 52, sy - 88, 12, 16), Color("6a4a3a"))
	# the lighthouse
	var lx := w * 0.9
	var top_y := h * 0.18
	var base_y := h * 0.64
	var bands := 4
	for i in bands:
		var f0 := float(i) / bands
		var f1 := float(i + 1) / bands
		var y0 := lerpf(base_y, top_y, f0)
		var y1 := lerpf(base_y, top_y, f1)
		var w0 := lerpf(46.0, 28.0, f0)
		var w1 := lerpf(46.0, 28.0, f1)
		var col := (Color("f4efe6") if i % 2 == 0 else Color("c4503f")).lerp(Color("2a2430"), n * 0.55)
		draw_colored_polygon(PackedVector2Array([Vector2(lx - w0 / 2, y0), Vector2(lx + w0 / 2, y0), Vector2(lx + w1 / 2, y1), Vector2(lx - w1 / 2, y1)]), col)
	draw_rect(Rect2(lx - 22, top_y - 6, 44, 6), Color("3a2c24"))
	var lamp := Color("cde5ee").lerp(Color("fff0a8"), n)
	draw_rect(Rect2(lx - 12, top_y - 26, 24, 20), lamp)
	draw_colored_polygon(PackedVector2Array([Vector2(lx - 17, top_y - 26), Vector2(lx, top_y - 42), Vector2(lx + 17, top_y - 26)]), Color("93503d"))
	# the beam
	if n > 0.01:
		var lamp_pos := Vector2(lx, top_y - 16)
		var sweep := sin(t * 0.7) * 70.0
		var far_a := Color(1.0, 0.94, 0.62, 0.0)
		var near_a := Color(1.0, 0.94, 0.62, 0.26 * n)
		draw_polygon(PackedVector2Array([lamp_pos, Vector2(lamp_pos.x - 760, lamp_pos.y - 70 + sweep), Vector2(lamp_pos.x - 760, lamp_pos.y + 30 + sweep)]),
			PackedColorArray([near_a, far_a, far_a]))
		draw_circle(lamp_pos, 34, Color(1.0, 0.92, 0.55, 0.18 * n))
	# soft shade at the top for the bar
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 70), Vector2(0, 70)]),
		PackedColorArray([Color(0, 0, 0, 0.38), Color(0, 0, 0, 0.38), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
