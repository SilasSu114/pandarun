class_name MagnetPlayer
extends CharacterBody2D

signal died
signal magnet_status_changed(status_text: String)
signal first_launch_started

enum MoveState { FREE, ATTACHED, LAUNCHING }

var cell_size: float = 960.0 / 34.0
var run_speed: float = 185.0
var jump_velocity: float = -385.0
var gravity: float = 794.1
var max_fall: float = 565.0
var v_max: float = 790.6
var v_min: float = 316.2
var charge_min_s: float = 0.15
var charge_full_s: float = 0.80
var attach_range: float = 12.0
var half_ext: float = 12.0
var attach_action: String = "interact"  # Unified [E] hold-to-attach & release-to-launch across Lv.4 FINAL & Lv.5!
var allow_bottom_attach: bool = false   # Only enabled in Lv.4 FINAL (4-wall rotated arena); disabled in Lv.5!

var state: int = MoveState.FREE
var is_dead: bool = false
var _frozen: bool = false
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _was_on_floor: bool = false
var _facing: int = 1
var _has_launched_once: bool = false

# Level geometry registries
var _magnets: Array[Dictionary] = []  # {id, rect, powered, delta_pos, overload_limit, on_overheat}
var _repel_pads: Array[Dictionary] = []  # {id, rect, normal, speed_cells, lift_cells, panel}
var _one_way_rects: Array[Rect2] = []
var _solid_rects: Array[Rect2] = []

# Magnet attach & launch state
var _attached_magnet: Dictionary = {}
var _attach_normal: Vector2 = Vector2.UP
var _charge_time: float = 0.0
var _overload_timer: float = 0.0
var _ignore_magnet_id: String = ""
var _ignore_timer: float = 0.0
var _interact_suppress_timer: float = 0.0
var _launch_grace_timer: float = 0.0
var _launch_was_vertical: bool = false
var _repel_cooldown: Dictionary = {}  # pad_id -> remaining seconds
var _last_status: String = ""

var _nearby_interactables: Array[Node] = []

var visual_pivot: Node2D
var sprite: AnimatedSprite2D
var prompt_badge: PanelContainer
var dust_particles: CPUParticles2D
var overlay_drawer: Node2D


func configure_grid(c_size: float) -> void:
	cell_size = c_size
	run_speed = 205.0 * (cell_size / 32.0)
	gravity = 28.125 * cell_size
	max_fall = 20.0 * cell_size
	v_max = 24.5 * cell_size
	v_min = 0.42 * v_max
	jump_velocity = -sqrt(2.0 * gravity * 3.25 * cell_size)
	attach_range = maxf(24.0, 0.95 * cell_size)
	half_ext = cell_size * 0.42


func set_level_geometry(magnets: Array[Dictionary], one_ways: Array[Rect2], solids: Array[Rect2], repels: Array[Dictionary] = []) -> void:
	_magnets = magnets
	_one_way_rects = one_ways
	_solid_rects = solids
	_repel_pads = repels


func _ready() -> void:
	add_to_group("stage_dynamic")
	add_to_group("keep_upright")
	up_direction = Vector2.UP
	platform_floor_layers = 0
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	_build_visuals()
	_build_collider_and_interact()
	_emit_status("待机")


