extends Control

var _theme: Theme
var _menu_popup: TextureRect
var _usb_overlay: Control
var _usb_frame_rect: TextureRect
var _usb_hint_label: Label
var _usb_frames: Array[Texture2D] = []
var _usb_playing: bool = false
var _usb_waiting_ok: bool = false
var _usb_timer: float = 0.0
var _usb_index: int = 0
var _usb_dlg_root: Control
var _usb_dlg_text: Label
var _usb_dlg_queue: Array[String] = []
var _usb_dlg_typing: bool = false
var _usb_dlg_tween: Tween
var _sub_window: Control
var _crt_rect: ColorRect


func _ready() -> void:
	_theme = Y2KTheme.build_theme()
	_load_usb_frames()
	_build_desktop()
	_build_installer_menu()
	_build_usb_cutscene_layer()
	_build_crt_overlay()
	AudioManager.play_bgm("lv1_3")


func _load_usb_frames() -> void:
	for i in range(20):
		var p := "res://assets/cutscenes/usb_scan/frame_%02d.png" % i
		if ResourceLoader.exists(p):
			_usb_frames.append(load(p))
		else:
			break


func _build_desktop() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/ui/menu_16x9.png"):
		bg.texture = load("res://assets/ui/menu_16x9.png")
	add_child(bg)


func _build_installer_menu() -> void:
	# Center the 960x665 installer window cleanly on 1920x1080
	var container := Control.new()
	container.position = Vector2(480, 175)
	container.size = Vector2(960, 665)
	container.pivot_offset = Vector2(480, 332)
	add_child(container)

	_menu_popup = TextureRect.new()
	_menu_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_popup.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_menu_popup.stretch_mode = TextureRect.STRETCH_SCALE
	if ResourceLoader.exists("res://assets/ui/main_menu_popup.png"):
		_menu_popup.texture = load("res://assets/ui/main_menu_popup.png")
	container.add_child(_menu_popup)

	# Pop-in entrance animation
	container.scale = Vector2(0.92, 0.92)
	container.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(container, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(container, "modulate:a", 1.0, 0.22)

	# Pixel-exact interactive hotspots aligned to the real PSD buttons:
	# 开始游戏 / 继续游戏 / 设置 / 致谢 / 右上角 [X] 退出
	_add_hotspot(container, Rect2(447, 143, 311, 101), _on_start_pressed)
	_add_hotspot(container, Rect2(444, 301, 312, 101), _on_continue_pressed)
	_add_hotspot(container, Rect2(551, 573, 182, 59), _on_settings_pressed)
	_add_hotspot(container, Rect2(755, 573, 166, 59), _on_credits_pressed)
	_add_hotspot(container, Rect2(912, 16, 36, 34), _on_exit_pressed)


func _add_hotspot(parent: Control, rect: Rect2, callback: Callable) -> void:
	var btn := Button.new()
	btn.position = rect.position
	btn.size = rect.size
	var normal := StyleBoxEmpty.new()
	# Identical to Win98 '关闭' button: crisp 1px black dotted inner focus rect, ZERO outer solid border!
	var hover := Y2KTheme.make_nine_slice("focus_dots.png", 8.0, 0.0, 0.0, 0.0, 0.0)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0.0, 0.0, 0.0, 0.14)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		callback.call()
	)
	parent.add_child(btn)


