class_name SleepScreen
extends UIScreen
## Repos dans un couchage : choisir la durée, puis le temps passe en accéléré.
## Dormir restaure l'énergie et un peu de santé, mais la faim et la soif
## continuent de baisser. Le couchage devient le point de réapparition.

const ENERGY_PER_HOUR := 14.0
const HEALTH_PER_HOUR := 4.0
const HUNGER_PER_HOUR := 2.8
const THIRST_PER_HOUR := 3.6

var _hours := 6
var _slider: HSlider
var _label: Label
var _preview: Label
var _warning: Label
var _sleep_button: Button


func _init() -> void:
	super._init()
	screen_id = "sleep"
	title = "Se reposer"


func build() -> void:
	body.custom_minimum_size = Vector2(560, 0)
	_label = UITheme.label("", "HeaderLabel")
	body.add_child(_label)
	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.max_value = 12
	_slider.step = 1
	_slider.custom_minimum_size = Vector2(520, 28)
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(func(v: float) -> void:
		_hours = int(v)
		_update())
	body.add_child(_slider)
	_preview = UITheme.label("", "SmallLabel")
	body.add_child(_preview)
	_warning = UITheme.label("")
	_warning.add_theme_color_override("font_color", UITheme.BAD)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_warning)
	_sleep_button = UITheme.button("Dormir", "AccentButton")
	_sleep_button.custom_minimum_size = Vector2(0, 50)
	_sleep_button.pressed.connect(_sleep)
	body.add_child(_sleep_button)


func on_open() -> void:
	var st := Game.player.stats
	_hours = clampi(ceili((100.0 - st.energy) / ENERGY_PER_HOUR), 1, 12)
	_slider.value = _hours
	_update()


func _update() -> void:
	var st := Game.player.stats
	var wake := fmod(Game.hour() + _hours, 24.0)
	_label.text = "Dormir %d heure%s  ·  réveil à %02d:%02d" % [_hours, "s" if _hours > 1 else "", int(wake), int(fmod(wake, 1.0) * 60.0)]
	_preview.text = "Énergie %d » %d   ·   Faim %d » %d   ·   Soif %d » %d" % [
		int(st.energy), int(minf(100.0, st.energy + _hours * ENERGY_PER_HOUR)),
		int(st.hunger), int(maxf(0.0, st.hunger - _hours * HUNGER_PER_HOUR)),
		int(st.thirst), int(maxf(0.0, st.thirst - _hours * THIRST_PER_HOUR))]
	var reason := _block_reason()
	_warning.text = reason
	_sleep_button.disabled = reason != ""


func _block_reason() -> String:
	var world: GameWorld = Game.world
	if world and world.zone:
		for e in world.zone.get_enemies():
			if e.global_position.distance_to(world.player.global_position) < 18.0:
				return "Impossible de dormir : danger à proximité."
	var st := Game.player.stats
	if st.has_effect("bleeding"):
		return "Soignez d'abord votre hémorragie."
	return ""


func _sleep() -> void:
	var world: GameWorld = Game.world
	var player := world.player
	var focus := player.focus
	request_close()
	player.input_blocked = true
	player.set_sleeping(true)
	await world.fade_to(1.0, 0.8)
	var st := Game.player.stats
	st.energy = minf(100.0, st.energy + _hours * ENERGY_PER_HOUR)
	st.hunger = maxf(0.0, st.hunger - _hours * HUNGER_PER_HOUR)
	st.thirst = maxf(0.0, st.thirst - _hours * THIRST_PER_HOUR)
	if st.hunger > 10.0 and st.thirst > 10.0:
		st.heal(_hours * HEALTH_PER_HOUR)
	# En coopération, seul l'hôte fait avancer l'heure (partagée par tous).
	if not Net.is_guest():
		Game.advance_time(_hours * 60.0)
		Net.sync.send_time_now()
	if focus is Structure:
		Game.respawn_point = {"zone": Game.current_zone, "pos": [focus.global_position.x, 0.0, focus.global_position.z + 1.2]}
	Events.player_slept.emit(_hours)
	await get_tree().create_timer(0.6).timeout
	player.set_sleeping(false)
	player.input_blocked = false
	Events.notify.emit("Vous avez dormi %d h. Point de réapparition défini." % _hours, "good")
	SaveSystem.save_game(Game.slot)
	await world.fade_to(0.0, 1.0)