func _build_visuals() -> void:
	visual_pivot = Node2D.new()
	visual_pivot.position = Vector2(0, half_ext)
	add_child(visual_pivot)

	sprite = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	_load_anim(frames, "idle", "res://assets/player/idle", 4.0, true)
	_load_anim(frames, "walk", "res://assets/player/walk", 11.0, true)
	_load_anim(frames, "jump", "res://assets/player/jump", 8.0, false)
	sprite.sprite_frames = frames
	var sp_scale := clampf((cell_size * 2.35) / 256.0, 0.26, 0.32)
	sprite.scale = Vector2(sp_scale, sp_scale)
	sprite.position = Vector2(0, -26.0 * (sp_scale / 0.30))
	sprite.play("idle")
	visual_pivot.add_child(sprite)

	dust_particles = CPUParticles2D.new()
	dust_particles.position = Vector2(0, half_ext)
	dust_particles.emitting = false
	dust_particles.one_shot = true
	dust_particles.explosiveness = 0.9
	dust_particles.amount = 10
	dust_particles.lifetime = 0.26
	dust_particles.spread = 80.0
	dust_particles.direction = Vector2(0, -1)
	dust_particles.initial_velocity_min = 40.0
	dust_particles.initial_velocity_max = 110.0
	dust_particles.scale_amount_min = 3.0
	dust_particles.scale_amount_max = 5.0
	dust_particles.color = Color(0.25, 0.95, 1.0, 0.9)
	add_child(dust_particles)

	prompt_badge = PanelContainer.new()
	prompt_badge.position = Vector2(-24, -64)
	prompt_badge.size = Vector2(48, 24)
	prompt_badge.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.08, 0.52, 0.95)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.35, 1.0, 0.65, 1.0)
	prompt_badge.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = " [E] "
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.65))
	prompt_badge.add_child(lbl)
	add_child(prompt_badge)

	overlay_drawer = Node2D.new()
	overlay_drawer.z_index = 25
	overlay_drawer.draw.connect(_draw_magnet_overlay)
	add_child(overlay_drawer)


func _build_collider_and_interact() -> void:
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(half_ext * 2.0, half_ext * 2.0)
	col.shape = rect
	add_child(col)

	var zone := Area2D.new()
	var zsh := CollisionShape2D.new()
	var zrc := RectangleShape2D.new()
	zrc.size = Vector2(cell_size * 1.35, cell_size * 1.35)
	zsh.shape = zrc
	zone.add_child(zsh)
	zone.area_entered.connect(func(area: Area2D) -> void:
		if area.is_in_group("interactable") and not _nearby_interactables.has(area):
			_nearby_interactables.append(area)
	)
	zone.area_exited.connect(func(area: Area2D) -> void:
		_nearby_interactables.erase(area)
	)
	add_child(zone)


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


func set_physics_frozen(frozen: bool) -> void:
	_frozen = frozen
	if frozen:
		velocity = Vector2.ZERO
		if state == MoveState.ATTACHED:
			state = MoveState.FREE
			_attached_magnet = {}
			_charge_time = 0.0
			if is_instance_valid(sprite):
				sprite.modulate = Color.WHITE


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_frozen = true
	visible = false
	AudioManager.play_sfx("death")
	GameState.request_glitch(0.9, 0.38)
	died.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _frozen or is_dead:
		return
	if event.is_action_pressed("jump") and state == MoveState.FREE:
		_jump_buffer_timer = 0.10
	elif event.is_action_pressed("interact"):
		var target := _get_nearest_interactable()
		if target and target.has_method("interact"):
			get_viewport().set_input_as_handled()
			_interact_suppress_timer = 0.25
			target.interact(self)


func _physics_process(delta: float) -> void:
	if _frozen or is_dead:
		overlay_drawer.queue_redraw()
		return

	if _ignore_timer > 0.0:
		_ignore_timer = maxf(0.0, _ignore_timer - delta)
		if _ignore_timer <= 0.0:
			_ignore_magnet_id = ""
	if _interact_suppress_timer > 0.0:
		_interact_suppress_timer = maxf(0.0, _interact_suppress_timer - delta)
	if _launch_grace_timer > 0.0:
		_launch_grace_timer = maxf(0.0, _launch_grace_timer - delta)

	for pid in _repel_cooldown.keys():
		_repel_cooldown[pid] = maxf(0.0, float(_repel_cooldown[pid]) - delta)

	var space_held := Input.is_action_pressed(attach_action) and _interact_suppress_timer <= 0.0

	if state == MoveState.ATTACHED:
		_process_attached(delta, space_held)
	else:
		if space_held and _try_attach_magnet():
			overlay_drawer.queue_redraw()
			return
		_process_air_or_ground(delta)
		_check_repel_pads()

	overlay_drawer.queue_redraw()
	var inter := _get_nearest_interactable()
	prompt_badge.visible = (inter != null and state == MoveState.FREE)


