extends Node2D

const STAGE_SIZE := 960.0
const GRID_N := 34
const CELL := STAGE_SIZE / float(GRID_N)  # 28.2353 px
const ORIGIN := Vector2(-STAGE_SIZE * 0.5, -STAGE_SIZE * 0.5)
const LV5_DIR := "res://assets/levels/lv5_c2/"

var stage: Node2D
var shell: StageShell
var player: MagnetPlayer
var current_room: String = "c1"  # "c1", "c2", "c3", "c4", "end"
var _victory_layer: CanvasLayer

var _collected_shards: Dictionary = {}  # key -> true (persists across C1-C4)
var _total_shards: int = 8
var _current_magnet_status: String = "待机"

# Dynamic per-frame actors for C3 (moving magnets) & C4 (rising purge laser)
var _moving_magnets: Array[Dictionary] = []
var _purge_active: bool = false
var _purge_y: float = 0.0
var _purge_node: Node2D = null
var _end_security_card: PanelContainer = null
var _purge_speed: float = 1.20 * CELL


func _ready() -> void:
	GameState.current_level = 5
	GameState.reset_level_flags()

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player) and not player.is_dead:
			player.set_physics_frozen(false)
	)
	shell.restart_requested.connect(func() -> void:
		if _victory_layer != null and _victory_layer.visible:
			return
		GameState.push_log("已重置当前区域：%s" % current_room.to_upper())
		_load_sub_room(current_room, false)
	)
	add_child(shell)
	shell.set_magnet_mode_hud("待机", 0, _total_shards)

	var start_room := GameState.pending_sub_room if GameState.pending_sub_room in ["c1", "c2", "c3", "c4", "end"] else "c1"
	GameState.pending_sub_room = ""
	_load_sub_room(start_room, true)


func _cell_rect(gx: int, gy: int, w_cells: int = 1, h_cells: int = 1) -> Rect2:
	return Rect2(
		ORIGIN + Vector2(float(gx) * CELL, float(gy) * CELL),
		Vector2(float(w_cells) * CELL, float(h_cells) * CELL)
	)


func _cell_center(gx: float, gy: float) -> Vector2:
	return ORIGIN + Vector2((gx + 0.5) * CELL, (gy + 0.5) * CELL)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.open(path, FileAccess.READ).get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _physics_process(delta: float) -> void:
	# Update moving magnet rails (C3)
	for mm in _moving_magnets:
		if not is_instance_valid(mm["body"]):
			continue
		mm["t"] += delta
		var phase := 0.5 - 0.5 * cos(mm["t"] * TAU / float(mm["period"]))
		var new_center: Vector2 = mm["p1"].lerp(mm["p2"], phase)
		var old_center: Vector2 = mm["body"].position
		var dpos := new_center - old_center
		mm["body"].position = new_center
		var sz: Vector2 = mm["entry"]["rect"].size
		mm["entry"]["rect"] = Rect2(new_center - sz * 0.5, sz)
		mm["entry"]["delta_pos"] = dpos
		if is_instance_valid(mm["entry"]["panel"]):
			mm["entry"]["panel"].position = new_center - sz * 0.5

	# Update C4 rising firewall purge line
	if _purge_active and is_instance_valid(_purge_node) and is_instance_valid(player) and not player.is_dead:
		_purge_y -= _purge_speed * delta
		_purge_node.position.y = _purge_y
		if player.position.y + player.half_ext >= _purge_y + 4.0:
			_purge_active = false
			player.die()


func _load_sub_room(room_id: String, show_intro: bool) -> void:
	current_room = room_id
	GameState.current_sub_room = "lv5_" + room_id
	_moving_magnets.clear()
	_purge_active = false
	_purge_node = null

	if is_instance_valid(stage):
		stage.queue_free()
		await get_tree().process_frame

	# Level 5 uses stable gravity (NO scene rotation!)
	stage = Node2D.new()
	stage.position = Vector2(960, 540)
	add_child(stage)

	# Continuous 64px-thick seamless outer lock-walls so player can NEVER fall out of ANY edge!
	var lock_t := 64.0
	var half_s := STAGE_SIZE * 0.5
	_add_solid_rect(Rect2(Vector2(-half_s - lock_t, -half_s - lock_t), Vector2(STAGE_SIZE + lock_t * 2.0, lock_t)), false)  # Top seal
	_add_solid_rect(Rect2(Vector2(-half_s - lock_t, half_s - CELL * 0.12), Vector2(STAGE_SIZE + lock_t * 2.0, lock_t)), false)  # Bottom seal
	_add_solid_rect(Rect2(Vector2(-half_s - lock_t, -half_s), Vector2(lock_t, STAGE_SIZE)), false)  # Left seal
	_add_solid_rect(Rect2(Vector2(half_s, -half_s), Vector2(lock_t, STAGE_SIZE)), false)  # Right seal

	match room_id:
		"c1":
			_build_grid_room("res://assets/levels/lv5_data/level5_c1.json", true, show_intro)
		"c2":
			_build_grid_room("res://assets/levels/lv5_data/level5_c2.json", false, show_intro)
		"c3":
			_build_c3(show_intro)
		"c4":
			_build_c4(show_intro)
		"end":
			_build_end()


