extends Node3D
## Menu principal : décor 3D vivant (veillée à la lisière de la forêt à l'heure
## bleue, feu de camp, survivant, silhouettes d'infectés dans la brume) et interface :
## continuer, nouvelle partie (nom, mode, emplacement), charger / supprimer
## une sauvegarde, rejoindre la partie d'un ami, paramètres, quitter.

const GAME_SCENE := "res://scenes/game.tscn"
const MODES := {
	"survival": {
		"name": "Survie",
		"desc": "À la mort, vous vous relevez au refuge ou à votre lit. Vos affaires restent dans un sac sur le lieu de la mort : allez les récupérer.",
	},
	"hardcore": {
		"name": "Extrême",
		"desc": "Une seule vie. La mort est définitive : la sauvegarde est effacée. Les ennemis ne pardonnent aucune erreur.",
	},
}

const LOGO_SHADER := preload("res://assets/shaders/logo.gdshader")

var _ui: Control
var _menu: VBoxContainer
var _side: PanelContainer
var _side_body: VBoxContainer
var _side_title: Label
var _fade: ColorRect
var _continue_button: Button
var _continue_info: Label
var _logo_mat: ShaderMaterial
var _glow: TextureRect
var _tagline_box: VBoxContainer
var _footer: Control
var _side_tween: Tween
var _busy := false

# Nouvelle partie
var _new_mode := "survival"
var _new_slot := 1
var _name_edit: LineEdit
var _mode_cards: Dictionary = {}
var _slot_buttons: Array = []
var _new_warning: Label

# Rejoindre
var _join_name: LineEdit
var _join_invite: TextEdit
var _join_answer: TextEdit
var _join_ip: LineEdit
var _join_status: Label
var _join_busy := false

# Décor
var _camera: Camera3D
var _fire_light: OmniLight3D
var _walkers: Array = []
var _center := Vector3.ZERO
var _time := 0.0
var _ember_t := 0.0
var _zone: Zone
## 0 : le feu au tiers droit ; 1 : recadré entre le menu et le panneau ouvert.
var _frame := 0.0
var _frame_tween: Tween


func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	_build_backdrop()
	# Couleurs tramées du rendu rétro 32 bits (sous l'interface du menu).
	Retro.add_post(self)
	_build_ui()
	Audio.play_music("music_menu", 2.5)
	Audio.play_ambience("amb_wind", 2.5)
	_fade_to(0.0, 1.4)
	_intro()


## Entrée en scène : le logo se révèle comme une braise qui prend, puis la devise,
## les choix du menu (l'un après l'autre) et le pied de page.
func _intro() -> void:
	_logo_mat.set_shader_parameter("reveal", 0.0)
	_glow.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_reveal, 0.0, 1.0, 1.4).set_delay(0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_glow, "modulate:a", 1.0, 1.4).set_delay(0.45)
	var items: Array = [_tagline_box]
	for b in _menu.get_children():
		items.append(b)
	items.append(_footer)
	for i in items.size():
		var c: Control = items[i]
		c.modulate.a = 0.0
		tw.tween_property(c, "modulate:a", 1.0, 0.45).set_delay(0.85 + i * 0.07)
	# Les choix sont placés par leur conteneur : on anime un décalage de marge.
	for i in _menu.get_child_count():
		var b := _menu.get_child(i) as Button
		var sb := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
		b.add_theme_stylebox_override("normal", sb)
		var base := sb.content_margin_left
		sb.content_margin_left = base + 36.0
		tw.tween_property(sb, "content_margin_left", base, 0.5).set_delay(1.0 + i * 0.07)
		if b == _continue_button:
			_continue_info.offset_left = base + 36.0
			tw.tween_property(_continue_info, "offset_left", base, 0.5).set_delay(1.0 + i * 0.07)


func _set_reveal(v: float) -> void:
	_logo_mat.set_shader_parameter("reveal", v)


## Cendres qui dérivent devant le décor.
func _build_ash() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1100, 650)
	p.position = Vector2(900, 700)
	p.direction = Vector2(0.35, -1.0)
	p.spread = 25.0
	p.gravity = Vector2(14, -6)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 80.0
	p.angular_velocity_min = -60.0
	p.angular_velocity_max = 60.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 4.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.45, 0.0))
	g.add_point(0.15, Color(1.0, 0.7, 0.4, 0.75))
	g.add_point(0.6, Color(0.78, 0.8, 0.82, 0.4))
	g.set_color(g.get_point_count() - 1, Color(0.75, 0.78, 0.8, 0.0))
	p.color_ramp = g
	return p


