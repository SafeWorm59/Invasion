@tool
extends ColorRect

const Map := preload("res://scenes/pharynx_map.gd")
const TISSUE_SHADER := preload("res://scenes/pharynx_tissue.gdshader")
const WALL_MARGIN := 620.0

const TISSUE_CACHE_DIR := "res://assets/generated/pharynx_tissue"
const TISSUE_CACHE_MANIFEST := TISSUE_CACHE_DIR + "/manifest.json"

@export var cached_renderer_enabled: bool = true

var _cached_tiles: Array[Sprite2D] = []
var _procedural_material: ShaderMaterial


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    color = Color.BLACK
    _rebuild()


func _rebuild() -> void:
    _clear_cached_tiles()

    var bounds := Map.bounds()
    if bounds.size == Vector2.ZERO:
        return

    var box := bounds.grow(WALL_MARGIN)

    position = box.position
    size = box.size

    _procedural_material = _create_procedural_material(box, bounds)
    material = _procedural_material
    color = Color.WHITE

    if cached_renderer_enabled and not Engine.is_editor_hint():
        if _load_cached_tiles(box):
            material = null
            color = Color.TRANSPARENT
            print("PHARYNX_TISSUE_RENDERER=CACHED tiles=%d" % _cached_tiles.size())
            return

    print("PHARYNX_TISSUE_RENDERER=PROCEDURAL")


func _create_procedural_material(box: Rect2, bounds: Rect2) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.shader = TISSUE_SHADER

    var chambers := PackedVector4Array()
    var corridors := PackedVector4Array()
    var widths := PackedFloat32Array()

    for i in range(Map.chamber_count()):
        var c := Map.chamber_center(i)
        var r := Map.chamber_radii(i)
        chambers.append(Vector4(c.x, c.y, r.x, r.y))

    for i in range(Map.corridor_count()):
        var a := Map.corridor_a(i)
        var b := Map.corridor_b(i)
        corridors.append(Vector4(a.x, a.y, b.x, b.y))
        widths.append(Map.corridor_width(i))

    mat.set_shader_parameter("chamber_count", Map.chamber_count())
    mat.set_shader_parameter("chambers", chambers)
    mat.set_shader_parameter("corridor_count", Map.corridor_count())
    mat.set_shader_parameter("corridors", corridors)
    mat.set_shader_parameter("corridor_widths", widths)
    mat.set_shader_parameter("rect_origin", box.position)
    mat.set_shader_parameter("rect_size", box.size)
    mat.set_shader_parameter("top_y", bounds.position.y)
    mat.set_shader_parameter("bottom_y", bounds.end.y)

    return mat


func _load_cached_tiles(box: Rect2) -> bool:
    if not FileAccess.file_exists(TISSUE_CACHE_MANIFEST):
        push_warning("Tissue cache manifest missing.")
        return false

    var parsed: Variant = JSON.parse_string(
        FileAccess.get_file_as_string(TISSUE_CACHE_MANIFEST)
    )

    if not parsed is Dictionary:
        return false

    var manifest: Dictionary = parsed

    if int(manifest.get("version", 0)) != 1:
        return false

    var entries: Variant = manifest.get("tiles", [])

    if not entries is Array or entries.is_empty():
        return false

    var covered_area := 0.0

    for entry in entries:
        if not entry is Dictionary:
            _clear_cached_tiles()
            return false

        var filename := str(entry.get("file", ""))

        if filename.is_empty() or filename.get_file() != filename:
            _clear_cached_tiles()
            return false

        var texture_path := TISSUE_CACHE_DIR.path_join(filename)

        if not ResourceLoader.exists(texture_path):
            _clear_cached_tiles()
            return false

        var texture := load(texture_path) as Texture2D

        if texture == null:
            _clear_cached_tiles()
            return false

        var world_position := Vector2(
            float(entry.get("x", 0)),
            float(entry.get("y", 0))
        )

        var world_size := Vector2(
            float(entry.get("width", 0)),
            float(entry.get("height", 0))
        )

        if world_size.x <= 0.0 or world_size.y <= 0.0:
            _clear_cached_tiles()
            return false

        if texture.get_width() != int(entry.get("pixel_width", 0)):
            _clear_cached_tiles()
            return false

        if texture.get_height() != int(entry.get("pixel_height", 0)):
            _clear_cached_tiles()
            return false

        var tile := Sprite2D.new()
        tile.texture = texture
        tile.centered = false
        tile.position = world_position - box.position
        tile.scale = world_size / texture.get_size()
        tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
        tile.use_parent_material = false

        add_child(tile)
        _cached_tiles.append(tile)

        covered_area += world_size.x * world_size.y

    if absf(covered_area - box.size.x * box.size.y) > 1.0:
        _clear_cached_tiles()
        return false

    return true


func _clear_cached_tiles() -> void:
    for tile in _cached_tiles:
        if is_instance_valid(tile):
            remove_child(tile)
            tile.queue_free()

    _cached_tiles.clear()


func set_cached_renderer_enabled(enabled: bool) -> void:
    if cached_renderer_enabled == enabled:
        return

    cached_renderer_enabled = enabled
    _rebuild()