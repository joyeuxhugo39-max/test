class_name ModelFactory
extends RefCounted


## Fabrique de modèles 3D procéduraux (low-poly), mis en cache par (modèle, variante).
##
## get_model() renvoie un dictionnaire :
##   parts  : [{mesh, material}]   (plusieurs matériaux possibles)
##   shape  : Shape3D de collision (ou null)
##   shape_offset : Vector3
##   height : hauteur approximative (pour les étiquettes et effets)
## instantiate() construit directement un Node3D prêt à l'emploi.

const BARK := Color("4a3a2c")
const BARK_DARK := Color("3a2e24")
const PINE := [Color("2e4429"), Color("35502f"), Color("3b5532"), Color("2b4026")]
const PINE_DYING := Color("4f4a2e")
const BIRCH_BARK := Color("b5ae9b")
const BIRCH_LEAVES := [Color("62702f"), Color("566a2e"), Color("727636"), Color("677434")]
const DEAD_WOOD := Color("54493d")
const ROCK := [Color("66645e"), Color("5d5b56"), Color("6f6b62")]
const MOSS := Color("4b5636")
const RUST := Color("7a4426")
const RUST_LIGHT := Color("9a5a2e")
const PLANK := Color("6b5039")
const PLANK_DARK := Color("4e3a2a")
const METAL := Color("5c615f")
const METAL_DARK := Color("3a3e3d")
const CLOTH := Color("6a6450")

## Silhouettes de l'atlas du feuillage (assets/textures/foliage.png, tools/build_foliage.py).
const ATLAS_PINE := Rect2(0.004, 0.004, 0.492, 0.492)
const ATLAS_LEAVES := Rect2(0.504, 0.004, 0.492, 0.492)
const ATLAS_GRASS := Rect2(0.004, 0.504, 0.492, 0.492)
const ATLAS_FERN := Rect2(0.504, 0.504, 0.492, 0.492)

static var _cache: Dictionary = {}


static func get_model(model: String, variant: int = 0) -> Dictionary:
	var key := "%s#%d" % [model, variant]
	if _cache.has(key):
		return _cache[key]
	var result: Dictionary = {"parts": [], "shape": null, "shape_offset": Vector3.ZERO, "height": 1.0}
	var seed_value := hash(key)
	match model:
		"pine": _pine(result, seed_value, variant)
		"birch": _birch(result, seed_value)
		"dead_tree": _dead_tree(result, seed_value)
		"stump": _stump(result, seed_value)
		"rock": _rock(result, seed_value, false)
		"ore": _rock(result, seed_value, true)
		"rubble": _rubble(result, seed_value)
		"berry_bush": _berry_bush(result, seed_value, variant == 0)
		"fiber_plant": _fiber_plant(result, seed_value, variant == 0)
		"mushrooms": _mushrooms(result, seed_value, variant == 0)
		"pebbles": _pebbles(result, seed_value)
		"branches": _branches(result, seed_value)
		"scrap_pile": _scrap_pile(result, seed_value)
		"electronics_pile": _electronics_pile(result, seed_value)
		"crate": _crate(result, seed_value, variant == 1)
		"hunter_box": _metal_box(result, seed_value, Color("3d4a34"), Vector3(1.1, 0.6, 0.6), variant == 1)
		"military": _metal_box(result, seed_value, Color("4a5236"), Vector3(1.5, 0.65, 0.75), variant == 1)
		"toolbox": _tool_chest(result, seed_value)
		"cabinet": _cabinet(result, seed_value)
		"fridge": _fridge(result, seed_value)
		"medical": _medical(result, seed_value)
		"locker": _locker(result, seed_value)
		"car": _car(result, seed_value, variant)
		"bag": _bag(result, seed_value)
		"campfire": _campfire(result, seed_value)
		"workbench": _workbench(result, seed_value)
		"chest": _chest(result, seed_value, false)
		"large_chest": _chest(result, seed_value, true)
		"furnace": _furnace(result, seed_value)
		"bed": _bed(result, seed_value)
		"rain_collector": _rain_collector(result, seed_value)
		"floor": _floor(result, seed_value, variant)
		"wall": _wall(result, seed_value, variant)
		"door": _door_frame(result, seed_value, variant)
		"door_leaf": _door_leaf(result, seed_value, variant)
		"log_wall": _log_wall(result, seed_value, variant)
		"brick_wall": _brick_wall(result, seed_value, variant)
		"metal_wall": _metal_wall(result, seed_value, variant)
		"fence": _fence(result, seed_value, variant)
		"barrel": _barrel(result, seed_value)
		"tire_stack": _tire_stack(result, seed_value)
		"pole": _pole(result, seed_value)
		"tent": _tent(result, seed_value)
		"sign": _sign(result, seed_value)
		"concrete_block": _concrete_block(result, seed_value)
		"sandbags": _sandbags(result, seed_value)
		"machinery": _machinery(result, seed_value)
		"hunter_stand": _hunter_stand(result, seed_value)
		"shipping_container": _shipping_container(result, seed_value, variant)
		"pallets": _pallets(result, seed_value, variant)
		"pipes": _pipes(result, seed_value)
		"dumpster": _dumpster(result, seed_value, variant)
		"trash": _trash(result, seed_value)
		"planks": _planks(result, seed_value)
		"ore_rich": _rich_ore(result, seed_value)
		"herbs": _herbs(result, seed_value, variant == 0)
		"stash": _stash(result, seed_value, variant == 1)
		"suitcase": _suitcase(result, seed_value, variant == 1)
		"airdrop": _airdrop(result, seed_value, variant == 1)
		"parachute": _parachute(result, seed_value, variant == 1)
		"heli_wreck": _heli_wreck(result, seed_value)
		"campfire_cold": _campfire_cold(result, seed_value)
		"car_burnt": _car_burnt(result, seed_value)
		"fern": _fern(result, seed_value, variant)
		"log_fallen": _log_fallen(result, seed_value)
		"watchtower": _watchtower(result, seed_value)
		"hedgehog": _hedgehog(result, seed_value)
		"barbed_wire": _barbed_wire(result, seed_value)
		"tank": _tank(result, seed_value, variant)
		"toxic_barrel": _toxic_barrel(result, seed_value, variant)
		"hazard_sign": _hazard_sign(result, seed_value, variant)
		"gravel_pile": _gravel_pile(result, seed_value)
		"lantern_post": _lantern_post(result, seed_value)
		"bones": _bones(result, seed_value)
		_:
			if model.begins_with("held_"):
				_held(result, seed_value, model.substr(5))
			else:
				push_warning("ModelFactory : modèle inconnu " + model)
				var b := MeshBuilder.new(seed_value)
				b.box(Vector3(0, 0.5, 0), Vector3.ONE, Color.MAGENTA)
				_add(result, b, Materials.prop())
	_cache[key] = result
	return result


