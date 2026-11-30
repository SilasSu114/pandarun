extends RotatingArena

var _stage: String = "C1"
var _stage_root: Node2D
var _virus_rot_timer: float = 0.0
var _folder_unlocked: bool = false
var _folder_node: Interactable

func _build_level() -> void:
	manual_rotation_enabled = false
	_stage_root = Node2D.new()
	world_pivot.add_child(_stage_root)
	_load_stage("C1")
	show_dialog("逻辑规划 · Lv.4", "警告！真正的病毒已接管系统窗口！\n\n【病毒规则】场景每 2 秒自动顺时针旋转 90°！\n触碰【蓝色开关】解锁【文件夹】，躲避红色病毒、受污染的错误平台与扫描光束！", false)

func _process(delta: float) -> void:
	super._process(delta)
	if _dialog_panel.visible or is_rotating:
		return
	if _stage != "FINAL":
		_virus_rot_timer += delta
		if _virus_rot_timer >= 2.0:
			_virus_rot_timer = 0.0
			rotate_world_cw(true)

func _clear_stage() -> void:
	for c in _stage_root.get_children():
		c.queue_free()
	movable_boxes.clear()
	if player and is_instance_valid(player):
		player.queue_free()
		player = null
	world_pivot.rotation = 0.0
	rotation_steps = 0
	is_rotating = false
	_waiting_for_landing = false
	_virus_rot_timer = 0.0
	_folder_unlocked = false

func _load_stage(s: String) -> void:
	_clear_stage()
	_stage = s
	match s:
		"C1": _build_c1()
		"C2": _build_c2()
		"C3": _build_c3()
		"C4": _build_c4()
		"FINAL": _build_final()

func _add_stage_bg(tex_path: String) -> void:
	var sp := Sprite2D.new()
	var tex := load(tex_path) as Texture2D
	sp.texture = tex
	sp.z_index = -10
	if tex:
		sp.scale = Vector2(ARENA_SIZE / float(tex.get_width()), ARENA_SIZE / float(tex.get_height()))
	_stage_root.add_child(sp)

func _add_plat(pos: Vector2, sz: Vector2, col: Color = Color(0.1, 0.4, 0.9, 0.92)) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var c := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = sz
	c.shape = shape
	body.add_child(c)
	var r := ColorRect.new()
	r.position = -sz * 0.5
	r.size = sz
	r.color = col
	body.add_child(r)
	_stage_root.add_child(body)
	return body

func _add_switch_and_folder(sw_pos: Vector2, fl_pos: Vector2, next_stage: String, on_unlock: Callable = Callable()) -> void:
	_folder_node = Interactable.new()
	_folder_node.setup(fl_pos, Vector2(56, 52), "res://assets/extracted/lv4_c1/layer_03.png", "", true)
	_folder_node.modulate = Color(0.4, 0.4, 0.4, 0.55)
	_folder_node.triggered.connect(func(_a):
		if not _folder_unlocked:
			return
		AudioManager.play_sfx("unlock")
		_load_stage(next_stage)
	)
	_stage_root.add_child(_folder_node)

	var sw := Interactable.new()
	sw.setup(sw_pos, Vector2(44, 44), "res://assets/extracted/ui_cursor/layer_01.png", "", true)
	sw.modulate = Color(0.2, 0.7, 1.0, 1.0)
	sw.triggered.connect(func(_a):
		if _folder_unlocked:
			return
		_folder_unlocked = true
		sw.modulate = Color(0.2, 1.0, 0.4, 1.0)
		_folder_node.modulate = Color(1, 1, 1, 1)
		AudioManager.play_sfx("unlock")
		append_log("蓝色开关已触发！文件夹已解锁。")
		if on_unlock.is_valid():
			on_unlock.call()
	)
	_stage_root.add_child(sw)

# ==================== C1 ====================
func _build_c1() -> void:
	_add_stage_bg("res://assets/extracted/lv4_c1/layer_01.png")
	append_log("挑战 1 (C1): 躲避红色病毒并触发蓝色开关")
	set_objective("[C1] 躲避红黑病毒\n触碰蓝色开关解锁顶部文件夹")

	_add_plat(Vector2(0, 210), Vector2(140, 26))
	_add_plat(Vector2(-110, 110), Vector2(130, 26))
	_add_plat(Vector2(0, 10), Vector2(140, 26))
	_add_plat(Vector2(120, -90), Vector2(130, 26))
	_add_plat(Vector2(0, -175), Vector2(140, 26))

	var v1 := VirusEnemy.new()
	v1.setup(self, Vector2(-150, 75), Vector2(-60, 75), Vector2(36, 36), "res://assets/extracted/lv4_c1/layer_06.png", 0.5)
	_stage_root.add_child(v1)

	var v2 := VirusEnemy.new()
	v2.setup(self, Vector2(70, -125), Vector2(170, -125), Vector2(36, 36), "res://assets/extracted/lv4_c1/layer_06.png", 0.55)
	_stage_root.add_child(v2)

	_add_switch_and_folder(Vector2(0, -215), Vector2(0, -275), "C2")
	spawn_player(Vector2(0, 260))

