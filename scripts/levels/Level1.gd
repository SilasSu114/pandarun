extends RotatingArena

var _relay_collected: bool = false
var _exit_door: Interactable
var _relay: Interactable

func _build_level() -> void:
	set_objective("1. 跳过小芯片\n2. 尝试旋转场景获取继电器\n3. 抵达 F-PANEL 出口")
	append_log("进入主板电路扇区...")
	add_background_texture("res://assets/extracted/lv1_pcb/layer_01.png")

	# Low chip 1 (bottom-middle) - jumpable
	var r6 := psd_rect([1474, 2941, 1852, 3313], 3500.0)
	add_solid_sprite(r6["pos"], Vector2(54, 52), "res://assets/extracted/lv1_pcb/layer_07.png", true)

	# Low chip 2 (bottom-right) - jumpable
	var r7 := psd_rect([2606, 2941, 2984, 3313], 3500.0)
	add_solid_sprite(r7["pos"], Vector2(54, 52), "res://assets/extracted/lv1_pcb/layer_06.png", true)

	# Tall capacitor (right-bottom) - too tall to jump!
	var r2 := psd_rect([2953, 1850, 3313, 3312], 3500.0)
	add_solid_sprite(r2["pos"], r2["size"], "res://assets/extracted/lv1_pcb/layer_02.png", true)

	# Center L-shaped capacitors
	var r4 := psd_rect([993, 1894, 2123, 2275], 3500.0)
	add_solid_sprite(r4["pos"], r4["size"], "res://assets/extracted/lv1_pcb/layer_04.png", true)
	var r5 := psd_rect([993, 1020, 1354, 2265], 3500.0)
	add_solid_sprite(r5["pos"], r5["size"], "res://assets/extracted/lv1_pcb/layer_05.png", true)

	# Top-right capacitor
	var r3 := psd_rect([2404, 191, 2765, 1296], 3500.0)
	add_solid_sprite(r3["pos"], r3["size"], "res://assets/extracted/lv1_pcb/layer_03.png", true)

	# Relay (通关条件) above tall capacitor
	var r8 := psd_rect([2920, 1568, 3313, 1825], 3500.0)
	_relay = Interactable.new()
	_relay.setup(r8["pos"], Vector2(56, 42), "res://assets/extracted/lv1_pcb/layer_08.png", "[E] 获取继电器", true)
	_relay.triggered.connect(_on_relay_collected)
	world_pivot.add_child(_relay)

	# Exit F_PANEL on left wall
	var r9 := psd_rect([144, 1329, 666, 2201], 3500.0)
	_exit_door = Interactable.new()
	_exit_door.setup(r9["pos"], Vector2(72, 110), "res://assets/extracted/lv1_pcb/layer_09.png", "[E] 进入 F-PANEL", false)
	_exit_door.modulate = Color(0.5, 0.5, 0.5, 0.7)
	_exit_door.triggered.connect(_on_exit_triggered)
	world_pivot.add_child(_exit_door)

	spawn_player(Vector2(-240, 260))

	show_dialog("硬件唤醒 · Lv.1", "我是老牌杀毒程序「熊猫卫士」。由于签名库过期，新版防火墙把我隔离在了废弃主板区。\n\n使用 [A/D] 移动，[W] 跳跃。遇到跳不过去的高电容时，按 [Space] 顺时针旋转场景 90°！", true)

func _on_relay_collected(_actor: Node) -> void:
	if _relay_collected:
		return
	_relay_collected = true
	_relay.visible = false
	_relay.is_active = false
	_exit_door.modulate = Color(1, 1, 1, 1)
	AudioManager.play_sfx("unlock")
	append_log("已获取继电器！F-PANEL 接口已激活。")
	set_objective("已获取继电器！\n旋转场景并前往 F-PANEL 出口按 [E]")

func _on_exit_triggered(_actor: Node) -> void:
	if not _relay_collected:
		AudioManager.play_sfx("error")
		show_dialog("接口未通电", "F-PANEL 接口尚未通电！请先获取右上角的【继电器】。", false)
		return
	append_log("F-PANEL 验证通过，正在启动系统...")
	play_exit_and_next()
