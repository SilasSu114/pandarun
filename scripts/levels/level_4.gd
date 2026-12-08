extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375
const VIRUS_ROTATE_INTERVAL := 2.5

var stage: RotationStage
var shell: StageShell
var player: Node2D  # Player in C1-C4, MagnetPlayer in FINAL
var current_room: String = "c1"  # "c1", "c2", "c3", "c4", "final"

# Virus 2.5s forced rotation HUD & timer (player can also press Space to fight it!)
var _virus_timer: float = VIRUS_ROTATE_INTERVAL
var _virus_active: bool = false
var _warned_this_cycle: bool = false
var _countdown_panel: PanelContainer
var _countdown_bar: ProgressBar
var _countdown_label: Label


func _ready() -> void:
	GameState.current_level = 4
	GameState.reset_level_flags()
	AudioManager.play_bgm("lv4_5")

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player) and not player.get("is_dead"):
			player.set_physics_frozen(false)
		if is_instance_valid(stage):
			stage.allow_player_rotation = true
		_virus_active = true
	)
	shell.restart_requested.connect(func() -> void:
		GameState.push_log("已重置当前挑战：%s" % current_room.to_upper())
		_load_challenge(current_room, false)
	)
	add_child(shell)

	_build_virus_countdown_hud()
	var start_room := GameState.pending_sub_room if GameState.pending_sub_room in ["c1", "c2", "c3", "c4", "final"] else "c1"
	GameState.pending_sub_room = ""
	_load_challenge(start_room, true)


func _build_virus_countdown_hud() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 40
	add_child(hud)

	_countdown_panel = PanelContainer.new()
	_countdown_panel.position = Vector2(560, 10)
	_countdown_panel.size = Vector2(800, 44)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.02, 0.04, 0.92)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.2, 0.25, 0.95)
	_countdown_panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	_countdown_panel.add_child(hbox)

	_countdown_label = Label.new()
	_countdown_label.text = "⚠ 病毒强制旋转倒计时: 2.5s"
	_countdown_label.custom_minimum_size = Vector2(280, 0)
	_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_countdown_label.add_theme_font_size_override("font_size", 18)
	hbox.add_child(_countdown_label)

	_countdown_bar = ProgressBar.new()
	_countdown_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_countdown_bar.max_value = VIRUS_ROTATE_INTERVAL
	_countdown_bar.value = VIRUS_ROTATE_INTERVAL
	_countdown_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.16, 0.22, 1.0)
	_countdown_bar.add_theme_stylebox_override("fill", fill)
	hbox.add_child(_countdown_bar)

	hud.add_child(_countdown_panel)


func _process(delta: float) -> void:
	if not _virus_active or get_tree().paused:
		return
	if not is_instance_valid(stage) or stage.is_rotating:
		return
	if is_instance_valid(player) and player.get("is_dead"):
		return

	_virus_timer -= delta
	_countdown_bar.value = maxf(0.0, _virus_timer)
	_countdown_label.text = "⚠ 病毒强制旋转倒计时: %.1fs" % maxf(0.0, _virus_timer)

	if _virus_timer <= 0.55 and not _warned_this_cycle:
		_warned_this_cycle = true
		AudioManager.play_sfx("ui_click", 0.18)
		_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))

	if _virus_timer <= 0.0:
		_virus_timer = VIRUS_ROTATE_INTERVAL
		_warned_this_cycle = false
		_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		stage.rotate_clockwise()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and not get_tree().paused and not shell.is_dialogue_open():
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("ui_click")
		GameState.push_log("已重置当前挑战：%s" % current_room.to_upper())
		_load_challenge(current_room, false)


func _psd_rect_to_stage(x1: float, y1: float, x2: float, y2: float) -> Rect2:
	return Rect2(Vector2((x1 - 512.0) * S, (y1 - 512.0) * S), Vector2((x2 - x1) * S, (y2 - y1) * S))


