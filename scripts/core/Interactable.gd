extends Area2D
class_name Interactable

signal triggered(actor: Node)

var prompt_text: String = "[E] 交互"
var auto_trigger: bool = false
var is_active: bool = true
var sprite: Sprite2D
var _col: CollisionShape2D

func _ready() -> void:
	collision_layer = 8
	collision_mask = 2 | 4
	body_entered.connect(_on_body_entered)

func setup(pos: Vector2, sz: Vector2, tex_path: String = "", prompt: String = "[E] 交互", auto: bool = false) -> void:
	position = pos
	prompt_text = prompt
	auto_trigger = auto

	if _col == null:
		_col = CollisionShape2D.new()
		add_child(_col)
	var shape := RectangleShape2D.new()
	shape.size = sz
	_col.shape = shape

	if tex_path != "":
		var tex := load(tex_path) as Texture2D
		if sprite == null:
			sprite = Sprite2D.new()
			add_child(sprite)
		sprite.texture = tex
		if tex:
			sprite.scale = Vector2(sz.x / float(tex.get_width()), sz.y / float(tex.get_height()))

func set_texture(tex_path: String, sz: Vector2) -> void:
	var tex := load(tex_path) as Texture2D
	if sprite == null:
		sprite = Sprite2D.new()
		add_child(sprite)
	sprite.texture = tex
	if tex:
		sprite.scale = Vector2(sz.x / float(tex.get_width()), sz.y / float(tex.get_height()))

func get_prompt_text() -> String:
	if not is_active or auto_trigger:
		return ""
	return prompt_text

func interact(actor: Node) -> void:
	if not is_active:
		return
	triggered.emit(actor)

func _on_body_entered(body: Node2D) -> void:
	if is_active and auto_trigger and body is Player:
		triggered.emit(body)
