extends Node

const DataBank = preload("res://scripts/data_bank.gd")

var devices: Array = []
var layout: Dictionary = {}
var steps: Array = []


func _ready() -> void:
	reload()


func reload() -> void:
	steps = DataBank.load_action_steps()
	layout = DataBank.load_layout()
	devices = DataBank.load_devices()


func get_device(id: String) -> Dictionary:
	for device in devices:
		if str(device.get("id", "")) == id:
			return device
	return {}
