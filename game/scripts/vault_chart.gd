class_name VaultChart
extends Control
## Line chart of the vault balance against the same money sitting idle (net deposits). Reads Game.s["vault_hist"].

const INK := Color("3a2c24")
const GREEN := Color("5d8a5a")
const GREY := Color("9a8a7a")


func _init() -> void:
	custom_minimum_size = Vector2(0, 120)


func _draw() -> void:
	var hist: Array = Game.s["vault_hist"]
	var font := ThemeDB.fallback_font
	var w := size.x
	var h := size.y
	var left := 8.0
	var bottom := h - 18.0
	draw_line(Vector2(left, bottom), Vector2(w - 4, bottom), GREY, 1.0)
	if hist.size() < 2:
		draw_string(font, Vector2(left, h * 0.5), Loc.p("O gráfico aparece quando houver dias guardados.", "The chart appears once money has been saved for a day."), HORIZONTAL_ALIGNMENT_LEFT, w - 16, 14, GREY)
		return
	var top_val := 1.0
	var low := 1e9
	for p in hist:
		top_val = maxf(top_val, maxf(float(p["vault"]), float(p["plain"])))
		low = minf(low, minf(float(p["vault"]), float(p["plain"])))
	# The axis starts a little below the lowest value so small differences stay visible.
	low = maxf(0.0, low * 0.9)
	top_val = maxf(top_val, low + 1.0)
	var n := hist.size()
	var pts_v := PackedVector2Array()
	var pts_p := PackedVector2Array()
	for i in n:
		var x := left + (w - left - 8.0) * float(i) / float(n - 1)
		pts_v.append(Vector2(x, bottom - (bottom - 6.0) * (float(hist[i]["vault"]) - low) / (top_val - low)))
		pts_p.append(Vector2(x, bottom - (bottom - 6.0) * (float(hist[i]["plain"]) - low) / (top_val - low)))
	draw_polyline(pts_p, GREY, 2.0)
	draw_polyline(pts_v, GREEN, 3.0)
	for i in n:
		draw_circle(pts_v[i], 3.0, GREEN)
	var last: Dictionary = hist[n - 1]
	draw_string(font, Vector2(left, h - 3.0), Loc.p("verde: cofre %s   cinza: o mesmo dinheiro parado %s", "green: vault %s   grey: the same money idle %s") % [_num(float(last["vault"])), _num(float(last["plain"]))], HORIZONTAL_ALIGNMENT_LEFT, w - 16, 13, INK)


func _num(x: float) -> String:
	var s := "%.1f" % x
	return s.replace(".", ",") if Loc.lang == "pt" else s
