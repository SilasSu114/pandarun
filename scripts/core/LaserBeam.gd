extends Area2D
class_name LaserBeam

var arena: RotatingArena
var sweep_enabled: bool = false
var sweep_a: Vector2
var sweep_b: Vector2
var sweep_speed: float = 0.6
var _t: float = 0.0
var _active: bool = true
var _visual: ColorRect
var _col: CollisionShape2D
var _ray: RayCast2D
var _base_size: Vector2
var _occlude: bool = true

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)

func setup(p_arena: RotatingArena, pos: Vector2, sz: Vector2, p_sweep: bool = false, p_a: Vector2 = Vector2.ZERO, p_b: Vector2 = Vector2.ZERO, p_speed: float = 0.6, p_occlude: bool = true) -> void:
	arena = p_arena
	position = pos
	_base_size = sz
	sweep_enabled = p_sweep
	sweep_a = p_a
	sweep_b = p_b
	sweep_speed = p_speed
	_occlude = p_occlude

	_col = CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = sz
	_col.shape = shape
	add_child(_col)

	_visual = ColorRect.new()
	_visual.position = -sz * 0.5
	_visual.size = sz
	_visual.color = Color(1.0, 0.12, 0.12, 0.85)
	add_child(_visual)

	if _occlude:
		_ray = RayCast2D.new()
		_ray.collision_mask = 1 | 4 # Blocked by solid platforms and movable boxes
		_ray.hit_from_inside = true
		if sz.y >= sz.x:
			_ray.position = Vector2(0, -sz.y * 0.5)
			_ray.target_position = Vector2(0, sz.y)
		else:
			_ray.position = Vector2(-sz.x * 0.5, 0)
			_ray.target_position = Vector2(sz.x, 0)
		add_child(_ray)

func _physics_process(delta: float) -> void:
	if not _active:
		return
	if sweep_enabled:
		_t += delta * sweep_speed
		var alpha := (sin(_t * TAU) + 1.0) * 0.5
		position = sweep_a.lerp(sweep_b, alpha)
	_visual.color.a = 0.72 + 0.25 * sin(Time.get_ticks_msec() * 0.012)

	if _occlude and _ray:
		_ray.force_raycast_update()
		var is_vert := _base_size.y >= _base_size.x
		var full_len := _base_size.y if is_vert else _base_size.x
		var actual_len := full_len
		if _ray.is_colliding():
			var hit_local := to_local(_ray.get_collision_point())
			if is_vert:
				actual_len = clampf(hit_local.y - _ray.position.y, 4.0, full_len)
			else:
				actual_len = clampf(hit_local.x - _ray.position.x, 4.0, full_len)

		var rect_shape := _col.shape as RectangleShape2D
		if is_vert:
			var center_y := -full_len * 0.5 + actual_len * 0.5
			_col.position = Vector2(0, center_y)
			rect_shape.size = Vector2(_base_size.x, actual_len)
			_visual.position = Vector2(-_base_size.x * 0.5, -full_len * 0.5)
			_visual.size = Vector2(_base_size.x, actual_len)
		else:
			var center_x := -full_len * 0.5 + actual_len * 0.5
			_col.position = Vector2(center_x, 0)
			rect_shape.size = Vector2(actual_len, _base_size.y)
			_visual.position = Vector2(-full_len * 0.5, -_base_size.y * 0.5)
			_visual.size = Vector2(actual_len, _base_size.y)

func _on_body_entered(body: Node2D) -> void:
	if _active and body is Player and arena:
		arena.trigger_death("触碰到高能扫描光束！")
