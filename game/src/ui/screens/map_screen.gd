class_name MapScreen
extends UIScreen
## Carte du monde : zones, conditions d'accès, dangers, ressources et coût du
## voyage (temps, faim, soif, énergie). Voyager recharge la zone choisie.

const MAP_SIZE := Vector2(940, 640)
const BIOME_ICON := {
	"forest": "Forêt", "quarry": "Carrière", "town": "Ville", "industrial": "Industrie",
	"military": "Militaire", "toxic": "Contaminé",
}

var _map: Control
var _info: VBoxContainer
var _selected := ""
var _hover := ""
var _time := 0.0
## Fond de carte, identique pour toute la session : généré une fois, pendant l'écran
## noir du chargement (voir background()), et non à la première ouverture.
static var _bg: Texture2D


func _init() -> void:
	super._init()
	screen_id = "map"
	title = "Carte de la région"


func build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "InsetPanel"
	row.add_child(frame)
	_map = Control.new()
	_map.custom_minimum_size = MAP_SIZE
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_map_input)
	frame.add_child(_map)
	var side := PanelContainer.new()
	side.theme_type_variation = "InsetPanel"
	side.custom_minimum_size = Vector2(440, 0)
	row.add_child(side)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 8)
	side.add_child(_info)


func on_open() -> void:
	background()
	_selected = Game.current_zone
	_show_info()
	_map.queue_redraw()


func _process(delta: float) -> void:
	if visible:
		_time += delta
		_map.queue_redraw()


func _zone_point(id: String) -> Vector2:
	var p: Array = Database.get_zone(id).get("map_pos", [0.5, 0.5])
	return Vector2(float(p[0]), float(p[1])) * MAP_SIZE


func _links() -> Array:
	# Chaque zone est reliée à ses deux voisines les plus proches.
	var out: Array = []
	for a in Database.zone_order:
		var others: Array = Database.zone_order.filter(func(b: String) -> bool: return b != a)
		others.sort_custom(func(x: String, y: String) -> bool: return _zone_point(a).distance_to(_zone_point(x)) < _zone_point(a).distance_to(_zone_point(y)))
		for b in others.slice(0, 2):
			var key := [a, b] if a < b else [b, a]
			if not out.has(key):
				out.append(key)
	return out


