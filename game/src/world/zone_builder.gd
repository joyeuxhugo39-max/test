class_name ZoneBuilder
extends RefCounted
## Génération procédurale des zones à partir de data/zones.json.
##
## La génération est déterministe (graine de la zone) : on retrouve la même
## carte à chaque visite, puis l'état sauvegardé (ressources récoltées,
## conteneurs fouillés, sacs, constructions) est réappliqué.
## Étapes : sol et chemins -> éléments du biome (bâtiments, étang...) ->
## ressources -> conteneurs -> décor -> bordure -> herbe -> ennemis.

const SPLAT_PER_M := 2
const BIOMES := {
	# Sous-bois profond : vert mousse sombre, litière de feuilles brun-rouge.
	"forest": {"grass_a": "253219", "grass_b": "33401f", "dirt": "3d2d20", "road": "4a4a46", "gravel": "57544c",
		"special": "3a4a1a", "outside": "0f140c", "grass": 0.75, "grass_tint": ["34502a", "48582a", "3c5226"]},
	# Poussière minérale : herbe rare et jaunie, terre ocre pâle.
	"quarry": {"grass_a": "4a4935", "grass_b": "5c5940", "dirt": "6b5c46", "road": "55524c", "gravel": "7a766c",
		"special": "3a4a1a", "outside": "1c1b17", "grass": 0.2, "grass_tint": ["6a6a40", "7a7448"]},
	# Friche urbaine : herbe sèche et jaunie entre le béton.
	"town": {"grass_a": "3f3f2b", "grass_b": "504c35", "dirt": "4a3f31", "road": "45474a", "gravel": "5d5a55",
		"special": "3a3a2a", "outside": "141512", "grass": 0.45, "grass_tint": ["5f6238", "6e6a40"]},
	# Sol huileux, herbe morte brunâtre.
	"industrial": {"grass_a": "3b3828", "grass_b": "4a4330", "dirt": "3d3226", "road": "3e3f41", "gravel": "4a463f",
		"special": "2e2a22", "outside": "151411", "grass": 0.3, "grass_tint": ["58552f", "635a36"]},
	# Lande froide gris-vert, comme givrée.
	"military": {"grass_a": "323b2f", "grass_b": "40483b", "dirt": "48443b", "road": "4e504f", "gravel": "5b5d5b",
		"special": "3a3a2a", "outside": "111410", "grass": 0.5, "grass_tint": ["4c5a40", "5a6248"]},
	# Végétation malade jaune-vert, sol contaminé qui luit.
	"toxic": {"grass_a": "34352b", "grass_b": "403f33", "dirt": "302c1c", "road": "4a4a46", "gravel": "4a4a42",
		"special": "45462e", "outside": "0f120a", "grass": 0.25, "grass_tint": ["53543a", "5c5a3e"], "special_glow": 0.05},
}

var zone: Zone
var rng: RandomNumberGenerator
var def: Dictionary
var biome: Dictionary
var splat: Image
var res := 0
var half := 0.0
var _counter := 0
var _water: Array = []   ## [Vector3 centre, rayon]
## Bâtiments posés par la mise en page : centre, demi-dimensions, modèle, porte.
var _buildings: Array = []
var _keep_clear_req: Array = []
var _keep_clear: Array = []   ## [Vector3 centre, rayon]
var _cross_streets: Array = []


## `keep_clear` : disques laissés vides par l'habillage, [décalage depuis l'arrivée, rayon]
## (décor du menu principal, composé à la main autour de son feu de camp).
static func build(zone_id: String, keep_clear: Array = []) -> Zone:
	var z := Zone.new()
	z.setup(zone_id)
	var b := ZoneBuilder.new()
	b._keep_clear_req = keep_clear
	b._build(z)
	return z


func _build(z: Zone) -> void:
	zone = z
	rng = z.rng
	def = z.def
	half = z.half
	biome = BIOMES.get(str(def.get("biome", "forest")), BIOMES["forest"])
	res = z.size * SPLAT_PER_M
	splat = Image.create(res, res, false, Image.FORMAT_RGBA8)
	splat.fill(Color(0, 0, 0, 0))

	# Point d'arrivée et sortie au sud.
	zone.spawn_point = Vector3(0, 0, half - 7.0)
	var exit_pos := Vector3(2.5, 0, half - 3.0)
	zone.exit_points.append(exit_pos)
	_place_exit(exit_pos)
	zone.occupy(zone.spawn_point, 3.5, false)
	for c in _keep_clear_req:
		_keep_clear.append([zone.spawn_point + (c[0] as Vector3), float(c[1])])

	match str(def.get("biome", "forest")):
		"forest": _layout_forest()
		"quarry": _layout_quarry()
		"town": _layout_town()
		"industrial": _layout_industrial()
		"military": _layout_military()
		"toxic": _layout_toxic()

	_place_resources()
	_place_containers()
	_scatter_decor()
	_build_border()
	_dress_ground()
	var poi := PoiBuilder.new(self)
	poi.build()
	_build_ground()
	_build_grass()
	_plan_enemies()
	(zone.get_meta("enemy_spawns") as Array).append_array(poi.guards)
	_restore_bags()
	_restore_structures()
	_restore_drops()
	_dress_props()
	_dress_biome()
	_build_surface()


func _key(prefix: String) -> String:
	_counter += 1
	return "%s%d" % [prefix, _counter]


# --- Peinture du sol -------------------------------------------------------------

## Tamponne un disque dans un canal de la texture de sol (0=terre, 1=route, 2=gravier, 3=spécial).
func _stamp(center: Vector2, radius: float, channel: int, strength: float = 1.0) -> void:
	var cx := (center.x + half) * SPLAT_PER_M
	var cy := (center.y + half) * SPLAT_PER_M
	var r := radius * SPLAT_PER_M
	for y in range(int(cy - r - 1), int(cy + r + 2)):
		for x in range(int(cx - r - 1), int(cx + r + 2)):
			if x < 0 or y < 0 or x >= res or y >= res:
				continue
			var d := Vector2(x - cx, y - cy).length() / maxf(r, 0.001)
			if d > 1.0:
				continue
			var v := clampf((1.0 - d) * 2.2, 0.0, 1.0) * strength
			var c := splat.get_pixel(x, y)
			match channel:
				0: c.r = maxf(c.r, v)
				1: c.g = maxf(c.g, v)
				2: c.b = maxf(c.b, v)
				3: c.a = maxf(c.a, v)
			splat.set_pixel(x, y, c)


func _paint_rect(center: Vector2, size: Vector2, channel: int, strength: float = 1.0) -> void:
	var x0 := int((center.x - size.x * 0.5 + half) * SPLAT_PER_M)
	var y0 := int((center.y - size.y * 0.5 + half) * SPLAT_PER_M)
	var x1 := int((center.x + size.x * 0.5 + half) * SPLAT_PER_M)
	var y1 := int((center.y + size.y * 0.5 + half) * SPLAT_PER_M)
	for y in range(maxi(y0, 0), mini(y1, res)):
		for x in range(maxi(x0, 0), mini(x1, res)):
			var c := splat.get_pixel(x, y)
			match channel:
				0: c.r = maxf(c.r, strength)
				1: c.g = maxf(c.g, strength)
				2: c.b = maxf(c.b, strength)
				3: c.a = maxf(c.a, strength)
			splat.set_pixel(x, y, c)


## Chemin sinueux entre deux points : peint le sol et réserve l'espace.
func _paint_path(from: Vector2, to: Vector2, width: float, channel: int = 0, wobble: float = 6.0) -> void:
	var points: Array[Vector2] = [from]
	var segs := maxi(2, int(from.distance_to(to) / 12.0))
	var perp := (to - from).normalized().orthogonal()
	for i in range(1, segs):
		var t := float(i) / segs
		points.append(from.lerp(to, t) + perp * rng.randf_range(-wobble, wobble))
	points.append(to)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var steps := int(a.distance_to(b) / 0.8) + 1
		for s in steps + 1:
			var p := a.lerp(b, float(s) / steps)
			_stamp(p, width * 0.5 + rng.randf_range(-0.2, 0.3), channel)
			zone.occupy(Vector3(p.x, 0, p.y), width * 0.5 - 0.3, false)


func _is_on_path(p: Vector3, threshold: float = 0.35) -> bool:
	var x := int((p.x + half) * SPLAT_PER_M)
	var y := int((p.z + half) * SPLAT_PER_M)
	if x < 0 or y < 0 or x >= res or y >= res:
		return true
	var c := splat.get_pixel(x, y)
	return c.r > threshold or c.g > threshold


# --- Placement d'objets ----------------------------------------------------------

