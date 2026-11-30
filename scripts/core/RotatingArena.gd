extends Node2D
class_name RotatingArena

const ARENA_SIZE := 640.0
const HALF_ARENA := 320.0
const ARENA_CENTER := Vector2(640.0, 360.0)
const ROTATE_DURATION := 0.34

var world_pivot: Node2D
var player: Player
var movable_boxes: Array[MovableBox] = []

var is_rotating: bool = false
var manual_rotation_enabled: bool = true
var rotation_steps: int = 0 # 0, 1, 2, 3 (90 deg each)
var _waiting_for_landing: bool = false
var _landing_timer: float = 0.0

# HUD & Dialog
var _hud_layer: CanvasLayer
var _obj_label: Label
var _rot_label: Label
var _log_label: Label
var _dialog_panel: Control
var _dialog_title: Label
var _dialog_body: Label
var _dialog_icon: TextureRect
var _dialog_callback: Callable
var _transition_rect: ColorRect

func _ready() -> void:
	_setup_backdrop()
	_setup_arena_pivot()
	_setup_hud()
	_build_level()
	_play_enter_transition()
	GameManager.status_changed.emit(can_rotate(), is_rotating, rotation_steps * 90)

func _setup_backdrop() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.12, 1.0)
	bg.size = Vector2(1280, 720)
	bg.z_index = -100
	add_child(bg)

func _setup_arena_pivot() -> void:
	world_pivot = Node2D.new()
	world_pivot.position = ARENA_CENTER
	add_child(world_pivot)

	# Outer border frame (4 walls enclosing inner playable area inside decorative border)
	var wall_t := 48.0
	var inner_half := 288.0
	add_solid_rect(Vector2(0, -inner_half - wall_t * 0.5), Vector2(ARENA_SIZE + wall_t * 2, wall_t), Color(0.12, 0.15, 0.22, 0.0))
	add_solid_rect(Vector2(0, inner_half + wall_t * 0.5), Vector2(ARENA_SIZE + wall_t * 2, wall_t), Color(0.12, 0.15, 0.22, 0.0))
	add_solid_rect(Vector2(-inner_half - wall_t * 0.5, 0), Vector2(wall_t, ARENA_SIZE), Color(0.12, 0.15, 0.22, 0.0))
	add_solid_rect(Vector2(inner_half + wall_t * 0.5, 0), Vector2(wall_t, ARENA_SIZE), Color(0.12, 0.15, 0.22, 0.0))

func _setup_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	# Left Panel: Level & Controls
	var left_panel := _create_win_panel(Vector2(16, 20), Vector2(280, 680), "PANDA_GUARD.EXE")
	_hud_layer.add_child(left_panel)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(12, 36)
	vbox.size = Vector2(256, 630)
	vbox.add_theme_constant_override("separation", 10)
	left_panel.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = GameManager.LEVEL_NAMES.get(GameManager.current_level, "未知扇区")
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color(0.05, 0.1, 0.35))
	vbox.add_child(title_lbl)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	var obj_hdr := Label.new()
	obj_hdr.text = "当前目标："
	obj_hdr.add_theme_font_size_override("font_size", 13)
	obj_hdr.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	vbox.add_child(obj_hdr)

	_obj_label = Label.new()
	_obj_label.text = "探索场景并寻找出口"
	_obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_obj_label.add_theme_font_size_override("font_size", 14)
	_obj_label.add_theme_color_override("font_color", Color(0.0, 0.35, 0.1))
	vbox.add_child(_obj_label)

	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	_rot_label = Label.new()
	_rot_label.text = "旋转状态：就绪 (0°)"
	_rot_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_rot_label.add_theme_font_size_override("font_size", 14)
	_rot_label.add_theme_color_override("font_color", Color(0.0, 0.2, 0.6))
	vbox.add_child(_rot_label)

	var sep3 := HSeparator.new()
	vbox.add_child(sep3)

	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "操作说明：\n[A / D] 左右移动\n[W] 跳跃\n[Space] 顺时针旋转 90°\n[E] 交互 / 推动物体\n[R] 重置当前关卡\n[Esc] 返回主菜单"
	ctrl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	ctrl_lbl.add_theme_font_size_override("font_size", 13)
	ctrl_lbl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	vbox.add_child(ctrl_lbl)

	# Right Panel: System Log
	var right_panel := _create_win_panel(Vector2(984, 20), Vector2(280, 680), "SYSTEM_LOG.TXT")
	_hud_layer.add_child(right_panel)

	_log_label = Label.new()
	_log_label.position = Vector2(12, 38)
	_log_label.size = Vector2(256, 620)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_log_label.add_theme_font_size_override("font_size", 13)
	_log_label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	_log_label.text = "> 初始化熊猫卫士核心...\n> 签名库状态: 已过期\n> 防火墙状态: 隔离模式\n> 等待指令..."
	right_panel.add_child(_log_label)

	# Dialog overlay
	_build_dialog_overlay()

	# Transition overlay
	_transition_rect = ColorRect.new()
	_transition_rect.color = Color(0, 0, 0, 1)
	_transition_rect.size = Vector2(1280, 720)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_transition_rect)

