class_name AmbienceDirector
extends Node
## Ambiance sonore d'une zone, jouée chez chaque joueur pour lui seul.
##
## - Deux fonds en boucle (jour et nuit, définis dans zones.json) mêlés selon la
##   luminosité : à l'aube les grillons s'effacent et le vent du jour revient.
## - Des événements ponctuels placés en 3D autour du joueur : oiseaux, pic-vert,
##   branche qui casse, chouette, bois et tôle qui travaillent, gravats, volets qui
##   battent, rafales, râles d'infectés au loin... Chaque zone donne ses listes
##   pondérées "ambient_day" et "ambient_night".
## - Les événements liés à un lieu (grenouilles, bulles, grincements de bâtiment)
##   partent des ancrages relevés par ZoneBuilder (plans d'eau, bâtiments).

## sound : préfixe du son (variantes tirées au hasard) ; dist : distance au joueur ;
## height : hauteur ; db : volume ; near : ancrage requis ("water", "building").
const EVENTS := {
	"bird": {"sound": "bird", "dist": [9.0, 28.0], "height": [3.0, 9.0], "db": -12.0},
	"woodpecker": {"sound": "woodpecker", "dist": [16.0, 34.0], "height": [3.0, 7.0], "db": -10.0},
	"crow": {"sound": "crow", "dist": [18.0, 40.0], "height": [5.0, 14.0], "db": -8.0},
	"owl": {"sound": "owl", "dist": [15.0, 34.0], "height": [4.0, 9.0], "db": -8.0},
	"frog": {"sound": "frog", "near": "water", "dist": [0.0, 1.5], "height": [0.0, 0.3], "db": -9.0},
	"branch": {"sound": "branch_crack", "dist": [10.0, 26.0], "height": [0.0, 1.0], "db": -6.0},
	"creak_wood": {"sound": "creak_wood", "near": "building", "dist": [0.0, 3.0], "height": [1.5, 2.5], "db": -7.0},
	"creak_metal": {"sound": "creak_metal", "dist": [16.0, 38.0], "height": [2.0, 6.0], "db": -7.0},
	"debris": {"sound": "debris", "near": "building", "dist": [0.0, 3.0], "height": [0.5, 2.0], "db": -6.0},
	"glass": {"sound": "glass", "near": "building", "dist": [0.0, 3.0], "height": [0.0, 1.0], "db": -9.0},
	"shutter": {"sound": "shutter", "near": "building", "dist": [0.0, 3.0], "height": [1.5, 2.5], "db": -6.0},
	"clank": {"sound": "clank_far", "dist": [24.0, 48.0], "height": [1.0, 4.0], "db": -6.0},
	"gust": {"sound": "gust", "dist": [6.0, 14.0], "height": [2.0, 5.0], "db": -9.0},
	"shot_far": {"sound": "shot_far", "dist": [55.0, 80.0], "height": [1.0, 2.0], "db": 0.0},
	"groan": {"sound": "groan_far", "dist": [24.0, 42.0], "height": [1.0, 1.6], "db": -6.0},
	"howl": {"sound": "wolf_howl", "dist": [45.0, 75.0], "height": [1.0, 3.0], "db": -4.0},
	"radio": {"sound": "radio", "near": "building", "dist": [0.0, 2.0], "height": [1.0, 1.5], "db": -12.0},
	"drip": {"sound": "drip", "near": "building", "dist": [0.0, 3.0], "height": [1.5, 2.5], "db": -10.0},
	"steam": {"sound": "steam", "dist": [12.0, 26.0], "height": [1.0, 3.0], "db": -12.0},
	"rockslide": {"sound": "rockslide", "dist": [22.0, 42.0], "height": [2.0, 6.0], "db": -6.0},
	"bubble": {"sound": "bubble", "near": "water", "dist": [0.0, 1.0], "height": [0.0, 0.1], "db": -10.0},
}
## Un ancrage n'est retenu que s'il est assez proche pour qu'on entende l'événement.
const ANCHOR_RANGE := 34.0

