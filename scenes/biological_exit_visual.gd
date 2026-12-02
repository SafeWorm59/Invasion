extends Sprite2D

const FRAME_SIZE := Vector2(887.0, 887.0)
const OPEN_FRAME_X := 887.0
const BREATH_SCALE := 1.025
const BREATH_HALF_CYCLE := 1.1

var is_unlocked: bool = false
var _base_scale := Vector2.ONE
var _breath_tween: Tween


func _ready() -> void:
	_base_scale = scale
	region_enabled = true
	region_rect = Rect2(Vector2.ZERO, FRAME_SIZE)


func set_unlocked(unlocked: bool) -> void:
	if is_unlocked == unlocked:
		return

	is_unlocked = unlocked
	region_rect = Rect2(
		Vector2(OPEN_FRAME_X if unlocked else 0.0, 0.0),
		FRAME_SIZE
	)

	if unlocked:
		_start_breathing()
	else:
		_stop_breathing()
		modulate = Color.WHITE


func is_breathing() -> bool:
	return _breath_tween != null and _breath_tween.is_running()


func _start_breathing() -> void:
	_stop_breathing()
	modulate = Color.WHITE
	_breath_tween = create_tween().set_loops()
	_breath_tween.tween_property(
		self,
		"scale",
		_base_scale * BREATH_SCALE,
		BREATH_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath_tween.tween_property(
		self,
		"scale",
		_base_scale,
		BREATH_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_breathing() -> void:
	if _breath_tween != null and _breath_tween.is_running():
		_breath_tween.kill()
	_breath_tween = null
	scale = _base_scale
