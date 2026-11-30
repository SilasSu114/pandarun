extends StaticBody2D
class_name CorruptedPlatform

enum State { NORMAL, WARNING, CORRUPTED }

var arena: RotatingArena
var state: State = State.NORMAL
var _timer: float = 0.0
var _rect: ColorRect
var _kill_area: Area2D
var _player_on: Player = null

func setup(p_arena: RotatingArena, pos: Vector2, sz: Vector2, phase_offset: float = 0.0) -> void:
	arena = p_arena
	position = pos
	_timer = phase_offset
	collision_layer = 1
	collision_mask = 0

	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = sz
	col.shape = shape
	add_child(col)

	_rect = ColorRect.new()
	_rect.position = -sz * 0.5
	_rect.size = sz
	_rect.color = Color(0.25, 0.75, 0.45, 0.9)
	add_child(_rect)

	_kill_area = Area2D.new()
	_kill_area.collision_layer = 0
	_kill_area.collision_mask = 2
	var kcol := CollisionShape2D.new()
	var kshape := RectangleShape2D.new()
	kshape.size = sz + Vector2(4, 10)
	kcol.shape = kshape
	_kill_area.add_child(kcol)
	add_child(_kill_area)
	_kill_area.body_entered.connect(func(b): if b is Player: _player_on = b)
	_kill_area.body_exited.connect(func(b): if b == _player_on: _player_on = null)

func _process(delta: float) -> void:
	# Cycle: 2s NORMAL -> 1s WARNING -> 2s CORRUPTED -> repeat
	_timer = fmod(_timer + delta, 5.0)
	if _timer < 2.0:
		state = State.NORMAL
		_rect.color = Color(0.25, 0.75, 0.45, 0.92)
	elif _timer < 3.0:
		state = State.WARNING
		var pulse := 0.55 + 0.4 * sin(Time.get_ticks_msec() * 0.025)
		_rect.color = Color(0.95, 0.8, 0.1, pulse)
	else:
		state = State.CORRUPTED
		_rect.color = Color(0.95, 0.12, 0.12, 0.92)
		if _player_on != null and arena:
			arena.trigger_death("踩在受病毒污染的错误平台上！")
