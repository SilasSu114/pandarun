extends Control

var _usb_overlay: Control
var _usb_sprite: TextureRect
var _usb_ok_btn: Button
var _settings_panel: Panel
var _credits_panel: Panel
var _level_select_panel: Panel

func _ready() -> void:
	AudioManager.play_bgm_for_level(0)
	_build_ui()

func _build_ui() -> void:
	# Desktop background (16:9 menu)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/extracted/menu_16x9/layer_01.png")
	bg.size = Vector2(1280, 720)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)

	# Installer popup centered
	var popup_tex := load("res://assets/extracted/install_popup/layer_01.png") as Texture2D
	var popup := TextureRect.new()
	popup.texture = popup_tex
	var pop_size := Vector2(840, 582)
	popup.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	popup.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(popup)
	popup.position = Vector2((1280 - pop_size.x) * 0.5, (720 - pop_size.y) * 0.5)
	popup.size = pop_size

	# Overlay clickable transparent/hover buttons aligned to install_popup.png
	# Original popup bbox in 2848x1600 was [490, 166, 2365, 1466] -> 1875 x 1300
	var sx := pop_size.x / 1875.0
	var sy := pop_size.y / 1300.0
	var ox := 490.0
	var oy := 166.0

	_make_hotspot(popup, Rect2((1359 - ox) * sx, (454 - oy) * sy, (1969 - 1359) * sx, (635 - 454) * sy), "开始游戏", _on_start_pressed)
	_make_hotspot(popup, Rect2((1353 - ox) * sx, (763 - oy) * sy, (1963 - 1353) * sx, (944 - 763) * sy), "继续游戏 / 选关", _on_continue_pressed)
	_make_hotspot(popup, Rect2((1565 - ox) * sx, (1290 - oy) * sy, (1918 - 1565) * sx, (1395 - 1290) * sy), "设置", _on_settings_pressed)
	_make_hotspot(popup, Rect2((1963 - ox) * sx, (1290 - oy) * sy, (2295 - 1963) * sx, (1395 - 1290) * sy), "致谢", _on_credits_pressed)

	# Subtitle / hint at bottom
	var hint := Label.new()
	hint.text = "《熊猫卫士：逆转协议》 — Y2K 复古 2D 旋转解谜闯关游戏"
	hint.position = Vector2(0, 682)
	hint.size = Vector2(1280, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(1, 1, 1))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hint.add_theme_constant_override("outline_size", 4)
	add_child(hint)

	_build_usb_intro()
	_build_modals()

func _make_hotspot(parent: Control, rect: Rect2, tip: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.position = rect.position
	btn.size = rect.size
	btn.tooltip_text = tip
	btn.flat = true
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.2, 0.5, 1.0, 0.18)
	hover_sb.border_width_left = 2
	hover_sb.border_width_top = 2
	hover_sb.border_width_right = 2
	hover_sb.border_width_bottom = 2
	hover_sb.border_color = Color(0.1, 0.4, 0.9, 0.7)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.pressed.connect(func(): AudioManager.play_sfx("click"); cb.call())
	parent.add_child(btn)
	return btn

func _build_usb_intro() -> void:
	_usb_overlay = Control.new()
	_usb_overlay.size = Vector2(1280, 720)
	_usb_overlay.visible = false
	add_child(_usb_overlay)

	var dim := ColorRect.new()
	dim.size = Vector2(1280, 720)
	dim.color = Color(0, 0, 0, 0.78)
	_usb_overlay.add_child(dim)

	_usb_sprite = TextureRect.new()
	_usb_sprite.position = Vector2(290, 90)
	_usb_sprite.size = Vector2(700, 500)
	_usb_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_usb_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_usb_overlay.add_child(_usb_sprite)

	_usb_ok_btn = Button.new()
	_usb_ok_btn.text = "进入隔离区 [OK]"
	_usb_ok_btn.position = Vector2(540, 608)
	_usb_ok_btn.size = Vector2(200, 44)
	_usb_ok_btn.visible = false
	_usb_ok_btn.pressed.connect(func():
		AudioManager.play_sfx("interact")
		GameManager.start_new_game()
	)
	_usb_overlay.add_child(_usb_ok_btn)

