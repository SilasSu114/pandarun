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
var _room_shard_keys: Array[String] = []  # shards belonging to the current sub-room
var _total_shards: int = 8
var _current_magnet_status: String = "待机"

# Dynamic per-frame actors for C3 (moving magnets) & C4 (rising purge laser)
var _moving_magnets: Array[Dictionary] = []
var _purge_active: bool = false
var _purge_y: float = 0.0
var _purge_node: Node2D = null
var _end_security_card: Sprite2D = null
var _end_verify_masks: Dictionary = {}
var _purge_speed: float = 1.20 * CELL


func _ready() -> void:
	GameState.current_level = 5
	GameState.reset_level_flags()
	AudioManager.play_bgm("lv4_5")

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
	_room_shard_keys.clear()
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


func _add_platform_rect(r: Rect2) -> StaticBody2D:
	# Pass-through from BELOW, solid on TOP, LEFT, and RIGHT (no sideways clipping!)
	var body := StaticBody2D.new()
	body.position = r.get_center()

	# 1. Top landing surface (blocks falling down, lets player jump/launch up from below)
	var sh_top := CollisionShape2D.new()
	var rc_top := RectangleShape2D.new()
	rc_top.size = r.size
	sh_top.shape = rc_top
	sh_top.one_way_collision = true
	body.add_child(sh_top)

	# 2. Left & Right side blockers (one-way inward so moving sideways never clips inside, while upward motion passes!)
	var side_h := maxf(4.0, r.size.y - 6.0)
	var sh_left := CollisionShape2D.new()
	var rc_left := RectangleShape2D.new()
	rc_left.size = Vector2(side_h, 6.0)
	sh_left.shape = rc_left
	sh_left.position = Vector2(-r.size.x * 0.5 + 3.0, 2.0)
	sh_left.rotation = -PI * 0.5
	sh_left.one_way_collision = true
	body.add_child(sh_left)

	var sh_right := CollisionShape2D.new()
	var rc_right := RectangleShape2D.new()
	rc_right.size = Vector2(side_h, 6.0)
	sh_right.shape = rc_right
	sh_right.position = Vector2(r.size.x * 0.5 - 3.0, 2.0)
	sh_right.rotation = PI * 0.5
	sh_right.one_way_collision = true
	body.add_child(sh_right)

	stage.add_child(body)
	return body


func _missing_room_shards() -> int:
	var miss := 0
	for k in _room_shard_keys:
		if not _collected_shards.has(k):
			miss += 1
	return miss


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
		np.texture = load("res://assets/levels/lv4_c1/xp_bar_plain.png")
		np.patch_margin_left = 8
		np.patch_margin_top = 5
		np.patch_margin_right = 8
		np.patch_margin_bottom = 5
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
		bg.modulate = Color(0.84, 0.87, 0.92, 1.0)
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
					_add_platform_rect(pr)
					one_way_rects.append(pr)
					stage.add_child(_make_oneway_platform_visual(pr))
					p_start = -1
		if p_start != -1:
			var sx := 1 if p_start == 2 else p_start
			var pr := _cell_rect(sx, y, (GRID_N - 1) - sx, 1)
			_add_platform_rect(pr)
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
		var is_pow := init_pow.has(mid)
		var entry: Dictionary
		if is_c1 and mid == "M4":
			entry = _make_moving_magnet(mid, mr, mr.get_center(), mr.get_center() + Vector2(0.0, 5.5 * CELL), 3.0, is_pow)
			entry["launch_mult"] = 1.50
		elif is_c1 and mid == "M6":
			entry = _make_moving_magnet(mid, mr, mr.get_center(), mr.get_center() + Vector2(0.0, 6.5 * CELL), 3.1, is_pow)
		elif (not is_c1) and mid == "M1":
			entry = _make_moving_magnet(mid, mr, mr.get_center() - Vector2(0.0, 1.2 * CELL), mr.get_center() + Vector2(0.0, 1.2 * CELL), 2.6, is_pow)
		elif (not is_c1) and mid == "M3":
			entry = _make_moving_magnet(mid, mr, mr.get_center(), mr.get_center() + Vector2(0.0, 5.5 * CELL), 3.0, is_pow)
			entry["launch_mult"] = 1.42
		elif (not is_c1) and mid == "M5":
			entry = _make_moving_magnet(mid, mr, mr.get_center() - Vector2(0.0, 2.5 * CELL), mr.get_center() + Vector2(0.0, 5.5 * CELL), 3.1, is_pow)
		else:
			_add_solid_rect(mr, false)
			# Note: horizontal floor/platform pads also act as landing surfaces for arc preview
			one_way_rects.append(mr)
			var panel := _make_magnet_visual(mr, is_pow)
			stage.add_child(panel)
			entry = {"id": mid, "rect": mr, "powered": is_pow, "panel": panel}
			if is_c1 and (mid == "M3" or mid == "M5"):
				entry["launch_mult"] = 0.88
			elif (not is_c1) and mid == "M4":
				entry["launch_mult"] = 0.80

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
				{"speaker": "panda", "text": "好像…成功了？"},
				{"speaker": "panda", "text": "等等，核心碎了，可它留下了好多东西"},
				{"speaker": "panda", "text": "到处都是病毒的残留文件，道路全被堵住了"},
				{"speaker": "panda", "text": "一个一个清掉它们，路才会重新连起来，露出我们需要的东西"}
			])
		else:
			GameState.set_objective("权限控制中心：结合磁吸与悬停躲避受污染平台/扫描光束/病毒，依次触碰 R、W、X 权限开关")
			shell.show_dialogue([
				{"speaker": "panda", "text": "这里的东西全被锁上了…"},
				{"speaker": "panda", "text": "偶的 读(R)、写(W)、执行(X) 权限全被吊销了，得把它们依次找回来！"},
				{"speaker": "panda", "text": "小心污染平台和红光扫描，拿回全部权限再点红叉关掉这里，偶们就能回桌面了！"}
			])


