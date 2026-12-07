extends Node2D

const STAGE_SIZE := 960.0
const PSD_SIZE := 1024.0
const S := STAGE_SIZE / PSD_SIZE  # 0.9375
const ASSET_DIR := "res://assets/levels/lv1_circuit/"

var stage: RotationStage
var shell: StageShell
var player: Player
var relay_sprite: Sprite2D
var relay_collected: bool = false
var exit_gate: InteractiveMechanism
var exit_sprites: Array[Sprite2D] = []
var exit_sparks: CPUParticles2D


func _ready() -> void:
	GameState.current_level = 1
	GameState.current_sub_room = "lv1_circuit"
	GameState.reset_level_flags()
	AudioManager.play_bgm("lv1_3")

	shell = StageShell.new()
	shell.dialogue_finished.connect(func() -> void:
		if is_instance_valid(player):
			player.set_physics_frozen(false)
		stage.allow_player_rotation = true
	)
	add_child(shell)

	stage = RotationStage.new()
	stage.position = Vector2(960, 540)
	stage.allow_player_rotation = false
	stage.rotation_finished.connect(func(steps: int) -> void:
		shell.set_rotation_angle(steps)
		GameState.push_log("舞台已顺时针旋转至 %d°" % [steps * 90])
	)
	add_child(stage)

	_build_real_background()
	_build_bezel_walls()
	_build_real_psd_obstacles()
	_build_real_relay_and_exit()
	_spawn_player()
	player.set_physics_frozen(true)
	GameState.set_objective("获取右侧发光的【继电器】，解锁并进入左侧【F_PANEL 出口】")
	shell.show_dialogue([
		{"speaker": "panda", "text": "这里是主板底层电路区！按 [A/D] 左右移动，[W] 跳跃。"},
		{"speaker": "panda", "text": "遇到跳不过去的高台时，按 [SPACE] 就能顺时针旋转整个电路板！"},
		{"speaker": "panda", "text": "先去拿到右侧发光的【继电器】，再前往左侧【F_PANEL】出口离开这里吧！"}
	])


func _psd_rect_to_stage(x1: float, y1: float, x2: float, y2: float) -> Rect2:
	var pos := Vector2((x1 - 512.0) * S, (y1 - 512.0) * S)
	var sz := Vector2((x2 - x1) * S, (y2 - y1) * S)
	return Rect2(pos, sz)


func _build_real_background() -> void:
	var sp := Sprite2D.new()
	sp.texture = load(ASSET_DIR + "bg_only.png")
	sp.scale = Vector2(S, S)
	stage.add_child(sp)


