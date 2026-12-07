class_name Materials
extends RefCounted
## Matériaux partagés (mis en cache pour limiter le nombre de shaders compilés).

const PROP_SHADER := preload("res://assets/shaders/prop.gdshader")
const CHARACTER_SHADER := preload("res://assets/shaders/character.gdshader")
const CHARACTER_TEX_SHADER := preload("res://assets/shaders/character_tex.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/ground.gdshader")
const GRASS_SHADER := preload("res://assets/shaders/grass.gdshader")
const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
const BUILD_GRID_SHADER := preload("res://assets/shaders/build_grid.gdshader")
const FOLIAGE_SHADER := preload("res://assets/shaders/foliage.gdshader")
## Matériaux photographiques CC0 (ambientCG), en couches : voir tools/build_textures.py.
const PROPS_ALBEDO := preload("res://assets/textures/props_albedo.webp")
const PROPS_NORMAL := preload("res://assets/textures/props_normal.webp")
const GROUND_ALBEDO := preload("res://assets/textures/ground_albedo.webp")
const GROUND_NORMAL := preload("res://assets/textures/ground_normal.webp")
const FOLIAGE_TEXTURE := preload("res://assets/textures/foliage.png")

static var _cache: Dictionary = {}
static var _noise: Texture2D = null
static var _anisotropic := false


## Filtrage anisotrope des matériaux photographiques (textures « Haute ») : sol plus net vu
## de biais. Le rendu Compatibilité ne le règle que dans le shader (le réglage de la fenêtre
## n'a pas d'effet) : on réécrit le code des shaders, ce qui recompile leurs matériaux.
## Coût mesuré en rendu logiciel (640x360) : 5 à 7 ms par image.
static func set_anisotropic(enabled: bool) -> void:
	if enabled == _anisotropic:
		return
	_anisotropic = enabled
	var from := "filter_linear_mipmap," if enabled else "filter_linear_mipmap_anisotropic,"
	var to := "filter_linear_mipmap_anisotropic," if enabled else "filter_linear_mipmap,"
	for shader: Shader in [PROP_SHADER, GROUND_SHADER]:
		var lines := shader.code.split("\n")
		for i in lines.size():
			if lines[i].begins_with("uniform sampler2DArray"):
				lines[i] = lines[i].replace(from, to)
		shader.code = "\n".join(lines)


static func noise_texture() -> Texture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.seed = 1337
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.02
		fn.fractal_octaves = 4
		var img := fn.get_seamless_image(256, 256, false, false, 0.1, true)
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise


## Matériau standard des objets du décor.
static func prop(cutout: bool = false, sway: float = 0.0, roughness: float = 0.88, metallic: float = 0.0) -> ShaderMaterial:
	var key := "prop_%s_%.2f_%.2f_%.2f" % [cutout, sway, roughness, metallic]
	if not _cache.has(key):
		var m := _prop_material()
		m.set_shader_parameter("cutout", cutout)
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("roughness_value", roughness)
		m.set_shader_parameter("metallic_value", metallic)
		_cache[key] = m
	return _cache[key]


## Feuillage découpé (rameaux de pin, feuilles, herbes hautes, fougères) : voir foliage.gdshader.
static func foliage(cutout: bool = false, sway: float = 0.0) -> ShaderMaterial:
	var key := "foliage_%s_%.2f" % [cutout, sway]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = FOLIAGE_SHADER
		m.set_shader_parameter("atlas", FOLIAGE_TEXTURE)
		m.set_shader_parameter("cutout", cutout)
		m.set_shader_parameter("sway", sway)
		_cache[key] = m
	return _cache[key]


## Matériau émissif (braises, lampes, écrans).
static func emissive(color: Color, energy: float = 2.0) -> ShaderMaterial:
	var key := "emis_%s_%.2f" % [color.to_html(), energy]
	if not _cache.has(key):
		var m := _prop_material()
		m.set_shader_parameter("emission_color", color)
		m.set_shader_parameter("emission_energy", energy)
		_cache[key] = m
	return _cache[key]


static func _prop_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PROP_SHADER
	m.set_shader_parameter("albedo_arr", PROPS_ALBEDO)
	m.set_shader_parameter("normal_arr", PROPS_NORMAL)
	return m


## Matériau de surbrillance (objet visé) : copie du matériau standard.
static func highlighted(base: ShaderMaterial) -> ShaderMaterial:
	var key := "hl_%d" % base.get_instance_id()
	if not _cache.has(key):
		var m := base.duplicate() as ShaderMaterial
		m.set_shader_parameter("highlight", 1.0)
		_cache[key] = m
	return _cache[key]


## Matériau de personnage : une instance par personnage (flash d'impact individuel).
static func character() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CHARACTER_SHADER
	return m


static func ghost(valid: bool) -> StandardMaterial3D:
	var key := "ghost_%s" % valid
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.4, 0.9, 0.4, 0.42) if valid else Color(0.95, 0.25, 0.2, 0.42)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		_cache[key] = m
	return _cache[key]


## Grille et emprise du mode construction (une seule instance à la fois).
static func build_grid() -> ShaderMaterial:
	if not _cache.has("build_grid"):
		var m := ShaderMaterial.new()
		m.shader = BUILD_GRID_SHADER
		m.render_priority = -1
		_cache["build_grid"] = m
	return _cache["build_grid"]


static func grass() -> ShaderMaterial:
	if not _cache.has("grass"):
		var m := ShaderMaterial.new()
		m.shader = GRASS_SHADER
		_cache["grass"] = m
	return _cache["grass"]


static func water(toxic: bool = false) -> ShaderMaterial:
	var key := "water_%s" % toxic
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = WATER_SHADER
		m.set_shader_parameter("noise_tex", noise_texture())
		if toxic:
			m.set_shader_parameter("deep", Color(0.12, 0.16, 0.03))
			m.set_shader_parameter("shallow", Color(0.42, 0.55, 0.1))
			m.set_shader_parameter("glow", 0.35)
			m.set_shader_parameter("alpha", 0.92)
		_cache[key] = m
	return _cache[key]


static func unshaded(color: Color) -> StandardMaterial3D:
	var key := "unshaded_%s" % color.to_html()
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cache[key] = m
	return _cache[key]
