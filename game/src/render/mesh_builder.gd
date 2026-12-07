class_name MeshBuilder
extends RefCounted
## Construction de maillages low-poly (ombrage plat, couleurs par sommet).
##
## Tous les modèles du jeu (arbres, rochers, personnages, bâtiments, objets)
## sont générés par code à partir de ces primitives. Chaque face reçoit une légère
## variation de teinte et un matériau de surface (`layer`) : le shader des objets y
## applique la texture correspondante (bois, écorce, roche, béton, métal...).

## Matériaux de surface (couches de la texture « props », voir tools/build_textures.py).
## Codés dans l'alpha des couleurs de sommet : 1 - couche / 16.
enum { PLAIN, WOOD, BARK, ROCK, CONCRETE, BRICK, RUST, PAINTED, CORRUGATED, ROOF, FABRIC, FOLIAGE, MOSS }

var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
## Amplitude de la variation de couleur par face.
var color_jitter := 0.06
## Matériau de surface des faces suivantes (PLAIN = couleur unie).
var layer := PLAIN
var _xform := Transform3D.IDENTITY
var _bone := -1


func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


## Os auquel sont rattachés les sommets suivants (maillage à squelette, poids unique).
## À appeler avant le premier sommet : tout le maillage porte alors des os.
func set_bone(index: int) -> void:
	_bone = index
	st.set_bones(PackedInt32Array([index, 0, 0, 0]))
	st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))


## Transformation appliquée aux primitives suivantes.
func set_transform(t: Transform3D) -> void:
	_xform = t


func reset_transform() -> void:
	_xform = Transform3D.IDENTITY


func _jitter(c: Color) -> Color:
	if color_jitter <= 0.0:
		return c
	var j := rng.randf_range(-color_jitter, color_jitter)
	return Color(clampf(c.r + j, 0, 1), clampf(c.g + j, 0, 1), clampf(c.b + j * 0.8, 0, 1), c.a)


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, jitter: bool = true) -> void:
	a = _xform * a
	b = _xform * b
	c = _xform * c
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var col := _jitter(color) if jitter else color
	col.a = 1.0 - float(layer) / 16.0
	st.set_color(col)
	st.set_normal(n)
	# Godot utilise l'ordre horaire pour les faces avant.
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var col := _jitter(color)
	tri(a, b, c, col, false)
	tri(a, c, d, col, false)


