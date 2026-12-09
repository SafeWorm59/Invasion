extends SceneTree

const CONTROLLER_PATH := "res://scenes/performance_diagnostic_controls.gd"
const MUSCLE_LINING_PATH := "res://scenes/muscle_lining.gd"

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var controller_script := load(CONTROLLER_PATH) as Script
	_expect(controller_script != null, "Diagnostic controller script is missing.")
	if controller_script == null:
		_finish()
		return

	var world := Node2D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world

	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.add_to_group("hud")
	world.add_child(hud)

	var health_panel := Control.new()
	health_panel.name = "HealthPanel"
	hud.add_child(health_panel)
	var performance_panel := Control.new()
	performance_panel.name = "PerformanceDiagnostics"
	hud.add_child(performance_panel)
	var performance_readout := Label.new()
	performance_readout.name = "Readout"
	performance_panel.add_child(performance_readout)
	var performance_toggle := Button.new()
	performance_toggle.name = "PerformanceDiagnosticsToggle"
	hud.add_child(performance_toggle)

	var lining := Node2D.new()
	lining.name = "MuscleLining"
	lining.set_script(load(MUSCLE_LINING_PATH))
	world.add_child(lining)
	var shader_item := ColorRect.new()
	shader_item.name = "TissueShader"
	shader_item.material = ShaderMaterial.new()
	world.add_child(shader_item)
	var immune := Node2D.new()
	immune.name = "Neutrophil"
	immune.add_to_group("immune_cells")
	world.add_child(immune)
	var particles := Node2D.new()
	particles.name = "AmbientParticles"
	world.add_child(particles)
	var particle_group_item := Node2D.new()
	particle_group_item.add_to_group("cytokine_particles")
	world.add_child(particle_group_item)

	var controller := Control.new()
	controller.name = "PerformanceDiagnosticControls"
	controller.set_script(controller_script)
	hud.add_child(controller)
	await process_frame

	var menu_button := controller.get_node("DiagnosticsMenuButton") as Button
	var mode_button := controller.get_node("DiagnosticModeButton") as Button

	_expect(menu_button.visible, "Diagnostics menu button is hidden.")
	_expect(not mode_button.visible, "Diagnostic menu must start collapsed.")
	_expect(not performance_toggle.visible, "PERF must start collapsed.")

	menu_button.pressed.emit()
	_expect(mode_button.visible, "Expanding menu did not reveal DIAG.")
	_expect(performance_toggle.visible, "Expanding menu did not reveal PERF.")

	menu_button.pressed.emit()
	_expect(not mode_button.visible, "Collapsing menu did not hide DIAG.")
	_expect(not performance_toggle.visible, "Collapsing menu did not hide PERF.")
	_expect(menu_button.visible, "Collapsing menu hid its toggle.")

	menu_button.pressed.emit()

	controller.call("set_diagnostic_mode", 2)
	_expect(not lining.visible, "Static lining diagnostic did not hide the lining.")
	_expect(shader_item.visible and immune.visible, "Lining mode changed another variable.")
	controller.call("set_diagnostic_mode", 0)
	_expect(lining.visible, "Returning to baseline did not restore the lining.")

	controller.call("set_diagnostic_mode", 3)
	_expect(not shader_item.visible, "Shader diagnostic did not hide the shader item.")
	_expect(lining.visible and immune.visible, "Shader mode changed another variable.")
	controller.call("set_diagnostic_mode", 0)
	_expect(shader_item.visible, "Returning to baseline did not restore the shader item.")

	controller.call("set_diagnostic_mode", 4)
	_expect(not immune.visible, "Immune visual diagnostic did not hide the immune cell.")
	_expect(lining.visible and shader_item.visible, "Immune mode changed another variable.")
	controller.call("set_diagnostic_mode", 0)
	_expect(immune.visible, "Returning to baseline did not restore the immune cell.")

	controller.call("set_diagnostic_mode", 5)
	_expect(not health_panel.visible, "HUD diagnostic did not hide gameplay HUD.")
	_expect(performance_panel.visible, "HUD diagnostic hid the PERF readout.")
	_expect(performance_readout.visible, "HUD diagnostic hid the PERF label.")
	_expect(controller.visible, "HUD diagnostic hid its controller.")
	_expect(
		controller.get_node("DiagnosticModeButton").visible,
		"HUD diagnostic hid its mode button."
	)
	controller.call("set_diagnostic_mode", 0)
	_expect(health_panel.visible, "Returning to baseline did not restore the HUD.")

	controller.call("set_diagnostic_mode", 6)
	_expect(not particles.visible, "Particle diagnostic did not hide ambient particles.")
	_expect(not particle_group_item.visible, "Particle diagnostic did not hide grouped particles.")
	_expect(lining.visible and immune.visible, "Particle mode changed another variable.")
	var late_particle := Node2D.new()
	late_particle.name = "NewlySpawnedCytokineParticle"
	world.add_child(late_particle)
	await process_frame
	_expect(not late_particle.visible, "Particle diagnostic left a newly spawned particle visible.")
	controller.call("set_diagnostic_mode", 0)
	_expect(
		particles.visible and particle_group_item.visible and late_particle.visible,
		"Returning to baseline did not restore existing and newly spawned particles."
	)

	var window := root as Window
	var native_content_size: Vector2i = window.content_scale_size
	var native_scale_mode := window.content_scale_mode
	var native_scale_factor := window.content_scale_factor
	controller.call("set_diagnostic_mode", 1)
	_expect(
		window.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and window.content_scale_size == native_content_size,
		"Viewport diagnostic did not preserve logical content size."
	)
	controller.call("set_diagnostic_mode", 0)
	_expect(
		window.content_scale_size == native_content_size,
		"Returning to baseline did not restore native content size."
	)
	_expect(window.content_scale_mode == native_scale_mode, "Stretch mode was not restored.")
	_expect(
		window.content_scale_factor == native_scale_factor,
		"Scale factor was not restored."
	)

	controller.call("set_diagnostic_mode", 7)
	_expect(not performance_panel.visible, "PERF UI mode did not hide the readout.")
	_expect(
		controller.get_node("DiagnosticModeButton").visible,
		"PERF UI mode hid the diagnostic control."
	)
	controller.call("set_diagnostic_mode", 0)
	_expect(performance_panel.visible, "Returning to baseline did not restore PERF UI.")

	controller.call("set_diagnostic_mode", 8)
	_expect(
		not bool(lining.get("batched_renderer_enabled")),
		"Original lining renderer comparison did not select the original path."
	)
	controller.call("set_diagnostic_mode", 0)
	_expect(
		bool(lining.get("batched_renderer_enabled")),
		"Returning to baseline did not restore batched lining renderer."
	)

	current_scene = null
	world.queue_free()
	await process_frame
	_finish()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("PERFORMANCE_DIAGNOSTIC_CONTROLS_TEST=PASS")
		quit(0)
	else:
		print("PERFORMANCE_DIAGNOSTIC_CONTROLS_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)
