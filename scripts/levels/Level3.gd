extends RotatingArena

var _sub_container: Node2D
var _popup_overlay: TextureRect

func _build_level() -> void:
	append_log("进入文件内部扇区 (Lv.3)...")
	_sub_container = Node2D.new()
	world_pivot.add_child(_sub_container)
	_load_sub_room(GameManager.lv3_state["sub_room"])

func _clear_sub_room() -> void:
	for c in _sub_container.get_children():
		c.queue_free()
	movable_boxes.clear()
	if player and is_instance_valid(player):
		player.queue_free()
		player = null
	world_pivot.rotation = 0.0
	rotation_steps = 0
	is_rotating = false
	_waiting_for_landing = false

func _load_sub_room(room: String) -> void:
	_clear_sub_room()
	GameManager.lv3_state["sub_room"] = room
	match room:
		"OUT":
			_build_out()
		"IN1":
			_build_in1()
		"IN2":
			_build_in2()

func _add_sub_solid(pos: Vector2, sz: Vector2, color: Color = Color(0.75, 0.78, 0.82, 0.92)) -> StaticBody2D:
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
	_sub_container.add_child(body)
	return body

func _add_sub_bg(tex_path: String) -> void:
	var sp := Sprite2D.new()
	var tex := load(tex_path) as Texture2D
	sp.texture = tex
	sp.z_index = -10
	if tex:
		sp.scale = Vector2(ARENA_SIZE / float(tex.get_width()), ARENA_SIZE / float(tex.get_height()))
	_sub_container.add_child(sp)

# ==================== OUT (表世界) ====================
func _build_out() -> void:
	_add_sub_bg("res://assets/extracted/lv3_out/layer_01.png")
	append_log("当前位置: 表世界 (OUT)")

	# Search bar upper barrier + pillars
	_add_sub_solid(Vector2(0, -110), Vector2(420, 26), Color(0.65, 0.68, 0.74, 0.95))
	_add_sub_solid(Vector2(-195, -165), Vector2(26, 90), Color(0.65, 0.68, 0.74, 0.95))
	_add_sub_solid(Vector2(0, -165), Vector2(26, 90), Color(0.65, 0.68, 0.74, 0.95))
	_add_sub_solid(Vector2(195, -165), Vector2(26, 90), Color(0.65, 0.68, 0.74, 0.95))

	# Stepping platforms to reach center Folder 1
	_add_sub_solid(Vector2(-160, 265), Vector2(80, 24), Color(0.2, 0.8, 0.3, 0.85))
	_add_sub_solid(Vector2(-95, 195), Vector2(80, 24), Color(0.2, 0.8, 0.3, 0.85))
	_add_sub_solid(Vector2(-35, 125), Vector2(80, 24), Color(0.2, 0.8, 0.3, 0.85))
	_add_sub_solid(Vector2(45, 75), Vector2(105, 28), Color(0.2, 0.8, 0.3, 0.85)) # start platform
	_add_sub_solid(Vector2(270, 130), Vector2(36, 150), Color(0.2, 0.35, 0.85, 0.85)) # right wall

	# Folder 1 -> IN1
	var f1 := Interactable.new()
	f1.setup(Vector2(45, 25), Vector2(48, 44), "res://assets/extracted/lv3_out/layer_06.png", "[E] 进入里世界1", false)
	f1.triggered.connect(func(_a):
		append_log("进入里世界 1 (IN1)...")
		_load_sub_room("IN1")
	)
	_sub_container.add_child(f1)

	if not GameManager.lv3_state["log_repaired"]:
		set_objective("跳上平台按 [E] 与文件夹交互，进入里世界1")
		spawn_player(Vector2(-240, 260))
		if not GameManager.lv3_state["png_selected"]:
			show_dialog("文件内部 · Lv.3", "这里是系统文件深层。跳上绿色平台，按 [E] 进入中央的【文件夹】，寻找并修复被病毒破坏的 Log 文件！", true)
	else:
		# Spawn Options Gear in bottom-right
		var gear := Interactable.new()
		gear.setup(Vector2(265, 265), Vector2(54, 54), "res://assets/extracted/lv3_out/layer_04.png", "[E] 系统选项", false)
		gear.triggered.connect(_on_gear_triggered)
		_sub_container.add_child(gear)

		if GameManager.lv3_state["hidden_road_shown"]:
			_spawn_hidden_road_and_f2()
			set_objective("隐藏文件夹已出现！旋转并前往右侧【隐藏文件夹】按 [E] 进入里世界2")
		else:
			set_objective("Log 已修复！前往右下角【选项齿轮】按 [E]")

		spawn_player(Vector2(45, 35))

func _on_gear_triggered(_actor: Node) -> void:
	if GameManager.lv3_state["hidden_road_shown"]:
		return
	show_dialog("文件夹选项", "检测到隐藏系统路径。\n\n确认开启「显示隐藏的文件和文件夹」？", false, func():
		GameManager.lv3_state["hidden_road_shown"] = true
		AudioManager.play_sfx("unlock")
		append_log("已开启「显示隐藏的文件和文件夹」！")
		_spawn_hidden_road_and_f2()
		set_objective("隐藏道路已浮现！前往右侧【隐藏文件夹】按 [E] 进入里世界2")
	)

