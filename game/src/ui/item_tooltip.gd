class_name ItemTooltip
extends RefCounted
## Construit l'info-bulle détaillée d'un objet (nom, catégorie, rareté,
## description, statistiques, poids, état).


const TABLE_LABELS := ["Soigne", "Effet", "Risque", "Protège", "Munitions", "Outil"]


static func build(stack: ItemStack, width: float = 360.0) -> Control:
	var def := stack.def()
	var cat_col := def.category_color()
	var panel := PanelContainer.new()
	var sb := UITheme.tex_box("tooltip", 10.0, 16.0)
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(width, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	# Liseré de catégorie en tête de l'infobulle.
	var stripe := HBoxContainer.new()
	stripe.add_theme_constant_override("separation", 0)
	box.add_child(stripe)
	var accent := ColorRect.new()
	accent.color = cat_col
	accent.custom_minimum_size = Vector2(44, 2)
	stripe.add_child(accent)
	var rest := ColorRect.new()
	rest.color = Color(cat_col, 0.18)
	rest.custom_minimum_size = Vector2(0, 2)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stripe.add_child(rest)

	# En-tête : icône encadrée, nom, catégorie.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	var frame := PanelContainer.new()
	var fsb := UITheme.flat_box(Color(cat_col.darkened(0.78), 0.92), cat_col.darkened(0.35), 1, 0, 4.0)
	fsb.border_width_bottom = 2
	frame.add_theme_stylebox_override("panel", fsb)
	header.add_child(frame)
	var icon := TextureRect.new()
	icon.texture = def.get_icon()
	icon.custom_minimum_size = Vector2(58, 58)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var name_label := UITheme.label(def.name + (" x%d" % stack.count if stack.count > 1 else ""), "HeaderLabel")
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(name_label)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 10)
	titles.add_child(tags)
	var cat := UITheme.label(def.category_name().to_upper(), "CapsLabel")
	cat.add_theme_font_size_override("font_size", 14)
	cat.add_theme_color_override("font_color", cat_col.lightened(0.15))
	tags.add_child(cat)
	var rar := UITheme.label("·  " + def.rarity_name().to_upper(), "CapsLabel")
	rar.add_theme_font_size_override("font_size", 14)
	rar.add_theme_color_override("font_color", def.rarity_color().lightened(0.1))
	tags.add_child(rar)

	if def.description != "":
		var desc := UITheme.label(def.description, "NoteLabel")
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(width - 28, 0)
		desc.add_theme_font_size_override("font_size", 17)
		box.add_child(desc)

	# Caractéristiques : tableau libellé / valeur, comparées à l'objet équipé.
	var ref := _reference(stack)
	var deltas := _deltas(def, ref.def() if ref else null)
	var lines := def.describe_stats()
	if not lines.is_empty():
		box.add_child(_rule())
		for line in lines:
			for part in line.split("  ·  "):
				box.add_child(stat_row(part, deltas))
	if ref:
		var cmp := UITheme.label("Comparé à : %s" % ref.def().name, "SmallLabel")
		cmp.add_theme_color_override("font_color", UITheme.TEXT_DARK)
		box.add_child(cmp)

	if stack.durability >= 0.0 and def.has_durability():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(UITheme.label("État", "SmallLabel"))
		var bar := UITheme.progress_bar(durability_color(stack.durability_ratio()), 7.0)
		bar.max_value = 1.0
		bar.value = stack.durability_ratio()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		row.add_child(UITheme.label("%d / %d" % [ceili(stack.durability), def.durability], "SmallLabel"))
		box.add_child(row)
	if def.is_firearm():
		box.add_child(_pair("Chargé", "%d / %d" % [stack.ammo, int(def.weapon.get("mag", 0))], UITheme.WARN if stack.ammo == 0 else UITheme.TEXT))

	box.add_child(_rule())
	var footer := HBoxContainer.new()
	var w := UITheme.label("%s kg" % _fmt_weight(def.weight * stack.count), "SmallLabel")
	if stack.count > 1:
		w.text += "  (%s kg l'unité)" % _fmt_weight(def.weight)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(w)
	var rl := UITheme.label(def.rarity_name(), "SmallLabel")
	rl.add_theme_color_override("font_color", def.rarity_color())
	footer.add_child(rl)
	box.add_child(footer)
	var hint := _usage_hint(def)
	if hint != "":
		var h := UITheme.label(hint, "SmallLabel")
		h.add_theme_color_override("font_color", UITheme.ACCENT)
		box.add_child(h)
	return panel


