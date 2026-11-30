extends Node

var sfx_enabled: bool = true
var bgm_enabled: bool = true
var master_volume: float = 0.7

var _bgm_player: AudioStreamPlayer
var _bgm_playback: AudioStreamGeneratorPlayback
var _bgm_phase: float = 0.0
var _bgm_sub_phase: float = 0.0
var _bgm_step: int = 0
var _bgm_timer: float = 0.0
var _current_bgm_level: int = 0

const SAMPLE_RATE := 22050.0

# Scales & moods per GDD:
# 0: Menu (Y2K boot / nostalgic)
# 1: Mysterious awakening tech
# 2: Nostalgic, brighter but uncanny
# 3: Space exploration, calm -> tense
# 4: Oppressive, tense
# 5: Epic, driving, determined
const BGM_PATTERNS := {
	0: [261.63, 329.63, 392.00, 523.25, 392.00, 329.63],
	1: [220.00, 261.63, 329.63, 293.66, 220.00, 392.00],
	2: [293.66, 369.99, 440.00, 587.33, 493.88, 369.99],
	3: [196.00, 246.94, 293.66, 369.99, 329.63, 246.94],
	4: [146.83, 155.56, 220.00, 146.83, 174.61, 138.59],
	5: [196.00, 293.66, 392.00, 440.00, 493.88, 587.33],
}

func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.15
	_bgm_player.stream = gen
	_bgm_player.volume_db = -14.0
	add_child(_bgm_player)
	_bgm_player.play()
	_bgm_playback = _bgm_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(delta: float) -> void:
	if not bgm_enabled or _bgm_playback == null:
		return
	var step_dur := 0.42 if _current_bgm_level != 4 else 0.24
	if _current_bgm_level == 5:
		step_dur = 0.28
	_bgm_timer += delta
	if _bgm_timer >= step_dur:
		_bgm_timer -= step_dur
		_bgm_step = (_bgm_step + 1) % 6

	var pattern: Array = BGM_PATTERNS.get(_current_bgm_level, BGM_PATTERNS[1])
	var freq: float = pattern[_bgm_step]
	var frames := _bgm_playback.get_frames_available()
	for i in frames:
		_bgm_phase = fmod(_bgm_phase + freq / SAMPLE_RATE, 1.0)
		_bgm_sub_phase = fmod(_bgm_sub_phase + (freq * 0.5) / SAMPLE_RATE, 1.0)
		var wave := sin(_bgm_phase * TAU) * 0.25 + (1.0 if _bgm_sub_phase < 0.5 else -1.0) * 0.08
		var env := maxf(0.15, 1.0 - (_bgm_timer / step_dur) * 0.7)
		var sample := wave * env * 0.22 * master_volume
		_bgm_playback.push_frame(Vector2(sample, sample))

func play_bgm_for_level(lvl: int) -> void:
	_current_bgm_level = lvl
	_bgm_step = 0
	_bgm_timer = 0.0

func play_sfx(kind: String) -> void:
	if not sfx_enabled:
		return
	var player := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.25
	player.stream = gen
	player.volume_db = -8.0
	add_child(player)
	player.play()
	var pb := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		player.queue_free()
		return

	var dur := 0.14
	var f_start := 440.0
	var f_end := 660.0
	match kind:
		"jump":
			dur = 0.14; f_start = 280.0; f_end = 560.0
		"land":
			dur = 0.08; f_start = 160.0; f_end = 90.0
		"rotate":
			dur = 0.22; f_start = 240.0; f_end = 480.0
		"interact":
			dur = 0.12; f_start = 520.0; f_end = 780.0
		"click":
			dur = 0.06; f_start = 700.0; f_end = 500.0
		"error", "death":
			dur = 0.24; f_start = 260.0; f_end = 110.0
		"clear":
			dur = 0.28; f_start = 440.0; f_end = 880.0
		"unlock":
			dur = 0.20; f_start = 392.0; f_end = 784.0

	var total := int(SAMPLE_RATE * dur)
	var phase := 0.0
	for i in total:
		var t := float(i) / float(total)
		var f := lerpf(f_start, f_end, t)
		phase = fmod(phase + f / SAMPLE_RATE, 1.0)
		var sq := 1.0 if phase < 0.5 else -1.0
		var s := sq * (1.0 - t) * 0.35 * master_volume
		pb.push_frame(Vector2(s, s))

	get_tree().create_timer(dur + 0.08).timeout.connect(player.queue_free)
