extends Node

const DataBank = preload("res://scripts/data_bank.gd")
const Workshop = preload("res://scripts/workshop.gd")

var devices: Array = []
var layout: Dictionary = {}
var steps: Array = []
var order_notes: Dictionary = {}
var shop: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	steps = DataBank.load_action_steps()
	order_notes = DataBank.load_action_set().get("order_notes", {})
	layout = DataBank.load_layout()
	devices = DataBank.load_devices()
	shop = Workshop.load_shop()


func get_device(id: String) -> Dictionary:
	for device in devices:
		if str(device.get("id", "")) == id:
			return device
	return {}
