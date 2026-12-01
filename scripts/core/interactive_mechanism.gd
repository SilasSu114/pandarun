class_name InteractiveMechanism
extends Area2D

signal interacted(player: Node)

@export var prompt_text: String = "交互"
@export var one_shot: bool = false
@export var enabled: bool = true

var _triggered: bool = false


func _ready() -> void:
	add_to_group("interactable")


func can_interact() -> bool:
	if not enabled:
		return false
	if one_shot and _triggered:
		return false
	return true


func interact(player: Node) -> void:
	if not can_interact():
		return
	_triggered = true
	AudioManager.play_sfx("interact")
	interacted.emit(player)
