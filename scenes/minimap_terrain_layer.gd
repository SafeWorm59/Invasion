extends Control
## Retained static minimap panel and terrain geometry.

const MAP_HEIGHT: float = 232.0
const INNER_PAD: float = 8.0
const COLOR_BG := Color(0.05, 0.03, 0.07, 0.72)
const COLOR_BORDER := Color(0.68, 0.33, 0.50, 0.95)
const COLOR_TERRAIN := Color(0.34, 0.13, 0.20, 0.95)
const COLOR_TERRAIN_EDGE := Color(0.78, 0.40, 0.55, 0.9)

var terrain_polygons: Array[PackedVector2Array] = []
var terrain_edges: Array[PackedVector2Array] = []
var _map_rect: Rect2 = Rect2()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true


func set_terrain_geometry(
	polygons: Array[PackedVector2Array], edges: Array[PackedVector2Array], map_rect: Rect2
) -> void:
	terrain_polygons = polygons
	terrain_edges = edges
	_map_rect = map_rect
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 1.0)
	draw_rect(_map_rect, Color(0.09, 0.05, 0.09, 0.55), true)
	for index in range(terrain_polygons.size()):
		draw_colored_polygon(terrain_polygons[index], COLOR_TERRAIN)
		if index < terrain_edges.size():
			draw_polyline(terrain_edges[index], COLOR_TERRAIN_EDGE, 1.0, true)
