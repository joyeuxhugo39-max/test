extends Node
## Mesure des performances.
##
## - Affichage des performances (touche F3 ou Paramètres > Graphismes) : images par
##   seconde, temps d'image, temps CPU des scripts et de la physique, appels de rendu,
##   triangles, objets affichés et mémoire.
## - Banc d'essai (Paramètres > Graphismes, depuis le menu principal) : parcourt trois
##   zones puis un combat de 16 ennemis, mesure chaque image et affiche un rapport
##   (copiable). Les sauvegardes sont désactivées pendant le banc d'essai.
##
## Lancement automatique : argument « --benchmark » (ajouter « --quit » pour quitter
## à la fin), ou adresse de la version Web se terminant par « ?benchmark ».
## Dans le navigateur, le rapport est aussi exposé dans window.cendresBenchmark (JSON).

signal benchmark_finished(report: Dictionary)

const OVERLAY_REFRESH := 0.4
const SEGMENTS := [
	{"label": "Forêt des Pendus, jour", "zone": "forest", "hour": 11.0, "kind": "walk", "time": 10.0},
	{"label": "Vasseur (ville), après-midi", "zone": "town", "hour": 15.5, "kind": "walk", "time": 10.0},
	{"label": "Zone industrielle, crépuscule", "zone": "industrial", "hour": 19.6, "kind": "walk", "time": 10.0},
	{"label": "Combat, 16 ennemis", "zone": "town", "hour": 13.0, "kind": "combat", "time": 12.0},
]
const WARMUP := 1.5
## Priorités extrêmes : ce nœud passe avant tous les autres, son nœud « fin » après.
const FIRST := -2000000000
const LAST := 2000000000

var benchmark_running := false
var last_report: Dictionary = {}

var _layer: CanvasLayer
var _overlay: PanelContainer
var _overlay_label: Label
var _results: PanelContainer
var _quit_after := false

# Mesure image par image. Ordre d'une itération du moteur : physique, scripts, rendu.
# Chaque échantillon couvre l'intervalle entre deux débuts de passe « scripts ».
var _tail: Node
var _head_usec := 0
var _script_usec := 0
var _phys_head_usec := 0
var _phys_usec := 0
var _phys_ticks := 0
var _vp_rid: RID
## Échantillons de la dernière fenêtre d'affichage.
var _window: Array[PackedFloat32Array] = []
var _window_t := 0.0
## Échantillons enregistrés par le banc d'essai (null hors enregistrement).
var _recording: Variant = null


## Un échantillon : [image, scripts, physique, rendu CPU, rendu GPU, appels de rendu,
## triangles, objets, pas de physique], en millisecondes pour les temps.
func _sample(frame_ms: float) -> PackedFloat32Array:
	return PackedFloat32Array([
		frame_ms,
		_script_usec / 1000.0,
		_phys_usec / 1000.0,
		RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid) + RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		_phys_ticks,
	])


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = FIRST
	process_physics_priority = FIRST
	_tail = _TailScript.new()
	_tail.name = "MesureFin"
	_tail.process_mode = Node.PROCESS_MODE_ALWAYS
	_tail.process_priority = LAST
	_tail.process_physics_priority = LAST
	add_child(_tail)
	_vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_overlay = PanelContainer.new()
	_overlay.theme_type_variation = "SoftPanel"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_overlay.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlay.offset_top = 120
	_overlay.offset_right = -24
	_layer.add_child(_overlay)
	_overlay_label = UITheme.label("", "SmallLabel")
	_overlay_label.add_theme_font_size_override("font_size", 17)
	_overlay.add_child(_overlay_label)
	_overlay.visible = bool(Settings.get_value("game", "show_performance"))
	Settings.changed.connect(func() -> void:
		_overlay.visible = bool(Settings.get_value("game", "show_performance")))
	_head_usec = Time.get_ticks_usec()
	_check_autostart.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("performance_overlay"):
		Settings.set_value("game", "show_performance", not bool(Settings.get_value("game", "show_performance")))
		Settings.save_settings()
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	_phys_head_usec = Time.get_ticks_usec()


## Appelé par le nœud de fin après les scripts physiques de tous les autres nœuds.
func _physics_tail() -> void:
	_phys_usec += Time.get_ticks_usec() - _phys_head_usec
	_phys_ticks += 1


