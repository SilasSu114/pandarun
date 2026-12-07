extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375
const COLOR_DIR := "res://assets/levels/lv2_desktop_color/"
const BW_DIR := "res://assets/levels/lv2_desktop_bw/"

var stage: RotationStage
var shell: StageShell
var player: Player
var laser: ScanningLaser
var bg_sprite: Sprite2D
var pointer_obj: MovableObject
var folder_sprite: Sprite2D
var exit_sprite: Sprite2D
var exit_gate: InteractiveMechanism
var exit_sparks: CPUParticles2D
var folder_unlocked: bool = false
var intro_laser_triggered: bool = false


func _ready() -> void:
	GameState.current_level = 2
	GameState.current_sub_room = "lv2_desktop"
	GameState.reset_level_flags()
	AudioManager.play_bgm("lv1_3")

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player) and not player.is_dead:
			player.set_physics_frozen(false)
		stage.allow_player_rotation = true
	)
	add_child(shell)

	stage = RotationStage.new()
	stage.position = Vector2(960, 540)
	stage.allow_player_rotation = false
	stage.rotation_finished.connect(func(steps: int) -> void:
		shell.set_rotation_angle(steps)
		GameState.push_log("桌面空间已旋转至 %d°" % [steps * 90])
	)
	add_child(stage)

	_build_real_background()
	_build_bezel_walls()
	_build_real_platforms()
	_build_pointer_and_folder()
	_build_exit()
	_build_laser_demo_trigger()
	_build_scanning_laser()
	_spawn_player()

	# Smooth 0.45s fade-in from black (PROCESS_MODE_ALWAYS so dialogue auto-pause NEVER freezes the black fade!)
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 110
	fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(fade_layer)
	var fade := ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 1.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade)
	var ftw := fade_layer.create_tween()
	ftw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	ftw.tween_property(fade, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	ftw.finished.connect(fade_layer.queue_free)

	player.set_physics_frozen(true)
	GameState.set_objective("向右移动至洋红平台下方观察扫描红光，推拉【像素指针】触碰【青色文件夹】")
	shell.show_dialogue([
		{"speaker": "panda", "text": "偶们需要让指针点击文件夹"},
		{"speaker": "panda", "text": "这里有防火墙，系统正在扫描……"},
		{"speaker": "panda", "text": "偶们不能被发现，请帮偶避开扫描激光"}
	])


func _psd_rect_to_stage(x1: float, y1: float, x2: float, y2: float) -> Rect2:
	var pos := Vector2((x1 - 512.0) * S, (y1 - 512.0) * S)
	var sz := Vector2((x2 - x1) * S, (y2 - y1) * S)
	return Rect2(pos, sz)


func _build_real_background() -> void:
	# Starts in B&W abnormal desktop; restores to full color when folder is unlocked!
	bg_sprite = Sprite2D.new()
	bg_sprite.texture = load(BW_DIR + "bg_only.png")
	bg_sprite.scale = Vector2(S, S)
	stage.add_child(bg_sprite)


func _build_bezel_walls() -> void:
	var inner := _psd_rect_to_stage(60, 60, 964, 964)
	var t := 48.0
	_add_collider(Vector2(inner.get_center().x, inner.end.y + t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(Vector2(inner.get_center().x, inner.position.y - t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(Vector2(inner.position.x - t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))
	_add_collider(Vector2(inner.end.x + t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))


func _build_real_platforms() -> void:
	var platforms := [
		["layer_02.png", 257, 636, 427, 691],  # Left platform
		["layer_03.png", 663, 366, 954, 425],  # Right platform
	]
	for item in platforms:
		var sp := Sprite2D.new()
		sp.texture = load(COLOR_DIR + item[0])
		sp.scale = Vector2(S, S)
		stage.add_child(sp)
		var r := _psd_rect_to_stage(item[1], item[2], item[3], item[4])
		_add_collider(r.get_center(), r.size)


func _add_collider(center: Vector2, sz: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = center
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = sz
	shape.shape = rect
	body.add_child(shape)
	stage.add_child(body)


func _build_pointer_and_folder() -> void:
	var ptr_rect := _psd_rect_to_stage(276, 487, 377, 610)
	var ptr_scale := S * 0.68
	pointer_obj = MovableObject.new()
	pointer_obj.object_id = "pointer"
	pointer_obj.position = ptr_rect.get_center()
	pointer_obj.setup_visual(
		load(COLOR_DIR + "pointer_crop.png"),
		Vector2(ptr_scale, ptr_scale),
		Vector2(ptr_rect.size.x * 0.50, ptr_rect.size.y * 0.56)
	)
	stage.add_child(pointer_obj)

	var folder_rect := _psd_rect_to_stage(810, 434, 942, 543)
	folder_sprite = Sprite2D.new()
	folder_sprite.texture = load(COLOR_DIR + "layer_05.png")
	folder_sprite.scale = Vector2(S, S)
	stage.add_child(folder_sprite)

	var ftw := folder_sprite.create_tween().set_loops()
	ftw.tween_property(folder_sprite, "modulate", Color(1.2, 1.3, 1.3, 1.0), 0.75)
	ftw.tween_property(folder_sprite, "modulate", Color(0.92, 1.0, 1.0, 1.0), 0.75)

	var folder_zone := Area2D.new()
	folder_zone.position = folder_rect.get_center()
	var fshape := CollisionShape2D.new()
	var fbox := RectangleShape2D.new()
	fbox.size = folder_rect.size + Vector2(24, 24)
	fshape.shape = fbox
	folder_zone.add_child(fshape)
	folder_zone.body_entered.connect(func(body: Node2D) -> void:
		if body is MovableObject and (body as MovableObject).object_id == "pointer" and not folder_unlocked:
			_on_folder_opened()
	)
	stage.add_child(folder_zone)


func _build_exit() -> void:
	var exit_rect := _psd_rect_to_stage(382, 42, 678, 176)
	exit_sprite = Sprite2D.new()
	exit_sprite.texture = load(COLOR_DIR + "layer_06.png")
	exit_sprite.scale = Vector2(S, S)
	exit_sprite.visible = false
	stage.add_child(exit_sprite)

	exit_sparks = CPUParticles2D.new()
	exit_sparks.position = exit_rect.get_center()
	exit_sparks.emitting = false
	exit_sparks.amount = 20
	exit_sparks.lifetime = 0.7
	exit_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	exit_sparks.emission_rect_extents = exit_rect.size * 0.4
	exit_sparks.gravity = Vector2(0, -35)
	exit_sparks.scale_amount_min = 4.0
	exit_sparks.scale_amount_max = 7.0
	exit_sparks.color = Color(0.25, 1.0, 0.55, 0.9)
	stage.add_child(exit_sparks)

	exit_gate = InteractiveMechanism.new()
	exit_gate.position = exit_rect.get_center()
	exit_gate.enabled = false
	var eshape := CollisionShape2D.new()
	var ebox := RectangleShape2D.new()
	ebox.size = exit_rect.size + Vector2(16, 20)
	eshape.shape = ebox
	exit_gate.add_child(eshape)
	exit_gate.interacted.connect(_on_exit_entered)
	stage.add_child(exit_gate)


func _build_laser_demo_trigger() -> void:
	# Strictly centered underneath the left floating platform (x: 257..427) so player is fully sheltered when it triggers!
	var trig_rect := _psd_rect_to_stage(318, 720, 382, 960)
	var area := Area2D.new()
	area.position = trig_rect.get_center()
	var sh := CollisionShape2D.new()
	var bx := RectangleShape2D.new()
	bx.size = trig_rect.size
	sh.shape = bx
	area.add_child(sh)
	area.body_entered.connect(func(body: Node2D) -> void:
		if body is Player and not intro_laser_triggered:
			_run_laser_intro_demo()
	)
	stage.add_child(area)


func _run_laser_intro_demo() -> void:
	intro_laser_triggered = true
	player.set_physics_frozen(true)
	stage.allow_player_rotation = false
	laser.position.x = 60.0
	laser.active = true
	GameState.request_glitch(0.45, 0.25)
	GameState.push_log("[警告] 防火墙激光启动！切勿被红光扫描到，利用平台躲避！")
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(player) and not player.is_dead:
		player.set_physics_frozen(false)
	stage.allow_player_rotation = true
	GameState.set_objective("旋转桌面使【像素指针】掉落，按住 [E] 推拉它触碰【青色文件夹】")


func _on_folder_opened() -> void:
	folder_unlocked = true
	AudioManager.play_sfx("pickup")
	GameState.request_glitch(0.7, 0.3)
	# Restore chaotic desktop from B&W to full color!
	bg_sprite.texture = load(COLOR_DIR + "bg_only.png")
	folder_sprite.modulate = Color(0.45, 0.55, 0.6, 0.65)
	exit_sprite.visible = true
	exit_gate.enabled = true
	exit_sparks.emitting = true
	GameState.push_log("指针打开了文件夹！桌面色彩已恢复，【ENTER】出口显现！")
	GameState.set_objective("躲避扫描红光并旋转桌面，前往【ENTER】出口按 [E] 进入下一关")


func _on_exit_entered(_p: Node) -> void:
	AudioManager.play_sfx("clear")
	SaveManager.unlock_level(3)
	player.set_physics_frozen(true)
	stage.allow_player_rotation = false
	laser.active = false
	GameState.request_glitch(0.85, 0.35)
	GameState.push_log("Lv.2 通关！正在进入文件夹内部（Lv.3）……")
	shell.dialogue_finished.connect(func() -> void:
		GameState.play_datamosh_transition("res://scenes/levels/level_3.tscn")
	, CONNECT_ONE_SHOT)
	shell.show_dialogue([
		{"speaker": "system", "text": "[正在打开文件夹...] 检测到深层系统日志异常！"},
		{"speaker": "panda", "text": "顺利钻进文件夹内部了！接下来准备进入第三关（表里世界）。"}
	])


func _build_scanning_laser() -> void:
	# Mounted INSIDE RotationStage along its original top edge — rotates WITH the stage and never resets!
	laser = ScanningLaser.new()
	laser.min_x = -418.0
	laser.max_x = 418.0
	laser.emitter_y = -420.0
	laser.max_length = 844.0
	laser.sweep_speed = 145.0
	laser.start_going_left = true
	laser.active = false
	stage.add_child(laser)


func _spawn_player() -> void:
	player = Player.new()
	var spawn := _psd_rect_to_stage(135, 860, 195, 955).get_center()
	player.position = spawn
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(44, 54)
	col.shape = rect
	player.add_child(col)
	player.died.connect(func() -> void:
		GameState.push_log("[警告] 被扫描红光击中！正在重置当前房间...")
		await get_tree().create_timer(0.45).timeout
		get_tree().reload_current_scene()
	)
	stage.add_child(player)
