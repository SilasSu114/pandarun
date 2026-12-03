extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375
const LV5_DIR := "res://assets/levels/lv5_c2/"

var stage: RotationStage
var shell: StageShell
var player: Player
var current_room: String = "c1"  # "c1", "c2", "end"
var _victory_layer: CanvasLayer


func _ready() -> void:
	GameState.current_level = 5
	GameState.reset_level_flags()

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player) and not player.is_dead:
			player.set_physics_frozen(false)
		if is_instance_valid(stage) and current_room != "end":
			stage.allow_player_rotation = true
	)
	shell.restart_requested.connect(func() -> void:
		if _victory_layer != null and _victory_layer.visible:
			return
		GameState.push_log("已重置当前区域：%s" % current_room.to_upper())
		_load_sub_room(current_room, false)
	)
	add_child(shell)

	_load_sub_room("c1", true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and not get_tree().paused and not shell.is_dialogue_open():
		if _victory_layer != null and _victory_layer.visible:
			return
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("ui_click")
		GameState.push_log("已重置当前区域：%s" % current_room.to_upper())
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


func _add_styled_platform(parent: Node, x1: float, y1: float, x2: float, y2: float, border_col: Color, fill_col: Color = Color(0.92, 0.94, 0.98, 0.92), start_visible: bool = true) -> Dictionary:
	var r := _psd_rect_to_stage(x1, y1, x2, y2)
	var body := _add_collider(parent, r.get_center(), r.size)
	var cs := body.get_child(0) as CollisionShape2D
	cs.disabled = not start_visible
	body.visible = start_visible

	var panel := PanelContainer.new()
	panel.position = -r.size * 0.5
	panel.size = r.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_col
	sb.border_width_left = 4
	sb.border_width_top = 4
	sb.border_width_right = 4
	sb.border_width_bottom = 4
	sb.border_color = border_col
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	panel.add_theme_stylebox_override("panel", sb)
	body.add_child(panel)
	return {"body": body, "shape": cs}


func _reveal_group(group: Array) -> void:
	for p in group:
		p["body"].visible = true
		p["shape"].set_deferred("disabled", false)


func _load_sub_room(room_id: String, show_intro: bool) -> void:
	current_room = room_id
	GameState.current_sub_room = "lv5_" + room_id

	if is_instance_valid(stage):
		stage.queue_free()
		await get_tree().process_frame

	stage = RotationStage.new()
	stage.position = Vector2(960, 540)
	stage.rotation = 0.0
	stage.rotation_steps = 0
	stage.allow_player_rotation = (room_id != "end")
	shell.set_rotation_angle(0)
	stage.rotation_finished.connect(func(steps: int) -> void:
		shell.set_rotation_angle(steps)
	)
	add_child(stage)

	var inner := _psd_rect_to_stage(60, 60, 964, 964)
	var t := 48.0
	_add_collider(stage, Vector2(inner.get_center().x, inner.end.y + t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.get_center().x, inner.position.y - t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.position.x - t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))
	_add_collider(stage, Vector2(inner.end.x + t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))

	match room_id:
		"c1":
			_build_c1(show_intro)
		"c2":
			_build_c2(show_intro)
		"end":
			_build_end()


func _spawn_player_at(psd_x: float, psd_y: float) -> void:
	player = Player.new()
	player.max_jumps = 1  # Classic single-jump puzzle finale
	player.can_cling_walls = false
	player.position = Vector2((psd_x - 512.0) * S, (psd_y - 512.0) * S)
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(44, 54)
	col.shape = rect
	player.add_child(col)
	stage.add_child(player)


# ==============================================================================
# C1: SYSTEM QUARANTINE (BSOD :( — Purge 3 Residual Virus FILEs)
# ==============================================================================
func _build_c1(show_intro: bool) -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/levels/lv5_quarantine/composite.png")
	bg.scale = Vector2(S, S)
	stage.add_child(bg)

	# Green always-visible platforms (matching GDD Lv.5 C1)
	for g in [
		[390, 410, 448, 690],  # mid-left pillar
		[530, 260, 588, 560],  # mid-right tall pillar
		[760, 220, 960, 276],  # upper-right shelf
	]:
		_add_styled_platform(stage, g[0], g[1], g[2], g[3], Color(0.22, 0.95, 0.42), Color(0.88, 0.98, 0.92, 0.92), true)

	# Stage 1 -> Yellow platforms
	var yellow_group := [
		_add_styled_platform(stage, 235, 480, 295, 760, Color(1.0, 0.86, 0.18), Color(1.0, 0.98, 0.86, 0.92), false),
		_add_styled_platform(stage, 120, 310, 340, 366, Color(1.0, 0.86, 0.18), Color(1.0, 0.98, 0.86, 0.92), false),
	]
	# Stage 2 -> Orange platforms
	var orange_group := [
		_add_styled_platform(stage, 588, 690, 960, 746, Color(1.0, 0.56, 0.16), Color(1.0, 0.94, 0.86, 0.92), false),
		_add_styled_platform(stage, 710, 510, 960, 566, Color(1.0, 0.56, 0.16), Color(1.0, 0.94, 0.86, 0.92), false),
	]
	# Stage 3 -> Cyan platforms + User Folder
	var cyan_group := [
		_add_styled_platform(stage, 360, 170, 540, 224, Color(0.2, 0.88, 1.0), Color(0.86, 0.97, 1.0, 0.92), false),
		_add_styled_platform(stage, 120, 190, 260, 244, Color(0.2, 0.88, 1.0), Color(0.86, 0.97, 1.0, 0.92), false),
	]

	# User Folder (top-left, revealed after all 3 FILEs are purged)
	var ufolder_rect := _psd_rect_to_stage(86, 86, 178, 174)
	var ufolder_sp := Sprite2D.new()
	ufolder_sp.texture = load(LV5_DIR + "user_unlocked.png")
	ufolder_sp.position = ufolder_rect.get_center()
	ufolder_sp.visible = false
	stage.add_child(ufolder_sp)

	var ufolder := InteractiveMechanism.new()
	ufolder.position = ufolder_rect.get_center()
	ufolder.enabled = false
	var ufs := CollisionShape2D.new()
	var ufr := RectangleShape2D.new()
	ufr.size = Vector2(96, 96)
	ufs.shape = ufr
	ufolder.add_child(ufs)
	ufolder.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.6, 0.28)
		GameState.push_log("进入【权限控制中心 (C2)】")
		_load_sub_room("c2", true)
	)
	stage.add_child(ufolder)

	# 3 Virus Residual FILEs
	var purged := {"count": 0}
	var f2 := _make_virus_file(535, 890, false, func() -> void:
		purged["count"] += 1
		_reveal_group(orange_group)
		GameState.push_log("已清除病毒残留 FILE #2/3！橙色通道已开启！")
	)
	var f3 := _make_virus_file(660, 625, false, func() -> void:
		purged["count"] += 1
		_reveal_group(cyan_group)
		ufolder_sp.visible = true
		ufolder.enabled = true
		GameState.push_log("已清除全部 3 个病毒残留 FILE！左上角【用户文件夹】已解锁！")
		GameState.set_objective("旋转并前往左上角【用户文件夹】，按 [E] 进入权限控制中心")
	)
	_make_virus_file(285, 815, true, func() -> void:
		purged["count"] += 1
		_reveal_group(yellow_group)
		f2["reveal"].call()
		GameState.push_log("已清除病毒残留 FILE #1/3！黄色通道已开启，下一个 FILE 已定位！")
	)
	# Reveal FILE #3 when FILE #2 is purged
	f2["btn"].interacted.connect(func(_p: Node) -> void:
		f3["reveal"].call()
	)

	_spawn_player_at(140, 890)
	GameState.set_objective("隔离区清理：按 [SPACE] 旋转并依次按 [E] 清除 3 个红色病毒残留【FILE】")
	if show_intro:
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		shell.show_dialogue([
			{"speaker": "system", "text": "[系统隔离区 - BSOD 恢复模式]\n空间控制权已归还！现在你可以再次自由按 [SPACE] 旋转空间。"},
			{"speaker": "panda", "text": "虽然病毒核心被摧毁了，但隔离区还残留着 3 个红色病毒 FILE！依次按 [E] 清理掉它们，打开用户权限文件夹！"}
		])