func _build_usb_cutscene_layer() -> void:
	_usb_overlay = Control.new()
	_usb_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_usb_overlay.visible = false
	add_child(_usb_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.1, 0.72)
	_usb_overlay.add_child(dim)

	_usb_frame_rect = TextureRect.new()
	_usb_frame_rect.position = Vector2(460, 140)
	_usb_frame_rect.size = Vector2(1000, 770)
	_usb_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_usb_frame_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_usb_overlay.add_child(_usb_frame_rect)

	_usb_hint_label = Label.new()
	_usb_hint_label.position = Vector2(0, 960)
	_usb_hint_label.size = Vector2(1920, 40)
	_usb_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_usb_hint_label.text = "正在执行 U 盘查杀协议...  [点击 × / 取消扫描 中止 | 按 SPACE 跳过]"
	_usb_hint_label.add_theme_font_size_override("font_size", 22)
	_usb_hint_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.65))
	_usb_overlay.add_child(_usb_hint_label)

	# Pixel-exact hotspots for top-right [×] and bottom-right [取消扫描] / [OK]!
	var cancel_norm := StyleBoxEmpty.new()
	var cancel_hov := Y2KTheme.make_nine_slice("focus_dots.png", 6.0, 0.0, 0.0, 0.0, 0.0)
	var cancel_prs := StyleBoxFlat.new()
	cancel_prs.bg_color = Color(0.0, 0.0, 0.0, 0.16)

	var x_btn := Button.new()
	x_btn.position = Vector2(1360, 206)
	x_btn.size = Vector2(66, 54)
	x_btn.add_theme_stylebox_override("normal", cancel_norm)
	x_btn.add_theme_stylebox_override("hover", cancel_hov)
	x_btn.add_theme_stylebox_override("pressed", cancel_prs)
	x_btn.add_theme_stylebox_override("focus", cancel_hov)
	x_btn.pressed.connect(_cancel_usb_scan)
	_usb_overlay.add_child(x_btn)

	var act_btn := Button.new()
	act_btn.position = Vector2(1220, 757)
	act_btn.size = Vector2(174, 58)
	act_btn.add_theme_stylebox_override("normal", cancel_norm)
	act_btn.add_theme_stylebox_override("hover", cancel_hov)
	act_btn.add_theme_stylebox_override("pressed", cancel_prs)
	act_btn.add_theme_stylebox_override("focus", cancel_hov)
	act_btn.pressed.connect(func() -> void:
		if _usb_waiting_ok:
			if _usb_dlg_root.visible:
				_on_usb_dlg_confirm()
			else:
				_trigger_glitch(0.55, 0.22)
				_usb_hint_label.text = "点击对话框 [OK] 或按 [E] 继续"
				_usb_hint_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
				_start_usb_story_dialogue()
		else:
			_cancel_usb_scan()
	)
	_usb_overlay.add_child(act_btn)

	# Overlay Panda Story Dialogue Box (UI-剧情对话框) shown when virus is detected!
	_usb_dlg_root = Control.new()
	_usb_dlg_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_usb_dlg_root.visible = false
	_usb_overlay.add_child(_usb_dlg_root)

	var dlg_bg := TextureRect.new()
	dlg_bg.position = Vector2(650, 595)
	dlg_bg.size = Vector2(620, 419)
	dlg_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dlg_bg.stretch_mode = TextureRect.STRETCH_SCALE
	dlg_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists("res://assets/ui/dialogue_box.png"):
		dlg_bg.texture = load("res://assets/ui/dialogue_box.png")
	_usb_dlg_root.add_child(dlg_bg)

	_usb_dlg_text = Label.new()
	_usb_dlg_text.position = Vector2(838, 686)
	_usb_dlg_text.size = Vector2(404, 168)
	_usb_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_usb_dlg_text.add_theme_font_size_override("font_size", 22)
	_usb_dlg_text.add_theme_color_override("font_color", Color(0.05, 0.05, 0.08))
	_usb_dlg_root.add_child(_usb_dlg_text)

	var dlg_hint := Label.new()
	dlg_hint.position = Vector2(838, 972)
	dlg_hint.size = Vector2(404, 28)
	dlg_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dlg_hint.text = "点击 [OK] 或按 [E] 继续 ▼"
	dlg_hint.add_theme_font_size_override("font_size", 15)
	dlg_hint.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	_usb_dlg_root.add_child(dlg_hint)

	var dlg_ok := Button.new()
	dlg_ok.position = Vector2(890, 886)
	dlg_ok.size = Vector2(193, 74)
	dlg_ok.add_theme_stylebox_override("normal", cancel_norm)
	dlg_ok.add_theme_stylebox_override("hover", cancel_hov)
	dlg_ok.add_theme_stylebox_override("pressed", cancel_prs)
	dlg_ok.add_theme_stylebox_override("focus", cancel_hov)
	dlg_ok.pressed.connect(_on_usb_dlg_confirm)
	_usb_dlg_root.add_child(dlg_ok)