# --- Décor 3D ----------------------------------------------------------------------------

## Veillée à la lisière de la Forêt des Pendus, à l'heure bleue : un feu de camp seul
## point chaud dans la brume froide, un survivant accroupi, son bivouac, et des
## silhouettes d'infectés qui rôdent au loin.
func _build_backdrop() -> void:
	var dn := DayNight.new()
	dn.forced_hour = 20.4
	add_child(dn)
	dn.set_look(BiomeLook.menu())
	# Zone de forêt générée à partir d'une graine fixe : le décor est toujours le même.
	var saved_states := Game.zone_states
	var saved_seed := Game.world_seed
	Game.world_seed = 20261204
	Game.zone_states = {}
	# Le camp (feu, survivant, tente, voiture) est composé à la main : l'habillage l'évite.
	_zone = ZoneBuilder.build("forest", [[Vector3(0, 0, -4), 12.5]])
	Game.zone_states = saved_states
	Game.world_seed = saved_seed
	add_child(_zone)
	_center = _zone.spawn_point + Vector3(0, 0, -4)
	_build_camp()
	_build_mist()
	# Silhouettes d'infectés qui errent dans la brume.
	for i in 4:
		var z := HumanoidModel.new()
		z.style = HumanoidModel.Style.ZOMBIE
		z.skin_color = Color("6f7a62")
		z.shirt_color = Color(["4d4a3f", "5e2f2a", "3e4a32", "4a4a48"][i])
		z.body_id = CharacterBodies.pick("walker", i * 2 + 1)
		z.cloth_tint = Vector2(0.45, 0.35)
		z.grime = 0.8
		z.blood = 0.5
		z.hunch = 16.0
		z.limp = 0.4
		add_child(z)
		var angle := -0.9 + i * 0.55
		var radius := 15.0 + i * 2.5
		z.position = _center + Vector3(sin(angle) * radius, 0, -cos(angle) * radius)
		_walkers.append([z, angle, radius, 0.012 + i * 0.004])
	_camera = Camera3D.new()
	_camera.fov = 40
	_camera.far = 300
	add_child(_camera)
	_update_camera(0.0)


func _prop(id: String, offset: Vector3, yaw: float = 0.0, s: float = 1.0) -> Node3D:
	var n := ModelFactory.instantiate(id)
	n.position = _center + offset
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	add_child(n)
	return n


func _build_camp() -> void:
	_prop("campfire", Vector3.ZERO)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color("ff8c3c")
	_fire_light.omni_range = 11.0
	_fire_light.omni_attenuation = 1.4
	_fire_light.light_energy = 2.8
	_fire_light.shadow_enabled = Settings.graphics("shadows") >= 2
	_fire_light.position = _center + Vector3(0, 0.7, 0)
	add_child(_fire_light)
	var flames := Effects.make_fire(1.1)
	flames.position = _center + Vector3(0, 0.2, 0)
	add_child(flames)
	var smoke := Effects.make_smoke(Color(0.2, 0.21, 0.23), 9.0)
	smoke.position = _center + Vector3(0, 0.6, 0)
	add_child(smoke)
	# Le survivant, assis sur une souche de l'autre côté du feu, se réchauffe les mains.
	# En face, une seconde souche reste vide.
	var seat := Vector3(-1.6, 0, -0.75)
	_prop("stump", seat + Vector3(0, -0.08, 0.05), 0.3, 0.85)
	var survivor := HumanoidModel.new()
	survivor.body_id = CharacterBodies.pick("player")
	survivor.shirt_color = Color("4a4234")
	survivor.pants_color = Color("34362f")
	survivor.grime = 0.4
	survivor.sitting = true
	survivor.set_equipment("wool_hat", "leather_jacket", "", "")
	add_child(survivor)
	survivor.position = _center + seat
	survivor.rotation.y = atan2(seat.x, seat.z)
	_prop("stump", Vector3(1.35, -0.08, -0.6), 1.2, 0.85)
	# Bivouac : tente, sac posé, bois ramassé, bidon ; une épave calcinée dans la brume.
	_prop("tent", Vector3(1.4, 0, -3.6), 0.35)
	_prop("bag", Vector3(-2.25, 0, -0.2), 0.9)
	_prop("branches", Vector3(0.95, 0, 0.95), 0.6)
	_prop("barrel", Vector3(-2.9, 0, -2.6), 0.3)
	_prop("car_burnt", Vector3(-2.4, 0, -11.0), 0.55)
	# Cendre qui tombe doucement autour du camp.
	var ash := Atmosphere.motes("ash", Vector3(9, 3, 9), 90, Color(0.78, 0.8, 0.84, 0.55))
	ash.position = _center + Vector3(0, 2.5, 0)
	add_child(ash)


