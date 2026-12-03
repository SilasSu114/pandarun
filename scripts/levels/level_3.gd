extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375

var stage: RotationStage
var shell: StageShell
var player: Player
var current_room: String = "out"  # "out", "in1", "in2"

# Popup overlay for IN2 Red Log climax (file_reading -> virus_confirmed)
var _popup_layer: CanvasLayer
var _popup_img: TextureRect
var _popup_waiting_confirm: bool = false
var _on_popup_confirmed: Callable


func _ready() -> void:
	GameState.current_level = 3
	GameState.reset_level_flags()

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player) and not player.is_dead:
			player.set_physics_frozen(false)
		if is_instance_valid(stage):
			stage.allow_player_rotation = true
	)
	shell.restart_requested.connect(func() -> void:
		GameState.push_log("已重置当前子房间：%s" % current_room.to_upper())
		_load_sub_room(current_room, false)
	)
	add_child(shell)

	_build_climax_popup_layer()
	_load_sub_room("out", true)


func _build_climax_popup_layer() -> void:
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = 60
	_popup_layer.visible = false
	add_child(_popup_layer)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.0, 0.02, 0.65)
	_popup_layer.add_child(dim)

	_popup_img = TextureRect.new()
	_popup_img.position = Vector2(700, 445)
	_popup_img.size = Vector2(520, 162)
	_popup_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_popup_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_popup_img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_popup_layer.add_child(_popup_img)

	var hint := Label.new()
	hint.name = "ConfirmHint"
	hint.position = Vector2(0, 626)
	hint.size = Vector2(1920, 32)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "按 [E] 或 [ENTER] 确认..."
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_popup_layer.add_child(hint)


func _unhandled_input(event: InputEvent) -> void:
	if _popup_waiting_confirm and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_popup_waiting_confirm = false
		_popup_layer.visible = false
		AudioManager.play_sfx("ui_click")
		if _on_popup_confirmed.is_valid():
			_on_popup_confirmed.call()
		return
	# Override R to reload ONLY current sub-room without losing cross-room flags!
	if event.is_action_pressed("restart") and not get_tree().paused and not shell.is_dialogue_open():
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("ui_click")
		GameState.push_log("已重置当前子房间：%s" % current_room.to_upper())
		_load_sub_room(current_room, false)


func _psd_rect_to_stage(x1: float, y1: float, x2: float, y2: float) -> Rect2:
	return Rect2(Vector2((x1 - 512.0) * S, (y1 - 512.0) * S), Vector2((x2 - x1) * S, (y2 - y1) * S))