# ==================== C2 ====================
func _build_c2() -> void:
	_add_stage_bg("res://assets/extracted/lv4_c2/layer_01.png")
	append_log("挑战 2 (C2): 注意受污染平台的颜色变化！")
	set_objective("[C2] 把握错误平台变红前的时机\n触碰蓝色开关解锁文件夹")

	_add_plat(Vector2(-60, 140), Vector2(130, 26))
	var cp1 := CorruptedPlatform.new()
	cp1.setup(self, Vector2(80, 40), Vector2(130, 26), 0.0)
	_stage_root.add_child(cp1)

	var cp2 := CorruptedPlatform.new()
	cp2.setup(self, Vector2(-70, -70), Vector2(130, 26), 2.5)
	_stage_root.add_child(cp2)

	_add_plat(Vector2(60, -170), Vector2(130, 26))

	var v1 := VirusEnemy.new()
	v1.setup(self, Vector2(-110, 105), Vector2(-10, 105), Vector2(34, 34), "res://assets/extracted/lv4_c1/layer_06.png", 0.45)
	_stage_root.add_child(v1)

	_add_switch_and_folder(Vector2(-70, -110), Vector2(0, 275), "C3")
	spawn_player(Vector2(-140, 260))

# ==================== C3 ====================
func _build_c3() -> void:
	_add_stage_bg("res://assets/extracted/lv4_c3/layer_01.png")
	append_log("挑战 3 (C3): 躲避扫描光线，触发开关揭开隐藏路线")
	set_objective("[C3] 躲避红色扫描光束\n触碰蓝色开关揭开隐藏路径")

	_add_plat(Vector2(-140, 160), Vector2(120, 24), Color(0.15, 0.7, 0.3, 0.9))
	_add_plat(Vector2(-150, 40), Vector2(110, 24), Color(0.15, 0.7, 0.3, 0.9))
	_add_plat(Vector2(100, -40), Vector2(130, 24), Color(0.1, 0.4, 0.9, 0.9))
	_add_plat(Vector2(0, 240), Vector2(140, 24), Color(0.1, 0.4, 0.9, 0.9))

	var laser := LaserBeam.new()
	laser.setup(self, Vector2(0, 0), Vector2(600, 8), true, Vector2(0, -220), Vector2(0, 220), 0.25)
	_stage_root.add_child(laser)

	var hidden_p1 := _add_plat(Vector2(-40, -135), Vector2(110, 22), Color(0.95, 0.85, 0.2, 0.92))
	hidden_p1.visible = false
	hidden_p1.collision_layer = 0

	_add_switch_and_folder(Vector2(110, -80), Vector2(0, -275), "C4", func():
		hidden_p1.visible = true
		hidden_p1.collision_layer = 1
		append_log("隐藏路径已显现！")
	)
	spawn_player(Vector2(0, 260))

# ==================== C4 ====================
func _build_c4() -> void:
	_add_stage_bg("res://assets/extracted/lv4_c4/layer_01.png")
	append_log("挑战 4 (C4): 终极混合考验！")
	set_objective("[C4] 克服病毒、污染平台与扫描光束\n解锁并进入最终文件夹")

	_add_plat(Vector2(-160, 140), Vector2(110, 24), Color(0.1, 0.7, 0.7, 0.9))
	var cp1 := CorruptedPlatform.new()
	cp1.setup(self, Vector2(0, 60), Vector2(110, 24), 1.0)
	_stage_root.add_child(cp1)
	_add_plat(Vector2(140, -40), Vector2(110, 24), Color(0.1, 0.4, 0.9, 0.9))
	_add_plat(Vector2(-40, -150), Vector2(120, 24), Color(0.15, 0.7, 0.3, 0.9))

	var v1 := VirusEnemy.new()
	v1.setup(self, Vector2(-200, 105), Vector2(-120, 105), Vector2(34, 34), "res://assets/extracted/lv4_c1/layer_06.png", 0.5)
	_stage_root.add_child(v1)

	var laser := LaserBeam.new()
	laser.setup(self, Vector2(0, 0), Vector2(8, 580), true, Vector2(-210, 0), Vector2(210, 0), 0.2)
	_stage_root.add_child(laser)

	_add_switch_and_folder(Vector2(140, -80), Vector2(0, -275), "FINAL")
	spawn_player(Vector2(0, 260))

# ==================== FINAL ====================
func _build_final() -> void:
	_add_stage_bg("res://assets/extracted/bg_blue_code/layer_01.png")
	manual_rotation_enabled = true
	append_log("抵达病毒核心 (CORE)！病毒旋转控制已解除。")
	set_objective("[FINAL] 跳向中央红色【病毒核心】\n将其破坏以净化扇区！")

	_add_plat(Vector2(0, 140), Vector2(180, 26), Color(0.2, 0.75, 0.9, 0.9))
	_add_plat(Vector2(-150, 40), Vector2(110, 24), Color(0.2, 0.75, 0.9, 0.9))
	_add_plat(Vector2(150, 40), Vector2(110, 24), Color(0.2, 0.75, 0.9, 0.9))

	# Virus Core in center
	var core := Interactable.new()
	core.setup(Vector2(0, -40), Vector2(110, 110), "res://assets/extracted/lv4_c1/layer_06.png", "", true)
	core.modulate = Color(1.0, 0.25, 0.25, 1.0)
	core.triggered.connect(func(_a):
		core.is_active = false
		core.modulate = Color(0.2, 1.0, 0.4, 1.0)
		AudioManager.play_sfx("unlock")
		append_log("病毒核心已被粉碎！正在进入最终隔离区...")
		show_dialog("核心已净化", "病毒核心已被成功破坏！但防火墙仍在最高警戒状态，前方就是最后的【系统隔离区】。", true, func():
			play_exit_and_next()
		)
	)
	_stage_root.add_child(core)

	spawn_player(Vector2(0, 260))
