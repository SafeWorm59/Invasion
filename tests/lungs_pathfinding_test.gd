extends SceneTree

const Map := preload("res://scenes/lungs_map.gd")
const Navigation := preload("res://scenes/lungs_navigation.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var navigation := Navigation.new()

	var started := Time.get_ticks_msec()

	navigation.build()

	var graph_build_ms := Time.get_ticks_msec() - started
	print("GRAPH_NODES=", navigation.node_count())
	print("GRAPH_BUILD_MS=", graph_build_ms)
	if graph_build_ms >= 500:
		_failures += 1
		print("GRAPH_BUILD_TOO_SLOW_MS=", graph_build_ms)

	var tested: int = 0
	var passed: int = 0
	var route_started := Time.get_ticks_msec()
	var route_calculation_us: int = 0

	for i in range(Map.chamber_count()):
		for j in range(Map.chamber_count()):
			if i == j:
				continue

			tested += 1

			var start := Map.chamber_center(i)
			var destination := Map.chamber_center(j)

			var route_request_started := Time.get_ticks_usec()
			var route := navigation.find_route(
				start,
				destination,
				12.0
			)
			route_calculation_us += Time.get_ticks_usec() - route_request_started

			if route.is_empty():
				_failures += 1
				print("NO_ROUTE: ", i, " -> ", j)
				continue

			var previous := start
			var valid := true

			for waypoint in route:
				if not navigation.segment_is_clear(
					previous,
					waypoint,
					12.0
				):
					valid = false
					break

				previous = waypoint

			if previous.distance_to(destination) > 0.1:
				valid = false

			if valid:
				passed += 1
			else:
				_failures += 1
				print("INVALID_ROUTE: ", i, " -> ", j)
	print("ROUTE_BATCH_MS=", Time.get_ticks_msec() - route_started)
	print("ROUTE_CALCULATION_TOTAL_US=", route_calculation_us)
	print("ROUTE_CALCULATION_AVG_US=", route_calculation_us / maxi(tested, 1))

	var arbitrary_start := Map.chamber_center(9) + Vector2(20.0, 15.0)
	var arbitrary_destination := Map.chamber_center(16) + Vector2(-25.0, 10.0)
	var arbitrary_route := navigation.find_route(
		arbitrary_start,
		arbitrary_destination,
		12.0
	)
	if arbitrary_route.is_empty():
		_failures += 1
		print("ARBITRARY_POSITION_ROUTE=FAIL")
	else:
		var previous := arbitrary_start
		for waypoint in arbitrary_route:
			if not navigation.segment_is_clear(previous, waypoint, 12.0):
				_failures += 1
				print("ARBITRARY_POSITION_ROUTE_SEGMENT=FAIL")
				break
			previous = waypoint
		if previous.distance_to(arbitrary_destination) > 0.1:
			_failures += 1
			print("ARBITRARY_POSITION_ROUTE_END=FAIL")
		else:
			print("ARBITRARY_POSITION_ROUTE=PASS")

	print("ROUTES_TESTED=", tested)
	print("ROUTES_PASSED=", passed)
	print("ROUTES_FAILED=", _failures)

	if _failures == 0:
		print("LUNGS_PATHFINDING_TESTS=PASS")
		quit(0)
	else:
		print("LUNGS_PATHFINDING_TESTS=FAIL")
		quit(1)