func _add_solid_rect(r: Rect2, one_way: bool = false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = r.get_center()
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = r.size
	sh.shape = rc
	sh.one_way_collision = one_way
	body.add_child(sh)
	stage.add_child(body)
	return body


func _make_oneway_platform_visual(r: Rect2) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.position = r.position
	np.size = r.size
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if r.size.x >= 135.0:
		np.texture = load("res://assets/levels/lv4_c1/xp_bar.png")
		np.patch_margin_left = 10
		np.patch_margin_top = 5
		np.patch_margin_right = 112
		np.patch_margin_bottom = 5
	else:
		np.texture = load("res://assets/levels/lv3_in1/platform_9slice.png")
		np.patch_margin_left = 8
		np.patch_margin_top = 8
		np.patch_margin_right = 8
		np.patch_margin_bottom = 8
		np.modulate = Color(0.26, 0.56, 1.0, 1.0)
	return np


func _make_border_wall_visual(r: Rect2, tint: Color = Color(0.58, 0.65, 0.76, 0.96)) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.texture = load("res://assets/ui/win98/win_frame.png")
	np.position = r.position
	np.size = r.size
	np.patch_margin_left = 6
	np.patch_margin_top = 6
	np.patch_margin_right = 6
	np.patch_margin_bottom = 6
	np.modulate = tint
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return np


func _make_tile_panel(r: Rect2, bg_col: Color, border_col: Color, border_w: int = 2) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = border_col
	p.add_theme_stylebox_override("panel", sb)
	return p


# ==============================================================================
# DATA-DRIVEN GRID BUILDER FOR C1 (QUARANTINE) AND C2 (USER ACCOUNTS)
# ==============================================================================
func _build_grid_room(json_path: String, is_c1: bool, show_intro: bool) -> void:
	var data := _load_json(json_path)
	var grid: Array = data.get("grid", [])
	var mech: Dictionary = data.get("mechanics", {})

	# 1. Background art
	var bg := Sprite2D.new()
	if is_c1:
		bg.texture = load("res://assets/levels/lv5_quarantine/composite.png")
		bg.modulate = Color(0.52, 0.58, 0.68, 1.0)
	else:
		bg.texture = load(LV5_DIR + "user_accounts_bg.png")
		bg.modulate = Color(0.42, 0.46, 0.54, 1.0)
	var tsz := bg.texture.get_size()
	bg.scale = Vector2(STAGE_SIZE / tsz.x, STAGE_SIZE / tsz.y)
	stage.add_child(bg)

	var solid_rects: Array[Rect2] = []
	var one_way_rects: Array[Rect2] = []

	# 2. Outer 1-cell border X (solid walls, merged into 4 sides for clean physics)
	var top_r := _cell_rect(0, 0, GRID_N, 1)
	var left_r := _cell_rect(0, 0, 1, GRID_N)
	var right_r := _cell_rect(GRID_N - 1, 0, 1, GRID_N)
	for wr in [top_r, left_r, right_r]:
		_add_solid_rect(wr, false)
		solid_rects.append(wr)
		stage.add_child(_make_border_wall_visual(wr))

	# Bottom border row (row 33): split around floor magnet cells 'M' so M pads sit flush!
	var bot_row: String = grid[GRID_N - 1]
	var run_start := -1
	for x in range(GRID_N):
		if bot_row[x] == "X":
			if run_start == -1:
				run_start = x
		else:
			if run_start != -1:
				var br := _cell_rect(run_start, GRID_N - 1, x - run_start, 1)
				_add_solid_rect(br, false)
				solid_rects.append(br)
				stage.add_child(_make_border_wall_visual(br))
				run_start = -1
	if run_start != -1:
		var br := _cell_rect(run_start, GRID_N - 1, GRID_N - run_start, 1)
		_add_solid_rect(br, false)
		solid_rects.append(br)
		stage.add_child(_make_border_wall_visual(br))

	# 3. Blue One-Way Platforms ('P'), merged horizontally per row -> real 9-slice XP bar / pixel art!
	# Auto-seal 1-cell cracks next to left/right outer walls so player NEVER slips down a wall-side crack!
	for y in range(1, GRID_N - 1):
		var row_str: String = grid[y]
		var p_start := -1
		for x in range(1, GRID_N - 1):
			if row_str[x] == "P":
				if p_start == -1:
					p_start = x
			else:
				if p_start != -1:
					var sx := 1 if p_start == 2 else p_start
					var ex := (GRID_N - 1) if x == GRID_N - 2 else x
					var pr := _cell_rect(sx, y, ex - sx, 1)
					_add_solid_rect(pr, true)
					one_way_rects.append(pr)
					stage.add_child(_make_oneway_platform_visual(pr))
					p_start = -1
		if p_start != -1:
			var sx := 1 if p_start == 2 else p_start
			var pr := _cell_rect(sx, y, (GRID_N - 1) - sx, 1)
			_add_solid_rect(pr, true)
			one_way_rects.append(pr)
			stage.add_child(_make_oneway_platform_visual(pr))

	# 4. Magnetic Platforms (M groups from JSON — solid collision always, attachable only when powered!)
	var magnets_dict: Dictionary = mech.get("magnets", {})
	var init_pow: Array = mech.get("initially_powered", [])
	var magnet_list: Array[Dictionary] = []
	var magnet_by_id: Dictionary = {}

	for mid in magnets_dict.keys():
		var cells: Array = magnets_dict[mid]
		var min_x := 999
		var min_y := 999
		var max_x := -1
		var max_y := -1
		for c in cells:
			min_x = mini(min_x, int(c[0]))
			min_y = mini(min_y, int(c[1]))
			max_x = maxi(max_x, int(c[0]))
			max_y = maxi(max_y, int(c[1]))
		var mr := _cell_rect(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
		_add_solid_rect(mr, false)
		# Note: horizontal floor/platform pads also act as landing surfaces for arc preview
		one_way_rects.append(mr)

		var is_pow := init_pow.has(mid)
		var panel := _make_magnet_visual(mr, is_pow)
		stage.add_child(panel)

		var entry := {"id": mid, "rect": mr, "powered": is_pow, "panel": panel}
		magnet_list.append(entry)
		magnet_by_id[mid] = entry

	# 5. Optional Collectible Log Shards ('C')
	for y in range(1, GRID_N - 1):
		var row_str: String = grid[y]
		for x in range(1, GRID_N - 1):
			if row_str[x] == "C":
				var sy := float(y)
				if is_c1 and x == 11 and y == 21:
					sy = 19.5
				_spawn_log_shard("%s_%d_%d" % [current_room, x, y], float(x), sy)

	# 6. Room-specific interactions, state gates & hazards
	if is_c1:
		_build_c1_objects(mech, magnet_by_id)
	else:
		_build_c2_objects(mech, magnet_by_id, one_way_rects)

	# 7. Spawn MagnetPlayer at exact JSON spawn_pos!
	var sp_arr: Array = data.get("meta", {}).get("spawn_pos", [2, 32])
	player = MagnetPlayer.new()
	player.configure_grid(CELL)
	player.position = _cell_center(float(sp_arr[0]), float(sp_arr[1]))
	player.set_level_geometry(magnet_list, one_way_rects, solid_rects)
	player.magnet_status_changed.connect(func(st: String) -> void:
		_current_magnet_status = st
		shell.set_magnet_mode_hud(st, _collected_shards.size(), _total_shards)
	)
	player.died.connect(func() -> void:
		GameState.push_log("[警告] 触发危险！正在重置当前房间 %s..." % current_room.to_upper())
		await get_tree().create_timer(0.45).timeout
		_load_sub_room(current_room, false)
	)
	stage.add_child(player)
	shell.set_magnet_mode_hud("待机", _collected_shards.size(), _total_shards)

	if show_intro:
		player.set_physics_frozen(true)
		if is_c1:
			GameState.set_objective("隔离区（无旋转）：贴近青色磁吸平台按住 [E] 吸附蓄力并松手弹射，靠近残留 FILE 按 [E] 删除")
			shell.show_dialogue([
				{"speaker": "system", "text": "[翻转场解除] 病毒核心已被破坏，逆转协议失效，世界恢复稳定重力！"},
				{"speaker": "panda", "text": "不能再旋转场景了，但我的【磁吸协议】上线了！\n贴近青色磁吸平台按住 [E] 吸附蓄力，松手沿表面法线弹射，空中按住 [E] 还能接力吸附下一块！"},
				{"speaker": "panda", "text": "这一关零致死，先练熟上弹、平弹和空中接力，把 3 份红色病毒残留 FILE 全部清掉！"}
			])
		else:
			GameState.set_objective("权限控制中心：结合磁吸与悬停躲避受污染平台/扫描光束/病毒，依次触碰 R、W、X 权限开关")
			shell.show_dialogue([
				{"speaker": "system", "text": "[权限控制中心] 管理员的 读(R) / 写(W) / 执行(X) 三项权限已被吊销。"},
				{"speaker": "panda", "text": "小心三道考验：蓄力过半越过红色污染平台、挂在磁吸条上【悬停】等红光扫过、再控制蓄力避开顶部巡逻病毒！"}
			])


func _make_magnet_visual(r: Rect2, powered: bool) -> Control:
	var np := NinePatchRect.new()
	np.texture = load("res://assets/levels/lv3_in1/platform_9slice.png")
	np.position = r.position
	np.size = r.size
	np.patch_margin_left = 8
	np.patch_margin_top = 8
	np.patch_margin_right = 8
	np.patch_margin_bottom = 8
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_magnet_style(np, powered)

	# Inner crisp magnet stripes (U-pole / chevron bars)
	var is_vert := r.size.y > r.size.x
	var stripe_count := maxi(1, int((r.size.y if is_vert else r.size.x) / CELL))
	for i in range(stripe_count):
		var stripe := ColorRect.new()
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_vert:
			stripe.position = Vector2(6, float(i) * CELL + CELL * 0.35)
			stripe.size = Vector2(maxf(4.0, r.size.x - 12.0), 4)
		else:
			stripe.position = Vector2(float(i) * CELL + CELL * 0.35, 6)
			stripe.size = Vector2(4, maxf(4.0, r.size.y - 12.0))
		stripe.color = Color(1.0, 1.0, 1.0, 0.62)
		np.add_child(stripe)
	return np


func _apply_magnet_style(p: Control, powered: bool) -> void:
	if powered:
		p.modulate = Color(0.38, 0.96, 1.0, 1.0)
	else:
		p.modulate = Color(0.46, 0.50, 0.56, 0.88)


func _power_magnet(entry: Dictionary) -> void:
	if entry["powered"]:
		return
	entry["powered"] = true
	var p: Control = entry["panel"]
	_apply_magnet_style(p, true)
	# 0.3s bright cyan activation pulse (design.md §8.9)
	p.modulate = Color(1.8, 2.0, 2.0, 1.0)
	var tw := create_tween()
	tw.tween_property(p, "modulate", Color.WHITE, 0.32).set_trans(Tween.TRANS_CUBIC)


func _spawn_log_shard(shard_key: String, gx: float, gy: float) -> void:
	if _collected_shards.has(shard_key):
		return
	var pos := _cell_center(gx, gy)
	var panel := Panel.new()
	panel.position = pos - Vector2(13, 13)
	panel.size = Vector2(26, 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.86, 0.22, 0.96)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color.WHITE
	sb.shadow_color = Color(1.0, 0.82, 0.15, 0.55)
	sb.shadow_size = 5
	panel.add_theme_stylebox_override("panel", sb)
	stage.add_child(panel)

	# Bind looping tween directly to `panel` so freeing `panel` can NEVER hang Godot's Tween loop!
	var tw := panel.create_tween().set_loops()
	tw.tween_property(panel, "position:y", pos.y - 17.0, 0.65).set_trans(Tween.TRANS_SINE)
	tw.tween_property(panel, "position:y", pos.y - 11.0, 0.65).set_trans(Tween.TRANS_SINE)

	var area := Area2D.new()
	area.position = pos
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = Vector2(CELL * 1.4, CELL * 1.4)
	sh.shape = rc
	area.add_child(sh)
	area.body_entered.connect(func(b: Node2D) -> void:
		if b is MagnetPlayer and not _collected_shards.has(shard_key):
			_collected_shards[shard_key] = true
			if tw and tw.is_valid():
				tw.kill()
			panel.queue_free()
			area.queue_free()
			AudioManager.play_sfx("pickup")
			GameState.push_log("收集到【系统日志碎片】(%d/%d)" % [_collected_shards.size(), _total_shards])
			shell.set_magnet_mode_hud(_current_magnet_status, _collected_shards.size(), _total_shards)
	)
	stage.add_child(area)


# ==============================================================================
# C1 SPECIFICS: 3 FILEs (D) -> Power Magnet Groups -> Reveal User Folder (F)
# ==============================================================================
func _build_c1_objects(mech: Dictionary, magnet_by_id: Dictionary) -> void:
	# Top User Folder F at (20, 7) — dimmed ghost until all 3 FILEs deleted!
	var f_pos := _cell_center(20.0, 7.0)
	var f_floor_y := f_pos.y + CELL * 0.5
	var f_sp := Sprite2D.new()
	f_sp.texture = load(LV5_DIR + "user_unlocked.png")
	f_sp.scale = Vector2(0.68, 0.68)
	f_sp.position = Vector2(f_pos.x, f_floor_y - f_sp.texture.get_height() * 0.68 * 0.5 - 2.0)
	f_sp.modulate = Color(0.5, 0.55, 0.6, 0.28)
	stage.add_child(f_sp)

	var f_unlocked := {"val": false}
	var f_btn := InteractiveMechanism.new()
	f_btn.position = f_pos
	f_btn.enabled = false
	var fsh := CollisionShape2D.new()
	var frc := RectangleShape2D.new()
	frc.size = Vector2(CELL * 2.1, CELL * 2.1)
	fsh.shape = frc
	f_btn.add_child(fsh)
	f_btn.interacted.connect(func(_p: Node) -> void:
		if f_unlocked["val"]:
			f_unlocked["val"] = false
			f_btn.enabled = false
			AudioManager.play_sfx("clear")
			GameState.request_glitch(0.65, 0.28)
			GameState.push_log("三份病毒 FILE 清理完毕！进入【权限控制中心 (C2)】")
			_load_sub_room("c2", true)
	)
	stage.add_child(f_btn)

	# 3 Virus Residual FILEs from state_gates
	var gates: Array = mech.get("state_gates", [])
	for idx in range(gates.size()):
		var g: Dictionary = gates[idx]
		var src: Array = g["source"]
		var pos := _cell_center(float(src[0]), float(src[1]))
		var floor_y := pos.y + CELL * 0.5
		var sp := Sprite2D.new()
		sp.texture = load(LV5_DIR + "virus_file.png")
		sp.scale = Vector2(0.56, 0.56)
		sp.position = Vector2(pos.x, floor_y - sp.texture.get_height() * 0.56 * 0.5 - 2.0)
		stage.add_child(sp)

		var btn := InteractiveMechanism.new()
		btn.position = pos
		btn.one_shot = true
		var sh := CollisionShape2D.new()
		var rc := RectangleShape2D.new()
		rc.size = Vector2(CELL * 1.75, CELL * 1.75)
		sh.shape = rc
		btn.add_child(sh)
		var g_powers: Array = g.get("powers", [])
		var g_reveals: Array = g.get("reveals", [])
		var num := idx + 1
		btn.interacted.connect(func(_p: Node) -> void:
			sp.visible = false
			AudioManager.play_sfx("pickup")
			GameState.request_glitch(0.4, 0.2)
			for pid in g_powers:
				if magnet_by_id.has(pid):
					_power_magnet(magnet_by_id[pid])
			if g_reveals.has("F"):
				f_unlocked["val"] = true
				f_btn.enabled = true
				f_sp.modulate = Color(1.15, 1.3, 1.1, 1.0)
				GameState.push_log("已删除 FILE #3/3！M5/M6 通电，顶部【用户文件夹】已解锁！")
				GameState.set_objective("利用 M5 → M6 空中接力平弹至顶部，靠近【用户文件夹】按 [E] 进入挑战 2")
			else:
				GameState.push_log("已删除 FILE #%d/3！下一组青色磁吸平台已通电！" % num)
		)
		stage.add_child(btn)


# ==============================================================================
# C2 SPECIFICS: R/W/X Switches + Corrupted T1 + Horizontal Scan Beam + Virus + Q
# ==============================================================================
func _build_c2_objects(mech: Dictionary, magnet_by_id: Dictionary, one_way_rects: Array[Rect2]) -> void:
	# 1. Corrupted Platform T1: row 27, x=14..17 (3.0s warn -> 2.0s vanish -> restore; hitbox <= visual!)
	var t_rect := _cell_rect(14, 27, 4, 1)
	one_way_rects.append(t_rect)
	var t_body := _add_solid_rect(t_rect, true)
	var t_cs := t_body.get_child(0) as CollisionShape2D
	var t_vis := _make_tile_panel(t_rect, Color(0.88, 0.16, 0.22, 0.94), Color(1.0, 0.55, 0.55), 2)
	var t_lbl := Label.new()
	t_lbl.text = "ERROR (3s)"
	t_lbl.position = Vector2(8, 2)
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	t_vis.add_child(t_lbl)
	stage.add_child(t_vis)

	var t_state := {"active": false}
	var t_sensor := Area2D.new()
	# Place sensor right ON TOP of the platform surface so stepping on it triggers immediately!
	t_sensor.position = Vector2(t_rect.get_center().x, t_rect.position.y - 6.0)
	var tsh := CollisionShape2D.new()
	var trc := RectangleShape2D.new()
	trc.size = Vector2(t_rect.size.x - 2.0, 18.0)
	tsh.shape = trc
	t_sensor.add_child(tsh)
	t_sensor.body_entered.connect(func(b: Node2D) -> void:
		if b is MagnetPlayer and not t_state["active"]:
			t_state["active"] = true
			AudioManager.play_sfx("ui_click", 0.15)
			var tw := t_vis.create_tween().set_loops(10)
			tw.tween_property(t_vis, "modulate:a", 0.35, 0.15)
			tw.tween_property(t_vis, "modulate:a", 1.0, 0.15)
			await get_tree().create_timer(3.0).timeout
			if is_instance_valid(t_vis):
				tw.kill()
				t_vis.modulate.a = 0.12
				t_cs.set_deferred("disabled", true)
			await get_tree().create_timer(2.0).timeout
			if is_instance_valid(t_vis):
				t_vis.modulate.a = 1.0
				t_cs.set_deferred("disabled", false)
				t_state["active"] = false
	)
	stage.add_child(t_sensor)

	# 2. Horizontal Scan Beam (x=10..14, sweeps vertically y=12..17 with 5.0s period!)
	var beam_x1 := ORIGIN.x + 10.0 * CELL
	var beam_x2 := ORIGIN.x + 15.0 * CELL
	var beam_w := beam_x2 - beam_x1
	var beam_y_min := ORIGIN.y + 12.5 * CELL
	var beam_y_max := ORIGIN.y + 17.5 * CELL

	# Subtle red danger zone frame showing beam sweep bounds (x=10..14, y=12..17)
	var zone_outline := Panel.new()
	zone_outline.position = Vector2(beam_x1, ORIGIN.y + 12.0 * CELL)
	zone_outline.size = Vector2(beam_w, 6.0 * CELL)
	var zsb := StyleBoxFlat.new()
	zsb.bg_color = Color(1.0, 0.12, 0.15, 0.06)
	zsb.border_width_left = 1
	zsb.border_width_top = 1
	zsb.border_width_right = 1
	zsb.border_width_bottom = 1
	zsb.border_color = Color(1.0, 0.25, 0.28, 0.35)
	zone_outline.add_theme_stylebox_override("panel", zsb)
	stage.add_child(zone_outline)

	var beam_area := Area2D.new()
	beam_area.position = Vector2((beam_x1 + beam_x2) * 0.5, beam_y_min)
	var bsh := CollisionShape2D.new()
	var brc := RectangleShape2D.new()
	brc.size = Vector2(beam_w - 6.0, 10.0)
	bsh.shape = brc
	beam_area.add_child(bsh)

	var beam_glow := ColorRect.new()
	beam_glow.position = Vector2(-beam_w * 0.5, -7)
	beam_glow.size = Vector2(beam_w, 14)
	beam_glow.color = Color(1.0, 0.12, 0.16, 0.35)
	beam_area.add_child(beam_glow)
	var beam_core := ColorRect.new()
	beam_core.position = Vector2(-beam_w * 0.5, -3)
	beam_core.size = Vector2(beam_w, 6)
	beam_core.color = Color(1.0, 0.18, 0.20, 1.0)
	beam_area.add_child(beam_core)

	beam_area.body_entered.connect(func(b: Node2D) -> void:
		if b is MagnetPlayer and not b.is_dead:
			b.die()
	)
	stage.add_child(beam_area)

	# 5.0s smooth periodic vertical oscillation (2.5s down, 2.5s up)
	var btw := beam_area.create_tween().set_loops()
	btw.tween_property(beam_area, "position:y", beam_y_max, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	btw.tween_property(beam_area, "position:y", beam_y_min, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 3. Patrolling Virus on PX (row 11, x=20..28, speed = 2.0 cells/s)
	var v_p1 := _cell_center(20.0, 11.0)
	var v_p2 := _cell_center(28.0, 11.0)
	var v_area := Area2D.new()
	var vsp := Sprite2D.new()
	vsp.texture = load("res://assets/levels/lv4_c1/enemy_top.png")
	var vscale := (CELL * 1.25) / maxf(vsp.texture.get_width(), 1.0)
	vsp.scale = Vector2(vscale, vscale)
	var v_floor_y := _cell_center(24.0, 11.0).y + CELL * 0.5
	v_area.position = Vector2(_cell_center(24.0, 11.0).x, v_floor_y - vsp.texture.get_height() * vscale * 0.5 - 1.0)
	v_area.add_child(vsp)
	var vsh := CollisionShape2D.new()
	var vrc := RectangleShape2D.new()
	vrc.size = Vector2(CELL * 0.82, CELL * 0.82)
	vsh.shape = vrc
	v_area.add_child(vsh)
	v_area.body_entered.connect(func(b: Node2D) -> void:
		if b is MagnetPlayer and not b.is_dead:
			b.die()
	)
	stage.add_child(v_area)

	var v_dur := 8.0 / 2.0  # 8 cells at 2.0 cells/s = 4.0s per sweep
	var vtw := v_area.create_tween().set_loops()
	vtw.tween_property(v_area, "position:x", v_p2.x, v_dur * 0.5)
	vtw.tween_property(v_area, "position:x", v_p1.x, v_dur)
	vtw.tween_property(v_area, "position:x", _cell_center(24.0, 11.0).x, v_dur * 0.5)

	# 4. Close Button Q at (18, 11) — appears after X permission is restored!
	var q_pos := _cell_center(18.0, 11.0)
	var q_floor_y := q_pos.y + CELL * 0.5
	var q_panel := _make_tile_panel(Rect2(Vector2(q_pos.x - 30.0, q_floor_y - 38.0), Vector2(60, 36)), Color(0.16, 0.85, 0.36, 0.96), Color.WHITE, 2)
	q_panel.visible = false
	var qlbl := Label.new()
	qlbl.text = "Close"
	qlbl.position = Vector2(7, 6)
	qlbl.add_theme_font_size_override("font_size", 17)
	qlbl.add_theme_color_override("font_color", Color.WHITE)
	q_panel.add_child(qlbl)
	stage.add_child(q_panel)

	var q_btn := InteractiveMechanism.new()
	q_btn.position = q_pos
	q_btn.enabled = false
	var qsh := CollisionShape2D.new()
	var qrc := RectangleShape2D.new()
	qrc.size = Vector2(CELL * 1.6, CELL * 1.5)
	qsh.shape = qrc
	q_btn.add_child(qsh)
	q_btn.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.75, 0.35)
		GameState.push_log("权限控制中心通过！进入【内存总线 (C3)】……")
		_load_sub_room("c3", true)
	)
	stage.add_child(q_btn)

	# 5. Three Touch-Activated Permission Switches (R, W, X) from state_gates
	var perm_names := ["R 读", "W 写", "X 执行"]
	var gates: Array = mech.get("state_gates", [])
	for idx in range(gates.size()):
		var g: Dictionary = gates[idx]
		var src: Array = g["source"]
		var pos := _cell_center(float(src[0]), float(src[1]))
		var sw_floor_y := pos.y + CELL * 0.5
		var sw_panel := _make_tile_panel(Rect2(Vector2(pos.x - 17.0, sw_floor_y - 36.0), Vector2(34, 34)), Color(0.12, 0.72, 0.96, 0.96), Color.WHITE, 2)
		var sw_lbl := Label.new()
		sw_lbl.text = perm_names[idx].substr(0, 1)
		sw_lbl.position = Vector2(9, 4)
		sw_lbl.add_theme_font_size_override("font_size", 18)
		sw_lbl.add_theme_color_override("font_color", Color.WHITE)
		sw_panel.add_child(sw_lbl)
		stage.add_child(sw_panel)

		var sw_area := Area2D.new()
		sw_area.position = pos
		var ssh := CollisionShape2D.new()
		var src_r := RectangleShape2D.new()
		src_r.size = Vector2(CELL * 1.6, CELL * 1.6)
		ssh.shape = src_r
		sw_area.add_child(ssh)

		var triggered := {"done": false}
		var g_powers: Array = g.get("powers", [])
		var g_reveals: Array = g.get("reveals", [])
		var pname: String = perm_names[idx]
		sw_area.body_entered.connect(func(b: Node2D) -> void:
			if not triggered["done"] and b is MagnetPlayer and not b.is_dead:
				triggered["done"] = true
				sw_panel.modulate = Color(0.45, 1.3, 0.65, 0.75)
				AudioManager.play_sfx("pickup")
				GameState.request_glitch(0.45, 0.22)
				for pid in g_powers:
					if magnet_by_id.has(pid):
						_power_magnet(magnet_by_id[pid])
				if g_reveals.has("Q"):
					q_panel.visible = true
					q_btn.enabled = true
					GameState.push_log("已取回【%s权限】！三项管理员权限全部恢复，【Close】按钮已出现！" % pname)
					GameState.set_objective("走向绿色【Close】按钮按 [E] 关闭用户文件夹，回到恢复后的桌面")
				else:
					GameState.push_log("已取回【%s权限】！下一组磁吸平台已通电！" % pname)
		)
		stage.add_child(sw_area)


# ==============================================================================
# C3: MEMORY BUS (Moving Magnet Sliders + Purple Repel Pinball Pads!)
# ==============================================================================
func _build_c3(show_intro: bool) -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/ui/blue_code_bg.png")
	bg.modulate = Color(0.32, 0.44, 0.62, 1.0)
	var tsz := bg.texture.get_size()
	bg.scale = Vector2(STAGE_SIZE / tsz.x, STAGE_SIZE / tsz.y)
	stage.add_child(bg)

	var solid_rects: Array[Rect2] = []
	var one_way_rects: Array[Rect2] = []
	var magnet_list: Array[Dictionary] = []
	var repel_list: Array[Dictionary] = []

	# Outer 1-cell border X (with floor gap for M1 at x=4..7, row 33)
	for wr in [
		_cell_rect(0, 0, GRID_N, 1),
		_cell_rect(0, 0, 1, GRID_N),
		_cell_rect(GRID_N - 1, 0, 1, GRID_N),
		_cell_rect(0, GRID_N - 1, 4, 1),
		_cell_rect(8, GRID_N - 1, GRID_N - 8, 1),
	]:
		_add_solid_rect(wr, false)
		solid_rects.append(wr)
		stage.add_child(_make_border_wall_visual(wr))

	# Floor Magnet Pad M1 (4..7, 33)
	var m1_r := _cell_rect(4, 33, 4, 1)
	_add_solid_rect(m1_r, false)
	one_way_rects.append(m1_r)
	var m1_p := _make_magnet_visual(m1_r, true)
	stage.add_child(m1_p)
	magnet_list.append({"id": "C3_M1", "rect": m1_r, "powered": true, "panel": m1_p})

	# Blue One-Way Platforms: P1 (mid-right), P2 (mid-left, extends past MV2), P3 (top exit)
	for pr in [
		_cell_rect(15, 24, 13, 1),
		_cell_rect(4, 14, 16, 1),
		_cell_rect(9, 6, 15, 1),
	]:
		_add_solid_rect(pr, true)
		one_way_rects.append(pr)
		stage.add_child(_make_oneway_platform_visual(pr))

	# Purple Repel Pinball Pads:
	# R1 (4..6, 21..22): catches upward launch from M1 and bounces RIGHT onto P1!
	repel_list.append(_make_repel_pad("C3_R1", _cell_rect(4, 21, 3, 2), Vector2.RIGHT, 17.5, 9.5, "⇒"))
	# R2 (29..30, 7..11): catches rightward launch from vertical rail MV2 and bounces UP-LEFT onto P3!
	repel_list.append(_make_repel_pad("C3_R2", _cell_rect(29, 7, 2, 5), Vector2.LEFT, 14.5, 19.5, "⇐"))

	# Moving Magnet Rails (one-way collision so player never bonks head or gets blocked):
	# MV1: Horizontal slider gliding row 22 (2 cells above P1 -> easy W jump!), x=12..25
	magnet_list.append(_make_moving_magnet("C3_MV1", _cell_rect(24, 22, 3, 1), _cell_center(25.0, 22.0), _cell_center(12.0, 22.0), 4.6))
	# MV2: Vertical slider gliding col 16, y=8..12 (walk to P2 right end x=17.5 to attach RIGHT face -> launch into R2!)
	magnet_list.append(_make_moving_magnet("C3_MV2", _cell_rect(16, 11, 1, 3), _cell_center(16.0, 12.0), _cell_center(16.0, 8.0), 3.8))

	# 2 Optional Log Shards on fun bounce arcs
	_spawn_log_shard("c3_11_20", 11, 20)
	_spawn_log_shard("c3_24_5", 24, 5)

	# Green Exit Portal at (15, 5) -> C4!
	var ex_pos := _cell_center(15.0, 5.0)
	var ex_floor_y := ex_pos.y + CELL * 0.5
	var ex_panel := _make_tile_panel(Rect2(Vector2(ex_pos.x - 36.0, ex_floor_y - 40.0), Vector2(72, 38)), Color(0.16, 0.88, 0.42, 0.96), Color.WHITE, 2)
	var ex_lbl := Label.new()
	ex_lbl.text = "NEXT »"
	ex_lbl.position = Vector2(7, 6)
	ex_lbl.add_theme_font_size_override("font_size", 17)
	ex_lbl.add_theme_color_override("font_color", Color.WHITE)
	ex_panel.add_child(ex_lbl)
	stage.add_child(ex_panel)

	var ex_btn := InteractiveMechanism.new()
	ex_btn.position = ex_pos
	ex_btn.one_shot = true
	var exsh := CollisionShape2D.new()
	var exrc := RectangleShape2D.new()
	exrc.size = Vector2(CELL * 2.4, CELL * 2.0)
	exsh.shape = exrc
	ex_btn.add_child(exsh)
	ex_btn.interacted.connect(func(_p: Node) -> void:
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.75, 0.3)
		GameState.push_log("成功穿越内存总线！进入最终高潮【防火墙自毁逃生 (C4)】！")
		_load_sub_room("c4", true)
	)
	stage.add_child(ex_btn)

	player = MagnetPlayer.new()
	player.configure_grid(CELL)
	player.position = _cell_center(3.0, 32.0)
	player.set_level_geometry(magnet_list, one_way_rects, solid_rects, repel_list)
	player.magnet_status_changed.connect(func(st: String) -> void:
		_current_magnet_status = st
		shell.set_magnet_mode_hud(st, _collected_shards.size(), _total_shards)
	)
	stage.add_child(player)
	shell.set_magnet_mode_hud("待机", _collected_shards.size(), _total_shards)

	GameState.set_objective("内存总线 (C3)：利用【紫红瞬弹垫】弹珠折射与【移动磁吸滑块】搭顺风车，一路冲向顶层出口！")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "system", "text": "[内存总线协议] 检测到两项新组件：\n①【紫红反极性瞬弹垫】飞行撞上即自动高速折射弹飞！\n②【移动磁吸滑块】按住 [E] 吸住即可搭顺风车并择机弹射！"},
			{"speaker": "panda", "text": "蓄力时预测虚线连反弹后的第二段轨迹都会画出来！看准轨道一气呵成冲上去！"}
		])


