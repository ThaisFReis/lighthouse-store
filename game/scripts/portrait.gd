class_name Portrait
extends Control
## A simple round-faced villager portrait; each villager has their own colour.

var tint := Color("d98c5f")
var mood := 1   # 0 cold, 1 neutral, 2 warm


func _init(c: Color = Color("d98c5f"), m: int = 1, px: int = 96) -> void:
	tint = c
	mood = m
	custom_minimum_size = Vector2(px, px)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ink := Color("3a2c24")
	# shoulders
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.1, h), Vector2(w * 0.18, h * 0.74), Vector2(w * 0.82, h * 0.74), Vector2(w * 0.9, h)]), tint.darkened(0.15))
	# head
	draw_circle(Vector2(w * 0.5, h * 0.42), w * 0.28, Color("f1cfa9"))
	# hair cap
	draw_arc(Vector2(w * 0.5, h * 0.42), w * 0.28, PI, TAU, 24, tint.darkened(0.4), w * 0.1)
	# eyes
	draw_circle(Vector2(w * 0.4, h * 0.42), w * 0.025, ink)
	draw_circle(Vector2(w * 0.6, h * 0.42), w * 0.025, ink)
	# mouth by mood
	match mood:
		0:
			draw_line(Vector2(w * 0.42, h * 0.56), Vector2(w * 0.58, h * 0.56), ink, 2.0)
		1:
			draw_arc(Vector2(w * 0.5, h * 0.52), w * 0.09, 0.3, PI - 0.3, 12, ink, 2.0)
		2:
			draw_arc(Vector2(w * 0.5, h * 0.5), w * 0.12, 0.2, PI - 0.2, 14, ink, 2.0)
