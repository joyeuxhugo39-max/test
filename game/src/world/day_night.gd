class_name DayNight
extends Node3D
## Cycle jour/nuit : orientation et couleur du soleil (ou de la lune), lumière
## ambiante, brouillard et étalonnage colorimétrique, selon Game.hour().
##
## Crée lui-même le DirectionalLight3D et le WorldEnvironment.

## Images-clés : heure -> [couleur soleil, énergie soleil, couleur ambiante, énergie ambiante, couleur brouillard]
const KEYS := [
	[0.0, Color("7690c8"), 0.46, Color("2e3e60"), 1.15, Color("121a2a")],
	[4.5, Color("7690c8"), 0.42, Color("2e3e60"), 1.1, Color("121a2a")],
	[6.0, Color("d08a5a"), 0.55, Color("4a4450"), 0.8, Color("4a4040")],
	[7.5, Color("f4c08a"), 1.05, Color("62625e"), 0.8, Color("6e6a62")],
	[12.0, Color("fff0d6"), 1.35, Color("6e7468"), 0.8, Color("767a72")],
	[17.0, Color("ffd9a6"), 1.15, Color("686a60"), 0.75, Color("72706a")],
	[19.5, Color("e8955a"), 0.8, Color("54484c"), 0.8, Color("5a4842")],
	[21.0, Color("8a6a88"), 0.46, Color("36394f"), 1.0, Color("1c2232")],
	[22.5, Color("7690c8"), 0.46, Color("2e3e60"), 1.15, Color("121a2a")],
	[24.0, Color("7690c8"), 0.46, Color("2e3e60"), 1.15, Color("121a2a")],
]
const SKY_SHADER := preload("res://assets/shaders/ambient_sky.gdshader")

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
## Ciel d'ambiance (non affiché : la caméra regarde le sol) qui fournit la lumière
## ambiante et les reflets : plus claire d'en haut, renvoyée par le sol d'en bas.
var sky_mat: ShaderMaterial
var _sky_colors: Array = []
var _sky: Sky
## Lumière ambiante tirée du ciel (effets « Élevés » et « Ultra ») ou couleur unie.
var _sky_ambient := false
## Teinte supplémentaire propre à la zone (ex. vert toxique).
var zone_fog_tint := Color(1, 1, 1)
var zone_fog_density := 0.0
## Lumières allumées seulement la nuit (groupe « night_lights », lanternes du refuge).
var _lamps := -1   ## -1 : à réappliquer (nouvelle zone), 0 éteintes, 1 allumées
## Identité visuelle du lieu (teintes, étalonnage, brume au sol) : voir BiomeLook.
var look := BiomeLook.new()
## Heure forcée (tests et menu) ; négatif = heure du jeu.
var forced_hour := -1.0
var _rim := -1.0


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0
	sun.shadow_blur = 1.5
	sun.shadow_bias = 0.04
	sun.light_angular_distance = 1.0
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_sky = sky
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.011
	env.fog_sky_affect = 1.0
	env.fog_light_energy = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.78
	env.adjustment_contrast = 1.08
	env.adjustment_brightness = 1.0
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	Settings.changed.connect(apply_quality)
	apply_quality()
	set_look(look)


## Change l'identité visuelle (zone chargée, menu) et l'applique aussitôt.
func set_look(l: BiomeLook) -> void:
	look = l if l else BiomeLook.new()
	_lamps = -1
	if env == null:
		return
	env.adjustment_saturation = look.saturation * Retro.SATURATION
	env.adjustment_contrast = look.contrast
	env.tonemap_exposure = look.exposure * Retro.EXPOSURE
	env.fog_height = look.ground_fog_height
	env.fog_height_density = look.ground_fog * Retro.GROUND_FOG
	update_lighting()


## Couleurs du ciel d'ambiance. Le recalcul de la lumière ambiante a un coût : on ne
## met à jour le ciel que lorsque ses couleurs ont sensiblement changé.
func _update_sky(amb: Color, fog: Color, sun_col: Color, sun_energy: float) -> void:
	var top := amb.lerp(Color(0.55, 0.62, 0.75), 0.25) * 1.25
	var horizon := amb.lerp(fog, 0.4).lerp(sun_col, clampf(sun_energy * 0.12, 0.0, 0.15))
	var ground := amb.lerp(Color(0.24, 0.22, 0.16), 0.55) * 0.55
	var colors := [top, horizon, ground]
	if not _sky_colors.is_empty():
		var diff := 0.0
		for i in 3:
			var c: Color = _sky_colors[i]
			diff = maxf(diff, absf(c.r - colors[i].r) + absf(c.g - colors[i].g) + absf(c.b - colors[i].b))
		if diff < 0.03:
			return
	_sky_colors = colors
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", horizon)
	sky_mat.set_shader_parameter("ground_horizon_color", horizon.darkened(0.2))
	sky_mat.set_shader_parameter("ground_color", ground)