# ==============================================================================
# C4: FIREWALL PURGE ESCAPE (1.5s Overload Chain + Rising Red Purge Laser!)
# ==============================================================================
func _build_c4(show_intro: bool) -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/levels/lv5_quarantine/composite.png")
	bg.modulate = Color(0.62, 0.28, 0.36, 1.0)
	var tsz := bg.texture.get_size()
	bg.scale = Vector2(STAGE_SIZE / tsz.x, STAGE_SIZE / tsz.y)
	stage.add_child(bg)

	var solid_rects: Array[Rect2] = []
	var one_way_rects: Array[Rect2] = []
	var magnet_list: Array[Dictionary] = []
	var repel_list: Array[Dictionary] = []

	# Outer 1-cell border X (wider & right-shifted floor gap for M0 at x=6..12, row 33!)
	for wr in [
		_cell_rect(0, 0, GRID_N, 1),
		_cell_rect(0, 0, 1, GRID_N),
		_cell_rect(GRID_N - 1, 0, 1, GRID_N),
		_cell_rect(0, GRID_N - 1, 6, 1),
		_cell_rect(13, GRID_N - 1, GRID_N - 13, 1),
	]:
		_add_solid_rect(wr, false)
		solid_rects.append(wr)
		stage.add_child(_make_border_wall_visual(wr, Color(0.75, 0.42, 0.46, 0.96)))

	# Starting Safe Floor Magnet Pad M0 (widened to 7 cells x=6..12 & shifted right for comfortable launch!)
	var m0_r := _cell_rect(6, 33, 7, 1)
	_add_solid_rect(m0_r, false)
	one_way_rects.append(m0_r)
	var m0_p := _make_magnet_visual(m0_r, true)
	stage.add_child(m0_p)
	magnet_list.append({"id": "C4_M0", "rect": m0_r, "powered": true, "panel": m0_p})

	# One-way stepping platforms: P1 (row 25), P2 (row 17), P3 (top escape row 8)
	for pr in [
		_cell_rect(16, 25, 11, 1),
		_cell_rect(6, 17, 10, 1),
		_cell_rect(16, 8, 14, 1),
	]:
		_add_solid_rect(pr, true)
		one_way_rects.append(pr)
		stage.add_child(_make_oneway_platform_visual(pr))

	# 5 Orange 1.5s Overload Magnet Strips/Pads — fast pinball chain climb!
	# Step 1: OV1 (col 7, y=21..25) -> launch RIGHT onto P1
	magnet_list.append(_make_overload_magnet("C4_OV1", _cell_rect(7, 21, 1, 5), 1.5, one_way_rects))
	# Step 2: OV2 pad on P1 (20..22, 25) -> launch UP into OV3 (col 23, y=13..17) -> launch LEFT onto P2
	magnet_list.append(_make_overload_magnet("C4_OV2", _cell_rect(20, 25, 3, 1), 1.5, one_way_rects))
	magnet_list.append(_make_overload_magnet("C4_OV3", _cell_rect(23, 13, 1, 5), 1.5, one_way_rects))
	# Step 3: OV4 pad on P2 (8..10, 17) -> launch UP into OV5 (col 7, y=4..8) -> launch RIGHT onto P3!
	magnet_list.append(_make_overload_magnet("C4_OV4", _cell_rect(8, 17, 3, 1), 1.5, one_way_rects))
	magnet_list.append(_make_overload_magnet("C4_OV5", _cell_rect(7, 4, 1, 5), 1.5, one_way_rects))

	# Bonus final Log Shard #8 on top right
	_spawn_log_shard("c4_27_6", 27, 6)

	# Glowing Green ESCAPE Portal at (22, 7) -> touch immediately to win C4 & enter END!
	var esc_pos := _cell_center(22.0, 7.0)
	var esc_floor_y := esc_pos.y + CELL * 0.5
	var esc_panel := _make_tile_panel(Rect2(Vector2(esc_pos.x - 47.0, esc_floor_y - 44.0), Vector2(94, 42)), Color(0.14, 0.92, 0.44, 0.98), Color.WHITE, 3)
	var esc_lbl := Label.new()
	esc_lbl.text = "ESCAPE!"
	esc_lbl.position = Vector2(8, 7)
	esc_lbl.add_theme_font_size_override("font_size", 19)
	esc_lbl.add_theme_color_override("font_color", Color.WHITE)
	esc_panel.add_child(esc_lbl)
	stage.add_child(esc_panel)

	var esc_btn := InteractiveMechanism.new()
	esc_btn.position = esc_pos
	esc_btn.one_shot = true
	var esh := CollisionShape2D.new()
	var erc := RectangleShape2D.new()
	erc.size = Vector2(CELL * 3.0, CELL * 2.2)
	esh.shape = erc
	esc_btn.add_child(esh)
	esc_btn.interacted.connect(func(_p: Node) -> void:
		_purge_active = false
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.85, 0.35)
		GameState.push_log("成功逃离防火墙自毁区！正在返回已恢复的系统桌面……")
		_load_sub_room("end", true)
	)
	stage.add_child(esc_btn)

	# Rising Red Firewall Purge Line (activates on player's first launch!)
	_purge_y = ORIGIN.y + 33.8 * CELL
	_purge_node = Node2D.new()
	_purge_node.position = Vector2(0, _purge_y)
	_purge_node.z_index = 20
	var fill_below := ColorRect.new()
	fill_below.position = Vector2(-STAGE_SIZE * 0.5, 0)
	fill_below.size = Vector2(STAGE_SIZE, STAGE_SIZE)
	fill_below.color = Color(0.95, 0.08, 0.12, 0.32)
	_purge_node.add_child(fill_below)
	var line_core := ColorRect.new()
	line_core.position = Vector2(-STAGE_SIZE * 0.5, -4)
	line_core.size = Vector2(STAGE_SIZE, 8)
	line_core.color = Color(1.0, 0.22, 0.22, 0.98)
	_purge_node.add_child(line_core)
	stage.add_child(_purge_node)

	player = MagnetPlayer.new()
	player.configure_grid(CELL)
	player.position = _cell_center(3.0, 32.0)
	player.set_level_geometry(magnet_list, one_way_rects, solid_rects, repel_list)
	player.first_launch_started.connect(func() -> void:
		_purge_active = true
		AudioManager.play_sfx("death", 0.2)
		GameState.push_log("[红色警报] 防火墙自毁消杀线已开始上升！全速连弹冲顶！")
	)
	player.magnet_status_changed.connect(func(st: String) -> void:
		_current_magnet_status = st
		shell.set_magnet_mode_hud(st, _collected_shards.size(), _total_shards)
	)
	player.died.connect(func() -> void:
		_purge_active = false
		GameState.push_log("[自毁吞没] 被红色消杀线追上！正在重置逃生区 C4...")
		await get_tree().create_timer(0.45).timeout
		_load_sub_room("c4", false)
	)
	stage.add_child(player)
	shell.set_magnet_mode_hud("待机", _collected_shards.size(), _total_shards)

	GameState.set_objective("终极逃生 (C4)：第一次弹射即启动底部红色消杀线！借橙红【1.5s 过载磁条】一气呵成冲顶逃出！")
	if show_intro:
		player.set_physics_frozen(true)
		shell.show_dialogue([
			{"speaker": "system", "text": "[防火墙自毁倒计时] 隔离区即将彻底格式化！\n你第一次起跳弹射后，底部红色消杀线将持续上涨！"},
			{"speaker": "panda", "text": "前面全是【1.5 秒橙红过载磁吸条】——吸上去别发呆，一口气连弹冲向顶部绿色 ESCAPE 突破口！"}
		])


