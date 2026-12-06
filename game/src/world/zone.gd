class_name Zone
extends Node3D
## Une zone jouable (refuge, forêt, ville...) générée par ZoneBuilder.
##
## Contient le décor, les ressources, les conteneurs, les constructions et les
## ennemis, ainsi qu'une grille A* (1 case = 1 m) pour la navigation des PNJ.
## L'état modifiable (ressources récoltées, conteneurs fouillés, ennemis tués,
## sacs au sol, constructions) vit dans Game.zone_state(zone_id) ; store_state()
## y recopie ce qui a changé.

var zone_id := ""
var def: Dictionary = {}
var state: Dictionary = {}
var size := 100
var half := 50.0
var rng := RandomNumberGenerator.new()
var astar := AStarGrid2D.new()
## Cases occupées pendant la génération (évite les chevauchements).
var occupied := PackedByteArray()
var spawn_point := Vector3.ZERO
var exit_points: Array[Vector3] = []
var toxic := false
## Zone de construction autorisée (refuge) : Rect2 en mètres, ou Rect2() si aucune.
var build_area := Rect2()

## Nature du sol, pour le son des pas : un octet par case de 1 m (index dans SURFACES).
const SURFACES: Array[String] = ["grass", "dirt", "gravel", "concrete", "wood", "metal", "water", "mud"]
var surface := PackedByteArray()
## Planchers construits (case -> niveau 0 bois, 1 pierre, 2 métal).
var floor_tiles: Dictionary = {}
## Points d'ancrage des sons d'ambiance : "building" -> [[centre, demi-taille]],
## "water" -> [[centre, rayon]].
var sound_anchors: Dictionary = {"building": [], "water": []}
## Lieux à découvrir (PoiBuilder) : [{key, kind, name, pos, radius, xp}].
var pois: Array = []

var props: Node3D
var resources_root: Node3D
var containers_root: Node3D
var structures_root: Node3D
var enemies_root: Node3D
var bags_root: Node3D
var effects_root: Node3D


func _init() -> void:
	name = "Zone"


func setup(id: String) -> void:
	zone_id = id
	def = Database.get_zone(id)
	state = Game.zone_state(id)
	size = int(def.get("size", 100))
	half = size * 0.5
	toxic = def.get("toxic", false)
	rng.seed = int(state.get("seed", 1))
	occupied.resize(size * size)
	occupied.fill(0)
	astar.region = Rect2i(0, 0, size, size)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for n in ["Props", "Resources", "Containers", "Structures", "Enemies", "Bags", "Effects"]:
		var node := Node3D.new()
		node.name = n
		add_child(node)
	props = $Props
	resources_root = $Resources
	containers_root = $Containers
	structures_root = $Structures
	enemies_root = $Enemies
	bags_root = $Bags
	effects_root = $Effects


# --- Grille --------------------------------------------------------------------

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x + half)), 0, size - 1), clampi(int(floor(p.z + half)), 0, size - 1))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(c.x - half + 0.5, 0.0, c.y - half + 0.5)


func in_bounds(p: Vector3, margin: float = 0.0) -> bool:
	return absf(p.x) < half - margin and absf(p.z) < half - margin


func is_occupied(p: Vector3, radius: float = 0.0) -> bool:
	var r := int(ceil(radius))
	var c := world_to_cell(p)
	for x in range(c.x - r, c.x + r + 1):
		for y in range(c.y - r, c.y + r + 1):
			if x < 0 or y < 0 or x >= size or y >= size:
				return true
			if occupied[y * size + x] != 0:
				return true
	return false


## Marque un disque comme occupé ; solid=true le rend aussi infranchissable pour l'IA.
func occupy(p: Vector3, radius: float, solid: bool = true) -> void:
	var c := world_to_cell(p)
	var r := int(ceil(radius))
	for x in range(c.x - r, c.x + r + 1):
		for y in range(c.y - r, c.y + r + 1):
			if x < 0 or y < 0 or x >= size or y >= size:
				continue
			var d := Vector2(x - c.x, y - c.y).length()
			if d <= radius + 0.25:
				occupied[y * size + x] = 1
				if solid and d <= maxf(radius - 0.35, 0.0) + 0.5:
					astar.set_point_solid(Vector2i(x, y), true)


## Marque un rectangle (centre, taille, rotation Y) comme infranchissable.
func occupy_rect(center: Vector3, extents: Vector2, rot_y: float, solid: bool = true) -> void:
	var basis := Basis(Vector3.UP, rot_y)
	var steps_x := int(ceil(extents.x * 2.0))
	var steps_z := int(ceil(extents.y * 2.0))
	for i in steps_x + 1:
		for j in steps_z + 1:
			var local := Vector3(-extents.x + i * (extents.x * 2.0 / maxf(steps_x, 1)), 0, -extents.y + j * (extents.y * 2.0 / maxf(steps_z, 1)))
			var p := center + basis * local
			var c := world_to_cell(p)
			occupied[c.y * size + c.x] = 1
			if solid:
				astar.set_point_solid(c, true)


