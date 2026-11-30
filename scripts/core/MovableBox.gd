extends CharacterBody2D
class_name MovableBox

const GRAVITY := 1020.0

@export var pushable: bool = true
@export var affected_by_gravity: bool = true
@export var box_id: String = ""

var world_rotating: bool = false
var _push_vx: float = 0.0
var _sprite: Sprite2D
var _col: CollisionShape2D

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	up_direction = Vector2.UP

func setup_visual(tex: Texture2D, target_size: Vector2) -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		add_child(_sprite)
	_sprite.texture = tex
	if tex:
		_sprite.scale = Vector2(
			target_size.x / float(tex.get_width()),
			target_size.y / float(tex.get_height())
		)
	if _col == null:
		_col = CollisionShape2D.new()
		add_child(_col)
	var shape := RectangleShape2D.new()
	shape.size = target_size
	_col.shape = shape

func set_texture(tex: Texture2D) -> void:
	if _sprite and tex:
		var old_size := Vector2(40, 40)
		if _col and _col.shape is RectangleShape2D:
			old_size = (_col.shape as RectangleShape2D).size
		_sprite.texture = tex
		_sprite.scale = Vector2(
			old_size.x / float(tex.get_width()),
			old_size.y / float(tex.get_height())
		)

func push(vx: float) -> void:
	if pushable and not world_rotating:
		_push_vx = vx

func _physics_process(delta: float) -> void:
	if world_rotating:
		return
	if affected_by_gravity and not is_on_floor():
		velocity.y += GRAVITY * delta
	elif is_on_floor():
		velocity.y = 0.0

	velocity.x = _push_vx
	_push_vx = move_toward(_push_vx, 0.0, 900.0 * delta)
	move_and_slide()