## Nappes de brume froide derrière le camp et au ras du sol : profondeur et mystère.
func _build_mist() -> void:
	var look := BiomeLook.menu()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	for i in look.fog_banks:
		var a := -1.1 + i * (2.0 / maxf(look.fog_banks - 1, 1)) + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(9.0, 22.0)
		var bank := Atmosphere.fog_bank(Vector2(rng.randf_range(12.0, 20.0), rng.randf_range(3.5, 5.5)), look.fog_bank_color, rng.randf_range(0.28, 0.42))
		bank.position = _center + Vector3(sin(a) * r, -0.4, -cos(a) * r)
		add_child(bank)
	for p in [Vector3(-5, 0.25, -6), Vector3(6, 0.3, -9), Vector3(0, 0.2, -16)]:
		var flat := Atmosphere.fog_bank(Vector2(16, 12), look.fog_bank_color, 0.3, false)
		flat.position = _center + p
		add_child(flat)


func _process(delta: float) -> void:
	_time += delta
	_update_camera(delta)
	var flick := sin(_time * 11.0) * 0.25 + sin(_time * 23.0) * 0.15 + sin(_time * 3.1) * 0.12
	if _fire_light:
		_fire_light.light_energy = 2.6 + flick
	if _glow:
		_glow.self_modulate.a = 0.85 + flick * 0.25
	_ember_t -= delta
	if _ember_t <= 0.0 and _zone:
		_ember_t = 0.35
		Effects.burst(_zone.effects_root, _center + Vector3(0, 0.5, 0), "embers", 3)
	for w in _walkers:
		var z: HumanoidModel = w[0]
		w[1] += w[3] * delta
		var p := _center + Vector3(sin(w[1]) * w[2], 0, -cos(w[1]) * w[2])
		var v := (p - z.position) / maxf(delta, 0.001)
		z.position = p
		z.move_velocity = v
		if v.length() > 0.01:
			z.rotation.y = atan2(-v.x, -v.z)


## Caméra basse, à hauteur d'homme, qui respire lentement : le feu tient le tiers droit
## de l'image, la gauche reste sombre pour le menu.
func _update_camera(_delta: float) -> void:
	if _camera == null:
		return
	var a := 0.42 + sin(_time * 0.045) * 0.1
	var r := 7.4 + sin(_time * 0.07) * 0.35
	var pos := _center + Vector3(sin(a) * r, 1.75 + sin(_time * 0.11) * 0.12, cos(a) * r)
	_camera.position = pos
	var aim := Vector3(-1.9, 1.15, 0.2).lerp(Vector3(1.3, 1.05, -0.6), _frame)
	_camera.look_at(_center + aim.rotated(Vector3.UP, a - 0.42))


## Recadrage en douceur quand un panneau s'ouvre ou se ferme.
func _reframe(to: float) -> void:
	if _frame_tween:
		_frame_tween.kill()
	_frame_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_frame_tween.tween_property(self, "_frame", to, 1.1)


# --- Interface ---------------------------------------------------------------------------

