class_name RotationStage
extends Node2D

signal rotation_started(target_steps: int)
signal rotation_finished(current_steps: int)

@export var rotation_duration: float = 0.24
@export var allow_player_rotation: bool = true

var rotation_steps: int = 0
var is_rotating: bool = false
var _rotate_buffer: float = 0.0


func _process(delta: float) -> void:
	if _rotate_buffer > 0.0:
		_rotate_buffer = maxf(0.0, _rotate_buffer - delta)
		if not is_rotating and allow_player_rotation:
			_rotate_buffer = 0.0
			rotate_clockwise()
	if is_rotating:
		_keep_upright_children()


func _unhandled_input(event: InputEvent) -> void:
	if not allow_player_rotation:
		return
	if event.is_action_pressed("rotate_cw"):
		get_viewport().set_input_as_handled()
		if is_rotating:
			_rotate_buffer = 0.14
		else:
			rotate_clockwise()


func rotate_clockwise() -> void:
	if is_rotating:
		return
	is_rotating = true
	var next_steps := (rotation_steps + 1) % 4
	rotation_started.emit(next_steps)
	_set_children_frozen(true)

	AudioManager.play_sfx("rotate")
	GameState.request_glitch(0.35, rotation_duration)

	var target_rot := rotation + PI * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "rotation", target_rot, rotation_duration)
	tween.finished.connect(func() -> void:
		rotation_steps = next_steps
		rotation = float(rotation_steps) * PI * 0.5
		_keep_upright_children()
		_set_children_frozen(false)
		is_rotating = false
		rotation_finished.emit(rotation_steps)
	)


func _set_children_frozen(frozen: bool) -> void:
	for node in get_tree().get_nodes_in_group("stage_dynamic"):
		if is_ancestor_of(node) and node.has_method("set_physics_frozen"):
			node.set_physics_frozen(frozen)


func _keep_upright_children() -> void:
	for node in get_tree().get_nodes_in_group("keep_upright"):
		if is_ancestor_of(node) and node is Node2D:
			(node as Node2D).rotation = -rotation