func _add_collider(parent: Node, center: Vector2, sz: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = center
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = sz
	sh.shape = rc
	body.add_child(sh)
	parent.add_child(body)
	return body


func _add_full_sprite(parent: Node, tex_path: String) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(tex_path)
	sp.scale = Vector2(S, S)
	parent.add_child(sp)
	return sp


func _load_challenge(room_id: String, show_intro: bool) -> void:
	current_room = room_id
	GameState.current_sub_room = "lv4_" + room_id
	_virus_active = false
	_virus_timer = VIRUS_ROTATE_INTERVAL
	_warned_this_cycle = false
	_countdown_panel.visible = true

	if is_instance_valid(stage):
		stage.queue_free()
		await get_tree().process_frame

	stage = RotationStage.new()
	stage.position = Vector2(960, 540)
	stage.rotation = 0.0
	stage.rotation_steps = 0
	# Every challenge (C1-C4 & FINAL) shows its story dialogue on first entry (show_intro = true)!
	stage.allow_player_rotation = not show_intro
	shell.set_rotation_angle(0)
	stage.rotation_finished.connect(func(steps: int) -> void:
		shell.set_rotation_angle(steps)
	)
	add_child(stage)

	# Outer solid containment walls
	var inner := _psd_rect_to_stage(64, 64, 960, 960)
	var t := 48.0
	_add_collider(stage, Vector2(inner.get_center().x, inner.end.y + t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.get_center().x, inner.position.y - t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(stage, Vector2(inner.position.x - t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))
	_add_collider(stage, Vector2(inner.end.x + t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))

	match room_id:
		"c1":
			_build_c1(show_intro)
		"c2":
			_build_c2(show_intro)
		"c3":
			_build_c3(show_intro)
		"c4":
			_build_c4(show_intro)
		"final":
			_build_final(show_intro)


func _add_red_border_killzones() -> void:
	# 4 deadly red laser rails lining the inner borders of C1-C4
	for r_pts in [
		[64, 64, 960, 86],     # top
		[64, 938, 960, 960],   # bottom
		[64, 64, 88, 960],     # left
		[934, 64, 960, 960],   # right
	]:
		var r := _psd_rect_to_stage(r_pts[0], r_pts[1], r_pts[2], r_pts[3])
		var area := Area2D.new()
		area.position = r.get_center()
		var sh := CollisionShape2D.new()
		var rc := RectangleShape2D.new()
		rc.size = r.size
		sh.shape = rc
		area.add_child(sh)
		area.body_entered.connect(func(b: Node2D) -> void:
			if (b is Player or b is MagnetPlayer) and not b.get("is_dead"):
				b.die()
		)
		stage.add_child(area)


func _make_touch_switch(tex_path: String, x1: float, y1: float, x2: float, y2: float, on_touch: Callable) -> void:
	var sp := _add_full_sprite(stage, tex_path)
	var r := _psd_rect_to_stage(x1, y1, x2, y2)
	var area := Area2D.new()
	area.position = r.get_center()
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = r.size + Vector2(16, 16)
	sh.shape = rc
	area.add_child(sh)
	var triggered := false
	area.body_entered.connect(func(b: Node2D) -> void:
		if not triggered and b is Player and not b.is_dead:
			triggered = true
			sp.modulate = Color(0.5, 1.3, 0.7, 0.75)
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.45, 0.22)
			on_touch.call()
	)
	stage.add_child(area)


func _make_touch_folder(unlocked_tex: String, locked_tex: String, x1: float, y1: float, x2: float, y2: float, next_room: String) -> Dictionary:
	var sp_unlock := _add_full_sprite(stage, unlocked_tex)
	sp_unlock.visible = false
	var sp_lock: Sprite2D = null
	if locked_tex != "":
		sp_lock = _add_full_sprite(stage, locked_tex)
	else:
		sp_unlock.visible = true
		sp_unlock.modulate = Color(0.45, 0.45, 0.5, 0.55)

	var r := _psd_rect_to_stage(x1, y1, x2, y2)
	var state := {"unlocked": false}
	var area := Area2D.new()
	area.position = r.get_center()
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = r.size + Vector2(18, 18)
	sh.shape = rc
	area.add_child(sh)
	area.body_entered.connect(func(b: Node2D) -> void:
		if state["unlocked"] and b is Player and not b.is_dead:
			state["unlocked"] = false
			AudioManager.play_sfx("clear")
			GameState.request_glitch(0.65, 0.28)
			GameState.push_log("进入下一个挑战：%s" % next_room.to_upper())
			_load_challenge(next_room, true)
	)
	stage.add_child(area)

	var unlock_fn := func() -> void:
		state["unlocked"] = true
		if sp_lock:
			sp_lock.visible = false
		sp_unlock.visible = true
		sp_unlock.modulate = Color(1.2, 1.3, 1.1, 1.0)
	return {"unlock": unlock_fn}


func _spawn_player_at(psd_x: float, psd_y: float) -> void:
	player = Player.new()
	player.max_jumps = 1
	player.can_cling_walls = false
	player.position = Vector2((psd_x - 512.0) * S, (psd_y - 512.0) * S)
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(42, 52)
	col.shape = rect
	player.add_child(col)
	player.died.connect(func() -> void:
		_virus_active = false
		GameState.push_log("[病毒拦截] 触碰红光/病毒！正在重置挑战 %s..." % current_room.to_upper())
		await get_tree().create_timer(0.45).timeout
		_load_challenge(current_room, false)
	)
	stage.add_child(player)


# ==============================================================================
# C1: Patrol Viruses + Blue Switch
# ==============================================================================
func _build_c1(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv4_c1/"
	_add_full_sprite(stage, dir + "bg_only.png")
	_add_full_sprite(stage, dir + "layer_08.png")
	_add_red_border_killzones()

	# 5 Blue XP Title-Bar platforms
	for b in [
		[407, 837, 606, 882],  # bottom spawn bar
		[259, 704, 458, 748],  # mid-left bar
		[430, 571, 629, 616],  # center bar
		[602, 453, 801, 497],  # mid-right bar
		[424, 333, 623, 377],  # top bar
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# 2 Patrol Viruses
	var v1 := PatrolVirus.new()
	v1.setup(load(dir + "enemy_bot.png"), S, _psd_rect_to_stage(280, 675, 290, 685).get_center(), _psd_rect_to_stage(435, 675, 445, 685).get_center(), Vector2(48, 48))
	stage.add_child(v1)
	var v2 := PatrolVirus.new()
	v2.setup(load(dir + "enemy_top.png"), S, _psd_rect_to_stage(625, 425, 635, 435).get_center(), _psd_rect_to_stage(780, 425, 790, 435).get_center(), Vector2(48, 48))
	stage.add_child(v2)

	var folder := _make_touch_folder(dir + "layer_03.png", dir + "layer_04.png", 475, 82, 563, 159, "c2")
	_make_touch_switch(dir + "layer_05.png", 487, 280, 558, 344, func() -> void:
		folder["unlock"].call()
		GameState.push_log("C1 蓝色开关已触发！顶部文件夹已解锁！")
	)

	_spawn_player_at(505, 800)
	GameState.set_objective("挑战 1/4：病毒每 2.5 秒自动旋转，主动按 [SPACE] 与病毒抢夺旋转节奏，触碰顶部【蓝色开关】解锁文件夹")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "panda", "text": "偶们追到这里了……"},
			{"speaker": "panda", "text": "这里的污染更严重了，看来核心就在附近"},
			{"speaker": "panda", "text": "它们会控制场景旋转，务必小心！"},
			{"speaker": "panda", "text": "继续解锁文件夹吧！躲开那些病毒！"}
		])
	else:
		_virus_active = true


# ==============================================================================
# C2: Corrupted Error Platforms (1.2s vanish / 2.0s restore)
# ==============================================================================
func _build_c2(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv4_c2/"
	_add_full_sprite(stage, dir + "bg_only.png")
	_add_full_sprite(stage, dir + "layer_09.png")
	_add_red_border_killzones()

	# 3 Blue XP Title-Bar platforms
	for b in [
		[407, 83, 606, 128],   # top bar
		[317, 341, 516, 386],  # mid-left bar
		[338, 630, 537, 674],  # bottom-mid bar
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# 2 Error Corrupted Platforms
	for eb in [
		["layer_03.png", 537, 222, 735, 280],
		["layer_04.png", 560, 479, 758, 536],
	]:
		var cp := CorruptedPlatform.new()
		cp.setup(load(dir + eb[0]), S, _psd_rect_to_stage(eb[1], eb[2], eb[3], eb[4]), true)
		stage.add_child(cp)

	# 1 Patrol Virus under mid-left bar
	var v1 := PatrolVirus.new()
	v1.setup(load(dir + "enemy_mid.png"), S, _psd_rect_to_stage(335, 410, 345, 420).get_center(), _psd_rect_to_stage(495, 410, 505, 420).get_center(), Vector2(46, 46))
	stage.add_child(v1)

	var folder := _make_touch_folder(dir + "layer_05.png", dir + "layer_06.png", 465, 857, 553, 934, "c3")
	_make_touch_switch(dir + "layer_07.png", 407, 661, 478, 725, func() -> void:
		folder["unlock"].call()
		GameState.push_log("C2 蓝色开关已触发！底部文件夹已解锁！")
	)

	# Start C2 rotated 180° so the top black/XP bar [407, 83, 606, 128] is the bottom spawn platform!
	stage.rotation = PI
	stage.rotation_steps = 2
	shell.set_rotation_angle(2)
	_spawn_player_at(506, 162)
	player.rotation = -stage.rotation
	GameState.set_objective("挑战 2/4：把握【Error 受污染平台】3 秒消失时机，触碰蓝色开关解锁文件夹")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "panda", "text": "！！不好"},
			{"speaker": "panda", "text": "偶们好像被发现了，病毒在阻碍我们"},
			{"speaker": "panda", "text": "它们设了陷阱，小心这里被污染的平台"}
		])
	else:
		_virus_active = true


