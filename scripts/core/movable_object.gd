class_name MovableObject
extends CharacterBody2D

@export var object_id: String = "box"
@export var gravity: float = 1550.0

var _physics_frozen: bool = false
var is_grabbed: bool = false
var sprite: Sprite2D


func _ready() -> void:
	add_to_group("stage_dynamic")
	add_to_group("keep_upright")
	add_to_group("movable")
	up_direction = Vector2.UP
	# Disable moving-platform carry so Player wiggling underneath NEVER drags this object horizontally!
	platform_floor_layers = 0
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING


func setup_visual(tex: Texture2D, target_scale: Vector2, col_size: Vector2) -> void:
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.scale = target_scale
	add_child(sprite)

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = col_size
	col.shape = rect
	add_child(col)


func set_physics_frozen(frozen: bool) -> void:
	_physics_frozen = frozen
	if frozen:
		velocity = Vector2.ZERO
		is_grabbed = false


func set_grabbed(grabbed: bool) -> void:
	is_grabbed = grabbed
	if sprite:
		sprite.modulate = Color(1.25, 1.35, 1.15, 1.0) if grabbed else Color.WHITE


func _physics_process(delta: float) -> void:
	if _physics_frozen or is_grabbed:
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, 980.0)
	velocity.x = 0.0
	move_and_slide()


func drive_grabbed_step(delta: float, vx: float) -> void:
	if _physics_frozen:
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, 980.0)
	velocity.x = vx
	move_and_slide()