func _draw_map() -> void:
	_map.draw_texture_rect(background(), Rect2(Vector2.ZERO, MAP_SIZE), false)
	var font := UITheme.font_semibold
	for l in _links():
		var a := _zone_point(l[0])
		var b := _zone_point(l[1])
		var mid := (a + b) * 0.5 + (b - a).orthogonal().normalized() * 18.0
		var pts := PackedVector2Array()
		for k in 21:
			var t := k / 20.0
			pts.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
		for k in range(0, pts.size() - 1, 2):
			_map.draw_line(pts[k], pts[k + 1], Color(0.25, 0.2, 0.14, 0.8), 3.0, true)
	var here := _zone_point(Game.current_zone)
	if _selected != "" and _selected != Game.current_zone:
		var to := _zone_point(_selected)
		_map.draw_dashed_line(here, to, Color(UITheme.ACCENT, 0.9), 3.0, 10.0)
	for id in Database.zone_order:
		var z := Database.get_zone(id)
		var p := _zone_point(id)
		var discovered := Game.is_zone_discovered(id)
		var blocked := Game.zone_block_reason(id) != ""
		var r := 15.0 + float(z.get("difficulty", 0)) * 1.5
		var col := Color("5e4a2c")
		if id == Game.HOME_ZONE:
			col = Color("6a7a3a")
		elif blocked:
			col = Color("4a2a24")
		_map.draw_circle(p + Vector2(2, 3), r + 3, Color(0, 0, 0, 0.35))
		_map.draw_circle(p, r + 3, Color("1a140e"))
		_map.draw_circle(p, r, col)
		if id == _hover or id == _selected:
			_map.draw_arc(p, r + 7, 0, TAU, 40, UITheme.ACCENT, 2.5, true)
		if id == Game.current_zone:
			var pulse := 0.5 + 0.5 * sin(_time * 3.0)
			_map.draw_arc(p, r + 12 + pulse * 5, 0, TAU, 48, Color(UITheme.ACCENT, 0.4 + 0.4 * (1.0 - pulse)), 2.0, true)
		if blocked:
			var lock := UITheme.ui_icon("lock")
			_map.draw_texture_rect(lock, Rect2(p - Vector2(11, 11), Vector2(22, 22)), false)
		else:
			# Difficulté : petits crans
			for k in int(z.get("difficulty", 0)):
				var a := -PI * 0.5 + (k - (float(z.get("difficulty", 0)) - 1) * 0.5) * 0.45
				_map.draw_circle(p + Vector2(cos(a), sin(a)) * (r * 0.55), 2.5, Color("d8c8a0"))
		if Game.player.rumors.has(id):
			# Cache signalée par un carnet : croix rouge à côté du cercle.
			var x := p + Vector2(r + 6, -r - 2)
			_map.draw_line(x + Vector2(-7, -7), x + Vector2(7, 7), Color("8a1a12"), 4.0, true)
			_map.draw_line(x + Vector2(-7, 7), x + Vector2(7, -7), Color("8a1a12"), 4.0, true)
		var label := str(z.get("name", id)) if discovered or id == Game.HOME_ZONE else "Zone inconnue"
		var fs := 19
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lp := p + Vector2(-w * 0.5, r + 24)
		_map.draw_string_outline(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.85, 0.78, 0.62, 0.9))
		_map.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("1e1810"))
	# Repère « vous êtes ici »
	var you := "VOUS ÊTES ICI"
	var yw := UITheme.font_bold.get_string_size(you, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_map.draw_string(UITheme.font_bold, here + Vector2(-yw * 0.5, -30), you, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("7a2a1a"))
	# Rose des vents
	var c := Vector2(MAP_SIZE.x - 60, 60)
	_map.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -34), c + Vector2(8, 0), c + Vector2(0, 34), c + Vector2(-8, 0)]), Color("3a2a1a"))
	_map.draw_colored_polygon(PackedVector2Array([c + Vector2(-34, 0), c + Vector2(0, -8), c + Vector2(34, 0), c + Vector2(0, 8)]), Color("5a4a34"))
	_map.draw_string(UITheme.font_bold, c + Vector2(-6, -40), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("2a1e12"))


func _zone_at(pos: Vector2) -> String:
	for id in Database.zone_order:
		if _zone_point(id).distance_to(pos) < 26.0:
			return id
	return ""


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _zone_at(event.position)
		if h != _hover:
			_hover = h
			if h != "":
				Audio.ui("ui_hover")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := _zone_at(event.position)
		if id != "":
			_selected = id
			Audio.ui("ui_click")
			_show_info()
			if event.double_click and id != Game.current_zone and Game.zone_block_reason(id) == "":
				_travel()


