extends SceneTree

const Map := preload("res://scenes/lungs_map.gd")
const Navigation := preload("res://scenes/lungs_navigation.gd")

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Map.set_performance_diagnostics_enabled(false)
	Map.walkable(Map.chamber_center(0), 0.0)
	var disabled_counts := Map.consume_performance_diagnostics()
	_expect(
		int(disabled_counts.geometry_queries) == 0
			and int(disabled_counts.route_requests) == 0,
		"Disabled diagnostics collected geometry or route counters."
	)

	Map.set_performance_diagnostics_enabled(true)
	var navigation := Navigation.new()
	var point := Map.chamber_center(0)
	var route := navigation.find_route(point, point, 0.0)
	var enabled_counts := Map.consume_performance_diagnostics()
	_expect(not route.is_empty(), "Diagnostic route probe did not return a route.")
	_expect(
		int(enabled_counts.route_requests) == 1,
		"Diagnostics did not count exactly one minion route request."
	)
	_expect(
		int(enabled_counts.geometry_queries) > 0,
		"Diagnostics did not count anatomical geometry queries."
	)

	var reset_counts := Map.consume_performance_diagnostics()
	_expect(
		int(reset_counts.geometry_queries) == 0
			and int(reset_counts.route_requests) == 0,
		"Consumed diagnostic counters were not reset."
	)
	Map.set_performance_diagnostics_enabled(false)
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("PERFORMANCE_DIAGNOSTICS_TEST=PASS")
		quit(0)
	else:
		print("PERFORMANCE_DIAGNOSTICS_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