## Appelé par le nœud de fin après les scripts de tous les autres nœuds.
func _process_tail() -> void:
	_script_usec = Time.get_ticks_usec() - _head_usec


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _head_usec) / 1000.0
	if _recording != null or _overlay.visible:
		var smp := _sample(frame_ms)
		if _recording != null:
			(_recording as Array).append(smp)
		if _overlay.visible:
			_window.append(smp)
			_window_t += frame_ms / 1000.0
			if _window_t >= OVERLAY_REFRESH:
				_refresh_overlay()
	_head_usec = now
	_phys_usec = 0
	_phys_ticks = 0


func _refresh_overlay() -> void:
	var st := _stats(_window, _window_t)
	var lines := PackedStringArray()
	lines.append("%d i/s · %.1f ms · pire %.1f ms" % [roundi(st["fps"]), st["avg_ms"], st["worst_ms"]])
	lines.append("Scripts %.2f ms · physique %.2f ms (%.2f ms par pas)" % [st["script_ms"], st["physics_ms"], st["physics_tick_ms"]])
	var render := "Rendu CPU %.2f ms" % st["render_cpu_ms"]
	if st["render_gpu_ms"] > 0.0:
		render += " · GPU %.2f ms" % st["render_gpu_ms"]
	lines.append(render)
	lines.append("%d appels de rendu · %d k triangles · %d objets" % [roundi(st["draw_calls"]), roundi(st["triangles"] / 1000.0), roundi(st["objects"])])
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC)
	var vmem := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	if mem > 0.0 or vmem > 0.0:
		lines.append("Mémoire %d Mo · vidéo %d Mo" % [roundi(mem / 1048576.0), roundi(vmem / 1048576.0)])
	lines.append("Qualité %s" % Settings.QUALITY_NAMES[clampi(Settings.quality(), 0, Settings.QUALITY_NAMES.size() - 1)])
	_overlay_label.text = "\n".join(lines)
	_window.clear()
	_window_t = 0.0


## Statistiques d'une série d'échantillons couvrant `seconds` secondes.
static func _stats(samples: Array, seconds: float) -> Dictionary:
	var n := samples.size()
	var sums := PackedFloat64Array()
	sums.resize(9)
	sums.fill(0.0)
	var frames := PackedFloat32Array()
	for smp: PackedFloat32Array in samples:
		frames.append(smp[0])
		for i in 9:
			sums[i] += smp[i]
	frames.sort()
	var d := maxf(n, 1)
	return {
		"frames": n,
		"fps": n / maxf(seconds, 0.001),
		"avg_ms": sums[0] / d,
		"p95_ms": _percentile(frames, 0.95),
		"p99_ms": _percentile(frames, 0.99),
		"worst_ms": frames[-1] if n > 0 else 0.0,
		"script_ms": sums[1] / d,
		"physics_ms": sums[2] / d,
		"physics_tick_ms": sums[2] / maxf(sums[8], 1.0),
		"render_cpu_ms": sums[3] / d,
		"render_gpu_ms": sums[4] / d,
		"draw_calls": sums[5] / d,
		"triangles": sums[6] / d,
		"objects": sums[7] / d,
	}


# --- Banc d'essai -----------------------------------------------------------------------

func _check_autostart() -> void:
	var args := OS.get_cmdline_user_args()
	var auto := args.has("--benchmark")
	_quit_after = args.has("--quit")
	if OS.has_feature("web"):
		var search: Variant = JavaScriptBridge.eval("window.location.search", true)
		auto = auto or (search is String and (search as String).contains("benchmark"))
	if auto:
		# Laisse le menu principal se mettre en place.
		await get_tree().create_timer(1.0).timeout
		start_benchmark()


## Lance le banc d'essai depuis le menu principal (aucune partie en cours).
func start_benchmark() -> void:
	if benchmark_running or Game.active or Net.is_active():
		return
	benchmark_running = true
	SaveSystem.disabled = true
	Game.new_game(0, "survival", "Banc d'essai")
	_set_hour(float(SEGMENTS[0]["hour"]))
	Game.current_zone = str(SEGMENTS[0]["zone"])
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	_run_benchmark.call_deferred()


func _set_hour(hour: float) -> void:
	var h := hour - Game.START_HOUR
	if h < 0.0:
		h += 24.0
	Game.world_minutes = h * 60.0