func _spawn_hidden_road_and_f2() -> void:
	_add_sub_solid(Vector2(180, 195), Vector2(85, 24), Color(0.95, 0.85, 0.2, 0.9))
	var f2 := Interactable.new()
	f2.setup(Vector2(215, 130), Vector2(48, 44), "res://assets/extracted/lv3_out/layer_05.png", "[E] 进入里世界2", false)
	f2.triggered.connect(func(_a):
		append_log("进入里世界 2 (IN2)...")
		_load_sub_room("IN2")
	)
	_sub_container.add_child(f2)

# ==================== IN1 (里世界1) ====================
func _build_in1() -> void:
	_add_sub_bg("res://assets/extracted/lv3_in1/layer_01.png")
	append_log("当前位置: 里世界 1 (IN1)")
	set_objective("1. 旋转使 PNG 掉落并按 [E] 选中\n2. 旋转并按 [E] 修复 Log\n3. 旋转两次，推动 PNG 到右边垫脚\n4. 按 [E] 点击回退键返回表世界")

	# Platforms
	_add_sub_solid(Vector2(-250, -10), Vector2(60, 22), Color(0.2, 0.85, 0.3, 0.85)) # PNG ledge
	_add_sub_solid(Vector2(30, 80), Vector2(110, 24), Color(0.2, 0.85, 0.3, 0.85)) # Center platform
	_add_sub_solid(Vector2(240, 250), Vector2(100, 100), Color(0.2, 0.85, 0.3, 0.85)) # Right obstacle
	_add_sub_solid(Vector2(15, -210), Vector2(120, 90), Color(0.15, 0.35, 0.85, 0.7)) # PREVIEW frame

	# Movable PNG
	var png_tex := "res://assets/extracted/lv3_in1/layer_05.png" if GameManager.lv3_state["png_selected"] else "res://assets/extracted/lv3_in1/layer_04.png"
	var png_box := MovableBox.new()
	png_box.position = Vector2(-250, -45)
	png_box.box_id = "png"
	png_box.z_index = 4
	png_box.setup_visual(load(png_tex), Vector2(46, 52))
	_sub_container.add_child(png_box)
	movable_boxes.append(png_box)

	# Select PNG trigger (follows png_box)
	var sel_area := Interactable.new()
	sel_area.setup(Vector2.ZERO, Vector2(68, 68), "", "[E] 选中 PNG", false)
	sel_area.is_active = not GameManager.lv3_state["png_selected"]
	sel_area.triggered.connect(func(_a):
		GameManager.lv3_state["png_selected"] = true
		sel_area.is_active = false
		png_box.set_texture(load("res://assets/extracted/lv3_in1/layer_05.png"))
		AudioManager.play_sfx("unlock")
		append_log("已选中 PNG！PREVIEW 界面已弹出。")
	)
	png_box.add_child(sel_area)

	# Log file
	var log_item := Interactable.new()
	log_item.setup(Vector2(5, -120), Vector2(44, 48), "res://assets/extracted/lv3_in1/layer_11.png", "[E] 修复 Log", false)
	log_item.triggered.connect(func(_a):
		if GameManager.lv3_state["log_repaired"]:
			return
		append_log("正在修复 Log (REPAIRING...)...")
		show_dialog("REPAIRING...", "正在修复系统日志，请稍候...\n[DONE! 修复完成，对话框已锁定位置]", false, func():
			GameManager.lv3_state["log_repaired"] = true
			log_item.is_active = false
			# Spawn DONE solid block per GDD!
			_add_sub_solid(Vector2(-170, -100), Vector2(150, 38), Color(0.2, 0.85, 0.4, 0.92))
			AudioManager.play_sfx("unlock")
			append_log("Log 修复完成 (DONE)！现在连续旋转两次并推动 PNG 到右侧。")
		)
	)
	_sub_container.add_child(log_item)

	# Backspace key (回退键)
	var back_btn := Interactable.new()
	back_btn.setup(Vector2(30, 35), Vector2(42, 42), "res://assets/extracted/lv3_in1/layer_11.png", "[E] 返回表世界", false)
	back_btn.triggered.connect(func(_a):
		if not GameManager.lv3_state["log_repaired"]:
			show_dialog("尚未完成修复", "请先选中 PNG 并修复 Log 文件后再返回表世界！", true)
			return
		append_log("返回表世界 (OUT)...")
		_load_sub_room("OUT")
	)
	_sub_container.add_child(back_btn)

	spawn_player(Vector2(30, 42))

