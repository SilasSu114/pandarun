class_name StageShell
extends CanvasLayer

signal dialogue_finished
signal restart_requested

var _theme: Theme
var _log_label: RichTextLabel
var _objective_label: Label
var _angle_label: Label
var _space_key_label: Label
var _space_help_label: Label
var _interact_help_label: Label
var _status_badge: Label
var _crt_rect: ColorRect
var _dialogue_root: Control
var _dialogue_bg: TextureRect
var _dialogue_text: Label
var _dialogue_hint: Label
var _dialogue_queue: Array[Dictionary] = []
var _typing_tween: Tween
var _current_full_text: String = ""
var _is_typing: bool = false
var _pause_root: Control
var _manual_paused: bool = false
var _dialogue_paused: bool = false
var _last_stage_sig: String = ""

const SUB_ROOM_LABELS := {
	"lv1_circuit": "底层电路板",
	"lv2_desktop": "混乱电脑桌面",
	"lv3_out": "表世界 (OUT)",
	"lv3_in1": "里世界 1 (IN1)",
	"lv3_in2": "里世界 2 (IN2)",
	"lv4_c1": "挑战 1 (C1)",
	"lv4_c2": "挑战 2 (C2)",
	"lv4_c3": "挑战 3 (C3)",
	"lv4_c4": "挑战 4 (C4)",
	"lv4_final": "最终核心战 (FINAL)",
	"lv5_c1": "隔离区 (C1)",
	"lv5_c2": "权限中心 (C2)",
	"lv5_c3": "内存总线 (C3)",
	"lv5_c4": "防火墙逃生 (C4)",
	"lv5_end": "系统恢复 (END)",
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = Y2KTheme.build_theme()
	_build_backdrop()
	_build_hud()
	_build_dialogue_box()
	_build_pause_menu()
	_build_crt_overlay()
	_refresh_stage_badge()
	GameState.status_log_updated.connect(_on_log)
	GameState.objective_updated.connect(_on_objective)
	GameState.glitch_pulse_requested.connect(_on_glitch_pulse)


func _exit_tree() -> void:
	if _dialogue_paused or _manual_paused:
		get_tree().paused = false


func _process(_delta: float) -> void:
	var sig := "%d:%s" % [GameState.current_level, GameState.current_sub_room]
	if sig != _last_stage_sig:
		_refresh_stage_badge()


func _refresh_stage_badge() -> void:
	_last_stage_sig = "%d:%s" % [GameState.current_level, GameState.current_sub_room]
	if not _status_badge:
		return
	var sub_name: String = SUB_ROOM_LABELS.get(GameState.current_sub_room, "")
	if sub_name != "":
		_status_badge.text = "● 第 %d 关 · %s" % [GameState.current_level, sub_name]
	else:
		_status_badge.text = "● 第 %d 关 (LV.%02d)" % [GameState.current_level, GameState.current_level]


func _build_backdrop() -> void:
	# Put backdrop behind the stage using a lower-layer CanvasLayer
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)

	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.03, 0.06, 0.14, 1.0)
	bg_layer.add_child(base)

	var code_path := "res://assets/ui/blue_code_bg.png"
	if ResourceLoader.exists(code_path):
		var tex := load(code_path)
		for x_pos in [0.0, 1024.0]:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.position = Vector2(x_pos, 0)
			tr.size = Vector2(1080, 1080)
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.modulate = Color(0.45, 0.58, 0.85, 0.35)
			bg_layer.add_child(tr)

	# Crisp Y2K Monitor Bezel around central 960x960 stage
	var bezel := PanelContainer.new()
	bezel.position = Vector2(468, 48)
	bezel.size = Vector2(984, 984)
	var bstyle := StyleBoxFlat.new()
	bstyle.bg_color = Color(0.04, 0.08, 0.16, 0.95)
	bstyle.border_width_left = 4
	bstyle.border_width_top = 4
	bstyle.border_width_right = 4
	bstyle.border_width_bottom = 4
	bstyle.border_color = Color(0.24, 0.88, 1.0, 0.85)
	bstyle.shadow_color = Color(0.0, 0.65, 1.0, 0.35)
	bstyle.shadow_size = 18
	bezel.add_theme_stylebox_override("panel", bstyle)
	bg_layer.add_child(bezel)


