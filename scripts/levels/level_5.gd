extends Node2D

const STAGE_SIZE := 960.0
const GRID_N := 34
const CELL := STAGE_SIZE / float(GRID_N)  # 28.2353 px
const ORIGIN := Vector2(-STAGE_SIZE * 0.5, -STAGE_SIZE * 0.5)
const LV5_DIR := "res://assets/levels/lv5_c2/"

var stage: Node2D
var shell: StageShell
var player: MagnetPlayer
var current_room: String = "c1"  # "c1", "c2", "end"
var _victory_layer: CanvasLayer

var _collected_shards: Dictionary = {}  # key -> true (persists across C1/C2)
var _total_shards: int = 5
var _current_magnet_status: String = "待机"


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

	_load_sub_room("c1", true)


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


func _load_sub_room(room_id: String, show_intro: bool) -> void:
	current_room = room_id
	GameState.current_sub_room = "lv5_" + room_id

	if is_instance_valid(stage):
		stage.queue_free()
		await get_tree().process_frame

	# Level 5 uses stable gravity (NO scene rotation!)
	stage = Node2D.new()
	stage.position = Vector2(960, 540)
	add_child(stage)

	match room_id:
		"c1":
			_build_grid_room("res://assets/levels/lv5_data/level5_c1.json", true, show_intro)
		"c2":
			_build_grid_room("res://assets/levels/lv5_data/level5_c2.json", false, show_intro)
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
		stage.add_child(_make_tile_panel(wr, Color(0.14, 0.18, 0.26, 0.92), Color(0.32, 0.40, 0.52), 2))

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
				stage.add_child(_make_tile_panel(br, Color(0.14, 0.18, 0.26, 0.92), Color(0.32, 0.40, 0.52), 2))
				run_start = -1
	if run_start != -1:
		var br := _cell_rect(run_start, GRID_N - 1, GRID_N - run_start, 1)
		_add_solid_rect(br, false)
		solid_rects.append(br)
		stage.add_child(_make_tile_panel(br, Color(0.14, 0.18, 0.26, 0.92), Color(0.32, 0.40, 0.52), 2))

	# 3. Blue One-Way Platforms ('P'), merged horizontally per row
	for y in range(1, GRID_N - 1):
		var row_str: String = grid[y]
		var p_start := -1
		for x in range(1, GRID_N - 1):
			if row_str[x] == "P":
				if p_start == -1:
					p_start = x
			else:
				if p_start != -1:
					var pr := _cell_rect(p_start, y, x - p_start, 1)
					_add_solid_rect(pr, true)
					one_way_rects.append(pr)
					stage.add_child(_make_tile_panel(pr, Color(0.12, 0.34, 0.78, 0.92), Color(0.45, 0.72, 1.0), 2))
					p_start = -1
		if p_start != -1:
			var pr := _cell_rect(p_start, y, (GRID_N - 1) - p_start, 1)
			_add_solid_rect(pr, true)
			one_way_rects.append(pr)
			stage.add_child(_make_tile_panel(pr, Color(0.12, 0.34, 0.78, 0.92), Color(0.45, 0.72, 1.0), 2))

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
				_spawn_log_shard("%s_%d_%d" % [current_room, x, y], x, y)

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
			GameState.set_objective("隔离区（无旋转）：贴近青色磁吸平台按住 [SPACE] 吸附蓄力并松手弹射，按 [E] 删除 3 份残留 FILE")
			shell.show_dialogue([
				{"speaker": "system", "text": "[翻转场解除] 病毒核心已被破坏，逆转协议失效，世界恢复稳定重力！"},
				{"speaker": "panda", "text": "不能再旋转场景了，但我的【磁吸协议】上线了！\n贴近青色磁吸平台按住 [SPACE] 吸附蓄力，松手沿表面法线弹射，空中按住 [SPACE] 还能接力吸附下一块！"},
				{"speaker": "panda", "text": "这一关零致死，先练熟上弹、平弹和空中接力，把 3 份红色病毒残留 FILE 全部清掉！"}
			])
		else:
			GameState.set_objective("权限控制中心：结合磁吸与悬停躲避受污染平台/扫描光束/病毒，依次触碰 R、W、X 权限开关")
			shell.show_dialogue([
				{"speaker": "system", "text": "[权限控制中心] 管理员的 读(R) / 写(W) / 执行(X) 三项权限已被吊销。"},
				{"speaker": "panda", "text": "小心三道考验：蓄力过半越过红色污染平台、挂在磁吸条上【悬停】等红光扫过、再控制蓄力避开顶部巡逻病毒！"}
			])


