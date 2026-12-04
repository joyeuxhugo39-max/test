class_name PlayerStats
extends RefCounted
## Statistiques de survie du joueur et leurs conséquences.
##
## Toutes les valeurs vont de 0 à leur maximum. tick() fait évoluer les jauges
## (faim, soif, énergie, endurance, santé) et calcule les effets dérivés
## (affamé, épuisé...), qui modifient vitesse, endurance et régénération.

# Vitesses de diminution par seconde réelle.
const HUNGER_RATE := 100.0 / 2400.0      # 40 min pour passer de 100 à 0
const THIRST_RATE := 100.0 / 1680.0      # 28 min
const ENERGY_RATE := 100.0 / 3600.0      # 60 min
const STAMINA_REGEN := 20.0
const STAMINA_REGEN_DELAY := 0.9
const SPRINT_COST := 13.0
const HEALTH_REGEN := 0.2
const STARVING_DAMAGE := 0.5
const DEHYDRATED_DAMAGE := 0.8

var max_health := 100.0
var health := 100.0
var hunger := 100.0
var thirst := 100.0
var energy := 100.0
var stamina := 100.0
## Effets temporaires : id -> secondes restantes (-1 = jusqu'à suppression).
var effects: Dictionary = {}
## Effets dérivés recalculés à chaque tick.
var derived: Array[String] = []

## Multiplicateurs issus des compétences (remplis par PlayerData).
var hunger_mult := 1.0
var thirst_mult := 1.0
var stamina_cost_mult := 1.0
var bonus_max_stamina := 0.0

var _stamina_delay := 0.0


func is_dead() -> bool:
	return health <= 0.0


func has_effect(id: String) -> bool:
	return effects.has(id) or derived.has(id)


func add_effect(id: String, duration: float = -2.0) -> void:
	if duration == -2.0:
		duration = StatusEffects.default_duration(id)
		if duration <= 0.0:
			duration = -1.0
	var current := float(effects.get(id, 0.0))
	if current < 0.0:
		return
	effects[id] = maxf(current, duration) if duration > 0.0 else -1.0


func remove_effect(id: String) -> void:
	effects.erase(id)


func max_stamina() -> float:
	var m := 100.0 + bonus_max_stamina
	if thirst < 20.0:
		m *= 0.7
	if energy < 15.0:
		m *= 0.75
	return m


## Multiplicateur de vitesse de déplacement dû à l'état du personnage.
func speed_multiplier() -> float:
	var m := 1.0
	if derived.has("exhausted"):
		m *= 0.82
	if derived.has("overloaded"):
		m *= 0.7
	if health < 25.0:
		m *= 0.9
	return m


func can_sprint() -> bool:
	return stamina > 5.0 and not derived.has("overloaded")


## Dépense d'endurance. Renvoie false si elle est insuffisante.
func use_stamina(amount: float) -> bool:
	amount *= stamina_cost_mult
	if stamina < amount * 0.5:
		return false
	stamina = maxf(0.0, stamina - amount)
	_stamina_delay = STAMINA_REGEN_DELAY
	return true


func drain_stamina(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount * stamina_cost_mult)
	_stamina_delay = STAMINA_REGEN_DELAY


func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)


## Applique les effets d'un consommable. Renvoie la liste des effets déclenchés.
func apply_use(use: Dictionary, rng: RandomNumberGenerator = null) -> Array:
	heal(float(use.get("health", 0)))
	hunger = clampf(hunger + float(use.get("hunger", 0)), 0.0, 100.0)
	thirst = clampf(thirst + float(use.get("thirst", 0)), 0.0, 100.0)
	energy = clampf(energy + float(use.get("energy", 0)), 0.0, 100.0)
	stamina = clampf(stamina + float(use.get("stamina", 0)), 0.0, max_stamina())
	for c in use.get("cure", []):
		remove_effect(str(c))
	var triggered: Array = []
	for e in use.get("effects", []):
		var chance := float(e.get("chance", 1.0))
		var roll := rng.randf() if rng else randf()
		if roll < chance:
			add_effect(str(e["id"]), float(e.get("duration", -2.0)))
			triggered.append(str(e["id"]))
	return triggered