## Applique les réglages graphiques (ombres, effets, anticrénelage, textures).
## Rendu « Compatibilité » (WebGL 2 dans le navigateur) : pas d'occlusion ambiante
## en espace écran, l'ambiance repose sur le brouillard, l'éclairage et le post-traitement.
func apply_quality() -> void:
	var shadows := Settings.graphics("shadows")
	var effects := Settings.graphics("effects")
	sun.shadow_enabled = shadows > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if shadows <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [0.0, 38.0, 55.0, 75.0][clampi(shadows, 0, 3)] * Settings.view_distance_factor()
	sun.directional_shadow_fade_start = 0.85
	var shadow_size: int = [1024, 1024, 2048, 4096][clampi(shadows, 0, 3)]
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][clampi(shadows, 0, 3)])
	# Ambiance du ciel (lumière venant d'en haut, reflets des métaux) à partir de « Élevés ».
	# Mesuré en rendu logiciel (640x360) : 8 à 10 ms par image, pour un gain discret avec
	# une caméra plongeante ; en dessous, couleur unie compensée (voir update_lighting).
	_sky_ambient = effects >= 2
	# Un ciel attaché suffit pour que le rendu Compatibilité utilise sa carte de lumière
	# (variantes de shaders USE_RADIANCE_MAP) : on ne l'attache que s'il sert.
	env.sky = _sky if _sky_ambient else null
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if _sky_ambient else Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if _sky_ambient else Environment.REFLECTION_SOURCE_DISABLED
	env.glow_enabled = effects >= 1
	env.glow_intensity = 0.5 if effects == 1 else 0.6
	var aa := Settings.graphics("antialiasing")
	var vp := get_viewport()
	# Le rendu Compatibilité (WebGL 2) ne propose que le MSAA.
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(aa, 0, 2)]
	# Niveaux de détail des personnages (SkinnedRig) : écart toléré, en pixels, avant de
	# passer à un maillage plus simple. Mesuré en rendu logiciel (640x360, 16 infectés) :
	# 30 ms par image au seuil 1, 24 ms à 3, 19 ms à 8.
	vp.mesh_lod_threshold = [6.0, 3.5, 2.0, 1.0][clampi(Settings.graphics("view_distance"), 0, 3)]
	var tex := Settings.graphics("textures")
	# Textures des sols et des objets : relief (normales, rugosité) à partir de « Moyenne »,
	# filtrage anisotrope en « Haute ».
	RenderingServer.global_shader_parameter_set("surface_detail", 1.0 if tex == 0 else 2.0)
	Materials.set_anisotropic(tex >= 2)
	env.adjustment_brightness = float(Settings.get_value("graphics", "brightness"))


func _process(_delta: float) -> void:
	update_lighting()


func update_lighting() -> void:
	var h := forced_hour if forced_hour >= 0.0 else Game.hour()
	var a: Array = KEYS[0]
	var b: Array = KEYS[KEYS.size() - 1]
	for i in KEYS.size() - 1:
		if h >= float(KEYS[i][0]) and h <= float(KEYS[i + 1][0]):
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var f := (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
	f = f * f * (3.0 - 2.0 * f)
	var sun_col: Color = (a[1] as Color).lerp(b[1], f)
	var sun_energy := lerpf(a[2], b[2], f)
	var amb_col: Color = (a[3] as Color).lerp(b[3], f)
	var amb_energy := lerpf(a[4], b[4], f)
	var fog_col: Color = (a[5] as Color).lerp(b[5], f)
	# Nuits : certaines zones (sous-bois, refuge) reçoivent un peu plus de lune pour rester lisibles.
	var night_w := clampf((1.0 - sun_energy) / 0.5, 0.0, 1.0)
	var lamps := 1 if night_w > 0.35 else 0
	if lamps != _lamps and is_inside_tree():
		_lamps = lamps
		get_tree().call_group("night_lights", "set_visible", lamps == 1)
	var lift := lerpf(1.0, look.night_lift, night_w)
	sun_energy *= lift
	amb_energy *= lift
	sun_col *= look.sun_tint
	sun_energy *= look.sun_energy * Retro.SUN
	amb_col *= look.ambient_tint
	amb_energy *= look.ambient_energy
	fog_col *= look.fog_tint * zone_fog_tint

	# Le soleil se lève à l'est (+X) et se couche à l'ouest ; la nuit, la lune prend le relais.
	var day := h >= 5.5 and h <= 20.5
	var t := 0.0
	if day:
		t = (h - 5.5) / 15.0
	else:
		var hn := h + 24.0 if h < 5.5 else h
		t = (hn - 20.5) / 9.0
	var elevation := sin(t * PI) * (62.0 if day else 48.0) + 14.0
	# La lumière vient du côté de la caméra (sud) pour éclairer les faces visibles.
	var azimuth := lerpf(65.0, -65.0, t)
	sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)
	sun.light_color = sun_col
	sun.light_energy = sun_energy
	sun.shadow_opacity = clampf(sun_energy * 1.1, 0.35, 1.0)
	# Liseré des personnages : discret le jour, plus marqué quand la lumière baisse.
	var rim := lerpf(1.1, 0.12, clampf((sun_energy - 0.35) / 0.7, 0.0, 1.0))
	if absf(rim - _rim) > 0.005:
		_rim = rim
		RenderingServer.global_shader_parameter_set("character_rim", rim)
	if _sky_ambient:
		env.ambient_light_color = amb_col
		_update_sky(amb_col, fog_col, sun_col, sun_energy)
	else:
		# Équivalent uni du ciel d'ambiance vu par une surface horizontale.
		env.ambient_light_color = amb_col.lerp(Color(0.55, 0.62, 0.75), 0.25) * 1.4
	env.ambient_light_energy = amb_energy
	env.background_color = fog_col.darkened(0.3)
	env.fog_light_color = fog_col
	env.fog_density = 0.0075 + look.fog_density + Retro.FOG_ADD + zone_fog_density + (0.004 if not day else 0.0)
