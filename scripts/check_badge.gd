extends Control

var on := false


func _ready() -> void:
	custom_minimum_size = Vector2(28, 28)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	if on:
		draw_circle(c, 12, Color("6e8b74"))
		draw_polyline(PackedVector2Array([
			Vector2(7, 15), Vector2(12, 20), Vector2(22, 9),
		]), Color("f6ebd7"), 3.0, true)
	else:
		draw_arc(c, 11, 0, TAU, 28, Color("8c5a32"), 2.5, true)
