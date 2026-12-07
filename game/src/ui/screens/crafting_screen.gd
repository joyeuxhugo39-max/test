class_name CraftingScreen
extends UIScreen
## Fabrication : recettes par catégorie, détail des ingrédients, station requise
## (établi, feu de camp, fourneau à proximité), file de fabrication.

const TABS := [
	["", "Tout"], ["tool", "Outils"], ["weapon", "Armes"], ["ammo", "Munitions"], ["medicine", "Soins"],
	["food", "Cuisine"], ["drink", "Boissons"], ["clothing", "Équipement"], ["placeable", "Mobilier"], ["material", "Matériaux"],
]

var _category := ""
var _only_craftable := false
var _selected := ""
var _list: VBoxContainer
## Ligne de chaque recette : {button, icon, name, sub}.
var _rows: Dictionary = {}
var _detail: VBoxContainer
var _queue: VBoxContainer
var _stations_label: Label
var _tab_buttons: Array[Button] = []
var _stations: Array = []
var _queue_size := -1


func _init() -> void:
	super._init()
	screen_id = "crafting"
	title = "Fabrication"


func build() -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	body.add_child(tabs)
	var group := ButtonGroup.new()
	for t in TABS:
		var b := UITheme.button(t[1], "TabToggle")
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t[0] == ""
		b.pressed.connect(func() -> void:
			_category = t[0]
			_rebuild_list())
		b.set_meta("cat", t[0])
		# Pastille : nombre de recettes réalisables maintenant dans cet onglet.
		b.draw.connect(func() -> void:
			var n := int(b.get_meta("ready", 0))
			if n <= 0 or t[0] == "":
				return
			var txt := str(n)
			var c := Vector2(b.size.x - 3, 3)
			b.draw_circle(c, 9, UITheme.GOOD.darkened(0.25))
			var w := UITheme.font_bold.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			b.draw_string(UITheme.font_bold, c + Vector2(-w * 0.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f2f7e8")))
		tabs.add_child(b)
		_tab_buttons.append(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	var filter := CheckBox.new()
	filter.text = "Seulement ce que je peux fabriquer"
	filter.toggled.connect(func(on: bool) -> void:
		_only_craftable = on
		_rebuild_list())
	left.add_child(filter)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(430, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)

	var mid_panel := PanelContainer.new()
	mid_panel.theme_type_variation = "InsetPanel"
	mid_panel.custom_minimum_size = Vector2(520, 0)
	row.add_child(mid_panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	mid_panel.add_child(_detail)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	right.add_child(UITheme.label("STATIONS À PROXIMITÉ", "SubHeaderLabel"))
	_stations_label = UITheme.label("", "SmallLabel")
	_stations_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_stations_label)
	right.add_child(UITheme.separator())
	right.add_child(UITheme.label("FILE DE FABRICATION", "SubHeaderLabel"))
	_queue = VBoxContainer.new()
	_queue.add_theme_constant_override("separation", 4)
	right.add_child(_queue)
	var tip := UITheme.label("La fabrication continue pendant que vous jouez. Annuler rend les ressources.", "SmallLabel")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(tip)

	Game.player.inventory.changed.connect(func() -> void:
		if visible:
			_rebuild_list()
			_show_detail())


func on_open() -> void:
	_stations = []
	if Game.world and Game.world.zone and Game.world.player:
		_stations = Game.world.zone.stations_near(Game.world.player.global_position, 4.0)
	var names: Array = []
	for s in _stations:
		names.append(str(Database.get_structure(s).get("name", s)))
	_stations_label.text = ", ".join(names) if not names.is_empty() else "Aucune. Approchez-vous d'un établi, d'un feu de camp ou d'un fourneau pour débloquer plus de recettes."
	_queue_size = -1
	_rebuild_list()
	if _selected == "":
		_selected = _first_visible_recipe()
	_show_detail()


func _process(_delta: float) -> void:
	if visible:
		_update_queue()


func _recipe_visible(r: Dictionary) -> bool:
	if _category != "":
		var def := Database.get_item(str(r["result"]))
		var cat := def.category if def else ""
		if _category == "tool" and cat not in ["tool"]:
			return false
		elif _category != "tool" and cat != _category:
			return false
	if _only_craftable and Game.craft_block_reason(str(r["id"]), _stations) != "":
		return false
	return true


## Met à jour la liste. Les lignes sont créées une seule fois, puis seulement
## actualisées (état, visibilité selon la catégorie) : l'ouverture reste instantanée.
func _rebuild_list() -> void:
	if _rows.is_empty():
		for id in Database.recipe_order:
			var row := _recipe_row(Database.get_recipe(id))
			_rows[id] = row
			_list.add_child(row["button"])
	var ready := {}
	for id in Database.recipe_order:
		var r := Database.get_recipe(id)
		var row: Dictionary = _rows[id]
		var shown := _recipe_visible(r)
		(row["button"] as Button).visible = shown
		if shown:
			_update_row(row, r)
		if Game.craft_block_reason(id, _stations) == "":
			var def := Database.get_item(str(r["result"]))
			var cat := def.category if def else ""
			ready[cat] = int(ready.get(cat, 0)) + 1
	for b in _tab_buttons:
		var n := int(ready.get(str(b.get_meta("cat")), 0))
		if int(b.get_meta("ready", -1)) != n:
			b.set_meta("ready", n)
			b.queue_redraw()


func _first_visible_recipe() -> String:
	for c in _list.get_children():
		if (c as Control).visible:
			return str(c.get_meta("recipe", ""))
	return ""


func _recipe_row(r: Dictionary) -> Dictionary:
	var id := str(r["id"])
	var b := Button.new()
	b.theme_type_variation = "ListRow"
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("recipe", id)
	b.pressed.connect(func() -> void:
		_selected = id
		for c in _list.get_children():
			(c as Button).button_pressed = c == b
		Audio.ui("ui_click")
		_show_detail())
	b.draw.connect(func() -> void:
		var st := int(b.get_meta("state", 0))
		var col := UITheme.GOOD if st == 1 else (UITheme.BAD.darkened(0.3) if st == 2 else Color(0, 0, 0, 0))
		b.draw_rect(Rect2(0, 0, 3, b.size.y), col))
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10
	hb.offset_right = -8
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var icon := UITheme.icon_rect(null, 46)
	hb.add_child(icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -4)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(col)
	var n := UITheme.label("")
	col.add_child(n)
	var sub := UITheme.label("", "SmallLabel")
	col.add_child(sub)
	return {"button": b, "icon": icon, "name": n, "sub": sub}


func _update_row(row: Dictionary, r: Dictionary) -> void:
	var id := str(r["id"])
	var def := Database.get_item(str(r["result"]))
	var reason := Game.craft_block_reason(id, _stations)
	var locked := Game.player.progression.level < int(r.get("level", 1))
	(row["button"] as Button).set_pressed_no_signal(id == _selected)
	var icon: TextureRect = row["icon"]
	icon.texture = UITheme.ui_icon("lock") if locked else def.get_icon()
	icon.modulate = Color(1, 1, 1, 0.45) if reason != "" else Color.WHITE
	var n: Label = row["name"]
	n.text = def.name + (" x%d" % int(r.get("count", 1)) if int(r.get("count", 1)) > 1 else "")
	n.add_theme_color_override("font_color", UITheme.TEXT if reason == "" else UITheme.TEXT_DIM)
	var state := 2 if locked else (1 if reason == "" else 0)
	var btn: Button = row["button"]
	if int(btn.get_meta("state", -1)) != state:
		btn.set_meta("state", state)
		btn.queue_redraw()
	var sub: Label = row["sub"]
	sub.text = "Niveau %d requis" % int(r.get("level", 1)) if locked else (reason if reason != "" else "Prêt à fabriquer")
	sub.add_theme_color_override("font_color", UITheme.BAD if locked else (UITheme.TEXT_DARK if reason != "" else UITheme.GOOD))


func _show_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	if _selected == "":
		_detail.add_child(UITheme.label("Choisissez une recette.", "NoteLabel"))
		return
	var r := Database.get_recipe(_selected)
	var def := Database.get_item(str(r["result"]))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_detail.add_child(head)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UITheme.flat_box(Color(def.category_color().darkened(0.75), 0.9), def.category_color().darkened(0.35), 1, 2, 6.0))
	frame.add_child(UITheme.icon_rect(def.get_icon(), 88))
	head.add_child(frame)
	var hv := VBoxContainer.new()
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hv)
	hv.add_child(UITheme.label(def.name + (" x%d" % int(r.get("count", 1)) if int(r.get("count", 1)) > 1 else ""), "HeaderLabel"))
	var cat := UITheme.label(def.category_name().to_upper(), "SmallLabel")
	cat.add_theme_color_override("font_color", def.category_color())
	hv.add_child(cat)
	var desc := UITheme.label(def.description, "NoteLabel")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(480, 0)
	_detail.add_child(desc)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 2)
	for line in def.describe_stats():
		for part in line.split("  ·  "):
			stats.add_child(ItemTooltip.stat_row(part))
	if stats.get_child_count() > 0:
		_detail.add_child(stats)
	_detail.add_child(UITheme.separator())
	_detail.add_child(UITheme.label("INGRÉDIENTS", "SubHeaderLabel"))
	var inv := Game.player.inventory
	for ing in r.get("ingredients", []):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var idef := Database.get_item(str(ing["id"]))
		row.add_child(UITheme.icon_rect(idef.get_icon(), 38))
		var nl := UITheme.label(idef.name)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nl)
		var have := inv.count_item(str(ing["id"]))
		var need := int(ing["count"])
		var cl := UITheme.label("%d / %d" % [have, need], "AccentLabel")
		cl.add_theme_color_override("font_color", UITheme.GOOD if have >= need else UITheme.BAD)
		row.add_child(cl)
		_detail.add_child(row)
	var station := str(r.get("station", ""))
	var info := PackedStringArray()
	if station != "":
		var sname := str(Database.get_structure(station).get("name", station))
		info.append(("+ " if _stations.has(station) else "– ") + sname)
	info.append("Durée : %.0f s" % (float(r.get("time", 2.0)) / (1.0 + Game.player.progression.bonus("craft_speed"))))
	info.append("+%d XP" % int(r.get("xp", 5)))
	var il := UITheme.label("   ·   ".join(info), "SmallLabel")
	if station != "" and not _stations.has(station):
		il.add_theme_color_override("font_color", UITheme.WARN)
	_detail.add_child(il)
	var reason := Game.craft_block_reason(_selected, _stations)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_detail.add_child(buttons)
	var craft := UITheme.button("Fabriquer", "AccentButton")
	craft.custom_minimum_size = Vector2(200, 48)
	craft.disabled = reason != ""
	craft.pressed.connect(_craft.bind(1))
	buttons.add_child(craft)
	var craft5 := UITheme.button("x5")
	craft5.tooltip_text = "Met jusqu'à 5 fabrications en file"
	craft5.disabled = reason != ""
	craft5.pressed.connect(_craft.bind(5))
	buttons.add_child(craft5)
	if reason != "":
		var rl := UITheme.label(reason)
		rl.add_theme_color_override("font_color", UITheme.BAD)
		_detail.add_child(rl)


