class_name ItemDef
extends RefCounted
## Définition statique d'un objet (chargée depuis data/items.json).
##
## Une ItemDef décrit un type d'objet ; les exemplaires possédés par le joueur
## sont des ItemStack qui référencent une ItemDef par son identifiant.

const CATEGORY_NAMES := {
	"food": "Nourriture",
	"drink": "Boissons",
	"material": "Matériaux",
	"weapon": "Armes",
	"tool": "Outils",
	"ammo": "Munitions",
	"clothing": "Vêtements",
	"medicine": "Médicaments",
	"placeable": "Mobilier",
	"misc": "Objets divers",
}

## Ordre utilisé par le tri de l'inventaire.
const CATEGORY_ORDER := ["weapon", "tool", "ammo", "medicine", "food", "drink", "clothing", "placeable", "material", "misc"]

const CATEGORY_COLORS := {
	"food": Color("8a9a3c"),
	"drink": Color("3f8fbf"),
	"material": Color("8c7a5b"),
	"weapon": Color("b0453a"),
	"tool": Color("c98a2e"),
	"ammo": Color("a6894a"),
	"clothing": Color("6f7f8f"),
	"medicine": Color("c45b6e"),
	"placeable": Color("7d6a9a"),
	"misc": Color("7a7a70"),
}

## Rareté, déduite de la valeur de l'objet (ou forcée par « rarity » dans items.json).
const RARITY_NAMES := ["Commun", "Peu commun", "Rare", "Épique"]
const RARITY_COLORS := [Color("a8a290"), Color("86b356"), Color("5a9ad8"), Color("b884e0")]
const RARITY_THRESHOLDS := [12, 30, 60]

var id: String = ""
var name: String = ""
var description: String = ""
var category: String = "misc"
var icon_name: String = ""
var max_stack: int = 1
var weight: float = 0.0
var value: int = 0
## Durabilité maximale (0 = l'objet ne s'use pas).
var durability: int = 0
## Effets à la consommation : hunger, thirst, health, energy, stamina, cure[], effects[], use_time.
var use: Dictionary = {}
## Statistiques d'arme : type ("melee"/"firearm"), class, damage, cooldown, range, arc, stamina...
var weapon: Dictionary = {}
## Outil de récolte : kind ("axe", "pickaxe"...), tier, power.
var tool: Dictionary = {}
## Vêtement : slot, armor, slots, capacity, protect[].
var wear: Dictionary = {}
## Objet plaçable : structure (identifiant dans structures.json).
var place: Dictionary = {}
var tags: Array = []
var rarity_override: int = -1

var _icon: Texture2D = null


static func from_dict(data: Dictionary) -> ItemDef:
	var d := ItemDef.new()
	d.id = str(data.get("id", ""))
	d.name = str(data.get("name", d.id))
	d.description = str(data.get("description", ""))
	d.category = str(data.get("category", "misc"))
	d.icon_name = str(data.get("icon", d.id))
	d.max_stack = int(data.get("stack", 1))
	d.weight = float(data.get("weight", 0.0))
	d.value = int(data.get("value", 0))
	d.durability = int(data.get("durability", 0))
	d.use = data.get("use", {})
	d.weapon = data.get("weapon", {})
	d.tool = data.get("tool", {})
	d.wear = data.get("wear", {})
	d.place = data.get("place", {})
	d.tags = data.get("tags", [])
	d.rarity_override = int(data.get("rarity", -1))
	return d


func get_icon() -> Texture2D:
	if _icon == null:
		var path := "res://assets/icons/%s.svg" % icon_name
		if ResourceLoader.exists(path):
			_icon = load(path)
		else:
			_icon = load("res://assets/icons/unknown.svg")
	return _icon


## 0 commun, 1 peu commun, 2 rare, 3 épique.
func rarity() -> int:
	if rarity_override >= 0:
		return clampi(rarity_override, 0, 3)
	var r := 0
	for t in RARITY_THRESHOLDS:
		if value >= t:
			r += 1
	return r


func rarity_name() -> String:
	return RARITY_NAMES[rarity()]


func rarity_color() -> Color:
	return RARITY_COLORS[rarity()]


func category_name() -> String:
	return CATEGORY_NAMES.get(category, "Divers")


func category_color() -> Color:
	return CATEGORY_COLORS.get(category, Color.GRAY)


