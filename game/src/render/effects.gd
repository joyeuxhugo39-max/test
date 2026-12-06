class_name Effects
extends RefCounted
## Effets visuels ponctuels : gerbes de particules, textes flottants, traçantes,
## éclairs de bouche, taches de sang.

const KINDS := {
	"wood": {"colors": [Color("6b4e34"), Color("8a6a44"), Color("4a3826")], "size": 0.07, "speed": 3.5, "gravity": 12.0, "life": 0.7},
	"stone": {"colors": [Color("7a7872"), Color("5e5c57"), Color("9a968c")], "size": 0.07, "speed": 3.8, "gravity": 14.0, "life": 0.6},
	"leaves": {"colors": [Color("3a4a2c"), Color("5a6a34"), Color("6a5a2c")], "size": 0.06, "speed": 2.0, "gravity": 3.0, "life": 1.2},
	"blood": {"colors": [Color("5a0a0a"), Color("3a0606"), Color("6a1010")], "size": 0.06, "speed": 3.0, "gravity": 12.0, "life": 0.6},
	"green_blood": {"colors": [Color("3a4a10"), Color("4a5a14"), Color("2a3008")], "size": 0.07, "speed": 3.0, "gravity": 11.0, "life": 0.7},
	"sparks": {"colors": [Color("ffcc66"), Color("ff9a3a")], "size": 0.035, "speed": 5.0, "gravity": 14.0, "life": 0.35, "emissive": true},
	"dust": {"colors": [Color("8a8070"), Color("6a6458")], "size": 0.12, "speed": 1.2, "gravity": -0.5, "life": 1.0},
	"embers": {"colors": [Color("ffb040"), Color("ff6a10")], "size": 0.03, "speed": 1.5, "gravity": -2.0, "life": 1.4, "emissive": true},
	"toxic": {"colors": [Color("7a9a20"), Color("5a7a10"), Color("9aba30")], "size": 0.22, "speed": 2.5, "gravity": -0.4, "life": 2.0, "emissive": true},
}

static var _materials: Dictionary = {}
static var _box_mesh: BoxMesh
static var _scale_curve: Curve
static var _ramps: Dictionary = {}
static var _tracer_mesh: BoxMesh
static var _splats: Dictionary = {}


static func _material(color: Color, emissive: bool) -> StandardMaterial3D:
	var key := color.to_html() + str(emissive)
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		if emissive:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 3.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = m
	return _materials[key]


## Matériau commun des particules (couleur par particule) : deux variantes seulement,
## donc deux shaders à compiler pour toutes les gerbes du jeu.
static func particle_material(emissive: bool) -> StandardMaterial3D:
	var key := "particles_%s" % emissive
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.9
		if emissive:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = m
	return _materials[key]


## Palette d'une sorte de gerbe : chaque particule tire une des couleurs.
static func _ramp(kind: String, colors: Array) -> Gradient:
	if not _ramps.has(kind):
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		var offsets := PackedFloat32Array()
		var cols := PackedColorArray()
		for i in colors.size():
			offsets.append(float(i) / colors.size())
			cols.append(colors[i])
		g.offsets = offsets
		g.colors = cols
		_ramps[kind] = g
	return _ramps[kind]


## Gerbe de particules. `amount` est ajusté par le réglage « Particules ».
static func burst(parent: Node, pos: Vector3, kind: String, amount: int = 12, direction: Vector3 = Vector3.UP) -> CPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var k: Dictionary = KINDS.get(kind, KINDS["dust"])
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
		_scale_curve = Curve.new()
		_scale_curve.add_point(Vector2(0, 1))
		_scale_curve.add_point(Vector2(0.7, 0.8))
		_scale_curve.add_point(Vector2(1, 0))
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = maxi(2, roundi(amount * Settings.particle_factor()))
	p.lifetime = float(k["life"])
	p.explosiveness = 0.92
	p.direction = direction
	p.spread = 55.0
	p.initial_velocity_min = float(k["speed"]) * 0.5
	p.initial_velocity_max = float(k["speed"])
	p.gravity = Vector3(0, -float(k["gravity"]), 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = float(k["size"]) * 0.6
	p.scale_amount_max = float(k["size"]) * 1.3
	p.scale_amount_curve = _scale_curve
	p.color_initial_ramp = _ramp(kind, k["colors"])
	p.mesh = _box_mesh
	p.material_override = particle_material(k.get("emissive", false))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Texte flottant (dégâts, ressources gagnées) qui monte puis s'efface.
static func float_text(parent: Node, pos: Vector3, text: String, color: Color = Color.WHITE, size: int = 48) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font = UITheme.font_bold
	l.font_size = size
	l.pixel_size = 0.0045
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.no_depth_test = true
	l.render_priority = 10
	parent.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, 1.2, 0), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)


## Traçante de balle entre deux points.
static func tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var length := from.distance_to(to)
	if length < 0.1:
		return
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(0.025, 0.025, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = _material(Color("ffe0a0"), true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	mi.scale = Vector3(1.0, 1.0, length)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, length), 0.07)
	tw.tween_callback(mi.queue_free)


## Éclair de bouche : lumière brève.
static func muzzle_flash(parent: Node, pos: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var light := OmniLight3D.new()
	light.light_color = Color("ffc070")
	light.light_energy = 6.0
	light.omni_range = 7.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = pos
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.08)
	tw.tween_callback(light.queue_free)
	burst(parent, pos, "sparks", 6, Vector3.UP)


