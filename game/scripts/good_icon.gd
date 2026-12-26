class_name GoodIcon
extends Control
## A small hand-drawn icon for each good, so the prototype needs no art files.

var good := "bread"
var tex: Texture2D = null   # the item's picture; the drawn shape below is only a fallback


func _init(g: String = "bread", px: int = 36) -> void:
	good = g
	var path := "res://assets/goods/%s.png" % g
	if Content.is_piece(g):
		path = "res://assets/decor/%s.png" % g
	if ResourceLoader.exists(path):
		tex = load(path)
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if tex != null:
		# fit the picture inside the box, keeping its proportions
		var k := minf(size.x / tex.get_width(), size.y / tex.get_height())
		var sz := Vector2(tex.get_width(), tex.get_height()) * k
		draw_texture_rect(tex, Rect2((size - sz) / 2.0, sz), false)
		return
	var w := size.x
	var h := size.y
	var ink := Color("3a2c24")
	match good:
		"bread":
			var pts := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				pts.append(Vector2(w * 0.5 + cos(a) * w * 0.44, h * 0.56 + sin(a) * h * 0.28))
			draw_colored_polygon(pts, Content.GOOD["bread"]["color"])
			draw_polyline(pts + PackedVector2Array([pts[0]]), ink, 1.5)
			for i in 3:
				var x := w * (0.34 + 0.16 * i)
				draw_line(Vector2(x, h * 0.42), Vector2(x - w * 0.04, h * 0.6), ink, 1.5)
		"candle":
			draw_rect(Rect2(w * 0.38, h * 0.38, w * 0.24, h * 0.5), Content.GOOD["candle"]["color"])
			draw_rect(Rect2(w * 0.38, h * 0.38, w * 0.24, h * 0.5), ink, false, 1.5)
			draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5, h * 0.1), Vector2(w * 0.58, h * 0.3), Vector2(w * 0.5, h * 0.38), Vector2(w * 0.42, h * 0.3)]), Color("f08a24"))
		"oil":
			draw_rect(Rect2(w * 0.3, h * 0.4, w * 0.4, h * 0.5), Content.GOOD["oil"]["color"])
			draw_rect(Rect2(w * 0.3, h * 0.4, w * 0.4, h * 0.5), ink, false, 1.5)
			draw_rect(Rect2(w * 0.42, h * 0.16, w * 0.16, h * 0.26), Color("e8c777"))
			draw_rect(Rect2(w * 0.42, h * 0.16, w * 0.16, h * 0.26), ink, false, 1.5)
			draw_rect(Rect2(w * 0.4, h * 0.1, w * 0.2, h * 0.08), Color("8a4b3a"))
		"blanket":
			draw_rect(Rect2(w * 0.12, h * 0.28, w * 0.76, h * 0.5), Content.GOOD["blanket"]["color"])
			draw_rect(Rect2(w * 0.12, h * 0.28, w * 0.76, h * 0.5), ink, false, 1.5)
			for i in 3:
				var y := h * (0.4 + 0.12 * i)
				draw_line(Vector2(w * 0.12, y), Vector2(w * 0.88, y), Color("f1e2a6"), 2.0)
		_:
			# provisional icon for the goods of the wider catalogue (DEC-037) until the art stream draws them: a rounded tag in
			# the good's colour with its first letter. Declared as a mock in the README.
			var col: Color = Content.GOOD[good]["color"] if Content.GOOD.has(good) else Color("b8a58a")
			draw_rect(Rect2(w * 0.14, h * 0.14, w * 0.72, h * 0.72), col)
			draw_rect(Rect2(w * 0.14, h * 0.14, w * 0.72, h * 0.72), ink, false, 1.5)
			var name_pt: String = Content.GOOD[good]["pt"][0] if Content.GOOD.has(good) else good
			var f := ThemeDB.fallback_font
			var fs := int(h * 0.46)
			var letter := name_pt.substr(0, 1).to_upper()
			var tw := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2((w - tw) / 2.0, h * 0.66), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