func _make_virus_file(psd_x: float, psd_y: float, start_active: bool, on_purge: Callable) -> Dictionary:
	var pos := Vector2((psd_x - 512.0) * S, (psd_y - 512.0) * S)
	var sp := Sprite2D.new()
	sp.texture = load(LV5_DIR + "virus_file.png")
	sp.position = pos
	sp.visible = start_active
	stage.add_child(sp)

	var btn := InteractiveMechanism.new()
	btn.position = pos
	btn.one_shot = true
	btn.enabled = start_active
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = Vector2(86, 94)
	sh.shape = rc
	btn.add_child(sh)
	btn.interacted.connect(func(_p: Node) -> void:
		sp.visible = false
		AudioManager.play_sfx("pickup")
		GameState.request_glitch(0.45, 0.22)
		on_purge.call()
	)
	stage.add_child(btn)
	return {
		"btn": btn,
		"reveal": func() -> void:
			sp.visible = true
			btn.enabled = true
	}


# ==============================================================================
# C2: USER ACCOUNTS CONTROL PANEL (Push Golden Key to Unlock 2 Users + Switch)
# ==============================================================================
func _build_c2(show_intro: bool) -> void:
	var bg := Sprite2D.new()
	bg.texture = load(LV5_DIR + "user_accounts_bg.png")
	bg.scale = Vector2(S, S)
	stage.add_child(bg)

	# Green fixed WinXP structural platforms
	for g in [
		[190, 210, 245, 720],  # left divider
		[395, 360, 740, 412],  # upper-mid shelf
		[395, 360, 448, 720],  # center-left vertical
		[570, 210, 740, 260],  # top-right shelf
	]:
		_add_styled_platform(stage, g[0], g[1], g[2], g[3], Color(0.16, 0.72, 0.35), Color(0.92, 0.96, 1.0, 0.94), true)

	# Yellow path (unlocked by User #1)
	var yellow_path := [
		_add_styled_platform(stage, 245, 720, 560, 772, Color(0.96, 0.78, 0.14), Color(1.0, 0.98, 0.88, 0.94), false),
		_add_styled_platform(stage, 720, 480, 774, 720, Color(0.96, 0.78, 0.14), Color(1.0, 0.98, 0.88, 0.94), false),
	]
	# Orange path + Close button (unlocked by Blue Switch after User #2)
	var orange_path := [
		_add_styled_platform(stage, 490, 845, 720, 895, Color(1.0, 0.52, 0.14), Color(1.0, 0.94, 0.86, 0.94), false),
		_add_styled_platform(stage, 780, 620, 960, 672, Color(1.0, 0.52, 0.14), Color(1.0, 0.94, 0.86, 0.94), false),
	]

	# Movable Golden Admin Key (hold E to push/pull + gravity falls on rotation!)
	var key_obj := MovableObject.new()
	key_obj.object_id = "admin_key"
	key_obj.position = Vector2((360.0 - 512.0) * S, (900.0 - 512.0) * S)
	key_obj.setup_visual(load(LV5_DIR + "key_gold.png"), Vector2(0.92, 0.92), Vector2(64, 38))
	stage.add_child(key_obj)

	# Close Button (red WinXP Close box at bottom-right -> END!)
	var close_pos := Vector2((880.0 - 512.0) * S, (890.0 - 512.0) * S)
	var close_panel := PanelContainer.new()
	close_panel.position = close_pos - Vector2(56, 28)
	close_panel.size = Vector2(112, 56)
	close_panel.visible = false
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.86, 0.18, 0.16, 0.96)
	csb.border_width_left = 3
	csb.border_width_top = 3
	csb.border_width_right = 3
	csb.border_width_bottom = 3
	csb.border_color = Color.WHITE
	close_panel.add_theme_stylebox_override("panel", csb)
	var clbl := Label.new()
	clbl.text = "Close [X]"
	clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clbl.add_theme_color_override("font_color", Color.WHITE)
	clbl.add_theme_font_size_override("font_size", 18)
	close_panel.add_child(clbl)
	stage.add_child(close_panel)

	var close_btn := InteractiveMechanism.new()
	close_btn.position = close_pos
	close_btn.enabled = false
	var cbsh := CollisionShape2D.new()
	var cbrc := RectangleShape2D.new()
	cbrc.size = Vector2(124, 72)
	cbsh.shape = cbrc
	close_btn.add_child(cbsh)
	close_btn.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.75, 0.35)
		GameState.push_log("已关闭用户控制面板！正在返回已恢复的系统桌面……")
		_load_sub_room("end", true)
	)
	stage.add_child(close_btn)

	# Blue Admin Switch (center-middle, unlocked after BOTH users are unlocked!)
	var sw_pos := Vector2((505.0 - 512.0) * S, (545.0 - 512.0) * S)
	var sw_panel := PanelContainer.new()
	sw_panel.position = sw_pos - Vector2(30, 30)
	sw_panel.size = Vector2(60, 60)
	var swsb := StyleBoxFlat.new()
	swsb.bg_color = Color(0.18, 0.56, 0.98, 0.95)
	swsb.border_width_left = 3
	swsb.border_width_top = 3
	swsb.border_width_right = 3
	swsb.border_width_bottom = 3
	swsb.border_color = Color.WHITE
	sw_panel.add_theme_stylebox_override("panel", swsb)
	sw_panel.modulate = Color(0.45, 0.45, 0.55, 0.6)
	var swlbl := Label.new()
	swlbl.text = "⚡"
	swlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	swlbl.add_theme_color_override("font_color", Color.WHITE)
	sw_panel.add_child(swlbl)
	stage.add_child(sw_panel)

	var sw_btn := InteractiveMechanism.new()
	sw_btn.position = sw_pos
	sw_btn.one_shot = true
	sw_btn.enabled = false
	var swsh := CollisionShape2D.new()
	var swrc := RectangleShape2D.new()
	swrc.size = Vector2(82, 82)
	swsh.shape = swrc
	sw_btn.add_child(swsh)
	sw_btn.interacted.connect(func(_p: Node) -> void:
		sw_panel.modulate = Color(0.4, 1.0, 0.6, 0.85)
		_reveal_group(orange_path)
		close_panel.visible = true
		close_btn.enabled = true
		AudioManager.play_sfx("pickup")
		GameState.request_glitch(0.55, 0.25)
		GameState.push_log("管理员开关已激活！右下角【Close】按钮已出现！")
		GameState.set_objective("前往右下角点击【Close】关闭控制面板，回到恢复后的系统桌面")
	)
	stage.add_child(sw_btn)

	# 2 Locked Users (unlocked by pushing Golden Key into them)
	var unlocked_users := {"count": 0}
	_make_locked_user(315, 650, func() -> void:
		unlocked_users["count"] += 1
		_reveal_group(yellow_path)
		GameState.push_log("已用钥匙解锁【管理员账户 #1】！黄色道路已浮现！")
		if unlocked_users["count"] >= 2:
			sw_btn.enabled = true
			sw_panel.modulate = Color(1.15, 1.25, 1.35, 1.0)
	)
	_make_locked_user(835, 290, func() -> void:
		unlocked_users["count"] += 1
		GameState.push_log("已用钥匙解锁【访客账户 #2】！中央蓝色开关已解锁！")
		if unlocked_users["count"] >= 2:
			sw_btn.enabled = true
			sw_panel.modulate = Color(1.15, 1.25, 1.35, 1.0)
			GameState.set_objective("按 [E] 触发中央【蓝色开关】显现 Close 按钮")
	)

	_spawn_player_at(130, 895)
	GameState.set_objective("权限恢复：按住 [E] 推拉【金钥匙】并旋转空间，依次解锁 2 个被锁用户账户")
	if show_intro:
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		shell.show_dialogue([
			{"speaker": "system", "text": "[权限控制中心 - User Accounts]\n检测到两个用户账户仍处于锁定状态。"},
			{"speaker": "panda", "text": "把底部的【金钥匙】推过去解锁两个账户，再按下蓝色开关关闭这个窗口就能回到桌面了！"}
		])


