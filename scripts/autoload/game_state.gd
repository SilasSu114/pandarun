extends Node

signal glitch_pulse_requested(strength: float, duration: float)
signal status_log_updated(message: String)
signal objective_updated(text: String)

var current_level: int = 1
var current_sub_room: String = "main"
var pending_sub_room: String = ""
var level_flags: Dictionary = {}
var _datamosh_layer: CanvasLayer
var _datamosh_rect: ColorRect
var _datamosh_busy: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	_build_datamosh_overlay()


func _build_datamosh_overlay() -> void:
	_datamosh_layer = CanvasLayer.new()
	_datamosh_layer.layer = 120
	_datamosh_layer.visible = false
	add_child(_datamosh_layer)

	_datamosh_rect = ColorRect.new()
	_datamosh_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_datamosh_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/datamosh_transition.gdshader")
	mat.set_shader_parameter("intensity", 0.0)
	_datamosh_rect.material = mat
	_datamosh_layer.add_child(_datamosh_rect)


func play_datamosh_transition(next_scene_path: String) -> void:
	if _datamosh_busy:
		return
	_datamosh_busy = true
	_datamosh_layer.visible = true
	var mat := _datamosh_rect.material as ShaderMaterial
	AudioManager.play_sfx("glitch_3", 0.04)

	# Phase 1 (0.0s -> 0.65s): Surge live screen into 100% Datamosh corruption
	var tw_in := create_tween()
	tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_in.tween_method(func(v: float) -> void: mat.set_shader_parameter("intensity", v), 0.0, 1.0, 0.65).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw_in.finished.connect(func() -> void:
		# Peak swap: seamlessly switch scene underneath 100% glitch!
		get_tree().change_scene_to_file(next_scene_path)
		AudioManager.play_sfx("rotate", 0.05)
		await get_tree().process_frame
		# Phase 2 (0.65s -> 1.25s): Reassemble signal cleanly into next level!
		var tw_out := create_tween()
		tw_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw_out.tween_method(func(v: float) -> void: mat.set_shader_parameter("intensity", v), 1.0, 0.0, 0.60).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw_out.finished.connect(func() -> void:
			_datamosh_layer.visible = false
			_datamosh_busy = false
		)
	)


func _on_node_added(node: Node) -> void:
	if node is BaseButton or node is Slider:
		(node as Control).focus_mode = Control.FOCUS_NONE


func reset_level_flags() -> void:
	level_flags.clear()


func set_flag(key: String, value: Variant = true) -> void:
	level_flags[key] = value


func has_flag(key: String) -> bool:
	return bool(level_flags.get(key, false))


func request_glitch(strength: float = 0.6, duration: float = 0.22) -> void:
	glitch_pulse_requested.emit(strength, duration)
	AudioManager.play_glitch(strength)


func push_log(message: String) -> void:
	status_log_updated.emit(message)


func set_objective(text: String) -> void:
	objective_updated.emit(text)