func _make_moving_magnet(mid: String, start_rect: Rect2, p1: Vector2, p2: Vector2, period: float) -> Dictionary:
	# Glowing cyan data-bus rail track behind slider
	var rail := Line2D.new()
	rail.points = PackedVector2Array([p1, p2])
	rail.width = 4.0
	rail.default_color = Color(0.2, 0.92, 1.0, 0.45)
	stage.add_child(rail)

	var body := AnimatableBody2D.new()
	body.sync_to_physics = false
	body.position = p1
	var sh := CollisionShape2D.new()
	sh.one_way_collision = true
	var rc := RectangleShape2D.new()
	rc.size = start_rect.size
	sh.shape = rc
	body.add_child(sh)
	stage.add_child(body)

	var r0 := Rect2(p1 - start_rect.size * 0.5, start_rect.size)
	var panel := _make_magnet_visual(r0, true)
	stage.add_child(panel)

	var entry := {"id": mid, "rect": r0, "powered": true, "panel": panel, "delta_pos": Vector2.ZERO}
	_moving_magnets.append({"body": body, "entry": entry, "p1": p1, "p2": p2, "period": period, "t": 0.0})
	return entry


func _make_overload_magnet(mid: String, r: Rect2, limit_s: float, one_way_rects: Array[Rect2]) -> Dictionary:
	_add_solid_rect(r, false)
	one_way_rects.append(r)
	var panel := _make_magnet_visual(r, true)
	panel.modulate = Color(1.0, 0.56, 0.18, 1.0)
	stage.add_child(panel)

	var entry := {"id": mid, "rect": r, "powered": true, "panel": panel, "overload_limit": limit_s}
	entry["on_overheat"] = func() -> void:
		entry["powered"] = false
		_apply_magnet_style(panel, false)
		await get_tree().create_timer(1.2).timeout
		if is_instance_valid(panel):
			entry["powered"] = true
			panel.modulate = Color(1.0, 0.56, 0.18, 1.0)
	return entry


