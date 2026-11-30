extends SceneTree

func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("Cozy Bench tests on Godot %s" % Engine.get_version_info().string)
	var tests = preload("res://tests/repair_tests.gd").new()
	var failed: int = tests.run()
	quit(failed)
