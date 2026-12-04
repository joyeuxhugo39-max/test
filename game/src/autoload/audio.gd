extends Node
## Gestion du son : bus de mixage, effets 2D/3D mutualisés, musique et ambiance en fondu.
##
## Les sons sont cherchés dans res://assets/sounds/<nom>.wav. Les variantes
## <nom>_1.wav, <nom>_2.wav... sont tirées au hasard pour éviter la répétition.

const SOUND_DIR := "res://assets/sounds/"
const BUSES := ["Music", "SFX", "Ambience", "UI"]
const POOL_3D := 32
const POOL_2D := 12

var _cache: Dictionary = {}   ## nom -> Array[AudioStream]
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_2d := 0
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _music_name := ""
var _ambience_name := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 6.0
		p.max_distance = 60.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool_3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool_2d.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	add_child(_ambience)
	Settings.changed.connect(apply_volumes)
	apply_volumes()


func apply_volumes() -> void:
	_set_bus_volume("Master", float(Settings.get_value("audio", "master")))
	_set_bus_volume("Music", float(Settings.get_value("audio", "music")))
	_set_bus_volume("SFX", float(Settings.get_value("audio", "sfx")))
	_set_bus_volume("UI", float(Settings.get_value("audio", "sfx")))
	_set_bus_volume("Ambience", float(Settings.get_value("audio", "ambience")))


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)


## Renvoie un flux audio (variante aléatoire) ou null si le son n'existe pas.
func get_stream(sound: String) -> AudioStream:
	if not _cache.has(sound):
		var variants: Array = []
		var base := SOUND_DIR + sound + ".wav"
		if ResourceLoader.exists(base):
			variants.append(load(base))
		for i in range(1, 9):
			var path := SOUND_DIR + "%s_%d.wav" % [sound, i]
			if ResourceLoader.exists(path):
				variants.append(load(path))
			elif i > 1:
				break
		_cache[sound] = variants
	var list: Array = _cache[sound]
	if list.is_empty():
		return null
	return list[randi() % list.size()]


## Joue un son positionné dans le monde.
func play_3d(sound: String, position: Vector3, volume_db: float = 0.0, pitch_variation: float = 0.08) -> void:
	var stream := get_stream(sound)
	if stream == null:
		return
	var p := _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % POOL_3D
	p.stream = stream
	p.global_position = position
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


## Joue un son non positionné (interface, joueur).
func play(sound: String, volume_db: float = 0.0, pitch_variation: float = 0.05, bus: String = "SFX") -> void:
	var stream := get_stream(sound)
	if stream == null:
		return
	var p := _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % POOL_2D
	p.stream = stream
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


func ui(sound: String = "ui_click") -> void:
	play(sound, -4.0, 0.03, "UI")


func play_music(sound: String, fade: float = 2.0) -> void:
	_crossfade(_music, sound, fade, true)


func play_ambience(sound: String, fade: float = 2.0) -> void:
	_crossfade(_ambience, sound, fade, false)


func stop_music(fade: float = 1.5) -> void:
	_crossfade(_music, "", fade, true)


func _crossfade(player: AudioStreamPlayer, sound: String, fade: float, is_music: bool) -> void:
	var current := _music_name if is_music else _ambience_name
	if current == sound:
		return
	if is_music:
		_music_name = sound
	else:
		_ambience_name = sound
	var tween := create_tween()
	if player.playing:
		tween.tween_property(player, "volume_db", -40.0, fade * 0.5)
	tween.tween_callback(func() -> void:
		player.stop()
		if sound == "":
			return
		var stream := get_stream(sound)
		if stream == null:
			return
		if stream is AudioStreamWAV:
			(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(stream as AudioStreamWAV).loop_end = int((stream as AudioStreamWAV).get_length() * (stream as AudioStreamWAV).mix_rate)
		player.stream = stream
		player.volume_db = -40.0
		player.play())
	tween.tween_property(player, "volume_db", 0.0, fade * 0.5)