func _make_locked_user(psd_x: float, psd_y: float, on_unlock: Callable) -> void:
	var pos := Vector2((psd_x - 512.0) * S, (psd_y - 512.0) * S)
	var sp := Sprite2D.new()
	sp.texture = load(LV5_DIR + "user_locked.png")
	sp.position = pos
	stage.add_child(sp)

	var area := Area2D.new()
	area.position = pos
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = Vector2(94, 94)
	sh.shape = rc
	area.add_child(sh)
	var done := false
	area.body_entered.connect(func(b: Node2D) -> void:
		if not done and b is MovableObject and (b as MovableObject).object_id == "admin_key":
			done = true
			sp.texture = load(LV5_DIR + "user_unlocked.png")
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.45, 0.22)
			on_unlock.call()
	)
	stage.add_child(area)


# ==============================================================================
# END: RESTORED DESKTOP + SYSTEM VERIFICATION FINALE
# ==============================================================================
func _build_end() -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/ui/menu_1x1_clean.png")
	bg.scale = Vector2(S, S)
	stage.add_child(bg)

	# Authentic GDD Page 6 "SYSTEM VERIFICATION" Y2K Terminal Panel
	var card := PanelContainer.new()
	card.position = Vector2(-340, -250)
	card.size = Vector2(680, 410)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.99, 0.97, 0.95)
	sb.border_width_left = 5
	sb.border_width_top = 5
	sb.border_width_right = 5
	sb.border_width_bottom = 5
	sb.border_color = Color(0.16, 0.82, 0.36, 1.0)
	sb.shadow_color = Color(0.0, 0.35, 0.15, 0.35)
	sb.shadow_size = 12
	card.add_theme_stylebox_override("panel", sb)

	var root_v := VBoxContainer.new()
	card.add_child(root_v)

	var title_bar := PanelContainer.new()
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.14, 0.78, 0.34, 1.0)
	tb_sb.content_margin_left = 14
	tb_sb.content_margin_top = 8
	tb_sb.content_margin_bottom = 8
	title_bar.add_theme_stylebox_override("panel", tb_sb)
	var tb_lbl := Label.new()
	tb_lbl.text = "SYSTEM VERIFICATION // 熊猫卫士身份验证"
	tb_lbl.add_theme_color_override("font_color", Color.WHITE)
	tb_lbl.add_theme_font_size_override("font_size", 22)
	title_bar.add_child(tb_lbl)
	root_v.add_child(title_bar)

	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 24)
	root_v.add_child(body_h)

	var left_banner := Label.new()
	left_banner.text = "熊\n猫\n卫\n士"
	left_banner.custom_minimum_size = Vector2(120, 0)
	left_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left_banner.add_theme_font_size_override("font_size", 46)
	left_banner.add_theme_color_override("font_color", Color(0.1, 0.65, 0.28))
	body_h.add_child(left_banner)

	var checklist := Label.new()
	checklist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	checklist.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	checklist.text = "● 感染文件 .......... [ 已清理 ]\n● 病毒核心 .......... [ 已破坏 ]\n● 管理员权限 ........ [ 已恢复 ]\n\nSYSTEM RESTORED\nWELCOME BACK, PANDA GUARDIAN"
	checklist.add_theme_font_size_override("font_size", 24)
	checklist.add_theme_color_override("font_color", Color(0.08, 0.38, 0.18))
	body_h.add_child(checklist)
	stage.add_child(card)

	# Bottom glowing green VERIFY button
	var ver_pos := Vector2(0, 355)
	var ver_panel := PanelContainer.new()
	ver_panel.position = ver_pos - Vector2(110, 34)
	ver_panel.size = Vector2(220, 68)
	var vsb := StyleBoxFlat.new()
	vsb.bg_color = Color(0.16, 0.88, 0.38, 0.98)
	vsb.border_width_left = 4
	vsb.border_width_top = 4
	vsb.border_width_right = 4
	vsb.border_width_bottom = 4
	vsb.border_color = Color.WHITE
	ver_panel.add_theme_stylebox_override("panel", vsb)
	var vlbl := Label.new()
	vlbl.text = "VERIFY / 身份认证"
	vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vlbl.add_theme_font_size_override("font_size", 22)
	vlbl.add_theme_color_override("font_color", Color.WHITE)
	ver_panel.add_child(vlbl)
	stage.add_child(ver_panel)

	var ver_btn := InteractiveMechanism.new()
	ver_btn.position = ver_pos
	ver_btn.one_shot = true
	var vsh := CollisionShape2D.new()
	var vrc := RectangleShape2D.new()
	vrc.size = Vector2(240, 96)
	vsh.shape = vrc
	ver_btn.add_child(vsh)
	ver_btn.interacted.connect(_on_verify_completed)
	stage.add_child(ver_btn)

	_spawn_player_at(160, 895)
	GameState.set_objective("最终一步：走到中央绿色【VERIFY】按钮处，按 [E] 完成身份认证！")
	GameState.push_log("已回到恢复正常的系统桌面！按下 VERIFY 完成身份验证。")