func _make_repel_pad(pid: String, r: Rect2, normal: Vector2, speed_cells: float, lift_cells: float, glyph: String) -> Dictionary:
	var panel := _make_tile_panel(r, Color(0.72, 0.12, 0.88, 0.94), Color(1.0, 0.65, 1.0), 3)
	var lbl := Label.new()
	lbl.text = glyph
	lbl.position = Vector2(r.size.x * 0.5 - 14, r.size.y * 0.5 - 20)
	lbl.add_theme_font_size_override("font_size", 30)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	panel.add_child(lbl)
	stage.add_child(panel)
	return {"id": pid, "rect": r, "normal": normal, "speed_cells": speed_cells, "lift_cells": lift_cells, "panel": panel}


# ==============================================================================
# END: RESTORED DESKTOP + SYSTEM VERIFICATION FINALE (Preserved!)
# ==============================================================================
func _build_end() -> void:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/ui/menu_1x1_clean.png")
	var tsz := bg.texture.get_size()
	bg.scale = Vector2(STAGE_SIZE / tsz.x, STAGE_SIZE / tsz.y)
	stage.add_child(bg)

	# Outer containment walls
	var t := 48.0
	_add_solid_rect(Rect2(Vector2(-480, 420), Vector2(960, t)), false)
	_add_solid_rect(Rect2(Vector2(-480, -480), Vector2(t, 960)), false)
	_add_solid_rect(Rect2(Vector2(480 - t, -480), Vector2(t, 960)), false)

	# Authentic SECURITY CENTER / SYSTEM VERIFICATION panel (hidden until VERIFY is pressed!)
	var card := PanelContainer.new()
	card.position = Vector2(-340, -250)
	card.size = Vector2(680, 410)
	card.visible = false
	_end_security_card = card
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.99, 0.97, 0.95)
	sb.border_width_left = 5
	sb.border_width_top = 5
	sb.border_width_right = 5
	sb.border_width_bottom = 5
	sb.border_color = Color(0.16, 0.82, 0.36, 1.0)
	sb.shadow_color = Color(0.0, 0.35, 0.15, 0.35)
	sb.shadow_size = 12
	card.add_theme_stylebox_override("panel", sb)

	var root_v := VBoxContainer.new()
	card.add_child(root_v)

	var title_bar := PanelContainer.new()
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.14, 0.78, 0.34, 1.0)
	tb_sb.content_margin_left = 14
	tb_sb.content_margin_top = 8
	tb_sb.content_margin_bottom = 8
	title_bar.add_theme_stylebox_override("panel", tb_sb)
	var tb_lbl := Label.new()
	tb_lbl.text = "SECURITY CENTER // 熊猫卫士身份验证"
	tb_lbl.add_theme_color_override("font_color", Color.WHITE)
	tb_lbl.add_theme_font_size_override("font_size", 22)
	title_bar.add_child(tb_lbl)
	root_v.add_child(title_bar)

	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 24)
	root_v.add_child(body_h)

	var left_banner := Label.new()
	left_banner.text = "熊\n猫\n卫\n士"
	left_banner.custom_minimum_size = Vector2(120, 0)
	left_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left_banner.add_theme_font_size_override("font_size", 46)
	left_banner.add_theme_color_override("font_color", Color(0.1, 0.65, 0.28))
	body_h.add_child(left_banner)

	var checklist := Label.new()
	checklist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	checklist.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	checklist.text = "● 感染文件 .......... [ 已清除 ]\n● 病毒核心 .......... [ 已破坏 ]\n● 管理员权限 ........ [ 已恢复 ]\n\nSYSTEM RESTORED\nWELCOME BACK, PANDA GUARDIAN"
	checklist.add_theme_font_size_override("font_size", 24)
	checklist.add_theme_color_override("font_color", Color(0.08, 0.38, 0.18))
	body_h.add_child(checklist)
	stage.add_child(card)

	var ver_pos := Vector2(0, 355)
	var ver_panel := PanelContainer.new()
	ver_panel.position = ver_pos - Vector2(110, 34)
	ver_panel.size = Vector2(220, 68)
	var vsb := StyleBoxFlat.new()
	vsb.bg_color = Color(0.16, 0.88, 0.38, 0.98)
	vsb.border_width_left = 4
	vsb.border_width_top = 4
	vsb.border_width_right = 4
	vsb.border_width_bottom = 4
	vsb.border_color = Color.WHITE
	ver_panel.add_theme_stylebox_override("panel", vsb)
	var vlbl := Label.new()
	vlbl.text = "VERIFY / 身份认证"
	vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vlbl.add_theme_font_size_override("font_size", 22)
	vlbl.add_theme_color_override("font_color", Color.WHITE)
	ver_panel.add_child(vlbl)
	stage.add_child(ver_panel)

	var ver_btn := InteractiveMechanism.new()
	ver_btn.position = ver_pos
	ver_btn.one_shot = true
	var vsh := CollisionShape2D.new()
	var vrc := RectangleShape2D.new()
	vrc.size = Vector2(240, 96)
	vsh.shape = vrc
	ver_btn.add_child(vsh)
	ver_btn.interacted.connect(_on_verify_completed)
	stage.add_child(ver_btn)

	player = MagnetPlayer.new()
	player.configure_grid(46.0)
	player.position = Vector2(-320, 385)
	stage.add_child(player)
	GameState.set_objective("最终一步：走到中央绿色【VERIFY】按钮处，按 [E] 完成身份认证！")
	GameState.push_log("已回到恢复正常的系统桌面！按下 VERIFY 完成身份验证。")


