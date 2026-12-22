extends RefCounted
## Tiny base class for tests. Every method whose name starts with test_ runs.

var failures: Array = []
var current_test := ""


func check(condition: bool, message: String = "check failed") -> void:
	if not condition:
		failures.append("%s: %s" % [current_test, message])


func check_eq(actual, expected, message: String = "") -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s %s" % [current_test, str(expected), str(actual), message])


func check_near(actual: float, expected: float, tolerance: float = 0.0001, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s: expected about %s, got %s %s" % [current_test, str(expected), str(actual), message])


func seeded_rng(seed_value: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
