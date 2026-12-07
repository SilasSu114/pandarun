extends Control

const BOOT_DURATION := 4.4
const FADE_TIME := 0.45
const TRACK_W := 700.0
const TRACK_H := 52.0
const RUNNER_W := 132.0
const RUNNER_SPEED := 520.0

var _content: Control
var _runner: HBoxContainer
var _runner_x: float = -RUNNER_W
var _crt_rect: ColorRect
var _audio: AudioStreamPlayer
var _elapsed: float = 0.0
var _exiting: bool = false


func _ready() -> void:
	AudioManager.stop_bgm(0.3)
	# Pure black CRT canvas
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color.BLACK
	add_child(bg)

	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.modulate.a = 0.0
	add_child(_content)

	_build_logo_and_title()
	_build_xp_loading_bar()
	_build_crt_overlay()
	_play_boot_audio()

	# Smooth 0.45s fade-in
	var tw := create_tween()
	tw.tween_property(_content, "modulate:a", 1.0, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _build_logo_and_title() -> void:
	# Exact HD 4-color XP flag + inverted Panda logo
	if ResourceLoader.exists("res://assets/ui/xp_boot_logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/xp_boot_logo.png")
		logo.position = Vector2(825, 86)
		logo.size = Vector2(470, 418)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_content.add_child(logo)

	# "熊猫卫士：" (small white, left-aligned above main title like Microsoft)
	var sub := Label.new()
	sub.text = "熊猫卫士："
	sub.position = Vector2(490, 405)
	sub.add_theme_font_size_override("font_size", 54)
	sub.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_content.add_child(sub)

	# "逆转协议" (large bold white like Windows)
	var main_lbl := Label.new()
	main_lbl.text = "逆转协议"
	main_lbl.position = Vector2(720, 505)
	main_lbl.add_theme_font_size_override("font_size", 118)
	main_lbl.add_theme_color_override("font_color", Color.WHITE)
	_content.add_child(main_lbl)

	# Glowing orange-red "XP" superscript
	var xp_lbl := Label.new()
	xp_lbl.text = "XP"
	xp_lbl.position = Vector2(1225, 492)
	xp_lbl.add_theme_font_size_override("font_size", 86)
	xp_lbl.add_theme_color_override("font_color", Color(0.92, 0.32, 0.16))
	xp_lbl.add_theme_color_override("font_shadow_color", Color(0.85, 0.22, 0.08, 0.65))
	xp_lbl.add_theme_constant_override("shadow_outline_size", 8)
	_content.add_child(xp_lbl)


func _build_xp_loading_bar() -> void:
	# Authentic rounded white-bordered XP boot progress track
	var track := Panel.new()
	track.position = Vector2((1920.0 - TRACK_W) * 0.5, 792)
	track.size = Vector2(TRACK_W, TRACK_H)
	track.clip_contents = true

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.03, 1.0)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.88, 0.9, 0.94, 1.0)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	track.add_theme_stylebox_override("panel", sb)
	_content.add_child(track)

	# 3 glossy XP blue sliding blocks
	_runner = HBoxContainer.new()
	_runner.position = Vector2(_runner_x, 8)
	_runner.size = Vector2(RUNNER_W, 36)
	_runner.add_theme_constant_override("separation", 6)
	track.add_child(_runner)

	for i in range(3):
		var blk := Panel.new()
		blk.custom_minimum_size = Vector2(38, 36)
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0.24, 0.42, 0.98, 1.0)
		bsb.border_width_top = 4
		bsb.border_width_left = 2
		bsb.border_width_right = 2
		bsb.border_width_bottom = 4
		bsb.border_color = Color(0.55, 0.72, 1.0, 0.95)
		bsb.corner_radius_top_left = 4
		bsb.corner_radius_top_right = 4
		bsb.corner_radius_bottom_left = 4
		bsb.corner_radius_bottom_right = 4
		blk.add_theme_stylebox_override("panel", bsb)
		_runner.add_child(blk)

	var hint := Label.new()
	hint.position = Vector2(0, 1005)
	hint.size = Vector2(1920, 32)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "正在启动系统桌面...  [按 SPACE / ESC 跳过]"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.55, 0.62, 0.75, 0.55))
	_content.add_child(hint)


func _build_crt_overlay() -> void:
	_crt_rect = ColorRect.new()
	_crt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_glitch.gdshader")
	mat.set_shader_parameter("enabled", SaveManager.crt_enabled)
	_crt_rect.material = mat
	add_child(_crt_rect)


func _play_boot_audio() -> void:
	var p := "res://assets/audio/sfx/xp_boot.wav"
	if ResourceLoader.exists(p):
		_audio = AudioStreamPlayer.new()
		_audio.stream = load(p)
		add_child(_audio)
		_audio.play()


func _process(delta: float) -> void:
	# Smooth 60fps XP sliding bar loop
	_runner_x += RUNNER_SPEED * delta
	if _runner_x > TRACK_W + 12.0:
		_runner_x = -RUNNER_W
	_runner.position.x = _runner_x

	if not _exiting:
		_elapsed += delta
		if _elapsed >= BOOT_DURATION:
			_finish()


func _unhandled_input(event: InputEvent) -> void:
	if not _exiting and (event.is_action_pressed("rotate_cw") or event.is_action_pressed("pause") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _exiting:
		return
	_exiting = true

	# Subtle CRT glitch pulse + smooth 0.45s fade-out into Lv.2
	var mat := _crt_rect.material as ShaderMaterial
	mat.set_shader_parameter("glitch_amount", 0.55)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("glitch_amount", v), 0.55, 0.0, 0.3)
	tw.tween_property(_content, "modulate:a", 0.0, FADE_TIME).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(_audio) and _audio.playing:
		tw.tween_property(_audio, "volume_db", -40.0, FADE_TIME)
	tw.finished.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/levels/level_2.tscn")
	)