func _try_attach_magnet() -> bool:
	var best_mag: Dictionary = {}
	var best_normal := Vector2.ZERO
	var best_snap := Vector2.ZERO
	var best_dist := INF

	var is_snap_valid := func(snap: Vector2) -> bool:
		if absf(snap.x) > 446.0 or absf(snap.y) > 446.0:
			return false
		var p_box := Rect2(snap - Vector2(half_ext * 0.7, half_ext * 0.7), Vector2(half_ext * 1.4, half_ext * 1.4))
		for sr in _solid_rects:
			if p_box.intersects(sr):
				return false
		return true

	for m in _magnets:
		if not m["powered"]:
			continue
		if m["id"] == _ignore_magnet_id and _ignore_timer > 0.0:
			continue
		var r: Rect2 = m["rect"]

		var edge_pad := 14.0
		# In Lv.5 (allow_bottom_attach == false): horizontal/1x1 embedded pads ONLY attach TOP (UP),
		# and tall vertical strips ONLY attach LEFT/RIGHT! Prevents embedded pads from ever launching sideways!
		var is_vert_strip := r.size.y > r.size.x * 1.15
		var allow_top := allow_bottom_attach or not is_vert_strip
		var allow_sides := allow_bottom_attach or is_vert_strip

		# Top face (normal UP)
		if allow_top and position.x >= r.position.x - edge_pad and position.x <= r.end.x + edge_pad:
			var d_top := absf((position.y + half_ext) - r.position.y)
			var snap_top := Vector2(clampf(position.x, r.position.x + 4.0, r.end.x - 4.0), r.position.y - half_ext)
			if d_top <= attach_range and d_top < best_dist and is_snap_valid.call(snap_top):
				best_dist = d_top
				best_mag = m
				best_normal = Vector2.UP
				best_snap = snap_top

		# Bottom face (normal DOWN — ONLY enabled in Lv.4 FINAL 4-wall rotated arena!)
		if allow_bottom_attach and position.x >= r.position.x - edge_pad and position.x <= r.end.x + edge_pad:
			var d_bot := absf((position.y - half_ext) - r.end.y)
			var snap_bot := Vector2(clampf(position.x, r.position.x + 4.0, r.end.x - 4.0), r.end.y + half_ext)
			if d_bot <= attach_range and d_bot < best_dist and is_snap_valid.call(snap_bot):
				best_dist = d_bot
				best_mag = m
				best_normal = Vector2.DOWN
				best_snap = snap_bot

		# Right face (normal RIGHT)
		if allow_sides and position.y >= r.position.y - edge_pad and position.y <= r.end.y + edge_pad:
			var d_right := absf((position.x - half_ext) - r.end.x)
			var snap_right := Vector2(r.end.x + half_ext, clampf(position.y, r.position.y + 4.0, r.end.y - 4.0))
			if d_right <= attach_range and d_right < best_dist and is_snap_valid.call(snap_right):
				best_dist = d_right
				best_mag = m
				best_normal = Vector2.RIGHT
				best_snap = snap_right

		# Left face (normal LEFT)
		if allow_sides and position.y >= r.position.y - edge_pad and position.y <= r.end.y + edge_pad:
			var d_left := absf((position.x + half_ext) - r.position.x)
			var snap_left := Vector2(r.position.x - half_ext, clampf(position.y, r.position.y + 4.0, r.end.y - 4.0))
			if d_left <= attach_range and d_left < best_dist and is_snap_valid.call(snap_left):
				best_dist = d_left
				best_mag = m
				best_normal = Vector2.LEFT
				best_snap = snap_left

	if best_mag.is_empty():
		return false

	state = MoveState.ATTACHED
	_attached_magnet = best_mag
	_attach_normal = best_normal
	_charge_time = 0.0
	_overload_timer = 0.0
	position = best_snap
	velocity = Vector2.ZERO
	var is_over := float(best_mag.get("overload_limit", 0.0)) > 0.0
	sprite.modulate = Color(1.45, 0.85, 0.45, 1.0) if is_over else Color(0.55, 1.35, 1.45, 1.0)
	if best_normal.x != 0:
		sprite.flip_h = best_normal.x > 0
	AudioManager.play_sfx("ui_click", 0.08)
	_emit_status("过载吸附中!" if is_over else "吸附中 (按住蓄力)")
	return true