func _build_hud() -> void:
	# Left authentic Windows 98 window: SYSTEM MONITOR
	var left_win := Y2KTheme.make_retro_window(
		"PANDA_GUARD.EXE // 系统监视器",
		Vector2(24, 48),
		Vector2(420, 984),
		_theme
	)
	add_child(left_win["window"])
	var lbox: VBoxContainer = left_win["content"]

	# Dark CRT terminal header card
	var term_card := PanelContainer.new()
	term_card.add_theme_stylebox_override("panel", Y2KTheme.make_bevel_box(Y2KTheme.TERM_BG, true, 3))
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 6)
	term_card.add_child(tbox)

	_status_badge = Label.new()
	_status_badge.text = "● STATUS: ACTIVE (LV.%02d)" % GameState.current_level
	_status_badge.add_theme_color_override("font_color", Y2KTheme.NEON_GREEN)
	_status_badge.add_theme_font_size_override("font_size", 22)
	tbox.add_child(_status_badge)

	_angle_label = Label.new()
	_angle_label.text = "GRAVITY ANGLE: 0°  [CW 90° READY]"
	_angle_label.add_theme_color_override("font_color", Y2KTheme.NEON_CYAN)
	_angle_label.add_theme_font_size_override("font_size", 19)
	tbox.add_child(_angle_label)
	lbox.add_child(term_card)

	# Live Terminal Log (Left sidebar now dedicated cleanly to status + live log)
	var log_hdr := Label.new()
	log_hdr.text = "▸ 系统日志终端 (SYSTEM.LOG)"
	log_hdr.add_theme_font_size_override("font_size", 20)
	log_hdr.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	lbox.add_child(log_hdr)

	var log_panel := PanelContainer.new()
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_panel.add_theme_stylebox_override("panel", Y2KTheme.make_bevel_box(Y2KTheme.TERM_BG, true, 3))
	_log_label = RichTextLabel.new()
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.scroll_following = true
	_log_label.bbcode_enabled = true
	_log_label.add_theme_font_size_override("normal_font_size", 20)
	_log_label.text = "[color=#3dff8f]> BOOT: PANDA_GUARD v1.99\n> WARN: 签名库已过期\n> SYS: 已隔离至电路底层[/color]\n"
	log_panel.add_child(_log_label)
	lbox.add_child(log_panel)

	# Right authentic Windows 98 window: OBJECTIVE (TOP, HIGH-CONTRAST) + CONTROLS
	var right_win := Y2KTheme.make_retro_window(
		"MISSION_PROTOCOL.EXE // 当前目标与操作",
		Vector2(1476, 48),
		Vector2(420, 984),
		_theme
	)
	add_child(right_win["window"])
	var rbox: VBoxContainer = right_win["content"]

	# Prominent high-contrast Objective Card at TOP of Right Sidebar
	var obj_panel := PanelContainer.new()
	var obj_sb := StyleBoxFlat.new()
	obj_sb.bg_color = Color(0.05, 0.08, 0.16, 0.98)
	obj_sb.border_width_left = 4
	obj_sb.border_width_top = 4
	obj_sb.border_width_right = 4
	obj_sb.border_width_bottom = 4
	obj_sb.border_color = Color(1.0, 0.86, 0.18, 1.0)
	obj_sb.shadow_color = Color(1.0, 0.78, 0.1, 0.35)
	obj_sb.shadow_size = 8
	obj_sb.content_margin_left = 14
	obj_sb.content_margin_right = 14
	obj_sb.content_margin_top = 12
	obj_sb.content_margin_bottom = 14
	obj_panel.add_theme_stylebox_override("panel", obj_sb)

	var obox := VBoxContainer.new()
	obox.add_theme_constant_override("separation", 8)
	obj_panel.add_child(obox)

	var obj_hdr := Label.new()
	obj_hdr.text = "★ 当前协议目标 // OBJECTIVE"
	obj_hdr.add_theme_font_size_override("font_size", 20)
	obj_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.22))
	obox.add_child(obj_hdr)

	_objective_label = Label.new()
	_objective_label.text = "初始化中..."
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.add_theme_font_size_override("font_size", 22)
	_objective_label.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	obox.add_child(_objective_label)
	rbox.add_child(obj_panel)

	var ctrl_hdr := Label.new()
	ctrl_hdr.text = "▸ 操作指南 (CONTROLS)"
	ctrl_hdr.add_theme_font_size_override("font_size", 17)
	ctrl_hdr.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	rbox.add_child(ctrl_hdr)

	var keys_panel := PanelContainer.new()
	keys_panel.add_theme_stylebox_override("panel", Y2KTheme.make_bevel_box(Color(0.95, 0.96, 0.98), true, 2))
	var kbox := VBoxContainer.new()
	kbox.add_theme_constant_override("separation", 12)
	keys_panel.add_child(kbox)

	var binds := [
		["[A / D]", "左右移动"],
		["[W]", "跳跃 (支持土狼跳)"],
		["[SPACE]", "顺时针旋转舞台 90°"],
		["[E]", "机关交互 / 抓取推拉"],
		["[R]", "重置当前子房间"],
		["[ESC]", "系统设置 / 暂停"],
	]
	for b in binds:
		var row := HBoxContainer.new()
		var k := Label.new()
		k.text = b[0]
		k.custom_minimum_size = Vector2(120, 0)
		k.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
		k.add_theme_font_size_override("font_size", 18)
		var v := Label.new()
		v.text = b[1]
		v.add_theme_font_size_override("font_size", 18)
		if b[0] == "[SPACE]":
			_space_key_label = k
			_space_help_label = v
		elif b[0] == "[E]":
			_interact_help_label = v
		row.add_child(k)
		row.add_child(v)
		kbox.add_child(row)
	rbox.add_child(keys_panel)

	# Quick action buttons at bottom of right panel
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rbox.add_child(spacer)

	var btn_reset := Button.new()
	btn_reset.text = "重置当前房间 [R]"
	btn_reset.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_request_restart()
	)
	rbox.add_child(btn_reset)

	var btn_menu := Button.new()
	btn_menu.text = "返回主菜单"
	btn_menu.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	rbox.add_child(btn_menu)


