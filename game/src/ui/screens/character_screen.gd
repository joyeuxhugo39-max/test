class_name CharacterScreen
extends UIScreen
## Fiche du survivant : niveau, caractéristiques, état de santé, statistiques
## de partie et arbre de compétences (points gagnés à chaque niveau).

const BRANCHES := [["survival", "Survie"], ["combat", "Combat"], ["craft", "Artisanat"]]

var _left: VBoxContainer
var _skills: HBoxContainer
var _points_label: Label


func _init() -> void:
	super._init()
	screen_id = "character"
	title = "Personnage"


func build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	var lp := PanelContainer.new()
	lp.theme_type_variation = "InsetPanel"
	lp.custom_minimum_size = Vector2(380, 0)
	row.add_child(lp)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 6)
	lp.add_child(_left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var head := HBoxContainer.new()
	var sk := UITheme.label("COMPÉTENCES", "SubHeaderLabel")
	sk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sk)
	_points_label = UITheme.label("", "AccentLabel")
	head.add_child(_points_label)
	right.add_child(head)
	_skills = HBoxContainer.new()
	_skills.add_theme_constant_override("separation", 12)
	right.add_child(_skills)


func on_open() -> void:
	_refresh()


func _refresh() -> void:
	for c in _left.get_children():
		c.queue_free()
	for c in _skills.get_children():
		c.queue_free()
	var data := Game.player
	var prog := data.progression
	var st := data.stats
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 14)
	_left.add_child(id_row)
	id_row.add_child(_level_badge(prog.level, prog.xp_ratio()))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -2)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_row.add_child(names)
	names.add_child(UITheme.label(data.name, "HeaderLabel"))
	names.add_child(UITheme.label("Mode %s" % ("Survie" if Game.mode == "survival" else "Extrême"), "AccentLabel"))
	var xpl := UITheme.label("Expérience : %d / %d" % [prog.xp, prog.xp_to_next()] if prog.level < Progression.MAX_LEVEL else "Niveau maximal", "SmallLabel")
	names.add_child(xpl)
	_left.add_child(UITheme.separator())
	_left.add_child(UITheme.label("CARACTÉRISTIQUES", "SubHeaderLabel"))
	_line("Santé", "%d / %d" % [ceili(st.health), int(st.max_health)])
	_line("Endurance max", "%d" % int(st.max_stamina()))
	_line("Protection", "%d %%" % int(data.armor() * 100))
	_line("Charge", "%.1f / %.0f kg" % [data.carried_weight(), data.capacity()])
	_line("Emplacements", "%d" % data.inventory.size())
	_line("Faim / soif", "x%.2f / x%.2f" % [st.hunger_mult, st.thirst_mult])
	_line("Dégâts mêlée", "+%d %%" % int(prog.bonus("melee_damage") * 100))
	_line("Dégâts armes à feu", "+%d %%" % int(prog.bonus("firearm_damage") * 100))
	_left.add_child(UITheme.separator())
	_left.add_child(UITheme.label("CHRONIQUE", "SubHeaderLabel"))
	var c := data.counters
	_line("Jours survécus", str(Game.day()))
	_line("Ennemis abattus", str(int(c.get("kills", 0))))
	_line("Objets fabriqués", str(int(c.get("crafted", 0))))
	_line("Ressources récoltées", str(int(c.get("harvested", 0))))
	_line("Conteneurs fouillés", str(int(c.get("looted", 0))))
	_line("Distance parcourue", "%.1f km" % (float(c.get("distance", 0.0)) / 1000.0))
	_line("Morts", str(int(c.get("deaths", 0))))
	var mins := int(Game.play_time / 60.0)
	_line("Temps de jeu", "%d h %02d" % [mins / 60, mins % 60])

	_points_label.text = "Points disponibles : %d" % prog.skill_points
	for br in BRANCHES:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(330, 0)
		col.add_theme_constant_override("separation", 8)
		_skills.add_child(col)
		col.add_child(UITheme.label(str(br[1]).to_upper(), "HeaderLabel"))
		for id in Database.skill_order:
			var sdef: Dictionary = Database.skills[id]
			if str(sdef.get("branch", "")) != br[0]:
				continue
			col.add_child(_skill_card(id, sdef))


