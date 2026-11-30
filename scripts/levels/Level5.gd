extends RotatingArena

var _key_box: MovableBox
var _verified: bool = false
var _gate_wall: StaticBody2D
var _core_exit: Interactable

func _build_level() -> void:
	set_objective("1. 旋转使【签名密钥】掉落\n2. 推动密钥 [E] 放入右侧验证槽\n3. 躲避光束并抵达中央【系统核心】按 [E]")
	append_log("进入最终扇区：系统隔离区 (BSOD)...")
	add_background_texture("res://assets/extracted/bg_quarantine/layer_01.png")

	# Maze & platforms
	add_solid_rect(Vector2(-190, -140), Vector2(150, 24), Color(0.7, 0.78, 0.9, 0.92)) # Key ledge
	add_solid_rect(Vector2(170, 140), Vector2(180, 24), Color(0.7, 0.78, 0.9, 0.92)) # Right platform
	add_solid_rect(Vector2(0, 10), Vector2(160, 24), Color(0.7, 0.78, 0.9, 0.92)) # Center platform

	# Corrupted platform on left-mid
	var cp := CorruptedPlatform.new()
	cp.setup(self, Vector2(-150, 70), Vector2(120, 24), 0.5)
	world_pivot.add_child(cp)

	# Firewall Gate blocking Core
	_gate_wall = add_solid_rect(Vector2(0, -110), Vector2(170, 24), Color(0.95, 0.25, 0.25, 0.92))

	# Movable Signature Key
	_key_box = spawn_box(Vector2(-210, -180), Vector2(44, 44), "res://assets/extracted/lv3_in1/layer_05.png", "sig_key")

	# Verification Slot (bottom-right)
	var slot := Interactable.new()
	slot.setup(Vector2(240, 270), Vector2(64, 56), "res://assets/extracted/lv3_out/layer_04.png", "", false)
	slot.modulate = Color(0.3, 0.85, 1.0, 1.0)
	slot.body_entered.connect(func(b):
		if b == _key_box and not _verified:
			_verified = true
			_key_box.visible = false
			if is_instance_valid(_gate_wall):
				_gate_wall.queue_free()
			_core_exit.modulate = Color(0.3, 1.0, 0.5, 1.0)
			AudioManager.play_sfx("unlock")
			append_log("签名密钥已注入！防火墙闸门已开启！")
			set_objective("闸门已开启！\n前往中央上方【系统核心】按 [E] 完成身份验证")
	)
	world_pivot.add_child(slot)

	# Sweeping Laser
	var laser := LaserBeam.new()
	laser.setup(self, Vector2(0, 0), Vector2(8, 560), true, Vector2(-220, 0), Vector2(220, 0), 0.19)
	world_pivot.add_child(laser)

	# Virus patrol near top
	var v1 := VirusEnemy.new()
	v1.setup(self, Vector2(-160, -230), Vector2(160, -230), Vector2(36, 36), "res://assets/extracted/lv4_c1/layer_06.png", 0.35)
	world_pivot.add_child(v1)

	# System Core Exit
	_core_exit = Interactable.new()
	_core_exit.setup(Vector2(0, -170), Vector2(72, 72), "res://assets/extracted/lv1_pcb/layer_08.png", "[E] 执行身份验证", false)
	_core_exit.modulate = Color(0.5, 0.5, 0.5, 0.65)
	_core_exit.triggered.connect(_on_core_triggered)
	world_pivot.add_child(_core_exit)

	spawn_player(Vector2(-235, 260))

	show_dialog("系统隔离区 · 最终章", "这就是新版防火墙的最后防线。\n\n利用场景旋转，将左上角的【签名密钥】送入右下角的【验证槽】以解除封锁，随后前往中央【系统核心】完成最终身份验证！", true)

func _on_core_triggered(_actor: Node) -> void:
	if not _verified:
		AudioManager.play_sfx("error")
		show_dialog("权限不足", "请先将【签名密钥】推入右下角的验证槽！", false)
		return
	append_log("身份验证通过！正在恢复系统正常运行...")
	play_exit_and_next()