func _build_dialogue_box() -> void:
	_dialogue_root = Control.new()
	_dialogue_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialogue_root.visible = false
	add_child(_dialogue_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.02, 0.06, 0.35)
	_dialogue_root.add_child(dim)

	# HD PSD Win98 Dialogue Window (1280x866 source -> crisp 620x419 display)
	_dialogue_bg = TextureRect.new()
	_dialogue_bg.position = Vector2(650, 595)
	_dialogue_bg.size = Vector2(620, 419)
	_dialogue_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dialogue_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_dialogue_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists("res://assets/ui/dialogue_box.png"):
		_dialogue_bg.texture = load("res://assets/ui/dialogue_box.png")
	_dialogue_root.add_child(_dialogue_bg)

	# Text positioned cleanly inside the gray body to the right of the portrait
	_dialogue_text = Label.new()
	_dialogue_text.position = Vector2(838, 686)
	_dialogue_text.size = Vector2(404, 168)
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text.add_theme_font_size_override("font_size", 20)
	_dialogue_text.add_theme_color_override("font_color", Color(0.05, 0.05, 0.08))
	_dialogue_root.add_child(_dialogue_text)

	_dialogue_hint = Label.new()
	_dialogue_hint.position = Vector2(838, 972)
	_dialogue_hint.size = Vector2(404, 28)
	_dialogue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dialogue_hint.text = "点击 [OK] 或按 [E] 继续 ▼"
	_dialogue_hint.add_theme_font_size_override("font_size", 15)
	_dialogue_hint.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	_dialogue_root.add_child(_dialogue_hint)

	# Pixel-exact Win98 hotspot over the HD PSD's OK button (crisp inner dotted focus rect, zero outer border!)
	var ok_hotspot := Button.new()
	ok_hotspot.position = Vector2(890, 886)
	ok_hotspot.size = Vector2(193, 74)
	var ok_norm := StyleBoxEmpty.new()
	var ok_hov := Y2KTheme.make_nine_slice("focus_dots.png", 8.0, 0.0, 0.0, 0.0, 0.0)
	var ok_prs := StyleBoxFlat.new()
	ok_prs.bg_color = Color(0.0, 0.0, 0.0, 0.14)
	ok_hotspot.add_theme_stylebox_override("normal", ok_norm)
	ok_hotspot.add_theme_stylebox_override("hover", ok_hov)
	ok_hotspot.add_theme_stylebox_override("pressed", ok_prs)
	ok_hotspot.add_theme_stylebox_override("focus", ok_hov)
	ok_hotspot.pressed.connect(_on_dialogue_confirm)
	_dialogue_root.add_child(ok_hotspot)