func _create_win_panel(pos: Vector2, sz: Vector2, title: String) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.83, 0.82, 0.78, 1.0)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.95, 0.95, 0.95, 1.0)
	p.add_theme_stylebox_override("panel", sb)

	var bar := ColorRect.new()
	bar.position = Vector2(3, 3)
	bar.size = Vector2(sz.x - 6, 26)
	bar.color = Color(0.04, 0.15, 0.55, 1.0)
	p.add_child(bar)

	var t := Label.new()
	t.position = Vector2(8, 5)
	t.text = title
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_color_override("font_color", Color(1, 1, 1))
	p.add_child(t)
	return p

func _build_dialog_overlay() -> void:
	_dialog_panel = Control.new()
	_dialog_panel.size = Vector2(1280, 720)
	_dialog_panel.visible = false
	_hud_layer.add_child(_dialog_panel)

	var dim := ColorRect.new()
	dim.size = Vector2(1280, 720)
	dim.color = Color(0, 0, 0, 0.45)
	_dialog_panel.add_child(dim)

	var win := _create_win_panel(Vector2(370, 210), Vector2(540, 270), "系统提示")
	_dialog_panel.add_child(win)

	_dialog_title = win.get_child(1) as Label

	_dialog_icon = TextureRect.new()
	_dialog_icon.position = Vector2(24, 52)
	_dialog_icon.size = Vector2(80, 80)
	_dialog_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dialog_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dialog_icon.texture = load("res://assets/extracted/player_idle/layer_01.png")
	win.add_child(_dialog_icon)

	_dialog_body = Label.new()
	_dialog_body.position = Vector2(122, 54)
	_dialog_body.size = Vector2(394, 140)
	_dialog_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_dialog_body.add_theme_font_size_override("font_size", 16)
	_dialog_body.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	win.add_child(_dialog_body)

	var ok_btn := Button.new()
	ok_btn.text = "OK [E / Enter]"
	ok_btn.position = Vector2(205, 210)
	ok_btn.size = Vector2(130, 38)
	ok_btn.pressed.connect(_close_dialog)
	win.add_child(ok_btn)

func show_dialog(title: String, text: String, is_panda: bool = true, on_close: Callable = Callable()) -> void:
	_dialog_title.text = title
	_dialog_body.text = text
	if is_panda:
		_dialog_icon.texture = load("res://assets/extracted/player_idle/layer_01.png")
	else:
		_dialog_icon.texture = load("res://assets/extracted/ui_system_dialog/layer_01.png")
	_dialog_callback = on_close
	_dialog_panel.visible = true
	if player:
		player.input_locked = true