func _gradient_rect(colors: Array, from: Vector2, to: Vector2, radial: bool = false) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, colors[0])
	for i in range(1, colors.size() - 1):
		grad.add_point(float(i) / (colors.size() - 1), colors[i])
	grad.set_color(grad.get_point_count() - 1, colors[colors.size() - 1])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = from
	gt.fill_to = to
	gt.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	gt.width = 256
	gt.height = 256 if radial else 4
	var r := TextureRect.new()
	r.texture = gt
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui = Control.new()
	_ui.theme = UITheme.theme
	layer.add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Vignette d'objectif, puis assombrissement à gauche pour la lisibilité du menu.
	var vignette := _gradient_rect([Color(0, 0, 0, 0), Color(0, 0, 0, 0.05), Color(0.0, 0.01, 0.02, 0.6)], Vector2(0.5, 0.5), Vector2(1.08, 1.0), true)
	_ui.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := _gradient_rect([Color(0.01, 0.012, 0.012, 0.9), Color(0.01, 0.012, 0.012, 0.62), Color(0, 0, 0, 0)], Vector2(0, 0), Vector2(1, 0))
	_ui.add_child(shade)
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.6
	_ui.add_child(_build_ash())

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	_ui.add_child(left)
	left.anchor_bottom = 1.0
	left.offset_left = 116
	left.offset_top = 104
	left.offset_right = 116 + 620
	left.offset_bottom = -52
	left.add_child(_build_logo())
	_tagline_box = VBoxContainer.new()
	_tagline_box.add_theme_constant_override("separation", 10)
	left.add_child(_tagline_box)
	var chron := HBoxContainer.new()
	chron.add_theme_constant_override("separation", 14)
	_tagline_box.add_child(chron)
	for i in 2:
		var line := ColorRect.new()
		line.color = Color(UITheme.BRASS, 0.55)
		line.custom_minimum_size = Vector2(46 if i == 0 else 120, 1)
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chron.add_child(line)
		if i == 0:
			var ct := UITheme.label("CHRONIQUES DE MORNEVAL", "CapsLabel")
			ct.add_theme_font_size_override("font_size", 19)
			ct.add_theme_constant_override("outline_size", 0)
			ct.add_theme_color_override("font_color", UITheme.BRASS)
			chron.add_child(ct)
	var subtitle := UITheme.label("Ce qui reste du monde vous appartient… si vous survivez.", "NoteLabel")
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(UITheme.TEXT_DIM, 0.9))
	_tagline_box.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 54)
	left.add_child(gap)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 4)
	left.add_child(_menu)
	_continue_button = _menu_button("Continuer", _on_continue)
	_continue_info = UITheme.label("", "SmallLabel")
	_continue_info.add_theme_color_override("font_color", Color(UITheme.BRASS, 0.95))
	_continue_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_button.add_child(_continue_info)
	_continue_info.anchor_top = 1.0
	_continue_info.anchor_bottom = 1.0
	_continue_info.offset_top = -34
	_continue_info.offset_bottom = -10
	_continue_info.offset_left = 26
	_continue_info.offset_right = 600
	for st in ["hover", "pressed", "hover_pressed"]:
		var sb := (_continue_button.get_theme_stylebox(st) as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.content_margin_bottom += 26.0
		_continue_button.add_theme_stylebox_override(st, sb)
	var cn := (_continue_button.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
	cn.content_margin_bottom += 26.0
	_continue_button.add_theme_stylebox_override("normal", cn)
	_continue_button.mouse_entered.connect(func() -> void: _continue_info.offset_left = 34)
	_continue_button.mouse_exited.connect(func() -> void: _continue_info.offset_left = 26)
	_menu_button("Nouvelle partie", _show_new_game)
	_menu_button("Charger une partie", _show_load)
	_menu_button("Rejoindre une partie", _show_join)
	_menu_button("Paramètres", _show_settings)
	if not OS.has_feature("web"):
		_menu_button("Quitter", _on_quit)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(filler)
	_footer = _build_footer()
	_ui.add_child(_footer)
	_refresh_continue()
	_build_side()

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Net.join_result.connect(_on_join_result)
	# Retour au menu après une session interrompue (hôte parti, connexion perdue).
	if Net.last_message != "":
		_show_join()
		_set_join_status(Net.last_message, "bad")
		Net.last_message = ""


## Logo « CENDRES » : capitales pochoir couleur os, rongées de cendre et chauffées
## par une lueur de braise qui palpite sous les lettres.
func _build_logo() -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(620, 150)
	_glow = _gradient_rect([Color(1.0, 0.52, 0.18, 0.5), Color(0.9, 0.36, 0.1, 0.2), Color(0.6, 0.2, 0.05, 0.0)], Vector2(0.5, 0.5), Vector2(1.0, 0.5), true)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	box.add_child(_glow)
	_glow.position = Vector2(-110, 44)
	_glow.size = Vector2(820, 210)
	var logo := UITheme.label("CENDRES", "TitleLabel")
	logo.add_theme_font_override("font", UITheme.font_logo)
	logo.add_theme_font_size_override("font_size", 150)
	logo.add_theme_constant_override("outline_size", 0)
	logo.add_theme_constant_override("line_spacing", 0)
	_logo_mat = ShaderMaterial.new()
	_logo_mat.shader = LOGO_SHADER
	logo.material = _logo_mat
	box.add_child(logo)
	logo.position = Vector2(-6, -18)
	logo.resized.connect(func() -> void: _logo_mat.set_shader_parameter("size", logo.size))
	_logo_mat.set_shader_parameter("size", Vector2(620, 180))
	return box


func _build_footer() -> Control:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 18)
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.anchor_right = 1.0
	foot.offset_left = 116
	foot.offset_right = -64
	foot.offset_top = -50
	foot.offset_bottom = -22
	var version := UITheme.label("Version 0.1%s  ·  Godot %s" % [_build_label(), Engine.get_version_info()["string"]], "SmallLabel")
	version.modulate = Color(1, 1, 1, 0.5)
	foot.add_child(version)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fill)
	var coop := UITheme.label("SOLO OU COOPÉRATION JUSQU'À 4 SURVIVANTS", "CapsLabel")
	coop.add_theme_font_size_override("font_size", 15)
	coop.add_theme_color_override("font_color", Color(UITheme.TEXT_DIM, 0.75))
	foot.add_child(coop)
	return foot


