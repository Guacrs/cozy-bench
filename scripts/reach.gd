extends RefCounted

## Shared geometry for hit targets. The bench and the tests use the same rules.


static func rect(d: Dictionary) -> Rect2:
	return Rect2(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("w", 0)), float(d.get("h", 0)))


static func center(r: Rect2) -> Vector2:
	return r.position + r.size * 0.5


static func overlap_area(a: Rect2, b: Rect2) -> float:
	var hit := a.intersection(b)
	if hit.size.x <= 0.0 or hit.size.y <= 0.0:
		return 0.0
	return hit.size.x * hit.size.y


static func inside(inner: Rect2, outer: Rect2) -> bool:
	return outer.encloses(inner)


static func big_enough(r: Rect2, min_side: float) -> bool:
	return r.size.x >= min_side and r.size.y >= min_side


static func snaps(point: Vector2, slot: Rect2, snap_distance: float, slop: float) -> bool:
	if slot.grow(slop).has_point(point):
		return true
	return point.distance_to(center(slot)) <= snap_distance


static func clamp_top_left(top_left: Vector2, token: Vector2, playfield: Rect2) -> Vector2:
	var max_pos := playfield.position + playfield.size - token
	return Vector2(
		clampf(top_left.x, playfield.position.x, max_pos.x),
		clampf(top_left.y, playfield.position.y, max_pos.y)
	)


static func hit_id(point: Vector2, targets: Array) -> String:
	for i in range(targets.size() - 1, -1, -1):
		var item: Dictionary = targets[i]
		if (item["rect"] as Rect2).has_point(point):
			return str(item["id"])
	return ""
