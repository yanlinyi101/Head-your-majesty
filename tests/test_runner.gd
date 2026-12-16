extends SceneTree

const MatchRulesTests := preload("res://tests/test_match_rules.gd")
const HeadSystemTests := preload("res://tests/test_head_system.gd")
const RecoveryTests := preload("res://tests/test_recovery.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	failures.append_array(MatchRulesTests.new().run())
	var head_tests := HeadSystemTests.new()
	failures.append_array(await head_tests.run(self))
	await physics_frame
	failures.append_array(await head_tests.run_integration(self))
	failures.append_array(await RecoveryTests.new().run(self))
	if failures.is_empty():
		print("TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