func _build_side() -> void:
	_side = PanelContainer.new()
	_side.visible = false
	_ui.add_child(_side)
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_top = 0.5
	_side.anchor_bottom = 0.5
	_side.offset_left = -860
	_side.offset_right = -110
	# Contenu plus large que prévu (paramètres) : le panneau s'élargit vers la gauche.
	_side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_side.offset_top = -400
	_side.offset_bottom = 400
	UITheme.add_corner_frame(_side, UITheme.ACCENT_DIM, 18.0, 3.0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_side.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	_side_title = UITheme.label("", "ScreenTitleLabel")
	_side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_side_title)
	var esc := UITheme.keycap(Settings.action_label("pause"), 14)
	esc.modulate.a = 0.75
	esc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(esc)
	var close := UITheme.button("Fermer")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_close_side)
	head.add_child(close)
	v.add_child(UITheme.separator())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_side_body = VBoxContainer.new()
	_side_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_side_body)


func _menu_button(text: String, cb: Callable) -> Button:
	var b := UITheme.button(text, "MenuButtonLarge")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(460, 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	_menu.add_child(b)
	return b


func _refresh_continue() -> void:
	var slot := SaveSystem.latest_slot()
	_continue_button.visible = slot > 0
	if slot > 0:
		var m := SaveSystem.slot_meta(slot)
		_continue_info.text = "%s  ·  %s  ·  %s" % [str(m.get("name", "Survivant")), str(m.get("time", "Jour %d" % int(m.get("day", 1)))).replace(" — ", ", "), str(m.get("zone", ""))]


func _open_side(title_text: String) -> void:
	for c in _side_body.get_children():
		c.queue_free()
	_side_title.text = title_text
	if not _side.visible:
		if _side_tween:
			_side_tween.kill()
		_side.modulate.a = 0.0
		var base := -110.0
		_side.offset_right = base + 40.0
		_side.offset_left = -860.0 + 40.0
		_side_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_side_tween.tween_property(_side, "modulate:a", 1.0, 0.2)
		_side_tween.tween_property(_side, "offset_right", base, 0.25)
		_side_tween.tween_property(_side, "offset_left", -860.0, 0.25)
		_reframe(1.0)
	_side.visible = true
	Audio.ui("ui_open")


func _close_side() -> void:
	# Fermer « Rejoindre » abandonne une connexion en préparation.
	if Net.is_guest() and not Game.active:
		Net.leave()
	if _side.visible:
		_side.visible = false
		_reframe(0.0)
		Audio.ui("ui_close")
		_refresh_continue()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_side()
		get_viewport().set_input_as_handled()


# --- Nouvelle partie -------------------------------------------------------------------------

func _show_new_game() -> void:
	_open_side("Nouvelle partie")
	_side_body.add_child(UITheme.section("NOM DU SURVIVANT"))
	_name_edit = LineEdit.new()
	_name_edit.text = "Survivant"
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(0, 48)
	_side_body.add_child(_name_edit)
	_side_body.add_child(UITheme.section("MODE DE JEU"))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 12)
	_side_body.add_child(modes)
	_mode_cards.clear()
	for id in MODES:
		var card := Button.new()
		card.toggle_mode = true
		card.custom_minimum_size = Vector2(0, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE
		var cv := VBoxContainer.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
		card.add_child(cv)
		var ct := UITheme.label(MODES[id]["name"], "HeaderLabel")
		ct.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ct)
		var cd := UITheme.label(MODES[id]["desc"], "SmallLabel")
		cd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(cd)
		card.pressed.connect(_select_mode.bind(id))
		modes.add_child(card)
		_mode_cards[id] = card
	_side_body.add_child(UITheme.section("EMPLACEMENT DE SAUVEGARDE"))
	_slot_buttons.clear()
	_new_slot = -1
	for s in range(1, SaveSystem.SLOT_COUNT + 1):
		var b := UITheme.button("")
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 52)
		b.text = "Emplacement %d  —  %s" % [s, _slot_summary(s)]
		b.pressed.connect(_select_slot.bind(s))
		_side_body.add_child(b)
		_slot_buttons.append(b)
		if _new_slot < 0 and not SaveSystem.has_save(s):
			_new_slot = s
	if _new_slot < 0:
		_new_slot = 1
	_new_warning = UITheme.label("", "SmallLabel")
	_new_warning.add_theme_color_override("font_color", UITheme.WARN)
	_new_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(_new_warning)
	var start := UITheme.button("Commencer la partie", "AccentButton")
	start.custom_minimum_size = Vector2(0, 58)
	start.pressed.connect(_start_new_game)
	_side_body.add_child(start)
	_select_mode(_new_mode)
	_select_slot(_new_slot)


