class_name WorldMarkers
extends Control
## Repères du monde (EventDirector.markers) : cache signalée par un carnet,
## caisse larguée encore pleine, horde en approche. À l'écran, un losange au-dessus
## du lieu avec son nom et sa distance ; hors champ, une flèche sur le bord de
## l'écran indique la direction. Une cache n'est signalée qu'à peu près : son
## repère disparaît une fois dans la zone de recherche (cercle au sol).

const COLORS := {"stash": Color("e2b64a"), "drop": Color("e0673a"), "horde": Color("d83a2c")}
const EDGE := 46.0
## Marges des flèches hors champ : en haut, la barre des touches et l'horloge ;
## en bas, la ceinture et les jauges.
const EDGE_TOP := 92.0
const EDGE_BOTTOM := 110.0
const REFRESH := 0.1

var _markers: Array = []
var _t := 0.0
var _ring: MeshInstance3D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = REFRESH
	var w: GameWorld = Game.world as GameWorld
	_markers = w.events.markers() if w and w.events and w.zone else []
	_update_ring(w)
	queue_redraw()


## Cercle au sol autour de la zone de recherche d'une cache signalée.
func _update_ring(w: GameWorld) -> void:
	var area: Dictionary = {}
	for m in _markers:
		if m["kind"] == "stash":
			area = m
	if area.is_empty() or w == null:
		if _ring and is_instance_valid(_ring):
			_ring.queue_free()
		_ring = null
		return
	if _ring == null or not is_instance_valid(_ring) or _ring.get_parent() != w.zone:
		if _ring and is_instance_valid(_ring):
			_ring.queue_free()
		_ring = MeshInstance3D.new()
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var r := float(area.get("radius", 9.0))
		for i in 49:
			var a := TAU * i / 48.0
			im.surface_add_vertex(Vector3(cos(a) * r, 0.07, sin(a) * r))
		im.surface_end()
		_ring.mesh = im
		_ring.material_override = Materials.unshaded(Color(COLORS["stash"], 0.7))
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.zone.add_child(_ring)
	_ring.position = area["pos"]


func _draw() -> void:
	var w: GameWorld = Game.world as GameWorld
	if _markers.is_empty() or w == null or w.camera_rig == null or w.player == null:
		return
	var cam: Camera3D = w.camera_rig.camera
	if cam == null or not cam.is_inside_tree():
		return
	var rect := get_viewport_rect()
	# Rectangle utile (marges inégales) : au-delà, le repère devient une flèche de bord.
	var area := Rect2(Vector2(EDGE, EDGE_TOP), rect.size - Vector2(EDGE * 2.0, EDGE_TOP + EDGE_BOTTOM))
	var center := area.get_center()
	var font := UITheme.font_bold
	for m in _markers:
		var pos: Vector3 = m["pos"]
		var dist := Vector2(pos.x - w.player.global_position.x, pos.z - w.player.global_position.z).length()
		var col: Color = COLORS.get(m["kind"], UITheme.ACCENT)
		if m["kind"] == "stash" and dist < float(m.get("radius", 9.0)):
			continue
		var p3 := pos + Vector3.UP * 2.4
		var behind := cam.is_position_behind(p3)
		var sp := cam.unproject_position(p3)
		var inside := not behind and area.has_point(sp)
		var text := "%s  %d m" % [m["label"], int(round(dist))]
		if inside:
			var d := 11.0
			draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -d), sp + Vector2(d, 0), sp + Vector2(0, d), sp + Vector2(-d, 0)]), col)
			draw_polyline(PackedVector2Array([sp + Vector2(0, -d), sp + Vector2(d, 0), sp + Vector2(0, d), sp + Vector2(-d, 0), sp + Vector2(0, -d)]), Color(0, 0, 0, 0.7), 2.0, true)
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string_outline(font, sp + Vector2(-tw * 0.5, -18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.75))
			draw_string(font, sp + Vector2(-tw * 0.5, -18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col.lightened(0.25))
		else:
			var dir := (sp - center)
			if behind:
				dir = -dir
			if dir.length() < 1.0:
				dir = Vector2.DOWN
			dir = dir.normalized()
			var half := area.size * 0.5
			var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			var tip := center + dir * k
			var side := dir.orthogonal() * 12.0
			draw_colored_polygon(PackedVector2Array([tip + dir * 14.0, tip - dir * 8.0 + side, tip - dir * 8.0 - side]), col)
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var lp := tip - dir * 30.0 - Vector2(tw * 0.5, -6)
			lp.x = clampf(lp.x, 8.0, rect.size.x - tw - 8.0)
			draw_string_outline(font, lp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0, 0, 0, 0.75))
			draw_string(font, lp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col.lightened(0.25))