func _on_verify_completed(_p: Node) -> void:
	AudioManager.play_sfx("clear")
	player.set_physics_frozen(true)
	GameState.request_glitch(0.6, 0.3)

	# 1. Pop in SECURITY CENTER verification window first!
	if is_instance_valid(_end_security_card):
		_end_security_card.visible = true
		_end_security_card.pivot_offset = _end_security_card.size * 0.5
		_end_security_card.scale = Vector2(0.76, 0.76)
		_end_security_card.modulate.a = 0.0
		var ctw := _end_security_card.create_tween().set_parallel(true)
		ctw.tween_property(_end_security_card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ctw.tween_property(_end_security_card, "modulate:a", 1.0, 0.22)

	var p := CPUParticles2D.new()
	p.position = Vector2(0, 220)
	p.amount = 64
	p.lifetime = 1.6
	p.explosiveness = 0.85
	p.spread = 180.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 360.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	p.color = Color(0.28, 1.0, 0.56, 1.0)
	stage.add_child(p)
	p.emitting = true

	# 2. Let player see the SECURITY CENTER window cleanly, then pop up the ending dialogue!
	await get_tree().create_timer(0.85).timeout
	shell.dialogue_finished.connect(_show_victory_credits, CONNECT_ONE_SHOT)
	shell.show_dialogue([
		{"speaker": "system", "text": "[身份验证通过 // VERIFIED]\n签名库已更新至最新版本。老牌杀毒程序“熊猫卫士”正式恢复系统最高守护权限！"},
		{"speaker": "panda", "text": "终于洗清冤屈、把真正的病毒彻底清理干净了！\n谢谢你一路陪我逆转空间、磁吸突围、修回日志——系统现在很安全！"}
	])


func _show_victory_credits() -> void:
	_victory_layer = CanvasLayer.new()
	_victory_layer.layer = 90
	add_child(_victory_layer)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.08, 0.06, 0.78)
	_victory_layer.add_child(dim)

	var theme := Y2KTheme.build_theme()
	var w := Y2KTheme.make_retro_window("SYSTEM RESTORED // 感谢游玩！", Vector2(560, 220), Vector2(800, 600), theme)
	_victory_layer.add_child(w["window"])
	var box: VBoxContainer = w["content"]

	var banner := Label.new()
	banner.text = "《熊猫卫士：逆转协议》\n— 全关卡正式通关 —"
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 32)
	banner.add_theme_color_override("font_color", Y2KTheme.WIN_NAVY)
	box.add_child(banner)

	var body := Label.new()
	body.text = "✔ Lv.1 底层电路板 — 已突破\n✔ Lv.2 混乱电脑桌面 — 已恢复\n✔ Lv.3 文件夹表里世界 — 日志已修复\n✔ Lv.4 熊猫窗口病毒劫持 — 核心已净化\n✔ Lv.5 系统隔离区与权限中心 — 身份已认证\n★ 第五关日志碎片收集：%d / %d\n\n策划 - hao  |  美术 - 木桃\n主程 - Silas Su  |  副程 - 祁连\n\n感谢你的游玩！" % [_collected_shards.size(), _total_shards]
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 20)
	box.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	box.add_child(btn_row)

	var btn_menu := Button.new()
	btn_menu.text = "返回主菜单"
	btn_menu.custom_minimum_size = Vector2(220, 54)
	btn_menu.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	btn_row.add_child(btn_menu)

	var btn_replay := Button.new()
	btn_replay.text = "重玩第五关"
	btn_replay.custom_minimum_size = Vector2(220, 54)
	btn_replay.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		get_tree().reload_current_scene()
	)
	btn_row.add_child(btn_replay)
