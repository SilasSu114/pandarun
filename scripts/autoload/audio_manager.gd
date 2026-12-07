extends Node

var _sfx_cache: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _bgm_active: AudioStreamPlayer
var _typing_player: AudioStreamPlayer
var _current_bgm_key: String = ""
var _bgm_tween: Tween
var _last_glitch_ms: int = 0

const SFX_PATHS := {
	"jump": "res://assets/audio/sfx/jump.wav",
	"rotate": "res://assets/audio/sfx/rotate.wav",
	"interact": "res://assets/audio/sfx/interact.wav",
	"pickup": "res://assets/audio/sfx/pickup.wav",
	"death": "res://assets/audio/sfx/death.wav",
	"clear": "res://assets/audio/sfx/clear.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
	"ui_confirm": "res://assets/audio/sfx/ui_confirm.wav",
	"victory": "res://assets/audio/sfx/victory.wav",
	"glitch_1": "res://assets/audio/sfx/glitch_1.wav",
	"glitch_2": "res://assets/audio/sfx/glitch_2.wav",
	"glitch_3": "res://assets/audio/sfx/glitch_3.wav",
	"glitch_4": "res://assets/audio/sfx/glitch_4.wav",
	"typing": "res://assets/audio/sfx/typing.wav",
}

const BGM_PATHS := {
	"lv1_3": "res://assets/audio/bgm/bgm_lv1_3.mp3",
	"lv4_5": "res://assets/audio/bgm/bgm_lv4_5.mp3",
	"victory": "res://assets/audio/bgm/bgm_victory.wav",
}


func _ready() -> void:
	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bgm_a)

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bgm_b)
	_bgm_active = _bgm_a

	_typing_player = AudioStreamPlayer.new()
	_typing_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_typing_player)

	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_players.append(p)
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_sfx_cache[key] = load(path)
	set_master_volume(SaveManager.master_volume)


func play_sfx(name_key: String, pitch_jitter: float = 0.04, volume_db: float = 0.0) -> void:
	var stream: AudioStream = _sfx_cache.get(name_key)
	if stream == null:
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
			p.play()
			return
	_sfx_players[0].stream = stream
	_sfx_players[0].volume_db = volume_db
	_sfx_players[0].pitch_scale = 1.0
	_sfx_players[0].play()


func play_glitch(strength: float = 0.5) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_glitch_ms < 220:
		return
	_last_glitch_ms = now_ms
	var key := "glitch_1"
	if strength >= 0.90:
		key = "glitch_4"
	elif strength >= 0.78:
		key = "glitch_3"
	elif strength >= 0.58:
		key = "glitch_2"
	play_sfx(key, 0.06, -2.0)


func start_typing() -> void:
	var stream: AudioStream = _sfx_cache.get("typing")
	if stream == null:
		return
	if _typing_player.playing:
		_typing_player.stop()
	_typing_player.stream = stream
	_typing_player.volume_db = -4.0
	_typing_player.pitch_scale = randf_range(0.96, 1.06)
	_typing_player.play()


func stop_typing() -> void:
	if is_instance_valid(_typing_player) and _typing_player.playing:
		_typing_player.stop()


func play_bgm(track_key: String, target_db: float = -9.0, fade_s: float = 1.4) -> void:
	if not BGM_PATHS.has(track_key):
		return
	if _current_bgm_key == track_key and _bgm_active.playing:
		return
	var path: String = BGM_PATHS[track_key]
	if not ResourceLoader.exists(path):
		return
	var stream: AudioStream = load(path)
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch := 2 if wav.stereo else 1
		wav.loop_end = int(wav.data.size() / maxi(1, bytes_per_sample * ch))

	_current_bgm_key = track_key
	var old_player := _bgm_active
	var new_player := _bgm_b if _bgm_active == _bgm_a else _bgm_a
	_bgm_active = new_player

	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()

	new_player.stream = stream
	new_player.volume_db = -42.0
	new_player.play()

	_bgm_tween = create_tween().set_parallel(true)
	_bgm_tween.tween_property(new_player, "volume_db", target_db, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old_player.playing:
		_bgm_tween.tween_property(old_player, "volume_db", -46.0, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_bgm_tween.chain().tween_callback(func() -> void:
			if old_player != _bgm_active:
				old_player.stop()
		)


func stop_bgm(fade_s: float = 0.6) -> void:
	_current_bgm_key = ""
	if not _bgm_a.playing and not _bgm_b.playing:
		return
	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween().set_parallel(true)
	if _bgm_a.playing:
		_bgm_tween.tween_property(_bgm_a, "volume_db", -46.0, fade_s).set_trans(Tween.TRANS_SINE)
	if _bgm_b.playing:
		_bgm_tween.tween_property(_bgm_b, "volume_db", -46.0, fade_s).set_trans(Tween.TRANS_SINE)
	_bgm_tween.chain().tween_callback(func() -> void:
		if _current_bgm_key == "":
			_bgm_a.stop()
			_bgm_b.stop()
	)


func set_master_volume(linear: float) -> void:
	SaveManager.master_volume = clampf(linear, 0.0, 1.0)
	var db := linear_to_db(maxf(SaveManager.master_volume, 0.0001))
	AudioServer.set_bus_volume_db(0, db)