## Construit un Node3D contenant les maillages du modèle (sans collision).
static func instantiate(model: String, variant: int = 0, cast_shadows: bool = true) -> Node3D:
	var data := get_model(model, variant)
	var root := Node3D.new()
	root.name = model.capitalize().replace(" ", "")
	for part in data["parts"]:
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"]
		mi.material_override = part["material"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows and part.get("shadow", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


## Ajoute une collision statique au nœud (couche « world »).
static func add_collision(parent: Node3D, model: String, variant: int = 0, layer: int = 1) -> StaticBody3D:
	var data := get_model(model, variant)
	if data["shape"] == null:
		return null
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = data["shape"]
	cs.position = data["shape_offset"]
	body.add_child(cs)
	parent.add_child(body)
	return body


static func _add(result: Dictionary, b: MeshBuilder, material: Material, shadow: bool = true) -> void:
	result["parts"].append({"mesh": b.commit(), "material": material, "shadow": shadow})


static func _cyl_shape(result: Dictionary, radius: float, height: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	result["shape"] = s
	result["shape_offset"] = Vector3(0, height * 0.5, 0)


static func _box_shape(result: Dictionary, size: Vector3, offset: Vector3 = Vector3.INF) -> void:
	var s := BoxShape3D.new()
	s.size = size
	result["shape"] = s
	result["shape_offset"] = offset if offset != Vector3.INF else Vector3(0, size.y * 0.5, 0)


# --- Nature ---------------------------------------------------------------------

static func _pine(r: Dictionary, s: int, variant: int) -> void:
	var trunk := MeshBuilder.new(s)
	var leaves := MeshBuilder.new(s + 1)
	leaves.color_jitter = 0.0
	trunk.layer = MeshBuilder.BARK
	var rng := trunk.rng
	var h_scale := rng.randf_range(0.9, 1.15)
	var top := 4.7 * h_scale
	trunk.cylinder(Vector3.ZERO, 0.24, 0.05, top + 0.2, 7, BARK, true, Vector3.ZERO, 0.12)
	# Racines
	for i in 3:
		var a := rng.randf() * TAU
		trunk.limb(Vector3(0, 0.25, 0), Vector3(cos(a) * 0.55, -0.05, sin(a) * 0.55), 0.1, 0.03, 4, BARK_DARK)
	var base_col: Color = PINE[variant % PINE.size()]
	if variant == 3:
		base_col = base_col.lerp(PINE_DYING, 0.45)
	# Verticilles de rameaux (silhouettes d'aiguilles) : longs et tombants en bas, courts et
	# relevés vers la cime ; chaque étage tourne de l'angle d'or.
	var whorls := 9 + (variant % 2) * 2
	var ang := rng.randf() * TAU
	for i in whorls:
		var t := float(i) / float(whorls - 1)
		var y := lerpf(1.05, top - 0.4, t)
		var length := lerpf(2.1, 0.5, pow(t, 0.85)) * rng.randf_range(0.88, 1.08)
		var n := 6 if t < 0.55 else 5
		for k in n:
			var a := ang + TAU * float(k) / float(n) + rng.randf_range(-0.25, 0.25)
			var dir := Vector3(cos(a), 0, sin(a))
			var roll := rng.randf_range(-0.45, 0.45)
			var side := Vector3(-dir.z, 0, dir.x) * cos(roll) + Vector3.UP * sin(roll)
			var slope := lerpf(-0.2, 0.3, t) + rng.randf_range(-0.08, 0.08)
			var p0 := Vector3(0, y, 0) + dir * 0.05
			var p1 := p0 + (dir + Vector3(0, slope, 0)) * length * 0.5
			var p2 := p1 + (dir + Vector3(0, slope - 0.45, 0)) * length * 0.5
			var col := base_col.lightened(t * 0.08 + rng.randf_range(-0.04, 0.04))
			_branch(leaves, [p0, p1, p2], side, length * 0.95, ATLAS_PINE, [col.darkened(0.45 - 0.2 * t), col, col.lightened(0.1)])
		ang += 2.4
	# Cime : trois rameaux dressés.
	for k in 3:
		var a := ang + TAU * float(k) / 3.0
		var col := base_col.lightened(0.1)
		_branch(leaves, [Vector3(0, top - 0.6, 0), Vector3(0, top, 0), Vector3(0, top + 0.65, 0)], Vector3(cos(a), 0, sin(a)), 0.75, ATLAS_PINE, [col.darkened(0.3), col, col.lightened(0.08)])
	_add(r, trunk, Materials.prop(true))
	_add(r, leaves, Materials.foliage(true, 1.0))
	_cyl_shape(r, 0.32, 3.0)
	r["height"] = top + 0.8


## Rameau de feuillage : plan découpé le long de la ligne brisée `pts` (du tronc vers la
## pointe), de largeur w, orienté par `side`. La texture est répartie sur les segments ;
## couleurs aux points (base sombre, pointe claire), normales tournées vers l'extérieur.
static func _branch(b: MeshBuilder, pts: Array, side: Vector3, w: float, uv: Rect2, cols: Array) -> void:
	var total := 0.0
	for i in pts.size() - 1:
		total += ((pts[i + 1] as Vector3) - (pts[i] as Vector3)).length()
	var u := 0.0
	var hw := side.normalized() * w * 0.5
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var c: Vector3 = pts[i + 1]
		var seg := (c - a).length() / maxf(total, 0.001)
		var r := Rect2(uv.position + Vector2(uv.size.x * u, 0), Vector2(uv.size.x * seg, uv.size.y))
		var ca: Color = cols[mini(i, cols.size() - 1)]
		var cc: Color = cols[mini(i + 1, cols.size() - 1)]
		var na := _outward(a)
		var nc := _outward(c)
		b.card(a - hw, c - hw, c + hw, a + hw, r, [ca, cc, cc, ca], [na, nc, nc, na])
		u += seg


## Normale « en boule » d'un arbre : vers l'extérieur du tronc et vers le ciel.
static func _outward(p: Vector3) -> Vector3:
	var h := Vector3(p.x, 0, p.z)
	return (h.normalized() * minf(h.length() / 0.8, 1.0) * 0.75 + Vector3(0, 0.65, 0)).normalized()


## Bouquet de feuilles : trois plans croisés au hasard autour de `center`, normales
## depuis `crown` (centre du houppier).
static func _leaf_cluster(b: MeshBuilder, center: Vector3, size: float, col: Color, crown: Vector3, uv: Rect2 = ATLAS_LEAVES) -> void:
	var basis := Basis.from_euler(Vector3(b.rng.randf() * TAU, b.rng.randf() * TAU, b.rng.randf() * TAU))
	var hs := size * 0.5
	for k in 3:
		var ax: Vector3 = basis[k]
		var ay: Vector3 = basis[(k + 1) % 3]
		var pts := [center - ax * hs - ay * hs, center + ax * hs - ay * hs, center + ax * hs + ay * hs, center - ax * hs + ay * hs]
		var normals := []
		var cols := []
		for p in pts:
			var d: Vector3 = (p as Vector3) - crown
			normals.append((d.normalized() + Vector3(0, 0.35, 0)).normalized())
			cols.append(col.darkened(clampf(0.25 - d.y * 0.4, 0.0, 0.35)))
		b.card(pts[0], pts[1], pts[2], pts[3], uv, cols, normals)


static func _birch(r: Dictionary, s: int) -> void:
	var trunk := MeshBuilder.new(s)
	var leaves := MeshBuilder.new(s + 1)
	leaves.color_jitter = 0.0
	# Écorce de bouleau claire : grain fin du crépi plutôt que l'écorce brune.
	trunk.layer = MeshBuilder.CONCRETE
	var rng := trunk.rng
	var h := rng.randf_range(4.2, 5.2)
	trunk.cylinder(Vector3.ZERO, 0.17, 0.08, h, 6, BIRCH_BARK, true, Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06)))
	for i in 7:
		var y := rng.randf_range(0.3, h * 0.8)
		var a := rng.randf() * TAU
		trunk.layer = MeshBuilder.PLAIN
		trunk.box(Vector3(cos(a) * 0.13, y, sin(a) * 0.13), Vector3(0.09, 0.04, 0.09), Color("2a2622"), Vector3(0, a, 0))
		trunk.layer = MeshBuilder.CONCRETE
	for i in 4:
		var a := rng.randf() * TAU
		trunk.limb(Vector3(0, h * 0.5 + i * 0.35, 0), Vector3(cos(a) * 1.0, h * 0.72 + i * 0.3, sin(a) * 1.0), 0.05, 0.02, 4, BIRCH_BARK.darkened(0.1))
	# Houppier ovoïde et aéré : bouquets de feuilles étagés, plus larges vers le milieu.
	var crown := Vector3(0, h * 0.82, 0)
	for i in 18:
		var t := rng.randf()
		var y := lerpf(h * 0.52, h * 1.08, t)
		var rad := sin(lerpf(0.35, PI - 0.15, t)) * 1.05 * rng.randf_range(0.25, 1.0)
		var a := rng.randf() * TAU
		var off := Vector3(cos(a) * rad, y, sin(a) * rad)
		var c: Color = BIRCH_LEAVES[rng.randi() % BIRCH_LEAVES.size()]
		_leaf_cluster(leaves, off, rng.randf_range(0.85, 1.15), c, crown)
	_add(r, leaves, Materials.foliage(true, 1.2))
	_cyl_shape(r, 0.25, 3.0)
	r["height"] = h + 1.0


static func _dead_tree(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	var rng := b.rng
	var h := rng.randf_range(3.4, 4.6)
	var lean := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
	var top := Vector3(0, h, 0) + lean
	b.limb(Vector3.ZERO, top, 0.24, 0.06, 6, DEAD_WOOD)
	for i in rng.randi_range(4, 6):
		var start := Vector3.ZERO.lerp(top, rng.randf_range(0.35, 0.9))
		var a := rng.randf() * TAU
		var length := rng.randf_range(0.8, 1.6)
		var end := start + Vector3(cos(a) * length, rng.randf_range(0.4, 1.1), sin(a) * length)
		b.limb(start, end, 0.07, 0.015, 4, DEAD_WOOD.lightened(0.05))
		if rng.randf() < 0.6:
			var a2 := a + rng.randf_range(-1.0, 1.0)
			b.limb(end.lerp(start, 0.3), end + Vector3(cos(a2) * 0.5, 0.5, sin(a2) * 0.5), 0.03, 0.01, 3, DEAD_WOOD)
	_add(r, b, Materials.prop(true, 0.3))
	_cyl_shape(r, 0.28, 3.0)
	r["height"] = h


static func _stump(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	b.cylinder(Vector3.ZERO, 0.26, 0.22, 0.38, 7, BARK)
	b.layer = MeshBuilder.PLAIN
	b.cylinder(Vector3(0, 0.37, 0), 0.2, 0.2, 0.02, 7, Color("a08a62"))
	b.layer = MeshBuilder.BARK
	b.limb(Vector3(0.1, 0.2, 0), Vector3(0.45, -0.05, 0.1), 0.08, 0.03, 4, BARK_DARK)
	_add(r, b, Materials.prop())
	_cyl_shape(r, 0.25, 0.4)
	r["height"] = 0.4


static func _rock(r: Dictionary, s: int, ore: bool) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.03
	var rng := b.rng
	var base: Color = ROCK[rng.randi() % ROCK.size()]
	var size := Vector3(rng.randf_range(0.9, 1.2), rng.randf_range(0.6, 0.85), rng.randf_range(0.8, 1.1))
	b.layer = MeshBuilder.ROCK
	# Bloc taillé (cassures planes) avec mousse sur les faces tournées vers le ciel, et deux
	# éclats posés contre lui.
	var top := MeshBuilder.MOSS if not ore else -1
	b.rock(Vector3(0, size.y * 0.3, 0), size, base, 8, -0.35, top, MOSS)
	b.rock(Vector3(size.x * 0.75, 0.1, size.z * 0.3), size * 0.42, base.darkened(0.05), 5, -0.3, -1, Color.WHITE, 1)
	b.rock(Vector3(-size.x * 0.55, 0.12, -size.z * 0.55), size * 0.48, base.lightened(0.03), 5, -0.3, top, MOSS, 1)
	_add(r, b, Materials.prop())
	if ore:
		var o := MeshBuilder.new(s + 7)
		o.layer = MeshBuilder.ROCK
		for i in 9:
			var a := rng.randf() * TAU
			var y := rng.randf_range(0.15, size.y * 0.75)
			var rad := size.x * 0.8 * (1.0 - y / (size.y * 1.4))
			o.rock(Vector3(cos(a) * rad, y, sin(a) * rad * 0.9), Vector3.ONE * rng.randf_range(0.12, 0.2), RUST_LIGHT if i % 3 else Color("8c8f96"), 3, -1.0, -1, Color.WHITE, 1)
		_add(r, o, Materials.prop(false, 0.0, 0.45, 0.55))
	_cyl_shape(r, size.x * 0.95, size.y * 1.2)
	r["height"] = size.y * 1.3


static func _rubble(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.ROCK
	for i in 5:
		var sz := Vector3(1.0, 0.7, 0.9) * b.rng.randf_range(0.14, 0.27)
		b.rock(Vector3(b.rng.randf_range(-0.5, 0.5), sz.y * 0.3, b.rng.randf_range(-0.5, 0.5)), sz, ROCK[i % 3], 4, -0.3, -1, Color.WHITE, 1)
	_add(r, b, Materials.prop())
	r["height"] = 0.3


static func _berry_bush(r: Dictionary, s: int, with_berries: bool) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.0
	var rng := b.rng
	var green := Color("34472b")
	var crown := Vector3(0, 0.4, 0)
	for i in 8:
		var p := Vector3(rng.randf_range(-0.38, 0.38), 0.42 + rng.randf_range(-0.12, 0.18), rng.randf_range(-0.38, 0.38))
		_leaf_cluster(b, p, rng.randf_range(0.7, 0.9), green.lightened(rng.randf_range(0, 0.1)), crown)
	_add(r, b, Materials.foliage(false, 0.5))
	if with_berries:
		var berries := MeshBuilder.new(s + 3)
		for i in 16:
			var a := rng.randf() * TAU
			var y := rng.randf_range(0.3, 0.85)
			var rad := 0.5 * (1.0 - absf(y - 0.5) * 0.9)
			berries.box(Vector3(cos(a) * rad, y, sin(a) * rad), Vector3.ONE * 0.07, Color("7d1a28") if i % 4 else Color("3a1d4a"))
		_add(r, berries, Materials.prop(false, 0.5, 0.4))
	r["height"] = 1.0


static func _fiber_plant(r: Dictionary, s: int, full: bool) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.0
	var rng := b.rng
	# Touffe d'herbes hautes : trois plans croisés.
	var h := rng.randf_range(0.9, 1.1) * (1.0 if full else 0.45)
	var w := h * 0.95
	var col := Color("5a6a3a") if full else Color("4e5a34")
	var a0 := rng.randf() * TAU
	for k in 3:
		var a := a0 + PI * float(k) / 3.0
		var d := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var nrm := Vector3(-d.z, 0.0, d.x).normalized() * 0.3 + Vector3.UP
		b.card(Vector3(0, h, 0) - d, Vector3(0, h, 0) + d, d, -d, ATLAS_GRASS, [col.lightened(0.1), col.lightened(0.1), col.darkened(0.25), col.darkened(0.25)], [nrm, nrm, nrm, nrm])
	_add(r, b, Materials.foliage(false, 1.5), false)
	r["height"] = 1.0


static func _mushrooms(r: Dictionary, s: int, full: bool) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	for i in (5 if full else 1):
		var p := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var h := rng.randf_range(0.1, 0.22)
		b.cylinder(p, 0.03, 0.025, h, 5, Color("c9bda0"))
		b.cylinder(p + Vector3(0, h, 0), rng.randf_range(0.08, 0.13), 0.0, 0.08, 7, Color("8a4a2c") if i % 2 else Color("9a6a3a"))
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.3


static func _pebbles(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.ROCK
	for i in 6:
		var sz := Vector3(0.12, 0.08, 0.1) * b.rng.randf_range(0.8, 1.6)
		b.rock(Vector3(b.rng.randf_range(-0.35, 0.35), sz.y * 0.2, b.rng.randf_range(-0.35, 0.35)), sz, ROCK[i % 3].lightened(0.05), 3, -0.3, -1, Color.WHITE, 1)
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.2


static func _branches(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	for i in 4:
		var a := b.rng.randf() * TAU
		var c := Vector3(b.rng.randf_range(-0.2, 0.2), 0.05, b.rng.randf_range(-0.2, 0.2))
		var d := Vector3(cos(a), 0.0, sin(a)) * b.rng.randf_range(0.4, 0.7)
		b.limb(c - d, c + d + Vector3(0, 0.05, 0), 0.04, 0.025, 4, DEAD_WOOD.lightened(0.05 * i))
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.2


static func _scrap_pile(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.RUST
	var rng := b.rng
	for i in 9:
		var col := RUST if i % 3 else METAL
		b.box(Vector3(rng.randf_range(-0.5, 0.5), 0.1 + i * 0.05, rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(0.3, 0.8), 0.04, rng.randf_range(0.2, 0.6)), col.lightened(rng.randf_range(-0.05, 0.1)), Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
	b.cylinder(Vector3(0.5, 0.0, -0.3), 0.22, 0.22, 0.6, 8, Color("5a3020"), true, Vector3(0, 0, 1.3))
	b.layer = MeshBuilder.PLAIN
	b.cylinder(Vector3(-0.4, 0.05, 0.4), 0.32, 0.32, 0.18, 8, Color("1e1e1e"), true, Vector3(0.4, 0, 0.2))
	_add(r, b, Materials.prop(false, 0.0, 0.7, 0.3))
	_cyl_shape(r, 0.7, 0.6)
	r["height"] = 0.8


static func _electronics_pile(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	for i in 4:
		var p := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
		var sz := Vector3(rng.randf_range(0.35, 0.6), rng.randf_range(0.3, 0.5), rng.randf_range(0.3, 0.45))
		var rot := Vector3(0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		b.layer = MeshBuilder.PAINTED
		b.box(p + Vector3(0, sz.y * 0.5 + i * 0.08, 0), sz, Color("4a4a46") if i % 2 else Color("c8c2b0").darkened(0.35), rot)
		b.layer = MeshBuilder.PLAIN
		b.box(p + Vector3(0, sz.y * 0.5 + i * 0.08, 0) + Basis.from_euler(rot) * Vector3(0, 0, -sz.z * 0.51), Vector3(sz.x * 0.75, sz.y * 0.6, 0.02), Color("15191a"), rot)
	for i in 3:
		b.limb(Vector3(rng.randf_range(-0.5, 0.5), 0.02, rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(-0.6, 0.6), 0.05, rng.randf_range(-0.6, 0.6)), 0.015, 0.015, 3, Color("1a1a1a") if i else Color("7a3020"))
	_add(r, b, Materials.prop(false, 0.0, 0.6, 0.2))
	_cyl_shape(r, 0.6, 0.6)
	r["height"] = 0.8


# --- Conteneurs ---------------------------------------------------------------

static func _crate(r: Dictionary, s: int, opened: bool) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	var size := Vector3(1.0, 0.7, 0.7)
	b.box(Vector3(0, size.y * 0.5, 0), size * Vector3(0.96, 0.96, 0.96), PLANK)
	for y in [0.12, 0.58]:
		b.box(Vector3(0, y, 0), Vector3(size.x * 1.0, 0.07, size.z * 1.0), PLANK_DARK)
	for x in [-0.44, 0.44]:
		b.box(Vector3(x, size.y * 0.5, 0), Vector3(0.07, size.y, size.z * 1.01), PLANK_DARK)
	if opened:
		b.box(Vector3(0, 0.66, 0), Vector3(size.x * 0.9, 0.02, size.z * 0.9), Color("1c1712"))
		b.box(Vector3(0.1, 0.75, 0.5), Vector3(size.x, 0.05, 0.55), PLANK.darkened(0.1), Vector3(0.9, 0.15, 0))
	else:
		b.box(Vector3(0, 0.72, 0), Vector3(size.x * 1.02, 0.05, size.z * 1.02), PLANK.lightened(0.05))
	_add(r, b, Materials.prop())
	_box_shape(r, size)
	r["height"] = 0.9


static func _metal_box(r: Dictionary, s: int, col: Color, size: Vector3, opened: bool) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0, size.y * 0.45, 0), Vector3(size.x, size.y * 0.9, size.z), col)
	b.box(Vector3(0, size.y * (0.92 if not opened else 0.9), 0 if not opened else size.z * 0.45), Vector3(size.x * 1.03, 0.08, size.z * 1.03), col.lightened(0.06), Vector3(0.0 if not opened else 1.1, 0, 0))
	b.box(Vector3(0, size.y * 0.5, -size.z * 0.51), Vector3(size.x * 0.4, size.y * 0.25, 0.01), col.lightened(0.25))
	for x in [-1, 1]:
		b.box(Vector3(x * size.x * 0.52, size.y * 0.6, 0), Vector3(0.05, 0.08, 0.25), METAL_DARK)
	if opened:
		b.box(Vector3(0, size.y * 0.86, 0), Vector3(size.x * 0.92, 0.02, size.z * 0.9), Color("141412"))
	_add(r, b, Materials.prop(false, 0.0, 0.6, 0.25))
	_box_shape(r, size)
	r["height"] = size.y + 0.2


static func _tool_chest(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	var red := Color("8a2a22")
	b.box(Vector3(0, 0.5, 0), Vector3(0.9, 1.0, 0.5), red)
	for i in 4:
		b.box(Vector3(0, 0.18 + i * 0.22, -0.255), Vector3(0.8, 0.16, 0.02), red.lightened(0.06))
		b.box(Vector3(0, 0.22 + i * 0.22, -0.27), Vector3(0.3, 0.03, 0.03), METAL)
	b.box(Vector3(0, 1.02, 0), Vector3(0.92, 0.05, 0.52), METAL_DARK)
	_add(r, b, Materials.prop(false, 0.0, 0.55, 0.3))
	_box_shape(r, Vector3(0.9, 1.0, 0.5))
	r["height"] = 1.2


static func _cabinet(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	var wood := Color("5a4232")
	b.box(Vector3(0, 0.9, 0), Vector3(1.0, 1.8, 0.5), wood)
	b.box(Vector3(-0.245, 1.25, -0.255), Vector3(0.46, 0.95, 0.02), wood.lightened(0.07))
	b.box(Vector3(0.245, 1.25, -0.255), Vector3(0.46, 0.95, 0.02), wood.lightened(0.04))
	for i in 2:
		b.box(Vector3(0, 0.25 + i * 0.32, -0.255), Vector3(0.92, 0.26, 0.02), wood.lightened(0.05))
		b.box(Vector3(0, 0.3 + i * 0.32, -0.27), Vector3(0.18, 0.03, 0.03), METAL)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(1.0, 1.8, 0.5))
	r["height"] = 2.0


static func _fridge(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	var white := Color("a9a69a")
	b.box(Vector3(0, 0.9, 0), Vector3(0.8, 1.8, 0.7), white)
	b.box(Vector3(0, 1.45, -0.355), Vector3(0.76, 0.6, 0.02), white.lightened(0.05))
	b.box(Vector3(0, 0.6, -0.355), Vector3(0.76, 1.05, 0.02), white.lightened(0.03))
	b.box(Vector3(0.3, 1.2, -0.38), Vector3(0.04, 0.3, 0.04), METAL_DARK)
	b.layer = MeshBuilder.RUST
	b.box(Vector3(0.1, 0.4, -0.37), Vector3(0.3, 0.2, 0.01), RUST)
	_add(r, b, Materials.prop(false, 0.0, 0.5, 0.1))
	_box_shape(r, Vector3(0.8, 1.8, 0.7))
	r["height"] = 2.0


static func _medical(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	var white := Color("b8b6ac")
	b.box(Vector3(0, 0.7, 0), Vector3(0.8, 1.4, 0.45), white)
	b.box(Vector3(0, 1.0, -0.235), Vector3(0.22, 0.07, 0.01), Color("a8241e"))
	b.box(Vector3(0, 1.0, -0.235), Vector3(0.07, 0.22, 0.01), Color("a8241e"))
	b.box(Vector3(0, 0.35, -0.235), Vector3(0.7, 0.02, 0.01), white.darkened(0.2))
	_add(r, b, Materials.prop(false, 0.0, 0.5))
	_box_shape(r, Vector3(0.8, 1.4, 0.45))
	r["height"] = 1.6


static func _locker(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	var col := Color("4d5a60")
	for i in 2:
		var x := -0.3 + i * 0.6
		b.box(Vector3(x, 0.95, 0), Vector3(0.58, 1.9, 0.5), col.lightened(i * 0.04))
		for v in 4:
			b.box(Vector3(x, 1.55 + v * 0.06, -0.255), Vector3(0.3, 0.02, 0.01), col.darkened(0.3))
		b.box(Vector3(x + 0.2, 1.0, -0.27), Vector3(0.03, 0.15, 0.03), METAL)
	_add(r, b, Materials.prop(false, 0.0, 0.5, 0.35))
	_box_shape(r, Vector3(1.2, 1.9, 0.5))
	r["height"] = 2.1


static func _car(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.02
	var paints := [Color("4a5560"), Color("6a2e26"), Color("6a6656"), Color("3a4a3a")]
	var paint: Color = (paints[variant % paints.size()] as Color).lerp(RUST, 0.18)
	_car_body(b, paint, Color("1d2529"), false, variant)
	_add(r, b, Materials.prop(false, 0.0, 0.6, 0.25))
	_box_shape(r, Vector3(1.8, 1.4, 4.2))
	r["height"] = 1.6


## Berline des années 90 (avant vers -Z) : caisse à profil taillé (capot, malle), habitacle
## vitré avec montants, roues dépassant des flancs, pare-chocs, phares, feux, rétroviseurs,
## joints de portières et plaques de rouille. `burnt` : carcasse brûlée sur jantes.
static func _car_body(b: MeshBuilder, paint: Color, glass: Color, burnt: bool, variant: int) -> void:
	var rng := b.rng
	var lift := -0.12 if burnt else 0.0
	var up := Vector3(0, lift, 0)
	# Caisse : profil latéral (z, y) extrudé sur la largeur.
	var body := PackedVector2Array([Vector2(-2.12, 0.36), Vector2(-2.15, 0.62), Vector2(-2.05, 0.76), Vector2(-0.8, 0.9),
		Vector2(1.55, 0.95), Vector2(2.08, 0.92), Vector2(2.13, 0.7), Vector2(2.1, 0.36)])
	b.layer = MeshBuilder.RUST if burnt else MeshBuilder.PAINTED
	_extrude(b, body, 0.86, 0.84, paint, up)
	# Habitacle : vitres (ou intérieur noirci), puis montants et toit peints par-dessus.
	b.layer = MeshBuilder.PLAIN
	var cabin := PackedVector2Array([Vector2(-0.78, 0.9), Vector2(-0.12, 1.4), Vector2(1.0, 1.42), Vector2(1.55, 0.95)])
	_extrude(b, cabin, 0.82, 0.68, glass, up)
	b.layer = MeshBuilder.RUST if burnt else MeshBuilder.PAINTED
	b.box(Vector3(0, 1.43, 0.44) + up, Vector3(1.38, 0.035, 1.12), paint.lightened(0.03))
	for sx in [-1.0, 1.0]:
		b.limb(Vector3(0.8 * sx, 0.92, -0.77) + up, Vector3(0.68 * sx, 1.42, -0.12) + up, 0.035, 0.03, 4, paint)
		b.limb(Vector3(0.79 * sx, 0.95, 0.42) + up, Vector3(0.69 * sx, 1.42, 0.42) + up, 0.04, 0.035, 4, paint)
		b.limb(Vector3(0.78 * sx, 0.96, 1.42) + up, Vector3(0.68 * sx, 1.42, 0.95) + up, 0.09, 0.07, 4, paint)
		# Rétroviseur, joints de portières.
		b.box(Vector3(0.93 * sx, 1.0, -0.66) + up, Vector3(0.12, 0.08, 0.14), paint.darkened(0.15))
		b.layer = MeshBuilder.PLAIN
		for z in [-0.78, 0.42, 1.5]:
			b.box(Vector3(0.862 * sx, 0.66, z) + up, Vector3(0.008, 0.5, 0.02), Color("1a1a1a"))
		b.box(Vector3(0.862 * sx, 0.82, 0.1) + up, Vector3(0.008, 0.03, 0.12), Color("2a2a2a"))
		b.layer = MeshBuilder.RUST if burnt else MeshBuilder.PAINTED
	# Pare-chocs, calandre, phares, feux arrière, plaque.
	b.layer = MeshBuilder.PLAIN
	var trim := Color("1e1e1e") if burnt else Color("2c2c2a")
	b.box(Vector3(0, 0.44, -2.17) + up, Vector3(1.76, 0.17, 0.12), trim)
	b.box(Vector3(0, 0.44, 2.16) + up, Vector3(1.76, 0.17, 0.12), trim)
	b.box(Vector3(0, 0.64, -2.15) + up, Vector3(0.62, 0.13, 0.04), Color("141414"))
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.6 * sx, 0.66, -2.13) + up, Vector3(0.36, 0.13, 0.05), Color("2a2622") if burnt else Color("b9b6a4"))
		b.box(Vector3(0.62 * sx, 0.76, 2.12) + up, Vector3(0.34, 0.12, 0.05), Color("2a1a16") if burnt else Color("7a1c16"))
	b.box(Vector3(0, 0.62, 2.13) + up, Vector3(0.38, 0.12, 0.03), Color("3a3834") if burnt else Color("c8c4b4"))
	# Roues : pneu et jante (jantes seules sur la carcasse) ; un pneu à plat.
	var flat := variant % 4
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0
		var z := -1.32 if i < 2 else 1.36
		var rad := 0.33
		if burnt:
			rad = 0.2
		elif i == flat and variant % 2 == 1:
			rad = 0.27
		var c := Vector3(0.7 * sx, rad, z)
		if not burnt:
			b.cylinder(c, rad, rad, 0.22, 10, Color("181818"), true, Vector3(0, 0, -PI / 2 * sx))
		b.layer = MeshBuilder.RUST if burnt else MeshBuilder.PLAIN
		b.cylinder(c + Vector3(0.2 * sx, 0, 0), 0.18 if not burnt else 0.2, 0.17, 0.03, 8, METAL_DARK if burnt else Color("8a8c88"), true, Vector3(0, 0, -PI / 2 * sx))
		b.layer = MeshBuilder.PLAIN
	# Rouille : plaques plates sur les flancs et le toit.
	b.layer = MeshBuilder.RUST
	for i in (8 if burnt else 4):
		var sx := -1.0 if rng.randf() < 0.5 else 1.0
		var z := rng.randf_range(-1.8, 1.8)
		b.box(Vector3(0.864 * sx, rng.randf_range(0.45, 0.82), z) + up, Vector3(0.008, rng.randf_range(0.1, 0.25), rng.randf_range(0.2, 0.5)), RUST.lightened(rng.randf_range(-0.1, 0.08)))
	for i in (3 if burnt else 1):
		b.box(Vector3(rng.randf_range(-0.45, 0.45), 1.45, rng.randf_range(0.1, 0.8)) + up, Vector3(rng.randf_range(0.2, 0.45), 0.008, rng.randf_range(0.2, 0.4)), RUST)
	b.layer = MeshBuilder.PLAIN


## Profil (z, y) convexe, extrudé de part et d'autre de x = 0 : demi-largeur w_bottom au
## point le plus bas, w_top au plus haut (pans inclinés). Faces orientées vers l'extérieur.
static func _extrude(b: MeshBuilder, prof: PackedVector2Array, w_bottom: float, w_top: float, col: Color, offset: Vector3 = Vector3.ZERO) -> void:
	var y0 := INF
	var y1 := -INF
	var centroid := Vector2.ZERO
	for p in prof:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
		centroid += p
	centroid /= float(prof.size())
	var L: Array[Vector3] = []
	var R: Array[Vector3] = []
	for p in prof:
		var w := lerpf(w_bottom, w_top, (p.y - y0) / maxf(y1 - y0, 0.001))
		L.append(Vector3(-w, p.y, p.x) + offset)
		R.append(Vector3(w, p.y, p.x) + offset)
	var c3 := Vector3(0, centroid.y, centroid.x) + offset
	var n := prof.size()
	for i in range(1, n - 1):
		_tri_out(b, R[0], R[i], R[i + 1], col.darkened(0.03), Vector3.RIGHT)
		_tri_out(b, L[0], L[i], L[i + 1], col.darkened(0.03), Vector3.LEFT)
	for i in n:
		var j := (i + 1) % n
		var mid := (L[i] + R[j]) * 0.5
		var out := mid - c3
		out.x = 0.0
		var shade := col.lightened(0.04) if out.normalized().y > 0.7 else col.darkened(0.06 if out.y < 0.0 else 0.0)
		_tri_out(b, L[i], L[j], R[j], shade, out)
		_tri_out(b, L[i], R[j], R[i], shade, out)


## Triangle tourné vers `out` (sens des sommets corrigé au besoin).
static func _tri_out(b: MeshBuilder, p: Vector3, q: Vector3, w: Vector3, col: Color, out: Vector3) -> void:
	if (q - p).cross(w - p).dot(out) < 0.0:
		b.tri(p, w, q, col, false)
	else:
		b.tri(p, q, w, col, false)
static func _bag(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.FABRIC
	b.blob(Vector3(0, 0.2, 0), Vector3(0.38, 0.25, 0.3), Color("4a4232"), 1, 0.12, -0.6)
	b.box(Vector3(0, 0.42, 0), Vector3(0.12, 0.1, 0.12), Color("2a2520"))
	b.limb(Vector3(-0.2, 0.3, -0.25), Vector3(0.2, 0.3, -0.25), 0.03, 0.03, 4, Color("2a2520"))
	_add(r, b, Materials.prop())
	r["height"] = 0.5


# --- Mobilier du joueur ---------------------------------------------------------

static func _campfire(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.ROCK
	for i in 9:
		var a := TAU * i / 9.0
		b.rock(Vector3(cos(a) * 0.55, 0.04, sin(a) * 0.55), Vector3(0.17, 0.12, 0.15), ROCK[i % 3], 4, -0.3, -1, Color.WHITE, 1)
	b.layer = MeshBuilder.BARK
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		b.limb(Vector3(cos(a) * 0.45, 0.05, sin(a) * 0.45), Vector3(0, 0.38, 0), 0.06, 0.04, 5, Color("3a2a1e"))
	_add(r, b, Materials.prop())
	var e := MeshBuilder.new(s + 1)
	e.blob(Vector3(0, 0.06, 0), Vector3(0.3, 0.08, 0.3), Color("ff7a24"), 1, 0.3)
	_add(r, e, Materials.emissive(Color("ff6a1a"), 2.5), false)
	_cyl_shape(r, 0.6, 0.4)
	r["height"] = 0.6


static func _workbench(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 0.88, 0), Vector3(2.0, 0.1, 1.0), PLANK)
	for x in [-0.9, 0.9]:
		for z in [-0.4, 0.4]:
			b.box(Vector3(x, 0.42, z), Vector3(0.1, 0.84, 0.1), PLANK_DARK)
	b.box(Vector3(0, 0.25, 0), Vector3(1.8, 0.05, 0.8), PLANK_DARK)
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0.7, 1.0, -0.3), Vector3(0.25, 0.15, 0.2), METAL)
	b.box(Vector3(-0.4, 0.95, 0.1), Vector3(0.5, 0.04, 0.08), METAL_DARK, Vector3(0, 0.4, 0))
	b.box(Vector3(-0.2, 0.96, 0.25), Vector3(0.08, 0.06, 0.35), Color("6a3a22"), Vector3(0, -0.3, 0))
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 1.4, 0.45), Vector3(1.9, 0.9, 0.05), PLANK.darkened(0.15))
	b.layer = MeshBuilder.PAINTED
	for i in 3:
		b.box(Vector3(-0.6 + i * 0.5, 1.5, 0.41), Vector3(0.06, 0.35, 0.04), METAL)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(2.0, 1.0, 1.0))
	r["height"] = 1.4


static func _chest(r: Dictionary, s: int, large: bool) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	var size := Vector3(1.6, 0.8, 1.0) if large else Vector3(1.2, 0.65, 0.8)
	b.box(Vector3(0, size.y * 0.45, 0), Vector3(size.x, size.y * 0.9, size.z), PLANK.darkened(0.05))
	b.tapered_box(Vector3(0, size.y * 0.9, 0), Vector2(size.x * 1.02, size.z * 1.02), Vector2(size.x, size.z * 0.6), size.y * 0.25, PLANK)
	b.layer = MeshBuilder.PAINTED if large else MeshBuilder.WOOD
	for x in [-0.35, 0.35]:
		b.box(Vector3(x * size.x, size.y * 0.6, 0), Vector3(0.08, size.y * 1.05, size.z * 1.03), METAL_DARK if large else PLANK_DARK)
	b.box(Vector3(0, size.y * 0.8, -size.z * 0.52), Vector3(0.14, 0.16, 0.04), METAL)
	_add(r, b, Materials.prop(false, 0.0, 0.8, 0.1))
	_box_shape(r, size)
	r["height"] = size.y + 0.3


static func _furnace(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.CONCRETE
	b.tapered_box(Vector3.ZERO, Vector2(1.4, 1.4), Vector2(1.0, 1.0), 1.3, Color("5f5a52"))
	b.layer = MeshBuilder.ROCK
	for i in 10:
		b.box(Vector3(b.rng.randf_range(-0.55, 0.55), b.rng.randf_range(0.1, 1.1), -0.62 + b.rng.randf_range(-0.05, 0.05)), Vector3(0.25, 0.12, 0.1), ROCK[i % 3].darkened(0.1))
	b.layer = MeshBuilder.RUST
	b.cylinder(Vector3(0, 1.3, 0.1), 0.22, 0.18, 1.0, 6, Color("4a4540"))
	b.layer = MeshBuilder.PLAIN
	b.box(Vector3(0, 0.45, -0.66), Vector3(0.6, 0.45, 0.1), Color("141210"))
	_add(r, b, Materials.prop())
	var e := MeshBuilder.new(s + 2)
	e.box(Vector3(0, 0.36, -0.6), Vector3(0.48, 0.22, 0.05), Color("ff7a24"))
	_add(r, e, Materials.emissive(Color("ff5a10"), 3.0), false)
	_box_shape(r, Vector3(1.3, 1.3, 1.3))
	r["height"] = 2.2


static func _bed(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 0.12, 0), Vector3(1.0, 0.24, 2.0), PLANK_DARK)
	b.layer = MeshBuilder.FABRIC
	b.box(Vector3(0, 0.3, 0.05), Vector3(0.9, 0.14, 1.85), Color("6b6450"))
	b.box(Vector3(0, 0.39, 0.3), Vector3(0.92, 0.06, 1.2), Color("4a5a4a"))
	b.box(Vector3(0, 0.4, -0.7), Vector3(0.55, 0.1, 0.3), Color("a49d88"))
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(1.0, 0.45, 2.0))
	r["height"] = 0.6


static func _rain_collector(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.PAINTED
	b.cylinder(Vector3.ZERO, 0.42, 0.42, 0.9, 10, Color("3c5a6a"))
	for y in [0.15, 0.75]:
		b.cylinder(Vector3(0, y, 0), 0.44, 0.44, 0.05, 10, METAL_DARK)
	b.layer = MeshBuilder.WOOD
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4
		b.limb(Vector3(cos(a) * 0.6, 0, sin(a) * 0.6), Vector3(cos(a) * 0.6, 1.5, sin(a) * 0.6), 0.04, 0.04, 4, PLANK_DARK)
	b.cylinder(Vector3(0, 1.0, 0), 0.08, 0.85, 0.5, 8, Color("2e4a5a"), false)
	_add(r, b, Materials.prop())
	_cyl_shape(r, 0.6, 1.5)
	r["height"] = 1.6


const TIER_COLORS := [Color("6b5039"), Color("6e6a62"), Color("5a6064")]


## Matériau de surface par palier de construction : bois, pierre, métal.
const TIER_LAYERS := [MeshBuilder.WOOD, MeshBuilder.ROCK, MeshBuilder.PAINTED]


static func _floor(r: Dictionary, s: int, tier: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = TIER_LAYERS[clampi(tier, 0, 2)]
	var col: Color = TIER_COLORS[clampi(tier, 0, 2)]
	if tier == 0:
		for i in 5:
			b.box(Vector3(-0.8 + i * 0.4, 0.1, 0), Vector3(0.38, 0.2, 2.0), col.lightened(b.rng.randf_range(-0.05, 0.05)))
	elif tier == 1:
		for x in 3:
			for z in 3:
				b.box(Vector3(-0.66 + x * 0.66, 0.1, -0.66 + z * 0.66), Vector3(0.64, 0.2, 0.64), col.lightened(b.rng.randf_range(-0.06, 0.06)))
	else:
		b.box(Vector3(0, 0.1, 0), Vector3(2.0, 0.2, 2.0), col)
		for i in 4:
			b.box(Vector3(-0.75 + i * 0.5, 0.205, 0), Vector3(0.04, 0.01, 1.95), col.darkened(0.2))
	_add(r, b, Materials.prop(false, 0.0, 0.85 if tier < 2 else 0.5, 0.0 if tier < 2 else 0.4))
	_box_shape(r, Vector3(2.0, 0.2, 2.0))
	r["height"] = 0.2


static func _wall(r: Dictionary, s: int, tier: int) -> void:
	var b := MeshBuilder.new(s)
	var col: Color = TIER_COLORS[clampi(tier, 0, 2)]
	var h := 2.4
	if tier == 0:
		b.layer = MeshBuilder.BARK
		for i in 5:
			b.cylinder(Vector3(-0.8 + i * 0.4, 0, 0), 0.19, 0.17, h + b.rng.randf_range(-0.15, 0.1), 6, col.lightened(b.rng.randf_range(-0.06, 0.06)))
		b.layer = MeshBuilder.WOOD
		b.box(Vector3(0, 1.6, -0.2), Vector3(2.0, 0.12, 0.06), PLANK_DARK)
		b.box(Vector3(0, 0.6, -0.2), Vector3(2.0, 0.12, 0.06), PLANK_DARK)
	elif tier == 1:
		b.layer = MeshBuilder.ROCK
		for row in 6:
			var off := 0.25 if row % 2 else 0.0
			for i in 5:
				var x := -1.0 + off + i * 0.5
				if x > 0.8:
					continue
				b.box(Vector3(x + 0.24, 0.2 + row * 0.4, 0), Vector3(0.48, 0.38, 0.32), col.lightened(b.rng.randf_range(-0.08, 0.06)))
	else:
		b.layer = MeshBuilder.CORRUGATED
		b.box(Vector3(0, h * 0.5, 0), Vector3(2.0, h, 0.22), col)
		for i in 5:
			b.box(Vector3(-0.8 + i * 0.4, h * 0.5, -0.115), Vector3(0.05, h, 0.02), col.darkened(0.15))
		b.layer = MeshBuilder.RUST
		b.box(Vector3(0.3, 1.0, -0.12), Vector3(0.6, 0.4, 0.02), RUST)
	_add(r, b, Materials.prop(true, 0.0, 0.85 if tier < 2 else 0.55, 0.0 if tier < 2 else 0.4))
	_box_shape(r, Vector3(2.0, h, 0.35))
	r["height"] = h


static func _door_frame(r: Dictionary, s: int, tier: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = TIER_LAYERS[clampi(tier, 0, 2)]
	var col: Color = TIER_COLORS[clampi(tier, 0, 2)]
	for x in [-0.85, 0.85]:
		b.box(Vector3(x, 1.2, 0), Vector3(0.3, 2.4, 0.34), col)
	b.box(Vector3(0, 2.25, 0), Vector3(2.0, 0.3, 0.34), col.darkened(0.05))
	_add(r, b, Materials.prop(true))
	r["height"] = 2.4


static func _door_leaf(r: Dictionary, s: int, tier: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = TIER_LAYERS[clampi(tier, 0, 2)]
	var col: Color = TIER_COLORS[clampi(tier, 0, 2)].lightened(0.05)
	# Pivot sur le bord gauche : le battant s'étend vers +X.
	b.box(Vector3(0.7, 1.05, 0), Vector3(1.38, 2.1, 0.1), col)
	b.box(Vector3(0.7, 0.5, -0.06), Vector3(1.3, 0.1, 0.03), col.darkened(0.2))
	b.box(Vector3(0.7, 1.6, -0.06), Vector3(1.3, 0.1, 0.03), col.darkened(0.2))
	b.box(Vector3(1.25, 1.0, -0.08), Vector3(0.06, 0.12, 0.06), METAL_DARK)
	_add(r, b, Materials.prop(true))
	r["height"] = 2.1


# --- Décor ------------------------------------------------------------------------

static func _log_wall(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	var rows := 6 if variant == 0 else 3
	for i in rows:
		var len := 2.0 if variant == 0 or i < 2 else b.rng.randf_range(1.0, 1.8)
		b.limb(Vector3(-1.0, 0.18 + i * 0.36, 0), Vector3(-1.0 + len, 0.18 + i * 0.36, 0), 0.18, 0.17, 6, BARK.lightened(b.rng.randf_range(-0.05, 0.05)))
	_add(r, b, Materials.prop(true))
	_box_shape(r, Vector3(2.0, rows * 0.36, 0.38), Vector3(0, rows * 0.18, 0))
	r["height"] = rows * 0.36


static func _brick_wall(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var plaster := Color("7a7264")
	var brick := Color("6a3e30")
	var h := 2.6
	if variant == 2:
		h = b.rng.randf_range(0.8, 1.6)
	b.layer = MeshBuilder.CONCRETE
	b.box(Vector3(0, h * 0.5, 0), Vector3(2.0, h, 0.3), plaster)
	b.layer = MeshBuilder.BRICK
	for i in 6:
		b.box(Vector3(b.rng.randf_range(-0.8, 0.8), b.rng.randf_range(0.3, h - 0.3), -0.16), Vector3(0.3, 0.12, 0.02), brick.lightened(b.rng.randf_range(-0.05, 0.08)))
	b.layer = MeshBuilder.PLAIN
	if variant == 1:
		b.box(Vector3(0, 1.45, -0.155), Vector3(1.0, 0.85, 0.02), Color("101214"))
		b.box(Vector3(0, 1.45, -0.165), Vector3(0.05, 0.85, 0.02), PLANK_DARK)
	b.layer = MeshBuilder.CONCRETE
	b.box(Vector3(0, h + 0.04, 0), Vector3(2.02, 0.08, 0.34), plaster.darkened(0.15))
	_add(r, b, Materials.prop(true))
	_box_shape(r, Vector3(2.0, h, 0.32))
	r["height"] = h


static func _metal_wall(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var col := Color("4f5a5e") if variant == 0 else Color("5e5a4c")
	var h := 3.2
	b.layer = MeshBuilder.CORRUGATED
	b.box(Vector3(0, h * 0.5, 0), Vector3(2.0, h, 0.18), col)
	for i in 8:
		b.box(Vector3(-0.875 + i * 0.25, h * 0.5, -0.1), Vector3(0.06, h, 0.03), col.darkened(0.15))
	b.layer = MeshBuilder.RUST
	for i in 3:
		b.box(Vector3(b.rng.randf_range(-0.7, 0.7), b.rng.randf_range(0.3, 2.5), -0.12), Vector3(0.4, 0.3, 0.01), RUST.lightened(b.rng.randf_range(0, 0.1)))
	_add(r, b, Materials.prop(true, 0.0, 0.6, 0.35))
	_box_shape(r, Vector3(2.0, h, 0.25))
	r["height"] = h


static func _fence(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	if variant == 0:
		b.layer = MeshBuilder.WOOD
		for x in [-0.95, 0.0, 0.95]:
			b.box(Vector3(x, 0.6, 0), Vector3(0.1, 1.2, 0.1), PLANK_DARK)
		for y in [0.45, 0.95]:
			b.box(Vector3(0, y, 0), Vector3(2.0, 0.1, 0.05), PLANK.lightened(b.rng.randf_range(-0.05, 0.05)), Vector3(0, 0, b.rng.randf_range(-0.05, 0.05)))
		_add(r, b, Materials.prop())
		_box_shape(r, Vector3(2.0, 1.2, 0.2))
	else:
		b.layer = MeshBuilder.PAINTED
		for x in [-1.0, 1.0]:
			b.cylinder(Vector3(x, 0, 0), 0.05, 0.05, 2.4, 6, METAL)
		b.layer = MeshBuilder.PLAIN
		# Grillage en losanges : fils en diagonale, découpés au cadre (on voit au travers).
		var wire := Color("8a8e88")
		for dir in [1.0, -1.0]:
			var x0 := -2.9
			while x0 <= 2.9:
				var t0 := 0.0
				var t1 := 1.9
				if dir > 0.0:
					t0 = maxf(t0, -1.0 - x0)
					t1 = minf(t1, 1.0 - x0)
				else:
					t0 = maxf(t0, x0 - 1.0)
					t1 = minf(t1, x0 + 1.0)
				if t1 - t0 > 0.05:
					b.limb(Vector3(x0 + dir * t0, 0.15 + t0, 0), Vector3(x0 + dir * t1, 0.15 + t1, 0), 0.008, 0.008, 3, wire)
				x0 += 0.28
		for y in [0.15, 1.1, 2.05]:
			b.limb(Vector3(-1.0, y, 0), Vector3(1.0, y, 0), 0.02, 0.02, 4, METAL)
		for i in 3:
			b.limb(Vector3(-1.0, 2.2 + i * 0.12, 0), Vector3(1.0, 2.2 + i * 0.12, 0), 0.015, 0.015, 3, Color("6a6a64"))
		_add(r, b, Materials.prop(true, 0.0, 0.5, 0.4))
		_box_shape(r, Vector3(2.0, 2.4, 0.15))
	r["height"] = 1.4 if variant == 0 else 2.4


static func _barrel(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var col := [Color("2e4a5a"), RUST, Color("6a5a1e")][b.rng.randi() % 3] as Color
	b.layer = MeshBuilder.RUST if col == RUST else MeshBuilder.PAINTED
	b.cylinder(Vector3.ZERO, 0.32, 0.32, 0.95, 10, col)
	for y in [0.2, 0.75]:
		b.cylinder(Vector3(0, y, 0), 0.335, 0.335, 0.05, 10, col.darkened(0.25))
	_add(r, b, Materials.prop(false, 0.0, 0.55, 0.35))
	_cyl_shape(r, 0.34, 0.95)
	r["height"] = 1.0


static func _tire_stack(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	for i in 3:
		b.cylinder(Vector3(b.rng.randf_range(-0.05, 0.05), i * 0.24, b.rng.randf_range(-0.05, 0.05)), 0.4, 0.4, 0.23, 10, Color("1c1c1c"))
	_add(r, b, Materials.prop())
	_cyl_shape(r, 0.42, 0.72)
	r["height"] = 0.8


static func _pole(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	b.cylinder(Vector3.ZERO, 0.14, 0.1, 6.5, 6, BARK_DARK, true, Vector3(b.rng.randf_range(-0.05, 0.05), 0, b.rng.randf_range(-0.05, 0.05)))
	b.box(Vector3(0, 6.0, 0), Vector3(1.6, 0.1, 0.1), BARK_DARK)
	_add(r, b, Materials.prop(true))
	_cyl_shape(r, 0.18, 3.0)
	r["height"] = 6.5


static func _tent(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.FABRIC
	var col := Color("4a5a3a")
	var w := 1.2
	var h := 1.3
	var d := 1.2
	# Faces orientées vers l'extérieur (elles étaient retournées : toit invisible d'en haut).
	b.quad(Vector3(-w, 0, d), Vector3(0, h, d), Vector3(0, h, -d), Vector3(-w, 0, -d), col)
	b.quad(Vector3(w, 0, -d), Vector3(0, h, -d), Vector3(0, h, d), Vector3(w, 0, d), col.darkened(0.08))
	b.tri(Vector3(w, 0, d), Vector3(0, h, d), Vector3(-w, 0, d), col.darkened(0.15))
	b.tri(Vector3(-w, 0, -d), Vector3(0, h, -d), Vector3(w, 0, -d), col.darkened(0.12))
	b.layer = MeshBuilder.PLAIN
	b.tri(Vector3(-w * 0.35, 0, -d - 0.01), Vector3(0, h * 0.75, -d - 0.01), Vector3(w * 0.35, 0, -d - 0.01), Color("1a1c16"))
	# Tendeur et piquets.
	b.layer = MeshBuilder.WOOD
	for z in [-d - 0.35, d + 0.35]:
		b.box(Vector3(0, 0.1, z), Vector3(0.05, 0.2, 0.05), PLANK_DARK)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(2.2, 1.2, 2.4))
	r["height"] = 1.4


static func _sign(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 0.9, 0), Vector3(0.1, 1.8, 0.1), PLANK_DARK)
	b.box(Vector3(0.35, 1.55, 0), Vector3(0.9, 0.3, 0.05), PLANK, Vector3(0, 0, -0.08))
	b.box(Vector3(-0.3, 1.2, 0), Vector3(0.8, 0.26, 0.05), PLANK.darkened(0.1), Vector3(0, 0, 0.1))
	_add(r, b, Materials.prop())
	_cyl_shape(r, 0.15, 1.8)
	r["height"] = 1.9


static func _concrete_block(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.CONCRETE
	b.tapered_box(Vector3.ZERO, Vector2(2.0, 0.7), Vector2(2.0, 0.3), 0.85, Color("7a7870"))
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0.4, 0.5, -0.26), Vector3(0.5, 0.15, 0.02), Color("8a6a2a"))
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(2.0, 0.85, 0.6))
	r["height"] = 0.9


## Conteneur maritime (6 x 2,4 x 2,6 m) : tôle ondulée peinte, montants d'angle, portes
## à barres de verrouillage, plaques de rouille. Variante = couleur.
static func _shipping_container(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var col: Color = [Color("7a3428"), Color("2c4658"), Color("44543a"), Color("8a6a2a")][variant % 4]
	var L := 6.0
	var W := 2.44
	var H := 2.6
	b.layer = MeshBuilder.CORRUGATED
	b.box(Vector3(0, H * 0.5, 0), Vector3(L - 0.1, H - 0.12, W - 0.1), col)
	# Nervures des flancs : relief visible même sans les textures en relief.
	for i in 11:
		var x := -L * 0.5 + 0.5 + i * 0.5
		for z in [-1, 1]:
			b.box(Vector3(x, H * 0.5, z * (W * 0.5 - 0.03)), Vector3(0.16, H - 0.3, 0.06), col.darkened(0.06))
	b.layer = MeshBuilder.PAINTED
	var frame := col.darkened(0.3)
	for x in [-1, 1]:
		for z in [-1, 1]:
			b.box(Vector3(x * (L * 0.5 - 0.06), H * 0.5, z * (W * 0.5 - 0.06)), Vector3(0.14, H, 0.14), frame)
	for y in [0.06, H - 0.06]:
		for z in [-1, 1]:
			b.box(Vector3(0, y, z * (W * 0.5 - 0.05)), Vector3(L, 0.12, 0.1), frame)
		for x in [-1, 1]:
			b.box(Vector3(x * (L * 0.5 - 0.05), y, 0), Vector3(0.1, 0.12, W), frame)
	# Portes (côté +X) : deux battants, barres verticales.
	b.box(Vector3(L * 0.5 - 0.02, H * 0.5, 0), Vector3(0.04, H - 0.2, 0.03), frame)
	for zz in [-0.85, -0.45, 0.45, 0.85]:
		b.cylinder(Vector3(L * 0.5 + 0.03, 0.15, zz), 0.025, 0.025, H - 0.3, 5, METAL, true)
	b.layer = MeshBuilder.RUST
	for i in 5:
		var side := -1 if b.rng.randf() < 0.5 else 1
		b.box(Vector3(b.rng.randf_range(-L * 0.4, L * 0.4), b.rng.randf_range(0.3, H - 0.5), side * (W * 0.5 + 0.005)), Vector3(b.rng.randf_range(0.4, 1.2), b.rng.randf_range(0.2, 0.7), 0.01), RUST.lerp(col, 0.25))
	_add(r, b, Materials.prop(true, 0.0, 0.6, 0.3))
	_box_shape(r, Vector3(L, H, W))
	r["height"] = H


## Pile de palettes en bois (variante = nombre de palettes - 1, jusqu'à 4).
static func _pallets(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	var count := clampi(variant + 1, 1, 4)
	for k in count:
		var y := k * 0.15
		var rot := Vector3(0, b.rng.randf_range(-0.12, 0.12), 0)
		var off := Vector3(b.rng.randf_range(-0.06, 0.06), 0, b.rng.randf_range(-0.06, 0.06))
		var basis := Basis.from_euler(rot)
		var wood := PLANK.lerp(Color("8a7458"), b.rng.randf_range(0.0, 0.5))
		for z in [-0.35, 0.0, 0.35]:
			b.box(off + basis * Vector3(0, y + 0.05, z), Vector3(1.2, 0.09, 0.1), wood.darkened(0.15), rot)
		for i in 5:
			b.box(off + basis * Vector3(-0.5 + i * 0.25, y + 0.12, 0), Vector3(0.14, 0.025, 0.8), wood.lightened(b.rng.randf_range(-0.04, 0.06)), rot)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(1.25, count * 0.15, 0.85))
	r["height"] = count * 0.15


## Tuyaux de béton ou d'acier empilés (4 m), calés par deux cales en bois.
static func _pipes(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var steel := b.rng.randf() < 0.5
	var col := Color("5a4a3c") if steel else Color("7c7a72")
	var radius := 0.32 if steel else 0.42
	var rows := [[-1.0, 0.0, 1.0], [-0.5, 0.5]]
	for row in rows.size():
		for x in rows[row]:
			var c := Vector3(-2.0, radius + row * radius * 1.72, x * radius * 2.02)
			b.layer = MeshBuilder.RUST if steel and b.rng.randf() < 0.5 else (MeshBuilder.PAINTED if steel else MeshBuilder.CONCRETE)
			b.cylinder(c, radius, radius, 4.0, 10, col.lightened(b.rng.randf_range(-0.05, 0.05)), true, Vector3(0, 0, -PI / 2))
			b.layer = MeshBuilder.PLAIN
			b.cylinder(c + Vector3(-0.01, 0, 0), radius * 0.8, radius * 0.8, 4.02, 10, Color("1a1a18"), true, Vector3(0, 0, -PI / 2))
	b.layer = MeshBuilder.WOOD
	for x in [-1.3, 1.3]:
		b.box(Vector3(x, 0.06, 0), Vector3(0.18, 0.12, radius * 6.4), PLANK_DARK)
	_add(r, b, Materials.prop(false, 0.0, 0.7, 0.2 if steel else 0.0))
	_box_shape(r, Vector3(4.0, radius * 3.7, radius * 6.2))
	r["height"] = radius * 3.7


## Benne à ordures (variante 1 : couvercle arraché, déchets qui débordent).
static func _dumpster(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var col := [Color("2f4a38"), Color("2a3a4e"), Color("5a4a2a")][b.rng.randi() % 3] as Color
	b.layer = MeshBuilder.PAINTED
	b.tapered_box(Vector3(0, 0.12, 0), Vector2(1.8, 1.0), Vector2(1.95, 1.2), 1.0, col)
	b.box(Vector3(0, 0.75, 0.62), Vector3(1.9, 0.1, 0.06), col.darkened(0.2))
	for x in [-0.75, 0.75]:
		b.cylinder(Vector3(x, 0.0, -0.35), 0.07, 0.07, 0.12, 6, Color("1a1a1a"))
		b.cylinder(Vector3(x, 0.0, 0.35), 0.07, 0.07, 0.12, 6, Color("1a1a1a"))
	b.layer = MeshBuilder.RUST
	for i in 3:
		b.box(Vector3(b.rng.randf_range(-0.7, 0.7), b.rng.randf_range(0.3, 0.9), -0.56), Vector3(b.rng.randf_range(0.2, 0.5), b.rng.randf_range(0.1, 0.3), 0.01), RUST)
	b.layer = MeshBuilder.PLAIN
	if variant == 1:
		for i in 4:
			b.blob(Vector3(b.rng.randf_range(-0.6, 0.6), 1.12, b.rng.randf_range(-0.3, 0.3)), Vector3(0.3, 0.22, 0.28), Color("1c1e1c").lightened(b.rng.randf_range(0, 0.06)), 0, 0.25, -0.5)
	else:
		b.box(Vector3(0, 1.16, -0.02), Vector3(1.95, 0.05, 1.18), col.darkened(0.15), Vector3(-0.08, 0, 0))
	_add(r, b, Materials.prop(false, 0.0, 0.55, 0.3))
	_box_shape(r, Vector3(1.95, 1.15, 1.2))
	r["height"] = 1.2


## Déchets au sol : sacs-poubelle, cartons écrasés, canettes (sans collision).
static func _trash(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var bags := MeshBuilder.new(s + 1)
	for i in b.rng.randi_range(2, 4):
		var c := Vector3(b.rng.randf_range(-0.6, 0.6), 0.0, b.rng.randf_range(-0.6, 0.6))
		var col: Color = [Color("1b1d1b"), Color("23281f"), Color("2a2a30")][i % 3]
		bags.blob(c + Vector3(0, 0.2, 0), Vector3(0.28, 0.24, 0.26) * b.rng.randf_range(0.8, 1.15), col, 1, 0.22, -0.6)
		bags.blob(c + Vector3(0, 0.46, 0), Vector3(0.06, 0.07, 0.06), col.lightened(0.05), 0, 0.3)
	b.layer = MeshBuilder.FABRIC
	for i in b.rng.randi_range(1, 3):
		b.box(Vector3(b.rng.randf_range(-0.9, 0.9), 0.015, b.rng.randf_range(-0.9, 0.9)), Vector3(b.rng.randf_range(0.4, 0.7), 0.02, b.rng.randf_range(0.3, 0.5)), Color("8a7252").darkened(b.rng.randf_range(0, 0.25)), Vector3(0, b.rng.randf() * TAU, 0))
	b.layer = MeshBuilder.PAINTED
	for i in b.rng.randi_range(2, 5):
		b.cylinder(Vector3(b.rng.randf_range(-1.0, 1.0), 0.04, b.rng.randf_range(-1.0, 1.0)), 0.035, 0.035, 0.12, 6, [Color("8a2a24"), Color("a8a8a0"), Color("2a5a8a")][i % 3], true, Vector3(PI / 2, b.rng.randf() * TAU, 0))
	_add(r, bags, Materials.prop(false, 0.0, 0.3), false)
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.5


## Planches et briques éparses (sans collision).
static func _planks(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	for i in b.rng.randi_range(3, 5):
		var plank_len := b.rng.randf_range(1.2, 2.4)
		var y := 0.03 + i * 0.03
		b.box(Vector3(b.rng.randf_range(-0.4, 0.4), y, b.rng.randf_range(-0.4, 0.4)), Vector3(plank_len, 0.04, 0.16), PLANK.lerp(PLANK_DARK, b.rng.randf()), Vector3(0, b.rng.randf() * TAU, b.rng.randf_range(-0.03, 0.03)))
	b.layer = MeshBuilder.BRICK
	for i in b.rng.randi_range(2, 5):
		b.box(Vector3(b.rng.randf_range(-0.9, 0.9), 0.04, b.rng.randf_range(-0.9, 0.9)), Vector3(0.22, 0.07, 0.11), Color("8a4a36").darkened(b.rng.randf_range(0, 0.2)), Vector3(b.rng.randf_range(-0.2, 0.2), b.rng.randf() * TAU, 0))
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.2


static func _sandbags(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.FABRIC
	for row in 3:
		for i in 4:
			b.blob(Vector3(-0.75 + i * 0.5 + (0.25 if row % 2 else 0.0), 0.14 + row * 0.24, 0), Vector3(0.27, 0.14, 0.22), Color("7a6e50").lightened(b.rng.randf_range(-0.05, 0.05)), 0, 0.1)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(2.0, 0.75, 0.5))
	r["height"] = 0.8


static func _machinery(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var yellow := Color("8a7024").lerp(RUST, 0.35)
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0, 0.9, 0), Vector3(2.4, 1.2, 4.0), yellow)
	b.box(Vector3(0, 2.0, 0.6), Vector3(2.0, 1.1, 1.6), yellow.darkened(0.1))
	b.layer = MeshBuilder.PLAIN
	b.box(Vector3(0, 2.05, 0.6), Vector3(2.02, 0.7, 1.3), Color("16191b"))
	for z in [-1.4, 1.4]:
		b.box(Vector3(-1.3, 0.45, z), Vector3(0.4, 0.9, 1.1), Color("1e1e1e"))
		b.box(Vector3(1.3, 0.45, z), Vector3(0.4, 0.9, 1.1), Color("1e1e1e"))
	b.layer = MeshBuilder.PAINTED
	b.limb(Vector3(0, 1.6, -1.6), Vector3(0, 3.2, -3.2), 0.18, 0.15, 5, yellow)
	b.layer = MeshBuilder.RUST
	b.box(Vector3(0, 2.8, -3.4), Vector3(1.2, 0.6, 0.6), RUST)
	_add(r, b, Materials.prop(true, 0.0, 0.6, 0.3))
	_box_shape(r, Vector3(2.8, 2.6, 4.2))
	r["height"] = 3.4


static func _hunter_stand(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.BARK
	for x in [-0.7, 0.7]:
		for z in [-0.7, 0.7]:
			b.limb(Vector3(x * 1.2, 0, z * 1.2), Vector3(x, 3.0, z), 0.08, 0.07, 5, BARK)
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 3.0, 0), Vector3(1.8, 0.12, 1.8), PLANK)
	b.box(Vector3(0, 3.5, -0.85), Vector3(1.8, 0.9, 0.08), PLANK.darkened(0.1))
	b.box(Vector3(-0.85, 3.5, 0), Vector3(0.08, 0.9, 1.8), PLANK.darkened(0.05))
	b.layer = MeshBuilder.ROOF
	b.tapered_box(Vector3(0, 4.2, 0), Vector2(2.2, 2.2), Vector2(0.2, 0.2), 0.8, Color("3a3a2c"))
	_add(r, b, Materials.prop(true))
	_box_shape(r, Vector3(2.0, 3.0, 2.0))
	r["height"] = 5.0


# --- Objets tenus en main ----------------------------------------------------------
# Convention : la poignée est à l'origine, l'objet s'étend vers -Z (devant la main).

static func _held(r: Dictionary, s: int, item: String) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.03
	var handle := Color("5a4030")
	var metal := 0.0
	match item:
		"stone_axe", "iron_axe", "fire_axe":
			var length := 0.85 if item == "fire_axe" else 0.65
			b.limb(Vector3(0, 0, 0.12), Vector3(0, 0, -length), 0.03, 0.025, 5, Color("b02a20") if item == "fire_axe" else handle)
			var head_col := Color("6a6a66") if item == "stone_axe" else Color("8a9096")
			b.tapered_box(Vector3(0, -0.02, -length + 0.06), Vector2(0.05, 0.12), Vector2(0.02, 0.2), 0.22, head_col, Vector3(PI / 2, 0, 0))
			b.box(Vector3(0, 0.0, -length + 0.1), Vector3(0.06, 0.08, 0.1), Color("3a2a1e") if item == "stone_axe" else Color("2a2a2a"))
			metal = 0.0 if item == "stone_axe" else 0.5
		"stone_pickaxe", "iron_pickaxe":
			b.limb(Vector3(0, 0, 0.12), Vector3(0, 0, -0.7), 0.03, 0.025, 5, handle)
			var head_col := Color("6a6a66") if item == "stone_pickaxe" else Color("8a9096")
			b.limb(Vector3(0, -0.28, -0.66), Vector3(0, 0.28, -0.66), 0.025, 0.04, 4, head_col)
			b.limb(Vector3(0, 0.0, -0.66), Vector3(0, -0.3, -0.6), 0.04, 0.008, 4, head_col)
			b.limb(Vector3(0, 0.0, -0.66), Vector3(0, 0.3, -0.6), 0.04, 0.008, 4, head_col)
			metal = 0.0 if item == "stone_pickaxe" else 0.5
		"wooden_club":
			b.limb(Vector3(0, 0, 0.1), Vector3(0, 0, -0.75), 0.03, 0.07, 6, Color("5a4232"))
			b.blob(Vector3(0, 0, -0.62), Vector3(0.08, 0.08, 0.16), Color("4a3828"), 0, 0.3)
		"spear":
			b.limb(Vector3(0, 0, 0.6), Vector3(0, 0, -1.2), 0.025, 0.022, 5, Color("6a5038"))
			b.limb(Vector3(0, 0, -1.15), Vector3(0, 0, -1.45), 0.045, 0.0, 4, Color("6a6a66"))
			b.limb(Vector3(0, 0, -1.1), Vector3(0, 0, -1.2), 0.035, 0.035, 4, Color("8a7a4a"))
		"knife":
			b.box(Vector3(0, 0, 0.02), Vector3(0.035, 0.035, 0.13), Color("1e1e1e"))
			b.tapered_box(Vector3(0, 0, -0.04), Vector2(0.008, 0.04), Vector2(0.004, 0.005), 0.22, Color("a0a6aa"), Vector3(-PI / 2, 0, 0))
			metal = 0.6
		"machete":
			b.box(Vector3(0, 0, 0.03), Vector3(0.035, 0.04, 0.16), Color("1e1e1e"))
			b.tapered_box(Vector3(0, 0, -0.05), Vector2(0.01, 0.07), Vector2(0.006, 0.09), 0.55, Color("9aa0a2"), Vector3(-PI / 2, 0, 0))
			metal = 0.6
		"spiked_bat":
			b.limb(Vector3(0, 0, 0.12), Vector3(0, 0, -0.8), 0.025, 0.055, 6, Color("7a5a3a"))
			for i in 10:
				var a := TAU * i / 5.0
				var z := -0.45 - floorf(i / 5.0) * 0.2
				b.limb(Vector3(0, 0, z), Vector3(cos(a) * 0.11, sin(a) * 0.11, z), 0.006, 0.003, 3, Color("9a9a9a"))
		"steel_pipe":
			b.limb(Vector3(0, 0, 0.12), Vector3(0, 0, -0.8), 0.03, 0.03, 6, Color("6a6e70"))
			b.limb(Vector3(0, 0, -0.75), Vector3(0, 0, -0.85), 0.045, 0.045, 6, Color("4a4e50"))
			metal = 0.5
		"pistol":
			b.box(Vector3(0, -0.05, 0.02), Vector3(0.04, 0.12, 0.05), Color("1e1e1e"), Vector3(0.25, 0, 0))
			b.box(Vector3(0, 0.03, -0.08), Vector3(0.045, 0.06, 0.24), Color("2a2c2e"))
			metal = 0.4
		"shotgun", "hunting_rifle":
			var wood := Color("5a3a24")
			var length := 0.95 if item == "shotgun" else 1.1
			b.box(Vector3(0, -0.03, 0.18), Vector3(0.05, 0.12, 0.35), wood, Vector3(-0.15, 0, 0))
			b.box(Vector3(0, 0.02, -0.12), Vector3(0.05, 0.08, 0.3), Color("2a2c2e"))
			b.limb(Vector3(0, 0.04, -0.2), Vector3(0, 0.04, -length), 0.02, 0.02, 6, Color("26282a"))
			if item == "shotgun":
				b.box(Vector3(0, -0.01, -0.45), Vector3(0.055, 0.05, 0.25), wood)
			else:
				b.limb(Vector3(0, 0.1, -0.05), Vector3(0, 0.1, -0.35), 0.025, 0.025, 6, Color("1a1a1a"))
			metal = 0.3
		"flashlight":
			b.limb(Vector3(0, 0, 0.08), Vector3(0, 0, -0.18), 0.025, 0.035, 6, Color("2a2c2e"))
			b.limb(Vector3(0, 0, -0.17), Vector3(0, 0, -0.19), 0.04, 0.04, 6, Color("e8e0b0"))
		_:
			b.box(Vector3(0, 0, -0.1), Vector3(0.08, 0.08, 0.2), Color("6a6a6a"))
	_add(r, b, Materials.prop(false, 0.0, 0.5 if metal > 0.0 else 0.85, metal))
	r["height"] = 0.2


# --- Lieux à découvrir et événements (phase 8) -------------------------------------

## Filon riche : rocher veiné de minerai brillant, plus gros que le filon ordinaire.
static func _rich_ore(r: Dictionary, s: int) -> void:
	_rock(r, s, true)
	var b := MeshBuilder.new(s + 11)
	var rng := b.rng
	for i in 7:
		var a := rng.randf() * TAU
		var y := rng.randf_range(0.25, 0.7)
		var p := Vector3(cos(a) * 0.62, y, sin(a) * 0.55)
		b.cylinder(p, 0.09, 0.0, rng.randf_range(0.22, 0.38), 5, Color("a9b3bf") if i % 2 else Color("c58a3e"), true,
				Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)))
	_add(r, b, Materials.prop(false, 0.0, 0.3, 0.7))
	r["height"] = 1.2


## Herbes médicinales : feuilles larges de consoude et ombelles blanches d'achillée.
static func _herbs(r: Dictionary, s: int, full: bool) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	var leaf := Color("3d6a32")
	for i in (7 if full else 3):
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var ln := rng.randf_range(0.28, 0.42) * (1.0 if full else 0.6)
		var tip := Vector3(cos(a) * ln, rng.randf_range(0.12, 0.22), sin(a) * ln)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.08
		b.quad(Vector3.ZERO + Vector3(0, 0.04, 0), tip * 0.5 + side + Vector3(0, 0.05, 0), tip, tip * 0.5 - side + Vector3(0, 0.05, 0), leaf.lightened(rng.randf_range(0, 0.1)))
		b.quad(Vector3(0, 0.04, 0), tip * 0.5 - side + Vector3(0, 0.05, 0), tip, tip * 0.5 + side + Vector3(0, 0.05, 0), leaf.darkened(0.15))
	_add(r, b, Materials.prop(false, 0.8), false)
	if full:
		var f := MeshBuilder.new(s + 5)
		for i in 4:
			var p := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
			var h := rng.randf_range(0.35, 0.55)
			f.limb(p, p + Vector3(0, h, 0), 0.012, 0.01, 3, Color("4f6a34"))
			var col := Color("e8e4d0") if i % 3 else Color("b49ad0")
			f.blob(p + Vector3(0, h + 0.02, 0), Vector3(0.07, 0.03, 0.07), col, 0, 0.3)
		_add(r, f, Materials.prop(false, 1.2), false)
	r["height"] = 0.6


## Cache secrète : trappe en planches au ras du sol, à moitié couverte de feuilles mortes.
## Ouverte : le panneau relevé laisse voir le trou.
static func _stash(r: Dictionary, s: int, opened: bool) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	b.layer = MeshBuilder.WOOD
	var W := 1.1
	var D := 0.9
	# Cadre
	for z in [-1, 1]:
		b.box(Vector3(0, 0.03, z * D * 0.5), Vector3(W + 0.12, 0.07, 0.1), PLANK_DARK)
	for x in [-1, 1]:
		b.box(Vector3(x * W * 0.5, 0.03, 0), Vector3(0.1, 0.07, D), PLANK_DARK)
	if opened:
		b.layer = MeshBuilder.PLAIN
		b.box(Vector3(0, 0.02, 0), Vector3(W - 0.08, 0.02, D - 0.08), Color("0e0b08"))
		b.layer = MeshBuilder.WOOD
		# Panneau relevé contre la charnière (côté -Z).
		for i in 4:
			var x := -W * 0.5 + 0.14 + i * 0.27
			b.box(Vector3(x, D * 0.48, -D * 0.5 - 0.04), Vector3(0.25, D * 0.95, 0.05), PLANK.darkened(0.05 * (i % 2)), Vector3(-0.12, 0, 0))
	else:
		for i in 4:
			var x := -W * 0.5 + 0.14 + i * 0.27
			b.box(Vector3(x, 0.05, 0), Vector3(0.25, 0.04, D - 0.06), PLANK.darkened(0.05 * (i % 2)))
		b.layer = MeshBuilder.PAINTED
		b.cylinder(Vector3(0.3, 0.07, 0.15), 0.06, 0.06, 0.02, 8, METAL_DARK)
	# Feuilles mortes et branches qui la camouflent.
	b.layer = MeshBuilder.FOLIAGE
	var leaves := [Color("6a4a26"), Color("7a5a2a"), Color("5a4a2a"), Color("8a6232")]
	for i in (10 if not opened else 5):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.2, 0.75) if not opened else rng.randf_range(0.6, 0.85)
		b.blob(Vector3(cos(a) * d, 0.04, sin(a) * d), Vector3(0.18, 0.03, 0.14) * rng.randf_range(0.7, 1.3), leaves[i % 4], 0, 0.3)
	b.layer = MeshBuilder.BARK
	for i in 2:
		var a := rng.randf() * TAU
		b.limb(Vector3(cos(a) * 0.7, 0.04, sin(a) * 0.5), Vector3(-cos(a) * 0.5, 0.05, -sin(a) * 0.4), 0.03, 0.02, 4, BARK)
	_add(r, b, Materials.prop())
	r["height"] = 0.5


## Valise rigide couchée ; ouverte : couvercle rabattu, vêtements dedans.
static func _suitcase(r: Dictionary, s: int, opened: bool) -> void:
	var b := MeshBuilder.new(s)
	var col: Color = [Color("5a3a28"), Color("2e3a4a"), Color("6a2a2a")][absi(s) % 3]
	b.layer = MeshBuilder.FABRIC
	b.box(Vector3(0, 0.1, 0), Vector3(0.75, 0.18, 0.5), col)
	b.layer = MeshBuilder.PAINTED
	for x in [-0.2, 0.2]:
		b.box(Vector3(x, 0.17, -0.255), Vector3(0.06, 0.04, 0.02), Color("b8a070"))
	if opened:
		b.layer = MeshBuilder.FABRIC
		b.box(Vector3(0, 0.1, 0.5), Vector3(0.75, 0.18, 0.5), col.darkened(0.08), Vector3(0.25, 0, 0))
		b.box(Vector3(0, 0.15, 0), Vector3(0.66, 0.06, 0.42), Color("1a1612"))
		b.blob(Vector3(-0.15, 0.2, 0.0), Vector3(0.2, 0.06, 0.15), Color("8a8a7a"), 0, 0.3)
		b.blob(Vector3(0.18, 0.2, 0.05), Vector3(0.16, 0.05, 0.14), Color("4a5a6a"), 0, 0.3)
	else:
		b.layer = MeshBuilder.PLAIN
		b.limb(Vector3(-0.12, 0.2, -0.27), Vector3(0.12, 0.2, -0.27), 0.02, 0.02, 4, Color("1a1612"))
	_add(r, b, Materials.prop())
	r["height"] = 0.4


## Caisse de ravitaillement largué : contreplaqué peint, sangles, marquages.
static func _airdrop(r: Dictionary, s: int, opened: bool) -> void:
	var b := MeshBuilder.new(s)
	var col := Color("4f5a36")
	var size := Vector3(1.3, 1.0, 1.3)
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0, size.y * 0.47, 0), Vector3(size.x, size.y * 0.94, size.z), col)
	for x in [-1, 1]:
		for z in [-1, 1]:
			b.box(Vector3(x * size.x * 0.48, size.y * 0.47, z * size.z * 0.48), Vector3(0.09, size.y * 0.96, 0.09), col.darkened(0.25))
	b.box(Vector3(0, 0.55, -size.z * 0.505), Vector3(0.5, 0.18, 0.01), Color("d8d0b0"))
	b.box(Vector3(0, 0.55, size.z * 0.505), Vector3(0.5, 0.18, 0.01), Color("d8d0b0"))
	b.layer = MeshBuilder.FABRIC
	for z in [-0.3, 0.3]:
		b.box(Vector3(0, size.y * 0.5, z), Vector3(size.x + 0.04, size.y + 0.03, 0.08), Color("c2862a"))
	if opened:
		b.layer = MeshBuilder.PLAIN
		b.box(Vector3(0, size.y * 0.94, 0), Vector3(size.x * 0.92, 0.02, size.z * 0.92), Color("141410"))
		b.layer = MeshBuilder.PAINTED
		b.box(Vector3(0, 0.08, size.z * 0.5 + 0.55), Vector3(size.x, 0.06, size.z * 0.9), col.lightened(0.04), Vector3(0, 0.3, 0))
	else:
		b.box(Vector3(0, size.y * 0.97, 0), Vector3(size.x * 1.02, 0.06, size.z * 1.02), col.lightened(0.05))
	_add(r, b, Materials.prop(false, 0.0, 0.7, 0.1))
	_box_shape(r, size)
	r["height"] = 1.2


## Parachute : coupole rayée et suspentes (variante 1 : affalé au sol).
static func _parachute(r: Dictionary, s: int, fallen: bool) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.FABRIC
	var cols := [Color("d06a22"), Color("e0dccc")]
	if fallen:
		var rng := b.rng
		for i in 7:
			var a := rng.randf_range(-0.5, 0.5)
			b.blob(Vector3(1.2 + i * 0.35, 0.08, sin(i * 1.7) * 0.5 + a), Vector3(0.5, 0.1, 0.6), cols[i % 2], 1, 0.35, -0.5)
		for i in 4:
			b.limb(Vector3(0.2, 0.05, (i - 1.5) * 0.15), Vector3(1.2, 0.08, (i - 1.5) * 0.4), 0.01, 0.01, 3, Color("d8d0b0"))
		_add(r, b, Materials.prop())
		r["height"] = 0.3
		return
	var seg := 12
	var R := 2.6
	var H := 1.5
	var top := 4.5
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var c: Color = cols[i % 2]
		var p0 := Vector3(cos(a0) * R, top, sin(a0) * R)
		var p1 := Vector3(cos(a1) * R, top, sin(a1) * R)
		var m0 := Vector3(cos(a0) * R * 0.7, top + H * 0.75, sin(a0) * R * 0.7)
		var m1 := Vector3(cos(a1) * R * 0.7, top + H * 0.75, sin(a1) * R * 0.7)
		var apex := Vector3(0, top + H, 0)
		b.quad(p0, m0, m1, p1, c)
		b.quad(p1, m1, m0, p0, c.darkened(0.25))
		b.tri(m0, apex, m1, c.lightened(0.05))
		b.tri(m1, apex, m0, c.darkened(0.25))
		if i % 2 == 0:
			b.limb(p0, Vector3(0, 1.1, 0), 0.012, 0.012, 3, Color("d8d0b0"))
	_add(r, b, Materials.prop())
	r["height"] = top + H


## Feu de camp éteint (camp abandonné) : cercle de pierres, bois calciné, cendres.
static func _campfire_cold(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.ROCK
	for i in 9:
		var a := TAU * i / 9.0
		b.rock(Vector3(cos(a) * 0.55, 0.04, sin(a) * 0.55), Vector3(0.17, 0.12, 0.15), ROCK[i % 3].darkened(0.1), 4, -0.3, -1, Color.WHITE, 1)
	b.layer = MeshBuilder.PLAIN
	b.blob(Vector3(0, 0.03, 0), Vector3(0.42, 0.05, 0.42), Color("2c2a28"), 1, 0.3)
	b.layer = MeshBuilder.BARK
	for i in 3:
		var a := TAU * i / 3.0 + 0.7
		b.limb(Vector3(cos(a) * 0.4, 0.05, sin(a) * 0.4), Vector3(cos(a) * -0.1, 0.12, sin(a) * -0.1), 0.05, 0.035, 5, Color("1e1a16"))
	_add(r, b, Materials.prop())
	r["height"] = 0.4


## Voiture calcinée : carrosserie noircie et rouillée, sans vitres ni pneus.
static func _car_burnt(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.04
	var shell := Color("2c2824").lerp(RUST, 0.35)
	_car_body(b, shell, Color("0d0c0b"), true, 0)
	_add(r, b, Materials.prop(false, 0.0, 0.8, 0.2))
	_box_shape(r, Vector3(1.8, 1.2, 4.2))
	r["height"] = 1.4


## Hélicoptère militaire écrasé : fuselage couché, queue brisée, pales tordues au sol,
## patins arrachés, verrière noircie. L'avant regarde vers -Z.
static func _heli_wreck(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	b.color_jitter = 0.03
	var olive := Color("4a5034")
	var dark := Color("23251d")
	b.layer = MeshBuilder.PAINTED
	# Fuselage arrondi, couché sur le flanc droit, nez enfoncé dans le sol.
	b.blob(Vector3(0, 1.15, 0.1), Vector3(1.15, 1.0, 2.2), olive, 1, 0.06, -0.8)
	b.blob(Vector3(0.05, 0.85, -1.85), Vector3(0.95, 0.75, 1.05), olive.lightened(0.03), 1, 0.08, -0.6)
	# Capot moteur et tuyères.
	b.box(Vector3(0, 2.05, 0.5), Vector3(1.0, 0.45, 1.7), olive.darkened(0.1), Vector3(0, 0, 0.12))
	for x in [-0.32, 0.32]:
		b.cylinder(Vector3(x, 2.05, 1.3), 0.18, 0.2, 0.5, 8, dark, true, Vector3(PI / 2, 0, 0))
	# Verrière éclatée.
	b.layer = MeshBuilder.PLAIN
	b.blob(Vector3(0.05, 1.25, -2.05), Vector3(0.82, 0.55, 0.72), Color("12171a"), 1, 0.05)
	# Porte latérale ouverte (trou sombre) et cocarde.
	b.box(Vector3(1.12, 1.0, 0.2), Vector3(0.06, 1.1, 1.3), Color("0b0c09"))
	b.layer = MeshBuilder.PAINTED
	b.cylinder(Vector3(-1.13, 1.3, 0.8), 0.2, 0.2, 0.02, 10, Color("d8d0b0"), true, Vector3(0, 0, PI / 2))
	# Poutre de queue, cassée en deux morceaux.
	b.limb(Vector3(0, 1.35, 1.9), Vector3(0.25, 1.2, 4.5), 0.42, 0.28, 8, olive.darkened(0.05))
	b.limb(Vector3(0.9, 0.32, 5.3), Vector3(2.0, 0.28, 7.6), 0.27, 0.2, 8, olive.darkened(0.1))
	b.box(Vector3(2.15, 0.25, 7.7), Vector3(0.1, 1.2, 0.9), olive.darkened(0.1), Vector3(0, 0.4, 0.4))
	# Rotor : moyeu, une pale encore fixée, deux au sol.
	b.layer = MeshBuilder.PLAIN
	b.cylinder(Vector3(0, 2.3, 0.4), 0.18, 0.15, 0.35, 8, dark)
	b.box(Vector3(1.55, 2.55, 0.7), Vector3(3.2, 0.06, 0.32), dark, Vector3(0, 0.3, -0.22))
	b.box(Vector3(-3.4, 0.05, -0.6), Vector3(4.0, 0.06, 0.32), dark, Vector3(0, 0.8, 0.04))
	b.box(Vector3(2.6, 0.05, -3.0), Vector3(3.2, 0.06, 0.32), dark, Vector3(0, -0.5, -0.05))
	# Patins, l'un arraché.
	b.layer = MeshBuilder.PAINTED
	for x in [-0.6, 0.6]:
		b.limb(Vector3(x * 1.4, 0.35, -0.6), Vector3(x * 1.6, 0.08, -0.6), 0.04, 0.04, 4, METAL_DARK)
	b.limb(Vector3(-0.95, 0.09, -1.6), Vector3(-1.05, 0.09, 1.8), 0.06, 0.06, 6, METAL_DARK)
	b.limb(Vector3(2.2, 0.06, 1.0), Vector3(3.4, 0.06, 3.4), 0.06, 0.06, 6, METAL_DARK)
	# Brûlures et tôles arrachées.
	b.layer = MeshBuilder.RUST
	for i in 7:
		var a := rng.randf() * TAU
		b.blob(Vector3(cos(a) * 1.05, rng.randf_range(0.7, 1.7), sin(a) * 1.6 + 0.2), Vector3(0.35, 0.28, 0.4) * rng.randf_range(0.7, 1.2), Color("1c1a16").lerp(RUST, rng.randf_range(0.1, 0.5)), 0, 0.2)
	for i in 6:
		var a := rng.randf() * TAU
		var d := rng.randf_range(2.5, 4.5)
		b.box(Vector3(cos(a) * d, 0.04, sin(a) * d + 0.5), Vector3(0.6, 0.04, 0.4) * rng.randf_range(0.6, 1.4), olive.darkened(0.2), Vector3(0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
	_add(r, b, Materials.prop(false, 0.0, 0.7, 0.2))
	_box_shape(r, Vector3(2.4, 2.2, 4.4), Vector3(0, 1.1, 0.0))
	r["height"] = 2.8


# --- Habillage propre à chaque lieu (direction artistique V8) ---------------------

## Fougère : couronne de frondes arquées et dentelées (sous-bois). Variante = teinte.
static func _fern(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	b.color_jitter = 0.0
	var rng := b.rng
	var base: Color = [Color("3f5a2b"), Color("596030"), Color("4a5a30")][variant % 3]
	var n := rng.randi_range(6, 8)
	# Frondes : plans découpés qui montent puis retombent, en rosette.
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var roll := rng.randf_range(-0.3, 0.3)
		var side := Vector3(-dir.z, 0.0, dir.x) * cos(roll) + Vector3.UP * sin(roll)
		var length := rng.randf_range(0.7, 1.1)
		var rise := rng.randf_range(0.35, 0.55)
		var col := base.lerp(Color("6e6a36"), rng.randf_range(0.0, 0.3))
		var pts := [Vector3(0, 0.02, 0), dir * length * 0.35 + Vector3(0, rise, 0), dir * length * 0.7 + Vector3(0, rise * 0.9, 0), dir * length + Vector3(0, rise * 0.35, 0)]
		_branch(b, pts, side, length * 0.7, ATLAS_FERN, [col.darkened(0.35), col, col.lightened(0.06), col.lightened(0.12)])
	_add(r, b, Materials.foliage(false, 0.35), false)
	r["height"] = 0.6


## Tronc couché : écorce, galette de racines arrachées, branches cassées, mousse.
static func _log_fallen(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	var L := rng.randf_range(3.6, 4.6)
	var x0 := -L * 0.5
	var x1 := L * 0.5
	b.layer = MeshBuilder.BARK
	b.limb(Vector3(x0, 0.3, 0), Vector3(x1, 0.2, 0), 0.3, 0.19, 9, BARK.darkened(0.12))
	# Galette de racines côté souche, bout cassé de l'autre côté.
	for i in 7:
		var a := TAU * float(i) / 7.0 + rng.randf_range(-0.2, 0.2)
		var tip := Vector3(x0 - rng.randf_range(0.15, 0.45), 0.3 + sin(a) * rng.randf_range(0.45, 0.7), cos(a) * rng.randf_range(0.45, 0.7))
		tip.y = maxf(tip.y, 0.0)
		b.limb(Vector3(x0 + 0.1, 0.3, 0), tip, 0.11, 0.03, 5, BARK_DARK)
	b.layer = MeshBuilder.PLAIN
	b.cylinder(Vector3(x1 - 0.01, 0.2, 0), 0.17, 0.12, 0.08, 8, Color("7a6648"), true, Vector3(0, 0, -PI / 2))
	b.layer = MeshBuilder.BARK
	for i in 3:
		var x := rng.randf_range(x0 + 1.0, x1 - 0.6)
		var a := rng.randf_range(-1.2, 1.2)
		b.limb(Vector3(x, 0.4, 0), Vector3(x + rng.randf_range(0.2, 0.5), 0.45 + cos(a) * 0.55, sin(a) * 0.6), 0.06, 0.025, 5, BARK)
	b.layer = MeshBuilder.MOSS
	for i in 4:
		var x := lerpf(x0 + 0.4, x1 - 0.5, (float(i) + rng.randf()) / 4.0)
		b.blob(Vector3(x, 0.5 - (x - x0) / L * 0.08, rng.randf_range(-0.05, 0.05)), Vector3(0.38, 0.06, 0.2), MOSS, 0, 0.25)
	_add(r, b, Materials.prop())
	_box_shape(r, Vector3(L, 0.6, 0.62), Vector3(0, 0.3, 0))
	r["height"] = 0.6


## Mirador en bois : quatre pieds contreventés, plateforme à garde-corps, toit de tôle,
## échelle du côté +Z.
static func _watchtower(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var H := 3.4
	b.layer = MeshBuilder.WOOD
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.limb(Vector3(sx * 1.35, 0, sz * 1.35), Vector3(sx * 1.05, H + 1.25, sz * 1.05), 0.09, 0.07, 5, PLANK_DARK)
	# Contreventement en croix sur trois côtés (l'échelle occupe le quatrième).
	for angle in [0.0, PI * 0.5, -PI * 0.5]:
		var basis := Basis(Vector3.UP, float(angle))
		var l0 := basis * Vector3(-1.3, 0.3, -1.3)
		var l1 := basis * Vector3(1.3, 0.3, -1.3)
		var u0 := basis * Vector3(-1.1, H - 0.2, -1.1)
		var u1 := basis * Vector3(1.1, H - 0.2, -1.1)
		b.limb(l0, u1, 0.05, 0.05, 4, PLANK_DARK.darkened(0.1))
		b.limb(l1, u0, 0.05, 0.05, 4, PLANK_DARK.darkened(0.1))
	b.box(Vector3(0, H, 0), Vector3(2.5, 0.12, 2.5), PLANK)
	for angle in [PI, PI * 0.5, -PI * 0.5]:
		var basis := Basis(Vector3.UP, float(angle))
		b.set_transform(Transform3D(basis, Vector3.ZERO))
		b.box(Vector3(0, H + 0.45, 1.2), Vector3(2.3, 0.14, 0.06), PLANK.darkened(0.06))
		b.box(Vector3(0, H + 0.85, 1.2), Vector3(2.3, 0.14, 0.06), PLANK.darkened(0.1))
	b.reset_transform()
	# Sacs de sable contre le garde-corps avant.
	b.layer = MeshBuilder.FABRIC
	for i in 4:
		b.blob(Vector3(-0.75 + i * 0.5, H + 0.18, -1.0), Vector3(0.26, 0.12, 0.18), Color("7a6e50"), 0, 0.1)
	b.layer = MeshBuilder.CORRUGATED
	b.box(Vector3(0, H + 1.32, 0.05), Vector3(2.9, 0.06, 2.9), METAL.darkened(0.1), Vector3(-0.1, 0, 0))
	b.layer = MeshBuilder.WOOD
	for x in [-0.25, 0.25]:
		b.limb(Vector3(x, 0, 2.1), Vector3(x, H + 0.1, 1.3), 0.035, 0.035, 4, PLANK_DARK)
	for i in 9:
		var t := (float(i) + 0.6) / 10.0
		var y := t * H
		var z := lerpf(2.1, 1.3, t)
		b.box(Vector3(0, y, z), Vector3(0.5, 0.05, 0.06), PLANK)
	_add(r, b, Materials.prop(true))
	_box_shape(r, Vector3(2.7, H + 1.3, 2.7))
	r["height"] = H + 1.4


## Hérisson tchèque : trois cornières d'acier croisées, trois pieds au sol (barrage antichar).
static func _hedgehog(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.RUST
	var col := METAL_DARK.lerp(RUST, 0.45)
	var c := Vector3(0, 0.62, 0)
	for i in 3:
		var a := TAU * float(i) / 3.0
		var v := Vector3(cos(a) * 0.85, 0.62, sin(a) * 0.85)
		b.limb(c - v, c + v, 0.07, 0.07, 4, col.darkened(b.rng.randf_range(0.0, 0.15)))
	_add(r, b, Materials.prop(false, 0.0, 0.6, 0.4))
	_cyl_shape(r, 0.85, 1.2)
	r["height"] = 1.3


## Barbelés : rouleau de fil en spirale tendu sur des piquets (3 m).
static func _barbed_wire(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.RUST
	for x in [-1.5, 0.0, 1.5]:
		b.limb(Vector3(x, 0, 0), Vector3(x, 0.95, 0), 0.03, 0.025, 4, METAL_DARK)
	var wire := Color("5e5852")
	var prev := Vector3(-1.5, 0.42, 0.36)
	var n := 88
	for k in range(1, n + 1):
		var t := float(k) / float(n)
		var ang := t * TAU * 11.0
		var p := Vector3(-1.5 + 3.0 * t, 0.42 + sin(ang) * 0.36, cos(ang) * 0.36)
		b.limb(prev, p, 0.014, 0.014, 3, wire)
		prev = p
	_add(r, b, Materials.prop(false, 0.0, 0.5, 0.5), false)
	_box_shape(r, Vector3(3.0, 0.85, 0.8))
	r["height"] = 0.9


## Cuve de stockage industrielle : tôle peinte, cerclages, coulures de rouille, échelle.
## Variante = couleur.
static func _tank(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	var R := 2.2
	var H := 4.6
	var col: Color = [Color("77776e"), Color("6a5c46"), Color("4c5a58")][variant % 3]
	b.layer = MeshBuilder.PAINTED
	b.cylinder(Vector3.ZERO, R, R, H, 18, col)
	b.cylinder(Vector3(0, H, 0), R, R * 0.2, 0.55, 18, col.darkened(0.08))
	b.layer = MeshBuilder.RUST
	for y in [0.12, H * 0.34, H * 0.67]:
		b.cylinder(Vector3(0, y, 0), R + 0.04, R + 0.04, 0.12, 18, col.darkened(0.3).lerp(RUST, 0.4), false)
	for i in 8:
		var a := rng.randf() * TAU
		var streak := rng.randf_range(0.8, 2.4)
		var y := rng.randf_range(streak * 0.5, H - streak * 0.5)
		b.box(Vector3(cos(a) * (R + 0.012), y, sin(a) * (R + 0.012)), Vector3(rng.randf_range(0.15, 0.45), streak, 0.02), RUST.darkened(rng.randf_range(0.0, 0.25)), Vector3(0, -a - PI / 2, 0))
	# Échelle à crinoline et tuyau de vidange.
	b.layer = MeshBuilder.PAINTED
	for z in [-0.22, 0.22]:
		b.limb(Vector3(R + 0.22, 0, z), Vector3(R + 0.22, H + 0.4, z), 0.03, 0.03, 4, METAL_DARK)
	for i in 14:
		b.box(Vector3(R + 0.22, 0.3 + i * 0.32, 0), Vector3(0.04, 0.04, 0.44), METAL_DARK)
	b.limb(Vector3(-R * 0.7, 0.35, R * 0.72), Vector3(-R * 0.9 - 1.2, 0.3, R * 0.95), 0.16, 0.16, 8, RUST.darkened(0.15))
	b.cylinder(Vector3(-R * 0.9 - 1.25, 0.0, R * 0.95), 0.18, 0.18, 0.55, 8, METAL_DARK)
	_add(r, b, Materials.prop(true, 0.0, 0.6, 0.35))
	_cyl_shape(r, R, H)
	r["height"] = H + 0.5


## Fût de déchets toxiques qui fuit : flaque luminescente. Variante 0 couché, 1 debout.
static func _toxic_barrel(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	var col := Color("8a7a2a").lerp(RUST, 0.25)
	b.layer = MeshBuilder.RUST
	var leak := Vector3.ZERO
	if variant == 0:
		b.cylinder(Vector3(-0.47, 0.33, 0), 0.32, 0.32, 0.95, 10, col, true, Vector3(0, 0, -PI / 2))
		b.layer = MeshBuilder.PAINTED
		for x in [-0.2, 0.25]:
			b.cylinder(Vector3(x - 0.03, 0.33, 0), 0.335, 0.335, 0.06, 10, Color("1c1c18"), false, Vector3(0, 0, -PI / 2))
		leak = Vector3(0.75, 0.012, 0.05)
	else:
		b.cylinder(Vector3.ZERO, 0.32, 0.31, 0.95, 10, col)
		b.layer = MeshBuilder.PAINTED
		for y in [0.25, 0.68]:
			b.cylinder(Vector3(0, y, 0), 0.335, 0.335, 0.06, 10, Color("1c1c18"), false)
		leak = Vector3(0.45, 0.012, 0.2)
	_add(r, b, Materials.prop(false, 0.0, 0.55, 0.3))
	var g := MeshBuilder.new(s + 1)
	g.color_jitter = 0.02
	g.blob(leak, Vector3(0.62, 0.012, 0.48), Color("6a8a26"), 1, 0.3)
	_add(r, g, Materials.emissive(Color("8fd23a"), 0.55), false)
	_cyl_shape(r, 0.42, 0.66)
	r["height"] = 0.9


## Panneau de danger : poteau d'acier, triangle jaune à point d'exclamation (variante 0)
## ou plaque « zone interdite » blanche à bande rouge (variante 1).
static func _hazard_sign(r: Dictionary, s: int, variant: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.RUST
	b.limb(Vector3.ZERO, Vector3(0, 1.75, 0), 0.035, 0.03, 5, METAL_DARK)
	b.layer = MeshBuilder.PAINTED
	var z := 0.05
	if variant == 0:
		var yellow := Color("b8962a")
		for side in [1.0, -1.0]:
			var zz: float = z * side
			var a := Vector3(-0.42, 1.12, zz)
			var c := Vector3(0.42, 1.12, zz)
			var top := Vector3(0, 1.85, zz)
			if side > 0:
				b.tri(a, top, c, Color("1a1a16"))
				b.tri(a * Vector3(0.82, 1, 1) + Vector3(0, 0.07, 0.005), top - Vector3(0, 0.1, -0.005), c * Vector3(0.82, 1, 1) + Vector3(0, 0.07, 0.005), yellow)
			else:
				b.tri(c, top, a, yellow.darkened(0.3))
		b.box(Vector3(0, 1.48, z + 0.012), Vector3(0.06, 0.22, 0.01), Color("16140f"))
		b.box(Vector3(0, 1.3, z + 0.012), Vector3(0.06, 0.06, 0.01), Color("16140f"))
	else:
		b.box(Vector3(0, 1.45, 0), Vector3(0.8, 0.55, 0.03), Color("cfc8b4"))
		b.box(Vector3(0, 1.62, 0.02), Vector3(0.8, 0.16, 0.01), Color("8a2a22"))
		for i in 3:
			b.box(Vector3(-0.25 + i * 0.25, 1.38, 0.02), Vector3(0.16, 0.05, 0.01), Color("2a2622"))
	b.layer = MeshBuilder.RUST
	for i in 3:
		b.box(Vector3(b.rng.randf_range(-0.3, 0.3), b.rng.randf_range(1.25, 1.6), z + 0.016), Vector3(0.12, 0.09, 0.01), RUST)
	_add(r, b, Materials.prop(false, 0.0, 0.6, 0.3))
	_cyl_shape(r, 0.1, 1.8)
	r["height"] = 1.9


## Tas de gravats de carrière : cône de cailloux avec quelques blocs.
static func _gravel_pile(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	b.layer = MeshBuilder.ROCK
	var col := Color("7a756a").lerp(Color("8a7a62"), rng.randf())
	b.blob(Vector3(0, 0.0, 0), Vector3(1.7, 1.0, 1.4), col, 1, 0.1, 0.0)
	for i in 6:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.9, 1.7)
		b.rock(Vector3(cos(a) * d, 0.05, sin(a) * d * 0.8), Vector3.ONE * rng.randf_range(0.15, 0.3), (ROCK[i % 3] as Color), 4, -0.3, -1, Color.WHITE, 1)
	_add(r, b, Materials.prop())
	_cyl_shape(r, 1.4, 0.9)
	r["height"] = 1.0


## Poteau à lanterne du refuge : bois, potence, lanterne à flamme chaude.
static func _lantern_post(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	b.layer = MeshBuilder.WOOD
	b.box(Vector3(0, 1.0, 0), Vector3(0.12, 2.0, 0.12), PLANK_DARK)
	b.box(Vector3(0.28, 1.95, 0), Vector3(0.6, 0.08, 0.08), PLANK_DARK)
	b.limb(Vector3(0.05, 1.6, 0), Vector3(0.4, 1.93, 0), 0.03, 0.03, 4, PLANK_DARK)
	b.layer = MeshBuilder.PAINTED
	b.box(Vector3(0.5, 1.6, 0), Vector3(0.2, 0.04, 0.2), METAL_DARK)
	b.box(Vector3(0.5, 1.88, 0), Vector3(0.16, 0.04, 0.16), METAL_DARK)
	b.limb(Vector3(0.5, 1.9, 0), Vector3(0.5, 1.95, 0), 0.01, 0.01, 3, METAL_DARK)
	for x in [-0.08, 0.08]:
		for z in [-0.08, 0.08]:
			b.box(Vector3(0.5 + x, 1.74, z), Vector3(0.02, 0.26, 0.02), METAL_DARK)
	b.layer = MeshBuilder.ROCK
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		b.rock(Vector3(cos(a) * 0.16, 0.03, sin(a) * 0.16), Vector3(0.1, 0.08, 0.09), ROCK[i % 3], 3, -0.3, -1, Color.WHITE, 1)
	_add(r, b, Materials.prop())
	var f := MeshBuilder.new(s + 1)
	f.color_jitter = 0.0
	f.box(Vector3(0.5, 1.73, 0), Vector3(0.12, 0.22, 0.12), Color("ffb060"))
	_add(r, f, Materials.emissive(Color("ff9a40"), 3.0), false)
	_cyl_shape(r, 0.12, 2.0)
	r["height"] = 2.0


## Ossements épars (cratère) : crâne et os longs blanchis.
static func _bones(r: Dictionary, s: int) -> void:
	var b := MeshBuilder.new(s)
	var rng := b.rng
	var bone := Color("bdb49a")
	b.blob(Vector3(0, 0.08, 0), Vector3(0.1, 0.085, 0.12), bone, 1, 0.08, -0.5)
	b.layer = MeshBuilder.PLAIN
	b.box(Vector3(-0.035, 0.1, -0.1), Vector3(0.04, 0.035, 0.02), Color("1a1814"))
	b.box(Vector3(0.035, 0.1, -0.1), Vector3(0.04, 0.035, 0.02), Color("1a1814"))
	for i in 4:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.25, 0.6)
		var d := Vector3(cos(a + 1.3), 0, sin(a + 1.3)) * rng.randf_range(0.18, 0.3)
		b.limb(p - d + Vector3(0, 0.025, 0), p + d + Vector3(0, 0.025, 0), 0.022, 0.02, 4, bone.darkened(rng.randf_range(0.0, 0.15)))
	_add(r, b, Materials.prop(), false)
	r["height"] = 0.2
