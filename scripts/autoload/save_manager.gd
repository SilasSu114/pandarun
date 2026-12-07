extends Node

const SAVE_PATH := "user://panda_guard_save.json"

var highest_unlocked_level: int = 1
var crt_enabled: bool = true
var master_volume: float = 0.85
var fullscreen: bool = true


func _ready() -> void:
	load_save()
	apply_display_mode(fullscreen)


func apply_display_mode(is_fullscreen: bool) -> void:
	fullscreen = is_fullscreen
	if is_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_apply_windowed_geometry_deferred()


func _apply_windowed_geometry_deferred() -> void:
	# Wait 2 frames for Windows DWM to finish exiting fullscreen & firing WM_DPICHANGED on external monitors!
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if fullscreen:
		return
	var scr := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(scr)
	var target_w := mini(1280, int(usable.size.x * 0.88))
	var target_h := int(round(float(target_w) * 9.0 / 16.0))
	if target_h > int(usable.size.y * 0.88):
		target_h = int(usable.size.y * 0.88)
		target_w = int(round(float(target_h) * 16.0 / 9.0))
	var win_size := Vector2i(target_w, target_h)
	DisplayServer.window_set_size(win_size)
	var pos := usable.position + (usable.size - win_size) / 2
	DisplayServer.window_set_position(pos)
	# Re-apply size once more after moving in case Windows triggered a cross-DPI resize!
	await get_tree().process_frame
	if not fullscreen:
		DisplayServer.window_set_size(win_size)


func unlock_level(level_num: int) -> void:
	if level_num > highest_unlocked_level:
		highest_unlocked_level = level_num
		save()


func save() -> void:
	var data := {
		"highest_unlocked_level": highest_unlocked_level,
		"crt_enabled": crt_enabled,
		"master_volume": master_volume,
		"fullscreen": fullscreen,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		highest_unlocked_level = int(parsed.get("highest_unlocked_level", 1))
		crt_enabled = bool(parsed.get("crt_enabled", true))
		master_volume = float(parsed.get("master_volume", 0.85))
		fullscreen = bool(parsed.get("fullscreen", true))