func _on_verify_completed(_p: Node) -> void:
	AudioManager.play_sfx("clear")
	player.set_physics_frozen(true)
	GameState.request_glitch(0.6, 0.3)

	# Celebratory green & gold pixel burst!
	var p := CPUParticles2D.new()
	p.position = Vector2(0, 220)
	p.amount = 64
	p.lifetime = 1.6
	p.explosiveness = 0.85
	p.spread = 180.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 360.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	p.color = Color(0.28, 1.0, 0.56, 1.0)
	stage.add_child(p)
	p.emitting = true

	shell.dialogue_finished.connect(_show_victory_credits, CONNECT_ONE_SHOT)
	shell.show_dialogue([
		{"speaker": "system", "text": "[身份验证通过 // VERIFIED]\n签名库已更新至最新版本。老牌杀毒程序“熊猫卫士”正式恢复系统最高守护权限！"},
		{"speaker": "panda", "text": "终于洗清冤屈、把真正的病毒彻底清理干净了！\n谢谢你一路陪我旋转世界、修回日志——系统现在很安全！"}
	])


func _show_victory_credits() -> void:
	_victory_layer = CanvasLayer.new()
	_victory_layer.layer = 90
	add_child(_victory_layer)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.08, 0.06, 0.78)
	_victory_layer.add_child(dim)

	var theme := Y2KTheme.build_theme()
	var w := Y2KTheme.make_retro_window("SYSTEM RESTORED // 感谢游玩！", Vector2(560, 240), Vector2(800, 560), theme)
	_victory_layer.add_child(w["window"])
	var box: VBoxContainer = w["content"]

	var banner := Label.new()
	banner.text = "《熊猫卫士：逆转协议》\n— 全关卡正式通关 —"
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 32)
	banner.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	box.add_child(banner)

	var body := Label.new()
	body.text = "✔ Lv.1 底层电路板 — 已突破\n✔ Lv.2 混乱电脑桌面 — 已恢复\n✔ Lv.3 文件夹表里世界 — 日志已修复\n✔ Lv.4 熊猫窗口病毒劫持 — 核心已净化\n✔ Lv.5 系统隔离区与权限中心 — 身份已认证\n\n策划 - hao  |  美术 - 木桃\n主程 - Silas Su  |  副程 - 祁连\n\n感谢你的游玩！"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 21)
	box.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	box.add_child(btn_row)

	var btn_menu := Button.new()
	btn_menu.text = "返回主菜单"
	btn_menu.custom_minimum_size = Vector2(220, 54)
	btn_menu.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	btn_row.add_child(btn_menu)

	var btn_replay := Button.new()
	btn_replay.text = "重玩第五关"
	btn_replay.custom_minimum_size = Vector2(220, 54)
	btn_replay.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().reload_current_scene()
	)
	btn_row.add_child(btn_replay)
