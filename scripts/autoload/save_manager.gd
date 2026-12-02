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
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var win_size := Vector2i(1280, 720)
		DisplayServer.window_set_size(win_size)
		var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var pos := usable.position + (usable.size - win_size) / 2
		DisplayServer.window_set_position(pos)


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