func _show_info() -> void:
	for c in _info.get_children():
		c.queue_free()
	if _selected == "":
		return
	var z := Database.get_zone(_selected)
	var discovered := Game.is_zone_discovered(_selected) or _selected == Game.HOME_ZONE
	_info.add_child(UITheme.label(str(z.get("name", _selected)) if discovered else "Zone inconnue", "HeaderLabel"))
	var sub := "%s  ·  Danger %s" % [BIOME_ICON.get(str(z.get("biome", "")), ""), "%d / 5" % int(z.get("difficulty", 0))]
	var sl := UITheme.label(sub, "AccentLabel")
	_info.add_child(sl)
	var desc := UITheme.label(str(z.get("description", "")), "NoteLabel")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(400, 0)
	_info.add_child(desc)
	_info.add_child(UITheme.separator())
	var lvl := int(z.get("level", 1))
	var lvl_ok := Game.player.progression.level >= lvl
	var ll := UITheme.label("Niveau recommandé : %d" % lvl)
	ll.add_theme_color_override("font_color", UITheme.TEXT if lvl_ok else UITheme.BAD)
	_info.add_child(ll)
	for req in z.get("requires", []):
		var rl := UITheme.label("Équipement requis : %s" % Database.item_name(str(req)))
		rl.add_theme_color_override("font_color", UITheme.WARN)
		_info.add_child(rl)
	if discovered:
		var res_names: Array = []
		for r in z.get("resources", []):
			var rd := Database.get_resource_def(str(r.get("id", "")))
			var n := str(rd.get("name", r.get("id", "")))
			if not res_names.has(n):
				res_names.append(n)
		var rl := UITheme.label("Ressources : " + ", ".join(res_names.slice(0, 7)), "SmallLabel")
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.custom_minimum_size = Vector2(400, 0)
		_info.add_child(rl)
		var threats: Array = []
		for e in z.get("enemies", []):
			var n := str(Database.get_enemy(str(e["id"])).get("name", e["id"]))
			if not threats.has(n):
				threats.append(n)
		var tl := UITheme.label("Menaces : " + (", ".join(threats) if not threats.is_empty() else "aucune connue"), "SmallLabel")
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size = Vector2(400, 0)
		_info.add_child(tl)
	if Game.player.rumors.has(_selected):
		var dir := Exploration.direction(_selected)
		var cl := UITheme.label("Cache signalée : %s" % (dir + " de la zone" if dir != "" else "emplacement à découvrir sur place"), "AccentLabel")
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.custom_minimum_size = Vector2(400, 0)
		_info.add_child(cl)
	_info.add_child(UITheme.separator())
	if _selected == Game.current_zone:
		_info.add_child(UITheme.label("Vous êtes ici.", "AccentLabel"))
		return
	var cost := Game.travel_cost(_selected)
	_info.add_child(UITheme.label("VOYAGE", "SubHeaderLabel"))
	_info.add_child(UITheme.label("Durée : %d h %02d" % [int(cost["minutes"]) / 60, int(cost["minutes"]) % 60]))
	var st := Game.player.stats
	var costs := HBoxContainer.new()
	costs.add_theme_constant_override("separation", 16)
	for k in [["hunger", "stat_hunger", st.hunger], ["thirst", "stat_thirst", st.thirst], ["energy", "stat_energy", st.energy]]:
		var hb := HBoxContainer.new()
		hb.add_child(UITheme.icon_rect(UITheme.ui_icon(k[1]), 24))
		var l := UITheme.label("-%d" % int(cost[k[0]]))
		if float(k[2]) - float(cost[k[0]]) < 10.0:
			l.add_theme_color_override("font_color", UITheme.BAD)
		hb.add_child(l)
		costs.add_child(hb)
	_info.add_child(costs)
	var reason := Game.zone_block_reason(_selected)
	var go := UITheme.button("Partir", "AccentButton")
	go.custom_minimum_size = Vector2(220, 50)
	go.disabled = reason != ""
	go.pressed.connect(_travel)
	_info.add_child(go)
	if reason != "":
		var rl := UITheme.label(reason)
		rl.add_theme_color_override("font_color", UITheme.BAD)
		_info.add_child(rl)
	else:
		var hint := UITheme.label("Les zones se repeuplent avec le temps. Vos affaires restent où vous les avez laissées.", "SmallLabel")
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(400, 0)
		_info.add_child(hint)


func _travel() -> void:
	var target := _selected
	request_close()
	if Game.world and Game.world.has_method("travel"):
		Game.world.travel(target)


## Fond de carte « papier usé » (généré au premier appel).
static func background() -> Texture2D:
	if _bg == null:
		_bg = _make_background()
	return _bg


static func _make_background() -> Texture2D:
	# Demi-résolution (filtrée à l'affichage) : génération rapide.
	var w := int(MAP_SIZE.x / 2)
	var h := int(MAP_SIZE.y / 2)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.012
	n.fractal_octaves = 5
	var grain := FastNoiseLite.new()
	grain.seed = 12
	grain.frequency = 0.5
	# Carte d'état-major usée : papier kaki passé, relief olive, eau gris-bleu.
	var paper := Color("a89d7c")
	var land_dark := Color("7b7656")
	var water := Color("5d7176")
	for y in h:
		for x in w:
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var g := grain.get_noise_2d(x, y) * 0.04
			var c := paper.lerp(land_dark, smoothstep(0.45, 0.75, v))
			if v < 0.3:
				c = c.lerp(water, smoothstep(0.3, 0.22, v))
			# Courbes de niveau
			if absf(fmod(v * 12.0, 1.0) - 0.5) < 0.04:
				c = c.darkened(0.12)
			# Quadrillage kilométrique.
			if x % 40 == 0 or y % 40 == 0:
				c = c.darkened(0.08)
			var edge := minf(minf(x, w - x), minf(y, h - y)) / 30.0
			c = c.darkened(0.35 * (1.0 - clampf(edge, 0.0, 1.0)) + g)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)
