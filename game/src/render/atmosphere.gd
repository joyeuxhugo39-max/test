class_name Atmosphere
extends RefCounted
## Effets d'atmosphère partagés par le menu et les zones : nappes de brume qui dérivent
## et particules en suspension (poussière, cendre, spores, pollen, neige).
## Pensés pour WebGL 2 : quelques quadrilatères transparents et une centaine de
## particules CPU au plus, sans éclairage.

const FOG_SHADER := preload("res://assets/shaders/fog_bank.gdshader")

static var _noise: NoiseTexture2D
static var _mote_mats: Dictionary = {}


static func _noise_texture() -> NoiseTexture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.018
		fn.fractal_octaves = 4
		fn.seed = 7
		_noise = NoiseTexture2D.new()
		_noise.width = 128
		_noise.height = 128
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = fn
	return _noise


## Nappe de brume de `size` mètres (largeur, hauteur). Debout, elle fait face à la
## caméra ; couchée (`upright` faux), elle s'étale au ras du sol.
static func fog_bank(size: Vector2, color: Color, density: float = 0.35, upright: bool = true) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	if upright:
		mesh.center_offset = Vector3(0, size.y * 0.5, 0)
	else:
		mesh.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = FOG_SHADER
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("density", density)
	mat.set_shader_parameter("upright", upright)
	mat.set_shader_parameter("noise_tex", _noise_texture())
	mat.render_priority = -1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi


## Particules en suspension dans une boîte de demi-taille `extents` centrée sur le nœud.
static func motes(kind: String, extents: Vector3, amount: int, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.local_coords = false
	p.mesh = _mote_mesh(kind)
	p.material_override = _mote_material(kind)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.add_point(0.2, color)
	g.add_point(0.8, color)
	g.set_color(g.get_point_count() - 1, Color(color, 0.0))
	p.color_ramp = g
	p.gravity = Vector3.ZERO
	p.direction = Vector3(1, 0, 0.3)
	p.spread = 40.0
	match kind:
		"ash", "snow":
			p.gravity = Vector3(0.15, -0.35 if kind == "ash" else -0.6, 0.05)
			p.initial_velocity_min = 0.1
			p.initial_velocity_max = 0.4
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.4
		"spores":
			p.direction = Vector3(0, 1, 0)
			p.gravity = Vector3(0, 0.06, 0)
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.2
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.3
		_:
			# Poussière et pollen : dérive lente presque horizontale.
			p.gravity = Vector3(0.05, -0.02, 0)
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.25
			p.scale_amount_min = 0.4
			p.scale_amount_max = 1.0
	p.visibility_aabb = AABB(-extents - Vector3.ONE * 2.0, (extents + Vector3.ONE * 2.0) * 2.0)
	return p


static func _mote_mesh(kind: String) -> Mesh:
	var q := QuadMesh.new()
	var s := 0.05 if kind == "ash" or kind == "snow" else 0.035
	if kind == "spores":
		s = 0.06
	q.size = Vector2(s, s)
	return q


static func _mote_material(kind: String) -> StandardMaterial3D:
	if _mote_mats.has(kind):
		return _mote_mats[kind]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	# Les particules qui frôlent la caméra s'effacent au lieu de faire de grosses taches.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 1.0
	m.distance_fade_max_distance = 3.0
	if kind == "spores":
		# Les spores luisent légèrement (lueur au-delà du seuil de halo).
		m.albedo_color = Color(1.6, 1.6, 1.6)
	_mote_mats[kind] = m
	return m


static func _soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.35, Color(1, 1, 1, 0.8))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t
