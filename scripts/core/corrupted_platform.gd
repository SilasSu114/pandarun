class_name CorruptedPlatform
extends StaticBody2D

@export var warn_duration: float = 1.2
@export var respawn_duration: float = 2.0

var _sprite: Sprite2D
var _col_shape: CollisionShape2D
var _state: int = 0  # 0=normal, 1=warning, 2=gone
var _timer: float = 0.0
var _active: bool = true


func setup(tex: Texture2D, stage_scale: float, rect: Rect2, start_active: bool = true) -> void:
	position = rect.get_center()
	_active = start_active
	visible = start_active

	# Sprite is full 1024x1024 layer offset to match body center
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.scale = Vector2(stage_scale, stage_scale)
	_sprite.position = -position
	add_child(_sprite)

	_col_shape = CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = rect.size
	_col_shape.shape = rc
	_col_shape.disabled = not start_active
	add_child(_col_shape)

	# Sensor slightly larger than collider so standing on ANY rotated side triggers it
	var sensor := Area2D.new()
	var ssh := CollisionShape2D.new()
	var src := RectangleShape2D.new()
	src.size = rect.size + Vector2(14, 14)
	ssh.shape = src
	sensor.add_child(ssh)
	sensor.body_entered.connect(func(b: Node2D) -> void:
		if b is Player and _active and _state == 0:
			_start_warning()
	)
	add_child(sensor)


func set_revealed(revealed: bool) -> void:
	_active = revealed
	visible = revealed
	_col_shape.set_deferred("disabled", not revealed)


func _start_warning() -> void:
	_state = 1
	_timer = warn_duration
	AudioManager.play_sfx("ui_click", 0.15)


func _process(delta: float) -> void:
	if not _active or _state == 0:
		return
	_timer -= delta
	if _state == 1:
		var pulse := 0.35 + 0.55 * absf(sin(_timer * 18.0))
		_sprite.modulate = Color(1.0, 0.45, 0.45, pulse)
		if _timer <= 0.0:
			_state = 2
			_timer = respawn_duration
			_sprite.modulate = Color(1.0, 0.3, 0.3, 0.12)
			_col_shape.set_deferred("disabled", true)
	elif _state == 2:
		if _timer <= 0.0:
			_state = 0
			_sprite.modulate = Color.WHITE
			_col_shape.set_deferred("disabled", false)