func _select_mode(id: String) -> void:
	_new_mode = id
	for k in _mode_cards:
		(_mode_cards[k] as Button).set_pressed_no_signal(k == id)


func _select_slot(s: int) -> void:
	_new_slot = s
	for i in _slot_buttons.size():
		(_slot_buttons[i] as Button).set_pressed_no_signal(i + 1 == s)
	_new_warning.text = "Attention : la sauvegarde existante de cet emplacement sera remplacée." if SaveSystem.has_save(s) else ""


func _slot_summary(s: int) -> String:
	if not SaveSystem.has_save(s):
		return "libre"
	var m := SaveSystem.slot_meta(s)
	if m.is_empty():
		return "sauvegarde illisible"
	return "%s, niv. %d, jour %d (%s)" % [str(m.get("name", "?")), int(m.get("level", 1)), int(m.get("day", 1)), MODES.get(str(m.get("mode", "survival")), MODES["survival"])["name"]]


func _start_new_game() -> void:
	if _busy:
		return
	var player_name := _name_edit.text.strip_edges()
	if player_name == "":
		player_name = "Survivant"
	SaveSystem.delete_save(_new_slot)
	Game.new_game(_new_slot, _new_mode, player_name)
	_launch()


# --- Chargement ------------------------------------------------------------------------------

func _show_load() -> void:
	_open_side("Charger une partie")
	var latest := SaveSystem.latest_slot()
	for s in range(1, SaveSystem.SLOT_COUNT + 1):
		_side_body.add_child(_save_card(s, s == latest))


