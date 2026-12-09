extends SceneTree

class TestMapProvider extends Node2D:
	func minimap_bounds() -> Rect2:
		return Rect2(-100.0, -100.0, 200.0, 200.0)

	func minimap_outline() -> Array:
		return [PackedVector2Array([
			Vector2(-100.0, -100.0),
			Vector2(100.0, -100.0),
			Vector2(100.0, 100.0),
			Vector2(-100.0, 100.0),
		])]


var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var provider := TestMapProvider.new()
	provider.name = "MinimapTerrainTestProvider"
	get_root().add_child(provider)
	current_scene = provider

	var minimap := load("res://scenes/minimap.gd").new() as Control
	minimap.name = "MinimapTerrainTest"
	minimap.size = Vector2(232.0, 286.0)
	provider.add_child(minimap)
	await process_frame
	minimap.call("_resolve_provider")
	await process_frame

	var terrain_layer := minimap.get_node_or_null("StaticTerrainLayer") as CanvasItem
	_expect(is_instance_valid(terrain_layer), "Minimap did not retain terrain in StaticTerrainLayer.")
	if is_instance_valid(terrain_layer):
		var layer_polygons: Array = terrain_layer.get("terrain_polygons")
		var layer_edges: Array = terrain_layer.get("terrain_edges")
		_expect(layer_polygons.size() == 1, "Static terrain layer did not retain its provider polygon.")
		_expect(layer_edges.size() == 1, "Static terrain layer did not retain its provider outline.")
		if not layer_polygons.is_empty():
			var first_polygon: PackedVector2Array = layer_polygons[0]
			_expect(
				first_polygon.size() == 4
					and first_polygon[0].is_equal_approx(Vector2(16.64, 16.64)),
				"Static terrain layer did not map the square outline to minimap coordinates."
			)

		var layer_id := terrain_layer.get_instance_id()
		var first_polygon_before: PackedVector2Array = layer_polygons[0] if not layer_polygons.is_empty() else PackedVector2Array()
		var player := Node2D.new()
		player.add_to_group("player")
		provider.add_child(player)
		minimap.call("_check_entity_changes")
		minimap.call("_rebuild_legend_cache")
		minimap.queue_redraw()
		await process_frame

		var same_layer := minimap.get_node_or_null("StaticTerrainLayer") as CanvasItem
		_expect(
			is_instance_valid(same_layer) and same_layer.get_instance_id() == layer_id,
			"Dynamic entity updates replaced the retained static terrain layer."
		)
		if is_instance_valid(same_layer):
			var polygon_after: PackedVector2Array = same_layer.get("terrain_polygons")[0]
			_expect(
				polygon_after == first_polygon_before,
				"Dynamic entity updates rebuilt or changed the static terrain polygon."
			)
			_expect(
				minimap.get_child_count() == 1,
				"Minimap created duplicate static layers during dynamic updates."
			)

	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MINIMAP_STATIC_TERRAIN_TEST=PASS")
		quit(0)
	else:
		print("MINIMAP_STATIC_TERRAIN_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