# ==============================================================================
# C3: Scanning Laser + Green Hidden Platforms
# ==============================================================================
func _build_c3(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv4_c3/"
	_add_full_sprite(stage, dir + "bg_only.png")
	_add_full_sprite(stage, dir + "layer_06.png")
	_add_red_border_killzones()

	# Blue XP Title-Bar platforms
	for b in [
		[412, 884, 611, 929],  # bottom spawn bar
		[566, 720, 774, 765],  # lower-right horizontal bar
		[729, 524, 774, 722],  # lower-right vertical bar
		[566, 297, 774, 342],  # upper-right horizontal bar
		[566, 297, 611, 450],  # upper-right vertical bar
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		_add_collider(stage, r.get_center(), r.size)

	# 4 Widened Green Hidden Platforms (9-slice pixel art, widened to block the red shortcut!)
	var green_root := Node2D.new()
	green_root.visible = false
	stage.add_child(green_root)
	var plat_tex: Texture2D = load("res://assets/levels/lv3_in1/platform_9slice.png")
	var green_cols: Array[CollisionShape2D] = []
	for gb in [
		[392, 486, 578, 531],  # flush against right vertical blue pillar -> blocks red drop!
		[206, 374, 388, 419],  # widened
		[276, 272, 456, 317],  # widened
		[372, 170, 572, 215],  # widened across bottom corridor -> forces green S-route!
	]:
		var r := _psd_rect_to_stage(gb[0], gb[1], gb[2], gb[3])
		var np := NinePatchRect.new()
		np.texture = plat_tex
		np.position = r.position
		np.size = r.size
		np.patch_margin_left = 10
		np.patch_margin_top = 10
		np.patch_margin_right = 10
		np.patch_margin_bottom = 10
		np.modulate = Color(0.28, 0.95, 0.32, 1.0)
		np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		green_root.add_child(np)
		var body := _add_collider(stage, r.get_center(), r.size)
		var cs := body.get_child(0) as CollisionShape2D
		cs.disabled = true
		green_cols.append(cs)

	var folder := _make_touch_folder(dir + "layer_05.png", "", 477, 80, 565, 157, "c4")
	_make_touch_switch(dir + "layer_03.png", 619, 331, 690, 395, func() -> void:
		green_root.visible = true
		for cs in green_cols:
			cs.set_deferred("disabled", false)
		folder["unlock"].call()
		GameState.push_log("C3 绿色开关已触发！左侧隐藏绿色通道与顶部文件夹已解锁！")
	)

	# Stage-mounted Scanning Laser
	var laser := ScanningLaser.new()
	laser.min_x = -400.0
	laser.max_x = 400.0
	laser.emitter_y = -410.0
	laser.max_length = 820.0
	laser.sweep_speed = 135.0
	stage.add_child(laser)

	_spawn_player_at(510, 845)
	GameState.set_objective("挑战 3/4：躲避扫描红光，触碰右侧【绿色开关】揭开隐藏道路并进入文件夹")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "panda", "text": "这一层也有防火墙的扫描"},
			{"speaker": "panda", "text": "而且上面没路了…先过去试试吧"}
		])
	else:
		_virus_active = true


