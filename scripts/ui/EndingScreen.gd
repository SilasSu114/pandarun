extends Control

func _ready() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://assets/extracted/bg_blue_code/layer_01.png")
	bg.size = Vector2(1280, 720)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.modulate = Color(0.55, 0.75, 0.9, 1.0)
	add_child(bg)

	var panel := Panel.new()
	panel.position = Vector2(290, 140)
	panel.size = Vector2(700, 440)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.84, 0.83, 0.80, 0.96)
	sb.border_width_left = 4
	sb.border_width_top = 4
	sb.border_width_right = 4
	sb.border_width_bottom = 4
	sb.border_color = Color(1, 1, 1, 1)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var bar := ColorRect.new()
	bar.position = Vector2(4, 4)
	bar.size = Vector2(692, 32)
	bar.color = Color(0.05, 0.45, 0.15, 1.0)
	panel.add_child(bar)

	var title := Label.new()
	title.position = Vector2(14, 9)
	title.text = "身份验证成功 · 系统核心已净化"
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	panel.add_child(title)

	var icon := TextureRect.new()
	icon.texture = load("res://assets/extracted/player_idle/layer_01.png")
	icon.position = Vector2(290, 62)
	icon.size = Vector2(120, 120)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(icon)

	var msg := Label.new()
	msg.position = Vector2(48, 200)
	msg.size = Vector2(604, 150)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	msg.add_theme_font_size_override("font_size", 18)
	msg.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	msg.text = "熊猫卫士已成功修复系统日志、粉碎真正的病毒核心，并重新获得新版防火墙的信任签名！\n\n系统恢复正常运行。\n感谢游玩《熊猫卫士：逆转协议》！"
	panel.add_child(msg)

	var btn := Button.new()
	btn.text = "返回主菜单"
	btn.position = Vector2(250, 368)
	btn.size = Vector2(200, 44)
	btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		GameManager.goto_main_menu()
	)
	panel.add_child(btn)