func _make_magnet_visual(r: Rect2, powered: bool) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	_apply_magnet_style(p, powered)

	# Inner crisp magnet stripes (U-pole / chevron bars)
	var is_vert := r.size.y > r.size.x
	var stripe_count := maxi(1, int((r.size.y if is_vert else r.size.x) / CELL))
	for i in range(stripe_count):
		var stripe := ColorRect.new()
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_vert:
			stripe.position = Vector2(5, float(i) * CELL + CELL * 0.35)
			stripe.size = Vector2(r.size.x - 10, 5)
		else:
			stripe.position = Vector2(float(i) * CELL + CELL * 0.35, 5)
			stripe.size = Vector2(5, r.size.y - 10)
		stripe.color = Color(1.0, 1.0, 1.0, 0.55)
		p.add_child(stripe)
	return p


func _apply_magnet_style(p: Panel, powered: bool) -> void:
	var sb := StyleBoxFlat.new()
	if powered:
		sb.bg_color = Color(0.06, 0.78, 0.90, 0.96)
		sb.border_color = Color(0.65, 1.0, 1.0, 1.0)
		sb.shadow_color = Color(0.1, 0.95, 1.0, 0.55)
		sb.shadow_size = 6
	else:
		sb.bg_color = Color(0.32, 0.36, 0.42, 0.92)
		sb.border_color = Color(0.50, 0.54, 0.60, 0.9)
		sb.shadow_size = 0
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	p.add_theme_stylebox_override("panel", sb)


func _power_magnet(entry: Dictionary) -> void:
	if entry["powered"]:
		return
	entry["powered"] = true
	var p: Panel = entry["panel"]
	_apply_magnet_style(p, true)
	# 0.3s bright cyan activation pulse (design.md §8.9)
	p.modulate = Color(1.8, 2.0, 2.0, 1.0)
	var tw := create_tween()
	tw.tween_property(p, "modulate", Color.WHITE, 0.32).set_trans(Tween.TRANS_CUBIC)