func _start_usb_story_dialogue() -> void:
	_usb_dlg_queue = [
		"偶不是病毒……",
		"……本来不是",
		"偶是熊猫卫士，但是偶的签名过期了",
		"来不及解释太多，再不做点什么这台电脑就完蛋了！",
		"真正的病毒正在修改日志，偶需要你的帮助！",
		"唔…",
		"偶想你需要先熟悉一下这里，跟偶来",
	]
	_usb_dlg_root.visible = true
	_advance_usb_dlg()


func _advance_usb_dlg() -> void:
	if _usb_dlg_queue.is_empty():
		AudioManager.stop_typing()
		_usb_dlg_root.visible = false
		_usb_waiting_ok = false
		_usb_overlay.visible = false
		_enter_level_1()
		return
	var line: String = _usb_dlg_queue.pop_front()
	_usb_dlg_text.text = line
	_usb_dlg_text.visible_ratio = 0.0
	_usb_dlg_typing = true
	AudioManager.play_sfx("ui_confirm")
	AudioManager.start_typing()
	if _usb_dlg_tween and _usb_dlg_tween.is_valid():
		_usb_dlg_tween.kill()
	_usb_dlg_tween = create_tween()
	var dur := clampf(float(line.length()) * 0.032, 0.25, 1.4)
	_usb_dlg_tween.tween_property(_usb_dlg_text, "visible_ratio", 1.0, dur)
	_usb_dlg_tween.finished.connect(func() -> void:
		_usb_dlg_typing = false
		AudioManager.stop_typing()
	)


func _on_usb_dlg_confirm() -> void:
	if not _usb_dlg_root.visible:
		return
	if _usb_dlg_typing:
		if _usb_dlg_tween and _usb_dlg_tween.is_valid():
			_usb_dlg_tween.kill()
		_usb_dlg_text.visible_ratio = 1.0
		_usb_dlg_typing = false
		AudioManager.stop_typing()
		AudioManager.play_sfx("ui_click")
	else:
		_advance_usb_dlg()


func _cancel_usb_scan() -> void:
	if not _usb_playing and not _usb_waiting_ok:
		return
	_usb_playing = false
	_usb_waiting_ok = false
	AudioManager.stop_typing()
	_usb_dlg_root.visible = false
	_usb_overlay.visible = false
	AudioManager.play_sfx("ui_click")


func _build_crt_overlay() -> void:
	_crt_rect = ColorRect.new()
	_crt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_glitch.gdshader")
	mat.set_shader_parameter("enabled", SaveManager.crt_enabled)
	_crt_rect.material = mat
	add_child(_crt_rect)


func _on_start_pressed() -> void:
	if _usb_frames.is_empty():
		_enter_level_1()
		return
	_usb_overlay.visible = true
	_usb_playing = true
	_usb_waiting_ok = false
	_usb_index = 0
	_usb_timer = 0.0
	_usb_frame_rect.texture = _usb_frames[0]
	_usb_hint_label.text = "正在执行 U 盘查杀协议...  [点击 × / 取消扫描 中止 | 按 SPACE 跳过]"
	_usb_hint_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.65))
	AudioManager.play_sfx("interact")


