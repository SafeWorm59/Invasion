@tool
extends RefCounted


static func build(
	points: PackedVector2Array,
	width: float,
	color: Color,
	antialias_width: float = 1.0
) -> ArrayMesh:
	var mesh := ArrayMesh.new()

	if points.size() < 2 or width <= 0.0:
		return mesh

	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()

	var half_width := width * 0.5
	var aa_width := maxf(antialias_width, 0.0)
	var transparent := Color(color.r, color.g, color.b, 0.0)

	for i in range(points.size() - 1):
		var start := points[i]
		var finish := points[i + 1]
		var edge := finish - start
		var edge_length := edge.length()

		if edge_length <= 0.001:
			continue

		var side := Vector2(-edge.y, edge.x) / edge_length

		var sp := start + side * half_width
		var fp := finish + side * half_width
		var sn := start - side * half_width
		var fn := finish - side * half_width

		_append_quad(
			vertices, indices, colors,
			sp, fp, fn, sn,
			color, color, color, color
		)

		if aa_width > 0.0:
			_append_quad(
				vertices, indices, colors,
				sp, fp,
				finish + side * (half_width + aa_width),
				start + side * (half_width + aa_width),
				color, color, transparent, transparent
			)

			_append_quad(
				vertices, indices, colors,
				sn, fn,
				finish - side * (half_width + aa_width),
				start - side * (half_width + aa_width),
				color, color, transparent, transparent
			)

	if indices.is_empty():
		return mesh

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES,
		arrays
	)

	return mesh


static func _append_quad(
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	colors: PackedColorArray,
	a: Vector2,
	b: Vector2,
	c: Vector2,
	d: Vector2,
	color_a: Color,
	color_b: Color,
	color_c: Color,
	color_d: Color
) -> void:
	var base := vertices.size()

	for point: Vector2 in [a, b, c, d]:
		vertices.append(Vector3(point.x, point.y, 0.0))

	colors.append_array(PackedColorArray([
		color_a, color_b, color_c, color_d
	]))

	indices.append_array(PackedInt32Array([
		base, base + 1, base + 2,
		base, base + 2, base + 3
	]))
