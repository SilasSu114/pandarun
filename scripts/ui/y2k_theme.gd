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


static func make_bevel_box(bg: Color = WIN_GRAY, sunken: bool = false, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = WIN_DARK if sunken else WIN_LIGHT
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 0 if sunken else 4
	sb.shadow_offset = Vector2.ZERO if sunken else Vector2(4, 4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()

	var btn_normal := make_bevel_box(WIN_GRAY, false, 3)
	var btn_hover := make_bevel_box(Color(0.84, 0.86, 0.92), false, 3)
	var btn_pressed := make_bevel_box(Color(0.65, 0.65, 0.68), true, 3)

	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("focus", "Button", btn_hover)
	theme.set_color("font_color", "Button", Color(0.06, 0.06, 0.08))
	theme.set_color("font_hover_color", "Button", Color(0.0, 0.08, 0.55))
	theme.set_color("font_pressed_color", "Button", Color(0.0, 0.0, 0.0))
	theme.set_font_size("font_size", "Button", 22)

	theme.set_stylebox("panel", "PanelContainer", make_bevel_box(WIN_GRAY, false, 3))
	theme.set_color("font_color", "Label", Color(0.08, 0.08, 0.1))
	theme.set_font_size("font_size", "Label", 18)
	return theme


static func make_retro_window(title_text: String, pos: Vector2, sz: Vector2, theme: Theme) -> Dictionary:
	var outer := PanelContainer.new()
	outer.theme = theme
	outer.position = pos
	outer.size = sz

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	outer.add_child(root_box)

	# Authentic Windows 98/XP Blue Title Bar
	var bar := PanelContainer.new()
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = WIN_NAVY
	bar_style.content_margin_left = 10
	bar_style.content_margin_right = 6
	bar_style.content_margin_top = 4
	bar_style.content_margin_bottom = 4
	bar.add_theme_stylebox_override("panel", bar_style)

	var bar_row := HBoxContainer.new()
	bar.add_child(bar_row)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_font_size_override("font_size", 18)
	bar_row.add_child(lbl)

	var close_box := Label.new()
	close_box.text = " [X] "
	close_box.add_theme_color_override("font_color", Color(0.9, 0.92, 1.0))
	close_box.add_theme_font_size_override("font_size", 16)
	bar_row.add_child(close_box)

	root_box.add_child(bar)

	var content := VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	root_box.add_child(content)

	return {"window": outer, "content": content, "title_label": lbl}