static func _rule() -> Control:
	var c := ColorRect.new()
	c.color = Color(UITheme.BORDER_LIGHT, 0.45)
	c.custom_minimum_size = Vector2(0, 1)
	return c


static func _pair(label_text: String, value: String, col: Color = UITheme.TEXT) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UITheme.label(label_text, "SmallLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var v := UITheme.label(value)
	v.add_theme_font_override("font", UITheme.font_semibold)
	v.add_theme_font_size_override("font_size", 19)
	v.add_theme_color_override("font_color", col)
	row.add_child(v)
	return row


## Une ligne de describe_stats() : « Libellé : valeur », « Santé +25 » ou un trait.
static func stat_row(line: String, deltas: Dictionary = {}) -> Control:
	var label_text := ""
	var value := ""
	var i := line.find(" : ")
	if i > 0:
		label_text = line.substr(0, i)
		value = line.substr(i + 3)
	else:
		var m := RegEx.create_from_string("^(.+?) ([+-]\\d+)$").search(line)
		if m:
			label_text = m.get_string(1)
			value = m.get_string(2)
	var tabular := label_text != "" and (RegEx.create_from_string("\\d").search(value) != null or label_text in TABLE_LABELS)
	if not tabular:
		var trait_row := HBoxContainer.new()
		trait_row.add_theme_constant_override("separation", 6)
		var dot := UITheme.label("•", "AccentLabel")
		trait_row.add_child(dot)
		var t := UITheme.label(line, "SmallLabel")
		t.add_theme_color_override("font_color", Color("c9c0a4"))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trait_row.add_child(t)
		return trait_row
	var col := UITheme.TEXT
	if value.begins_with("+") and label_text in ["Santé", "Faim", "Soif", "Énergie", "Endurance"]:
		col = UITheme.GOOD
	elif value.begins_with("-"):
		col = UITheme.BAD
	elif label_text == "Risque":
		col = UITheme.WARN
	var row := _pair(label_text, value, col)
	if deltas.has(label_text):
		var d: float = deltas[label_text]
		var dl := UITheme.label(("+" if d > 0 else "") + ("%d" % roundi(d)), "SmallLabel")
		dl.add_theme_color_override("font_color", UITheme.GOOD if d > 0 else UITheme.BAD)
		dl.custom_minimum_size = Vector2(34, 0)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(dl)
	return row


## Objet auquel comparer : la pièce portée au même emplacement, ou l'arme en main.
static func _reference(stack: ItemStack) -> ItemStack:
	var def := stack.def()
	var data := Game.player
	if data == null:
		return null
	var ref: ItemStack = null
	if def.is_wearable():
		ref = data.equipped(str(def.wear.get("slot", "")))
	elif def.is_weapon():
		var held := data.held_stack()
		if held and held.def().is_weapon() and held.def().is_firearm() == def.is_firearm():
			ref = held
	if ref == null or ref == stack or ref.id == stack.id:
		return null
	return ref


static func _numbers(def: ItemDef) -> Dictionary:
	var n := {}
	if def.is_weapon():
		n["Dégâts"] = float(def.weapon.get("damage", 0)) * maxf(1.0, float(def.weapon.get("pellets", 1)))
		if def.is_firearm():
			n["Portée"] = float(def.weapon.get("range", 0))
	if def.is_wearable():
		n["Protection"] = float(def.wear.get("armor", 0)) * 100.0
		n["Emplacements"] = float(def.wear.get("slots", 0))
		n["Charge max"] = float(def.wear.get("capacity", 0))
	return n


static func _deltas(def: ItemDef, ref: ItemDef) -> Dictionary:
	var out := {}
	if ref == null:
		return out
	var a := _numbers(def)
	var b := _numbers(ref)
	for k in a:
		var d: float = a[k] - float(b.get(k, 0.0))
		if absf(d) >= 0.5:
			out[k] = d
	return out


static func durability_color(ratio: float) -> Color:
	if ratio > 0.5:
		return UITheme.GOOD
	if ratio > 0.2:
		return UITheme.WARN
	return UITheme.BAD


static func _fmt_weight(w: float) -> String:
	return ("%.2f" % w).rstrip("0").rstrip(".") if w < 10.0 else "%.1f" % w


static func _usage_hint(def: ItemDef) -> String:
	if def.is_consumable():
		return "Clic droit : utiliser"
	if def.is_wearable():
		return "Clic droit : équiper"
	if def.is_placeable():
		return "Clic droit : installer (au refuge)"
	if def.is_holdable():
		return "Placez-le dans la ceinture (1-6) pour l'avoir en main"
	return ""