func _process(delta: float) -> void:
	if not _usb_playing:
		return
	_usb_timer += delta
	if _usb_timer >= 0.22:
		_usb_timer = 0.0
		_usb_index += 1
		# Stop on frame_11 (the full "发现病毒 + [OK]" screen) and wait for player to click OK!
		var final_idx := maxi(0, _usb_frames.size() - 2)
		if _usb_index >= final_idx:
			_usb_index = final_idx
			_usb_frame_rect.texture = _usb_frames[_usb_index]
			_usb_playing = false
			_usb_waiting_ok = true
			_trigger_glitch(0.85, 0.35)
			AudioManager.play_sfx("glitch_2", 0.06)
			_usb_hint_label.text = "⚠ 检测到高危威胁！点击报错窗口 [OK] 或按 [E] 查看详情"
			_usb_hint_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.38))
		else:
			_usb_frame_rect.texture = _usb_frames[_usb_index]
			if _usb_index % 3 == 0:
				AudioManager.play_sfx("ui_click", 0.12)


func _unhandled_input(event: InputEvent) -> void:
	if (_usb_playing or _usb_waiting_ok) and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_cancel_usb_scan()
		return
	if _usb_waiting_ok and (event.is_action_pressed("ui_accept") or event.is_action_pressed("interact") or event.is_action_pressed("rotate_cw")):
		get_viewport().set_input_as_handled()
		if _usb_dlg_root.visible:
			_on_usb_dlg_confirm()
		else:
			_trigger_glitch(0.55, 0.22)
			_usb_hint_label.text = "点击对话框 [OK] 或按 [E] 继续"
			_usb_hint_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
			_start_usb_story_dialogue()
		return
	if _usb_playing and (event.is_action_pressed("rotate_cw") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		var final_idx := maxi(0, _usb_frames.size() - 2)
		_usb_index = final_idx
		_usb_frame_rect.texture = _usb_frames[_usb_index]
		_usb_playing = false
		_usb_waiting_ok = true
		_trigger_glitch(0.85, 0.35)
		AudioManager.play_sfx("glitch_2", 0.06)
		_usb_hint_label.text = "⚠ 检测到高危威胁！点击报错窗口 [OK] 或按 [E] 查看详情"
		_usb_hint_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.38))
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("ui_click")
		if is_instance_valid(_sub_window):
			_close_sub_window()
		else:
			_on_exit_pressed()


func _enter_level_1() -> void:
	_trigger_glitch(0.95, 0.35)
	AudioManager.play_sfx("rotate")
	await get_tree().create_timer(0.28).timeout
	get_tree().change_scene_to_file("res://scenes/levels/level_1.tscn")


func _on_continue_pressed() -> void:
	_close_sub_window()
	var w := Y2KTheme.make_retro_window("LEVEL SELECT // 协议节点与小关直达", Vector2(560, 220), Vector2(800, 620), _theme, _close_sub_window)
	_sub_window = w["window"]
	add_child(_sub_window)
	var box: VBoxContainer = w["content"]
	box.add_theme_constant_override("separation", 12)

	var sections := [
		["Lv.1 底层电路板", "res://scenes/levels/level_1.tscn", [["进入关卡", ""]]],
		["Lv.2 混乱电脑桌面", "res://scenes/levels/level_2.tscn", [["进入关卡", ""]]],
		["Lv.3 文件夹表里世界", "res://scenes/levels/level_3.tscn", [["OUT (表世界)", "out"], ["IN1 (里世界1)", "in1"], ["IN2 (里世界2)", "in2"]]],
		["Lv.4 熊猫窗口病毒劫持", "res://scenes/levels/level_4.tscn", [["C1", "c1"], ["C2", "c2"], ["C3", "c3"], ["C4", "c4"], ["FINAL (BOSS)", "final"]]],
		["Lv.5 系统隔离区与权限中心", "res://scenes/levels/level_5.tscn", [["C1 隔离区", "c1"], ["C2 权限中心", "c2"], ["C3 内存总线", "c3"], ["C4 自毁逃生", "c4"], ["END 结局", "end"]]],
	]
	for sec in sections:
		var lbl := Label.new()
		lbl.text = "▸ " + sec[0]
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
		box.add_child(lbl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var scene_path: String = sec[1]
		for sub in sec[2]:
			var btn := Button.new()
			btn.text = sub[0]
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 42)
			var sub_id: String = sub[1]
			btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_click")
				GameState.pending_sub_room = sub_id
				get_tree().change_scene_to_file(scene_path)
			)
			row.add_child(btn)
		box.add_child(row)

	var btn_close := Button.new()
	btn_close.text = "关闭"
	btn_close.custom_minimum_size = Vector2(0, 42)
	btn_close.pressed.connect(_close_sub_window)
	box.add_child(btn_close)