func _add_collider(parent: Node, center: Vector2, sz: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = center
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = sz
	sh.shape = rc
	body.add_child(sh)
	parent.add_child(body)
	return body


func _add_full_sprite(parent: Node, tex_path: String) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(tex_path)
	sp.scale = Vector2(S, S)
	parent.add_child(sp)
	return sp


func _load_sub_room(room_id: String, show_intro: bool) -> void:
	current_room = room_id
	GameState.current_sub_room = "lv3_" + room_id

	if is_instance_valid(stage):
		stage.queue_free()
		await get_tree().process_frame

	stage = RotationStage.new()
	stage.position = Vector2(960, 540)
	stage.rotation = 0.0
	stage.rotation_steps = 0
	shell.set_rotation_angle(0)
	stage.rotation_finished.connect(func(steps: int) -> void:
		shell.set_rotation_angle(steps)
	)
	add_child(stage)

	# Common inner border walls (all 3 rooms have 64px striped border)
	var inner := _psd_rect_to_stage(64, 64, 960, 960)
	var t := 48.0
	_add_collider(stage, Vector2(inner.get_center().x, inner.end.y + t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.get_center().x, inner.position.y - t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.position.x - t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))
	_add_collider(stage, Vector2(inner.end.x + t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))

	match room_id:
		"out":
			_build_room_out(show_intro)
		"in1":
			_build_room_in1(show_intro)
		"in2":
			_build_room_in2(show_intro)


func _spawn_player_at(psd_x: float, psd_y: float) -> void:
	player = Player.new()
	player.position = Vector2((psd_x - 512.0) * S, (psd_y - 512.0) * S)
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(44, 54)
	col.shape = rect
	player.add_child(col)
	stage.add_child(player)


# ==============================================================================
# ROOM 1: OUT (表世界)
# ==============================================================================
func _build_room_out(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv3_out/"
	_add_full_sprite(stage, dir + "layer_01.png")

	# Green visible platforms (always solid)
	_add_full_sprite(stage, dir + "layer_03.png")
	for b in [
		[229, 892, 338, 960],  # bottom step 1
		[328, 766, 434, 832],  # step 2
		[496, 614, 686, 682],  # start platform
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# First yellow folder -> Enter IN1
	_add_full_sprite(stage, dir + "layer_06.png")
	var f1_rect := _psd_rect_to_stage(538, 497, 635, 609)
	var f1 := InteractiveMechanism.new()
	f1.position = f1_rect.get_center()
	var f1s := CollisionShape2D.new()
	var f1r := RectangleShape2D.new()
	f1r.size = f1_rect.size + Vector2(18, 18)
	f1s.shape = f1r
	f1.add_child(f1s)
	f1.interacted.connect(func(_p: Node) -> void:
		GameState.request_glitch(0.55, 0.25)
		GameState.push_log("进入【里世界 1 (IN1)】")
		_load_sub_room("in1", true)
	)
	stage.add_child(f1)

	# Hidden Blue Roads + Arrow + Second Folder (unlocked via Gear)
	var hidden_root := Node2D.new()
	hidden_root.visible = GameState.has_flag("lv3_hidden_shown")
	stage.add_child(hidden_root)
	_add_full_sprite(hidden_root, dir + "layer_02.png")
	_add_full_sprite(hidden_root, dir + "layer_05.png")
	_add_full_sprite(hidden_root, dir + "layer_07.png")

	var hidden_colliders: Array[CollisionShape2D] = []
	for hb in [
		[165, 315, 850, 392],  # search bar main
		[165, 232, 232, 320],  # search left tab
		[482, 232, 548, 320],  # search mid tab
		[780, 232, 850, 320],  # search right tab
		[262, 390, 328, 466],  # search under tab
		[396, 510, 498, 565],  # mid-left small platform
		[320, 64, 390, 148],   # top block 1
		[642, 64, 712, 148],   # top block 2
		[890, 64, 962, 148],   # top block 3
		[890, 622, 962, 818],  # right vertical platform
	]:
		var r := _psd_rect_to_stage(hb[0], hb[1], hb[2], hb[3])
		var body := _add_collider(hidden_root, r.get_center(), r.size)
		var cs := body.get_child(0) as CollisionShape2D
		cs.disabled = not GameState.has_flag("lv3_hidden_shown")
		hidden_colliders.append(cs)

	var f2_rect := _psd_rect_to_stage(538, 709, 634, 821)
	var f2 := InteractiveMechanism.new()
	f2.position = f2_rect.get_center()
	f2.enabled = GameState.has_flag("lv3_hidden_shown")
	var f2s := CollisionShape2D.new()
	var f2r := RectangleShape2D.new()
	f2r.size = f2_rect.size + Vector2(18, 18)
	f2s.shape = f2r
	f2.add_child(f2s)
	f2.interacted.connect(func(_p: Node) -> void:
		GameState.request_glitch(0.6, 0.28)
		GameState.push_log("进入【里世界 2 (IN2)】")
		_load_sub_room("in2", true)
	)
	hidden_root.add_child(f2)

	# Yellow Option Gear (appears after IN1 Log is repaired!)
	if GameState.has_flag("lv3_log_repaired"):
		var gear_sp := _add_full_sprite(stage, dir + "layer_04.png")
		var gear_rect := _psd_rect_to_stage(868, 858, 961, 952)
		var gear := InteractiveMechanism.new()
		gear.position = gear_rect.get_center()
		gear.one_shot = true
		gear.enabled = not GameState.has_flag("lv3_hidden_shown")
		var gs := CollisionShape2D.new()
		var gr := RectangleShape2D.new()
		gr.size = gear_rect.size + Vector2(20, 20)
		gs.shape = gr
		gear.add_child(gs)
		gear.interacted.connect(func(_p: Node) -> void:
			player.set_physics_frozen(true)
			stage.allow_player_rotation = false
			shell.dialogue_finished.connect(func() -> void:
				GameState.set_flag("lv3_hidden_shown", true)
				AudioManager.play_sfx("pickup")
				GameState.request_glitch(0.65, 0.3)
				hidden_root.visible = true
				for cs in hidden_colliders:
					cs.disabled = false
				f2.enabled = true
				gear_sp.modulate = Color(0.6, 0.6, 0.6, 0.7)
				GameState.push_log("已开启「显示隐藏的文件和文件夹」！蓝色隐藏道路与第二个文件夹已浮现！")
				GameState.set_objective("旋转场景前往新浮现的【第二个文件夹】，按 [E] 进入里世界 2")
			, CONNECT_ONE_SHOT)
			shell.show_dialogue([
				{"speaker": "system", "text": "[文件夹选项]\n☑ 显示隐藏的文件、文件夹和驱动器\n\n点击 [OK] 立即应用更改。"}
			])
		)
		stage.add_child(gear)

	# Hazard tape foreground
	_add_full_sprite(stage, dir + "layer_08.png")

	_spawn_player_at(140, 900)

	if show_intro and not GameState.has_flag("lv3_out_intro_seen"):
		GameState.set_flag("lv3_out_intro_seen", true)
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		GameState.set_objective("跳上中间 start 平台，按 [E] 与【第一个文件夹】交互进入里世界 1")
		shell.show_dialogue([
			{"speaker": "system", "text": "[文件夹内部 - 表世界]\n检测到多处隐藏目录结构与损坏日志。"},
			{"speaker": "panda", "text": "先跳上中间平台，按 [E] 进第一个文件夹看看里面有什么日志！"}
		])
	elif GameState.has_flag("lv3_log_repaired") and not GameState.has_flag("lv3_hidden_shown"):
		GameState.set_objective("前往表世界右下角新出现的【黄色选项齿轮】，按 [E] 显示隐藏文件夹")
		GameState.push_log("日志已修复！表世界右下角出现了【选项齿轮】。")


# ==============================================================================
# ROOM 2: IN1 (里世界 1)
# ==============================================================================
func _build_room_in1(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv3_in1/"
	_add_full_sprite(stage, dir + "layer_01.png")
	_add_full_sprite(stage, dir + "layer_02.png")

	# Green static platforms in IN1
	for b in [
		[70, 518, 160, 580],   # small shelf under PNG
		[478, 608, 662, 672],  # center platform under Back button
		[802, 764, 962, 960],  # bottom-right big block
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# Blue PREVIEW panel (pops out as solid platform when PNG is selected!)
	var preview_sp := _add_full_sprite(stage, dir + "layer_03.png")
	preview_sp.visible = false
	var prev_rect := _psd_rect_to_stage(416, 80, 623, 275)
	var prev_body := _add_collider(stage, prev_rect.get_center(), prev_rect.size)
	var prev_cs := prev_body.get_child(0) as CollisionShape2D
	prev_cs.disabled = true

	# Movable PNG (starts unselected; pressing E selects it & pops out PREVIEW!)
	var png_rect := _psd_rect_to_stage(75, 426, 154, 522)
	var png_obj := MovableObject.new()
	png_obj.object_id = "png"
	png_obj.position = png_rect.get_center()
	png_obj.setup_visual(load(dir + "png_normal.png"), Vector2(S, S), Vector2(png_rect.size.x * 0.85, png_rect.size.y * 0.88))
	stage.add_child(png_obj)

	var png_selected := false
	var png_select_area := InteractiveMechanism.new()
	png_select_area.one_shot = true
	var pss := CollisionShape2D.new()
	var psr := RectangleShape2D.new()
	psr.size = Vector2(90, 96)
	pss.shape = psr
	png_select_area.add_child(pss)
	png_select_area.interacted.connect(func(_p: Node) -> void:
		if png_selected:
			return
		png_selected = true
		png_obj.sprite.texture = load(dir + "png_selected.png")
		preview_sp.visible = true
		prev_cs.disabled = false
		AudioManager.play_sfx("pickup")
		GameState.request_glitch(0.45, 0.22)
		GameState.push_log("已选中 PNG！上方【PREVIEW】预览界面已弹出成为实体平台！")
		GameState.set_objective("旋转场景靠近【log】，按 [E] 启动修复协议")
	)
	png_obj.add_child(png_select_area)

	# REPAIRING -> DONE dialog platform (layer_07 frame, layer_08 bar, layer_09 REPAIRING, layer_10 DONE)
	var dlg_frame := _add_full_sprite(stage, dir + "layer_07.png")
	var dlg_bar := _add_full_sprite(stage, dir + "layer_08.png")
	var dlg_rep := _add_full_sprite(stage, dir + "layer_09.png")
	var dlg_done := _add_full_sprite(stage, dir + "layer_10.png")
	dlg_frame.visible = false
	dlg_bar.visible = false
	dlg_rep.visible = false
	dlg_done.visible = false

	var dlg_rect := _psd_rect_to_stage(73, 307, 363, 408)
	var dlg_body := _add_collider(stage, dlg_rect.get_center(), dlg_rect.size)
	var dlg_cs := dlg_body.get_child(0) as CollisionShape2D
	dlg_cs.disabled = true

	# Log file (layer_06)
	_add_full_sprite(stage, dir + "layer_06.png")
	var log_rect := _psd_rect_to_stage(472, 280, 551, 376)
	var log_btn := InteractiveMechanism.new()
	log_btn.position = log_rect.get_center()
	log_btn.one_shot = true
	var ls := CollisionShape2D.new()
	var lr := RectangleShape2D.new()
	lr.size = log_rect.size + Vector2(22, 22)
	ls.shape = lr
	log_btn.add_child(ls)
	log_btn.interacted.connect(func(_p: Node) -> void:
		dlg_frame.visible = true
		dlg_rep.visible = true
		dlg_bar.visible = true
		dlg_cs.disabled = false
		GameState.push_log("正在修复系统日志 (REPAIRING)... 1.5s")
		var tw := create_tween()
		dlg_bar.modulate.a = 0.25
		tw.tween_property(dlg_bar, "modulate:a", 1.0, 1.5)
		tw.finished.connect(func() -> void:
			dlg_rep.visible = false
			dlg_bar.visible = false
			dlg_done.visible = true
			GameState.set_flag("lv3_log_repaired", true)
			AudioManager.play_sfx("clear")
			GameState.push_log("日志修复完成 (DONE)！DONE 对话框已保留为实体平台。")
			GameState.set_objective("连续旋转两次让被选中的 PNG 落回地面，推至右下角垫脚跳上中间【← 回退键】返回表世界")
		)
	)
	stage.add_child(log_btn)

	# Back button (layer_11) -> return to OUT
	_add_full_sprite(stage, dir + "layer_11.png")
	var back_rect := _psd_rect_to_stage(537, 510, 597, 602)
	var back_btn := InteractiveMechanism.new()
	back_btn.position = back_rect.get_center()
	var bs := CollisionShape2D.new()
	var br := RectangleShape2D.new()
	br.size = back_rect.size + Vector2(22, 22)
	bs.shape = br
	back_btn.add_child(bs)
	back_btn.interacted.connect(func(_p: Node) -> void:
		GameState.request_glitch(0.55, 0.25)
		GameState.push_log("返回【表世界 (OUT)】")
		_load_sub_room("out", false)
	)
	stage.add_child(back_btn)

	_spawn_player_at(570, 560)
	if show_intro:
		GameState.set_objective("旋转使左侧【PNG】掉落并按 [E] 选中它弹出 PREVIEW，再修复【log】后返回表世界")


# ==============================================================================
# ROOM 3: IN2 (里世界 2)
# ==============================================================================
func _build_room_in2(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv3_in2/"
	_add_full_sprite(stage, dir + "layer_01.png")
	_add_full_sprite(stage, dir + "layer_02_clean.png")

	# Green fixed walls/platforms in IN2 (flush-aligned to yellow doors to eliminate 1-3px ledges!)
	for b in [
		[286, 212, 578, 286],  # upper L horizontal (flush with door2 bottom y=212, left x=286)
		[506, 66, 578, 286],   # upper L vertical
		[66, 428, 386, 496],   # mid-left shelf
		[66, 892, 200, 960],   # bottom-left block
		[270, 792, 410, 862],  # lower-left shelf (flush with door1 left x=410)
		[486, 615, 612, 684],  # center horizontal connector (flush with door1 top y=615 & right x=486)
		[612, 440, 682, 960],  # main tall vertical divider (flush with door3 top y=440 & left x=682)
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# 3 Shrinkable Yellow Doors (0.4s smooth scale, flush-aligned with adjacent green walls!)
	var door1 := _make_shrink_door(dir + "door1_full.png", 410, 615, 486, 962)
	var door2 := _make_shrink_door(dir + "door2.png", 286, 64, 358, 212)
	var door3 := _make_shrink_door(dir + "door3.png", 682, 440, 965, 513)

	# Switch 1: bottom ↕ (layer_06) -> shrink Door #1 upward by the bottom 98px (to y: 615..864)!
	_make_scale_switch(dir + "layer_06.png", 558, 901, 604, 947, func() -> void:
		var ratio := 249.0 / 347.0
		var shift_up := -((347.0 - 249.0) * 0.5) * S
		_shrink_door(door1, Vector2(1.0, ratio), Vector2(0, shift_up), false)
		GameState.push_log("垂直缩放 #1 激活：黄色伸缩门已向上收缩，下方通道开启！")
	)
	# Switch 2: top ↕ (layer_07) -> shrink door2 upward to disappear
	_make_scale_switch(dir + "layer_07.png", 230, 74, 276, 120, func() -> void:
		_shrink_door(door2, Vector2(1.0, 0.02), Vector2(0, -door2["size"].y * 0.48), true)
		GameState.push_log("垂直缩放 #2 激活：上方黄门已收缩消失！")
	)
	# Switch 3: right ↔ (layer_08) -> shrink door3 leftward leaving generous drop-down gap on right
	_make_scale_switch(dir + "layer_08.png", 794, 384, 840, 430, func() -> void:
		_shrink_door(door3, Vector2(0.38, 1.0), Vector2(-door3["size"].x * 0.31, 0), false)
		GameState.push_log("水平缩放 #3 激活：右侧黄门已向左收缩，露出通往红色 log 的缺口！")
	)

	# Blue PREVIEW barrier (layer_13) -> disappears when PNG enters Recycle Bin
	var prev_sp := _add_full_sprite(stage, dir + "layer_13.png")
	var prev_rect := _psd_rect_to_stage(732, 512, 914, 616)
	var prev_body := _add_collider(stage, prev_rect.get_center(), prev_rect.size)
	var prev_cs := prev_body.get_child(0) as CollisionShape2D

	# Selected PNG (movable)
	var png_rect := _psd_rect_to_stage(393, 72, 473, 169)
	var png_obj := MovableObject.new()
	png_obj.object_id = "png_in2"
	png_obj.position = png_rect.get_center()
	png_obj.setup_visual(load(dir + "png_selected.png"), Vector2(S, S), Vector2(png_rect.size.x * 0.8, png_rect.size.y * 0.85))
	stage.add_child(png_obj)

	# Green Recycle Bin (layer_11)
	_add_full_sprite(stage, dir + "layer_11.png")
	var bin_rect := _psd_rect_to_stage(61, 66, 166, 174)
	var bin_zone := Area2D.new()
	bin_zone.position = bin_rect.get_center()
	var bins := CollisionShape2D.new()
	var binr := RectangleShape2D.new()
	binr.size = bin_rect.size + Vector2(20, 20)
	bins.shape = binr
	bin_zone.add_child(bins)
	bin_zone.body_entered.connect(func(b: Node2D) -> void:
		if b is MovableObject and (b as MovableObject).object_id == "png_in2":
			b.queue_free()
			prev_sp.visible = false
			if is_instance_valid(prev_body):
				prev_body.queue_free()
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.55, 0.25)
			GameState.push_log("已将被选中的 PNG 投入回收站！右侧 PREVIEW 界面已关闭！")
	)
	stage.add_child(bin_zone)

	# Third Cyan Hidden Folder (layer_12) — hidden until Red Log climax finishes!
	var f3_sp := _add_full_sprite(stage, dir + "layer_12.png")
	f3_sp.visible = false
	var f3_rect := _psd_rect_to_stage(863, 869, 963, 957)
	var f3 := InteractiveMechanism.new()
	f3.position = f3_rect.get_center()
	f3.enabled = false
	var f3s := CollisionShape2D.new()
	var f3r := RectangleShape2D.new()
	f3r.size = f3_rect.size + Vector2(18, 18)
	f3s.shape = f3r
	f3.add_child(f3s)
	f3.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("clear")
		SaveManager.unlock_level(4)
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		GameState.request_glitch(0.9, 0.4)
		GameState.push_log("Lv.3 通关！正在追踪病毒进入熊猫窗口（Lv.4）……")
		shell.dialogue_finished.connect(func() -> void:
			get_tree().change_scene_to_file("res://scenes/levels/level_4.tscn")
		, CONNECT_ONE_SHOT)
		shell.show_dialogue([
			{"speaker": "system", "text": "[追踪到病毒源头] 正在切入被感染的熊猫窗口……"},
			{"speaker": "panda", "text": "原来真病毒躲在里面篡改日志！准备进入第四关（病毒劫持战）。"}
		])
	)
	stage.add_child(f3)

	# Red Log (layer_10) -> Climax: file_reading (1.2s) -> glitch -> virus_confirmed -> reveal f3!
	_add_full_sprite(stage, dir + "layer_10.png")
	var rlog_rect := _psd_rect_to_stage(761, 857, 857, 968)
	var rlog := InteractiveMechanism.new()
	rlog.position = rlog_rect.get_center()
	rlog.one_shot = true
	var rls := CollisionShape2D.new()
	var rlr := RectangleShape2D.new()
	rlr.size = rlog_rect.size + Vector2(20, 20)
	rls.shape = rlr
	rlog.add_child(rls)
	rlog.interacted.connect(func(_p: Node) -> void:
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		_popup_layer.visible = true
		_popup_layer.get_node("ConfirmHint").visible = false
		_popup_img.texture = load("res://assets/ui/file_reading.png")
		AudioManager.play_sfx("interact")
		GameState.push_log("正在读取红色异常日志……")
		await get_tree().create_timer(1.2).timeout
		AudioManager.play_sfx("death")
		GameState.request_glitch(0.95, 0.45)
		_popup_img.texture = load("res://assets/ui/virus_confirmed.png")
		_popup_layer.get_node("ConfirmHint").visible = true
		_popup_waiting_confirm = true
		_on_popup_confirmed = func() -> void:
			f3_sp.visible = true
			f3.enabled = true
			player.set_physics_frozen(false)
			stage.allow_player_rotation = true
			GameState.push_log("[警报] 发现未知病毒痕迹，已确认病毒感染！右下角隐藏文件夹已浮现！")
			GameState.set_objective("与右下角新出现的【青色隐藏文件夹】按 [E] 交互进入第四关")
	)
	stage.add_child(rlog)

	_spawn_player_at(550, 740)
	if show_intro:
		GameState.set_objective("利用三处缩放机关收缩黄门，将 PNG 推入左上角【回收站】消除 PREVIEW，再读取右下角【红色 log】")


func _make_shrink_door(tex_path: String, x1: float, y1: float, x2: float, y2: float) -> Dictionary:
	var r := _psd_rect_to_stage(x1, y1, x2, y2)
	var body := StaticBody2D.new()
	body.position = r.get_center()
	var sp := Sprite2D.new()
	sp.texture = load(tex_path)
	sp.scale = Vector2(S, S)
	body.add_child(sp)
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = r.size
	sh.shape = rc
	body.add_child(sh)
	stage.add_child(body)
	return {"body": body, "sprite": sp, "shape": sh, "rect": rc, "size": r.size}


func _shrink_door(door: Dictionary, target_scale: Vector2, pos_offset: Vector2, disable_after: bool) -> void:
	var body: StaticBody2D = door["body"]
	var sp: Sprite2D = door["sprite"]
	var sh: CollisionShape2D = door["shape"]
	var rc: RectangleShape2D = door["rect"]
	var orig_size: Vector2 = door["size"]
	var new_size := Vector2(orig_size.x * target_scale.x, orig_size.y * target_scale.y)

	# Avoid non-uniform StaticBody2D scaling (Godot 4 physics ignores non-uniform body scale!)
	# Scale Sprite2D visually + tween RectangleShape2D.size directly for exact collision!
	var tw := create_tween().set_parallel(true)
	tw.tween_property(sp, "scale", Vector2(S * target_scale.x, S * target_scale.y), 0.4).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(rc, "size", new_size, 0.4).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(body, "position", body.position + pos_offset, 0.4).set_trans(Tween.TRANS_CUBIC)
	if disable_after:
		tw.finished.connect(func() -> void:
			body.visible = false
			sh.set_deferred("disabled", true)
		)


func _make_scale_switch(tex_path: String, x1: float, y1: float, x2: float, y2: float, on_trigger: Callable) -> void:
	var sp := _add_full_sprite(stage, tex_path)
	var r := _psd_rect_to_stage(x1, y1, x2, y2)
	var sw := InteractiveMechanism.new()
	sw.position = r.get_center()
	sw.one_shot = true
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = r.size + Vector2(28, 28)
	sh.shape = rc
	sw.add_child(sh)
	sw.interacted.connect(func(_p: Node) -> void:
		sp.modulate = Color(0.45, 0.45, 0.5, 0.65)
		on_trigger.call()
	)
	stage.add_child(sw)