func _make_magnet_visual(r: Rect2, powered: bool, overload: bool = false) -> Control:
	var np := NinePatchRect.new()
	np.position = r.position
	np.size = r.size
	np.patch_margin_left = 10
	np.patch_margin_top = 10
	np.patch_margin_right = 10
	np.patch_margin_bottom = 10
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_magnet_style(np, powered, overload)
	return np


func _apply_magnet_style(p: Control, powered: bool, overload: bool = false) -> void:
	var np := p as NinePatchRect
	if np:
		if not powered:
			np.texture = load(LV5_DIR + "magnet_unpowered.png")
		elif overload:
			np.texture = load(LV5_DIR + "magnet_overload.png")
		else:
			np.texture = load(LV5_DIR + "magnet_powered.png")
	p.modulate = Color.WHITE


func _power_magnet(entry: Dictionary) -> void:
	if entry["powered"]:
		return
	entry["powered"] = true
	var p: Control = entry["panel"]
	_apply_magnet_style(p, true)
	# 0.3s bright cyan activation pulse
	p.modulate = Color(1.6, 1.85, 1.85, 1.0)
	var tw := create_tween()
	tw.tween_property(p, "modulate", Color.WHITE, 0.32).set_trans(Tween.TRANS_CUBIC)


func _spawn_log_shard(shard_key: String, gx: float, gy: float) -> void:
	if not _room_shard_keys.has(shard_key):
		_room_shard_keys.append(shard_key)
	if _collected_shards.has(shard_key):
		return
	var pos := _cell_center(gx, gy)
	var sp := Sprite2D.new()
	sp.texture = load("res://assets/levels/lv5_c2/log_shard.png")
	var sc := 46.0 / maxf(sp.texture.get_height(), 1.0)
	sp.scale = Vector2(sc, sc)
	sp.position = pos
	stage.add_child(sp)

	# Bind looping tween directly to `sp` so freeing `sp` can NEVER hang Godot's Tween loop!
	var tw := sp.create_tween().set_loops()
	tw.tween_property(sp, "position:y", pos.y - 4.0, 0.65).set_trans(Tween.TRANS_SINE)
	tw.tween_property(sp, "position:y", pos.y + 2.0, 0.65).set_trans(Tween.TRANS_SINE)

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
			sp.queue_free()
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
	# Top User Folder F at (22, 7) — dimmed ghost until all 3 FILEs deleted!
	var f_pos := _cell_center(22.0, 7.0)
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
		if not f_unlocked["val"]:
			return
		var miss := _missing_room_shards()
		if miss > 0:
			AudioManager.play_sfx("death", 0.1)
			GameState.push_log("本小关还有 %d 份【LOG】未收集！必须集齐本关全部 LOG 才能进入下一关！" % miss)
			return
		f_unlocked["val"] = false
		f_btn.enabled = false
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.65, 0.28)
		GameState.push_log("三份病毒 FILE 与全部 LOG 收集完毕！进入【权限控制中心 (C2)】")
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
	# 1. Corrupted Platform T1: row 27, x=18..21 (3.0s warn -> 2.0s vanish -> restore; real Lv.4 Error Window art!)
	var t_rect := _cell_rect(18, 27, 4, 1)
	one_way_rects.append(t_rect)
	var t_body := _add_platform_rect(t_rect)
	var t_cols: Array[CollisionShape2D] = []
	for ch in t_body.get_children():
		if ch is CollisionShape2D:
			t_cols.append(ch)
	var err_tex: Texture2D = load("res://assets/levels/lv5_c2/error_platform.png")
	var t_vis := Sprite2D.new()
	t_vis.texture = err_tex
	var err_sc := t_rect.size.x / maxf(err_tex.get_width(), 1.0)
	t_vis.scale = Vector2(err_sc, err_sc)
	t_vis.position = Vector2(t_rect.get_center().x, t_rect.position.y + err_tex.get_height() * err_sc * 0.5)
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
				for c in t_cols:
					c.set_deferred("disabled", true)
			await get_tree().create_timer(2.0).timeout
			if is_instance_valid(t_vis):
				t_vis.modulate.a = 1.0
				for c in t_cols:
					c.set_deferred("disabled", false)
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

	# 3. Patrolling Virus on PX (row 11, x=22..30, speed = 2.0 cells/s)
	var v_p1 := _cell_center(22.0, 11.0)
	var v_p2 := _cell_center(30.0, 11.0)
	var v_area := Area2D.new()
	var vsp := Sprite2D.new()
	vsp.texture = load("res://assets/levels/lv4_c1/enemy_top.png")
	var vscale := (CELL * 1.25) / maxf(vsp.texture.get_width(), 1.0)
	vsp.scale = Vector2(vscale, vscale)
	var v_floor_y := _cell_center(26.0, 11.0).y + CELL * 0.5
	v_area.position = Vector2(_cell_center(26.0, 11.0).x, v_floor_y - vsp.texture.get_height() * vscale * 0.5 - 1.0)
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
	vtw.tween_property(v_area, "position:x", _cell_center(26.0, 11.0).x, v_dur * 0.5)

	# 4. Close Button Q at (20, 11) — real XP red X button, appears after X permission is restored!
	var q_pos := _cell_center(20.0, 11.0)
	var q_floor_y := q_pos.y + CELL * 0.5
	var q_tex: Texture2D = load("res://assets/levels/lv5_c2/close_x.png")
	var q_panel := Sprite2D.new()
	q_panel.texture = q_tex
	var q_sc := 52.0 / maxf(q_tex.get_width(), 1.0)
	q_panel.scale = Vector2(q_sc, q_sc)
	q_panel.position = Vector2(q_pos.x, q_floor_y - 20.0)
	q_panel.visible = false
	stage.add_child(q_panel)

	var perm_collected := {"count": 0, "total": 0}
	var q_btn := InteractiveMechanism.new()
	q_btn.position = q_pos
	q_btn.enabled = false
	var qsh := CollisionShape2D.new()
	var qrc := RectangleShape2D.new()
	qrc.size = Vector2(CELL * 1.6, CELL * 1.5)
	qsh.shape = qrc
	q_btn.add_child(qsh)
	q_btn.interacted.connect(func(_p: Node) -> void:
		if perm_collected["count"] < perm_collected["total"]:
			AudioManager.play_sfx("death", 0.1)
			GameState.push_log("必须集齐全部 R / W / X 三项权限（当前 %d/%d）才能过关！" % [perm_collected["count"], perm_collected["total"]])
			return
		var miss := _missing_room_shards()
		if miss > 0:
			AudioManager.play_sfx("death", 0.1)
			GameState.push_log("本小关还有 %d 份【LOG】未收集！必须集齐本关全部 LOG 才能进入下一关！" % miss)
			return
		q_btn.enabled = false
		AudioManager.play_sfx("clear")
		GameState.request_glitch(0.75, 0.35)
		GameState.push_log("权限控制中心通过！进入【内存总线 (C3)】……")
		_load_sub_room("c3", true)
	)
	stage.add_child(q_btn)

	# 5. Three Touch-Activated Permission Switches (R, W, X) from state_gates — ALL 3 required to unlock Close!
	var perm_names := ["R 读", "W 写", "X 执行"]
	var perm_textures := [
		"res://assets/levels/lv5_c2/perm_r.png",
		"res://assets/levels/lv5_c2/perm_w.png",
		"res://assets/levels/lv5_c2/perm_x.png",
	]
	var gates: Array = mech.get("state_gates", [])
	perm_collected["total"] = gates.size()
	for idx in range(gates.size()):
		var g: Dictionary = gates[idx]
		var src: Array = g["source"]
		var pos := _cell_center(float(src[0]), float(src[1]))
		var sw_floor_y := pos.y + CELL * 0.5
		var sw_tex: Texture2D = load(perm_textures[idx])
		var sw_panel := Sprite2D.new()
		sw_panel.texture = sw_tex
		sw_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var sw_sc := 42.0 / maxf(sw_tex.get_width(), 1.0)
		sw_panel.scale = Vector2(sw_sc, sw_sc)
		sw_panel.position = Vector2(pos.x, sw_floor_y - 21.0)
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
		var pname: String = perm_names[idx]
		sw_area.body_entered.connect(func(b: Node2D) -> void:
			if not triggered["done"] and b is MagnetPlayer and not b.is_dead:
				triggered["done"] = true
				perm_collected["count"] += 1
				sw_panel.modulate = Color(0.45, 1.3, 0.65, 0.75)
				AudioManager.play_sfx("pickup")
				GameState.request_glitch(0.45, 0.22)
				for pid in g_powers:
					if magnet_by_id.has(pid):
						_power_magnet(magnet_by_id[pid])
				if perm_collected["count"] >= perm_collected["total"]:
					q_panel.visible = true
					q_btn.enabled = true
					GameState.push_log("已取回【%s权限】（%d/%d）！R / W / X 三项权限全部集齐，【× Close】按钮已出现！" % [pname, perm_collected["count"], perm_collected["total"]])
					GameState.set_objective("走向红色【× Close】按钮按 [E] 关闭权限中心，进入内存总线 (C3)")
				else:
					GameState.push_log("已取回【%s权限】（%d/%d）！集齐全部 R / W / X 权限后解锁【× Close】出口！" % [pname, perm_collected["count"], perm_collected["total"]])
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

	# Blue Platforms: P1 & P2 pass-through from below; P3 (top exit) is FULL 4-sided solid so player MUST use R2 repel pad!
	for pr in [
		_cell_rect(15, 24, 13, 1),
		_cell_rect(4, 14, 16, 1),
	]:
		_add_platform_rect(pr)
		one_way_rects.append(pr)
		stage.add_child(_make_oneway_platform_visual(pr))

	var p3_r := _cell_rect(9, 6, 15, 1)
	_add_solid_rect(p3_r, false)
	solid_rects.append(p3_r)
	one_way_rects.append(p3_r)
	stage.add_child(_make_oneway_platform_visual(p3_r))

	# Purple Repel Pinball Pads:
	# R1 (4..6, 21..22): catches upward launch from M1 and bounces RIGHT onto P1!
	repel_list.append(_make_repel_pad("C3_R1", _cell_rect(4, 21, 3, 2), Vector2.RIGHT, 17.5, 9.5, "⇒"))
	# R2 (29..30, 7..11): catches rightward launch from vertical rail MV2 and bounces high UP-LEFT cleanly over P3!
	repel_list.append(_make_repel_pad("C3_R2", _cell_rect(29, 7, 2, 5), Vector2.LEFT, 14.0, 24.0, "⇐"))

	# Moving Magnet Rails (MV1 anti-cheese: x=12..20 & 0.94x lift so it lands cleanly on P2 without reaching R2!):
	# MV1: Horizontal slider gliding row 22 (2 cells above P1 -> easy W jump!), x=12..20
	var mv1 := _make_moving_magnet("C3_MV1", _cell_rect(19, 22, 3, 1), _cell_center(20.0, 22.0), _cell_center(12.0, 22.0), 4.0)
	mv1["launch_mult"] = 0.94
	magnet_list.append(mv1)
	# MV2: Vertical slider gliding col 16, y=9..11.5 (never crushes player on P2 -> attach RIGHT face & launch into R2!)
	magnet_list.append(_make_moving_magnet("C3_MV2", _cell_rect(16, 11, 1, 3), _cell_center(16.0, 11.5), _cell_center(16.0, 9.0), 3.8))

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
	ex_btn.one_shot = false
	var exsh := CollisionShape2D.new()
	var exrc := RectangleShape2D.new()
	exrc.size = Vector2(CELL * 2.4, CELL * 2.0)
	exsh.shape = exrc
	ex_btn.add_child(exsh)
	ex_btn.interacted.connect(func(_p: Node) -> void:
		var miss := _missing_room_shards()
		if miss > 0:
			AudioManager.play_sfx("death", 0.1)
			GameState.push_log("本小关还有 %d 份【LOG】未收集！必须集齐本关全部 LOG 才能进入下一关！" % miss)
			return
		ex_btn.enabled = false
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

	# Starting Safe Floor Magnet Pad M0 (widened to 7 cells x=6..12 & shifted right; 0.84x anti-cheese height!)
	var m0_r := _cell_rect(6, 33, 7, 1)
	_add_solid_rect(m0_r, false)
	one_way_rects.append(m0_r)
	var m0_p := _make_magnet_visual(m0_r, true)
	stage.add_child(m0_p)
	magnet_list.append({"id": "C4_M0", "rect": m0_r, "powered": true, "panel": m0_p, "launch_mult": 0.84})

	# Stepping platforms (pass-through from below, solid top/left/right): P1, P2, P3
	for pr in [
		_cell_rect(16, 25, 11, 1),
		_cell_rect(6, 17, 10, 1),
		_cell_rect(16, 8, 14, 1),
	]:
		_add_platform_rect(pr)
		one_way_rects.append(pr)
		stage.add_child(_make_oneway_platform_visual(pr))

	# 5 Orange 1.5s Overload Magnet Strips/Pads — vertical strips glide briskly with generous vertical travel!
	# All upward pads use 0.84x (~7.2 cells rise): strictly below P1/P2/P3 (8-9 cells) so player MUST relay via OV1/OV3/OV5!
	# Step 1: OV1 (col 7, moving vertically y=20.5..25.5, 5.0 cells) -> launch RIGHT onto P1
	magnet_list.append(_make_moving_overload_magnet("C4_OV1", _cell_rect(7, 21, 1, 5), _cell_center(7.0, 20.5), _cell_center(7.0, 25.5), 2.4, 1.5))
	# Step 2: OV2 pad on P1 (20..22, 25) -> launch UP into moving OV3 (col 23, y=12.5..17.5, 5.0 cells) -> launch LEFT onto P2
	var ov2 := _make_overload_magnet("C4_OV2", _cell_rect(20, 25, 3, 1), 1.5, one_way_rects)
	ov2["launch_mult"] = 0.84
	magnet_list.append(ov2)
	magnet_list.append(_make_moving_overload_magnet("C4_OV3", _cell_rect(23, 13, 1, 5), _cell_center(23.0, 12.5), _cell_center(23.0, 17.5), 2.2, 1.5))
	# Step 3: OV4 pad on P2 (8..10, 17) -> launch UP into moving OV5 (col 7, y=4.2..9.6, 5.4 cells) -> launch RIGHT onto P3!
	var ov4 := _make_overload_magnet("C4_OV4", _cell_rect(8, 17, 3, 1), 1.5, one_way_rects)
	ov4["launch_mult"] = 0.84
	magnet_list.append(ov4)
	magnet_list.append(_make_moving_overload_magnet("C4_OV5", _cell_rect(7, 4, 1, 5), _cell_center(7.0, 4.2), _cell_center(7.0, 9.6), 2.1, 1.5))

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
	esc_btn.one_shot = false
	var esh := CollisionShape2D.new()
	var erc := RectangleShape2D.new()
	erc.size = Vector2(CELL * 3.0, CELL * 2.2)
	esh.shape = erc
	esc_btn.add_child(esh)
	esc_btn.interacted.connect(func(_p: Node) -> void:
		var miss := _missing_room_shards()
		if miss > 0:
			AudioManager.play_sfx("death", 0.1)
			GameState.push_log("本小关还有 %d 份【LOG】未收集！请先拿取右侧 LOG 再逃生！" % miss)
			return
		esc_btn.enabled = false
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
	# Slightly lower C4 launch height for tighter, cleaner vertical control
	player.v_max = 24.0 * CELL
	player.v_min = 0.42 * player.v_max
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


func _make_moving_magnet(mid: String, start_rect: Rect2, p1: Vector2, p2: Vector2, period: float, initially_powered: bool = true) -> Dictionary:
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
	# Vertical strips are FULL 4-sided solid so player never passes through to the wrong launch face!
	sh.one_way_collision = not (start_rect.size.y > start_rect.size.x * 1.15)
	var rc := RectangleShape2D.new()
	rc.size = start_rect.size
	sh.shape = rc
	body.add_child(sh)
	stage.add_child(body)

	var r0 := Rect2(p1 - start_rect.size * 0.5, start_rect.size)
	var panel := _make_magnet_visual(r0, initially_powered)
	stage.add_child(panel)

	var entry := {"id": mid, "rect": r0, "powered": initially_powered, "panel": panel, "delta_pos": Vector2.ZERO}
	_moving_magnets.append({"body": body, "entry": entry, "p1": p1, "p2": p2, "period": period, "t": 0.0})
	return entry


func _make_overload_magnet(mid: String, r: Rect2, limit_s: float, one_way_rects: Array[Rect2]) -> Dictionary:
	_add_solid_rect(r, false)
	one_way_rects.append(r)
	var panel := _make_magnet_visual(r, true, true)
	stage.add_child(panel)

	var entry := {"id": mid, "rect": r, "powered": true, "panel": panel, "overload_limit": limit_s}
	entry["on_overheat"] = func() -> void:
		entry["powered"] = false
		_apply_magnet_style(panel, false)
		await get_tree().create_timer(1.2).timeout
		if is_instance_valid(panel):
			entry["powered"] = true
			_apply_magnet_style(panel, true, true)
	return entry


func _make_moving_overload_magnet(mid: String, start_rect: Rect2, p1: Vector2, p2: Vector2, period: float, limit_s: float) -> Dictionary:
	# Glowing hazard-orange rail track behind moving overload strip
	var rail := Line2D.new()
	rail.points = PackedVector2Array([p1, p2])
	rail.width = 4.0
	rail.default_color = Color(1.0, 0.52, 0.16, 0.55)
	stage.add_child(rail)

	var body := AnimatableBody2D.new()
	body.sync_to_physics = false
	body.position = p1
	var sh := CollisionShape2D.new()
	# Vertical strips are FULL 4-sided solid so player never passes through to the wrong launch face!
	sh.one_way_collision = not (start_rect.size.y > start_rect.size.x * 1.15)
	var rc := RectangleShape2D.new()
	rc.size = start_rect.size
	sh.shape = rc
	body.add_child(sh)
	stage.add_child(body)

	var r0 := Rect2(p1 - start_rect.size * 0.5, start_rect.size)
	var panel := _make_magnet_visual(r0, true, true)
	stage.add_child(panel)

	var entry := {"id": mid, "rect": r0, "powered": true, "panel": panel, "delta_pos": Vector2.ZERO, "overload_limit": limit_s}
	entry["on_overheat"] = func() -> void:
		entry["powered"] = false
		_apply_magnet_style(panel, false)
		await get_tree().create_timer(1.2).timeout
		if is_instance_valid(panel):
			entry["powered"] = true
			_apply_magnet_style(panel, true, true)
	_moving_magnets.append({"body": body, "entry": entry, "p1": p1, "p2": p2, "period": period, "t": 0.0})
	return entry


func _make_repel_pad(pid: String, r: Rect2, normal: Vector2, speed_cells: float, lift_cells: float, _glyph: String) -> Dictionary:
	var tr := TextureRect.new()
	tr.position = r.position
	tr.size = r.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if normal.x >= 0.0:
		tr.texture = load("res://assets/levels/lv5_c2/repel_pad_right.png")
	else:
		tr.texture = load("res://assets/levels/lv5_c2/repel_pad_left.png")
	stage.add_child(tr)
	return {"id": pid, "rect": r, "normal": normal, "speed_cells": speed_cells, "lift_cells": lift_cells, "panel": tr}


# ==============================================================================
# END: RESTORED DESKTOP + SYSTEM VERIFICATION FINALE (Preserved!)
# ==============================================================================
func _build_end() -> void:
	# Smoothly fade out tense Lv.4-5 combat BGM as we return to the peaceful restored desktop
	AudioManager.stop_bgm(1.5)
	var end_s := STAGE_SIZE / 1024.0
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/levels/lv5_end/end_bg.png")
	bg.scale = Vector2(end_s, end_s)
	stage.add_child(bg)

	# Outer containment walls — floor top sits flush on the blue XP taskbar top edge (stage_y = 362)!
	var t := 48.0
	_add_solid_rect(Rect2(Vector2(-480, 362.0), Vector2(960, 120.0)), false)
	_add_solid_rect(Rect2(Vector2(-480, -480), Vector2(t, 960)), false)
	_add_solid_rect(Rect2(Vector2(480 - t, -480), Vector2(t, 960)), false)

	# Authentic PSD SYSTEM VERIFICATION window (hidden until VERIFY is pressed!)
	var win_sp := Sprite2D.new()
	win_sp.texture = load("res://assets/levels/lv5_end/end_verify_window.png")
	win_sp.position = Vector2(14.8, 5.6)
	win_sp.scale = Vector2(end_s, end_s)
	win_sp.visible = false
	_end_security_card = win_sp
	stage.add_child(win_sp)

	# Pixel-matched Win98 body gray masks over the 3 check rows + footer for line-by-line self-check reveal!
	const WIN_BG := Color(211.0 / 255.0, 207.0 / 255.0, 204.0 / 255.0, 1.0)
	var half_w := 626.0 * 0.5
	var half_h := 435.0 * 0.5
	var row_masks: Array = []
	for rb in [
		[112.0, 146.0],  # 感染文件 -> 已清除
		[152.0, 186.0],  # 病毒核心 -> 已破坏
		[192.0, 234.0],  # 管理员权限 -> 已恢复
	]:
		var y1: float = rb[0]
		var y2: float = rb[1]
		var lm := ColorRect.new()
		lm.position = Vector2(218.0 - half_w, y1 - half_h)
		lm.size = Vector2(194.0, y2 - y1)
		lm.color = WIN_BG
		win_sp.add_child(lm)

		var rm := ColorRect.new()
		rm.position = Vector2(412.0 - half_w, y1 - half_h)
		rm.size = Vector2(186.0, y2 - y1)
		rm.color = WIN_BG
		var chk_lbl := Label.new()
		chk_lbl.text = "自检中..."
		chk_lbl.position = Vector2(14.0, 2.0)
		chk_lbl.add_theme_font_size_override("font_size", 21)
		chk_lbl.add_theme_color_override("font_color", Color(0.68, 0.42, 0.04))
		chk_lbl.visible = false
		rm.add_child(chk_lbl)
		win_sp.add_child(rm)
		row_masks.append({"left": lm, "right": rm, "chk": chk_lbl})

	var footer_mask := ColorRect.new()
	footer_mask.position = Vector2(218.0 - half_w, 274.0 - half_h)
	footer_mask.size = Vector2(380.0, 74.0)
	footer_mask.color = WIN_BG
	win_sp.add_child(footer_mask)
	_end_verify_masks = {"rows": row_masks, "footer": footer_mask}

	# Authentic PSD VERIFY button (visible immediately on the clean restored desktop!)
	var ver_pos := Vector2(17.6, 331.2)
	var ver_sp := Sprite2D.new()
	ver_sp.texture = load("res://assets/levels/lv5_end/end_verify_btn.png")
	ver_sp.position = ver_pos
	ver_sp.scale = Vector2(end_s, end_s)
	stage.add_child(ver_sp)

	var ver_btn := InteractiveMechanism.new()
	ver_btn.position = ver_pos
	ver_btn.one_shot = true
	var vsh := CollisionShape2D.new()
	var vrc := RectangleShape2D.new()
	vrc.size = Vector2(260, 110)
	vsh.shape = vrc
	ver_btn.add_child(vsh)
	ver_btn.interacted.connect(_on_verify_completed)
	stage.add_child(ver_btn)

	player = MagnetPlayer.new()
	player.configure_grid(46.0)
	player.position = Vector2(-320, 336.0)
	stage.add_child(player)
	GameState.set_objective("最终一步：走到中央【VERIFY】按钮处，按 [E] 完成身份认证！")
	GameState.push_log("已回到恢复正常的系统桌面！按下 VERIFY 完成身份验证。")


func _on_verify_completed(_p: Node) -> void:
	AudioManager.play_sfx("victory", 0.0)
	AudioManager.play_bgm("victory", -7.5, 2.2)
	player.set_physics_frozen(true)
	GameState.request_glitch(0.6, 0.3)

	# 1. Pop in authentic PSD SYSTEM VERIFICATION window first!
	if is_instance_valid(_end_security_card):
		var target_scale := Vector2(STAGE_SIZE / 1024.0, STAGE_SIZE / 1024.0)
		_end_security_card.visible = true
		_end_security_card.scale = target_scale * 0.76
		_end_security_card.modulate.a = 0.0
		var ctw := _end_security_card.create_tween().set_parallel(true)
		ctw.tween_property(_end_security_card, "scale", target_scale, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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

	# 2. Run line-by-line self-check confirmation on the PSD SYSTEM VERIFICATION window!
	await get_tree().create_timer(0.42).timeout
	var rows: Array = _end_verify_masks.get("rows", [])
	for r in rows:
		var lm: ColorRect = r["left"]
		var rm: ColorRect = r["right"]
		var chk: Label = r["chk"]
		if not is_instance_valid(lm) or not is_instance_valid(rm):
			break
		# Reveal item name + blink "自检中..."
		lm.visible = false
		chk.visible = true
		AudioManager.play_sfx("ui_click", 0.05)
		await get_tree().create_timer(0.36).timeout
		if not is_instance_valid(rm):
			break
		# Reveal confirmed blue PSD status ("已清除" / "已破坏" / "已恢复") with subtle green flash!
		chk.visible = false
		rm.color = Color(0.32, 1.0, 0.56, 0.62)
		AudioManager.play_sfx("pickup", 0.06, -2.0)
		var ftw := rm.create_tween()
		ftw.tween_property(rm, "color:a", 0.0, 0.24).set_trans(Tween.TRANS_SINE)
		ftw.finished.connect(func() -> void:
			if is_instance_valid(rm):
				rm.visible = false
		)
		await get_tree().create_timer(0.26).timeout

	# Reveal "SYSTEM RESTORED / WELCOME BACK PANDA GUARDIAN"
	var footer_mask: ColorRect = _end_verify_masks.get("footer")
	if is_instance_valid(footer_mask):
		AudioManager.play_sfx("clear", 0.0)
		var btw := footer_mask.create_tween()
		btw.tween_property(footer_mask, "color:a", 0.0, 0.42).set_trans(Tween.TRANS_SINE)
		btw.finished.connect(func() -> void:
			if is_instance_valid(footer_mask):
				footer_mask.visible = false
		)
		await get_tree().create_timer(0.65).timeout

	# 3. Pop up the ending dialogue, then credits!
	shell.dialogue_finished.connect(_show_victory_credits, CONNECT_ONE_SHOT)
	shell.show_dialogue([
		{"speaker": "panda", "text": "到了……这就是最后的认证界面"},
		{"speaker": "panda", "text": "偶等这一天等好久了…都快不记得干净的电脑是什么样了"},
		{"speaker": "panda", "text": "按下它吧，偶的身份需要有泥作证"},
		{"speaker": "panda", "text": "谢谢你！"}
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