func _spawn_log_shard(shard_key: String, gx: int, gy: int) -> void:
	if _collected_shards.has(shard_key):
		return
	var pos := _cell_center(float(gx), float(gy))
	var panel := Panel.new()
	panel.position = pos - Vector2(10, 10)
	panel.size = Vector2(20, 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.86, 0.22, 0.96)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color.WHITE
	panel.add_theme_stylebox_override("panel", sb)
	stage.add_child(panel)

	# Bind looping tween directly to `panel` so freeing `panel` can NEVER hang Godot's Tween loop!
	var tw := panel.create_tween().set_loops()
	tw.tween_property(panel, "position:y", pos.y - 14.0, 0.65).set_trans(Tween.TRANS_SINE)
	tw.tween_property(panel, "position:y", pos.y - 6.0, 0.65).set_trans(Tween.TRANS_SINE)

	var area := Area2D.new()
	area.position = pos
	var sh := CollisionShape2D.new()
	var rc := RectangleShape2D.new()
	rc.size = Vector2(CELL * 1.0, CELL * 1.0)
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
	var f_sp := Sprite2D.new()
	f_sp.texture = load(LV5_DIR + "user_unlocked.png")
	f_sp.position = f_pos
	f_sp.scale = Vector2(0.55, 0.55)
	f_sp.modulate = Color(0.5, 0.55, 0.6, 0.28)
	stage.add_child(f_sp)

	var f_unlocked := {"val": false}
	var f_area := Area2D.new()
	f_area.position = f_pos
	var fsh := CollisionShape2D.new()
	var frc := RectangleShape2D.new()
	frc.size = Vector2(CELL * 1.4, CELL * 1.4)
	fsh.shape = frc
	f_area.add_child(fsh)
	f_area.body_entered.connect(func(b: Node2D) -> void:
		if f_unlocked["val"] and b is MagnetPlayer:
			f_unlocked["val"] = false
			AudioManager.play_sfx("clear")
			GameState.request_glitch(0.65, 0.28)
			GameState.push_log("三份病毒 FILE 清理完毕！进入【权限控制中心 (C2)】")
			_load_sub_room("c2", true)
	)
	stage.add_child(f_area)

	# 3 Virus Residual FILEs from state_gates
	var gates: Array = mech.get("state_gates", [])
	for idx in range(gates.size()):
		var g: Dictionary = gates[idx]
		var src: Array = g["source"]
		var pos := _cell_center(float(src[0]), float(src[1]))
		var sp := Sprite2D.new()
		sp.texture = load(LV5_DIR + "virus_file.png")
		sp.position = pos
		sp.scale = Vector2(0.45, 0.45)
		stage.add_child(sp)

		var btn := InteractiveMechanism.new()
		btn.position = pos
		btn.one_shot = true
		var sh := CollisionShape2D.new()
		var rc := RectangleShape2D.new()
		rc.size = Vector2(CELL * 1.3, CELL * 1.3)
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
				f_sp.modulate = Color(1.15, 1.3, 1.1, 1.0)
				GameState.push_log("已删除 FILE #3/3！M5/M6 通电，顶部【用户文件夹】已解锁！")
				GameState.set_objective("利用 M5 → M6 空中接力平弹至顶部，走进【用户文件夹】进入挑战 2")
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
	t_sensor.position = t_rect.get_center() - Vector2(0, 6)
	var tsh := CollisionShape2D.new()
	var trc := RectangleShape2D.new()
	# Strictly <= visual width (design.md §8.8)
	trc.size = Vector2(t_rect.size.x - 4.0, 12.0)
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
	v_area.position = _cell_center(24.0, 11.0)
	var vsp := Sprite2D.new()
	vsp.texture = load("res://assets/levels/lv4_c1/enemy_top.png")
	var vscale := (CELL * 1.05) / maxf(vsp.texture.get_width(), 1.0)
	vsp.scale = Vector2(vscale, vscale)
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
	var q_panel := _make_tile_panel(Rect2(q_pos - Vector2(22, 16), Vector2(44, 32)), Color(0.16, 0.85, 0.36, 0.96), Color.WHITE, 2)
	q_panel.visible = false
	var qlbl := Label.new()
	qlbl.text = "Close"
	qlbl.position = Vector2(3, 5)
	qlbl.add_theme_font_size_override("font_size", 14)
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
		GameState.push_log("已关闭用户文件夹！正在返回已恢复的系统桌面……")
		_load_sub_room("end", true)
	)
	stage.add_child(q_btn)

	# 5. Three Touch-Activated Permission Switches (R, W, X) from state_gates
	var perm_names := ["R 读", "W 写", "X 执行"]
	var gates: Array = mech.get("state_gates", [])
	for idx in range(gates.size()):
		var g: Dictionary = gates[idx]
		var src: Array = g["source"]
		var pos := _cell_center(float(src[0]), float(src[1]))
		var sw_panel := _make_tile_panel(Rect2(pos - Vector2(15, 15), Vector2(30, 30)), Color(0.12, 0.72, 0.96, 0.96), Color.WHITE, 2)
		var sw_lbl := Label.new()
		sw_lbl.text = perm_names[idx].substr(0, 1)
		sw_lbl.position = Vector2(8, 3)
		sw_lbl.add_theme_font_size_override("font_size", 16)
		sw_lbl.add_theme_color_override("font_color", Color.WHITE)
		sw_panel.add_child(sw_lbl)
		stage.add_child(sw_panel)

		var sw_area := Area2D.new()
		sw_area.position = pos
		var ssh := CollisionShape2D.new()
		var src_r := RectangleShape2D.new()
		src_r.size = Vector2(CELL * 1.25, CELL * 1.25)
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

	# Authentic SECURITY CENTER / SYSTEM VERIFICATION panel
	var card := PanelContainer.new()
	card.position = Vector2(-340, -250)
	card.size = Vector2(680, 410)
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
