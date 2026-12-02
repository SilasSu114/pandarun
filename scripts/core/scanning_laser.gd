class_name ScanningLaser
extends Node2D

@export var min_x: float = -418.0
@export var max_x: float = 418.0
@export var emitter_y: float = -422.0
@export var max_length: float = 846.0
@export var sweep_speed: float = 155.0
@export var start_going_left: bool = true
@export var active: bool = true

var _dir: float = -1.0
var _paused_by_rotation: bool = false
var _ray: RayCast2D
var _outer_line: Line2D
var _border_line: Line2D
var _core_line: Line2D
var _emitter_head: ColorRect
var _sparks: CPUParticles2D


func _ready() -> void:
	add_to_group("stage_dynamic")
	_dir = -1.0 if start_going_left else 1.0
	position = Vector2(max_x - 20.0 if start_going_left else min_x + 20.0, emitter_y)

	_ray = RayCast2D.new()
	_ray.target_position = Vector2(0, max_length)
	_ray.collide_with_bodies = true
	_ray.collide_with_areas = false
	_ray.hit_from_inside = true
	add_child(_ray)

	_outer_line = Line2D.new()
	_outer_line.width = 18.0
	_outer_line.default_color = Color(1.0, 0.1, 0.15, 0.28)
	add_child(_outer_line)

	_border_line = Line2D.new()
	_border_line.width = 10.0
	_border_line.default_color = Color(0.05, 0.02, 0.04, 0.95)
	add_child(_border_line)

	_core_line = Line2D.new()
	_core_line.width = 5.0
	_core_line.default_color = Color(1.0, 0.12, 0.12, 1.0)
	add_child(_core_line)

	_emitter_head = ColorRect.new()
	_emitter_head.position = Vector2(-12, -8)
	_emitter_head.size = Vector2(24, 14)
	_emitter_head.color = Color(1.0, 0.18, 0.2, 1.0)
	add_child(_emitter_head)

	_sparks = CPUParticles2D.new()
	_sparks.amount = 10
	_sparks.lifetime = 0.22
	_sparks.spread = 160.0
	_sparks.direction = Vector2(0, -1)
	_sparks.initial_velocity_min = 40.0
	_sparks.initial_velocity_max = 110.0
	_sparks.scale_amount_min = 3.0
	_sparks.scale_amount_max = 5.0
	_sparks.color = Color(1.0, 0.3, 0.25, 0.95)
	add_child(_sparks)


func set_physics_frozen(frozen: bool) -> void:
	# Pause sweeping during rotation tween without resetting position or direction
	_paused_by_rotation = frozen


func _physics_process(delta: float) -> void:
	visible = active
	if not active:
		return

	if not _paused_by_rotation:
		position.x += _dir * sweep_speed * delta
		if position.x <= min_x:
			position.x = min_x
			_dir = 1.0
		elif position.x >= max_x:
			position.x = max_x
			_dir = -1.0

	_ray.force_raycast_update()
	var end_local := Vector2(0, max_length)
	if _ray.is_colliding():
		var hit_pt := _ray.get_collision_point()
		end_local = to_local(hit_pt)
		if not _paused_by_rotation:
			var collider := _ray.get_collider()
			if collider is Player and not collider.is_dead:
				collider.die()

	var pts := PackedVector2Array([Vector2.ZERO, end_local])
	_outer_line.points = pts
	_border_line.points = pts
	_core_line.points = pts
	_sparks.position = end_local
	_sparks.emitting = _ray.is_colliding()