## Tache de sang au sol (disparaît lentement).
static func blood_splat(parent: Node, pos: Vector3, color: Color = Color("3a0606"), size: float = 0.8) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _splat_mesh(color, randi() % 6)
	mi.scale = Vector3(size, 1.0, size) / 0.8
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.3
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.85)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = Vector3(pos.x, 0.015 + randf() * 0.004, pos.z)
	mi.rotation.y = randf() * TAU
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 6.0).set_delay(25.0)
	tw.tween_callback(mi.queue_free)


## Formes de taches de sang (6 par couleur), générées une fois puis réutilisées.
static func _splat_mesh(color: Color, variant: int) -> ArrayMesh:
	var key := "%s_%d" % [color.to_html(), variant]
	if not _splats.has(key):
		var b := MeshBuilder.new(variant * 7919 + 13)
		b.color_jitter = 0.0
		for i in 5:
			var c := Vector3(b.rng.randf_range(-0.3, 0.3), 0.0, b.rng.randf_range(-0.3, 0.3)) * 0.8
			var r := b.rng.randf_range(0.12, 0.3) * 0.8
			for s in 7:
				var a1 := TAU * s / 7.0
				var a2 := TAU * (s + 1) / 7.0
				b.tri(c, c + Vector3(cos(a2), 0, sin(a2)) * r, c + Vector3(cos(a1), 0, sin(a1)) * r, color, false)
		_splats[key] = b.commit()
	return _splats[key]


## Flammes animées (particules) pour feux de camp et fourneaux.
static func make_fire(size: float = 1.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(8, roundi(26 * Settings.particle_factor()))
	p.lifetime = 0.75
	p.preprocess = 1.0
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.16 * size
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 1.2 * size, 0)
	p.initial_velocity_min = 0.35 * size
	p.initial_velocity_max = 0.8 * size
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.92, 0.55, 1.0))
	ramp.set_color(1, Color(0.7, 0.12, 0.02, 0.0))
	ramp.add_point(0.35, Color(1.0, 0.55, 0.12, 0.9))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.32, 0.42) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _flame_texture()
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p



static var _smoke_quad: QuadMesh
static var _smoke_tex: Texture2D


## Colonne de fumée (épave en feu, fumigène de largage). Particules lentes qui
## s'élargissent en montant et dérivent avec le vent ; tinted : couleur de départ.
static func make_smoke(tint: Color = Color(0.22, 0.21, 0.2), height: float = 14.0) -> CPUParticles3D:
	if _smoke_quad == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.85))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_smoke_tex = t
		_smoke_quad = QuadMesh.new()
		_smoke_quad.size = Vector2(1.6, 1.6)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _smoke_tex
		m.disable_receive_shadows = true
		_smoke_quad.material = m
	var p := CPUParticles3D.new()
	p.amount = maxi(8, roundi(22 * Settings.particle_factor()))
	var rise := 1.6
	p.lifetime = height / rise
	p.preprocess = p.lifetime
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4
	p.direction = Vector3.UP
	p.spread = 8.0
	p.initial_velocity_min = rise * 0.8
	p.initial_velocity_max = rise * 1.2
	p.gravity = Vector3(0.35, 0.05, 0.12)
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(1.0, 4.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(tint, 0.0))
	ramp.set_color(1, Color(tint.lerp(Color(0.45, 0.44, 0.42), 0.6), 0.0))
	ramp.add_point(0.08, Color(tint, 0.75))
	p.color_ramp = ramp
	p.mesh = _smoke_quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static var _flame_tex: Texture2D


static func _flame_texture() -> Texture2D:
	if _flame_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.6)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_flame_tex = t
	return _flame_tex



static var _telegraph_meshes: Dictionary = {}
static var _telegraph_shader: Shader


static func telegraph_shader() -> Shader:
	if _telegraph_shader == null:
		_telegraph_shader = load("res://assets/shaders/telegraph.gdshader")
	return _telegraph_shader


## Forme d'une zone d'attaque au sol, tournée vers -Z : « sector » (demi-angle en degrés),
## « disc » (cercle de rayon `size`) ou « line » (couloir de longueur `size`).
## UV.x va du centre (0) au bord (1), UV.y parcourt l'arc ou la largeur (voir telegraph.gdshader).
static func telegraph_mesh(shape: String, size: float, half_angle: float = 180.0) -> ArrayMesh:
	var key := "%s_%.2f_%.0f" % [shape, size, half_angle]
	if _telegraph_meshes.has(key):
		return _telegraph_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var grid: Array = []  # [rangée radiale][colonne] -> [position, uv]
	if shape == "line":
		var w := 0.11
		for i in 2:
			var row: Array = []
			for j in 2:
				row.append([Vector3(-w + 2.0 * w * j, 0.0, -size * i), Vector2(float(i), float(j))])
			grid.append(row)
	else:
		var a := deg_to_rad(minf(half_angle, 180.0))
		var cols := maxi(6, ceili(rad_to_deg(a) * 2.0 / 10.0))
		var rings := 6
		for i in rings + 1:
			var u := float(i) / rings
			var row: Array = []
			for j in cols + 1:
				var v := float(j) / cols
				var ang := -a + 2.0 * a * v
				row.append([Vector3(-sin(ang), 0.0, -cos(ang)) * size * u, Vector2(u, v)])
			grid.append(row)
	for i in grid.size() - 1:
		for j in (grid[i] as Array).size() - 1:
			var quad := [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[k][1])
				st.add_vertex(quad[k][0])
	var mesh := st.commit()
	_telegraph_meshes[key] = mesh
	return mesh