## Boîte centrée sur `center`, éventuellement pivotée (radians, ordre YXZ).
func box(center: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	tapered_box(center - Vector3(0, size.y * 0.5, 0), Vector2(size.x, size.z), Vector2(size.x, size.z), size.y, color, rot)


## Tronc de pyramide : base (largeur, profondeur) en bas, sommet en haut.
## `base_center` est le centre de la face inférieure.
func tapered_box(base_center: Vector3, bottom: Vector2, top: Vector2, height: float, color: Color, rot: Vector3 = Vector3.ZERO, top_offset: Vector3 = Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot)
	var bx := bottom.x * 0.5
	var bz := bottom.y * 0.5
	var tx := top.x * 0.5
	var tz := top.y * 0.5
	var p := [
		Vector3(-bx, 0, -bz), Vector3(bx, 0, -bz), Vector3(bx, 0, bz), Vector3(-bx, 0, bz),
		Vector3(-tx, height, -tz) + top_offset, Vector3(tx, height, -tz) + top_offset,
		Vector3(tx, height, tz) + top_offset, Vector3(-tx, height, tz) + top_offset,
	]
	for i in p.size():
		p[i] = base_center + basis * p[i]
	# Sommets listés dans le sens trigonométrique vus de l'extérieur.
	quad(p[4], p[7], p[6], p[5], color.lightened(0.04))         # dessus (+Y)
	quad(p[0], p[1], p[2], p[3], color.darkened(0.12))          # dessous (-Y)
	quad(p[0], p[4], p[5], p[1], color)                         # avant (-Z)
	quad(p[3], p[2], p[6], p[7], color.darkened(0.05))          # arrière (+Z)
	quad(p[1], p[5], p[6], p[2], color.darkened(0.02))          # droite (+X)
	quad(p[0], p[3], p[7], p[4], color.darkened(0.03))          # gauche (-X)


## Cylindre / cône (r_top = 0) vertical de `segments` côtés.
func cylinder(base_center: Vector3, r_bottom: float, r_top: float, height: float, segments: int, color: Color, cap: bool = true, rot: Vector3 = Vector3.ZERO, wobble: float = 0.0) -> void:
	var basis := Basis.from_euler(rot)
	var bottom: Array[Vector3] = []
	var top: Array[Vector3] = []
	var phase := rng.randf() * TAU
	for i in segments:
		var a := phase + TAU * float(i) / float(segments)
		var w := 1.0 + rng.randf_range(-wobble, wobble)
		bottom.append(base_center + basis * Vector3(cos(a) * r_bottom * w, 0, sin(a) * r_bottom * w))
		top.append(base_center + basis * Vector3(cos(a) * r_top * w, height, sin(a) * r_top * w))
	var top_center := base_center + basis * Vector3(0, height, 0)
	for i in segments:
		var j := (i + 1) % segments
		if r_top <= 0.001:
			tri(bottom[i], top_center, bottom[j], color)
		else:
			quad(bottom[i], top[i], top[j], bottom[j], color)
			if cap:
				tri(top[i], top_center, top[j], color.lightened(0.05))
		if cap:
			tri(bottom[j], base_center, bottom[i], color.darkened(0.15))


## Étage de conifère : cône dont le bord forme une étoile de `points` branches qui
## retombent (pointes plus basses de `droop` mètres que les creux), vu de dessus comme
## un sapin. `base_center` est le centre du bord ; dessous légèrement creusé.
func star_cone(base_center: Vector3, r_outer: float, r_inner: float, height: float, points: int, color: Color, droop: float = 0.2, phase: float = 0.0) -> void:
	var apex := base_center + Vector3(0, height, 0)
	var under := base_center + Vector3(0, height * 0.2, 0)
	var rim: Array[Vector3] = []
	for i in points * 2:
		var a := phase + PI * float(i) / float(points)
		var tip := i % 2 == 0
		var rad := (r_outer if tip else r_inner) * rng.randf_range(0.88, 1.1)
		var y := -droop * rng.randf_range(0.8, 1.2) if tip else rng.randf_range(0.0, 0.1)
		rim.append(base_center + Vector3(cos(a) * rad, y, sin(a) * rad))
	for i in rim.size():
		var j := (i + 1) % rim.size()
		var shade := 1.0 if i % 2 == 0 else 0.9
		tri(rim[i], apex, rim[j], Color(color.r * shade, color.g * shade, color.b * shade))
		tri(rim[j], under, rim[i], color.darkened(0.3))


## Cylindre orienté entre deux points (branches, manches, tuyaux).
func limb(from: Vector3, to: Vector3, r_from: float, r_to: float, segments: int, color: Color) -> void:
	var dir := to - from
	var length := dir.length()
	if length < 0.001:
		return
	var up := dir / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var off := x * cos(a) + z * sin(a)
		ring_a.append(from + off * r_from)
		ring_b.append(to + off * r_to)
	for i in segments:
		var j := (i + 1) % segments
		quad(ring_a[i], ring_b[i], ring_b[j], ring_a[j], color)
		tri(ring_b[i], to, ring_b[j], color.lightened(0.04))


## Icosphère unité : [sommets, faces (triplets d'indices)].
static func _icosphere(subdiv: int) -> Array:
	var verts: Array[Vector3] = []
	var t := (1.0 + sqrt(5.0)) / 2.0
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(v.normalized())
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for s in subdiv:
		var cache := {}
		var new_faces: Array = []
		for f in faces:
			var m: Array[int] = []
			for k in 3:
				var a: int = f[k]
				var b: int = f[(k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not cache.has(key):
					verts.append(((verts[a] + verts[b]) * 0.5).normalized())
					cache[key] = verts.size() - 1
				m.append(cache[key])
			new_faces.append([f[0], m[0], m[2]])
			new_faces.append([f[1], m[1], m[0]])
			new_faces.append([f[2], m[2], m[1]])
			new_faces.append([m[0], m[1], m[2]])
		faces = new_faces
	return [verts, faces]


## Icosphère déformée (sacs, braises, petits volumes mous).
func blob(center: Vector3, radius: Vector3, color: Color, subdiv: int = 1, noise_amp: float = 0.2, flatten_bottom: float = -1.0) -> void:
	var ico := _icosphere(subdiv)
	var verts: Array[Vector3] = ico[0]
	var faces: Array = ico[1]
	var displaced: Array[Vector3] = []
	for v in verts:
		var n := 1.0 + rng.randf_range(-noise_amp, noise_amp)
		var p := Vector3(v.x * radius.x, v.y * radius.y, v.z * radius.z) * n
		if flatten_bottom > -1.0 and p.y < flatten_bottom * radius.y:
			p.y = flatten_bottom * radius.y
		displaced.append(center + p)
	for f in faces:
		var shade := 0.92 + 0.08 * ((verts[f[0]].y + verts[f[1]].y + verts[f[2]].y) / 3.0)
		tri(displaced[f[0]], displaced[f[1]], displaced[f[2]], color * Color(shade, shade, shade, 1.0))


## Rocher taillé : volume arrondi recoupé par des plans (cassures franches, faces planes),
## assis sur le sol. `cuts` : nombre de cassures. Les faces tournées vers le ciel prennent
## `top_layer` / `top_color` (mousse, lichen) si top_layer >= 0.
func rock(center: Vector3, radius: Vector3, color: Color, cuts: int = 7, bottom: float = -0.35, top_layer: int = -1, top_color: Color = Color.WHITE, subdiv: int = 2) -> void:
	var ico := _icosphere(subdiv)
	var verts: Array[Vector3] = ico[0]
	var faces: Array = ico[1]
	var planes: Array = []
	for i in cuts:
		# Cassures surtout sur les flancs et le dessus (le dessous est enterré).
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1.0), rng.randf_range(-1, 1)).normalized()
		var extent := Vector3(n.x * radius.x, n.y * radius.y, n.z * radius.z).length()
		planes.append([n, extent * rng.randf_range(0.6, 0.88)])
	var pts: Array[Vector3] = []
	for v in verts:
		var p := Vector3(v.x * radius.x, v.y * radius.y, v.z * radius.z) * (1.0 + rng.randf_range(-0.06, 0.06))
		for pl in planes:
			var n: Vector3 = pl[0]
			var over := p.dot(n) - float(pl[1])
			if over > 0.0:
				p -= n * over
		p.y = maxf(p.y, bottom * radius.y)
		pts.append(center + p)
	var base_layer := layer
	for f in faces:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			continue
		var up := n.normalized().y
		var col := color.darkened(0.12 * (1.0 - clampf(up, 0.0, 1.0)))
		# Mousse par plaques : seulement une partie des faces tournées vers le ciel.
		if top_layer >= 0 and up > 0.8 and rng.randf() < 0.55:
			layer = top_layer
			col = top_color
		tri(a, b, c, col)
		layer = base_layer


## Plan texturé du feuillage (atlas foliage.png) : coins a, b, c, d dans l'ordre, uv
## rectangle de l'atlas (a = coin haut gauche, b = haut droit, c = bas droit), couleur et
## normale par coin (feuillage « en boule »). Le shader du feuillage dessine les deux faces.
func card(a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, cols: Array, normals: Array) -> void:
	var p := [_xform * a, _xform * b, _xform * c, _xform * d]
	var uvs := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	var alpha := 1.0 - float(layer) / 16.0
	for k in [0, 2, 1, 0, 3, 2]:
		var col: Color = cols[k]
		col.a = alpha
		st.set_color(col)
		st.set_normal((_xform.basis * (normals[k] as Vector3)).normalized())
		st.set_uv(uvs[k])
		st.add_vertex(p[k])


## Brins d'herbe / feuilles : triangle vertical double face.
func blade(base: Vector3, height: float, width: float, angle: float, lean: Vector2, color_base: Color, color_tip: Color) -> void:
	var dir := Vector3(cos(angle), 0, sin(angle)) * width * 0.5
	var a := base - dir
	var b := base + dir
	var tip := base + Vector3(lean.x, height, lean.y)
	var col := _jitter(color_base.lerp(color_tip, 0.5))
	tri(a, tip, b, col, false)
	tri(b, tip, a, col.darkened(0.08), false)


## Tube à ombrage doux (corps des personnages) : suite d'anneaux elliptiques reliés, chacun
## pondéré sur un ou plusieurs os, pour que les articulations plient sans fente.
## Anneau : {"p": centre, "rx": demi-largeur, "rz": demi-profondeur, "col": Color ou
## Callable(Vector3) -> Color, "bones": Array d'indices d'os, "weights": Array de poids}.
## `hint` oriente rx (perpendiculaire au tube) ; cap_start / cap_end : dôme de fermeture
## (hauteur en fraction du rayon ; négatif = extrémité ouverte).
func loft(rings: Array, segments: int, cap_start: float = -1.0, cap_end: float = -1.0, hint: Vector3 = Vector3(0, 0, -1)) -> void:
	var n := rings.size()
	if n < 2:
		return
	# Repère de chaque anneau : [centre, axe x, axe z, rx, rz, anneau, tangente].
	var frames: Array = []
	for i in n:
		var p: Vector3 = rings[i]["p"]
		var t: Vector3
		if i == 0:
			t = (rings[1]["p"] as Vector3) - p
		elif i == n - 1:
			t = p - (rings[n - 2]["p"] as Vector3)
		else:
			t = (rings[i + 1]["p"] as Vector3) - (rings[i - 1]["p"] as Vector3)
		t = t.normalized()
		var h := hint.normalized() if absf(hint.normalized().dot(t)) < 0.9 else Vector3.UP
		var x := h.cross(t).normalized()
		var z := t.cross(x).normalized()
		frames.append([p, x, z, float(rings[i]["rx"]), float(rings[i]["rz"]), rings[i], t])
	var all: Array = []
	if cap_start >= 0.0:
		var f: Array = frames[0]
		var r: float = (f[3] + f[4]) * 0.5
		all.append([f[0] - f[6] * r * cap_start, f[1], f[2], 0.0, 0.0, f[5], f[6]])
		all.append([f[0] - f[6] * r * cap_start * 0.55, f[1], f[2], f[3] * 0.75, f[4] * 0.75, f[5], f[6]])
	all.append_array(frames)
	if cap_end >= 0.0:
		var f: Array = frames[n - 1]
		var r: float = (f[3] + f[4]) * 0.5
		all.append([f[0] + f[6] * r * cap_end * 0.55, f[1], f[2], f[3] * 0.75, f[4] * 0.75, f[5], f[6]])
		all.append([f[0] + f[6] * r * cap_end, f[1], f[2], 0.0, 0.0, f[5], f[6]])
	var m := all.size()
	var pts: Array = []
	for i in m:
		var f: Array = all[i]
		var row := PackedVector3Array()
		for j in segments:
			var a := TAU * float(j) / float(segments)
			row.append((f[0] as Vector3) + (f[1] as Vector3) * cos(a) * float(f[3]) + (f[2] as Vector3) * sin(a) * float(f[4]))
		pts.append(row)
	# Normales lissées (différences centrées). Le repère (tangente, x, z) étant direct,
	# « autour × le long » pointe vers l'extérieur, y compris sur les collerettes plates.
	var nrm: Array = []
	for i in m:
		var f: Array = all[i]
		var row := PackedVector3Array()
		for j in segments:
			var nv: Vector3
			if float(f[3]) <= 0.0 and float(f[4]) <= 0.0:
				nv = (f[6] as Vector3) if i == m - 1 else -(f[6] as Vector3)
			else:
				var along: Vector3 = (pts[mini(i + 1, m - 1)][j] as Vector3) - (pts[maxi(i - 1, 0)][j] as Vector3)
				var around: Vector3 = (pts[i][(j + 1) % segments] as Vector3) - (pts[i][(j + segments - 1) % segments] as Vector3)
				nv = around.cross(along).normalized()
			row.append(nv)
		nrm.append(row)
	# Attributs calculés une fois par sommet de la grille (couleur, os, repère final),
	# puis réutilisés par les six triangles qui le partagent. Os et poids : par anneau.
	var alpha := 1.0 - float(layer) / 16.0
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var COL := PackedColorArray()
	var BI: Array = []
	var BW: Array = []
	for i in m:
		var ring: Dictionary = all[i][5]
		var cv: Variant = ring["col"]
		var is_fn := cv is Callable
		for j in segments:
			var p: Vector3 = pts[i][j]
			var col: Color = (cv as Callable).call(p) if is_fn else (cv as Color)
			col.a = alpha
			COL.append(col)
			P.append(_xform * p)
			N.append((_xform.basis * (nrm[i][j] as Vector3)).normalized())
		var bi := PackedInt32Array([0, 0, 0, 0])
		var bw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var bones: Array = ring["bones"]
		var weights: Array = ring["weights"]
		var total := 0.0
		for k in mini(bones.size(), 4):
			bi[k] = int(bones[k])
			bw[k] = float(weights[k])
			total += bw[k]
		for k in 4:
			bw[k] /= maxf(total, 0.0001)
		for j in segments:
			BI.append(bi)
			BW.append(bw)
	for i in m - 1:
		for j in segments:
			var j1 := (j + 1) % segments
			var a := i * segments + j
			var b := i * segments + j1
			var c := (i + 1) * segments + j1
			var d := (i + 1) * segments + j
			_loft_tri(P, N, COL, BI, BW, a, b, c)
			_loft_tri(P, N, COL, BI, BW, a, c, d)
	# Les primitives suivantes reprennent l'os unique courant.
	if _bone >= 0:
		set_bone(_bone)


func _loft_tri(P: PackedVector3Array, N: PackedVector3Array, COL: PackedColorArray, BI: Array, BW: Array, a: int, b: int, c: int) -> void:
	var g := (P[b] - P[a]).cross(P[c] - P[a])
	if g.length_squared() < 1e-14:
		return
	if g.dot(N[a] + N[b] + N[c]) < 0.0:
		var t := b
		b = c
		c = t
	# Godot : faces avant dans le sens horaire (voir tri()).
	for k in [a, c, b]:
		st.set_color(COL[k])
		st.set_normal(N[k])
		st.set_bones(BI[k])
		st.set_weights(BW[k])
		st.add_vertex(P[k])


func commit() -> ArrayMesh:
	var mesh := st.commit()
	return mesh


static func color(hex: String) -> Color:
	return Color(hex)