# ==============================================================================
# C4: Combined Gauntlet (Enemies + Error Platforms + Laser + Dual Switches)
# ==============================================================================
func _build_c4(show_intro: bool) -> void:
	var dir := "res://assets/levels/lv4_c4/"
	# Use clean final_bg so shifted red-circle platforms never leave old ghosts behind!
	_add_full_sprite(stage, "res://assets/levels/lv4_c1/final_bg.png")
	for fn in ["layer_14.png", "layer_15.png", "layer_16.png", "layer_17.png"]:
		_add_full_sprite(stage, dir + fn)
	_add_red_border_killzones()

	# Red-circle middle section shifted further down (+50px) while bottom spawn bar stays clear of bottom laser!
	const RX := 55.0
	const RY := 45.0
	const MY := 95.0  # middle group Y offset (RY + 50)
	var red_shift := Vector2(RX * S, RY * S)
	var mid_shift := Vector2(RX * S, MY * S)

	# 2 Base Blue XP Title Bars (9-slice, zero stretch)
	var xp_tex: Texture2D = load("res://assets/levels/lv4_c1/xp_bar.png")
	for b in [
		[514 + RX, 822 + RY, 682 + RX, 863 + RY, false],  # bottom spawn bar
		[651 + RX, 514 + MY, 692 + RX, 658 + MY, true],   # right vertical bar (shifted down +50)
	]:
		var r := _psd_rect_to_stage(b[0], b[1], b[2], b[3])
		var is_vert: bool = b[4]
		var holder := Node2D.new()
		holder.position = r.get_center()
		if is_vert:
			holder.rotation = PI * 0.5
		var np := NinePatchRect.new()
		np.texture = xp_tex
		var blen := r.size.y if is_vert else r.size.x
		var bh := r.size.x if is_vert else r.size.y
		np.position = Vector2(-blen * 0.5, -bh * 0.5)
		np.size = Vector2(blen, bh)
		np.patch_margin_left = 10
		np.patch_margin_top = 5
		np.patch_margin_right = 112
		np.patch_margin_bottom = 5
		np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(np)
		stage.add_child(holder)
		_add_collider(stage, r.get_center(), r.size)

	# Always-active Blue Error platforms (layer_03 stays at RY, layer_04 moves down with middle group MY!)
	for eb in [
		["layer_03.png", 730, 653, 782, 810, RY, red_shift],
		["layer_04.png", 565, 390, 610, 521, MY, mid_shift],
	]:
		var cp := CorruptedPlatform.new()
		var oy: float = eb[5]
		cp.setup(load(dir + eb[0]), S, _psd_rect_to_stage(eb[1] + RX, eb[2] + oy, eb[3] + RX, eb[4] + oy), true)
		cp._sprite.position += eb[6]
		stage.add_child(cp)

	# Green-switch hidden group: layer_05 (2 green bars) + layer_06 (green Error platform), shifted down to MY!
	var green_sp := _add_full_sprite(stage, dir + "layer_05.png")
	green_sp.position += mid_shift
	green_sp.visible = false
	var green_cols: Array[CollisionShape2D] = []
	for gb in [
		[452 + RX, 350 + MY, 565 + RX, 392 + MY],
		[411 + RX, 390 + MY, 454 + RX, 504 + MY],
	]:
		var r := _psd_rect_to_stage(gb[0], gb[1], gb[2], gb[3])
		var body := _add_collider(stage, r.get_center(), r.size)
		var cs := body.get_child(0) as CollisionShape2D
		cs.disabled = true
		green_cols.append(cs)
	var green_err := CorruptedPlatform.new()
	green_err.setup(load(dir + "layer_06.png"), S, _psd_rect_to_stage(329 + RX, 594 + MY, 485 + RX, 647 + MY), false)
	green_err._sprite.position += mid_shift
	stage.add_child(green_err)

	# Green-circle group: 4 widened 9-slice cyan platforms (bottom two shifted down +50 with red circle!)
	var cyan_root := Node2D.new()
	cyan_root.visible = false
	stage.add_child(cyan_root)
	var plat_tex_c4: Texture2D = load("res://assets/levels/lv3_in1/platform_9slice.png")
	var cyan_cols: Array[CollisionShape2D] = []
	for cb in [
		[105, 610, 325, 652],  # lower-left (shifted down +50)
		[275, 445, 465, 485],  # mid-right (shifted down +50)
		[115, 240, 305, 280],  # upper-left
		[315, 118, 505, 158],  # top-right
	]:
		var r := _psd_rect_to_stage(cb[0], cb[1], cb[2], cb[3])
		var np := NinePatchRect.new()
		np.texture = plat_tex_c4
		np.position = r.position
		np.size = r.size
		np.patch_margin_left = 10
		np.patch_margin_top = 10
		np.patch_margin_right = 10
		np.patch_margin_bottom = 10
		np.modulate = Color(0.16, 0.88, 0.86, 1.0)
		np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cyan_root.add_child(np)
		var body := _add_collider(stage, r.get_center(), r.size)
		var cs := body.get_child(0) as CollisionShape2D
		cs.disabled = true
		cyan_cols.append(cs)

	var cyan_viruses: Array[PatrolVirus] = []
	for vd in [
		["enemy_1.png", 130, 590, 300, 590],  # hugs cb[0] top
		["enemy_2.png", 140, 298, 280, 298],  # hugs cb[2] underside
		["enemy_3.png", 340, 176, 480, 176],  # hugs cb[3] underside
	]:
		var pv := PatrolVirus.new()
		pv.setup(load(dir + vd[0]), S, _psd_rect_to_stage(vd[1], vd[2], vd[1]+8, vd[2]+8).get_center(), _psd_rect_to_stage(vd[3], vd[4], vd[3]+8, vd[4]+8).get_center(), Vector2(40, 40), false)
		stage.add_child(pv)
		cyan_viruses.append(pv)

	var folder := _make_touch_folder(dir + "layer_10.png", "", 477, 78, 565, 156, "final")

	# Second switch (Cyan switch above cb[1], shifted down +50!)
	var csw_rect := _psd_rect_to_stage(335, 370, 403, 440)
	var csw_sp := Sprite2D.new()
	csw_sp.texture = load(dir + "cyan_switch.png")
	csw_sp.position = csw_rect.get_center()
	csw_sp.scale = Vector2(S, S)
	csw_sp.visible = false
	stage.add_child(csw_sp)
	var csw_area := Area2D.new()
	csw_area.position = csw_rect.get_center()
	var csw_sh := CollisionShape2D.new()
	var csw_rc := RectangleShape2D.new()
	csw_rc.size = csw_rect.size + Vector2(18, 18)
	csw_sh.shape = csw_rc
	csw_area.add_child(csw_sh)
	var csw_state := {"revealed": false, "done": false}
	csw_area.body_entered.connect(func(b: Node2D) -> void:
		if csw_state["revealed"] and not csw_state["done"] and b is Player and not b.is_dead:
			csw_state["done"] = true
			csw_sp.modulate = Color(0.5, 1.4, 0.7, 0.85)
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.5, 0.25)
			folder["unlock"].call()
			GameState.push_log("C4 第二个开关（青色）激活！最终核心出口文件夹已解锁！")
	)
	stage.add_child(csw_area)

	# First switch (Green switch, layer_07, shifted down with middle group MY!)
	var gsw_sp := _add_full_sprite(stage, dir + "layer_07.png")
	gsw_sp.position += mid_shift
	var gsw_rect := _psd_rect_to_stage(593 + RX, 563 + MY, 659 + RX, 625 + MY)
	var gsw_area := Area2D.new()
	gsw_area.position = gsw_rect.get_center()
	var gsw_sh := CollisionShape2D.new()
	var gsw_rc := RectangleShape2D.new()
	gsw_rc.size = gsw_rect.size + Vector2(16, 16)
	gsw_sh.shape = gsw_rc
	gsw_area.add_child(gsw_sh)
	var gsw_done := {"val": false}
	gsw_area.body_entered.connect(func(b: Node2D) -> void:
		if not gsw_done["val"] and b is Player and not b.is_dead:
			gsw_done["val"] = true
			gsw_sp.modulate = Color(0.5, 1.4, 0.7, 0.85)
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.5, 0.25)
			green_sp.visible = true
			for cs in green_cols:
				cs.set_deferred("disabled", false)
			green_err.set_revealed(true)
			cyan_root.visible = true
			for cs in cyan_cols:
				cs.set_deferred("disabled", false)
			for pv in cyan_viruses:
				pv.set_revealed(true)
			csw_state["revealed"] = true
			csw_sp.visible = true
			GameState.push_log("C4 第一个开关激活！全部隐藏平台、巡逻病毒与第二个开关已浮现！")
	)
	stage.add_child(gsw_area)

	var laser := ScanningLaser.new()
	laser.min_x = -400.0
	laser.max_x = 400.0
	laser.emitter_y = -410.0
	laser.max_length = 820.0
	laser.sweep_speed = 135.0
	stage.add_child(laser)

	_spawn_player_at(590 + RX, 785 + RY)
	GameState.set_objective("挑战 4/4（终极考验）：依次触发【绿色开关】与【青色开关】，突破所有阻碍直抵病毒核心！")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "panda", "text": "呼呼…终于到这里了"},
			{"speaker": "panda", "text": "没猜错这里就是最后一层防线了"},
			{"speaker": "panda", "text": "只差一步了！加快脚步！"}
		])
	else:
		_virus_active = true