## Décor statique (avec collision optionnelle).
func _prop(model: String, pos: Vector3, rot_y: float = 0.0, variant: int = 0, collide: bool = true, scale: float = 1.0) -> Node3D:
	var n := ModelFactory.instantiate(model, variant)
	n.position = pos
	n.rotation.y = rot_y
	n.scale = Vector3.ONE * scale
	zone.props.add_child(n)
	if collide:
		ModelFactory.add_collision(n, model, variant)
	return n


func _resource(id: String, pos: Vector3, variant: int = -1) -> Harvestable:
	var h := Harvestable.new()
	if variant < 0:
		variant = rng.randi_range(0, 3)
	h.setup(id, _key("r"), zone, variant)
	h.position = pos
	h.rotation.y = rng.randf() * TAU
	var rdef := Database.get_resource_def(id)
	var s := rng.randf_range(0.85, 1.2) if str(rdef.get("model", "")) in ["pine", "birch", "dead_tree", "rock", "ore"] else 1.0
	h.scale = Vector3.ONE * s
	zone.resources_root.add_child(h)
	var radius := float(rdef.get("radius", 0.4)) * s
	var solid := str(rdef.get("tool", "")) != "" or str(rdef.get("model", "")) in ["scrap_pile", "electronics_pile"]
	zone.occupy(pos, radius + 0.4, solid)
	return h


func _container(model: String, table: String, pos: Vector3, rot_y: float = 0.0, variant: int = 0) -> LootContainer:
	var c := LootContainer.new()
	c.setup(model, table, _key("c"), zone, variant)
	c.position = pos
	c.rotation.y = rot_y
	zone.containers_root.add_child(c)
	if model == "car":
		zone.occupy_rect(pos, Vector2(1.0, 2.2), rot_y)
	else:
		zone.occupy(pos, 0.8, true)
	return c


## Mur décoratif de 2 m (segment) entre deux cases ; marque la grille.
func _wall_segment(model: String, center: Vector3, rot_y: float, variant: int = 0) -> void:
	_prop(model, center, rot_y, variant, true)
	zone.occupy_rect(center, Vector2(1.0, 0.25), rot_y)


## Bâtiment rectangulaire en ruine : murs avec porte et fenêtres, sans toit.
func _building(center: Vector3, w: int, d: int, model: String, door_side: int = 2, ruined: float = 0.15) -> void:
	var hw := w * 1.0
	var hd := d * 1.0
	var door_index := rng.randi_range(0, (w if door_side % 2 == 0 else d) - 1)
	for side in 4:
		var count := w if side % 2 == 0 else d
		for i in count:
			var t := -float(count) + 1.0 + i * 2.0
			var pos := Vector3.ZERO
			var rot := 0.0
			match side:
				0:
					pos = Vector3(t, 0, -hd)
				1:
					pos = Vector3(hw, 0, t)
					rot = PI / 2
				2:
					pos = Vector3(t, 0, hd)
				3:
					pos = Vector3(-hw, 0, t)
					rot = PI / 2
			if side == door_side and i == door_index:
				continue
			if rng.randf() < ruined:
				if rng.randf() < 0.5:
					_prop("rubble", center + pos, rng.randf() * TAU, 0, false)
				continue
			var variant := 0
			if model == "brick_wall":
				variant = 1 if rng.randf() < 0.3 else (2 if rng.randf() < 0.15 else 0)
			elif model == "log_wall":
				variant = 1 if rng.randf() < 0.25 else 0
			_wall_segment(model, center + pos, rot, variant)
	zone.occupy_rect(center, Vector2(hw - 0.5, hd - 0.5), 0.0, false)
	_paint_rect(Vector2(center.x, center.z), Vector2(w * 2.0, d * 2.0), 2, 0.55)
	_building_shell(center, w, d, model)
	var dt := -float(w if door_side % 2 == 0 else d) + 1.0 + door_index * 2.0
	var door: Vector3 = [Vector3(dt, 0, -hd), Vector3(hw, 0, dt), Vector3(dt, 0, hd), Vector3(-hw, 0, dt)][door_side]
	_buildings.append({"center": center, "hw": hw, "hd": hd, "model": model, "door": center + door, "door_side": door_side})


const WALL_HEIGHTS := {"brick_wall": 2.6, "metal_wall": 3.2, "log_wall": 2.16}