# ==================== IN2 (里世界2) ====================
func _build_in2() -> void:
	_add_sub_bg("res://assets/extracted/lv3_in2/layer_01.png")
	append_log("当前位置: 里世界 2 (IN2)")
	set_objective("1. 触发垂直/水平缩放打开三道门\n2. 推动被选中的PNG至角落回收站\n3. 与右下角红色 Log 交互并进入隐藏文件夹")

	# Maze walls
	_add_sub_solid(Vector2(-220, -25), Vector2(180, 24), Color(0.2, 0.85, 0.3, 0.85))
	_add_sub_solid(Vector2(-50, -170), Vector2(190, 24), Color(0.2, 0.85, 0.3, 0.85))
	_add_sub_solid(Vector2(100, 110), Vector2(24, 340), Color(0.2, 0.85, 0.3, 0.85))
	_add_sub_solid(Vector2(-50, 255), Vector2(24, 110), Color(0.2, 0.85, 0.3, 0.85))

	# Doors (yellow-bordered)
	var door1 := _add_sub_solid(Vector2(-50, 125), Vector2(24, 130), Color(0.95, 0.85, 0.15, 0.92))
	var door2 := _add_sub_solid(Vector2(-130, -245), Vector2(24, 110), Color(0.95, 0.85, 0.15, 0.92))
	var door3 := _add_sub_solid(Vector2(215, -35), Vector2(170, 24), Color(0.95, 0.85, 0.15, 0.92))

	# Selected PNG movable box
	var png_box := MovableBox.new()
	png_box.position = Vector2(-50, -240)
	png_box.box_id = "selected_png"
	png_box.z_index = 4
	png_box.setup_visual(load("res://assets/extracted/lv3_in1/layer_05.png"), Vector2(42, 48))
	_sub_container.add_child(png_box)
	movable_boxes.append(png_box)

	# Recycle bin (top-left corner)
	var bin := Interactable.new()
	bin.setup(Vector2(-260, -260), Vector2(64, 64), "res://assets/extracted/lv3_in2/layer_11.png", "", false)
	bin.body_entered.connect(func(b):
		if b == png_box and not GameManager.lv3_state["png_recycled"]:
			GameManager.lv3_state["png_recycled"] = true
			png_box.visible = false
			AudioManager.play_sfx("unlock")
			append_log("已将 PNG 移入回收站！PREVIEW 界面已清除。")
	)
	_sub_container.add_child(bin)

	# Vertical Scale 1 (bottom) -> opens door1
	var vs1 := Interactable.new()
	vs1.setup(Vector2(40, 265), Vector2(44, 44), "res://assets/extracted/lv3_in2/layer_06.png", "[E] 垂直缩放 (开门1)", false)
	vs1.triggered.connect(func(_a):
		door1.queue_free()
		vs1.is_active = false
		AudioManager.play_sfx("unlock")
		append_log("门 1 已开启！")
	)
	_sub_container.add_child(vs1)

	# Vertical Scale 2 (top) -> opens door2
	var vs2 := Interactable.new()
	vs2.setup(Vector2(-175, -260), Vector2(44, 44), "res://assets/extracted/lv3_in2/layer_07.png", "[E] 垂直缩放 (开门2)", false)
	vs2.triggered.connect(func(_a):
		door2.queue_free()
		vs2.is_active = false
		AudioManager.play_sfx("unlock")
		append_log("门 2 已开启！")
	)
	_sub_container.add_child(vs2)

	# Horizontal Scale (right) -> opens door3
	var hs := Interactable.new()
	hs.setup(Vector2(180, -80), Vector2(44, 44), "res://assets/extracted/lv3_in2/layer_08.png", "[E] 水平缩放 (开门3)", false)
	hs.triggered.connect(func(_a):
		door3.queue_free()
		hs.is_active = false
		AudioManager.play_sfx("unlock")
		append_log("门 3 已开启！前往右下角红色 Log。")
	)
	_sub_container.add_child(hs)

	# Hidden Folder 3 (appears after Red Log)
	var f3 := Interactable.new()
	f3.setup(Vector2(265, 255), Vector2(52, 48), "res://assets/extracted/lv3_in2/layer_12.png", "[E] 进入深层 (Lv.4)", false)
	f3.visible = false
	f3.is_active = false
	f3.triggered.connect(func(_a):
		append_log("突破文件封锁，正在切入熊猫窗口扇区...")
		play_exit_and_next()
	)
	_sub_container.add_child(f3)

	# Red Log (bottom-right)
	var red_log := Interactable.new()
	red_log.setup(Vector2(185, 255), Vector2(48, 52), "res://assets/extracted/lv3_in1/layer_11.png", "[E] 读取红色 Log", false)
	red_log.modulate = Color(1.0, 0.35, 0.35, 1.0)
	red_log.triggered.connect(func(_a):
		if GameManager.lv3_state["red_log_read"]:
			return
		GameManager.lv3_state["red_log_read"] = true
		red_log.is_active = false
		AudioManager.play_sfx("error")
		append_log("警告：发现未知病毒痕迹！已确认病毒感染！")
		show_dialog("文件读取中 · 病毒警报", "正在读取红色 Log...\n\n[!] 发现未知病毒痕迹\n[!] 已确认病毒感染！\n\n右侧已出现隐藏文件夹，请立即前往！", false, func():
			f3.visible = true
			f3.is_active = true
			set_objective("已确认病毒感染！与右侧【隐藏文件夹】按 [E] 交互进入 Lv.4")
		)
	)
	_sub_container.add_child(red_log)

	spawn_player(Vector2(-260, 270))
