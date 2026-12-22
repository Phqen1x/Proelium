extends SceneTree
## Runs every test file listed below and exits non-zero on any failure.
##   godot --headless --path . -s tests/run_tests.gd

const TEST_FILES := [
	"res://tests/test_rules.gd",
	"res://tests/test_battle.gd",
	"res://tests/test_run.gd",
	"res://tests/test_data.gd",
]


func _initialize() -> void:
	var passed := 0
	var failed := 0
	for path in TEST_FILES:
		var script = load(path)
		if script == null:
			print("FAIL could not load %s" % path)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var t = script.new()
			t.current_test = "%s::%s" % [path.get_file(), name]
			t.call(name)
			if t.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for f in t.failures:
					print("FAIL ", f)
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