func is_stackable() -> bool:
	return max_stack > 1


func is_consumable() -> bool:
	return not use.is_empty()


func is_weapon() -> bool:
	return not weapon.is_empty()


func is_firearm() -> bool:
	return weapon.get("type", "") == "firearm"


func is_tool() -> bool:
	return not tool.is_empty()


func is_wearable() -> bool:
	return not wear.is_empty()


func is_placeable() -> bool:
	return not place.is_empty()


## Peut être tenu en main (arme ou outil).
func is_holdable() -> bool:
	return is_weapon() or is_tool()


func has_durability() -> bool:
	return durability > 0


## Lignes de statistiques affichées dans l'info-bulle.
func describe_stats() -> PackedStringArray:
	var lines := PackedStringArray()
	if not use.is_empty():
		for key in ["health", "hunger", "thirst", "energy", "stamina"]:
			var v := float(use.get(key, 0))
			if v != 0:
				lines.append("%s %s%d" % [_stat_label(key), "+" if v > 0 else "", int(v)])
		for c in use.get("cure", []):
			lines.append("Soigne : %s" % StatusEffects.display_name(str(c)))
		for e in use.get("effects", []):
			var chance := float(e.get("chance", 1.0))
			if chance < 1.0:
				lines.append("Risque : %s (%d%%)" % [StatusEffects.display_name(str(e.get("id", ""))), int(chance * 100)])
			else:
				lines.append("Effet : %s" % StatusEffects.display_name(str(e.get("id", ""))))
	if not weapon.is_empty():
		if is_firearm():
			lines.append("Dégâts : %d%s" % [int(weapon.get("damage", 0)), (" x%d" % int(weapon.get("pellets", 1))) if int(weapon.get("pellets", 1)) > 1 else ""])
			lines.append("Chargeur : %d  ·  Munitions : %s" % [int(weapon.get("mag", 0)), Database.item_name(str(weapon.get("ammo", "")))])
			lines.append("Portée : %d m" % int(weapon.get("range", 0)))
			if int(weapon.get("pellets", 1)) > 1:
				lines.append("Renverse les ennemis à bout portant")
			elif float(weapon.get("damage", 0)) >= 60.0:
				lines.append("La balle traverse un premier ennemi")
		else:
			lines.append("Dégâts : %d  ·  Cadence : %.1f/s" % [int(weapon.get("damage", 0)), 1.0 / maxf(0.1, float(weapon.get("cooldown", 1.0)))])
			lines.append("Allonge : %.1f m  ·  Endurance : %d" % [float(weapon.get("range", 1.5)), int(weapon.get("stamina", 0))])
			match str(weapon.get("class", "")):
				"blade":
					lines.append("Tranchant : fait saigner" if float(weapon.get("bleed", 0.0)) > 0.0 else "Tranchant")
				"blunt":
					lines.append("Contondant : le 3e coup renverse")
				"thrust":
					lines.append("Estoc : perce et interrompt les attaques")
			lines.append("Attaque surprise : dégâts x%s" % str(float(weapon.get("backstab", 1.5))))
	if not tool.is_empty():
		lines.append("Outil : %s (niveau %d)" % [_tool_label(str(tool.get("kind", ""))), int(tool.get("tier", 1))])
	if not wear.is_empty():
		var armor := float(wear.get("armor", 0))
		if armor > 0:
			lines.append("Protection : %d%%" % int(armor * 100))
		if int(wear.get("slots", 0)) > 0:
			lines.append("Emplacements : +%d" % int(wear.get("slots", 0)))
		if float(wear.get("capacity", 0)) > 0:
			lines.append("Charge max : +%d kg" % int(wear.get("capacity", 0)))
		for p in wear.get("protect", []):
			lines.append("Protège : %s" % StatusEffects.display_name(str(p)))
	return lines


static func _stat_label(key: String) -> String:
	match key:
		"health": return "Santé"
		"hunger": return "Faim"
		"thirst": return "Soif"
		"energy": return "Énergie"
		"stamina": return "Endurance"
	return key


static func _tool_label(kind: String) -> String:
	match kind:
		"axe": return "Hache"
		"pickaxe": return "Pioche"
		"hammer": return "Marteau"
		"knife": return "Couteau"
	return kind
