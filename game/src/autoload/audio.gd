extends Node
## Gestion du son : bus de mixage, effets 2D/3D mutualisés, musique en fondu et
## ambiance en deux couches (fond de jour, fond de nuit) mêlées selon l'heure.
##
## Les sons sont cherchés dans res://assets/sounds/<nom>.wav. Les variantes
## <nom>_1.wav, <nom>_2.wav... sont tirées au hasard pour éviter la répétition.
##
## Bus : Music (musique des menus), SFX (effets), Ambience (fonds, événements
## d'ambiance et boucles positionnées comme le feu ou l'eau), UI. Chaque bus a son
## curseur de volume dans les paramètres.

const SOUND_DIR := "res://assets/sounds/"
const BUSES := ["Music", "SFX", "Ambience", "UI"]
const POOL_3D := 32
const POOL_AMB := 10
const POOL_2D := 12
## Au-delà, un effet n'est pas joué (il serait inaudible) : la voix reste libre.
const SFX_RANGE := 60.0
const AMB_RANGE := 90.0
## Pas des personnages non joueurs : portée et nombre maximal par fenêtre. Dans le
## navigateur, chaque son lancé coûte environ 0,5 ms : au-delà de 14 m, ces pas sont
## presque inaudibles et 8 par seconde suffisent à faire entendre une horde.
const NPC_STEP_RANGE := 14.0
const NPC_STEP_BUDGET := 2
const NPC_STEP_WINDOW := 0.25
## Au-delà de ce nombre d'effets lancés dans la fenêtre (cris, coups, tirs...), les pas
## des PNJ, couverts de toute façon par le combat, ne sont plus joués.
const NPC_STEP_BUSY := 3
## Un même effet lancé plusieurs fois au même instant (plombs du fusil qui touchent trois
## infectés, horde alertée d'un coup) : au-delà de SAME_MAX par fenêtre, il est ignoré.
## Les copies s'additionneraient sans rien apporter et satureraient le mixage.
const SAME_MAX := 2
const SAME_WINDOW_MS := 120
## Marge des bus du jeu : tous les sons proches sont joués au plafond (max_db) et
## s'additionnent ; avec cette marge, un tir à bout portant au milieu d'une horde reste
## sous 0 dBFS aux réglages par défaut (mesuré par tests/sound_tour). L'équilibre entre
## effets et ambiance ne change pas.
const BUS_TRIM_DB := {"SFX": -3.0, "Ambience": -3.0}

var _cache: Dictionary = {}   ## nom -> Array[AudioStream]
var _preloaded := false
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_amb: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_amb := 0
var _next_2d := 0
var _music: AudioStreamPlayer
var _music_name := ""
## Fonds d'ambiance : [0] = jour, [1] = nuit.
var _beds: Array[AudioStreamPlayer] = []
var _bed_sound: Array[String] = ["", ""]
var _bed_want: Array[String] = ["", ""]
var _bed_fade: Array[float] = [0.0, 0.0]
var _bed_mix: Array[float] = [1.0, 0.0]
var _bed_mix_now: Array[float] = [1.0, 0.0]
var _bed_db: Array[float] = [-80.0, -80.0]
var _bed_speed := 1.0
var _npc_steps := 0
var _npc_window := 0.0
var _window_plays := 0
var _same_t: Dictionary = {}   ## son -> début de la fenêtre (ms)
var _same_n: Dictionary = {}   ## son -> lancements dans la fenêtre
## Écouteur courant (posé par le joueur local) : sert à ignorer les sons trop lointains.
var listener: Node3D = null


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
		# Pas de gain au-dessus de l'unité tout près de l'écouteur (3 dB par défaut) :
		# un tir à bout portant ne sature plus le mixage.
		p.max_db = 0.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool_3d.append(p)
	for i in POOL_AMB:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		p.unit_size = 9.0
		p.max_distance = AMB_RANGE
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool_amb.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool_2d.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	for i in 2:
		var bed := AudioStreamPlayer.new()
		bed.bus = "Ambience"
		bed.volume_db = -80.0
		add_child(bed)
		_beds.append(bed)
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
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)) + float(BUS_TRIM_DB.get(bus_name, 0.0)))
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


