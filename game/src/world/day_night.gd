class_name DayNight
extends Node3D
## Cycle jour/nuit : orientation et couleur du soleil (ou de la lune), lumière
## ambiante, brouillard et étalonnage colorimétrique, selon Game.hour().
##
## Crée lui-même le DirectionalLight3D et le WorldEnvironment.

## Images-clés : heure -> [couleur soleil, énergie soleil, couleur ambiante, énergie ambiante, couleur brouillard]
const KEYS := [
	[0.0, Color("5a6f9c"), 0.16, Color("1a2236"), 0.55, Color("0b0f17")],
	[4.5, Color("5a6f9c"), 0.14, Color("1a2236"), 0.5, Color("0b0f17")],
	[6.0, Color("c77a4a"), 0.35, Color("3a3440"), 0.6, Color("3a3030")],
	[7.5, Color("f4c08a"), 1.05, Color("62625e"), 0.75, Color("6e6a62")],
	[12.0, Color("fff0d6"), 1.35, Color("6e7468"), 0.8, Color("767a72")],
	[17.0, Color("ffd9a6"), 1.15, Color("686a60"), 0.75, Color("72706a")],
	[19.5, Color("e0874a"), 0.6, Color("4a4044"), 0.65, Color("4a3a36")],
	[21.0, Color("8a5a6a"), 0.22, Color("262838"), 0.55, Color("161822")],
	[22.5, Color("5a6f9c"), 0.16, Color("1a2236"), 0.55, Color("0b0f17")],
	[24.0, Color("5a6f9c"), 0.16, Color("1a2236"), 0.55, Color("0b0f17")],
]

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
## Teinte supplémentaire propre à la zone (ex. vert toxique).
var zone_fog_tint := Color(1, 1, 1)
var zone_fog_density := 0.0
## Heure forcée (tests et menu) ; négatif = heure du jeu.
var forced_hour := -1.0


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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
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
	update_lighting()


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
	env.glow_enabled = effects >= 1
	env.glow_intensity = 0.5 if effects == 1 else 0.6
	var aa := Settings.graphics("antialiasing")
	var vp := get_viewport()
	# Le rendu Compatibilité (WebGL 2) ne propose que le MSAA.
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(aa, 0, 2)]
	var tex := Settings.graphics("textures")
	vp.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_8X][clampi(tex, 0, 2)]
	vp.texture_mipmap_bias = [0.6, 0.0, 0.0][clampi(tex, 0, 2)]
	# Textures des sols et des objets : relief (normales, rugosité) à partir de « Moyenne ».
	RenderingServer.global_shader_parameter_set("surface_detail", 1.0 if tex == 0 else 2.0)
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
	env.ambient_light_color = amb_col
	env.ambient_light_energy = amb_energy
	env.background_color = fog_col.darkened(0.3)
	env.fog_light_color = fog_col * zone_fog_tint
	env.fog_density = 0.0075 + zone_fog_density + (0.004 if not day else 0.0)
