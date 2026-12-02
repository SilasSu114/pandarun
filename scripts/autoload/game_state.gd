extends Node

signal glitch_pulse_requested(strength: float, duration: float)
signal status_log_updated(message: String)
signal objective_updated(text: String)

var current_level: int = 1
var current_sub_room: String = "main"
var level_flags: Dictionary = {}


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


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


func push_log(message: String) -> void:
	status_log_updated.emit(message)


func set_objective(text: String) -> void:
	objective_updated.emit(text)
