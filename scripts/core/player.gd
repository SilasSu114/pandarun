class_name Player
extends CharacterBody2D

signal died

@export var move_speed: float = 325.0
@export var jump_velocity: float = -710.0
@export var gravity: float = 1600.0
@export var coyote_time: float = 0.11
@export var jump_buffer_time: float = 0.11
@export var max_jumps: int = 1
@export var can_cling_walls: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _jumps_used: int = 0
var _physics_frozen: bool = false
var _was_on_floor: bool = false
var _nearby_interactables: Array[Node] = []
var _nearby_movables: Array[MovableObject] = []
var _nearby_solids: Array[StaticBody2D] = []
var _grabbed_object: MovableObject = null
var _grab_offset_x: float = 0.0
var _is_clinging: bool = false
var _facing: int = 1
var _base_sprite_scale := Vector2(0.30, 0.30)
var is_dead: bool = false

var visual_pivot: Node2D
var sprite: AnimatedSprite2D
var prompt_badge: PanelContainer
var prompt_label: Label
var dust_particles: CPUParticles2D


func _ready() -> void:
	add_to_group("stage_dynamic")
	add_to_group("keep_upright")
	up_direction = Vector2.UP
	# Prevent carrying or being carried by MovableObjects when stacked vertically
	platform_floor_layers = 0
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	_build_visuals()
	_build_interact_zone()


func _build_visuals() -> void:
	visual_pivot = Node2D.new()
	visual_pivot.position = Vector2(0, 26)
	add_child(visual_pivot)

	sprite = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	_load_anim(frames, "idle", "res://assets/player/idle", 4.0, true)
	_load_anim(frames, "walk", "res://assets/player/walk", 11.0, true)
	_load_anim(frames, "jump", "res://assets/player/jump", 8.0, false)
	sprite.sprite_frames = frames
	sprite.scale = _base_sprite_scale
	sprite.position = Vector2(0, -26)
	sprite.play("idle")
	visual_pivot.add_child(sprite)

	dust_particles = CPUParticles2D.new()
	dust_particles.position = Vector2(0, 28)
	dust_particles.emitting = false
	dust_particles.one_shot = true
	dust_particles.explosiveness = 0.9
	dust_particles.amount = 10
	dust_particles.lifetime = 0.28
	dust_particles.direction = Vector2(0, -1)
	dust_particles.spread = 75.0
	dust_particles.initial_velocity_min = 45.0
	dust_particles.initial_velocity_max = 120.0
	dust_particles.gravity = Vector2(0, 260)
	dust_particles.scale_amount_min = 4.0
	dust_particles.scale_amount_max = 7.0
	dust_particles.color = Color(0.55, 1.0, 0.78, 0.9)
	add_child(dust_particles)

	prompt_badge = PanelContainer.new()
	prompt_badge.position = Vector2(-34, -76)
	prompt_badge.size = Vector2(68, 28)
	prompt_badge.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.08, 0.52, 0.95)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.35, 1.0, 0.65, 1.0)
	prompt_badge.add_theme_stylebox_override("panel", sb)
	prompt_label = Label.new()
	prompt_label.text = " [E] "
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 15)
	prompt_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.65))
	prompt_badge.add_child(prompt_label)
	add_child(prompt_badge)


func _load_anim(frames: SpriteFrames, anim_name: String, dir_path: String, fps: float, loop: bool) -> void:
	if not frames.has_animation(anim_name):
		frames.add_animation(anim_name)
	frames.set_animation_speed(anim_name, fps)
	frames.set_animation_loop(anim_name, loop)
	var idx := 0
	while idx < 32:
		var p := "%s/frame_%02d.png" % [dir_path, idx]
		if ResourceLoader.exists(p):
			var tex: Texture2D = load(p)
			if tex:
				frames.add_frame(anim_name, tex)
		else:
			break
		idx += 1