func _craft(times: int) -> void:
	var done := 0
	for i in times:
		if Game.queue_craft(_selected, _stations):
			done += 1
		else:
			break
	if done > 0:
		Audio.ui("craft_start")
	else:
		Audio.ui("ui_error")
	_rebuild_list()
	_show_detail()


func _update_queue() -> void:
	var q: Array = Game.crafting_queue
	if q.size() != _queue_size:
		_queue_size = q.size()
		for c in _queue.get_children():
			c.queue_free()
		if q.is_empty():
			_queue.add_child(UITheme.label("Vide", "SmallLabel"))
		for i in q.size():
			var r := Database.get_recipe(str(q[i]["recipe"]))
			var def := Database.get_item(str(r["result"]))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			row.add_child(UITheme.icon_rect(def.get_icon(), 34))
			var v := VBoxContainer.new()
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_theme_constant_override("separation", 0)
			v.add_child(UITheme.label(def.name, "SmallLabel"))
			var bar := UITheme.progress_bar(UITheme.ACCENT, 6.0)
			bar.max_value = 1.0
			v.add_child(bar)
			row.add_child(v)
			var x := UITheme.button("×")
			x.tooltip_text = "Annuler (rend les ressources)"
			x.pressed.connect(func() -> void: Game.cancel_craft(i))
			row.add_child(x)
			_queue.add_child(row)
	for i in q.size():
		var row := _queue.get_child(i)
		if row is HBoxContainer:
			var bar := row.get_child(1).get_child(1) as ProgressBar
			bar.value = 1.0 - float(q[i]["left"]) / maxf(float(q[i]["time"]), 0.01)
