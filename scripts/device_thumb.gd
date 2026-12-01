extends Control

## Gadget picture for a select-screen card. Repaired gadgets show powered on.

const Paint = preload("res://scripts/paint.gd")
const DeviceArt = preload("res://scripts/device_art.gd")

var device: Dictionary = {}
var repaired := false
var t := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if repaired and is_visible_in_tree():
		t += delta
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Paint.round_rect(self, r, 14, Color("467563"), Color("355c4d"))
	var gx := 16.0
	while gx < r.size.x:
		draw_line(Vector2(gx, 6), Vector2(gx, r.size.y - 6), Color(1, 1, 1, 0.06), 1.0)
		gx += 24.0
	if repaired:
		Paint.glow(self, r.get_center(), r.size.x * 0.5, Color(1, 0.85, 0.5, 0.35))
	DeviceArt.draw_thumb(self, device, r.grow(-6), repaired, t)
	var tag := Rect2(Vector2(10, 10), Vector2(118 if not repaired else 84, 28))
	var tag_color := Color("6e8b74") if repaired else Color("e07a5f")
	Paint.round_rect(self, tag, 14, tag_color.lightened(0.1), tag_color)
	Paint.text_center(self, tag, "Fixed" if repaired else "Needs fixing", 15, Color("f6ebd7"), true)
