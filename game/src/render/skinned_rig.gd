class_name SkinnedRig
extends RefCounted
## Construit un squelette (Skeleton3D) et un maillage unique pondéré pour un modèle
## articulé généré par code : chaque pièce est rattachée rigidement à un os.
##
## Un seul MeshInstance3D par personnage (au lieu d'un par membre) : un seul appel de
## rendu par passe et une seule mise à jour de squelette par image. Les maillages
## identiques (même type d'ennemi, mêmes couleurs) sont partagés via un cache.

const CACHE_LIMIT := 96

static var _mesh_cache: Dictionary = {}

var skeleton := Skeleton3D.new()
## Index des os par nom.
var bones: Dictionary = {}
## Position de repos de chaque os dans le repère du squelette.
var _rest: Dictionary = {}
var _parts: Array = []


## Ajoute un os (rotation de repos nulle) à `pos` relativement à son parent.
func bone(bone_name: String, parent_name: String, pos: Vector3) -> int:
	var idx := skeleton.get_bone_count()
	skeleton.add_bone(bone_name)
	var origin := pos
	if parent_name != "":
		skeleton.set_bone_parent(idx, bones[parent_name])
		origin += _rest[parent_name]
	skeleton.set_bone_rest(idx, Transform3D(Basis(), pos))
	skeleton.reset_bone_pose(idx)
	bones[bone_name] = idx
	_rest[bone_name] = origin
	return idx


## Position de repos d'un os dans le repère du squelette.
func rest(bone_name: String) -> Vector3:
	return _rest[bone_name]


## Pièce de maillage rattachée à un os ; `builder` reçoit un MeshBuilder dont le
## repère est celui de l'os au repos. `seed_name` fixe la variation de teinte.
## Avec un os vide (""), le repère est celui du squelette et chaque sommet porte ses
## propres os (MeshBuilder.loft) ; les pièces à os unique appellent set_bone().
func part(bone_name: String, seed_name: String, builder: Callable) -> void:
	_parts.append([bone_name, seed_name, builder])


## Construit (ou reprend du cache) le maillage unique et l'ajoute au squelette.
func finish(cache_key: String, material: Material, jitter: float) -> MeshInstance3D:
	var mesh: ArrayMesh = _mesh_cache.get(cache_key) if cache_key != "" else null
	if mesh == null:
		var b := MeshBuilder.new(0)
		b.color_jitter = jitter
		for p in _parts:
			b.rng.seed = hash(p[1])
			if p[0] == "":
				# Pièce décrite dans le repère du squelette (corps lissé, poids par sommet).
				b.set_bone(0)
				b.reset_transform()
			else:
				b.set_bone(bones[p[0]])
				b.set_transform(Transform3D(Basis(), _rest[p[0]]))
			(p[2] as Callable).call(b)
		b.reset_transform()
		# Sommets partagés (corps lissé) : indexation, 3 à 5 fois moins de sommets à animer.
		b.st.index()
		# Niveaux de détail : vu de loin (caméra plongeante), le personnage est dessiné avec
		# bien moins de triangles ; le moteur choisit selon sa taille à l'écran.
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, b.st.commit_to_arrays())
		var rest: Array = []
		for i in skeleton.get_bone_count():
			rest.append(skeleton.get_bone_global_rest(i))
		im.generate_lods(25.0, 60.0, rest)
		mesh = im.get_mesh()
		if cache_key != "":
			if _mesh_cache.size() >= CACHE_LIMIT:
				_mesh_cache.clear()
			_mesh_cache[cache_key] = mesh
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	mi.material_override = material
	# Le chemin par défaut est vide : sans lui, aucune peau n'est créée et le maillage reste au repos.
	mi.skeleton = NodePath("..")
	# Les membres peuvent sortir de la boîte englobante de repos (bras levés, chute).
	mi.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.8, 2.8))
	skeleton.add_child(mi)
	return mi


## Point d'attache suivant un os (objet tenu en main...).
func attachment(bone_name: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone_name
	skeleton.add_child(a)
	return a