func _on_settings_pressed() -> void:
	_close_sub_window()
	var w := Y2KTheme.make_retro_window("SYSTEM SETTINGS // 系统设置", Vector2(700, 300), Vector2(520, 420), _theme, _close_sub_window)
	_sub_window = w["window"]
	add_child(_sub_window)
	var box: VBoxContainer = w["content"]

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
	box.add_child(disp_row)

	var crt := CheckButton.new()
	crt.text = "启用 CRT 扫描线与复古滤镜"
	crt.button_pressed = SaveManager.crt_enabled
	crt.toggled.connect(func(on: bool) -> void:
		SaveManager.crt_enabled = on
		SaveManager.save()
		(_crt_rect.material as ShaderMaterial).set_shader_parameter("enabled", on)
	)
	box.add_child(crt)

	var vol_lbl := Label.new()
	vol_lbl.text = "主音量：%d%%" % int(SaveManager.master_volume * 100)
	box.add_child(vol_lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = SaveManager.master_volume
	slider.value_changed.connect(func(v: float) -> void:
		AudioManager.set_master_volume(v)
		SaveManager.save()
		vol_lbl.text = "主音量：%d%%" % int(v * 100)
	)
	box.add_child(slider)

	var btn_close := Button.new()
	btn_close.text = "确定"
	btn_close.pressed.connect(_close_sub_window)
	box.add_child(btn_close)


func _on_credits_pressed() -> void:
	_close_sub_window()
	var w := Y2KTheme.make_retro_window("ABOUT // 致谢", Vector2(700, 330), Vector2(520, 360), _theme, _close_sub_window)
	_sub_window = w["window"]
	add_child(_sub_window)
	var box: VBoxContainer = w["content"]

	var info := Label.new()
	info.text = "《熊猫卫士：逆转协议》\n\n策划 - hao\n美术 - 木桃\n主程 - Silas Su\n副程 - 祁连\n\n感谢你的游玩！"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)

	var btn_close := Button.new()
	btn_close.text = "关闭"
	btn_close.pressed.connect(_close_sub_window)
	box.add_child(btn_close)


func _on_exit_pressed() -> void:
	_close_sub_window()
	var w := Y2KTheme.make_retro_window("EXIT // 退出游戏", Vector2(700, 380), Vector2(520, 240), _theme, _close_sub_window)
	_sub_window = w["window"]
	add_child(_sub_window)
	var box: VBoxContainer = w["content"]

	var msg := Label.new()
	msg.text = "确定要退出《熊猫卫士：逆转协议》吗？"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 21)
	box.add_child(msg)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)

	var btn_yes := Button.new()
	btn_yes.text = "确认退出"
	btn_yes.custom_minimum_size = Vector2(180, 48)
	btn_yes.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().quit()
	)
	row.add_child(btn_yes)

	var btn_no := Button.new()
	btn_no.text = "取消"
	btn_no.custom_minimum_size = Vector2(180, 48)
	btn_no.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_close_sub_window()
	)
	row.add_child(btn_no)


func _close_sub_window() -> void:
	if is_instance_valid(_sub_window):
		_sub_window.queue_free()
		_sub_window = null


func _trigger_glitch(strength: float, duration: float) -> void:
	var mat := _crt_rect.material as ShaderMaterial
	mat.set_shader_parameter("glitch_amount", strength)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("glitch_amount", v), strength, 0.0, duration)