## Charge d'avance tous les sons, derrière l'écran de chargement d'une partie. Sinon
## chaque son est chargé à sa première demande, en plein jeu : 5 à 10 ms dans le
## navigateur pour un événement d'ambiance et ses variantes (mesuré).
func preload_all() -> void:
	if _preloaded:
		return
	_preloaded = true
	var names := {}
	for f in ResourceLoader.list_directory(SOUND_DIR):
		if not f.ends_with(".wav"):
			continue
		var base := f.get_basename()
		var cut := base.rfind("_")
		if cut > 0 and base.substr(cut + 1).is_valid_int():
			base = base.substr(0, cut)
		names[base] = true
	for sound in names:
		get_stream(sound)


## Flux en boucle (fonds, feu, eau) : la boucle est réglée avant la première lecture.
func get_loop(sound: String) -> AudioStream:
	var stream := get_stream(sound)
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
	return stream


func _audible(position: Vector3, max_range: float) -> bool:
	if listener == null or not is_instance_valid(listener) or not listener.is_inside_tree():
		return true
	return listener.global_position.distance_squared_to(position) < max_range * max_range


## Voix libre d'un groupe ; à défaut, la plus ancienne est reprise.
static func _pick(pool: Array[AudioStreamPlayer3D], start: int) -> int:
	var n := pool.size()
	for k in n:
		var i := (start + k) % n
		if not pool[i].playing:
			return i
	return start


## Joue un son positionné dans le monde.
func play_3d(sound: String, position: Vector3, volume_db: float = 0.0, pitch_variation: float = 0.08) -> void:
	if not _audible(position, SFX_RANGE) or not _take_slot(sound):
		return
	_window_plays += 1
	_start_3d(sound, position, volume_db, pitch_variation)


func _start_3d(sound: String, position: Vector3, volume_db: float, pitch_variation: float) -> void:
	var stream := get_stream(sound)
	if stream == null:
		return
	var i := _pick(_pool_3d, _next_3d)
	_next_3d = (i + 1) % POOL_3D
	var p := _pool_3d[i]
	p.stream = stream
	p.global_position = position
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


## Vrai si `sound` peut encore partir dans la fenêtre courante (voir SAME_MAX).
func _take_slot(sound: String) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_same_t.get(sound, -100000)) > SAME_WINDOW_MS:
		_same_t[sound] = now
		_same_n[sound] = 1
		return true
	var n := int(_same_n[sound])
	if n >= SAME_MAX:
		return false
	_same_n[sound] = n + 1
	return true


## Événement d'ambiance positionné (oiseau, craquement, rafale...) : bus Ambience,
## portée plus grande et voix séparées des effets du combat.
func play_ambient_3d(sound: String, position: Vector3, volume_db: float = 0.0, pitch_variation: float = 0.06) -> void:
	if not _audible(position, AMB_RANGE):
		return
	var stream := get_stream(sound)
	if stream == null:
		return
	var i := _pick(_pool_amb, _next_amb)
	_next_amb = (i + 1) % POOL_AMB
	var p := _pool_amb[i]
	p.stream = stream
	p.global_position = position
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


## Pas selon la surface (step_grass, step_wood...). Ceux des PNJ sont limités en portée
## et en nombre pour ne pas saturer les voix quand une horde approche.
func footstep(position: Vector3, surface: String, volume_db: float, npc: bool = false) -> void:
	if npc:
		if _npc_steps >= NPC_STEP_BUDGET or _window_plays >= NPC_STEP_BUSY or not _audible(position, NPC_STEP_RANGE):
			return
		_npc_steps += 1
		_start_3d("step_" + surface, position, volume_db, 0.12)
	elif _audible(position, SFX_RANGE):
		# Les pas des joueurs passent toujours, même au milieu de ceux d'une horde.
		_start_3d("step_" + surface, position, volume_db, 0.12)


