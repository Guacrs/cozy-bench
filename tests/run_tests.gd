extends SceneTree

func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("Cozy Bench tests on Godot %s" % Engine.get_version_info().string)
	var tests = preload("res://tests/repair_tests.gd").new()
	var failed: int = tests.run()
	failed += _touch_playthrough()
	print("ALL TESTS PASSED" if failed == 0 else "FAILED %d CHECKS IN TOTAL" % failed)
	quit(failed)


## Plays every gadget through the real repair screen with synthetic touches,
## on a throwaway save so the player's own progress is never touched.
func _touch_playthrough() -> int:
	var progress = root.get_node("Progress")
	var catalog = root.get_node("Catalog")
	var real_path: String = progress.path
	progress.path = "user://cozy_bench_touch_test.json"
	progress.load_data()
	progress.intro_seen = true
	if progress.has_method("grant_all_tools"):
		progress.grant_all_tools()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var bot = preload("res://tests/touch_playthrough.gd").new()
	var failed: int = bot.run(main, catalog.devices, catalog.layout)
	failed += preload("res://tests/touch_3d.gd").new().run(main, catalog.devices, catalog.layout)
	main.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(progress.path))
	progress.path = real_path
	progress.load_data()
	return failed
