extends Control

## The painted desk behind the title, the day picker, the workshop and settings.
## The same bench painting the repair screen uses, so the front of the game
## matches the mat.

const BarleyArt = preload("res://scripts/barley_art.gd")

## Kept so the title screen can still remember which gadget was fixed last.
var hero: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var bg := BarleyArt.texture("bench_bg.png")
	if bg != null:
		draw_texture_rect(bg, Rect2(Vector2.ZERO, size), false)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("8a5a36"))