## Plancher, piliers d'angle et poutres du toit effondré d'un bâtiment (un seul maillage).
## Les poutres sont ajourées quand elles passent entre la caméra et le joueur.
func _building_shell(center: Vector3, w: int, d: int, model: String) -> void:
	# Générateur propre (graine = position) : la suite aléatoire de la zone, et donc
	# l'emplacement des ressources et conteneurs des parties existantes, ne change pas.
	var b := MeshBuilder.new(hash(center))
	var r := b.rng
	var hw := w * 1.0
	var hd := d * 1.0
	var h: float = WALL_HEIGHTS.get(model, 2.6)
	var wooden := model != "metal_wall"
	b.layer = MeshBuilder.WOOD if wooden else MeshBuilder.CONCRETE
	var floor_col := Color("5a4330") if wooden else Color("625f57")
	b.box(Vector3(0, 0.03, 0), Vector3(hw * 2.0 - 0.15, 0.06, hd * 2.0 - 0.15), floor_col)
	# Lames ou dalles abîmées : quelques pièces plus sombres.
	for i in r.randi_range(2, 4):
		var size := Vector3(r.randf_range(0.5, 1.4), 0.02, r.randf_range(0.4, 1.0))
		b.box(Vector3(r.randf_range(-hw + 1, hw - 1), 0.065, r.randf_range(-hd + 1, hd - 1)), size, floor_col.darkened(0.35), Vector3(0, r.randf() * TAU, 0))
	b.layer = MeshBuilder.CONCRETE if model != "log_wall" else MeshBuilder.BARK
	var pillar_col := Color("6e675b") if model == "brick_wall" else (Color("4a4e4e") if model == "metal_wall" else ModelFactory.BARK)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(Vector3(sx * hw, h * 0.5, sz * hd), Vector3(0.42, h + 0.08, 0.42), pillar_col)
	# Poutres de toit : certaines manquent, d'autres sont tombées en biais.
	b.layer = MeshBuilder.WOOD if wooden else MeshBuilder.RUST
	var beam_col := Color("4a3828") if wooden else Color("5a3a26")
	var along_x := hw < hd
	var span := (hw if along_x else hd) * 2.0
	var count := int((hd if along_x else hw) * 2.0 / 1.2)
	for i in count:
		if r.randf() < 0.45:
			continue
		var t := -(count - 1) * 0.6 + i * 1.2
		var fallen := r.randf() < 0.25
		var y := h - 0.1 if not fallen else h * 0.5
		var tilt := r.randf_range(0.35, 0.6) * (1 if r.randf() < 0.5 else -1) if fallen else 0.0
		if along_x:
			b.box(Vector3(0, y, t), Vector3(span, 0.18, 0.16), beam_col, Vector3(0, 0, tilt))
		else:
			b.box(Vector3(t, y, 0), Vector3(0.16, 0.18, span), beam_col, Vector3(tilt, 0, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = Materials.prop(true)
	mi.position = center
	zone.props.add_child(mi)


func _place_exit(pos: Vector3) -> void:
	var e := ZoneExit.new()
	e.position = pos
	e.rotation.y = PI
	zone.add_child(e)
	zone.occupy(pos, 1.5, false)


func _pond(center: Vector3, radius: float, toxic: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var b := MeshBuilder.new(rng.randi())
	b.color_jitter = 0.0
	var pts: Array[Vector3] = []
	var seg := 20
	for i in seg:
		var a := TAU * i / seg
		var r := radius * rng.randf_range(0.85, 1.1)
		pts.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for i in seg:
		b.tri(Vector3.ZERO, pts[(i + 1) % seg], pts[i], Color.WHITE, false)
	mi.mesh = b.commit()
	mi.material_override = Materials.water(toxic)
	mi.position = center + Vector3(0, 0.04, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r := Settings.detail_range()
	if r > 0.0:
		mi.visibility_range_end = r + 17.0   # mesurée au centre du carré (demi-diagonale ~17 m)
		mi.visibility_range_end_margin = 4.0
	zone.props.add_child(mi)
	_stamp(Vector2(center.x, center.z), radius + 1.6, 3 if toxic else 0, 1.0)
	zone.occupy(center, radius, true)
	# Collision : on ne marche pas dans l'eau profonde.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius * 0.78
	shape.height = 1.0
	cs.shape = shape
	cs.position = Vector3(0, 0.5, 0)
	body.add_child(cs)
	body.position = center
	zone.props.add_child(body)
	# Roseaux et pierres sur les berges
	for i in int(radius * 3):
		var a := rng.randf() * TAU
		var p := center + Vector3(cos(a), 0, sin(a)) * (radius + rng.randf_range(0.2, 1.2))
		if rng.randf() < 0.6:
			_prop("fiber_plant", p, rng.randf() * TAU, 0, false, rng.randf_range(0.7, 1.1))
		else:
			_prop("pebbles", p, rng.randf() * TAU, 0, false)
	var ws := WaterSource.new()
	ws.setup(radius, toxic)
	ws.position = center
	zone.add_child(ws)
	_water.append([center, radius])


# --- Biomes ------------------------------------------------------------------------

func _layout_forest() -> void:
	var features: Array = def.get("features", [])
	var end := Vector2(rng.randf_range(-half * 0.3, half * 0.3), -half * 0.55)
	_paint_path(Vector2(0, half), end, 2.6)
	if features.has("build_area"):
		zone.build_area = Rect2(-13.0, -12.0, 26.0, 24.0)
		zone.occupy_rect(Vector3(0, 0, 0), Vector2(13, 12), 0.0, false)
		_paint_rect(Vector2(0, 0), Vector2(18, 16), 0, 0.25)
		# Feu de camp éteint et quelques souches : l'ancien campement
		_prop("rubble", Vector3(4, 0, 3), 0.0, 0, false)
	if features.has("pond"):
		var pc := Vector3(-half * 0.5, 0, -half * 0.3) if features.has("build_area") else Vector3(rng.randf_range(-half * 0.5, half * 0.5), 0, rng.randf_range(-half * 0.4, 0))
		_pond(pc, rng.randf_range(4.0, 5.5))
	if features.has("cabin_ruin"):
		var cc := Vector3(half * 0.45, 0, -half * 0.42)
		_building(cc, 4, 3, "log_wall", 2, 0.25)
		_container("crate", "camp_crate", cc + Vector3(-2.0, 0, -1.2), rng.randf() * TAU)
		_prop("rubble", cc + Vector3(1.5, 0, 1.0), 0.0, 0, false)
		_paint_path(Vector2(end.x * 0.5, end.y * 0.4), Vector2(cc.x, cc.z + 3.5), 1.8, 0, 2.0)
	if features.has("camp_ruins"):
		for i in 3:
			var p := zone.random_free_position(12.0, zone.spawn_point, 20.0, 4.0)
			if p == Vector3.INF:
				continue
			_prop("tent", p + Vector3(0, 0, -2.0), rng.randf_range(-0.4, 0.4))
			_prop("campfire", p + Vector3(0.5, 0, 1.0), 0.0, 0, false)
			_prop("branches", p + Vector3(-1.5, 0, 1.2), rng.randf() * TAU, 0, false)
			_container("crate", "camp_crate", p + Vector3(2.0, 0, -1.0), rng.randf() * TAU)
			zone.occupy(p, 3.5, false)
			_stamp(Vector2(p.x, p.z), 3.5, 0, 0.6)
	if features.has("hunter_stand"):
		var p := zone.random_free_position(15.0, zone.spawn_point, 30.0, 3.0)
		if p != Vector3.INF:
			_prop("hunter_stand", p, rng.randf() * TAU)
			zone.occupy(p, 2.0, true)
			_container("hunter_box", "hunter_cache", p + Vector3(2.2, 0, 1.0), rng.randf() * TAU)


func _layout_quarry() -> void:
	# Fond de carrière en gravier, route de terre depuis le sud.
	_paint_rect(Vector2(0, -half * 0.15), Vector2(half * 1.5, half * 1.3), 2, 0.9)
	_paint_path(Vector2(0, half), Vector2(0, -half * 0.1), 4.0)
	_prop("machinery", Vector3(-12, 0, -8), rng.randf_range(-0.5, 0.5))
	zone.occupy_rect(Vector3(-12, 0, -8), Vector2(1.6, 2.4), 0.0)
	var office := Vector3(half * 0.55, 0, half * 0.3)
	_building(office, 3, 3, "log_wall", 3, 0.1)
	_container("toolbox", "toolbox", office + Vector3(1.5, 0, -1.5), PI)
	# Falaises : gros rochers en bordure
	for i in 70:
		var a := TAU * i / 70.0
		var r := half - rng.randf_range(2.0, 5.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z > half - 14.0 and absf(p.x) < 8.0:
			continue
		_prop("rock", p, rng.randf() * TAU, rng.randi_range(0, 3), true, rng.randf_range(1.8, 3.2))
		zone.occupy(p, 2.5, true)
	for i in 4:
		var p := zone.random_free_position(10.0, Vector3.INF, 0.0, 2.0)
		if p != Vector3.INF:
			_prop("tire_stack" if i % 2 else "barrel", p, rng.randf() * TAU)
			zone.occupy(p, 0.8, true)


func _layout_town() -> void:
	# Grille de rues
	var road_w := 7.0
	_paint_rect(Vector2(0, 0), Vector2(road_w, half * 2.0), 1)
	var cross_z := [-half * 0.35, half * 0.3]
	_cross_streets = cross_z
	for z in cross_z:
		_paint_rect(Vector2(0, z), Vector2(half * 2.0, road_w), 1)
	for x in [-road_w * 0.5 - 1.0, road_w * 0.5 + 1.0]:
		_paint_rect(Vector2(x, 0), Vector2(2.0, half * 2.0), 2, 0.8)
	zone.occupy_rect(Vector3.ZERO, Vector2(road_w * 0.5, half), 0.0, false)
	for z in cross_z:
		zone.occupy_rect(Vector3(0, 0, z), Vector2(half, road_w * 0.5), 0.0, false)
	# Maisons dans les îlots
	var lots := [Vector3(-20, 0, -half * 0.68), Vector3(20, 0, -half * 0.68), Vector3(-22, 0, -4), Vector3(22, 0, -4),
		Vector3(-40, 0, -4), Vector3(40, 0, -6), Vector3(-20, 0, half * 0.6), Vector3(22, 0, half * 0.62), Vector3(-42, 0, half * 0.6)]
	for lot in lots:
		if not zone.in_bounds(lot, 10.0):
			continue
		var w := rng.randi_range(3, 5)
		var d := rng.randi_range(3, 4)
		var door := 2 if lot.z < 0 else 0
		_building(lot, w, d, "brick_wall", door, 0.12)
		var inside := [lot + Vector3(-w + 1.2, 0, -d + 1.0), lot + Vector3(w - 1.2, 0, -d + 1.0), lot + Vector3(w - 1.2, 0, d - 1.2)]
		var models := ["cabinet", "fridge", "cabinet"]
		if rng.randf() < 0.35:
			models[2] = "medical"
		for i in 3:
			if rng.randf() < 0.8:
				var m: String = models[i]
				var table := {"cabinet": "house_cabinet", "fridge": "fridge", "medical": "medical_cabinet"}[m] as String
				_container(m, table, inside[i], 0.0 if inside[i].z < lot.z else PI)
		for i in 2:
			_prop("rubble", lot + Vector3(rng.randf_range(-w + 1, w - 1), 0, rng.randf_range(-d + 1, d - 1)), 0.0, 0, false)
	# Voitures abandonnées sur les routes
	for i in 7:
		var on_main := i < 4
		var p := Vector3(rng.randf_range(-2.0, 2.0), 0, rng.randf_range(-half + 8, half - 14)) if on_main else Vector3(rng.randf_range(-half + 8, half - 8), 0, cross_z[i % 2] + rng.randf_range(-1.5, 1.5))
		if p.distance_to(zone.spawn_point) < 8.0:
			continue
		var rot := (0.0 if on_main else PI / 2) + rng.randf_range(-0.4, 0.4)
		_container("car", "car_trunk", p, rot, rng.randi_range(0, 3))
	# Poteaux et barrières
	for z in range(int(-half + 6), int(half - 6), 12):
		_prop("pole", Vector3(road_w * 0.5 + 2.2, 0, z), 0.0)
		zone.occupy(Vector3(road_w * 0.5 + 2.2, 0, z), 0.4, true)
	for i in 3:
		var p := Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-half * 0.2, half * 0.1))
		_prop("concrete_block", p, rng.randf_range(-0.3, 0.3) + PI / 2 * rng.randi_range(0, 1))
		zone.occupy_rect(p, Vector2(1.0, 0.35), 0.0)
	_container("toolbox", "toolbox", Vector3(half * 0.7, 0, half * 0.1), PI / 2)


func _layout_industrial() -> void:
	_paint_rect(Vector2(0, 0), Vector2(8, half * 2.0), 1)
	_paint_rect(Vector2(0, -half * 0.1), Vector2(half * 2.0, 8), 1)
	zone.occupy_rect(Vector3.ZERO, Vector2(4, half), 0.0, false)
	zone.occupy_rect(Vector3(0, 0, -half * 0.1), Vector2(half, 4), 0.0, false)
	var sites := [Vector3(-26, 0, -34), Vector3(26, 0, -34), Vector3(-28, 0, 22), Vector3(28, 0, 24)]
	for s in sites:
		var w := rng.randi_range(6, 8)
		var d := rng.randi_range(4, 6)
		_building(s, w, d, "metal_wall", 2 if s.z < 0 else 0, 0.08)
		_paint_rect(Vector2(s.x, s.z), Vector2(w * 2.0, d * 2.0), 1, 0.7)
		for i in 3:
			_container("locker", "industrial_locker", s + Vector3(-w + 1.5 + i * 2.5, 0, -d + 0.9), 0.0)
		for i in 3:
			var p: Vector3 = s + Vector3(rng.randf_range(-w + 2, w - 2), 0, rng.randf_range(-d + 3, d - 2))
			_prop("barrel", p, 0.0)
			zone.occupy(p, 0.6, true)
	for i in 14:
		var p := zone.random_free_position(8.0, zone.spawn_point, 8.0, 1.5)
		if p == Vector3.INF:
			continue
		var m: String = ["barrel", "tire_stack", "concrete_block", "barrel"][i % 4]
		_prop(m, p, rng.randf() * TAU)
		zone.occupy(p, 1.0, true)
	_prop("machinery", Vector3(10, 0, 8), PI / 2)
	zone.occupy_rect(Vector3(10, 0, 8), Vector2(2.4, 1.6), 0.0)


func _layout_military() -> void:
	_paint_rect(Vector2(0, -6), Vector2(48, 44), 2, 0.85)
	_paint_path(Vector2(0, half), Vector2(0, 16), 5.0, 1, 0.0)
	# Clôture du périmètre avec un portail au sud
	for side in 4:
		for i in 24:
			var t := -23.0 + i * 2.0
			var pos := Vector3.ZERO
			var rot := 0.0
			match side:
				0: pos = Vector3(t, 0, -28)
				1:
					pos = Vector3(24, 0, t - 5)
					rot = PI / 2
				2: pos = Vector3(t, 0, 17)
				3:
					pos = Vector3(-24, 0, t - 5)
					rot = PI / 2
			if side == 2 and absf(t) < 4.0:
				continue
			_wall_segment("fence", pos, rot, 1)
	_building(Vector3(-12, 0, -16), 5, 4, "metal_wall", 0, 0.05)
	_building(Vector3(12, 0, -16), 5, 4, "metal_wall", 0, 0.05)
	for p in [Vector3(-12, 0, 6), Vector3(12, 0, 6)]:
		_prop("tent", p, 0.0, 0, true, 1.6)
		zone.occupy(p, 2.5, true)
	for i in 8:
		var p := Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-24, 12))
		if zone.is_occupied(p, 1.5):
			continue
		_prop("sandbags", p, rng.randf() * TAU)
		zone.occupy(p, 1.2, true)
	_prop("concrete_block", Vector3(-3, 0, 14), 0.0)
	_prop("concrete_block", Vector3(3, 0, 14), 0.0)


func _layout_toxic() -> void:
	_paint_rect(Vector2(0, 0), Vector2(half * 2.0, half * 2.0), 3, 0.45)
	_stamp(Vector2(0, -8), 22.0, 3, 1.0)
	_paint_path(Vector2(0, half), Vector2(0, 0), 3.0)
	for i in 5:
		var p := zone.random_free_position(14.0, zone.spawn_point, 20.0, 5.0)
		if p != Vector3.INF:
			_pond(p, rng.randf_range(2.5, 4.0), true)
	# Anneau de rochers autour du point d'impact
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector3(cos(a) * 16.0, 0, -8 + sin(a) * 16.0)
		if zone.is_occupied(p, 1.0):
			continue
		_prop("rock", p, rng.randf() * TAU, rng.randi_range(0, 3), true, rng.randf_range(1.2, 2.2))
		zone.occupy(p, 1.6, true)


# --- Ressources, conteneurs, décor -----------------------------------------------

func _place_resources() -> void:
	for entry in def.get("resources", []):
		var id := str(entry["id"])
		var rdef := Database.get_resource_def(id)
		var is_tree := str(rdef.get("model", "")) in ["pine", "birch", "dead_tree"]
		var spacing := 1.6 if is_tree else (1.4 if str(rdef.get("tool", "")) != "" else 0.6)
		for i in int(entry.get("count", 1)):
			var placed := false
			for attempt in 40:
				var p := Vector3(rng.randf_range(-half + 5, half - 5), 0, rng.randf_range(-half + 5, half - 5))
				if p.distance_to(zone.spawn_point) < 6.0:
					continue
				if zone.build_area.has_area() and zone.build_area.grow(1.0).has_point(Vector2(p.x, p.z)):
					continue
				if (is_tree or str(rdef.get("tool", "")) != "") and _is_on_path(p):
					continue
				if zone.is_occupied(p, spacing):
					continue
				_resource(id, p)
				placed = true
				break
			if not placed:
				break


func _place_containers() -> void:
	for entry in def.get("containers", []):
		var model := str(entry["model"])
		if model in ["cabinet", "fridge", "medical"] and str(def.get("biome", "")) == "town":
			continue
		var count := int(entry.get("count", 1))
		if str(def.get("biome", "")) == "town" and model == "car":
			continue
		for i in count:
			var p := zone.random_free_position(6.0, zone.spawn_point, 10.0, 1.5)
			if p == Vector3.INF:
				continue
			_container(model, str(entry["table"]), p, rng.randf() * TAU, rng.randi_range(0, 3))


func _scatter_decor() -> void:
	var b := str(def.get("biome", "forest"))
	var amount := int(zone.size * zone.size / 220.0)
	for i in amount:
		var p := Vector3(rng.randf_range(-half + 3, half - 3), 0, rng.randf_range(-half + 3, half - 3))
		if zone.is_occupied(p, 0.6):
			continue
		var roll := rng.randf()
		match b:
			"forest":
				if roll < 0.35:
					_decor("branches", p, rng.randf() * TAU)
				elif roll < 0.6:
					_decor("rubble", p, rng.randf() * TAU, 0, 0.8)
				elif roll < 0.75:
					_prop("stump", p, rng.randf() * TAU, rng.randi_range(0, 3), true)
					zone.occupy(p, 0.4, true)
				else:
					_decor("fiber_plant", p, rng.randf() * TAU, 1, rng.randf_range(0.6, 1.0))
			"town", "industrial", "military":
				if roll < 0.45:
					_decor("rubble", p, rng.randf() * TAU)
				elif roll < 0.6:
					_decor("pebbles", p, rng.randf() * TAU)
				elif roll < 0.7 and b != "military":
					_prop("barrel", p, rng.randf() * TAU)
					zone.occupy(p, 0.5, true)
				else:
					_decor("fiber_plant", p, rng.randf() * TAU, 1, rng.randf_range(0.5, 0.9))
			_:
				if roll < 0.5:
					_decor("rubble", p, rng.randf() * TAU)
				else:
					_decor("pebbles", p, rng.randf() * TAU)


# --- Habillage (ville, zone industrielle) ---------------------------------------
# Tirages propres : la suite aléatoire de la zone n'est pas touchée, donc ressources,
# conteneurs, ennemis et constructions des parties existantes restent à leur place.
# L'habillage est posé en dernier, uniquement sur des cases libres.

func _dress_rng(tag: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s_%s" % [tag, zone.zone_id]) ^ zone.rng.seed
	return r


## Point au hasard sur le contour d'un rectangle (demi-dimensions ex, ez).
func _edge_point(r: RandomNumberGenerator, c: Vector3, ex: float, ez: float) -> Vector3:
	var t := r.randf_range(-1.0, 1.0)
	match r.randi() % 4:
		0: return c + Vector3(t * ex, 0, -ez)
		1: return c + Vector3(ex, 0, t * ez)
		2: return c + Vector3(t * ex, 0, ez)
		_: return c + Vector3(-ex, 0, t * ez)


## Sol : cours de terre autour des maisons, allées jusqu'à la rue, trottoirs, cours
## bétonnées et graviers autour des entrepôts.
func _dress_ground() -> void:
	var b := str(def.get("biome", "forest"))
	if b != "town" and b != "industrial":
		_dress_ground_wild(b)
		return
	var r := _dress_rng("ground")
	for bd in _buildings:
		var c: Vector3 = bd["center"]
		var hw: float = bd["hw"]
		var hd: float = bd["hd"]
		if b == "industrial":
			_paint_rect(Vector2(c.x, c.z), Vector2(hw * 2.0 + 7.0, hd * 2.0 + 7.0), 1, 0.62)
			for i in 14:
				var e := _edge_point(r, c, hw + 3.5, hd + 3.5)
				_stamp(Vector2(e.x, e.z), r.randf_range(1.2, 2.8), 1, 0.62)
			for i in 4:
				var e := _edge_point(r, c, hw + r.randf_range(4.0, 7.0), hd + r.randf_range(4.0, 7.0))
				_stamp(Vector2(e.x, e.z), r.randf_range(2.0, 3.5), 2, 0.85)
		else:
			for i in 14:
				var e := _edge_point(r, c, hw + r.randf_range(0.3, 2.2), hd + r.randf_range(0.3, 2.2))
				_stamp(Vector2(e.x, e.z), r.randf_range(0.9, 2.2), 0, r.randf_range(0.55, 0.9))
		# Allée de la porte jusqu'à la route la plus proche dans l'axe de la porte.
		var door: Vector3 = bd["door"]
		var dir: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][int(bd["door_side"])]
		var p := door
		for step in 40:
			p += dir * 0.6
			if not zone.in_bounds(p, 2.0) or _is_road(p):
				break
			_stamp(Vector2(p.x, p.z) + Vector2(r.randf_range(-0.15, 0.15), r.randf_range(-0.15, 0.15)), r.randf_range(0.7, 0.9), 0 if b == "town" else 2, 0.8)
	if b == "town":
		# Trottoirs des rues transversales (la rue principale a déjà les siens).
		for z in _cross_streets:
			for sz in [-1, 1]:
				_paint_rect(Vector2(0, z + sz * 4.5), Vector2(half * 2.0, 2.0), 2, 0.8)
	else:
		for i in 6:
			var p := Vector3(r.randf_range(-half + 8, half - 8), 0, r.randf_range(-half + 8, half - 8))
			_stamp(Vector2(p.x, p.z), r.randf_range(3.0, 6.0), 2 if i % 2 == 0 else 0, 0.7)


## Sol des lieux sauvages : litière et terre nue en forêt, ornières dans la carrière,
## dalles de béton autour des bâtiments militaires, traînées brûlées depuis l'impact.
func _dress_ground_wild(b: String) -> void:
	var r := _dress_rng("ground")
	match b:
		"forest":
			for i in 30:
				var p := Vector2(r.randf_range(-half + 4, half - 4), r.randf_range(-half + 4, half - 4))
				_stamp(p, r.randf_range(1.2, 3.4), 0, r.randf_range(0.25, 0.5))
		"quarry":
			# Ornières des engins : deux traces parallèles qui serpentent.
			for k in 3:
				var a := Vector2(r.randf_range(-half * 0.6, half * 0.6), r.randf_range(-half * 0.6, half * 0.2))
				var dir := Vector2.from_angle(r.randf() * TAU)
				for step in 60:
					dir = dir.rotated(r.randf_range(-0.08, 0.08))
					a += dir * 0.7
					if absf(a.x) > half - 6.0 or absf(a.y) > half - 6.0:
						break
					var side := dir.orthogonal() * 0.9
					_stamp(a + side, 0.35, 0, 0.55)
					_stamp(a - side, 0.35, 0, 0.55)
			for i in 10:
				_stamp(Vector2(r.randf_range(-half + 6, half - 6), r.randf_range(-half + 6, half - 6)), r.randf_range(2.0, 4.0), 0, 0.4)
		"military":
			for bd in _buildings:
				var c: Vector3 = bd["center"]
				_paint_rect(Vector2(c.x, c.z), Vector2(float(bd["hw"]) * 2.0 + 3.0, float(bd["hd"]) * 2.0 + 3.0), 1, 0.7)
			for i in 12:
				_stamp(Vector2(r.randf_range(-22, 22), r.randf_range(-26, 15)), r.randf_range(1.0, 2.2), 0, 0.5)
		"toxic":
			# Traînées sombres rayonnant du point d'impact.
			for k in 14:
				var dir := Vector2.from_angle(TAU * float(k) / 14.0 + r.randf_range(-0.15, 0.15))
				var length := r.randf_range(14.0, 30.0)
				var t := 4.0
				while t < length:
					var w := lerpf(2.2, 0.5, t / length)
					_stamp(Vector2(0, -8) + dir * t, w, 0, 0.45 * (1.0 - t / length) + 0.15)
					t += 0.8


func _is_road(p: Vector3) -> bool:
	var x := int((p.x + half) * SPLAT_PER_M)
	var y := int((p.z + half) * SPLAT_PER_M)
	if x < 0 or y < 0 or x >= res or y >= res:
		return true
	return splat.get_pixel(x, y).g > 0.5


## Vrai si un objet de rayon `radius` peut être posé en `p` sans gêner : case libre, loin
## de l'arrivée, des sorties, de la zone de construction, des ennemis prévus, des
## constructions et des sacs des parties existantes.
func _dress_free(p: Vector3, radius: float) -> bool:
	if not zone.in_bounds(p, radius + 2.0) or zone.is_occupied(p, radius) or _kept_clear(p, radius):
		return false
	if p.distance_to(zone.spawn_point) < radius + 6.0:
		return false
	for e in zone.exit_points:
		if p.distance_to(e) < radius + 5.0:
			return false
	if zone.build_area.has_area() and zone.build_area.grow(3.0).has_point(Vector2(p.x, p.z)):
		return false
	for sp in zone.get_meta("enemy_spawns", []):
		if p.distance_to(sp["pos"]) < radius + 1.5:
			return false
	for root: Node3D in [zone.structures_root, zone.bags_root]:
		for n in root.get_children():
			if n is Node3D and p.distance_to((n as Node3D).position) < radius + 2.5:
				return false
	return true


func _kept_clear(p: Vector3, radius: float = 0.0) -> bool:
	for c in _keep_clear:
		if p.distance_to(c[0]) < float(c[1]) + radius:
			return true
	return false


## Objet d'habillage avec collision (case réservée pour les déplacements des ennemis).
func _dress_solid(model: String, p: Vector3, rot: float, extents: Vector2, variant: int = 0) -> Node3D:
	if not _dress_free(p, 0.0):
		return null
	# Toutes les cases couvertes par l'objet doivent être libres.
	var basis := Basis(Vector3.UP, rot)
	for i in int(ceil(extents.x * 2.0)) + 1:
		for j in int(ceil(extents.y * 2.0)) + 1:
			var q := p + basis * Vector3(-extents.x + minf(i, extents.x * 2.0), 0, -extents.y + minf(j, extents.y * 2.0))
			if zone.is_occupied(q, 0.0) or not _dress_free(q, 0.0):
				return null
	var n := _prop(model, p, rot, variant, true)
	zone.occupy_rect(p, extents, rot, true)
	return n


## Petit objet d'habillage sans collision ni ombre, effacé avec les détails.
func _dress_decor(model: String, p: Vector3, rot: float, variant: int = 0) -> bool:
	if not zone.in_bounds(p, 1.5) or zone.is_occupied(p, 0.4) or _kept_clear(p):
		return false
	var n := _prop(model, p, rot, variant, false)
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_limit_range(c)
	return true


func _dress_props() -> void:
	var b := str(def.get("biome", "forest"))
	if b != "town" and b != "industrial":
		return
	var r := _dress_rng("props")
	for bd in _buildings:
		var c: Vector3 = bd["center"]
		var hw: float = bd["hw"]
		var hd: float = bd["hd"]
		var side := int(bd["door_side"])
		var back := -1.0 if side == 2 else 1.0   # côté opposé à la porte (portes au nord ou au sud)
		if b == "town":
			# Benne contre un pignon, déchets et planches au pied des murs.
			if r.randf() < 0.6:
				var sx := -1.0 if r.randf() < 0.5 else 1.0
				_dress_solid("dumpster", c + Vector3(sx * (hw + 1.4), 0, r.randf_range(-hd + 1.0, hd - 1.0)), PI / 2, Vector2(1.0, 0.65), r.randi() % 2)
			for i in r.randi_range(1, 3):
				_dress_decor("trash", _edge_point(r, c, hw + 0.9, hd + 0.9), r.randf() * TAU)
			if r.randf() < 0.6:
				_dress_decor("planks", _edge_point(r, c, hw + 1.5, hd + 1.5), r.randf() * TAU)
			# Clôture de jardin à l'arrière, en partie effondrée.
			var fz := c.z + back * (hd + 3.0)
			var x := c.x - hw - 2.0
			while x <= c.x + hw + 2.0:
				if r.randf() < 0.7:
					var p := Vector3(x, 0, fz + r.randf_range(-0.15, 0.15))
					var fence := _dress_solid("fence", p, r.randf_range(-0.06, 0.06), Vector2(1.0, 0.15))
					if fence and r.randf() < 0.2:
						fence.rotation.z = r.randf_range(-0.35, 0.35)
				x += 2.0
		else:
			# Conteneurs maritimes dans la cour, parfois empilés.
			for i in r.randi_range(1, 2):
				var sx := -1.0 if r.randf() < 0.5 else 1.0
				var p := c + Vector3(sx * (hw + 3.2), 0, r.randf_range(-hd + 1.5, hd - 1.5))
				var rot := PI / 2 + r.randf_range(-0.08, 0.08)
				if _dress_solid("shipping_container", p, rot, Vector2(3.0, 1.25), r.randi() % 4) and r.randf() < 0.35:
					_prop("shipping_container", p + Vector3(0, 2.6, 0), rot + r.randf_range(-0.12, 0.12), r.randi() % 4, false)
			for i in r.randi_range(2, 3):
				var p := _edge_point(r, c, hw + 1.2, hd + 1.2)
				_dress_solid("pallets", p, r.randf() * TAU, Vector2(0.65, 0.45), r.randi() % 4)
			if r.randf() < 0.7:
				var p := c + Vector3(0, 0, back * (hd + 3.5))
				_dress_solid("pipes", p + Vector3(r.randf_range(-hw + 2.0, hw - 2.0), 0, 0), r.randf_range(-0.1, 0.1), Vector2(2.0, 1.0))
			for i in r.randi_range(2, 4):
				_dress_decor("trash" if i % 2 == 0 else "planks", _edge_point(r, c, hw + r.randf_range(1.0, 4.0), hd + r.randf_range(1.0, 4.0)), r.randf() * TAU)
			# Grillage autour de la cour, avec des trous.
			for k in 2:
				var fz := c.z + (hd + 6.0) * (-1.0 if k == 0 else 1.0)
				var x := c.x - hw - 5.0
				while x <= c.x + hw + 5.0:
					if r.randf() < 0.55:
						_dress_solid("fence", Vector3(x, 0, fz), 0.0, Vector2(1.0, 0.1), 1)
					x += 2.0
	# Déchets le long des rues.
	for i in (14 if b == "town" else 8):
		var p := Vector3(r.randf_range(-half + 6, half - 6), 0, r.randf_range(-half + 6, half - 6))
		if b == "town" and r.randf() < 0.6:
			p.x = (4.6 if r.randf() < 0.5 else -4.6) + r.randf_range(-0.4, 0.4)
		_dress_decor("trash", p, r.randf() * TAU)


# --- Habillage propre à chaque lieu ----------------------------------------------
# Comme ci-dessus : tirages séparés, posé en dernier sur des cases libres. Donne à
# chaque lieu sa silhouette (miradors, cuves, fûts toxiques...) et une entrée
# reconnaissable dès l'arrivée.

func _dress_biome() -> void:
	var r := _dress_rng("biome")
	match str(def.get("biome", "forest")):
		"forest": _dress_forest(r)
		"quarry": _dress_quarry(r)
		"town": _dress_town(r)
		"industrial": _dress_industrial(r)
		"military": _dress_military(r)
		"toxic": _dress_toxic(r)


## Essaie de poser un objet solide autour de `p` (plusieurs décalages tentés).
func _dress_near(r: RandomNumberGenerator, model: String, p: Vector3, rot: float, extents: Vector2, variant: int = 0, spread: float = 2.5) -> Node3D:
	for attempt in 6:
		var q := p if attempt == 0 else p + Vector3(r.randf_range(-spread, spread), 0, r.randf_range(-spread, spread))
		var n := _dress_solid(model, q, rot, extents, variant)
		if n:
			return n
	return null


## Point libre au hasard dans la zone (ou null : Vector3.INF).
func _dress_spot(r: RandomNumberGenerator, radius: float, margin: float = 6.0) -> Vector3:
	for attempt in 12:
		var p := Vector3(r.randf_range(-half + margin, half - margin), 0, r.randf_range(-half + margin, half - margin))
		if _dress_free(p, radius) and not _is_on_path(p, 0.5):
			return p
	return Vector3.INF


## Petits végétaux en un seul lot (une seule commande de dessin) : [position, angle, échelle].
func _dress_batch(model: String, variant: int, items: Array) -> void:
	if items.is_empty():
		return
	var part: Dictionary = (ModelFactory.get_model(model, variant)["parts"] as Array)[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = part["mesh"]
	mm.instance_count = items.size()
	for i in items.size():
		var e: Array = items[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(e[1])).scaled(Vector3.ONE * float(e[2])), e[0]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = part["material"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r := Settings.detail_range()
	if r > 0.0:
		mi.visibility_range_end = r + 17.0   # mesurée au centre du carré (demi-diagonale ~17 m)
		mi.visibility_range_end_margin = 4.0
	zone.props.add_child(mi)


func _dress_forest(r: RandomNumberGenerator) -> void:
	var refuge := zone.build_area.has_area()
	# Fougères en touffes dans le sous-bois (trois teintes). Tirage à part : leur nombre suit le
	# réglage « Végétation » de chaque joueur sans déplacer les objets solides posés ensuite.
	var fr := _dress_rng("ferns")
	# Rangées par carré de 24 m (une teinte par carré) : seuls les carrés à l'écran sont dessinés.
	var groups := {}
	var clusters := int((zone.size * zone.size / 220.0) * Settings.vegetation_factor())
	for c in clusters:
		var center := Vector3(fr.randf_range(-half + 3, half - 3), 0, fr.randf_range(-half + 3, half - 3))
		for k in fr.randi_range(2, 5):
			var p := center + Vector3(fr.randf_range(-1.8, 1.8), 0, fr.randf_range(-1.8, 1.8))
			if not zone.in_bounds(p, 1.0) or zone.is_occupied(p, 0.0) or _is_on_path(p, 0.6):
				continue
			if p.distance_to(zone.spawn_point) < 2.5 or _kept_clear(p, 0.6):
				continue
			if refuge and zone.build_area.grow(1.0).has_point(Vector2(p.x, p.z)):
				continue
			var key := Vector2i(int((p.x + half) / 24.0), int((p.z + half) / 24.0))
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append([p, fr.randf() * TAU, fr.randf_range(0.85, 1.45)])
	for key: Vector2i in groups:
		_dress_batch("fern", (key.x * 7 + key.y * 3) % 3, groups[key])
	# Troncs couchés.
	for i in (4 if refuge else 8):
		var p := _dress_spot(r, 2.4)
		if p != Vector3.INF:
			_dress_solid("log_fallen", p, r.randf() * TAU, Vector2(2.3, 0.4))
	if refuge:
		_dress_refuge(r)
	else:
		# Entrée : panneau de bois et tronc en travers du bas-côté.
		var e := zone.spawn_point + Vector3(0, 0, -2.5)
		_dress_near(r, "sign", e + Vector3(-6.8, 0, 0), 0.3, Vector2(0.2, 0.2), 0, 1.0)
		_dress_near(r, "log_fallen", e + Vector3(8.5, 0, -2.0), 0.25, Vector2(2.3, 0.4), 0, 1.5)


## Refuge : le seul lieu chaud. Lanternes allumées qui encadrent l'entrée du camp.
func _dress_refuge(r: RandomNumberGenerator) -> void:
	var area := zone.build_area
	var gate_z := area.end.y + 3.6
	# Centre du chemin à la hauteur de l'entrée (le chemin serpente) : les lanternes l'encadrent.
	var path_x := 0.0
	var hits := 0
	var x := -14.0
	while x <= 14.0:
		var px := int((x + half) * SPLAT_PER_M)
		var pz := int((gate_z + half) * SPLAT_PER_M)
		if px >= 0 and pz >= 0 and px < res and pz < res and splat.get_pixel(px, pz).r > 0.9:
			path_x += x
			hits += 1
		x += 0.25
	if hits > 0:
		path_x /= float(hits)
	var posts: Array[Vector3] = []
	for sx in [-1.0, 1.0]:
		for dx in [2.6, 3.2, 3.8, 4.6]:
			var p := Vector3(path_x + sx * dx, 0, gate_z)
			if _dress_solid("lantern_post", p, (PI if sx < 0 else 0.0), Vector2(0.15, 0.15)):
				posts.append(p)
				break
	# Une seule lumière pour les deux lanternes (chaque lumière ajoute une passe de rendu).
	if not posts.is_empty():
		var mid := Vector3.ZERO
		for p in posts:
			mid += p
		_lantern_light(mid / float(posts.size()) + Vector3(0, 1.9, 0.3))
	# Lanternes aux angles opposés du camp, sans lumière (le coût reste celui d'un objet).
	for c in [Vector3(area.position.x - 3.6, 0, area.position.y - 3.6), Vector3(area.end.x + 3.6, 0, area.position.y - 3.6)]:
		_dress_near(r, "lantern_post", c, r.randf() * TAU, Vector2(0.15, 0.15), 0, 1.5)
	_dress_near(r, "sign", Vector3(path_x - 5.0, 0, gate_z + 1.5), 0.4, Vector2(0.2, 0.2), 0, 1.0)


func _lantern_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("ff9a48")
	light.light_energy = 2.6
	light.omni_range = 8.5
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = pos
	# Allumée seulement à la tombée du jour (DayNight) : aucun coût en plein jour.
	light.add_to_group("night_lights")
	light.visible = false
	zone.props.add_child(light)


func _dress_quarry(r: RandomNumberGenerator) -> void:
	for i in 7:
		var p := _dress_spot(r, 1.8)
		if p != Vector3.INF:
			_dress_solid("gravel_pile", p, r.randf() * TAU, Vector2(1.5, 1.2))
	for i in 3:
		var p := _dress_spot(r, 0.5)
		if p != Vector3.INF:
			_dress_solid("hazard_sign", p, r.randf_range(-0.6, 0.6), Vector2(0.15, 0.15))
	var e := zone.spawn_point + Vector3(0, 0, -2.5)
	_dress_near(r, "hazard_sign", e + Vector3(-6.6, 0, 0), 0.25, Vector2(0.15, 0.15), 0, 1.0)
	_dress_near(r, "gravel_pile", e + Vector3(-9.5, 0, -3.0), r.randf() * TAU, Vector2(1.5, 1.2), 0, 2.0)
	_dress_near(r, "tire_stack", e + Vector3(7.5, 0, -1.5), 0.0, Vector2(0.45, 0.45), 0, 1.0)


func _dress_town(r: RandomNumberGenerator) -> void:
	# Barrage improvisé à l'entrée de la ville, sur les bas-côtés de la rue principale.
	var e := zone.spawn_point + Vector3(0, 0, -3.0)
	_dress_near(r, "car_burnt", e + Vector3(-8.5, 0, -1.0), 0.35, Vector2(1.0, 2.2), 0, 1.5)
	_dress_near(r, "concrete_block", e + Vector3(7.5, 0, -2.0), PI / 2 + 0.2, Vector2(1.0, 0.35), 0, 1.0)
	_dress_near(r, "hazard_sign", e + Vector3(6.8, 0, 1.0), -0.3, Vector2(0.15, 0.15), 1, 1.0)
	for i in 3:
		var p := _dress_spot(r, 2.3)
		if p != Vector3.INF:
			_dress_solid("car_burnt", p, r.randf() * TAU, Vector2(1.0, 2.2))


func _dress_industrial(r: RandomNumberGenerator) -> void:
	# Cuves de stockage : la silhouette de la zone, visibles de loin.
	var tanks := 0
	for i in 14:
		if tanks >= 4:
			break
		var p := _dress_spot(r, 3.2, 10.0)
		if p != Vector3.INF and _dress_solid("tank", p, r.randf() * TAU, Vector2(2.4, 2.4), r.randi() % 3):
			tanks += 1
	for i in 4:
		var p := _dress_spot(r, 0.5)
		if p != Vector3.INF:
			_dress_solid("hazard_sign", p, r.randf_range(-0.6, 0.6), Vector2(0.15, 0.15), r.randi() % 2)
	var e := zone.spawn_point + Vector3(0, 0, -2.5)
	_dress_near(r, "hazard_sign", e + Vector3(-6.8, 0, 0), 0.2, Vector2(0.15, 0.15), 1, 1.0)
	_dress_near(r, "pallets", e + Vector3(7.6, 0, -1.5), 0.4, Vector2(0.65, 0.45), 1, 1.0)
	_dress_near(r, "barrel", e + Vector3(7.0, 0, 0.8), 0.0, Vector2(0.35, 0.35), 0, 1.0)
	_dress_near(r, "barrel", e + Vector3(-8.0, 0, -2.0), 0.0, Vector2(0.35, 0.35), 0, 1.0)


func _dress_military(r: RandomNumberGenerator) -> void:
	# Miradors dans deux angles du périmètre.
	var corners := [Vector3(-20.5, 0, -24.5), Vector3(20.5, 0, -24.5), Vector3(20.5, 0, 13.5), Vector3(-20.5, 0, 13.5)]
	var towers := 0
	for c in corners:
		if towers >= 2:
			break
		if _dress_near(r, "watchtower", c, PI if c.z > 0 else 0.0, Vector2(1.45, 1.45), 0, 1.2):
			towers += 1
	# Hérissons et barbelés devant la clôture sud, portail dégagé.
	for x in [-14.0, -9.5, 9.5, 14.0]:
		_dress_near(r, "hedgehog", Vector3(x, 0, 21.0 + r.randf_range(-0.8, 0.8)), r.randf() * TAU, Vector2(0.8, 0.8), 0, 1.0)
	var x := -22.0
	while x <= 22.0:
		if absf(x) > 6.0 and r.randf() < 0.75:
			_dress_solid("barbed_wire", Vector3(x, 0, 18.6), r.randf_range(-0.05, 0.05), Vector2(1.5, 0.4))
		x += 3.2
	for sx in [-1.0, 1.0]:
		_dress_near(r, "hazard_sign", Vector3(sx * 5.0, 0, 18.8), 0.0, Vector2(0.15, 0.15), 1, 0.8)


func _dress_toxic(r: RandomNumberGenerator) -> void:
	# Fûts éventrés près des mares, panneaux d'alerte autour de l'impact, arbres morts, os.
	for w in _water:
		var c: Vector3 = w[0]
		var rad: float = w[1]
		for k in r.randi_range(1, 2):
			var a := r.randf() * TAU
			_dress_near(r, "toxic_barrel", c + Vector3(cos(a), 0, sin(a)) * (rad + 1.2), r.randf() * TAU, Vector2(0.45, 0.45), r.randi() % 2, 1.0)
	for i in 5:
		var p := _dress_spot(r, 0.6)
		if p != Vector3.INF:
			_dress_solid("toxic_barrel", p, r.randf() * TAU, Vector2(0.45, 0.45), r.randi() % 2)
	for i in 6:
		var a := TAU * float(i) / 6.0 + r.randf_range(-0.2, 0.2)
		_dress_near(r, "hazard_sign", Vector3(cos(a) * 20.0, 0, -8.0 + sin(a) * 20.0), -a + PI / 2, Vector2(0.15, 0.15), 0, 1.5)
	for i in 10:
		var p := _dress_spot(r, 0.5)
		if p != Vector3.INF:
			_dress_solid("dead_tree", p, r.randf() * TAU, Vector2(0.3, 0.3), r.randi() % 4)
	for i in 8:
		var p := Vector3(r.randf_range(-half + 6, half - 6), 0, r.randf_range(-half + 6, half - 6))
		_dress_decor("bones", p, r.randf() * TAU)
	var e := zone.spawn_point + Vector3(0, 0, -2.5)
	_dress_near(r, "hazard_sign", e + Vector3(-6.8, 0, 0), 0.2, Vector2(0.15, 0.15), 1, 1.0)
	_dress_near(r, "toxic_barrel", e + Vector3(7.5, 0, -1.5), 1.1, Vector2(0.45, 0.45), 0, 1.0)
	_dress_near(r, "dead_tree", e + Vector3(-9.0, 0, -3.5), 0.7, Vector2(0.3, 0.3), 1, 1.5)


## Petits éléments de décor : effacés au-delà de la distance d'affichage des détails.
func _decor(model: String, pos: Vector3, rot_y: float, variant: int = 0, scale: float = 1.0) -> void:
	var n := _prop(model, pos, rot_y, variant, false, scale)
	for c in n.get_children():
		if c is GeometryInstance3D:
			_limit_range(c)


func _limit_range(g: GeometryInstance3D) -> void:
	var r := Settings.detail_range()
	if r > 0.0:
		g.visibility_range_end = r
		g.visibility_range_end_margin = 4.0


## Bordure : arbres (ou rochers / murs) décoratifs hors zone, murs invisibles.
func _build_border() -> void:
	var b := str(def.get("biome", "forest"))
	var ring_models: Array = ["pine", "pine", "birch", "dead_tree"]
	match b:
		"quarry", "toxic": ring_models = ["dead_tree", "rock", "pine"]
		"town", "industrial": ring_models = ["dead_tree", "pine", "brick_wall"]
		"military": ring_models = ["pine", "dead_tree", "pine"]
	var count := int(zone.size * 1.6)
	for i in count:
		var side := i % 4
		var t := rng.randf_range(-half - 6, half + 6)
		var depth := rng.randf_range(0.5, 9.0)
		var p := Vector3.ZERO
		match side:
			0: p = Vector3(t, 0, -half - depth)
			1: p = Vector3(half + depth, 0, t)
			2: p = Vector3(t, 0, half + depth)
			3: p = Vector3(-half - depth, 0, t)
		if side == 2 and absf(p.x) < 6.0:
			continue
		var m: String = ring_models[rng.randi() % ring_models.size()]
		var variant := rng.randi_range(0, 3)
		if m == "brick_wall":
			variant = 2
		var s := rng.randf_range(0.9, 1.35) if m != "rock" else rng.randf_range(1.5, 2.8)
		_prop(m, p, rng.randf() * TAU, variant, false, s)
	# Murs invisibles
	for side in 4:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(zone.size + 4.0, 6.0, 2.0) if side % 2 == 0 else Vector3(2.0, 6.0, zone.size + 4.0)
		cs.shape = shape
		body.add_child(cs)
		match side:
			0: body.position = Vector3(0, 3, -half - 1.0)
			1: body.position = Vector3(half + 1.0, 3, 0)
			2: body.position = Vector3(0, 3, half + 1.0)
			3: body.position = Vector3(-half - 1.0, 3, 0)
		zone.add_child(body)


## Carte des surfaces pour les pas (lue dans la texture de sol) et ancrages des sons
## d'ambiance (bâtiments, plans d'eau).
func _build_surface() -> void:
	var n := zone.size
	var surf := PackedByteArray()
	surf.resize(n * n)
	var kind := str(def.get("biome", "forest"))
	var base := 1 if kind in ["quarry", "toxic"] else 0
	var special := 7 if kind == "toxic" else 1
	var data := splat.get_data()
	for y in n:
		var row := (mini(y * SPLAT_PER_M + 1, res - 1) * res) * 4
		for x in n:
			var i := row + mini(x * SPLAT_PER_M + 1, res - 1) * 4
			var s := base
			if data[i + 1] > 127:
				s = 3   # route
			elif data[i + 2] > 115:
				s = 2   # gravier
			elif data[i + 3] > 127:
				s = special
			elif data[i] > 115:
				s = 1   # terre
			surf[y * n + x] = s
	var anchors := {"building": [], "water": []}
	for b in _buildings:
		var c: Vector3 = b["center"]
		var hw: float = b["hw"]
		var hd: float = b["hd"]
		var floor_s := 3 if str(b["model"]) == "metal_wall" else 4
		for cz in range(int(floor(c.z - hd + half)), int(ceil(c.z + hd + half))):
			for cx in range(int(floor(c.x - hw + half)), int(ceil(c.x + hw + half))):
				if cx >= 0 and cz >= 0 and cx < n and cz < n:
					surf[cz * n + cx] = floor_s
		anchors["building"].append([c, Vector2(hw, hd)])
	for w in _water:
		var c: Vector3 = w[0]
		var r: float = w[1]
		var wet := 7 if zone.toxic else 6
		var ri := int(ceil(r))
		var cc := zone.world_to_cell(c)
		for cz in range(cc.y - ri, cc.y + ri + 1):
			for cx in range(cc.x - ri, cc.x + ri + 1):
				if cx >= 0 and cz >= 0 and cx < n and cz < n and Vector2(cx - cc.x, cz - cc.y).length() <= r:
					surf[cz * n + cx] = wet
		anchors["water"].append([c, r])
	zone.surface = surf
	zone.sound_anchors = anchors


func _build_ground() -> void:
	var tex := ImageTexture.create_from_image(splat)
	var mat := ShaderMaterial.new()
	mat.shader = Materials.GROUND_SHADER
	mat.set_shader_parameter("splat", tex)
	mat.set_shader_parameter("noise_tex", Materials.noise_texture())
	mat.set_shader_parameter("albedo_arr", Materials.GROUND_ALBEDO)
	mat.set_shader_parameter("normal_arr", Materials.GROUND_NORMAL)
	mat.set_shader_parameter("zone_size", float(zone.size))
	for k in ["grass_a", "grass_b", "dirt", "road", "gravel", "special", "outside"]:
		mat.set_shader_parameter(k, Color(str(biome[k])))
	mat.set_shader_parameter("special_glow", float(biome.get("special_glow", 0.0)))
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(zone.size + 60.0, zone.size + 60.0)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	var cs := CollisionShape3D.new()
	var shape := WorldBoundaryShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	zone.add_child(body)


func _build_grass() -> void:
	var density: float = float(biome.get("grass", 0.5)) * Settings.vegetation_factor()
	if density <= 0.0:
		return
	var tints: Array = biome.get("grass_tint", ["3f5a2c"])
	# Tirage propre à l'herbe : sa densité (réglage graphique) ne décale pas les tirages
	# suivants (ennemis), identiques chez tous les joueurs quels que soient leurs réglages.
	var grng := RandomNumberGenerator.new()
	grng.seed = hash("grass_%s" % zone.zone_id) ^ zone.rng.seed
	var tuft_meshes: Array[Mesh] = []
	for v in 3:
		var b := MeshBuilder.new(1000 + v)
		b.color_jitter = 0.05
		# Teinte un peu plus claire que la palette : le shader assombrit le pied des brins.
		var base_col := Color(str(tints[v % tints.size()])).lightened(0.12)
		for i in 10:
			var a := b.rng.randf() * TAU
			var d := b.rng.randf_range(0.0, 0.2)
			var h := b.rng.randf_range(0.18, 0.46)
			var col := base_col.lerp(Color("8a8448"), b.rng.randf_range(0.0, 0.35))
			b.blade(Vector3(cos(a) * d, 0, sin(a) * d), h, b.rng.randf_range(0.035, 0.055), b.rng.randf() * TAU, Vector2(cos(a), sin(a)) * h * 0.35, col, col)
		tuft_meshes.append(b.commit())
	var chunk := 16.0
	var chunks := int(ceil(zone.size / chunk))
	for cx in chunks:
		for cz in chunks:
			var transforms: Array[Array] = [[], [], []]
			var per_chunk := int(chunk * chunk * density)
			for i in per_chunk:
				var p := Vector3(-half + cx * chunk + grng.randf() * chunk, 0, -half + cz * chunk + grng.randf() * chunk)
				if not zone.in_bounds(p, 0.5):
					continue
				var sx := int((p.x + half) * SPLAT_PER_M)
				var sy := int((p.z + half) * SPLAT_PER_M)
				var c := splat.get_pixel(clampi(sx, 0, res - 1), clampi(sy, 0, res - 1))
				if c.r > 0.45 or c.g > 0.3 or c.b > 0.5 or c.a > 0.6:
					continue
				if zone.astar.is_point_solid(zone.world_to_cell(p)):
					continue
				var t := Transform3D(Basis(Vector3.UP, grng.randf() * TAU).scaled(Vector3.ONE * grng.randf_range(0.7, 1.4)), p)
				transforms[grng.randi() % 3].append(t)
			for v in 3:
				if transforms[v].is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = tuft_meshes[v]
				mm.instance_count = transforms[v].size()
				for i in transforms[v].size():
					mm.set_instance_transform(i, transforms[v][i])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.material_override = Materials.grass()
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_limit_range(mmi)
				zone.props.add_child(mmi)


## Prépare la liste des apparitions d'ennemis (instanciés par GameWorld).
func _plan_enemies() -> void:
	var spawns: Array = []
	for entry in def.get("enemies", []):
		var id := str(entry["id"])
		var total := int(entry.get("count", 0)) + int(entry.get("night", 0))
		var pack_center := Vector3.INF
		for i in total:
			var key := _key("e")
			var night_only := i >= int(entry.get("count", 0))
			var p := Vector3.INF
			if entry.get("pack", false):
				if pack_center == Vector3.INF:
					pack_center = zone.random_free_position(12.0, zone.spawn_point, 30.0, 1.0)
				if pack_center != Vector3.INF:
					p = pack_center + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
			else:
				p = zone.random_free_position(8.0, zone.spawn_point, 22.0, 0.8)
			if p == Vector3.INF or not zone.is_walkable(p):
				continue
			spawns.append({"id": id, "pos": p, "key": key, "night": night_only})
	zone.set_meta("enemy_spawns", spawns)


func _restore_bags() -> void:
	for bag in zone.state.get("bags", []):
		var lb := LootBag.new()
		lb.setup(bag.get("items", []), zone, bag.get("death", false), float(bag.get("time", 0.0)), str(bag.get("uid", "")))
		var p: Array = bag.get("pos", [0, 0, 0])
		lb.position = Vector3(float(p[0]), 0.0, float(p[2]))
		zone.bags_root.add_child(lb)


## Caisses de ravitaillement larguées pendant une visite précédente.
func _restore_drops() -> void:
	for d in zone.state.get("drops", []):
		var p: Array = d.get("pos", [0, 0, 0])
		EventDirector.place_drop(zone, str(d.get("key", "")), Vector3(float(p[0]), 0.0, float(p[2])), false, Game.world_minutes - float(d.get("t", 0.0)))


func _restore_structures() -> void:
	for d in zone.state.get("structures", []):
		if d is Dictionary and Database.structures.has(str(d.get("id", ""))):
			zone.structures_root.add_child(Structure.from_state(d, zone))
