extends Node

var _sfx_cache: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer

const SFX_PATHS := {
	"jump": "res://assets/audio/sfx/jump.wav",
	"rotate": "res://assets/audio/sfx/rotate.wav",
	"interact": "res://assets/audio/sfx/interact.wav",
	"pickup": "res://assets/audio/sfx/pickup.wav",
	"death": "res://assets/audio/sfx/death.wav",
	"clear": "res://assets/audio/sfx/clear.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
}


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	add_child(_bgm_player)
	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_sfx_cache[key] = load(path)
	set_master_volume(SaveManager.master_volume)


func play_sfx(name_key: String, pitch_jitter: float = 0.04) -> void:
	var stream: AudioStream = _sfx_cache.get(name_key)
	if stream == null:
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
			p.play()
			return
	_sfx_players[0].stream = stream
	_sfx_players[0].play()


func set_master_volume(linear: float) -> void:
	SaveManager.master_volume = clampf(linear, 0.0, 1.0)
	var db := linear_to_db(maxf(SaveManager.master_volume, 0.0001))
	AudioServer.set_bus_volume_db(0, db)
