extends SceneTree

const Map := preload("res://scenes/pharynx_map.gd")
const TissueShader := preload("res://scenes/pharynx_tissue.gdshader")

const OUTPUT_DIR := "res://assets/generated/pharynx_tissue"
const WALL_MARGIN := 620.0
const PIXEL_SCALE := 0.5
const TILE_SIZE := 1024


func _initialize() -> void:
    call_deferred("_bake")


func _bake() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Texture baking requires a real rendering driver.")
        quit(1)
        return

    var bounds := Map.bounds()
    var box := bounds.grow(WALL_MARGIN)

    var resolution := Vector2i(
        ceili(box.size.x * PIXEL_SCALE),
        ceili(box.size.y * PIXEL_SCALE)
    )

    var columns := ceili(float(resolution.x) / TILE_SIZE)
    var rows := ceili(float(resolution.y) / TILE_SIZE)

    var directory_error := DirAccess.make_dir_recursive_absolute(
        ProjectSettings.globalize_path(OUTPUT_DIR)
    )

    if directory_error != OK:
        push_error("Cannot create texture output directory.")
        quit(1)
        return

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

    var mat := ShaderMaterial.new()
    mat.shader = TissueShader
    mat.set_shader_parameter("chamber_count", Map.chamber_count())
    mat.set_shader_parameter("chambers", chambers)
    mat.set_shader_parameter("corridor_count", Map.corridor_count())
    mat.set_shader_parameter("corridors", corridors)
    mat.set_shader_parameter("corridor_widths", widths)
    mat.set_shader_parameter("top_y", bounds.position.y)
    mat.set_shader_parameter("bottom_y", bounds.end.y)

    var viewport := SubViewport.new()
    viewport.disable_3d = true
    viewport.transparent_bg = false
    viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    root.add_child(viewport)

    var panel := ColorRect.new()
    panel.color = Color.WHITE
    panel.material = mat
    viewport.add_child(panel)

    var tiles: Array[Dictionary] = []
    var world_per_pixel := box.size / Vector2(resolution)

    print("TISSUE_BAKE_BEGIN resolution=%s tiles=%d" % [
        resolution, columns * rows
    ])

    for y in range(rows):
        for x in range(columns):
            var offset := Vector2i(x, y) * TILE_SIZE
            var dimensions := Vector2i(
                mini(TILE_SIZE, resolution.x - offset.x),
                mini(TILE_SIZE, resolution.y - offset.y)
            )

            var origin := box.position + Vector2(offset) * world_per_pixel
            var world_size := Vector2(dimensions) * world_per_pixel

            viewport.size = dimensions
            panel.position = Vector2.ZERO
            panel.size = Vector2(dimensions)

            mat.set_shader_parameter("rect_origin", origin)
            mat.set_shader_parameter("rect_size", world_size)

            viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

            await RenderingServer.frame_post_draw

            var image := viewport.get_texture().get_image()

            if image == null or image.is_empty():
                push_error("Empty baked texture.")
                quit(1)
                return

            if image.get_size() != dimensions:
                push_error("Unexpected baked texture dimensions.")
                quit(1)
                return

            var filename := "tile_%02d_%02d.png" % [x, y]
            var output := OUTPUT_DIR.path_join(filename)

            if FileAccess.file_exists(output):
                push_error("Refusing to overwrite: " + output)
                quit(1)
                return

            if image.save_png(output) != OK:
                push_error("Failed to save: " + output)
                quit(1)
                return

            tiles.append({
                "file": filename,
                "x": origin.x,
                "y": origin.y,
                "width": world_size.x,
                "height": world_size.y,
                "pixel_width": dimensions.x,
                "pixel_height": dimensions.y
            })

            print("TISSUE_TILE_SAVED %s size=%s" % [
                filename, dimensions
            ])

    var manifest_path := OUTPUT_DIR.path_join("manifest.json")

    if FileAccess.file_exists(manifest_path):
        push_error("Refusing to overwrite existing manifest.")
        quit(1)
        return

    var manifest := FileAccess.open(manifest_path, FileAccess.WRITE)

    if manifest == null:
        push_error("Cannot write texture manifest.")
        quit(1)
        return

    manifest.store_string(JSON.stringify({
        "version": 1,
        "pixel_scale": PIXEL_SCALE,
        "resolution_width": resolution.x,
        "resolution_height": resolution.y,
        "tiles": tiles
    }, "\t"))

    manifest.close()

    viewport.queue_free()

    print("PHARYNX_TISSUE_BAKE=PASS tiles=%d" % tiles.size())
    quit(0)