func _process_attached(delta: float, space_held: bool) -> void:
	velocity = Vector2.ZERO
	# Follow moving magnet rail displacement seamlessly!
	if _attached_magnet.has("delta_pos"):
		position += _attached_magnet["delta_pos"]

	var over_limit := float(_attached_magnet.get("overload_limit", 0.0))
	if over_limit > 0.0:
		_overload_timer += delta
		if _overload_timer >= over_limit:
			# Overheated! Auto-detach and trigger cooldown callback
			var cb: Callable = _attached_magnet.get("on_overheat", Callable())
			var mid: String = _attached_magnet.get("id", "")
			sprite.modulate = Color.WHITE
			_ignore_magnet_id = mid
			_ignore_timer = 0.25
			_attached_magnet = {}
			_charge_time = 0.0
			state = MoveState.FREE
			AudioManager.play_sfx("death", 0.25)
			_emit_status("过载断电!")
			if cb.is_valid():
				cb.call()
			return

	if space_held:
		_charge_time = minf(_charge_time + delta, charge_full_s)
		if _charge_time >= charge_min_s:
			var pct := int(round(_get_charge_ratio() * 100.0))
			if over_limit > 0.0:
				_emit_status("蓄力 %d%% (过载 %.1fs)" % [pct, maxf(0.0, over_limit - _overload_timer)])
			else:
				_emit_status("蓄力 %d%%" % pct)
		else:
			_emit_status("吸附中 (悬停)")
	else:
		sprite.modulate = Color.WHITE
		var launched_mag := _attached_magnet
		_ignore_magnet_id = launched_mag.get("id", "")
		_ignore_timer = 0.16
		_attached_magnet = {}
		if _charge_time < charge_min_s:
			state = MoveState.FREE
			_emit_status("待机")
		else:
			var stage_rot: float = (get_parent() as Node2D).rotation if get_parent() is Node2D else 0.0
			var world_n := _attach_normal.rotated(stage_rot)
			_launch_was_vertical = absf(world_n.x) < 0.35
			var spd := _get_launch_speed(world_n, _get_charge_ratio(), launched_mag)
			position += _attach_normal * 4.0
			velocity = world_n * spd
			state = MoveState.LAUNCHING
			_launch_grace_timer = 0.12
			if not _has_launched_once:
				_has_launched_once = true
				first_launch_started.emit()
			_emit_dust()
			AudioManager.play_sfx("rotate", 0.05)
			_emit_status("弹射中")
		_charge_time = 0.0


func _check_repel_pads() -> void:
	var p_rect := Rect2(position - Vector2(half_ext, half_ext), Vector2(half_ext * 2.0, half_ext * 2.0))
	for pad in _repel_pads:
		var pid: String = pad["id"]
		if float(_repel_cooldown.get(pid, 0.0)) > 0.0:
			continue
		var r: Rect2 = pad["rect"]
		if p_rect.intersects(r.grow(10.0)):
			_repel_cooldown[pid] = 0.22
			var n: Vector2 = pad["normal"]
			var spd: float = float(pad["speed_cells"]) * cell_size
			var lift: float = float(pad.get("lift_cells", 0.0)) * cell_size
			velocity = n * spd + Vector2(0.0, -lift)
			state = MoveState.LAUNCHING
			_launch_was_vertical = false
			_launch_grace_timer = 0.12
			if n.x != 0:
				sprite.flip_h = n.x > 0
			_emit_dust()
			AudioManager.play_sfx("pickup", 0.15)
			GameState.request_glitch(0.28, 0.14)
			var panel: CanvasItem = pad.get("panel")
			if is_instance_valid(panel):
				panel.modulate = Color(2.0, 1.4, 2.0, 1.0)
				var tw := panel.create_tween()
				tw.tween_property(panel, "modulate", Color.WHITE, 0.22)
			_emit_status("瞬弹折射!")
			return


