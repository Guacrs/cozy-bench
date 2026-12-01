extends RefCounted

## Days, coins and the workshop shop, kept as pure functions so the tests can
## play out a whole week of repairs. Prices and coin rewards live in
## data/shop.json. Nothing here touches real money: coins are earned only by
## fixing gadgets and spent only on tools and bench decorations.

const DataBank = preload("res://scripts/data_bank.gd")
const RepairSession = preload("res://scripts/repair_session.gd")

## Tools that are on the rack from the very first day.
const BASIC_TOOLS := ["phillips", "torx", "pry", "probe", "sponge", "spray"]
const SPOTS := ["lamp", "plant", "mat", "shelf_a", "shelf_b", "shelf_c", "wall"]


static func load_shop() -> Dictionary:
	var data = DataBank.read_json("res://data/shop.json")
	return data if data is Dictionary else {}


static func day_of(device: Dictionary) -> int:
	return maxi(1, int(device.get("day", 1)))


static func days(devices: Array) -> Array:
	var seen := {}
	for device in devices:
		seen[day_of(device)] = true
	var out := seen.keys()
	out.sort()
	return out


static func devices_on(devices: Array, day: int) -> Array:
	var out: Array = []
	for device in devices:
		if day_of(device) == day:
			out.append(device)
	return out


static func day_done(devices: Array, day: int, completed: Dictionary) -> bool:
	for device in devices_on(devices, day):
		if not completed.get(str(device.get("id", "")), false):
			return false
	return true


## Day 1 is open from the start; each later day opens once the day before is all fixed.
static func open_days(devices: Array, completed: Dictionary) -> Array:
	var out: Array = []
	var all_days := days(devices)
	for i in all_days.size():
		if i == 0 or day_done(devices, int(all_days[i - 1]), completed):
			out.append(all_days[i])
		else:
			break
	return out


static func is_open(device: Dictionary, devices: Array, completed: Dictionary) -> bool:
	return open_days(devices, completed).has(day_of(device))


static func has_tool(tool: String, owned: Dictionary) -> bool:
	return BASIC_TOOLS.has(tool) or bool(owned.get(tool, false))


## Tools this gadget needs that are not on the rack yet.
static func missing_tools(device: Dictionary, owned: Dictionary) -> Array:
	var out: Array = []
	for tool in RepairSession.tools_needed(device):
		if not has_tool(str(tool), owned):
			out.append(str(tool))
	return out


static func playable(device: Dictionary, devices: Array, completed: Dictionary, owned: Dictionary) -> bool:
	return is_open(device, devices, completed) and missing_tools(device, owned).is_empty()


## Coins for one finished repair. A first fix pays the most; replays always pay a
## little, so the player can never be stuck short of a tool they need.
static func coins_for(shop: Dictionary, first_time: bool, stars: int, old_best: int) -> int:
	var c: Dictionary = shop.get("coins", {})
	if first_time:
		return int(c.get("first_fix", 10)) + int(c.get("per_star", 5)) * clampi(stars, 1, 3)
	return int(c.get("replay", 5)) + int(c.get("better_star", 5)) * maxi(0, stars - old_best)


static func item(shop: Dictionary, id: String) -> Dictionary:
	for group in ["tools", "decor"]:
		for entry in shop.get(group, []):
			if str(entry.get("id", "")) == id:
				return entry
	return {}


static func tool_name(shop: Dictionary, id: String) -> String:
	var entry := item(shop, id)
	return str(entry.get("name", id.capitalize()))


## Problems with shop.json: bad prices, unknown spots, or a tool the gadgets
## need that cannot be bought.
static func validate(shop: Dictionary, devices: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	var ids := {}
	for group in ["tools", "decor"]:
		for entry in shop.get(group, []):
			var id := str(entry.get("id", ""))
			if id.is_empty() or str(entry.get("name", "")).is_empty():
				errors.append("%s entry needs an id and a name" % group)
			if ids.has(id):
				errors.append("shop id %s is used twice" % id)
			ids[id] = true
			if int(entry.get("price", 0)) <= 0:
				errors.append("%s needs a price above zero" % id)
			if group == "decor" and not SPOTS.has(str(entry.get("spot", ""))):
				errors.append("%s sits on an unknown spot" % id)
			if entry.has("color") and not Color.html_is_valid(str(entry["color"])):
				errors.append("%s color is not a hex color" % id)
	for device in devices:
		for tool in RepairSession.tools_needed(device):
			if not BASIC_TOOLS.has(str(tool)) and item(shop, str(tool)).is_empty():
				errors.append("%s needs %s, which the shop does not sell" % [device.get("id", ""), tool])
	return errors
