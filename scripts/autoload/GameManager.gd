extends Node

signal objective_changed(text: String)
signal status_changed(can_rotate: bool, is_rotating: bool, rotation_deg: int)
signal dialog_requested(title: String, speaker: String, lines: Array)
signal hint_changed(text: String)

const SAVE_PATH := "user://panda_save.cfg"

const LEVEL_SCENES := {
	1: "res://scenes/levels/Level1.tscn",
	2: "res://scenes/levels/Level2.tscn",
	3: "res://scenes/levels/Level3.tscn",
	4: "res://scenes/levels/Level4.tscn",
	5: "res://scenes/levels/Level5.tscn",
}

const LEVEL_NAMES := {
	1: "Lv.1 基础操作教程关 · 主板电路",
	2: "Lv.2 物体移动教程关 · 混乱桌面",
	3: "Lv.3 空间判断考察关 · 文件深层",
	4: "Lv.4 逻辑规划考察关 · 熊猫窗口",
	5: "Lv.5 综合解谜考察关 · 系统隔离区",
}

var current_level: int = 1
var unlocked_level: int = 1
var game_completed: bool = false

# Persistent state for Level 3 (OUT <-> IN1 <-> IN2)
var lv3_state := {
	"sub_room": "OUT",
	"png_selected": false,
	"log_repaired": false,
	"gear_unlocked": false,
	"hidden_road_shown": false,
	"in2_door1_open": false,
	"in2_door2_open": false,
	"in2_door3_open": false,
	"png_recycled": false,
	"red_log_read": false,
}

func _ready() -> void:
	load_progress()

func reset_lv3_state() -> void:
	lv3_state = {
		"sub_room": "OUT",
		"png_selected": false,
		"log_repaired": false,
		"gear_unlocked": false,
		"hidden_road_shown": false,
		"in2_door1_open": false,
		"in2_door2_open": false,
		"in2_door3_open": false,
		"png_recycled": false,
		"red_log_read": false,
	}

func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked_level", unlocked_level)
	cfg.set_value("progress", "current_level", current_level)
	cfg.set_value("progress", "game_completed", game_completed)
	cfg.save(SAVE_PATH)

func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked_level = int(cfg.get_value("progress", "unlocked_level", 1))
		current_level = int(cfg.get_value("progress", "current_level", 1))
		game_completed = bool(cfg.get_value("progress", "game_completed", false))

func start_new_game() -> void:
	current_level = 1
	reset_lv3_state()
	save_progress()
	goto_level(1)

func continue_game() -> void:
	var target := clampi(current_level, 1, 5)
	if target == 3:
		reset_lv3_state()
	goto_level(target)

func goto_level(idx: int) -> void:
	current_level = clampi(idx, 1, 5)
	if current_level > unlocked_level:
		unlocked_level = current_level
	if current_level == 3:
		reset_lv3_state()
	save_progress()
	AudioManager.play_bgm_for_level(current_level)
	get_tree().change_scene_to_file(LEVEL_SCENES[current_level])

func complete_current_level() -> void:
	AudioManager.play_sfx("clear")
	if current_level < 5:
		current_level += 1
		if current_level > unlocked_level:
			unlocked_level = current_level
		save_progress()
		goto_level(current_level)
	else:
		game_completed = true
		save_progress()
		get_tree().change_scene_to_file("res://scenes/ui/EndingScreen.tscn")

func restart_level() -> void:
	if current_level == 3:
		reset_lv3_state()
	get_tree().reload_current_scene()

func goto_main_menu() -> void:
	AudioManager.play_bgm_for_level(0)
	get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