func _process_air_or_ground(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		if state == MoveState.LAUNCHING and _launch_grace_timer <= 0.0 and velocity.y >= 0.0:
			state = MoveState.FREE
			_emit_status("待机")
		if not _was_on_floor:
			_emit_dust()
		_coyote_timer = 0.10
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity.y = minf(velocity.y + gravity * delta, max_fall)
	_was_on_floor = on_floor

	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	var dir := Input.get_axis("move_left", "move_right")
	if state == MoveState.FREE:
		if on_floor:
			velocity.x = lerpf(velocity.x, dir * run_speed, 0.36)
		elif absf(dir) > 0.1:
			velocity.x = lerpf(velocity.x, dir * run_speed, 0.18)
		else:
			velocity.x = lerpf(velocity.x, 0.0, 0.080)
		if absf(dir) > 0.1:
			_facing = 1 if dir > 0 else -1
			sprite.flip_h = _facing > 0

		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			velocity.y = jump_velocity
			_coyote_timer = 0.0
			_jump_buffer_timer = 0.0
			_emit_dust()
			AudioManager.play_sfx("jump")
		_emit_status("待机")
	elif state == MoveState.LAUNCHING:
		# Smooth, generous launch inertia paired with shortened anti-cheese platforms!
		if _launch_was_vertical:
			if absf(dir) > 0.1:
				velocity.x = lerpf(velocity.x, dir * run_speed * 1.12, 0.17)
				_facing = 1 if dir > 0 else -1
				sprite.flip_h = _facing > 0
			else:
				velocity.x = lerpf(velocity.x, 0.0, 0.080)
		else:
			if absf(dir) > 0.1:
				velocity.x = lerpf(velocity.x, dir * run_speed * 1.38, 0.065)
				_facing = 1 if dir > 0 else -1
				sprite.flip_h = _facing > 0
			else:
				velocity.x = lerpf(velocity.x, 0.0, 0.010)

	move_and_slide()

	if state == MoveState.LAUNCHING and _launch_grace_timer <= 0.0 and is_on_wall() and absf(velocity.x) < 40.0:
		state = MoveState.FREE
		_emit_status("待机")

	_update_animation()


func _get_charge_ratio() -> float:
	if _charge_time < charge_min_s:
		return 0.0
	return clampf((_charge_time - charge_min_s) / maxf(charge_full_s - charge_min_s, 0.01), 0.0, 1.0)


func _get_launch_speed(world_n: Vector2, ratio: float, mag: Dictionary = _attached_magnet) -> float:
	var base := lerpf(v_min, v_max, ratio)
	# Optional per-magnet launch multiplier override (e.g., C1 anti-cheese embedded pads)
	if mag.has("launch_mult"):
		return base * float(mag["launch_mult"])
	# Vertical wall strips (horizontal launch): leftward launches get a 1.28x boost, rightward 1.22x!
	if world_n.x <= -0.35:
		return base * 1.28
	if world_n.x >= 0.35:
		return base * 1.22
	# Small 1x1 embedded vertical bounce pads get a 1.08x boost so they comfortably reach upper vertical strips!
	var mr: Rect2 = mag.get("rect", Rect2())
	if mr.size.x > 0.0 and mr.size.x <= cell_size * 1.35 and mr.size.y <= cell_size * 1.35:
		return base * 1.08
	# Wider horizontal floor bounce pads (e.g., bottom M1) get a slight 1.05x lift boost
	return base * 1.05


func _draw_magnet_overlay() -> void:
	if state != MoveState.ATTACHED:
		return

	var ratio := _get_charge_ratio()
	var charging := _charge_time >= charge_min_s
	var over_limit := float(_attached_magnet.get("overload_limit", 0.0))

	# 1. Charge Bar right above player
	var bar_w := 72.0
	var bar_h := 12.0
	var bar_pos := Vector2(-bar_w * 0.5, -56.0)
	overlay_drawer.draw_rect(Rect2(bar_pos - Vector2(2, 2), Vector2(bar_w + 4, bar_h + 4)), Color(0.04, 0.08, 0.14, 0.92))
	if charging:
		var fill_col := Color(0.2, 0.95, 1.0) if ratio < 0.8 else Color(0.3, 1.0, 0.55)
		overlay_drawer.draw_rect(Rect2(bar_pos, Vector2(bar_w * ratio, bar_h)), fill_col)
	else:
		overlay_drawer.draw_rect(Rect2(bar_pos, Vector2(bar_w * (_charge_time / charge_min_s) * 0.25, bar_h)), Color(0.45, 0.65, 0.9, 0.6))

	# Overload countdown bar right below charge bar (orange -> flashing red!)
	if over_limit > 0.0:
		var rem := clampf(1.0 - (_overload_timer / over_limit), 0.0, 1.0)
		var ob_pos := bar_pos + Vector2(0, bar_h + 4.0)
		overlay_drawer.draw_rect(Rect2(ob_pos - Vector2(1, 1), Vector2(bar_w + 2, 8)), Color(0.12, 0.03, 0.02, 0.9))
		var ocol := Color(1.0, 0.55, 0.12) if rem > 0.35 else Color(1.0, 0.15, 0.15)
		overlay_drawer.draw_rect(Rect2(ob_pos, Vector2(bar_w * rem, 6)), ocol)

	# 2. Real-time Ballistic Prediction Arc (supports rotated stages & 2nd-stage Repel Pad bounce!)
	if not charging:
		return
	var stage_rot: float = (get_parent() as Node2D).rotation if get_parent() is Node2D else 0.0
	var sim_pos := position
	var world_n := _attach_normal.rotated(stage_rot)
	var sim_vel_w := world_n * _get_launch_speed(world_n, ratio)
	var dt := 0.024
	var bounced_once := false
	var cur_mag_id: String = _attached_magnet.get("id", "")
	for step in range(64):
		var prev_pos := sim_pos
		sim_vel_w.y = minf(sim_vel_w.y + gravity * dt, max_fall)
		sim_pos += sim_vel_w.rotated(-stage_rot) * dt
		var draw_pt := (sim_pos - position).rotated(stage_rot)

		# Check Repel Pad bounce!
		if not bounced_once:
			for pad in _repel_pads:
				var r: Rect2 = pad["rect"].grow(half_ext * 0.7)
				if r.has_point(sim_pos):
					bounced_once = true
					var n: Vector2 = pad["normal"]
					sim_vel_w = n.rotated(stage_rot) * (float(pad["speed_cells"]) * cell_size) + Vector2(0.0, -float(pad.get("lift_cells", 0.0)) * cell_size)
					overlay_drawer.draw_circle(draw_pt, 7.0, Color(0.95, 0.25, 1.0, 0.95))
					break

		# Check catching another powered magnet
		var caught_mag := false
		for m in _magnets:
			if not m["powered"] or m["id"] == cur_mag_id:
				continue
			var r: Rect2 = m["rect"].grow(half_ext + attach_range * 0.65)
			if r.has_point(sim_pos):
				overlay_drawer.draw_circle(draw_pt, 7.5, Color(0.15, 1.0, 1.0, 0.95))
				overlay_drawer.draw_arc(draw_pt, 11.0, 0, TAU, 16, Color.WHITE, 2.0)
				caught_mag = true
				break
		if caught_mag:
			break

		if sim_vel_w.y > 0.0 and is_zero_approx(stage_rot):
			var landed := false
			for ow in _one_way_rects:
				if sim_pos.x >= ow.position.x and sim_pos.x <= ow.end.x:
					if (prev_pos.y + half_ext) <= ow.position.y + 4.0 and (sim_pos.y + half_ext) >= ow.position.y:
						var land_pt := Vector2(sim_pos.x, ow.position.y - half_ext)
						overlay_drawer.draw_circle((land_pt - position).rotated(stage_rot), 5.5, Color(0.35, 1.0, 0.6, 0.9))
						landed = true
						break
			if landed:
				break

		var hit_wall := false
		for sr in _solid_rects:
			if sr.grow(half_ext * 0.5).has_point(sim_pos):
				hit_wall = true
				break
		if hit_wall:
			break

		if step % 2 == 0:
			var alpha := lerpf(0.92, 0.25, float(step) / 64.0)
			var dot_col := Color(0.95, 0.45, 1.0, alpha) if bounced_once else Color(0.45, 0.96, 1.0, alpha)
			overlay_drawer.draw_circle(draw_pt, 3.2, dot_col)


func _emit_dust() -> void:
	dust_particles.restart()
	dust_particles.emitting = true


func _emit_status(txt: String) -> void:
	if txt != _last_status:
		_last_status = txt
		magnet_status_changed.emit(txt)


func _update_animation() -> void:
	if state == MoveState.ATTACHED:
		if sprite.animation != "idle":
			sprite.play("idle")
	elif not is_on_floor():
		if sprite.animation != "jump":
			sprite.play("jump")
	elif absf(velocity.x) > 15.0:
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