func _close_dialog() -> void:
	if not _dialog_panel.visible:
		return
	AudioManager.play_sfx("click")
	_dialog_panel.visible = false
	if player:
		player.input_locked = false
	if _dialog_callback.is_valid():
		var cb := _dialog_callback
		_dialog_callback = Callable()
		cb.call()

func set_objective(text: String) -> void:
	if _obj_label:
		_obj_label.text = text

func append_log(text: String) -> void:
	if _log_label:
		_log_label.text += "\n> " + text

func _play_enter_transition() -> void:
	_transition_rect.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(_transition_rect, "modulate:a", 0.0, 0.4)

func play_exit_and_next() -> void:
	if player:
		player.input_locked = true
	var tw := create_tween()
	tw.tween_property(_transition_rect, "modulate:a", 1.0, 0.35)
	tw.tween_callback(GameManager.complete_current_level)

func _build_level() -> void:
	# Override in subclasses
	pass

func _process(delta: float) -> void:
	if _dialog_panel.visible:
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_accept"):
			_close_dialog()
		return

	if Input.is_action_just_pressed("pause"):
		GameManager.goto_main_menu()
		return

	if Input.is_action_just_pressed("restart"):
		AudioManager.play_sfx("click")
		GameManager.restart_level()
		return

	if _waiting_for_landing:
		_landing_timer += delta
		if _are_all_bodies_landed() or _landing_timer >= 2.2:
			_waiting_for_landing = false
			_landing_timer = 0.0
			_update_rot_label()

	if manual_rotation_enabled and Input.is_action_just_pressed("rotate_cw"):
		if can_rotate():
			rotate_world_cw()

	_update_rot_label()

func _update_rot_label() -> void:
	if _rot_label == null:
		return
	var deg := (rotation_steps % 4) * 90
	if not manual_rotation_enabled:
		_rot_label.text = "旋转状态：病毒自动接管 (%d°)" % deg
		_rot_label.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
	elif is_rotating:
		_rot_label.text = "旋转状态：正在旋转..."
		_rot_label.add_theme_color_override("font_color", Color(0.6, 0.4, 0.0))
	elif _waiting_for_landing or (player and not player.is_on_floor()):
		_rot_label.text = "旋转状态：等待落地 (%d°)" % deg
		_rot_label.add_theme_color_override("font_color", Color(0.6, 0.3, 0.0))
	else:
		_rot_label.text = "旋转状态：就绪 (%d°)" % deg
		_rot_label.add_theme_color_override("font_color", Color(0.0, 0.25, 0.65))

func _are_all_bodies_landed() -> bool:
	if player and not player.is_on_floor():
		return false
	for b in movable_boxes:
		if is_instance_valid(b) and b.affected_by_gravity and not b.is_on_floor():
			return false
	return true

func can_rotate() -> bool:
	if is_rotating or _waiting_for_landing:
		return false
	if _dialog_panel and _dialog_panel.visible:
		return false
	return _are_all_bodies_landed()

func rotate_world_cw(force: bool = false) -> void:
	if is_rotating and not force:
		return
	is_rotating = true
	rotation_steps = (rotation_steps + 1) % 4
	AudioManager.play_sfx("rotate")

	if player:
		player.world_rotating = true
		player.velocity = Vector2.ZERO
	for b in movable_boxes:
		if is_instance_valid(b):
			b.world_rotating = true
			b.velocity = Vector2.ZERO

	var target_rot := world_pivot.rotation + PI * 0.5
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_pivot_rotation, world_pivot.rotation, target_rot, ROTATE_DURATION)
	tw.tween_callback(_on_rotate_finished)

func _set_pivot_rotation(angle: float) -> void:
	world_pivot.rotation = angle
	if player:
		player.rotation = -angle
	for b in movable_boxes:
		if is_instance_valid(b):
			b.rotation = -angle

