class_name ShopLayers
extends RefCounted
## The shop room built from layers (assets/shop/, T-056): an empty shell plus furniture and objects, composed into
## one picture (so the shelf focus zoom keeps working on a single texture). The ceiling lantern is not baked in: it is
## its own layer so the decoration can hang behind it. Positions and order live in assets/shop/layout.json
## (1920x1080 design space).
const DIR := "res://assets/shop/"
const SHELL := "res://assets/shop/shell.webp"
static var _layout: Dictionary = {}
static var _cache: Texture2D = null


static func layout() -> Dictionary:
	if _layout.is_empty():
		var f := FileAccess.open(DIR + "layout.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_layout = parsed
	return _layout


static func order() -> Array:
	return Array(layout().get("_order", []))


static func top() -> Array:
	return Array(layout().get("_top", []))


static func _art(id: String) -> String:
	return DIR + String(layout().get(id, {}).get("art", id)) + ".png"


## True when the shell and every layer in the layout exist (otherwise the game keeps the old painted shop).
static func available() -> bool:
	if not ResourceLoader.exists(SHELL):
		return false
	var ids := order() + top()
	if ids.is_empty():
		return false
	for id in ids:
		if not layout().has(id) or not ResourceLoader.exists(_art(id)):
			return false
	return true


static func _image(path: String) -> Image:
	var im: Image = (load(path) as Texture2D).get_image()
	im.convert(Image.FORMAT_RGBA8)
	return im


static func _rect(id: String) -> Rect2:
	var l: Dictionary = layout()[id]
	return Rect2(l["x"], l["y"], l["w"], l["h"])


## The empty shell with the furniture and objects drawn over it, bottom to top. No lantern, no decoration.
static func compose() -> Texture2D:
	if _cache != null:
		return _cache
	if not available():
		return null
	var room := _image(SHELL)
	for id in order():
		var r := _rect(id)
		var piece := _image(_art(id))
		if piece.get_width() != int(r.size.x) or piece.get_height() != int(r.size.y):
			piece.resize(int(r.size.x), int(r.size.y), Image.INTERPOLATE_LANCZOS)
		room.blend_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(r.position))
	_cache = ImageTexture.create_from_image(room)
	return _cache


static func lantern_rect() -> Rect2:
	return _rect("lantern_ceiling")


static func lantern_texture() -> Texture2D:
	return load(_art("lantern_ceiling")) as Texture2D