## Fait évoluer les statistiques. Renvoie la cause de la mort, ou "" si le joueur vit.
## ctx : sprinting, moving, overloaded, in_toxic, toxic_protected, near_fire, sleeping
func tick(delta: float, ctx: Dictionary = {}) -> String:
	var sprinting: bool = ctx.get("sprinting", false)
	var sleeping: bool = ctx.get("sleeping", false)
	var activity := 1.5 if sprinting else 1.0
	if sleeping:
		activity = 0.35

	# Effets temporaires
	var hunger_effect := 1.0
	var thirst_effect := 1.0
	var stamina_regen_mult := 1.0
	var health_delta := 0.0
	var no_regen := false
	for id in effects.keys():
		var def := StatusEffects.get_def(id)
		hunger_effect *= float(def.get("hunger_mult", 1.0))
		thirst_effect *= float(def.get("thirst_mult", 1.0))
		stamina_regen_mult *= float(def.get("stamina_regen_mult", 1.0))
		health_delta += float(def.get("health_per_sec", 0.0))
		if def.get("no_regen", false):
			no_regen = true
		if effects[id] > 0.0:
			effects[id] -= delta
			if effects[id] <= 0.0:
				effects.erase(id)

	# Jauges
	hunger = maxf(0.0, hunger - HUNGER_RATE * activity * hunger_mult * hunger_effect * delta)
	thirst = maxf(0.0, thirst - THIRST_RATE * activity * thirst_mult * thirst_effect * delta)
	if sleeping:
		energy = minf(100.0, energy + 100.0 / 480.0 * delta)
	else:
		var energy_drain := ENERGY_RATE * (2.0 if sprinting else 1.0)
		if ctx.get("near_fire", false):
			energy_drain = -ENERGY_RATE * 0.5
		energy = clampf(energy - energy_drain * delta, 0.0, 100.0)

	# Effets dérivés
	derived.clear()
	if hunger <= 0.0:
		derived.append("starving")
	elif hunger < 20.0:
		derived.append("hungry")
	if thirst <= 0.0:
		derived.append("dehydrated")
	elif thirst < 20.0:
		derived.append("thirsty")
	if energy < 15.0:
		derived.append("exhausted")
	elif energy < 35.0:
		derived.append("tired")
	if ctx.get("overloaded", false):
		derived.append("overloaded")
	if ctx.get("in_toxic", false) and not ctx.get("toxic_protected", false):
		derived.append("toxic")
		health_delta += float(StatusEffects.get_def("toxic").get("health_per_sec", 0.0))
	if ctx.get("near_fire", false):
		derived.append("warm")
	var well_fed := hunger > 80.0 and thirst > 80.0
	if well_fed:
		derived.append("well_fed")

	# Endurance
	if derived.has("hungry") or derived.has("starving"):
		stamina_regen_mult *= 0.7
	if derived.has("exhausted"):
		stamina_regen_mult *= 0.5
	elif derived.has("tired"):
		stamina_regen_mult *= 0.75
	if sprinting:
		drain_stamina(SPRINT_COST * delta)
	elif _stamina_delay > 0.0:
		_stamina_delay -= delta
	else:
		stamina = minf(max_stamina(), stamina + STAMINA_REGEN * stamina_regen_mult * delta)
	stamina = minf(stamina, max_stamina())

	# Santé
	if derived.has("starving"):
		health_delta -= STARVING_DAMAGE
	if derived.has("dehydrated"):
		health_delta -= DEHYDRATED_DAMAGE
	var can_regen := hunger > 40.0 and thirst > 40.0 and not effects.has("bleeding") and not no_regen
	if can_regen:
		health_delta += HEALTH_REGEN * (2.5 if well_fed else 1.0) * (3.0 if sleeping else 1.0)
	health = clampf(health + health_delta * delta, 0.0, max_health)

	if health <= 0.0:
		if derived.has("dehydrated"):
			return "Déshydratation"
		if derived.has("starving"):
			return "Inanition"
		if derived.has("toxic"):
			return "Air toxique"
		if effects.has("bleeding"):
			return "Hémorragie"
		if effects.has("infection"):
			return "Infection"
		return "Épuisement"
	return ""


func to_dict() -> Dictionary:
	return {
		"health": health, "max_health": max_health, "hunger": hunger, "thirst": thirst,
		"energy": energy, "stamina": stamina, "effects": effects.duplicate(),
	}


func load_dict(d: Dictionary) -> void:
	max_health = float(d.get("max_health", 100.0))
	health = float(d.get("health", max_health))
	hunger = float(d.get("hunger", 100.0))
	thirst = float(d.get("thirst", 100.0))
	energy = float(d.get("energy", 100.0))
	stamina = float(d.get("stamina", 100.0))
	effects = d.get("effects", {}).duplicate()
