extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375

var stage: RotationStage
var shell: StageShell
var player: Player
var current_room: String = "out"  # "out", "in1", "in2"
var _portal_sync_pos: Vector2 = Vector2.ZERO
var _has_portal_sync: bool = false
var _out_oneway_steps: Array[Dictionary] = []  # {body, cs, size, shown} for rotation-aware jump-through!

# Popup overlay for IN2 Red Log climax (file_reading -> virus_confirmed)
var _popup_layer: CanvasLayer
var _popup_img: TextureRect
var _popup_waiting_confirm: bool = false
var _on_popup_confirmed: Callable


func _ready() -> void:
	GameState.current_level = 3
	GameState.reset_level_flags()
	AudioManager.play_bgm("lv1_3")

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
	var start_room := GameState.pending_sub_room if GameState.pending_sub_room in ["out", "in1", "in2"] else "out"
	GameState.pending_sub_room = ""
	_load_sub_room(start_room, true)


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


func _physics_process(_delta: float) -> void:
	if current_room != "out" or _out_oneway_steps.is_empty():
		return
	if not is_instance_valid(player) or not is_instance_valid(stage) or stage.is_rotating:
		return
	var p_pos := player.global_position
	var p_rect := Rect2(p_pos - Vector2(22.0, 27.0), Vector2(44.0, 54.0))
	var rot_odd := (stage.rotation_steps % 2) != 0
	for entry in _out_oneway_steps:
		if not entry["shown"]:
			continue
		var body: StaticBody2D = entry["body"]
		var cs: CollisionShape2D = entry["cs"]
		if not is_instance_valid(body) or not is_instance_valid(cs):
			continue
		var base_sz: Vector2 = entry["size"]
		var world_sz := Vector2(base_sz.y, base_sz.x) if rot_odd else base_sz
		var b_rect := Rect2(body.global_position - world_sz * 0.5, world_sz)
		var is_horizontal := world_sz.x > world_sz.y
		# Pass through ONLY when horizontal and jumping upward from below; vertical blocks stay solid walls!
		var player_above := (p_pos.y + 27.0) <= (b_rect.position.y + 12.0)
		if player_above:
			cs.disabled = false
			# Strictly reveal next step ONLY after player genuinely lands on top of this block!
			if player.is_on_floor() and absf((p_pos.y + 27.0) - b_rect.position.y) <= 10.0:
				if p_pos.x >= b_rect.position.x - 14.0 and p_pos.x <= b_rect.end.x + 14.0:
					var cb: Callable = entry.get("on_landed", Callable())
					if cb.is_valid():
						cb.call()
		elif not is_horizontal:
			cs.disabled = false
		elif player.velocity.y < -15.0 or p_rect.intersects(b_rect):
			cs.disabled = true
		else:
			cs.disabled = false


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
		_portal_sync_pos = player.position
		_has_portal_sync = true
		GameState.request_glitch(0.55, 0.25)
		GameState.push_log("进入【里世界 1 (IN1)】（同步坐标）")
		_load_sub_room("in1", true)
	)
	stage.add_child(f1)

	# Progressive Yellow Hidden Platforms matching GDD Lv.3 OUT exact 9 vertical/horizontal blocks!
	# 54x140 size + rotation-aware jump-through + bright pulse on newest target + golden guide beam!
	_out_oneway_steps.clear()
	var step_rects := [
		[880, 687, 920, 823],  # #1 右下竖条（齿轮正上方）
		[802, 512, 842, 648],  # #2 右中竖条
		[717, 337, 757, 473],  # #3 右上竖条
		[617, 107, 657, 243],  # #4 顶部偏右竖条
		[512, 357, 552, 493],  # #5 中央偏右竖条
		[324, 147, 460, 187],  # #6 顶部偏左横条（在270°视角下往左移45px）
		[179, 282, 315, 322],  # #7 左上横条（在270°视角下往左移45px）
		[130, 397, 170, 533],  # #8 左中竖条（在270°视角下微调回右30px）
		[274, 547, 314, 683],  # #9 左中下竖条（右侧紧贴第二个文件夹）
	]
	var step_nodes: Array[Dictionary] = []

	# Folder 2 (right next to #9's right side, matching GDD Lv.3 OUT!)
	var f2_rect := _psd_rect_to_stage(330, 578, 418, 668)
	var f2_root := Node2D.new()
	f2_root.visible = false
	stage.add_child(f2_root)
	var f2_sp := Sprite2D.new()
	f2_sp.texture = load("res://assets/levels/lv3_out/folder_icon.png")
	f2_sp.position = f2_rect.get_center()
	var f2_sc := f2_rect.size.x / maxf(f2_sp.texture.get_width(), 1.0)
	f2_sp.scale = Vector2(f2_sc, f2_sc)
	f2_sp.rotation = PI * 0.5
	f2_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	f2_root.add_child(f2_sp)
	var f2 := InteractiveMechanism.new()
	f2.position = f2_rect.get_center()
	f2.enabled = false
	var f2s := CollisionShape2D.new()
	var f2r := RectangleShape2D.new()
	f2r.size = f2_rect.size + Vector2(24, 24)
	f2s.shape = f2r
	f2.add_child(f2s)
	f2.interacted.connect(func(_p: Node) -> void:
		GameState.request_glitch(0.6, 0.28)
		GameState.push_log("进入【里世界 2 (IN2)】")
		_load_sub_room("in2", true)
	)
	f2_root.add_child(f2)

	var reveal_step := func(idx: int) -> void:
		if idx < 0 or idx >= step_nodes.size():
			return
		var entry: Dictionary = step_nodes[idx]
		if entry["shown"]:
			return
		entry["shown"] = true

		var root_n: Node2D = entry["root"]
		var cs: CollisionShape2D = entry["cs"]
		var panel: Panel = entry["panel"]
		root_n.visible = true
		cs.set_deferred("disabled", false)
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2(0.75, 0.75)
		panel.modulate.a = 0.0
		var tw := panel.create_tween().set_parallel(true)
		tw.tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(panel, "modulate:a", 1.0, 0.14)

		AudioManager.play_sfx("pickup", 0.08 + idx * 0.03)
		if idx == step_nodes.size() - 1:
			f2_root.visible = true
			f2.enabled = true
			GameState.request_glitch(0.45, 0.2)
			GameState.push_log("所有隐藏平台已出现！【第二个文件夹】已解锁！")
			GameState.set_objective("靠近【第二个文件夹】，按 [E] 进入里世界 2")
		else:
			GameState.push_log("新的隐藏平台已出现！")

	for idx in range(step_rects.size()):
		var sb_arr: Array = step_rects[idx]
		var r := _psd_rect_to_stage(sb_arr[0], sb_arr[1], sb_arr[2], sb_arr[3])
		var root_n := Node2D.new()
		root_n.visible = false
		stage.add_child(root_n)

		var pad := 5.0
		var panel := Panel.new()
		panel.position = r.position - Vector2(pad, pad)
		panel.size = r.size + Vector2(pad * 2.0, pad * 2.0)
		var outer_st := StyleBoxFlat.new()
		outer_st.bg_color = Color(0.0, 1.0, 0.0, 1.0)
		panel.add_theme_stylebox_override("panel", outer_st)

		var inner_panel := Panel.new()
		inner_panel.position = Vector2(pad, pad)
		inner_panel.size = r.size
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.85, 0.54, 0.05, 1.0)
		st.border_width_left = 3
		st.border_width_top = 3
		st.border_width_right = 3
		st.border_width_bottom = 3
		st.border_color = Color(0.08, 0.09, 0.11, 1.0)
		inner_panel.add_theme_stylebox_override("panel", st)
		panel.add_child(inner_panel)
		root_n.add_child(panel)

		var body := _add_collider(root_n, r.get_center(), r.size)
		var cs := body.get_child(0) as CollisionShape2D
		cs.disabled = true

		var my_idx := idx
		var entry := {
			"root": root_n,
			"body": body,
			"cs": cs,
			"panel": panel,
			"center": r.get_center(),
			"size": r.size,
			"shown": false,
			"on_landed": func() -> void:
				if my_idx + 1 < step_nodes.size():
					reveal_step.call(my_idx + 1)
		}
		step_nodes.append(entry)
		_out_oneway_steps.append(entry)

	if GameState.has_flag("lv3_hidden_shown"):
		reveal_step.call(0)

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
				GameState.request_glitch(0.65, 0.3)
				reveal_step.call(0)
				gear_sp.modulate = Color(0.6, 0.6, 0.6, 0.7)
				GameState.push_log("已开启「显示隐藏的文件和文件夹」！第 1 块黄色隐藏平台已浮现，每踩一块会点亮下一块！")
				GameState.set_objective("依次踩上黄色隐藏平台（踩一个出现下一个），抵达【第二个文件夹】按 [E] 进入里世界 2")
			, CONNECT_ONE_SHOT)
			shell.show_dialogue([
				{"speaker": "system", "text": "[文件夹选项]\n☑ 显示隐藏的文件、文件夹和驱动器\n\n点击 [OK] 立即应用更改。"}
			])
		)
		stage.add_child(gear)

	# Hazard tape foreground
	_add_full_sprite(stage, dir + "layer_08.png")

	if _has_portal_sync:
		_has_portal_sync = false
		player = Player.new()
		player.position = _portal_sync_pos
		var pcol := CollisionShape2D.new()
		var prect := RectangleShape2D.new()
		prect.size = Vector2(44, 54)
		pcol.shape = prect
		player.add_child(pcol)
		stage.add_child(player)
	else:
		_spawn_player_at(140, 900)

	if show_intro and not GameState.has_flag("lv3_out_intro_seen"):
		GameState.set_flag("lv3_out_intro_seen", true)
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		GameState.set_objective("跳上中间 start 平台，按 [E] 与【第一个文件夹】交互进入里世界 1")
		shell.show_dialogue([
			{"speaker": "panda", "text": "第一步很顺利嘛！"},
			{"speaker": "panda", "text": "这里…偶能搜索到"},
			{"speaker": "panda", "text": "偶们先进入那个文件"}
		])
	elif GameState.has_flag("lv3_log_repaired") and not GameState.has_flag("lv3_hidden_shown"):
		GameState.set_objective("前往表世界右下角新出现的【黄色选项齿轮】，按 [E] 显示隐藏文件夹")
		GameState.push_log("日志已修复！表世界右下角出现了【选项齿轮】。")
		if not GameState.has_flag("lv3_gear_dlg_seen"):
			GameState.set_flag("lv3_gear_dlg_seen", true)
			player.set_physics_frozen(true)
			stage.allow_player_rotation = false
			shell.show_dialogue([
				{"speaker": "panda", "text": "没路了…那里什么时候多了一个齿轮？"}
			])