func _build_bezel_walls() -> void:
	# Exact inner playable circuit board border measured from PSD: [56..968, 55..969]
	var inner := _psd_rect_to_stage(56, 55, 968, 969)
	var t := 48.0
	_add_collider(Vector2(inner.get_center().x, inner.end.y + t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(Vector2(inner.get_center().x, inner.position.y - t * 0.5), Vector2(STAGE_SIZE + t, t))
	_add_collider(Vector2(inner.position.x - t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))
	_add_collider(Vector2(inner.end.x + t * 0.5, inner.get_center().y), Vector2(t, STAGE_SIZE + t))


func _build_real_psd_obstacles() -> void:
	# 100% real PSD layers + pixel-exact invisible StaticBody2D colliders (zero whiteboxes!)
	var obstacles := [
		["layer_02.png", 864, 541, 970, 969],  # Right tall PANda CQC capacitor
		["layer_03.png", 703, 55, 809, 379],   # Top-right PANda CQC capacitor
		["layer_04.png", 290, 554, 621, 666],  # Center horizontal PANda CQC capacitor
		["layer_05.png", 290, 298, 396, 663],  # Center vertical PANda CQC capacitor
		["layer_06.png", 762, 861, 873, 970],  # Bottom-right glowing green chip
		["layer_07.png", 431, 861, 542, 970],  # Bottom-center glowing green chip
	]
	for item in obstacles:
		var sp := Sprite2D.new()
		sp.texture = load(ASSET_DIR + item[0])
		sp.scale = Vector2(S, S)
		stage.add_child(sp)

		var r := _psd_rect_to_stage(item[1], item[2], item[3], item[4])
		_add_collider(r.get_center(), r.size)


func _add_collider(center: Vector2, sz: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = center
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = sz
	shape.shape = rect
	body.add_child(shape)
	stage.add_child(body)


func _build_real_relay_and_exit() -> void:
	# Relay collectible (layer_08.png) at exact PSD bbox (862, 465, 963, 527)
	var relay_rect := _psd_rect_to_stage(862, 465, 963, 527)
	relay_sprite = Sprite2D.new()
	relay_sprite.texture = load(ASSET_DIR + "layer_08.png")
	relay_sprite.scale = Vector2(S, S)
	stage.add_child(relay_sprite)

	# Gentle neon pulse on relay (bound to relay_sprite)
	var rtw := relay_sprite.create_tween().set_loops()
	rtw.tween_property(relay_sprite, "modulate", Color(1.25, 1.35, 1.1, 1.0), 0.7)
	rtw.tween_property(relay_sprite, "modulate", Color(0.92, 1.0, 0.92, 1.0), 0.7)

	var relay_area := InteractiveMechanism.new()
	relay_area.position = relay_rect.get_center()
	relay_area.one_shot = true
	var rshape := CollisionShape2D.new()
	var rbox := RectangleShape2D.new()
	rbox.size = relay_rect.size
	rshape.shape = rbox
	relay_area.add_child(rshape)
	relay_area.interacted.connect(_on_relay_collected)
	stage.add_child(relay_area)

	# F_PANEL Exit (layer_09.png + layer_10.png) at exact PSD bbox (48, 395, 189, 638)
	var exit_rect := _psd_rect_to_stage(48, 395, 189, 638)
	for fn in ["layer_09.png", "layer_10.png"]:
		var esp := Sprite2D.new()
		esp.texture = load(ASSET_DIR + fn)
		esp.scale = Vector2(S, S)
		esp.modulate = Color(0.45, 0.48, 0.55, 0.75)  # Dimmed while locked
		stage.add_child(esp)
		exit_sprites.append(esp)

	exit_sparks = CPUParticles2D.new()
	exit_sparks.position = exit_rect.get_center()
	exit_sparks.emitting = false
	exit_sparks.amount = 18
	exit_sparks.lifetime = 0.7
	exit_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	exit_sparks.emission_rect_extents = exit_rect.size * 0.4
	exit_sparks.gravity = Vector2(0, -40)
	exit_sparks.scale_amount_min = 4.0
	exit_sparks.scale_amount_max = 7.0
	exit_sparks.color = Color(0.3, 1.0, 0.65, 0.9)
	stage.add_child(exit_sparks)

	exit_gate = InteractiveMechanism.new()
	exit_gate.position = exit_rect.get_center()
	exit_gate.enabled = false
	var eshape := CollisionShape2D.new()
	var ebox := RectangleShape2D.new()
	ebox.size = exit_rect.size + Vector2(20, 20)
	eshape.shape = ebox
	exit_gate.add_child(eshape)
	exit_gate.interacted.connect(_on_exit_entered)
	stage.add_child(exit_gate)


func _on_relay_collected(_p: Node) -> void:
	if relay_collected:
		return
	relay_collected = true
	relay_sprite.visible = false
	AudioManager.play_sfx("pickup")
	GameState.request_glitch(0.5, 0.25)
	_spawn_burst(_psd_rect_to_stage(862, 465, 963, 527).get_center(), Color(0.45, 1.0, 0.55))

	exit_gate.enabled = true
	exit_sparks.emitting = true
	for esp in exit_sprites:
		esp.modulate = Color(1.15, 1.25, 1.1, 1.0)
	GameState.push_log("已获取【继电器】！左侧 F_PANEL 接口已通电激活。")
	GameState.set_objective("旋转电路板前往左侧发光的【F_PANEL 接口】并按 [E] 进入下一关")


func _on_exit_entered(_p: Node) -> void:
	AudioManager.play_sfx("clear")
	SaveManager.unlock_level(2)
	player.set_physics_frozen(true)
	stage.allow_player_rotation = false
	GameState.request_glitch(0.8, 0.35)
	GameState.push_log("F_PANEL 已连通！底层电路脱离成功。")
	shell.dialogue_finished.connect(func() -> void:
		var fade_layer := CanvasLayer.new()
		fade_layer.layer = 110
		fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(fade_layer)
		var fade := ColorRect.new()
		fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		fade.color = Color(0, 0, 0, 0)
		fade_layer.add_child(fade)
		var tw := fade_layer.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(fade, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		tw.finished.connect(func() -> void:
			get_tree().change_scene_to_file("res://scenes/ui/xp_boot_transition.tscn")
		)
	, CONNECT_ONE_SHOT)
	shell.show_dialogue([
		{"speaker": "panda", "text": "干得不错！"},
		{"speaker": "panda", "text": "接下来就是正式开始了，我们要去破坏病毒的核心"},
		{"speaker": "panda", "text": "让我们出发吧！"}
	])


func _spawn_burst(pos: Vector2, col: Color) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 24
	p.lifetime = 0.45
	p.spread = 180.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 240.0
	p.scale_amount_min = 5.0
	p.scale_amount_max = 9.0
	p.color = col
	stage.add_child(p)
	p.emitting = true
	get_tree().create_timer(0.6).timeout.connect(p.queue_free)


func _spawn_player() -> void:
	player = Player.new()
	# Spawn on bottom-left of inner circuit board (right above bottom bezel)
	var spawn := _psd_rect_to_stage(160, 860, 220, 960).get_center()
	player.position = spawn
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(44, 54)
	col.shape = rect
	player.add_child(col)
	stage.add_child(player)