## Carte d'une sauvegarde : numéro d'emplacement, survivant, lieu et jour, progression,
## puis les actions. Un emplacement libre propose d'y commencer une partie.
func _save_card(s: int, latest: bool) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.tex_box("slot", 10.0, 16.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	card.add_child(h)
	var num := UITheme.label("%02d" % s, "TitleLabel")
	num.add_theme_font_size_override("font_size", 46)
	num.add_theme_constant_override("outline_size", 0)
	num.custom_minimum_size = Vector2(62, 0)
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(num)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(1, 0)
	bar.color = Color(UITheme.BORDER_LIGHT, 0.6)
	h.add_child(bar)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	h.add_child(info)
	if not SaveSystem.has_save(s):
		num.add_theme_color_override("font_color", Color(UITheme.TEXT_DARK, 0.7))
		info.add_child(UITheme.label("Emplacement libre", "HeaderLabel"))
		var hint := UITheme.label("Une nouvelle histoire peut commencer ici.", "NoteLabel")
		hint.add_theme_color_override("font_color", UITheme.TEXT_DARK)
		info.add_child(hint)
		var here := UITheme.button("Commencer ici")
		here.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		here.pressed.connect(func() -> void:
			_show_new_game()
			_select_slot(s))
		h.add_child(here)
		return card
	var m := SaveSystem.slot_meta(s)
	num.add_theme_color_override("font_color", UITheme.ACCENT if latest else UITheme.TEXT_DIM)
	if m.is_empty():
		info.add_child(UITheme.label("Sauvegarde illisible", "HeaderLabel"))
		info.add_child(UITheme.label("Ce fichier est abîmé : il ne peut pas être chargé.", "SmallLabel"))
	else:
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		info.add_child(top)
		top.add_child(UITheme.label(str(m.get("name", "Survivant")), "HeaderLabel"))
		var mode_id := str(m.get("mode", "survival"))
		var badge := _badge(MODES.get(mode_id, MODES["survival"])["name"].to_upper(), UITheme.BAD if mode_id == "hardcore" else UITheme.BRASS)
		top.add_child(badge)
		if latest:
			top.add_child(_badge("DERNIÈRE PARTIE", UITheme.ACCENT))
		var where := UITheme.label("%s  ·  %s" % [str(m.get("zone", "")), str(m.get("time", "")).replace(" — ", ", ")], "")
		where.add_theme_color_override("font_color", UITheme.TEXT)
		info.add_child(where)
		var saved := UITheme.format_date(str(m.get("saved_at", "")))
		var stats := UITheme.label("Niveau %d  ·  %s de jeu  ·  enregistrée le %s" % [int(m.get("level", 1)), _format_time(float(m.get("play_time", 0.0))), saved], "SmallLabel")
		info.add_child(stats)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(actions)
	if not m.is_empty():
		var load_b := UITheme.button("Charger", "AccentButton")
		load_b.custom_minimum_size = Vector2(150, 0)
		load_b.pressed.connect(_load_slot.bind(s))
		actions.add_child(load_b)
	var del := UITheme.button("Supprimer")
	del.custom_minimum_size = Vector2(150, 0)
	del.add_theme_font_size_override("font_size", 16)
	del.pressed.connect(_delete_slot.bind(s, del))
	actions.add_child(del)
	return card


## Petite étiquette en capitales (mode de jeu, dernière partie).
func _badge(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UITheme.flat_box(Color(col, 0.12), Color(col, 0.55), 1, 1, 0.0)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UITheme.label(text, "CapsLabel")
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	return p


func _format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	return "%d h %02d" % [minutes / 60, minutes % 60]


func _load_slot(s: int) -> void:
	if _busy:
		return
	if not SaveSystem.load_game(s):
		Audio.ui("ui_error")
		return
	_launch()


func _delete_slot(s: int, button: Button) -> void:
	if button.text != "Confirmer ?":
		button.text = "Confirmer ?"
		return
	SaveSystem.delete_save(s)
	Audio.ui("ui_drop")
	_show_load()


func _on_continue() -> void:
	var s := SaveSystem.latest_slot()
	if s > 0:
		_load_slot(s)


# --- Rejoindre une partie (multijoueur) ------------------------------------------------------------

func _join_text(t: String, variation: String = "") -> Label:
	var l := UITheme.label(t, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(l)
	return l


func _show_join() -> void:
	if Net.is_active():
		Net.leave()
	_join_busy = false
	_open_side("Rejoindre une partie")
	_join_text("Rejoignez la partie d'un ami avec votre survivant coop. Votre ami ouvre sa partie depuis le menu Pause > Multijoueur (touche %s) et vous envoie un code d'invitation." % Settings.action_label("multiplayer"), "SmallLabel")
	_side_body.add_child(UITheme.section("VOTRE SURVIVANT COOP"))
	var saved := SaveSystem.load_coop_character()
	_join_name = LineEdit.new()
	_join_name.max_length = 16
	_join_name.custom_minimum_size = Vector2(0, 46)
	_join_name.text = str(saved.get("name", "Survivant"))
	_side_body.add_child(_join_name)
	if saved.is_empty():
		_join_text("Nouveau survivant : il commence avec l'équipement de départ et sera enregistré sur cet appareil.", "SmallLabel")
	else:
		_join_text("Niveau %d  ·  enregistré le %s. Il garde son inventaire et sa progression d'une partie à l'autre." % [int(saved.get("level", 1)), UITheme.format_date(str(saved.get("saved_at", "")))], "SmallLabel")

	_side_body.add_child(UITheme.section("PAR CODE D'INVITATION"))
	if Net.webrtc_available():
		_join_text("1. Collez le code d'invitation reçu de l'hôte :", "SmallLabel")
		_join_invite = TextEdit.new()
		_join_invite.custom_minimum_size = Vector2(0, 90)
		_join_invite.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_join_invite.placeholder_text = "CENDRES-…"
		_side_body.add_child(_join_invite)
		var prep := UITheme.button("Préparer mon code de réponse", "AccentButton")
		prep.custom_minimum_size = Vector2(0, 50)
		prep.pressed.connect(_prepare_answer.bind(prep))
		_side_body.add_child(prep)
		_join_text("2. Renvoyez ce code de réponse à l'hôte ; la partie se lance dès qu'il l'a validé :", "SmallLabel")
		_join_answer = TextEdit.new()
		_join_answer.custom_minimum_size = Vector2(0, 90)
		_join_answer.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_join_answer.editable = false
		_join_answer.placeholder_text = "Le code de réponse apparaîtra ici."
		_side_body.add_child(_join_answer)
		var copy := UITheme.button("Copier le code de réponse")
		copy.pressed.connect(func() -> void:
			if _join_answer.text != "":
				DisplayServer.clipboard_set(_join_answer.text)
				_set_join_status("Code de réponse copié. Envoyez-le à l'hôte, puis patientez ici.", "good"))
		_side_body.add_child(copy)
	else:
		_join_text("Les codes d'invitation fonctionnent dans la version navigateur du jeu (lien sur la page GitHub du projet). Sur PC, rejoignez par adresse IP.", "NoteLabel")

	if Net.enet_available():
		_side_body.add_child(UITheme.section("PAR ADRESSE IP"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_side_body.add_child(row)
		_join_ip = LineEdit.new()
		_join_ip.placeholder_text = "ex. 192.168.1.20  (port %d par défaut)" % Net.PORT
		_join_ip.custom_minimum_size = Vector2(0, 46)
		_join_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_join_ip.text_submitted.connect(func(_t: String) -> void: _join_by_ip())
		row.add_child(_join_ip)
		var go := UITheme.button("Se connecter", "AccentButton")
		go.pressed.connect(_join_by_ip)
		row.add_child(go)
	_join_status = UITheme.label("", "SmallLabel")
	_join_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(_join_status)


func _set_join_status(t: String, kind: String) -> void:
	if not is_instance_valid(_join_status):
		return
	_join_status.text = t
	match kind:
		"good":
			_join_status.add_theme_color_override("font_color", UITheme.GOOD)
		"bad":
			_join_status.add_theme_color_override("font_color", UITheme.BAD)
		_:
			_join_status.remove_theme_color_override("font_color")


func _prepare_answer(button: Button) -> void:
	if _join_busy:
		return
	_join_busy = true
	button.disabled = true
	_set_join_status("Lecture de l'invitation et recherche des adresses réseau…", "")
	var res: Dictionary = await Net.join_webrtc(_join_invite.text, _join_name.text)
	_join_busy = false
	if not is_instance_valid(button):
		return
	button.disabled = false
	if res.has("error"):
		_set_join_status(str(res["error"]), "bad")
		Audio.ui("ui_error")
		return
	_join_answer.text = str(res["code"])
	DisplayServer.clipboard_set(_join_answer.text)
	var host_name := str(res.get("host", ""))
	_set_join_status("Code de réponse copié dans le presse-papiers. Envoyez-le à %s, puis patientez : la partie se lancera automatiquement." % (host_name if host_name != "" else "l'hôte"), "good")


func _join_by_ip() -> void:
	if _join_ip == null or _join_busy:
		return
	var err := Net.join_enet(_join_ip.text, _join_name.text)
	if err != "":
		_set_join_status(err, "bad")
		Audio.ui("ui_error")
		return
	_set_join_status("Connexion à %s…" % _join_ip.text.strip_edges(), "")


func _on_join_result(ok: bool, message: String) -> void:
	if ok:
		_set_join_status("Connecté ! Chargement de la partie…", "good")
		_busy = true
		Audio.stop_music(0.6)
	else:
		_set_join_status(message, "bad")
		Audio.ui("ui_error")


# --- Paramètres / quitter ----------------------------------------------------------------------

func _show_settings() -> void:
	_open_side("Paramètres")
	_side_body.add_child(SettingsPanel.new())


func _on_quit() -> void:
	if _busy:
		return
	_busy = true
	Audio.stop_music(0.6)
	await _fade_to(1.0, 0.6)
	get_tree().quit()


func _launch() -> void:
	_busy = true
	Audio.ui("ui_click")
	Audio.stop_music(1.0)
	await _fade_to(1.0, 0.7)
	get_tree().change_scene_to_file(GAME_SCENE)


func _fade_to(alpha: float, duration: float) -> void:
	if _fade == null:
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, duration)
	await tw.finished


## Version en ligne : date et identifiant de la mise à jour, inscrits dans la page
## par tools/web_release.py (vide ailleurs).
func _build_label() -> String:
	if not OS.has_feature("web"):
		return ""
	var b: Variant = JavaScriptBridge.eval("window.CENDRES_BUILD || ''", true)
	return "  ·  %s" % str(b) if b is String and str(b) != "" else ""