var zone: Zone
var _target: Node3D
var _day: Dictionary = {}
var _night: Dictionary = {}
var _interval := Vector2(4.0, 10.0)
var _timer := 3.0
var _mix_t := 0.0
var _night_f := -1.0
var _rng := RandomNumberGenerator.new()


## Démarre l'ambiance de `zone_node` autour de `target` (le joueur local).
func setup(zone_node: Zone, target: Node3D) -> void:
	zone = zone_node
	_target = target
	_rng.randomize()
	var d := zone.def
	_day = d.get("ambient_day", {})
	_night = d.get("ambient_night", {})
	var iv: Array = d.get("ambient_interval", [4.0, 10.0])
	_interval = Vector2(float(iv[0]), float(iv[1]))
	_timer = _rng.randf_range(1.5, 4.0)
	var day_bed := str(d.get("ambience", "amb_forest"))
	Audio.set_ambience(day_bed, str(d.get("ambience_night", day_bed)))
	_update_mix(true)


func _process(delta: float) -> void:
	if zone == null or not is_instance_valid(_target):
		return
	_mix_t -= delta
	if _mix_t <= 0.0:
		_mix_t = 0.5
		_update_mix(false)
	_timer -= delta
	if _timer <= 0.0:
		_timer = _rng.randf_range(_interval.x, _interval.y)
		play_event()


func _update_mix(force: bool) -> void:
	var f := 1.0 - Game.daylight()
	if force or absf(f - _night_f) > 0.004:
		_night_f = f
		Audio.set_night_mix(f, force)


## Tire un événement (plus souvent dans la liste de nuit quand il fait sombre) et le joue.
## Renvoie son nom, ou "" si rien ne convenait (pas d'ancrage à portée...).
func play_event() -> String:
	var night := _rng.randf() < maxf(_night_f, 0.0)
	var table: Dictionary = _night if night else _day
	if table.is_empty():
		table = _day if night else _night
	var id := _pick(table)
	if id == "" or not EVENTS.has(id):
		return ""
	var ev: Dictionary = EVENTS[id]
	var pos: Variant = _event_position(ev)
	if pos == null:
		return ""
	Audio.play_ambient_3d(str(ev["sound"]), pos, float(ev.get("db", -8.0)))
	return id


func _pick(table: Dictionary) -> String:
	var total := 0.0
	for k in table:
		total += float(table[k])
	if total <= 0.0:
		return ""
	var r := _rng.randf() * total
	for k in table:
		r -= float(table[k])
		if r <= 0.0:
			return str(k)
	return str(table.keys().back())


func _event_position(ev: Dictionary) -> Variant:
	var me := _target.global_position
	var dist: Array = ev.get("dist", [10.0, 30.0])
	var height: Array = ev.get("height", [1.0, 2.0])
	var h := _rng.randf_range(float(height[0]), float(height[1]))
	var near := str(ev.get("near", ""))
	if near != "":
		# Un lieu du bon type à portée d'oreille, choisi au hasard parmi les plus proches.
		var options: Array = []
		for a in zone.sound_anchors.get(near, []):
			var c: Vector3 = a[0]
			if Vector2(c.x - me.x, c.z - me.z).length() < ANCHOR_RANGE:
				options.append(a)
		if options.is_empty():
			return null
		var anchor: Array = options[_rng.randi() % options.size()]
		var centre: Vector3 = anchor[0]
		var extent: Variant = anchor[1]
		var spread := (extent as Vector2).length() * 0.6 if extent is Vector2 else float(extent) * 0.8
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(float(dist[0]), float(dist[1])) + _rng.randf() * spread
		return Vector3(centre.x + cos(a) * r, h, centre.z + sin(a) * r)
	var ang := _rng.randf() * TAU
	var d := _rng.randf_range(float(dist[0]), float(dist[1]))
	return Vector3(me.x + cos(ang) * d, h, me.z + sin(ang) * d)
