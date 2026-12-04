class_name BuildScreen
extends UIScreen
## Construction : catalogue des éléments (planchers, murs, portes) payés en
## ressources, kits de mobilier de l'inventaire, et gestion de l'élément visé
## (amélioration bois -> pierre -> métal, réparation, démontage).

var _manage: VBoxContainer
var _catalog: HFlowContainer
var _kits: HFlowContainer
var _note: Label
var _target: Structure = null
var _confirm_dismantle := false


func _init() -> void:
	super._init()
	screen_id = "build"
	title = "Construction"


func build() -> void:
	body.custom_minimum_size = Vector2(1000, 0)
	_note = UITheme.label("", "NoteLabel")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_note)
	_manage = VBoxContainer.new()
	_manage.add_theme_constant_override("separation", 8)
	body.add_child(_manage)
	body.add_child(UITheme.label("ÉLÉMENTS DE STRUCTURE", "SubHeaderLabel"))
	_catalog = HFlowContainer.new()
	_catalog.add_theme_constant_override("h_separation", 10)
	_catalog.add_theme_constant_override("v_separation", 10)
	body.add_child(_catalog)
	body.add_child(UITheme.label("MOBILIER (KITS FABRIQUÉS)", "SubHeaderLabel"))
	_kits = HFlowContainer.new()
	_kits.add_theme_constant_override("h_separation", 10)
	_kits.add_theme_constant_override("v_separation", 10)
	body.add_child(_kits)
	var help := UITheme.label("Planchers, murs et portes s'alignent sur une grille de 2 m. Visez une construction existante puis ouvrez ce menu pour l'améliorer, la réparer ou la démonter.", "SmallLabel")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(help)


func on_open() -> void:
	var player: Player = Game.world.player if Game.world else null
	_target = null
	_confirm_dismantle = false
	if player and is_instance_valid(player.focus) and player.focus is Structure and player._in_range(player.focus):
		_target = player.focus
	_refresh()


func _can_build_here() -> bool:
	return Game.world != null and Game.world.zone != null and Game.world.zone.build_area != Rect2()


func _refresh() -> void:
	for c in _manage.get_children():
		c.queue_free()
	for c in _catalog.get_children():
		c.queue_free()
	for c in _kits.get_children():
		c.queue_free()
	var here := _can_build_here()
	_note.text = "" if here else "Vous ne pouvez construire qu'au refuge. Revenez-y pour bâtir et aménager votre base."
	_note.visible = not here
	if _target and is_instance_valid(_target):
		_build_manage_panel()
	var inv := Game.player.inventory
	for id in ["floor", "wall", "door"]:
		var def := Database.get_structure(id)
		var cost: Array = def["tiers"][0].get("cost", [])
		var lvl_ok := Game.player.progression.level >= int(def.get("level", 1))
		var ok := here and lvl_ok and inv.has_all(cost)
		var card := _card(UITheme.ui_icon("build_" + id), str(def.get("name", id)), _cost_lines(cost) if lvl_ok else "Niveau %d requis" % int(def.get("level", 1)), ok)
		card.tooltip_text = str(def.get("description", ""))
		card.pressed.connect(func() -> void:
			request_close()
			Game.world.build_controller.start_piece(id))
		_catalog.add_child(card)
	var any_kit := false
	for i in inv.size():
		var s := inv.get_slot(i)
		if s == null or not s.def().is_placeable():
			continue
		any_kit = true
		var slot := i
		var card := _card(s.def().get_icon(), s.def().name, "En stock : %d" % inv.count_item(s.id), here)
		card.tooltip_text = s.def().description
		card.pressed.connect(func() -> void:
			request_close()
			Game.world.build_controller.start_kit(inv, slot))
		_kits.add_child(card)
	if not any_kit:
		_kits.add_child(UITheme.label("Aucun kit. Fabriquez un feu de camp, un établi ou un coffre (touche %s)." % Settings.action_label("crafting"), "SmallLabel"))


func _card(icon: Texture2D, name_text: String, sub: String, enabled: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(230, 84)
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func() -> void: Audio.ui("ui_hover"))
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 8
	hb.offset_right = -8
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var ic := UITheme.icon_rect(icon, 60)
	ic.modulate = Color.WHITE if enabled else Color(1, 1, 1, 0.4)
	hb.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(v)
	v.add_child(UITheme.label(name_text))
	var sl := UITheme.label(sub, "SmallLabel")
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size = Vector2(140, 0)
	v.add_child(sl)
	return b


func _cost_lines(cost: Array) -> String:
	var inv := Game.player.inventory
	var parts := PackedStringArray()
	for c in cost:
		var have := inv.count_item(str(c["id"]))
		parts.append("%s %d/%d" % [Database.item_name(str(c["id"])), have, int(c["count"])])
	return "\n".join(parts) if not parts.is_empty() else "Gratuit"


func _build_manage_panel() -> void:
	var t := _target
	var panel := PanelContainer.new()
	panel.theme_type_variation = "InsetPanel"
	_manage.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(UITheme.icon_rect(UITheme.ui_icon("build_manage"), 48))
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	hv.add_child(UITheme.label("Élément visé : " + t.display_name(), "HeaderLabel"))
	var hp := UITheme.progress_bar(UITheme.HEALTH, 10.0)
	hp.max_value = t.max_hp()
	hp.value = t.hp
	hv.add_child(hp)
	hv.add_child(UITheme.label("%d / %d points de structure" % [ceili(t.hp), int(t.max_hp())], "SmallLabel"))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	v.add_child(actions)
	var inv := Game.player.inventory
	if t.can_upgrade():
		var cost := t.upgrade_cost()
		var next_name := str(t.def["tiers"][t.tier + 1].get("name", ""))
		var b := UITheme.button("Améliorer : %s\n%s" % [next_name, _cost_lines(cost).replace("\n", ", ")], "AccentButton")
		b.disabled = not inv.has_all(cost)
		b.pressed.connect(func() -> void:
			inv.remove_all(cost)
			t.upgrade()
			Audio.play_3d("build_place", t.global_position, 0.0)
			Game.add_xp(8, "Amélioration")
			_refresh())
		actions.add_child(b)
	var rcost := t.repair_cost()
	if not rcost.is_empty():
		var b := UITheme.button("Réparer\n%s" % _cost_lines(rcost).replace("\n", ", "))
		b.disabled = not inv.has_all(rcost)
		b.pressed.connect(func() -> void:
			inv.remove_all(rcost)
			t.repair()
			Audio.play_3d("build_place", t.global_position, -3.0)
			_refresh())
		actions.add_child(b)
	var refund := t.refund()
	var names := PackedStringArray()
	for r in refund:
		names.append("%d %s" % [int(r["count"]), Database.item_name(str(r["id"]))])
	var d := UITheme.button("Démonter\nrécupère : %s" % (", ".join(names) if not names.is_empty() else "rien"))
	d.pressed.connect(func() -> void:
		if not _confirm_dismantle:
			_confirm_dismantle = true
			d.text = "Confirmer le démontage ?"
			return
		if t.storage and not t.storage.is_empty():
			Events.notify.emit("Videz d'abord le coffre", "warn")
			return
		for r in refund:
			Game.world.player.receive_items(str(r["id"]), int(r["count"]))
		t.queue_free()
		_target = null
		Audio.play_3d("struct_break", t.global_position, -2.0)
		_refresh())
	actions.add_child(d)