# ==============================================================================
# ROOM 2: IN1 (里世界 1 — 1:1 严格对照新版 GDD 高清图重做!)
# ==============================================================================
func _build_room_in1(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv3_in1/"
	_add_full_sprite(stage, dir + "layer_01.png")

	# Helper to build authentic pixel-art 9-slice platforms from lv3_in1/platform_9slice.png!
	var plat_tex: Texture2D = load(dir + "platform_9slice.png")
	var add_in1_block := func(x1: float, y1: float, x2: float, y2: float) -> void:
		var r := _psd_rect_to_stage(x1, y1, x2, y2)
		var np := NinePatchRect.new()
		np.texture = plat_tex
		np.position = r.position
		np.size = r.size
		np.patch_margin_left = 10
		np.patch_margin_top = 10
		np.patch_margin_right = 10
		np.patch_margin_bottom = 10
		np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		stage.add_child(np)
		_add_collider(stage, r.get_center(), r.size)

	# 1. Exact static platform layout from Lv.3 IN1 diagram:
	add_in1_block.call(492, 680, 624, 738)  # Center Start / Back platform
	add_in1_block.call(660, 595, 792, 653)  # Right-lower step
	add_in1_block.call(828, 510, 960, 568)  # Far-right PNG platform (flush against right wall)
	add_in1_block.call(600, 326, 732, 384)  # Upper-right platform right beneath dashed line
	add_in1_block.call(318, 418, 588, 474)  # Center-left Inverted-L horizontal bar
	add_in1_block.call(318, 474, 378, 598)  # Center-left Inverted-L vertical leg
	add_in1_block.call(64, 418, 122, 550)   # Left vertical pillar #1 (against left wall)
	add_in1_block.call(154, 578, 212, 710)  # Left vertical pillar #2
	add_in1_block.call(260, 696, 318, 828)  # Left vertical pillar #3

	# 2. Sliding Preview Pane group (retracted above top edge; slides down smoothly on PNG touch/E!)
	var preview_group := Node2D.new()
	preview_group.position = Vector2(0, -340.0)
	preview_group.visible = false
	stage.add_child(preview_group)

	# Real pixel-art Preview box sprite (cropped from layer_03.png, strict 1:1 aspect ratio, no grey veil!)
	var prev_rect := _psd_rect_to_stage(408, 114, 600, 296)
	var prev_sp := Sprite2D.new()
	prev_sp.texture = load(dir + "preview_box.png")
	prev_sp.position = prev_rect.get_center()
	var prev_sc := minf(prev_rect.size.x / maxf(prev_sp.texture.get_width(), 1.0), prev_rect.size.y / maxf(prev_sp.texture.get_height(), 1.0))
	prev_sp.scale = Vector2(prev_sc, prev_sc)
	prev_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_group.add_child(prev_sp)

	# Authentic Windows Preview Pane Splitter Bar (14px tall high-contrast cyan rail + black border + grip dots!)
	var dash_rect := _psd_rect_to_stage(64, 311, 960, 326)
	var splitter := Panel.new()
	splitter.position = dash_rect.position
	splitter.size = dash_rect.size
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.08, 0.66, 0.92, 1.0)
	ssb.border_width_left = 3
	ssb.border_width_top = 3
	ssb.border_width_right = 3
	ssb.border_width_bottom = 3
	ssb.border_color = Color(0.06, 0.08, 0.12, 1.0)
	splitter.add_theme_stylebox_override("panel", ssb)
	var hi := ColorRect.new()
	hi.position = Vector2(3, 3)
	hi.size = Vector2(dash_rect.size.x - 6.0, 2.0)
	hi.color = Color(0.72, 0.95, 1.0, 0.9)
	splitter.add_child(hi)
	# Center Windows splitter grip dots (5 crisp dots!)
	for gi in range(-2, 3):
		var dot := ColorRect.new()
		dot.position = Vector2(dash_rect.size.x * 0.5 + float(gi) * 14.0 - 2.0, dash_rect.size.y * 0.5 - 2.0)
		dot.size = Vector2(4, 4)
		dot.color = Color(0.96, 0.99, 1.0, 1.0)
		splitter.add_child(dot)
	preview_group.add_child(splitter)

	# Real pixel-art Red LOG icon (cropped from layer_06.png!) tucked beneath dashed line & above Inverted-L
	var log_rect := _psd_rect_to_stage(428, 328, 504, 416)
	var log_sp := Sprite2D.new()
	log_sp.texture = load(dir + "log_icon.png")
	log_sp.position = log_rect.get_center()
	var log_sc := minf(log_rect.size.x / maxf(log_sp.texture.get_width(), 1.0), log_rect.size.y / maxf(log_sp.texture.get_height(), 1.0))
	log_sp.scale = Vector2(log_sc, log_sc)
	log_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_group.add_child(log_sp)

	var prev_body := _add_collider(stage, prev_rect.get_center(), prev_rect.size)
	var prev_cs := prev_body.get_child(0) as CollisionShape2D
	prev_cs.disabled = true

	var dash_body := _add_collider(stage, dash_rect.get_center(), dash_rect.size)
	var dash_cs := dash_body.get_child(0) as CollisionShape2D
	dash_cs.disabled = true

	# 3. Real pixel-art PNG icon on the far-right platform (touch OR press E to trigger Preview Pane!)
	var png_rect := _psd_rect_to_stage(854, 424, 932, 512)
	var png_sp := Sprite2D.new()
	png_sp.texture = load(dir + "png_normal.png")
	png_sp.position = png_rect.get_center()
	var png_sc := minf(png_rect.size.x / maxf(png_sp.texture.get_width(), 1.0), png_rect.size.y / maxf(png_sp.texture.get_height(), 1.0))
	png_sp.scale = Vector2(png_sc, png_sc)
	png_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stage.add_child(png_sp)

	var log_btn := InteractiveMechanism.new()
	var png_state := {"selected": false}
	var trigger_preview := func() -> void:
		if png_state["selected"]:
			return
		png_state["selected"] = true
		png_sp.texture = load(dir + "png_selected.png")
		# Freeze player & rotation immediately during slide-in so player can NEVER enter or get trapped inside Preview!
		player.set_physics_frozen(true)
		stage.allow_player_rotation = false
		preview_group.visible = true
		AudioManager.play_sfx("pickup")
		GameState.request_glitch(0.35, 0.18)
		var stw := preview_group.create_tween()
		stw.tween_property(preview_group, "position", Vector2.ZERO, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stw.finished.connect(func() -> void:
			# Safety guard: ensure player is strictly outside (below) the Preview splitter bar before enabling colliders!
			var safe_y := dash_rect.end.y + 34.0
			if player.position.y < safe_y:
				player.position.y = safe_y
			prev_cs.set_deferred("disabled", false)
			dash_cs.set_deferred("disabled", false)
			log_btn.enabled = true
			GameState.push_log("【Preview】预览栏与虚线平台已丝滑展开！请绕路前往虚线下方的红色【LOG】按 [E] 修复！")
			GameState.set_objective("借助展开的虚线预览栏与左侧柱子绕到【LOG】处按 [E] 修复，再原路返回回退")
			shell.show_dialogue([
				{"speaker": "panda", "text": "嗯！接下来是log"}
			])
		)

	var png_area := InteractiveMechanism.new()
	png_area.position = png_rect.get_center()
	png_area.one_shot = true
	var pss := CollisionShape2D.new()
	var psr := RectangleShape2D.new()
	psr.size = png_rect.size + Vector2(24, 24)
	pss.shape = psr
	png_area.add_child(pss)
	png_area.interacted.connect(func(_p: Node) -> void:
		trigger_preview.call()
	)
	stage.add_child(png_area)

	# 4. Log file interaction (enabled after Preview Pane slides in!)
	log_btn.position = log_rect.get_center()
	log_btn.one_shot = true
	log_btn.enabled = false
	var ls := CollisionShape2D.new()
	var lr := RectangleShape2D.new()
	lr.size = log_rect.size + Vector2(28, 28)
	ls.shape = lr
	log_btn.add_child(ls)
	log_btn.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("ui_click")
		GameState.push_log("正在修复系统日志 (REPAIRING)... 1.2s")
		var tw := log_sp.create_tween()
		tw.tween_property(log_sp, "modulate", Color(1.2, 1.15, 0.45), 1.2)
		tw.finished.connect(func() -> void:
			log_sp.modulate = Color(0.35, 1.35, 0.55, 1.0)
			GameState.set_flag("lv3_log_repaired", true)
			AudioManager.play_sfx("clear")
			GameState.push_log("日志修复完成 (DONE)！请原路返回中央出生平台按 [E] 回退到表世界！")
			GameState.set_objective("原路返回中央出生平台的【← 回退键】，按 [E] 返回表世界")
			player.set_physics_frozen(true)
			stage.allow_player_rotation = false
			shell.show_dialogue([
				{"speaker": "panda", "text": "大功告成！要想办法回外面的文件夹"}
			])
		)
	)
	stage.add_child(log_btn)

	# 5. Real pixel-art Back button (cropped from layer_11.png!) on center Start platform -> return to OUT!
	var back_rect := _psd_rect_to_stage(528, 594, 588, 678)
	var back_sp := Sprite2D.new()
	back_sp.texture = load(dir + "back_btn.png")
	back_sp.position = back_rect.get_center()
	var bsc := minf(back_rect.size.x / maxf(back_sp.texture.get_width(), 1.0), back_rect.size.y / maxf(back_sp.texture.get_height(), 1.0))
	back_sp.scale = Vector2(bsc, bsc)
	back_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stage.add_child(back_sp)

	var back_btn := InteractiveMechanism.new()
	back_btn.position = back_rect.get_center()
	var bs := CollisionShape2D.new()
	var br := RectangleShape2D.new()
	br.size = back_rect.size + Vector2(26, 26)
	bs.shape = br
	back_btn.add_child(bs)
	back_btn.interacted.connect(func(_p: Node) -> void:
		_portal_sync_pos = player.position
		_has_portal_sync = true
		GameState.request_glitch(0.55, 0.25)
		GameState.push_log("返回【表世界 (OUT)】（同步坐标）")
		_load_sub_room("out", false)
	)
	stage.add_child(back_btn)

	if _has_portal_sync:
		_has_portal_sync = false
		player = Player.new()
		player.position = _portal_sync_pos
		var pcol := CollisionShape2D.new()
		var prect := RectangleShape2D.new()
		prect.size = Vector2(44, 54)
		pcol.shape = prect
		player.add_child(pcol)
		stage.add_child(player)
	else:
		_spawn_player_at(558, 640)
	if show_intro:
		GameState.set_objective("先向右跳上最右侧平台靠近【PNG】按 [E] 弹出预览栏，再绕路修复红色【LOG】并原路返回")
		if not GameState.has_flag("lv3_in1_intro_seen"):
			GameState.set_flag("lv3_in1_intro_seen", true)
			player.set_physics_frozen(true)
			stage.allow_player_rotation = false
			shell.show_dialogue([
				{"speaker": "panda", "text": "偶们先看看PNG吧！"}
			])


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
		if not GameState.has_flag("lv3_in2_intro_seen"):
			GameState.set_flag("lv3_in2_intro_seen", true)
			player.set_physics_frozen(true)
			stage.allow_player_rotation = false
			shell.show_dialogue([
				{"speaker": "panda", "text": "居然误打误撞找到了…"},
				{"speaker": "panda", "text": "PNG在那里！让偶们删除它"}
			])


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