func _run_benchmark() -> void:
	# Attend la scène de jeu.
	while not (Game.world is GameWorld and Game.world.is_inside_tree() and Game.world.zone != null):
		await get_tree().process_frame
	var world: GameWorld = Game.world
	var segments: Array = []
	var load_ms := 0.0
	for seg in SEGMENTS:
		if not is_instance_valid(world):
			break
		_set_hour(float(seg["hour"]))
		_web_phase("%s : chargement" % seg["label"])
		if world.zone.zone_id != str(seg["zone"]):
			var t0 := Time.get_ticks_usec()
			world.load_zone(str(seg["zone"]))
			load_ms = maxf(load_ms, (Time.get_ticks_usec() - t0) / 1000.0)
			# Comme lors d'un voyage : préchauffage des shaders derrière l'écran noir.
			await ShaderWarmup.run(world)
		_make_invulnerable()
		world.player.input_blocked = true
		var enemies: Array = []
		if seg["kind"] == "combat":
			enemies = _spawn_combat(world)
		# Échauffement (compilation des shaders, apparitions) : mesuré à part.
		_web_phase("%s : échauffement" % seg["label"])
		var warm := await _record(world, seg, WARMUP, enemies)
		_web_phase("%s : mesure" % seg["label"])
		var rec := await _record(world, seg, float(seg["time"]), enemies)
		rec["label"] = seg["label"]
		rec["warmup_worst_ms"] = warm["worst_ms"]
		segments.append(rec)
	if is_instance_valid(world) and world.player:
		world.player.input_blocked = false
	last_report = _summarize(segments, load_ms)
	var text := report_text(last_report)
	print(text)
	if OS.has_feature("web"):
		var window: Variant = JavaScriptBridge.get_interface("window")
		if window != null:
			(window as Object).set("cendresBenchmark", JSON.stringify(last_report))
	benchmark_finished.emit(last_report)
	if _quit_after:
		_finish_benchmark()
		get_tree().quit(0)
		return
	_show_results(text)


## Séquence en cours, lisible par la page (outils de mesure du navigateur).
func _web_phase(label: String) -> void:
	if OS.has_feature("web"):
		var window: Variant = JavaScriptBridge.get_interface("window")
		if window != null:
			(window as Object).set("cendresBenchPhase", label)


func _make_invulnerable() -> void:
	Game.player.stats.max_health = 100000.0
	Game.player.stats.health = 100000.0


func _spawn_combat(world: GameWorld) -> Array:
	world.player.global_position = Vector3.ZERO
	world.camera_rig.snap_to_target()
	var ids := ["walker", "runner", "wolf", "bandit", "brute", "walker", "runner", "screamer"]
	var out: Array = []
	for k in 16:
		var a := TAU * k / 16.0
		var pos := Vector3(cos(a), 0, sin(a)) * (8.0 + (k % 3) * 1.5)
		var e: Enemy = world._spawn_enemy({"id": ids[k % ids.size()], "key": "bench_%d" % k, "pos": pos, "night": false})
		e._alert(world.player, true)
		out.append(e)
	return out


## Enregistre chaque image pendant `duration` secondes en animant la scène.
func _record(world: GameWorld, seg: Dictionary, duration: float, enemies: Array) -> Dictionary:
	var samples: Array = []
	_recording = samples
	var start := Time.get_ticks_usec()
	var hit_t := 0.0
	var radius := float(world.zone.half) * 0.42
	var angle := 0.0
	# Durée en temps de jeu : le scénario est le même quelle que soit la vitesse d'affichage.
	var game_t := 0.0
	while game_t < duration and is_instance_valid(world):
		var dt := get_process_delta_time()
		game_t += dt
		if seg["kind"] == "walk":
			# Promenade circulaire à vitesse de marche rapide, caméra qui suit.
			angle += dt * 4.5 / maxf(radius, 1.0)
			world.player.global_position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		else:
			hit_t -= dt
			if hit_t <= 0.0:
				hit_t = 0.35
				var alive := enemies.filter(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Enemy).is_alive())
				if not alive.is_empty():
					var e: Enemy = alive[randi() % alive.size()]
					e.take_hit(5.0, world.player.global_position, {}, world.player)
		await get_tree().process_frame
	_recording = null
	# Le premier échantillon couvre l'image précédant l'enregistrement.
	if samples.size() > 1:
		samples.remove_at(0)
	return _stats(samples, (Time.get_ticks_usec() - start) / 1e6)


static func _percentile(sorted: PackedFloat32Array, p: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(int(ceil(sorted.size() * p)) - 1, 0, sorted.size() - 1)]


