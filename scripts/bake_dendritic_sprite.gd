extends SceneTree

const OUTPUT_DIR := "res://assets/generated/dendritic_sprite"
const FRAME_SIZE := 256
const FRAME_COUNT := 32
const ANIMATION_FPS := 16.0

class CellVisual extends Node2D:
	const BODY_COLOR := Color("#3a8f7d")
	const BODY_INNER := Color("#5fc0a6")
	const BODY_EDGE := Color("#1f4f45")
	const NUCLEUS_COLOR := Color("#e0c85f")
	const GRANULE_COLOR := Color("#c6ecdf")

	var body_radius := 30.0
	var _time := 0.0
	var _dendrites: Array[Dictionary] = []

	func _ready() -> void:
		for i in range(7):
			_dendrites.append({
				"angle": TAU * float(i) / 7.0,
				"length": 2.0,
				"phase": float(i) * 0.8,
				"branches": 3,
			})

	func _draw() -> void:
		_draw_dendrites()
		_draw_body(1.0)
		_draw_nucleus()
		_draw_granules()

	func _draw_dendrites() -> void:
		for d in _dendrites:
			var base_angle: float = float(d["angle"]) + sin(_time * 0.6 + float(d["phase"])) * 0.10
			var length: float = body_radius * float(d["length"])
			var start := Vector2(cos(base_angle), sin(base_angle)) * body_radius * 0.85
			var tip := Vector2(cos(base_angle), sin(base_angle)) * length

			var mid := start.lerp(tip, 0.55)
			var perp := Vector2(-sin(base_angle), cos(base_angle))
			mid += perp * sin(_time * 0.9 + float(d["phase"])) * length * 0.12

			var pts := PackedVector2Array([start, mid, tip])
			draw_polyline(pts, BODY_EDGE, 4.0, true)
			draw_polyline(pts, BODY_INNER, 2.2, true)

			# Side branches forking off the main projection.
			var branches: int = int(d["branches"])
			for b in range(branches):
				var f: float = 0.35 + 0.30 * float(b)
				var anchor: Vector2 = start.lerp(mid, f)
				var dir_ang: float = base_angle + (-0.9 if b % 2 == 0 else 0.9)
				var blen: float = length * (0.32 - 0.06 * float(b))
				var btip := anchor + Vector2(cos(dir_ang), sin(dir_ang)) * blen
				draw_line(anchor, btip, BODY_EDGE, 2.6, true)
				draw_line(anchor, btip, BODY_INNER, 1.3, true)
				draw_circle(btip, 1.8, GRANULE_COLOR)

	func _draw_body(scale_factor: float) -> void:
		var pts := PackedVector2Array()
		var segments := 28
		for i in range(segments):
			var a := TAU * float(i) / float(segments)
			var r: float = body_radius * scale_factor * (
				1.0
				+ 0.12 * sin(a * 3.0 + _time * 1.2)
				+ 0.08 * sin(a * 5.0 - _time * 0.8)
			)
			pts.append(Vector2(cos(a), sin(a)) * r)

		draw_colored_polygon(pts, BODY_COLOR)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(p * 0.78)
		draw_colored_polygon(inner, BODY_INNER)

		var rim := pts.duplicate()
		rim.append(pts[0])
		draw_polyline(rim, BODY_EDGE, 2.0, true)

	func _draw_nucleus() -> void:
		var seg := 14
		var pts := PackedVector2Array()
		for i in range(seg):
			var a := TAU * float(i) / float(seg)
			var r: float = body_radius * 0.34 * (1.0 + 0.16 * sin(a * 2.0 + _time * 0.7))
			pts.append(Vector2(cos(a) * r * 1.15, sin(a) * r * 0.85))
		draw_colored_polygon(pts, NUCLEUS_COLOR)

	func _draw_granules() -> void:
		var offsets := [
			Vector2(0.45, 0.18), Vector2(-0.38, 0.30), Vector2(0.22, -0.44),
			Vector2(-0.20, -0.30), Vector2(0.06, 0.50),
		]
		for i in range(offsets.size()):
			var o: Vector2 = offsets[i] * body_radius
			o += Vector2(sin(_time * 1.1 + float(i)), cos(_time * 0.9 + float(i))) * 1.4
			draw_circle(o, 2.0, GRANULE_COLOR)



func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Sprite baking requires graphical rendering.")
		quit(1)
		return

	var directory := ProjectSettings.globalize_path(OUTPUT_DIR)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Cannot create sprite directory.")
		quit(1)
		return

	var viewport := SubViewport.new()
	viewport.size = Vector2i(FRAME_SIZE, FRAME_SIZE)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)

	var visual := CellVisual.new()
	visual.position = Vector2(FRAME_SIZE, FRAME_SIZE) * 0.5
	viewport.add_child(visual)

	for frame in range(FRAME_COUNT):
		visual._time = float(frame) / ANIMATION_FPS
		visual.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

		await RenderingServer.frame_post_draw

		var image := viewport.get_texture().get_image()

		if image == null or image.is_empty():
			push_error("Empty sprite frame.")
			quit(1)
			return

		var filename := "frame_%03d.png" % frame
		var path := OUTPUT_DIR.path_join(filename)

		if FileAccess.file_exists(path):
			push_error("Refusing to overwrite " + path)
			quit(1)
			return

		if image.save_png(path) != OK:
			push_error("Failed to save " + filename)
			quit(1)
			return

		print("DENDRITIC_FRAME_SAVED ", filename)

	viewport.queue_free()
	print("DENDRITIC_SPRITE_BAKE=PASS frames=", FRAME_COUNT)
	quit(0)