func _build_interact_zone() -> void:
	var zone := Area2D.new()
	zone.name = "InteractZone"
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	# Tightly hugs player body (44x54) so [E] only appears upon actual contact!
	rect.size = Vector2(54, 60)
	shape.shape = rect
	zone.add_child(shape)
	zone.area_entered.connect(func(area: Area2D) -> void:
		if area.is_in_group("interactable") and not _nearby_interactables.has(area):
			_nearby_interactables.append(area)
	)
	zone.area_exited.connect(func(area: Area2D) -> void:
		_nearby_interactables.erase(area)
	)
	zone.body_entered.connect(func(body: Node2D) -> void:
		if body is MovableObject and not _nearby_movables.has(body):
			_nearby_movables.append(body)
	)
	zone.body_exited.connect(func(body: Node2D) -> void:
		if body is MovableObject:
			_nearby_movables.erase(body)
	)
	add_child(zone)

	# Tight sensor for clinging to solid obstacles/platforms when holding [E]
	var cling_zone := Area2D.new()
	cling_zone.name = "ClingZone"
	var csh := CollisionShape2D.new()
	var crc := RectangleShape2D.new()
	crc.size = Vector2(64, 72)
	csh.shape = crc
	cling_zone.add_child(csh)
	cling_zone.body_entered.connect(func(body: Node2D) -> void:
		if body is StaticBody2D and not _nearby_solids.has(body):
			_nearby_solids.append(body)
	)
	cling_zone.body_exited.connect(func(body: Node2D) -> void:
		if body is StaticBody2D:
			_nearby_solids.erase(body)
	)
	add_child(cling_zone)


func set_physics_frozen(frozen: bool) -> void:
	_physics_frozen = frozen
	if frozen:
		velocity = Vector2.ZERO
		_release_grab()
	else:
		# Grant a fresh air-jump recovery after a forced rotation if double-jump is unlocked
		if max_jumps > 1:
			_jumps_used = mini(_jumps_used, max_jumps - 1)


func die() -> void:
	if is_dead:
		return
	is_dead = true
	set_physics_frozen(true)
	visible = false
	AudioManager.play_sfx("death")
	GameState.request_glitch(0.95, 0.4)
	died.emit()


func _release_grab() -> void:
	if is_instance_valid(_grabbed_object):
		remove_collision_exception_with(_grabbed_object)
		_grabbed_object.set_grabbed(false)
	_grabbed_object = null