func _build_pause_menu() -> void:
	_pause_root = Control.new()
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	_pause_root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.02, 0.08, 0.6)
	_pause_root.add_child(dim)

	var pwin := Y2KTheme.make_retro_window("SYSTEM PAUSED // 系统暂停", Vector2(700, 270), Vector2(520, 490), _theme, toggle_pause)
	_pause_root.add_child(pwin["window"])
	var vbox: VBoxContainer = pwin["content"]

	var btn_resume := Button.new()
	btn_resume.text = "继续运行 [ESC]"
	btn_resume.pressed.connect(toggle_pause)
	vbox.add_child(btn_resume)

	var disp_row := HBoxContainer.new()
	var disp_lbl := Label.new()
	disp_lbl.text = "显示模式："
	disp_lbl.custom_minimum_size = Vector2(120, 0)
	disp_row.add_child(disp_lbl)

	var disp_opt := OptionButton.new()
	disp_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disp_opt.add_item("全屏模式 (Fullscreen)", 0)
	disp_opt.add_item("窗口化 (1280×720)", 1)
	disp_opt.selected = 0 if SaveManager.fullscreen else 1
	disp_opt.item_selected.connect(func(idx: int) -> void:
		AudioManager.play_sfx("ui_click")
		SaveManager.apply_display_mode(idx == 0)
		SaveManager.save()
	)
	disp_row.add_child(disp_opt)
	vbox.add_child(disp_row)

	var btn_crt := CheckButton.new()
	btn_crt.text = "CRT 扫描线与复古暗角"
	btn_crt.button_pressed = SaveManager.crt_enabled
	btn_crt.toggled.connect(func(on: bool) -> void:
		SaveManager.crt_enabled = on
		SaveManager.save()
		if _crt_rect and _crt_rect.material:
			(_crt_rect.material as ShaderMaterial).set_shader_parameter("enabled", on)
	)
	vbox.add_child(btn_crt)

	var btn_restart := Button.new()
	btn_restart.text = "重置当前子房间 [R]"
	btn_restart.pressed.connect(func() -> void:
		toggle_pause()
		_request_restart()
	)
	vbox.add_child(btn_restart)

	var btn_main := Button.new()
	btn_main.text = "返回主菜单"
	btn_main.pressed.connect(func() -> void:
		toggle_pause()
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	vbox.add_child(btn_main)


func _build_crt_overlay() -> void:
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 100
	add_child(fx_layer)

	_crt_rect = ColorRect.new()
	_crt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_glitch.gdshader")
	mat.set_shader_parameter("enabled", SaveManager.crt_enabled)
	_crt_rect.material = mat
	fx_layer.add_child(_crt_rect)


func is_dialogue_open() -> bool:
	return _dialogue_root != null and _dialogue_root.visible


func show_dialogue(entries: Array) -> void:
	_dialogue_queue.clear()
	for e in entries:
		if typeof(e) == TYPE_STRING:
			_dialogue_queue.append({"speaker": "panda", "text": e})
		elif typeof(e) == TYPE_DICTIONARY:
			_dialogue_queue.append(e)
	if not _dialogue_queue.is_empty():
		_dialogue_paused = true
		get_tree().paused = true
	_advance_dialogue()


func _advance_dialogue() -> void:
	if _dialogue_queue.is_empty():
		AudioManager.stop_typing()
		_dialogue_root.visible = false
		_dialogue_paused = false
		get_tree().paused = _manual_paused
		dialogue_finished.emit()
		return
	var item: Dictionary = _dialogue_queue.pop_front()
	var spk: String = item.get("speaker", "panda")
	var tex_path := "res://assets/ui/system_dialog.png" if spk == "system" else "res://assets/ui/dialogue_box.png"
	if ResourceLoader.exists(tex_path):
		_dialogue_bg.texture = load(tex_path)
	_current_full_text = str(item.get("text", ""))
	_dialogue_root.visible = true
	_dialogue_text.text = _current_full_text
	_dialogue_text.visible_ratio = 0.0
	_is_typing = true
	AudioManager.play_sfx("ui_confirm")
	AudioManager.start_typing()

	if _typing_tween and _typing_tween.is_valid():
		_typing_tween.kill()
	_typing_tween = create_tween()
	_typing_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var dur := clampf(float(_current_full_text.length()) * 0.032, 0.35, 1.8)
	_typing_tween.tween_property(_dialogue_text, "visible_ratio", 1.0, dur)
	_typing_tween.finished.connect(func() -> void:
		_is_typing = false
		AudioManager.stop_typing()
	)


func _on_dialogue_confirm() -> void:
	if not _dialogue_root.visible:
		return
	if _is_typing:
		if _typing_tween and _typing_tween.is_valid():
			_typing_tween.kill()
		_dialogue_text.visible_ratio = 1.0
		_is_typing = false
		AudioManager.stop_typing()
		AudioManager.play_sfx("ui_click")
	else:
		_advance_dialogue()


func set_rotation_angle(steps: int) -> void:
	if _angle_label:
		_angle_label.text = "GRAVITY ANGLE: %d°  [CW 90° READY]" % [steps * 90]


func set_interact_help(txt: String) -> void:
	if _interact_help_label:
		_interact_help_label.text = txt


func set_magnet_mode_hud(status_text: String, shards: int, total_shards: int) -> void:
	if _angle_label:
		_angle_label.text = "磁吸状态：%s  |  碎片：%d/%d" % [status_text, shards, total_shards]
	if _space_key_label:
		_space_key_label.text = "[长按 E]"
	if _space_help_label:
		_space_help_label.text = "吸附磁条 / 蓄力弹射跳跃"
	if _interact_help_label:
		_interact_help_label.text = "机关交互 / 删除文件"


func toggle_pause() -> void:
	_manual_paused = not _manual_paused
	_pause_root.visible = _manual_paused
	get_tree().paused = _manual_paused or _dialogue_paused
	AudioManager.play_sfx("ui_click")


func _request_restart() -> void:
	if restart_requested.get_connections().size() > 0:
		restart_requested.emit()
	else:
		get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		toggle_pause()
		return
	if _manual_paused:
		return
	if _dialogue_root.visible:
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("rotate_cw"):
			get_viewport().set_input_as_handled()
			_on_dialogue_confirm()
		return
	if event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		_request_restart()


func _on_log(msg: String) -> void:
	if _log_label:
		_log_label.append_text("[color=#8cf5ff]> " + msg + "[/color]\n")


func _on_objective(txt: String) -> void:
	if _objective_label:
		_objective_label.text = txt


func _on_glitch_pulse(strength: float, duration: float) -> void:
	if not _crt_rect or not _crt_rect.material:
		return
	var mat := _crt_rect.material as ShaderMaterial
	mat.set_shader_parameter("glitch_amount", strength)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("glitch_amount", v), strength, 0.0, duration)