func set_cell_solid(p: Vector3, solid: bool) -> void:
	astar.set_point_solid(world_to_cell(p), solid)


func is_walkable(p: Vector3) -> bool:
	if not in_bounds(p, 0.5):
		return false
	return not astar.is_point_solid(world_to_cell(p))


# --- Sol et sons de pas -----------------------------------------------------------

func surface_at(p: Vector3) -> String:
	if surface.is_empty():
		return "dirt"
	var c := world_to_cell(p)
	return SURFACES[surface[c.y * size + c.x]]


## Surface sous un personnage : plancher construit s'il y en a un, sinon le sol.
func footstep_surface(p: Vector3) -> String:
	if not floor_tiles.is_empty():
		var t: Variant = floor_tiles.get(world_to_cell(p))
		if t != null:
			return ["wood", "concrete", "metal"][clampi(int(t), 0, 2)]
	return surface_at(p)


## Enregistre (niveau >= 0) ou retire (-1) un plancher de 2 × 2 m centré en p.
func set_floor(p: Vector3, floor_tier: int) -> void:
	for ox in [-0.5, 0.5]:
		for oz in [-0.5, 0.5]:
			var c := world_to_cell(p + Vector3(ox, 0.0, oz))
			if floor_tier < 0:
				floor_tiles.erase(c)
			else:
				floor_tiles[c] = floor_tier


## Chemin (liste de points du monde) entre deux positions.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := world_to_cell(from)
	var b := world_to_cell(to)
	if astar.is_point_solid(b):
		b = _nearest_free(b)
	if astar.is_point_solid(a):
		a = _nearest_free(a)
	var cells := astar.get_id_path(a, b, true)
	var out := PackedVector3Array()
	for c in cells:
		out.append(cell_to_world(c))
	return out


func _nearest_free(c: Vector2i) -> Vector2i:
	for r in range(1, 6):
		for x in range(c.x - r, c.x + r + 1):
			for y in range(c.y - r, c.y + r + 1):
				var p := Vector2i(x, y)
				if astar.is_in_boundsv(p) and not astar.is_point_solid(p):
					return p
	return c


## Position libre aléatoire (pour l'apparition d'ennemis, de ressources...).
func random_free_position(margin: float = 6.0, avoid: Vector3 = Vector3.INF, avoid_radius: float = 0.0, radius: float = 0.6, tries: int = 60) -> Vector3:
	for i in tries:
		var p := Vector3(rng.randf_range(-half + margin, half - margin), 0, rng.randf_range(-half + margin, half - margin))
		if avoid != Vector3.INF and p.distance_to(avoid) < avoid_radius:
			continue
		if build_area.has_area() and build_area.grow(2.0).has_point(Vector2(p.x, p.z)):
			continue
		if not is_occupied(p, radius):
			return p
	return Vector3.INF


# --- Requêtes ------------------------------------------------------------------

## Positions et rayons des ennemis vivants, relevés une fois par pas de physique
## (évitement mutuel : chaque ennemi les parcourt sans recalculer les positions).
var crowd_positions := PackedVector3Array()
var crowd_radii := PackedFloat32Array()
var _crowd_frame := -1


func refresh_crowd() -> void:
	var f := Engine.get_physics_frames()
	if f == _crowd_frame:
		return
	_crowd_frame = f
	crowd_positions.clear()
	crowd_radii.clear()
	for e in enemies_root.get_children():
		if e is Enemy and (e as Enemy).state != Enemy.State.DEAD:
			crowd_positions.append((e as Enemy).global_position)
			crowd_radii.append((e as Enemy).body_radius())


func get_enemies() -> Array:
	return enemies_root.get_children().filter(func(e: Node) -> bool: return e.has_method("is_alive") and e.is_alive())


## Identifiants des stations de fabrication (établi, feu...) proches d'une position.
func stations_near(pos: Vector3, radius: float = 3.5) -> Array:
	var out: Array = []
	for s in structures_root.get_children():
		if s.has_method("station_id") and s.station_id() != "" and s.global_position.distance_to(pos) <= radius:
			if not out.has(s.station_id()):
				out.append(s.station_id())
	return out


func is_near_fire(pos: Vector3) -> bool:
	for s in structures_root.get_children():
		if s.has_method("warmth_radius") and s.warmth_radius() > 0.0 and s.global_position.distance_to(pos) <= s.warmth_radius():
			return true
	return false


# --- État -----------------------------------------------------------------------

## Recopie l'état courant dans Game.zone_states (avant sauvegarde ou départ).
func store_state() -> void:
	for c in containers_root.get_children():
		if c.has_method("store_state"):
			c.store_state(state)
	var bags: Array = []
	for b in bags_root.get_children():
		if b.has_method("to_state") and not b.is_queued_for_deletion():
			var d: Dictionary = b.to_state()
			if not d.is_empty():
				bags.append(d)
	state["bags"] = bags
	var structures: Array = []
	for s in structures_root.get_children():
		if s.has_method("to_state") and not s.is_queued_for_deletion():
			structures.append(s.to_state())
	state["structures"] = structures
	state["visited"] = true
