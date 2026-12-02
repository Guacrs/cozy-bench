extends Control

## Gadget picture for a select-screen card. Repaired gadgets show powered on.

const Paint = preload("res://scripts/paint.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")

var device: Dictionary = {}
var repaired := false
var stars := 0
## Paint and stickers from the optional polish step (empty until polished).
var look: Dictionary = {}
var t := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if repaired and is_visible_in_tree():
		t += delta
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if BarleyArt.is_barley(device):
		_draw_barley(r)
		return
	Paint.round_rect(self, r, 14, Color("467563"), Color("355c4d"))
	var gx := 16.0
	while gx < r.size.x:
		draw_line(Vector2(gx, 6), Vector2(gx, r.size.y - 6), Color(1, 1, 1, 0.06), 1.0)
		gx += 24.0
	if repaired:
		Paint.glow(self, r.get_center(), r.size.x * 0.5, Color(1, 0.85, 0.5, 0.35))
	DeviceArt.draw_thumb(self, DeviceArt.with_look(device, look), r.grow(-6), repaired, t)
	var tag := Rect2(Vector2(10, 10), Vector2(118 if not repaired else 150, 28))
	var tag_color := Color("6e8b74") if repaired else Color("e07a5f")
	Paint.round_rect(self, tag, 14, tag_color.lightened(0.1), tag_color)
	if not repaired:
		Paint.text_center(self, tag, "Needs fixing", 15, Color("f6ebd7"), true)
		return
	Paint.text_left(self, tag.position + Vector2(12, 20), "Fixed", 15, Color("f6ebd7"), -1, true)
	for i in 3:
		var c := tag.position + Vector2(78 + i * 23, 14)
		draw_colored_polygon(Paint.star_points(c, 10, 4.5, 5), Color("f2b950") if i < stars else Color(1, 1, 1, 0.3))


func _draw_barley(r: Rect2) -> void:
	var tex := BarleyArt.texture("barley_whole.png")
	if tex != null:
		var native := Vector2(tex.get_width(), tex.get_height())
		var k := minf((r.size.x - 8.0) / native.x, (r.size.y - 8.0) / native.y)
		var drawn := native * k
		draw_texture_rect(tex, Rect2(r.get_center() - drawn * 0.5, drawn), false)
	var tag := Rect2(Vector2(10, 10), Vector2(118 if not repaired else 150, 28))
	var tag_color := Color("6e8b74") if repaired else Color("e07a5f")
	Paint.round_rect(self, tag, 14, tag_color.lightened(0.1), tag_color)
	if not repaired:
		Paint.text_center(self, tag, "Needs fixing", 15, Color("f6ebd7"), true)
		return
	Paint.text_left(self, tag.position + Vector2(12, 20), "Fixed", 15, Color("f6ebd7"), -1, true)
	for i in 3:
		var c := tag.position + Vector2(78 + i * 23, 14)
		draw_colored_polygon(Paint.star_points(c, 10, 4.5, 5), Color("f2b950") if i < stars else Color(1, 1, 1, 0.3))
