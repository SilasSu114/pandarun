extends CharacterBody2D
class_name Player

const SPEED := 205.0
const JUMP_VELOCITY := -390.0
const GRAVITY := 1020.0
const TARGET_SIZE := 44.0

var world_rotating: bool = false
var wait_for_landing: bool = false
var input_locked: bool = false
var was_on_floor: bool = false

var _anim: AnimatedSprite2D
var _prompt_label: Label
var _interact_area: Area2D
var _nearby_interactables: Array = []

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 # World (1) + MovableBox (4)
	up_direction = Vector2.UP
	_build_visuals()
	_build_collision()
	_build_interact_area()

func _build_visuals() -> void:
	_anim = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()

	# Idle
	frames.add_animation("idle")
	frames.set_animation_speed("idle", 4.0)
	var idle_tex := load("res://assets/extracted/player_idle/layer_01.png") as Texture2D
	if idle_tex:
		frames.add_frame("idle", idle_tex)

	# Walk
	frames.add_animation("walk")
	frames.set_animation_speed("walk", 10.0)
	for i in range(1, 6):
		var t := load("res://assets/extracted/player_walk/layer_%02d.png" % i) as Texture2D
		if t:
			frames.add_frame("walk", t)

	# Jump
	frames.add_animation("jump")
	frames.set_animation_speed("jump", 6.0)
	for i in range(1, 3):
		var t := load("res://assets/extracted/player_jump/layer_%02d.png" % i) as Texture2D
		if t:
			frames.add_frame("jump", t)

	_anim.sprite_frames = frames
	_anim.play("idle")
	if idle_tex:
		var s := TARGET_SIZE / maxf(idle_tex.get_width(), idle_tex.get_height())
		_anim.scale = Vector2(s, s)
	add_child(_anim)

	_prompt_label = Label.new()
	_prompt_label.text = ""
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.position = Vector2(-50, -44)
	_prompt_label.size = Vector2(100, 22)
	_prompt_label.add_theme_font_size_override("font_size", 13)
	_prompt_label.add_theme_color_override("font_color", Color(1, 1, 0.3))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_prompt_label.add_theme_constant_override("outline_size", 4)
	add_child(_prompt_label)

func _build_collision() -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(28, 34)
	col.shape = shape
	add_child(col)

func _build_interact_area() -> void:
	_interact_area = Area2D.new()
	_interact_area.collision_layer = 0
	_interact_area.collision_mask = 8 | 4 # Interactables (8) + MovableBox (4)
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 34.0
	col.shape = shape
	_interact_area.add_child(col)
	add_child(_interact_area)
	_interact_area.area_entered.connect(_on_area_entered)
	_interact_area.area_exited.connect(_on_area_exited)
	_interact_area.body_entered.connect(_on_body_entered)
	_interact_area.body_exited.connect(_on_body_exited)

func _on_area_entered(area: Area2D) -> void:
	if area not in _nearby_interactables:
		_nearby_interactables.append(area)

func _on_area_exited(area: Area2D) -> void:
	_nearby_interactables.erase(area)

func _on_body_entered(body: Node2D) -> void:
	if body is MovableBox and body not in _nearby_interactables:
		_nearby_interactables.append(body)

func _on_body_exited(body: Node2D) -> void:
	_nearby_interactables.erase(body)

func _physics_process(delta: float) -> void:
	if world_rotating:
		return

	# Gravity always pulls global DOWN
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		if not was_on_floor:
			AudioManager.play_sfx("land")
		if wait_for_landing:
			wait_for_landing = false
	was_on_floor = is_on_floor()

	var can_move := (not input_locked) and (not wait_for_landing)
	var dir := 0.0
	if can_move:
		dir = Input.get_axis("move_left", "move_right")
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
			AudioManager.play_sfx("jump")

	if dir != 0.0:
		velocity.x = dir * SPEED
		_anim.flip_h = dir < 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED * 12.0 * delta)

	move_and_slide()

	# Push MovableBox when pressing E (or walking into it while holding E)
	if can_move:
		_handle_pushing(dir)

	# Update animation
	if not is_on_floor():
		_anim.play("jump")
	elif absf(velocity.x) > 10.0:
		_anim.play("walk")
	else:
		_anim.play("idle")

	# Update interaction prompt
	_update_prompt()

	if can_move and Input.is_action_just_pressed("interact"):
		_trigger_interact()

func _handle_pushing(dir: float) -> void:
	if not Input.is_action_pressed("interact"):
		return
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is MovableBox and collider.pushable:
			var normal := col.get_normal()
			if absf(normal.x) > 0.5:
				collider.push(-normal.x * 135.0)

func _update_prompt() -> void:
	var best_text := ""
	for obj in _nearby_interactables:
		if not is_instance_valid(obj):
			continue
		if obj.has_method("get_prompt_text"):
			var t: String = obj.get_prompt_text()
			if t != "":
				best_text = t
				break
		elif obj is MovableBox and obj.pushable:
			best_text = "[E] 推动"
	_prompt_label.text = best_text

func _trigger_interact() -> void:
	for obj in _nearby_interactables:
		if not is_instance_valid(obj):
			continue
		if obj.has_method("interact"):
			obj.interact(self)
			AudioManager.play_sfx("interact")
			return
	# If near a pushable box and tapped E, give it a nudge in facing direction
	for obj in _nearby_interactables:
		if is_instance_valid(obj) and obj is MovableBox and obj.pushable:
			var push_dir := -1.0 if _anim.flip_h else 1.0
			if obj.global_position.x > global_position.x:
				push_dir = 1.0
			elif obj.global_position.x < global_position.x:
				push_dir = -1.0
			obj.push(push_dir * 160.0)
			AudioManager.play_sfx("interact")
			return