func _line(label_text: String, value: String) -> void:
	var row := HBoxContainer.new()
	var l := UITheme.label(label_text, "SmallLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UITheme.label(value))
	_left.add_child(row)


## Médaillon de niveau : anneau de progression vers le niveau suivant.
func _level_badge(level: int, ratio: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(72, 72)
	c.draw.connect(func() -> void:
		var center := c.size * 0.5
		c.draw_circle(center, 34, Color(0, 0, 0, 0.55))
		c.draw_arc(center, 31, 0, TAU, 56, Color(1, 1, 1, 0.08), 5.0, true)
		if ratio > 0.0:
			c.draw_arc(center, 31, -PI * 0.5, -PI * 0.5 + TAU * ratio, 56, UITheme.XP, 5.0, true)
		var txt := str(level)
		var f := UITheme.font_title
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		c.draw_string(f, center + Vector2(-w * 0.5, 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UITheme.TEXT)
		var sub := "NIV."
		var sw := UITheme.font_bold.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		c.draw_string(UITheme.font_bold, center + Vector2(-sw * 0.5, -14), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.TEXT_DIM))
	return c


## Rangs d'une compétence : losanges pleins (acquis) ou vides.
func _rank_pips(rank: int, max_rank: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(max_rank * 16, 18)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.tooltip_text = "Rang %d / %d" % [rank, max_rank]
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func() -> void:
		for i in max_rank:
			var p := Vector2(8 + i * 16, 9)
			var pts := PackedVector2Array([p + Vector2(0, -6), p + Vector2(6, 0), p + Vector2(0, 6), p + Vector2(-6, 0)])
			if i < rank:
				c.draw_colored_polygon(pts, UITheme.ACCENT)
			else:
				pts.append(pts[0])
				c.draw_polyline(pts, UITheme.BORDER_LIGHT, 1.5, true))
	return c


func _skill_card(id: String, sdef: Dictionary) -> Control:
	var prog := Game.player.progression
	var rank := prog.skill_rank(id)
	var max_rank := int(sdef.get("max_rank", 1))
	var reason := prog.upgrade_block_reason(id)
	var learnable := reason == "" and rank < max_rank
	var card := PanelContainer.new()
	var sb := UITheme.flat_box(Color(0.075, 0.08, 0.07, 0.92), UITheme.ACCENT if learnable else UITheme.BORDER, 1, 2, 10.0)
	if rank > 0:
		sb.border_width_left = 3
		sb.border_color = UITheme.ACCENT if learnable else UITheme.ACCENT_DIM
	card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)
	var head := HBoxContainer.new()
	var n := UITheme.label(str(sdef.get("name", id)))
	n.add_theme_font_override("font", UITheme.font_semibold)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.add_theme_color_override("font_color", UITheme.ACCENT if rank > 0 else UITheme.TEXT)
	head.add_child(n)
	head.add_child(_rank_pips(rank, max_rank))
	v.add_child(head)
	var d := UITheme.label(str(sdef.get("description", "")), "SmallLabel")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(300, 0)
	v.add_child(d)
	if rank >= max_rank:
		var m := UITheme.label("Maîtrisée", "SmallLabel")
		m.add_theme_color_override("font_color", UITheme.ACCENT)
		v.add_child(m)
	elif learnable:
		var b := UITheme.button("Apprendre le rang %d" % (rank + 1), "AccentButton")
		b.custom_minimum_size = Vector2(0, 36)
		b.pressed.connect(func() -> void:
			if prog.upgrade_skill(id):
				Game.player.apply_skill_modifiers()
				var left := Game.player.update_slots()
				if not left.is_empty():
					Game.drop_items_near_player(left)
				Audio.ui("level_up")
				_refresh())
		v.add_child(b)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lock := UITheme.icon_rect(UITheme.ui_icon("lock"), 16)
		lock.modulate = Color(1, 1, 1, 0.5)
		row.add_child(lock)
		var rl := UITheme.label(reason, "SmallLabel")
		rl.add_theme_color_override("font_color", UITheme.TEXT_DARK)
		row.add_child(rl)
		v.add_child(row)
		card.modulate = Color(1, 1, 1, 0.82)
	return card