func _build_modals() -> void:
	# Settings Modal
	_settings_panel = _make_modal("系统设置", Vector2(400, 260))
	var s_lbl := Label.new()
	s_lbl.position = Vector2(24, 48)
	s_lbl.text = "音频与控制选项"
	s_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	_settings_panel.add_child(s_lbl)

	var bgm_chk := CheckBox.new()
	bgm_chk.position = Vector2(24, 86)
	bgm_chk.text = "启用背景音乐 (BGM)"
	bgm_chk.button_pressed = AudioManager.bgm_enabled
	bgm_chk.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	bgm_chk.toggled.connect(func(v): AudioManager.bgm_enabled = v)
	_settings_panel.add_child(bgm_chk)

	var sfx_chk := CheckBox.new()
	sfx_chk.position = Vector2(24, 122)
	sfx_chk.text = "启用系统音效 (SFX)"
	sfx_chk.button_pressed = AudioManager.sfx_enabled
	sfx_chk.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	sfx_chk.toggled.connect(func(v): AudioManager.sfx_enabled = v)
	_settings_panel.add_child(sfx_chk)

	var close_s := Button.new()
	close_s.text = "关闭"
	close_s.position = Vector2(150, 200)
	close_s.size = Vector2(100, 36)
	close_s.pressed.connect(func(): _settings_panel.visible = false)
	_settings_panel.add_child(close_s)

	# Credits Modal
	_credits_panel = _make_modal("致谢 · Credits", Vector2(440, 260))
	var c_lbl := Label.new()
	c_lbl.position = Vector2(24, 52)
	c_lbl.size = Vector2(392, 130)
	c_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	c_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	c_lbl.text = "《熊猫卫士：逆转协议》\n\n基于 GDD 游戏设计文档与 Y2K 复古电脑系统美术素材制作。\n引擎：Godot 4.7\n核心机制：90° 顺时针场景旋转与重力解谜。"
	_credits_panel.add_child(c_lbl)

	var close_c := Button.new()
	close_c.text = "关闭"
	close_c.position = Vector2(170, 200)
	close_c.size = Vector2(100, 36)
	close_c.pressed.connect(func(): _credits_panel.visible = false)
	_credits_panel.add_child(close_c)

	# Level Select Modal
	_level_select_panel = _make_modal("选择扇区 / 关卡", Vector2(460, 360))
	var lv_vbox := VBoxContainer.new()
	lv_vbox.position = Vector2(24, 48)
	lv_vbox.size = Vector2(412, 240)
	lv_vbox.add_theme_constant_override("separation", 8)
	_level_select_panel.add_child(lv_vbox)

	for i in range(1, 6):
		var btn := Button.new()
		btn.text = GameManager.LEVEL_NAMES[i]
		btn.custom_minimum_size = Vector2(400, 38)
		btn.pressed.connect(func():
			AudioManager.play_sfx("interact")
			GameManager.goto_level(i)
		)
		lv_vbox.add_child(btn)

	var close_l := Button.new()
	close_l.text = "取消"
	close_l.position = Vector2(180, 304)
	close_l.size = Vector2(100, 36)
	close_l.pressed.connect(func(): _level_select_panel.visible = false)
	_level_select_panel.add_child(close_l)

func _make_modal(title: String, sz: Vector2) -> Panel:
	var p := Panel.new()
	p.position = Vector2((1280 - sz.x) * 0.5, (720 - sz.y) * 0.5)
	p.size = sz
	p.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.84, 0.83, 0.80, 1.0)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(1, 1, 1, 1)
	p.add_theme_stylebox_override("panel", sb)

	var bar := ColorRect.new()
	bar.position = Vector2(3, 3)
	bar.size = Vector2(sz.x - 6, 28)
	bar.color = Color(0.04, 0.15, 0.55, 1.0)
	p.add_child(bar)

	var lbl := Label.new()
	lbl.position = Vector2(10, 6)
	lbl.text = title
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	p.add_child(lbl)
	add_child(p)
	return p

func _on_start_pressed() -> void:
	_usb_overlay.visible = true
	_usb_ok_btn.visible = false
	_play_usb_sequence()

func _play_usb_sequence() -> void:
	var frames := [1, 3, 5, 7, 9, 12]
	for idx in frames:
		if not _usb_overlay.visible:
			return
		_usb_sprite.texture = load("res://assets/extracted/usb_scan/layer_%02d.png" % idx)
		AudioManager.play_sfx("click")
		await get_tree().create_timer(0.28).timeout
	AudioManager.play_sfx("error")
	_usb_ok_btn.visible = true

func _on_continue_pressed() -> void:
	_level_select_panel.visible = true

func _on_settings_pressed() -> void:
	_settings_panel.visible = true

func _on_credits_pressed() -> void:
	_credits_panel.visible = true
