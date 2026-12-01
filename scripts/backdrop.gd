extends Control

## Painted workshop behind the menus: a wall with a warm window, a desk lamp,
## and (on the title screen) a freshly fixed gadget glowing on a cutting mat.

const Paint = preload("res://scripts/paint.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const BenchDecor = preload("res://scripts/bench_decor.gd")

var hero: Dictionary = {}
var t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Wall.
	Paint.round_rect(self, Rect2(0, 0, w, h * 0.62), 0, Color("4a382b"), Color("3a2c22"))
	for i in 14:
		var x := i * 96.0
		draw_line(Vector2(x, 0), Vector2(x, h * 0.62), Color(0, 0, 0, 0.08), 2.0)
	# Window with evening light.
	var win := Rect2(w * 0.53, h * 0.07, w * 0.17, h * 0.3)
	Paint.round_rect(self, win.grow(10), 8, Color("6b4a32"), Color("5a3d29"))
	Paint.round_rect(self, win, 4, Color("f6c98a"), Color("e8946a"))
	Paint.glow(self, win.get_center(), win.size.x * 1.3, Color(1, 0.8, 0.5, 0.25))
	draw_line(Vector2(win.get_center().x, win.position.y), Vector2(win.get_center().x, win.end.y), Color("6b4a32"), 8.0)
	draw_line(Vector2(win.position.x, win.get_center().y), Vector2(win.end.x, win.get_center().y), Color("6b4a32"), 8.0)
	# Shelf with little boxes.
	var shelf := Rect2(w * 0.74, h * 0.17, w * 0.23, 14)
	var decor := _decor()
	for i in 4:
		if i < 3 and decor.has(["shelf_a", "shelf_b", "shelf_c"][i]):
			continue
		var bw := 40.0 + Paint.hash01(i * 7) * 50.0
		var bh := 40.0 + Paint.hash01(i * 11) * 50.0
		var bx := shelf.position.x + 10 + i * (shelf.size.x - 20) / 4.0
		var cols := [Color("e07a5f"), Color("7d9a78"), Color("6f8f9a"), Color("f2cc8f"), Color("c9869a")]
		Paint.round_rect(self, Rect2(bx, shelf.position.y - bh, bw, bh), 6, cols[i].lightened(0.05), cols[i].darkened(0.15))
	Paint.round_rect(self, shelf, 3, Color("8a5a36"), Color("6a4128"))
	# Desk.
	var desk := Rect2(0, h * 0.62, w, h * 0.38)
	Paint.round_rect(self, desk, 0, Color("9a6a42"), Color("6a4128"))
	draw_rect(Rect2(0, desk.position.y, w, 10), Color("b9875a"))
	for i in 5:
		var y := desk.position.y + 34 + i * 52.0
		for k in 5:
			var x := Paint.hash01(i * 19 + k * 3) * w
			draw_line(Vector2(x, y + k * 6), Vector2(x + 120 + Paint.hash01(k + i) * 140, y + k * 6 + 2), Color(1, 0.85, 0.6, 0.07), 2.0)
	# Lamp light.
	Paint.glow(self, Vector2(w * 0.72, h * 0.66), w * 0.42, Color(1.0, 0.82, 0.5, 0.3), 12)
	var catalog := get_node_or_null("/root/Catalog")
	BenchDecor.draw_room(self, w, h, decor, catalog.shop if catalog != null else {}, t)
	if hero.is_empty():
		return
	var mat := Rect2(w * 0.53, h * 0.47, w * 0.42, h * 0.42)
	Paint.soft_shadow(self, mat, 16, Vector2(0, 8), 12, 0.4)
	var mat_col := Color("467563")
	if decor.has("mat") and catalog != null:
		mat_col = BenchDecor.color_of(BenchDecor._entry(catalog.shop, str(decor["mat"])), "467563")
	Paint.round_rect(self, mat, 16, mat_col, mat_col.darkened(0.25))
	var gx := mat.position.x + 20
	while gx < mat.end.x - 10:
		draw_line(Vector2(gx, mat.position.y + 10), Vector2(gx, mat.end.y - 10), Color(1, 1, 1, 0.07), 1.0)
		gx += 32
	var progress := get_node_or_null("/root/Progress")
	var shown := DeviceArt.with_look(hero, progress.look_for(str(hero.get("id", ""))) if progress != null else {})
	DeviceArt.draw_thumb(self, shown, Rect2(mat.position + Vector2(0, -50), mat.size + Vector2(0, 30)), true, t)
	# Lamp arm reaching in from the right.
	var base := Vector2(w * 0.97, h * 0.92)
	var elbow := Vector2(w * 0.99, h * 0.3)
	var head := Vector2(w * 0.86, h * 0.22)
	draw_line(base, elbow, Color("3a3128"), 10.0, true)
	draw_line(elbow, head, Color("3a3128"), 10.0, true)
	var shade := Color("e07a5f")
	if decor.has("lamp") and catalog != null:
		shade = BenchDecor.color_of(BenchDecor._entry(catalog.shop, str(decor["lamp"])), "e07a5f")
	draw_colored_polygon(PackedVector2Array([head + Vector2(-50, 10), head + Vector2(30, -20), head + Vector2(40, 30), head + Vector2(-30, 50)]), shade)
	Paint.glow(self, head + Vector2(-10, 40), 80, Color(1, 0.95, 0.7, 0.8).lerp(shade, 0.25))


func _decor() -> Dictionary:
	var progress := get_node_or_null("/root/Progress")
	return progress.decor if progress != null else {}
