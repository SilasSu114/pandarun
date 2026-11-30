extends RotatingArena

var _folder_unlocked: bool = false
var _pointer_box: MovableBox
var _folder_area: Interactable
var _exit_door: Interactable

func _build_level() -> void:
	set_objective("1. 躲避红色扫描光束\n2. 旋转使鼠标指针掉落\n3. 推动指针 [E] 触碰文件夹\n4. 抵达 ENTER 出口")
	append_log("进入混乱电脑桌面...")
	add_background_texture("res://assets/extracted/lv2_color/layer_01.png")

	# Left floating platform
	var p1 := psd_rect([514, 1273, 853, 1382], 2048.0)
	add_solid_sprite(p1["pos"], p1["size"], "res://assets/extracted/lv2_color/layer_02.png", true)

	# Right platform
	var p2 := psd_rect([1326, 733, 1908, 849], 2048.0)
	add_solid_sprite(p2["pos"], p2["size"], "res://assets/extracted/lv2_color/layer_03.png", true)

	# Movable Cursor Pointer on top of left floating platform
	_pointer_box = spawn_box(p1["pos"] + Vector2(0, -48), Vector2(44, 48), "res://assets/extracted/lv2_color/layer_04.png", "pointer")

	# Folder target near right platform
	var f_rect := psd_rect([1594, 840, 1910, 1113], 2048.0)
	_folder_area = Interactable.new()
	_folder_area.setup(f_rect["pos"], Vector2(64, 56), "res://assets/extracted/lv2_color/layer_05.png", "", false)
	_folder_area.body_entered.connect(_on_folder_body_entered)
	world_pivot.add_child(_folder_area)

	# Exit ENTER at top
	var e_rect := psd_rect([740, 60, 1384, 376], 2048.0)
	_exit_door = Interactable.new()
	_exit_door.setup(e_rect["pos"], Vector2(150, 66), "res://assets/extracted/lv2_color/layer_06.png", "[E] 进入文件夹", false)
	_exit_door.modulate = Color(0.5, 0.5, 0.5, 0.7)
	_exit_door.triggered.connect(_on_exit_triggered)
	world_pivot.add_child(_exit_door)

	# Sweeping vertical laser beam (sweeps horizontally across center)
	var laser := LaserBeam.new()
	laser.setup(self, Vector2(0, 0), Vector2(8, 600), true, Vector2(-190, 0), Vector2(190, 0), 0.22)
	world_pivot.add_child(laser)

	spawn_player(Vector2(-235, 260))

	show_dialog("桌面异常 · Lv.2", "系统桌面已被严重破坏，红色扫描光束正在巡逻！\n\n利用 [Space] 旋转改变重力，让浮空平台上的【鼠标指针】掉落，按 [E] 推动指针去点击右侧的【文件夹】，即可解锁顶部 ENTER 出口。", true)

func _on_folder_body_entered(body: Node2D) -> void:
	if _folder_unlocked:
		return
	if body == _pointer_box:
		_folder_unlocked = true
		_exit_door.modulate = Color(1, 1, 1, 1)
		_folder_area.modulate = Color(0.3, 1.0, 0.5, 1.0)
		AudioManager.play_sfx("unlock")
		append_log("指针已双击文件夹！ENTER 出口已开启。")
		set_objective("ENTER 出口已解锁！\n躲避光束并前往 ENTER 按 [E]")

func _on_exit_triggered(_actor: Node) -> void:
	if not _folder_unlocked:
		AudioManager.play_sfx("error")
		show_dialog("出口锁定", "请先推动【鼠标指针】触碰【文件夹】来解锁 ENTER 出口！", false)
		return
	append_log("正在打开文件夹，进入系统深层...")
	play_exit_and_next()