func _squash(sx: float, sy: float) -> void:
	visual_pivot.scale = Vector2(sx, sy)
	var tw := create_tween()
	tw.tween_property(visual_pivot, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _emit_dust() -> void:
	dust_particles.restart()
	dust_particles.emitting = true


func _unhandled_input(event: InputEvent) -> void:
	if _physics_frozen or is_dead:
		return
	if event.is_action_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	elif event.is_action_pressed("interact"):
		var target := _get_nearest_interactable()
		if target and target.has_method("interact"):
			get_viewport().set_input_as_handled()
			target.interact(self)
			return
		var mov := _get_nearest_movable()
		if mov:
			get_viewport().set_input_as_handled()
			_grabbed_object = mov
			_grab_offset_x = mov.global_position.x - global_position.x
			add_collision_exception_with(_grabbed_object)
			_grabbed_object.set_grabbed(true)
			AudioManager.play_sfx("ui_click")
	elif event.is_action_released("interact"):
		_release_grab()


func _physics_process(delta: float) -> void:
	if _physics_frozen or is_dead:
		return

	# Clean stale solid refs
	_nearby_solids = _nearby_solids.filter(func(s: StaticBody2D) -> bool: return is_instance_valid(s) and s.visible)

	# Wall/Obstacle Cling (Process Anchor) when holding [E]
	var wants_cling := can_cling_walls and Input.is_action_pressed("interact") and _grabbed_object == null and not _nearby_solids.is_empty()
	if wants_cling and not _is_clinging:
		_is_clinging = true
		_jumps_used = 0
		sprite.modulate = Color(0.55, 1.35, 1.2, 1.0)
		AudioManager.play_sfx("ui_click", 0.08)
	elif not wants_cling and _is_clinging:
		_is_clinging = false
		sprite.modulate = Color.WHITE

	if _is_clinging:
		velocity = Vector2.ZERO
		if _jump_buffer_timer > 0.0:
			_is_clinging = false
			sprite.modulate = Color.WHITE
			velocity.y = jump_velocity
			_jump_buffer_timer = 0.0
			_jumps_used = 1
			_squash(0.80, 1.24)
			_emit_dust()
			AudioManager.play_sfx("jump")
		else:
			prompt_badge.visible = true
			prompt_label.text = "⚓ 锚定中"
			prompt_badge.position.y = -76.0
			return

	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		_squash(1.22, 0.80)
		_emit_dust()
	_was_on_floor = on_floor

	if on_floor:
		_coyote_timer = coyote_time
		_jumps_used = 0
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity.y = minf(velocity.y + gravity * delta, 1020.0)

	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	var pinned := _is_pinned_under_movable()
	var dir := Input.get_axis("move_left", "move_right")
	var spd := move_speed
	if _grabbed_object != null:
		spd = move_speed * 0.68
	elif pinned:
		spd = move_speed * 0.45
	velocity.x = lerpf(velocity.x, dir * spd, 0.35 if on_floor else 0.2)
	if absf(dir) > 0.1 and _grabbed_object == null:
		_facing = 1 if dir > 0 else -1
		sprite.flip_h = _facing > 0

	var pushing_box := false
	var box_vx := 0.0
	if _grabbed_object != null:
		var dy := absf(global_position.y - _grabbed_object.global_position.y)
		var dx := absf(global_position.x - _grabbed_object.global_position.x)
		if not is_instance_valid(_grabbed_object) or not Input.is_action_pressed("interact") or dy >= 42.0 or dx > 115.0:
			_release_grab()
		else:
			var target_x := global_position.x + _grab_offset_x
			var corr := clampf(target_x - _grabbed_object.global_position.x, -36.0, 36.0) * 6.0
			box_vx = velocity.x + corr
			pushing_box = (velocity.x * _grab_offset_x) > 0.0

	if _jump_buffer_timer > 0.0 and _grabbed_object == null and not pinned:
		if _coyote_timer > 0.0:
			velocity.y = jump_velocity
			_coyote_timer = 0.0
			_jump_buffer_timer = 0.0
			_jumps_used = 1
			_squash(0.82, 1.22)
			_emit_dust()
			AudioManager.play_sfx("jump")
		elif _jumps_used < max_jumps:
			velocity.y = jump_velocity * 0.92
			_jump_buffer_timer = 0.0
			_jumps_used += 1
			_squash(0.78, 1.25)
			_emit_dust()
			AudioManager.play_sfx("jump", 0.02)

	# With collision exception active between player & grabbed box:
	# 1. Move box first when pushing; if box hits a wall, stop player cleanly at exact grab offset (zero stutter!).
	# 2. Move player first when pulling, then smoothly pull box along!
	if _grabbed_object != null and pushing_box:
		var box_before_x := _grabbed_object.global_position.x
		_grabbed_object.drive_grabbed_step(delta, velocity.x)
		var box_dx := _grabbed_object.global_position.x - box_before_x
		if absf(velocity.x) > 5.0 and absf(box_dx) < 0.05:
			velocity.x = 0.0
		move_and_slide()
		# Keep player cleanly behind the box if box stopped against a wall
		if _grab_offset_x > 0.0:
			global_position.x = minf(global_position.x, _grabbed_object.global_position.x - _grab_offset_x)
		elif _grab_offset_x < 0.0:
			global_position.x = maxf(global_position.x, _grabbed_object.global_position.x - _grab_offset_x)
	elif _grabbed_object != null:
		move_and_slide()
		_grabbed_object.drive_grabbed_step(delta, box_vx)
	else:
		move_and_slide()
	_update_animation()

	var inter := _get_nearest_interactable()
	var mov := _get_nearest_movable()
	if inter != null:
		prompt_badge.visible = true
		prompt_label.text = " [E] "
	elif mov != null:
		prompt_badge.visible = true
		prompt_label.text = "按住E推拉"
	elif can_cling_walls and not _nearby_solids.is_empty():
		prompt_badge.visible = true
		prompt_label.text = "按住E贴墙"
	else:
		prompt_badge.visible = false
	if prompt_badge.visible:
		prompt_badge.position.y = -76.0 + sin(Time.get_ticks_msec() * 0.008) * 4.0


func _update_animation() -> void:
	if not is_on_floor():
		if sprite.animation != "jump":
			sprite.play("jump")
	elif absf(velocity.x) > 18.0:
		if sprite.animation != "walk":
			sprite.play("walk")
	else:
		if sprite.animation != "idle":
			sprite.play("idle")


func _get_nearest_interactable() -> Node:
	var best: Node = null
	var best_dist := INF
	for item in _nearby_interactables:
		if not is_instance_valid(item):
			continue
		if item.has_method("can_interact") and not item.can_interact():
			continue
		var d := global_position.distance_squared_to((item as Node2D).global_position)
		if d < best_dist:
			best_dist = d
			best = item
	return best


func _get_nearest_movable() -> MovableObject:
	var best: MovableObject = null
	var best_dist := INF
	for item in _nearby_movables:
		if not is_instance_valid(item):
			continue
		# Only allow grabbing when horizontally beside the object (never when standing on top or pinned below!)
		if absf(global_position.y - item.global_position.y) >= 36.0:
			continue
		var d := global_position.distance_squared_to(item.global_position)
		if d < best_dist:
			best_dist = d
			best = item
	return best


func _is_pinned_under_movable() -> bool:
	for item in _nearby_movables:
		if not is_instance_valid(item):
			continue
		if item.global_position.y < global_position.y - 22.0 and absf(item.global_position.x - global_position.x) < 42.0:
			return true
	return false
