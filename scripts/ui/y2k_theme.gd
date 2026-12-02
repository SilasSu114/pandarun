class_name Y2KTheme
extends RefCounted

const WIN_GRAY := Color(0.753, 0.753, 0.753, 1.0)
const WIN_LIGHT := Color(0.95, 0.95, 0.95, 1.0)
const WIN_DARK := Color(0.28, 0.28, 0.28, 1.0)
const WIN_NAVY := Color(0.0, 0.08, 0.52, 1.0)
const TERM_BG := Color(0.03, 0.06, 0.11, 0.96)
const NEON_GREEN := Color(0.24, 1.0, 0.56, 1.0)
const NEON_CYAN := Color(0.28, 0.9, 1.0, 1.0)
const WARN_GOLD := Color(1.0, 0.88, 0.25, 1.0)

const TEX_DIR := "res://assets/ui/win98/"


static func make_bevel_box(bg: Color = WIN_GRAY, sunken: bool = false, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = WIN_DARK if sunken else WIN_LIGHT
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_nine_slice(tex_name: String, margin: float = 8.0, pad_l: float = 12.0, pad_t: float = 8.0, pad_r: float = 12.0, pad_b: float = 8.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	var p := TEX_DIR + tex_name
	if ResourceLoader.exists(p):
		sb.texture = load(p)
	sb.texture_margin_left = margin
	sb.texture_margin_top = margin
	sb.texture_margin_right = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.content_margin_left = pad_l
	sb.content_margin_top = pad_t
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()

	# Authentic 9-Slice Windows 98 4-sided 3D bevel buttons (zero flat blue wash, zero blurry shadow!)
	var btn_normal := make_nine_slice("btn_normal.png", 8.0, 14.0, 9.0, 14.0, 9.0)
	var btn_hover := make_nine_slice("btn_hover.png", 8.0, 14.0, 9.0, 14.0, 9.0)
	var btn_pressed := make_nine_slice("btn_pressed.png", 8.0, 16.0, 11.0, 12.0, 7.0)  # +2px sunken shift!

	for ctrl_type in ["Button", "OptionButton", "CheckButton"]:
		theme.set_stylebox("normal", ctrl_type, btn_normal)
		theme.set_stylebox("hover", ctrl_type, btn_hover)
		theme.set_stylebox("pressed", ctrl_type, btn_pressed)
		theme.set_stylebox("focus", ctrl_type, btn_hover)
		theme.set_color("font_color", ctrl_type, Color(0.04, 0.04, 0.06))
		theme.set_color("font_hover_color", ctrl_type, Color(0.0, 0.0, 0.0))
		theme.set_color("font_pressed_color", ctrl_type, Color(0.0, 0.0, 0.0))
		theme.set_font_size("font_size", ctrl_type, 21)

	theme.set_stylebox("panel", "PanelContainer", make_nine_slice("win_frame.png", 6.0, 10.0, 10.0, 10.0, 10.0))
	theme.set_color("font_color", "Label", Color(0.06, 0.06, 0.08))
	theme.set_font_size("font_size", "Label", 18)
	return theme


static func make_retro_window(title_text: String, pos: Vector2, sz: Vector2, theme: Theme, on_close: Callable = Callable()) -> Dictionary:
	var outer := PanelContainer.new()
	outer.theme = theme
	outer.position = pos
	outer.size = sz

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	outer.add_child(root_box)

	# Authentic Windows 98 Navy Title Bar + Real Clickable 3D [X] Button
	var bar := PanelContainer.new()
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = WIN_NAVY
	bar_style.content_margin_left = 10
	bar_style.content_margin_right = 5
	bar_style.content_margin_top = 4
	bar_style.content_margin_bottom = 4
	bar.add_theme_stylebox_override("panel", bar_style)

	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	bar.add_child(bar_row)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_font_size_override("font_size", 18)
	bar_row.add_child(lbl)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.add_theme_stylebox_override("normal", make_nine_slice("btn_normal.png", 6.0, 4.0, 1.0, 4.0, 1.0))
	close_btn.add_theme_stylebox_override("hover", make_nine_slice("btn_hover.png", 6.0, 4.0, 1.0, 4.0, 1.0))
	close_btn.add_theme_stylebox_override("pressed", make_nine_slice("btn_pressed.png", 6.0, 5.0, 2.0, 3.0, 0.0))
	if on_close.is_valid():
		close_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			on_close.call()
		)
	else:
		close_btn.disabled = true
	bar_row.add_child(close_btn)

	root_box.add_child(bar)

	var content := VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	root_box.add_child(content)

	return {"window": outer, "content": content, "title_label": lbl, "close_button": close_btn}