func _summarize(segments: Array, load_ms: float) -> Dictionary:
	var total_frames := 0
	var total_ms := 0.0
	var worst_p99 := 0.0
	for s in segments:
		total_frames += int(s["frames"])
		total_ms += float(s["avg_ms"]) * int(s["frames"])
		worst_p99 = maxf(worst_p99, float(s["p99_ms"]))
	var avg_ms := total_ms / maxf(total_frames, 1)
	var vp_size := get_viewport().get_visible_rect().size
	return {
		"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"platform": OS.get_name(),
		"browser": str(JavaScriptBridge.eval("navigator.userAgent", true)) if OS.has_feature("web") else "",
		"gpu": "%s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()],
		"renderer": RenderingServer.get_current_rendering_method(),
		"resolution": "%d x %d" % [int(vp_size.x * get_window().content_scale_factor), int(vp_size.y * get_window().content_scale_factor)],
		"window": "%d x %d" % [get_window().size.x, get_window().size.y],
		"quality": Settings.QUALITY_NAMES[clampi(Settings.quality(), 0, Settings.QUALITY_NAMES.size() - 1)],
		"render_scale": float(Settings.get_value("graphics", "render_scale")),
		"avg_fps": 1000.0 / maxf(avg_ms, 0.001),
		"avg_ms": avg_ms,
		"low_1pct_fps": 1000.0 / maxf(worst_p99, 0.001),
		"zone_load_ms": load_ms,
		"segments": segments,
	}


func report_text(r: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append("Cendres %s — banc d'essai" % r.get("version", ""))
	lines.append("Plateforme : %s %s" % [r.get("platform", ""), ("(" + str(r["browser"]) + ")") if str(r.get("browser", "")) != "" else ""])
	lines.append("Carte graphique : %s · rendu %s" % [r.get("gpu", ""), r.get("renderer", "")])
	lines.append("Fenêtre : %s · qualité %s · échelle de rendu %d %%" % [r.get("window", ""), r.get("quality", ""), roundi(float(r.get("render_scale", 1.0)) * 100.0)])
	lines.append("")
	lines.append("Moyenne : %.0f i/s (%.1f ms)  ·  1 %% bas : %.0f i/s  ·  changement de zone : %.0f ms" % [
		r.get("avg_fps", 0.0), r.get("avg_ms", 0.0), r.get("low_1pct_fps", 0.0), r.get("zone_load_ms", 0.0)])
	lines.append("")
	for s in r.get("segments", []):
		lines.append("%s : %.0f i/s · moy. %.1f ms · 95 %% < %.1f ms · pire %.1f ms" % [s["label"], s["fps"], s["avg_ms"], s["p95_ms"], s["worst_ms"]])
		var gpu := (" · GPU %.2f ms" % s["render_gpu_ms"]) if float(s["render_gpu_ms"]) > 0.0 else ""
		lines.append("    scripts %.2f ms · physique %.2f ms (%.2f ms par pas) · rendu CPU %.2f ms%s" % [s["script_ms"], s["physics_ms"], s["physics_tick_ms"], s["render_cpu_ms"], gpu])
		lines.append("    %d appels de rendu · %d k triangles · %d objets" % [roundi(s["draw_calls"]), roundi(s["triangles"] / 1000.0), roundi(s["objects"])])
	return "\n".join(lines)


func _show_results(text: String) -> void:
	if _results:
		_results.queue_free()
	_results = PanelContainer.new()
	_results.theme_type_variation = "SoftPanel"
	_results.set_anchors_preset(Control.PRESET_CENTER)
	_results.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_results.grow_vertical = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_results)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_results.add_child(v)
	v.add_child(UITheme.label("RÉSULTATS DU BANC D'ESSAI", "ScreenTitleLabel"))
	var body := UITheme.label(text)
	body.custom_minimum_size = Vector2(980, 0)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var copy := UITheme.button("Copier le rapport", "AccentButton")
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(text)
		copy.text = "Rapport copié")
	row.add_child(copy)
	var back := UITheme.button("Retour au menu principal")
	back.pressed.connect(func() -> void:
		_results.queue_free()
		_results = null
		_finish_benchmark()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	row.add_child(back)


func _finish_benchmark() -> void:
	benchmark_running = false
	SaveSystem.disabled = false
	Game.end_session()


## Nœud de fin de mesure : passe après tous les autres (priorité maximale).
class _TailScript:
	extends Node

	func _process(_delta: float) -> void:
		(get_parent() as Object).call("_process_tail")

	func _physics_process(_delta: float) -> void:
		(get_parent() as Object).call("_physics_tail")