func _on_rotate_finished() -> void:
	is_rotating = false
	_waiting_for_landing = true
	_landing_timer = 0.0
	if player:
		player.world_rotating = false
		player.wait_for_landing = true
	for b in movable_boxes:
		if is_instance_valid(b):
			b.world_rotating = false

func trigger_death(reason: String = "检测到致命威胁！") -> void:
	if player and player.input_locked:
		return
	AudioManager.play_sfx("death")
	if player:
		player.input_locked = true
	append_log("警告: " + reason)
	var tw := create_tween()
	tw.tween_property(_transition_rect, "color", Color(0.8, 0.05, 0.05, 0.7), 0.18)
	tw.tween_property(_transition_rect, "color", Color(0, 0, 0, 1.0), 0.22)
	tw.tween_callback(GameManager.restart_level)

# --- Level Building Helpers ---

func psd_pos(px: float, py: float, canvas_sz: float) -> Vector2:
	var scale_f := ARENA_SIZE / canvas_sz
	return Vector2((px - canvas_sz * 0.5) * scale_f, (py - canvas_sz * 0.5) * scale_f)

func psd_rect(bbox: Array, canvas_sz: float) -> Dictionary:
	var scale_f := ARENA_SIZE / canvas_sz
	var cx: float = (bbox[0] + bbox[2]) * 0.5
	var cy: float = (bbox[1] + bbox[3]) * 0.5
	var w: float = (bbox[2] - bbox[0]) * scale_f
	var h: float = (bbox[3] - bbox[1]) * scale_f
	return {
		"pos": Vector2((cx - canvas_sz * 0.5) * scale_f, (cy - canvas_sz * 0.5) * scale_f),
		"size": Vector2(w, h),
	}

func add_background_texture(tex_path: String, modulate_col: Color = Color.WHITE) -> Sprite2D:
	var sp := Sprite2D.new()
	var tex := load(tex_path) as Texture2D
	sp.texture = tex
	sp.z_index = -10
	sp.modulate = modulate_col
	if tex:
		sp.scale = Vector2(ARENA_SIZE / float(tex.get_width()), ARENA_SIZE / float(tex.get_height()))
	world_pivot.add_child(sp)
	return sp

func add_solid_rect(pos: Vector2, sz: Vector2, color: Color = Color(0.2, 0.6, 0.3, 0.85)) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)

	var rect := ColorRect.new()
	rect.position = -sz * 0.5
	rect.size = sz
	rect.color = color
	body.add_child(rect)

	world_pivot.add_child(body)
	return body

func add_solid_sprite(pos: Vector2, sz: Vector2, tex_path: String, make_solid: bool = true) -> Node2D:
	var tex := load(tex_path) as Texture2D
	if make_solid:
		var body := StaticBody2D.new()
		body.position = pos
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = sz
		col.shape = shape
		body.add_child(col)
		var sp := Sprite2D.new()
		sp.texture = tex
		if tex:
			sp.scale = Vector2(sz.x / float(tex.get_width()), sz.y / float(tex.get_height()))
		body.add_child(sp)
		world_pivot.add_child(body)
		return body
	else:
		var sp := Sprite2D.new()
		sp.position = pos
		sp.texture = tex
		if tex:
			sp.scale = Vector2(sz.x / float(tex.get_width()), sz.y / float(tex.get_height()))
		world_pivot.add_child(sp)
		return sp

func spawn_player(pos: Vector2) -> Player:
	player = Player.new()
	player.position = pos
	player.z_index = 5
	world_pivot.add_child(player)
	return player

func spawn_box(pos: Vector2, sz: Vector2, tex_path: String, id: String = "") -> MovableBox:
	var box := MovableBox.new()
	box.position = pos
	box.box_id = id
	box.z_index = 4
	var tex := load(tex_path) as Texture2D
	box.setup_visual(tex, sz)
	world_pivot.add_child(box)
	movable_boxes.append(box)
	return box
