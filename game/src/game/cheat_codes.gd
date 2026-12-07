class_name CheatCodes
extends Node
## Codes secrets tapés au clavier pendant la partie (hors champ de saisie, comme le chat).
##
## HUGO44 : invincibilité (taper le code une deuxième fois la désactive), toutes les armes du
## jeu chargées avec des munitions de réserve, et la meilleure armure portée sur chaque partie
## du corps. L'invincibilité dure jusqu'à la fin de la session de jeu (non sauvegardée).

const HUGO := "HUGO44"
## Meilleure pièce de chaque emplacement. Le sac d'abord : ses places accueillent les armes.
const BEST_ARMOR := ["military_backpack", "military_helmet", "military_vest", "cargo_pants", "work_boots"]
## Réserve de munitions visée, en piles pleines par type.
const AMMO_STACKS := 2

var world: GameWorld
var _typed := ""


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var c := key_char(key)
	if c == "":
		return
	_typed = (_typed + c).right(HUGO.length())
	if _typed == HUGO:
		_typed = ""
		toggle_hugo()


## Caractère tapé, en majuscule. Pour les chiffres, la position de la touche suffit : sur un
## clavier AZERTY, la touche « 4 » sans Maj donne une apostrophe.
static func key_char(key: InputEventKey) -> String:
	for k in 10:
		if key.physical_keycode == KEY_0 + k or key.keycode == KEY_KP_0 + k or key.physical_keycode == KEY_KP_0 + k:
			return str(k)
	if key.unicode > 32:
		return String.chr(key.unicode).to_upper()
	return ""


## Active (armes, armure, santé pleine) ou désactive l'invincibilité.
func toggle_hugo() -> void:
	var p: Player = world.player if world else null
	if p == null or p.state == Player.State.DEAD:
		return
	p.god_mode = not p.god_mode
	if not p.god_mode:
		Events.notify.emit("HUGO44 : invincibilité désactivée", "info")
		return
	var data := Game.player
	data.stats.health = data.stats.max_health
	for effect in ["bleeding", "infection", "toxic"]:
		data.stats.remove_effect(effect)
	var dropped: Array = []
	_wear_best_armor(data, dropped)
	_give_weapons(data, dropped)
	if not dropped.is_empty():
		Game.drop_items_near_player(dropped)
	data.inventory.changed.emit()
	Audio.play("equip", -4.0)
	Events.notify.emit("HUGO44 : invincible, toutes les armes et la meilleure armure", "good")
	Events.player_stats_changed.emit()


func _wear_best_armor(data: PlayerData, dropped: Array) -> void:
	for id in BEST_ARMOR:
		var d := Database.get_item(id)
		if d == null:
			continue
		var index := PlayerData.EQUIP_SLOTS.find(str(d.wear.get("slot", "")))
		var old := data.equipment.get_slot(index)
		if index < 0 or (old != null and old.id == id):
			continue
		# Le joueur remet l'ancienne pièce dans son sac (ou au sol s'il est plein).
		data.equipment.set_slot(index, ItemStack.create(id))
		if old != null and data.inventory.add_stack(old, PlayerData.HOTBAR_SIZE) > 0:
			dropped.append(old)


func _give_weapons(data: PlayerData, dropped: Array) -> void:
	var inv := data.inventory
	var ammo_types: Array = []
	for id in Database.items:
		var d: ItemDef = Database.items[id]
		if not d.is_weapon():
			continue
		if d.is_firearm() and not ammo_types.has(str(d.weapon.get("ammo", ""))):
			ammo_types.append(str(d.weapon.get("ammo", "")))
		if inv.count_item(id) > 0:
			continue
		var stack := ItemStack.create(id)
		stack.ammo = int(d.weapon.get("mag", 0))
		# Ceinture si une place est libre, sinon le sac.
		var slot := inv.first_empty(0)
		if slot < 0 or slot >= PlayerData.HOTBAR_SIZE:
			slot = inv.first_empty(PlayerData.HOTBAR_SIZE)
		if slot >= 0:
			inv.slots[slot] = stack
		else:
			dropped.append(stack)
	for ammo_id in ammo_types:
		var d := Database.get_item(ammo_id)
		if d == null:
			continue
		var missing := d.max_stack * AMMO_STACKS - inv.count_item(ammo_id)
		if missing > 0:
			var ammo := ItemStack.create(ammo_id, missing)
			if inv.add_stack(ammo, PlayerData.HOTBAR_SIZE) > 0:
				dropped.append(ammo)