## Boucle positionnée (feu, eau...) attachée à un nœud : elle disparaît avec lui.
func attach_loop(parent: Node3D, sound: String, volume_db: float = 0.0, max_distance: float = 22.0, offset: Vector3 = Vector3.ZERO, unit_size: float = 3.0) -> AudioStreamPlayer3D:
	var stream := get_loop(sound)
	if stream == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.name = "Loop"
	p.stream = stream
	p.bus = "Ambience"
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_distance = max_distance
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.position = offset
	parent.add_child(p)
	# Départ décalé : deux feux voisins ne crépitent pas en même temps.
	var start := randf() * maxf(stream.get_length() - 0.1, 0.0)
	if p.is_inside_tree():
		p.play(start)
	else:
		p.tree_entered.connect(func() -> void: p.play(start), CONNECT_ONE_SHOT)
	return p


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


## Fond d'ambiance unique (sans variante de nuit).
func play_ambience(sound: String, fade: float = 2.0) -> void:
	set_ambience(sound, "", fade)


## Fonds de jour et de nuit d'une zone ; set_night_mix() règle leur mélange.
func set_ambience(day: String, night: String, fade: float = 2.0) -> void:
	_bed_want = [day, night if night != day else ""]
	_bed_speed = 1.0 / maxf(fade * 0.5, 0.05)


## 0 = plein jour, 1 = nuit noire : fondu à puissance constante entre les deux fonds.
## snap : appliqué tout de suite (arrivée dans une zone) plutôt qu'en douceur.
func set_night_mix(night: float, snap: bool = false) -> void:
	night = clampf(night, 0.0, 1.0)
	_bed_mix = [cos(night * PI * 0.5), sin(night * PI * 0.5)]
	if snap:
		_bed_mix_now = [_mix_target(0), _mix_target(1)]


## Part de chaque fond : sans fond de nuit, celui du jour joue seul, jour et nuit.
func _mix_target(i: int) -> float:
	if _bed_want[1] == "":
		return 1.0 if i == 0 else 0.0
	return _bed_mix[i]


func stop_ambience(fade: float = 1.5) -> void:
	set_ambience("", "", fade)


func _process(delta: float) -> void:
	_npc_window -= delta
	if _npc_window <= 0.0:
		_npc_window = NPC_STEP_WINDOW
		_npc_steps = 0
		_window_plays = 0
	for i in 2:
		var p := _beds[i]
		if _bed_sound[i] != _bed_want[i]:
			# Changement de zone : fondu de sortie, puis le nouveau fond démarre.
			_bed_fade[i] = maxf(_bed_fade[i] - delta * _bed_speed, 0.0)
			if _bed_fade[i] <= 0.0 or not p.playing:
				_bed_fade[i] = 0.0
				_bed_sound[i] = _bed_want[i]
				p.stop()
				var stream := get_loop(_bed_sound[i]) if _bed_sound[i] != "" else null
				if stream:
					p.stream = stream
					p.play(randf() * maxf(stream.get_length() - 1.0, 0.0))
		elif _bed_sound[i] != "":
			_bed_fade[i] = minf(_bed_fade[i] + delta * _bed_speed, 1.0)
		# Le mélange suit l'heure en douceur (un saut d'heure, au réveil, prend ~3 s).
		_bed_mix_now[i] = move_toward(_bed_mix_now[i], _mix_target(i), delta * 0.35)
		var db := linear_to_db(maxf(_bed_fade[i] * _bed_mix_now[i], 0.0001))
		# Volume mis à jour seulement s'il change (en web, chaque réglage passe par le navigateur).
		if absf(db - _bed_db[i]) > 0.1:
			_bed_db[i] = db
			p.volume_db = db


func stop_music(fade: float = 1.5) -> void:
	_crossfade(_music, "", fade, true)


func _crossfade(player: AudioStreamPlayer, sound: String, fade: float, _is_music: bool) -> void:
	if _music_name == sound:
		return
	_music_name = sound
	var tween := create_tween()
	if player.playing:
		tween.tween_property(player, "volume_db", -40.0, fade * 0.5)
	tween.tween_callback(func() -> void:
		player.stop()
		if sound == "":
			return
		var stream := get_loop(sound)
		if stream == null:
			return
		player.stream = stream
		player.volume_db = -40.0
		player.play())
	tween.tween_property(player, "volume_db", 0.0, fade * 0.5)
