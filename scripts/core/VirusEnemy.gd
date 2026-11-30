extends Area2D
class_name VirusEnemy

var arena: RotatingArena
var start_pos: Vector2
var end_pos: Vector2
var speed: float = 0.45
var _t: float = 0.0

func setup(p_arena: RotatingArena, p_start: Vector2, p_end: Vector2, sz: Vector2, tex_path: String, p_speed: float = 0.45) -> void:
	arena = p_arena
	start_pos = p_start
	end_pos = p_end
	position = p_start
	speed = p_speed

	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)

	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = sz * 0.82
	col.shape = shape
	add_child(col)

	var sp := Sprite2D.new()
	var tex := load(tex_path) as Texture2D
	sp.texture = tex
	if tex:
		sp.scale = Vector2(sz.x / float(tex.get_width()), sz.y / float(tex.get_height()))
	add_child(sp)

func _process(delta: float) -> void:
	_t += delta * speed
	var alpha := (sin(_t * TAU) + 1.0) * 0.5
	position = start_pos.lerp(end_pos, alpha)

func _on_body_entered(body: Node2D) -> void:
	if body is Player and arena:
		arena.trigger_death("被红色病毒实体感染！")