# ==============================================================================
# FINAL: 解锁磁吸墙体 + 蓄力弹射穿透病毒核心 3 次（对照 GDD Lv.4 FINAL 图）
# ==============================================================================
func _build_final(show_intro: bool = true) -> void:
	_add_full_sprite(stage, "res://assets/levels/lv4_c1/final_bg.png")
	_add_full_sprite(stage, "res://assets/levels/lv4_c1/layer_08.png")
	_add_red_border_killzones()

	var solid_rects: Array[Rect2] = []
	var one_way_rects: Array[Rect2] = []
	var magnet_list: Array[Dictionary] = []

	# 4 Magnet Walls surrounding the central CORE using 9-Slice XP Blue Title-Bar (ZERO button stretch!)
	var xp_bar_tex: Texture2D = load("res://assets/levels/lv4_c1/xp_bar.png")
	var wall_specs := [
		["FIN_TOP", _psd_rect_to_stage(286, 126, 738, 174), false],
		["FIN_BOT", _psd_rect_to_stage(286, 850, 738, 898), false],
		["FIN_L",   _psd_rect_to_stage(126, 286, 174, 738), true],
		["FIN_R",   _psd_rect_to_stage(850, 286, 898, 738), true],
	]
	for ws in wall_specs:
		var wid: String = ws[0]
		var wr: Rect2 = ws[1]
		var is_vert: bool = ws[2]
		_add_collider(stage, wr.get_center(), wr.size)
		one_way_rects.append(wr)

		var holder := Node2D.new()
		holder.position = wr.get_center()
		if is_vert:
			holder.rotation = PI * 0.5
		var np := NinePatchRect.new()
		np.texture = xp_bar_tex
		var bar_len := wr.size.y if is_vert else wr.size.x
		var bar_h := wr.size.x if is_vert else wr.size.y
		np.position = Vector2(-bar_len * 0.5, -bar_h * 0.5)
		np.size = Vector2(bar_len, bar_h)
		# Keep right-side [_][□][X] buttons 100% 1:1 unstretched; only stretch the smooth blue bar!
		np.patch_margin_left = 10
		np.patch_margin_top = 6
		np.patch_margin_right = 112
		np.patch_margin_bottom = 6
		np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(np)
		stage.add_child(holder)

		magnet_list.append({"id": wid, "rect": wr, "powered": true, "panel": holder})

	# 4 Patrolling Red-Black Viruses flush-hugging the inner surfaces of the 4 XP bars (zero floating gap!)
	var final_viruses: Array[PatrolVirus] = []
	for vd in [
		[320, 198, 704, 198, 110.0, 0.10],  # flush under FIN_TOP (y=174)
		[320, 826, 704, 826, 110.0, 0.95],  # flush on top of FIN_BOT (y=850)
		[198, 320, 198, 704, 110.0, 0.90],  # flush against FIN_L right (x=174)
		[826, 704, 826, 320, 110.0, 0.90],  # flush against FIN_R left (x=850)
	]:
		var pv := PatrolVirus.new()
		pv.patrol_speed = vd[4]
		var pa := _psd_rect_to_stage(vd[0], vd[1], vd[0] + 8, vd[1] + 8).get_center()
		var pb := _psd_rect_to_stage(vd[2], vd[3], vd[2] + 8, vd[3] + 8).get_center()
		pv.setup(
			load("res://assets/levels/lv4_c1/enemy_top.png"),
			0.75,
			pa,
			pb,
			Vector2(42, 42)
		)
		pv._t = vd[5]
		pv.position = pa.lerp(pb, vd[5])
		stage.add_child(pv)
		final_viruses.append(pv)

	# Central 3-State Virus Core using REAL GDD art assets (core_infected -> core_damaged -> core_purified)!
	var tex_boss: Texture2D = load("res://assets/levels/lv4_c1/boss_core_psd.png")

	var core_root := Node2D.new()
	core_root.position = Vector2.ZERO
	core_root.add_to_group("keep_upright")  # Core & HP badge always stay upright when stage rotates!
	stage.add_child(core_root)

	var core_sp := Sprite2D.new()
	core_sp.texture = tex_boss
	var core_sc := 268.0 / maxf(tex_boss.get_width(), 1.0)
	core_sp.scale = Vector2(core_sc, core_sc)
	core_root.add_child(core_sp)

	var hp_badge := PanelContainer.new()
	hp_badge.position = Vector2(-72, 132)
	hp_badge.size = Vector2(144, 34)
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.08, 0.04, 0.08, 0.88)
	hsb.border_width_left = 2
	hsb.border_width_top = 2
	hsb.border_width_right = 2
	hsb.border_width_bottom = 2
	hsb.border_color = Color(1.0, 0.35, 0.38)
	hp_badge.add_theme_stylebox_override("panel", hsb)
	var core_lbl := Label.new()
	core_lbl.text = "CORE HP: 5 / 5"
	core_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	core_lbl.add_theme_font_size_override("font_size", 18)
	core_lbl.add_theme_color_override("font_color", Color.WHITE)
	hp_badge.add_child(core_lbl)
	core_root.add_child(hp_badge)

	var aura := CPUParticles2D.new()
	aura.amount = 24
	aura.lifetime = 0.8
	aura.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	aura.emission_sphere_radius = 108.0
	aura.gravity = Vector2(0, -30)
	aura.scale_amount_min = 4.0
	aura.scale_amount_max = 8.0
	aura.color = Color(1.0, 0.2, 0.28, 0.85)
	core_root.add_child(aura)

	var core_hp := {"val": 5, "invuln": false, "done": false}
	var core_area := Area2D.new()
	var csh := CollisionShape2D.new()
	var crc := CircleShape2D.new()
	crc.radius = 112.0
	csh.shape = crc
	core_area.add_child(csh)
	core_area.body_entered.connect(func(b: Node2D) -> void:
		if core_hp["done"] or core_hp["invuln"]:
			return
		if b is MagnetPlayer and not b.is_dead:
			if b.state != MagnetPlayer.MoveState.LAUNCHING:
				GameState.push_log("提示：贴近四周青色墙体按住 [E] 蓄力，松手【弹射穿过核心】才能造成伤害！")
				return
			core_hp["invuln"] = true
			core_hp["val"] -= 1
			AudioManager.play_sfx("clear", 0.15)
			GameState.request_glitch(0.85, 0.32)
			if core_hp["val"] > 0:
				core_lbl.text = "CORE HP: %d / 5" % core_hp["val"]
				hsb.border_color = Color(1.0, 0.72, 0.22)
				GameState.push_log("蓄力弹射贯穿病毒核心！剩余耐久：%d / 5" % core_hp["val"])
				var ftw := core_sp.create_tween().set_loops(12)
				ftw.tween_property(core_sp, "modulate", Color(1.8, 1.8, 1.8, 0.55), 0.08)
				ftw.tween_property(core_sp, "modulate", Color(1.0, 1.0, 1.0, 0.95), 0.08)
				await get_tree().create_timer(2.0).timeout
				if is_instance_valid(core_sp) and not core_hp["done"]:
					if ftw and ftw.is_valid():
						ftw.kill()
					core_sp.modulate = Color.WHITE
					core_hp["invuln"] = false
			else:
				core_hp["done"] = true
				_virus_active = false
				SaveManager.unlock_level(5)
				core_sp.modulate = Color(0.65, 1.35, 0.95, 0.92)
				hsb.border_color = Color(0.25, 1.0, 0.55)
				aura.color = Color(0.25, 1.0, 0.55, 0.95)
				core_lbl.text = "PURIFIED! 100%"
				b.set_physics_frozen(true)
				GameState.push_log("病毒核心彻底净化！空间翻转场正在瓦解，前往第五关……")
				shell.dialogue_finished.connect(func() -> void:
					GameState.play_datamosh_transition("res://scenes/levels/level_5.tscn")
				, CONNECT_ONE_SHOT)
				shell.show_dialogue([
					{"speaker": "system", "text": "[病毒核心已清除 // CORE PURIFIED]\n强制旋转劫持解除！系统隔离区入口已开启！"},
					{"speaker": "panda", "text": "刚刚觉醒的【磁吸墙体 + 蓄力弹射】太强了！\n带着这套磁吸协议杀进最后一关，清理残留文件、恢复管理员权限并完成身份认证！"}
				])
	)
	core_root.add_child(core_area)

	# Spawn MagnetPlayer safely on left-center of bottom Magnet Wall (far from right-corner virus!)
	var mp := MagnetPlayer.new()
	mp.configure_grid(STAGE_SIZE / 34.0)
	mp.attach_action = "interact"  # Space = manual 90° rotate, E = wall attach & charge launch!
	mp.allow_bottom_attach = true  # 4-wall rotated arena allows ceiling/bottom wall attach!
	mp.position = _psd_rect_to_stage(418, 780, 442, 810).get_center()
	mp.set_level_geometry(magnet_list, one_way_rects, solid_rects)
	mp.died.connect(func() -> void:
		_virus_active = false
		GameState.push_log("[核心反击] 熊猫卫士受损！正在重置最终核心战...")
		await get_tree().create_timer(0.50).timeout
		_load_challenge("final", false)
	)
	stage.add_child(mp)
	player = mp

	shell.set_interact_help("机关交互 / 按 [E] 弹射跳跃")
	GameState.set_objective("最终核心战 (FINAL)：每 2.5s 自动旋转（可按 [SPACE] 抢转），按住 [E] 吸附墙体蓄力弹射穿透核心 5 次！")
	if show_intro:
		mp.set_physics_frozen(true)
		for pv in final_viruses:
			pv.set_physics_frozen(true)
		shell.dialogue_finished.connect(func() -> void:
			for pv in final_viruses:
				if is_instance_valid(pv):
					pv.set_physics_frozen(false)
		, CONNECT_ONE_SHOT)
		shell.show_dialogue([
			{"speaker": "panda", "text": "核心就在那里！"},
			{"speaker": "panda", "text": "就是现在！打碎它！"}
		])
	else:
		_virus_active = true
