class_name PatrolVirus
extends Area2D

@export var patrol_speed: float = 95.0

var _p1: Vector2
var _p2: Vector2
var _t: float = 0.5
var _dir: float = 1.0
var _frozen: bool = false
var _active: bool = true
var _sprite: Sprite2D


func setup(tex: Texture2D, stage_scale: float, point_a: Vector2, point_b: Vector2, col_size: Vector2, start_active: bool = true) -> void:
	add_to_group("stage_dynamic")
	_p1 = point_a
	_p2 = point_b
	position = _p1.lerp(_p2, 0.5)
	_active = start_active
	visible = start_active

	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.scale = Vector2(stage_scale, stage_scale)
	add_child(_sprite)

	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = col_size
	sh.shape = rc
	add_child(sh)

	body_entered.connect(func(b: Node2D) -> void:
		if _active and (b is Player or b is MagnetPlayer) and not b.get("is_dead"):
			b.die()
	)


func set_revealed(revealed: bool) -> void:
	_active = revealed
	visible = revealed


func set_physics_frozen(frozen: bool) -> void:
	_frozen = frozen


func _physics_process(delta: float) -> void:
	if not _active or _frozen:
		return
	var dist := maxf(_p1.distance_to(_p2), 1.0)
	_t += (_dir * patrol_speed / dist) * delta
	if _t >= 1.0:
		_t = 1.0
		_dir = -1.0
	elif _t <= 0.0:
		_t = 0.0
		_dir = 1.0
	position = _p1.lerp(_p2, _t)
