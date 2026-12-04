class_name ItemTooltip
extends RefCounted
## Construit l'info-bulle détaillée d'un objet (nom, catégorie, description,
## statistiques, poids, valeur, état).


static func build(stack: ItemStack) -> Control:
	var def := stack.def()
	var panel := PanelContainer.new()
	var sb := UITheme.flat_box(Color(0.05, 0.055, 0.05, 0.97), def.category_color().darkened(0.2), 1, 3, 14.0)
	sb.border_width_top = 3
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(340, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	var icon := TextureRect.new()
	icon.texture = def.get_icon()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	var name_label := UITheme.label(def.name, "HeaderLabel")
	titles.add_child(name_label)
	var cat := UITheme.label(def.category_name().to_upper(), "SmallLabel")
	cat.add_theme_color_override("font_color", def.category_color())
	titles.add_child(cat)

	if def.description != "":
		var desc := UITheme.label(def.description, "NoteLabel")
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(312, 0)
		box.add_child(desc)

	var stats := def.describe_stats()
	if not stats.is_empty():
		box.add_child(UITheme.separator())
		for line in stats:
			var l := UITheme.label(line)
			l.add_theme_color_override("font_color", UITheme.TEXT)
			box.add_child(l)

	if stack.durability >= 0.0 and def.has_durability():
		var row := HBoxContainer.new()
		row.add_child(UITheme.label("État", "SmallLabel"))
		var bar := UITheme.progress_bar(durability_color(stack.durability_ratio()), 8.0)
		bar.max_value = 1.0
		bar.value = stack.durability_ratio()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		row.add_child(UITheme.label("%d / %d" % [ceili(stack.durability), def.durability], "SmallLabel"))
		box.add_child(row)
	if def.is_firearm():
		box.add_child(UITheme.label("Chargé : %d / %d" % [stack.ammo, int(def.weapon.get("mag", 0))], "SmallLabel"))

	box.add_child(UITheme.separator())
	var footer := HBoxContainer.new()
	var w := UITheme.label("Poids : %s kg" % _fmt_weight(def.weight * stack.count), "SmallLabel")
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(w)
	if stack.count > 1:
		footer.add_child(UITheme.label("(%s kg l'unité)" % _fmt_weight(def.weight), "SmallLabel"))
	box.add_child(footer)
	if def.value > 0:
		box.add_child(UITheme.label("Valeur de troc : %d" % (def.value * stack.count), "SmallLabel"))
	var hint := _usage_hint(def)
	if hint != "":
		var h := UITheme.label(hint, "SmallLabel")
		h.add_theme_color_override("font_color", UITheme.ACCENT)
		box.add_child(h)
	return panel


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
