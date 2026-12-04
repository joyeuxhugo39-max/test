class_name HumanoidModel
extends Node3D
## Modèle humanoïde articulé, généré par code, avec animation procédurale.
##
## Utilisé par le joueur, les infectés et les pillards (proportions, couleurs et
## posture différentes). Les animations combinent :
##   - un cycle de locomotion (marche/course/accroupi) calculé à partir de la vitesse ;
##   - une posture de port d'arme (une main, lance, pistolet, fusil) ;
##   - des actions à images-clés (frappe, récolte, tir, soin...) qui émettent
##     `action_impact` au moment du coup puis `action_finished` ;
##   - des réactions (dégâts, mort).
## Repère : le personnage regarde vers -Z, sa droite est +X.

signal action_impact(action: String)
signal action_finished(action: String)
## Une action commence (rejouée chez les autres joueurs en multijoueur).
signal action_started(action: String, duration: float)

enum Style { HUMAN, ZOMBIE }

const DEG := PI / 180.0
const JOINTS := ["spine", "head", "shoulder_l", "elbow_l", "shoulder_r", "elbow_r", "hand_r", "hip_l", "knee_l", "hip_r", "knee_r"]

## Actions à images-clés : [instant normalisé, {articulation: rotation en degrés}].
## « hips » est un décalage vertical du bassin (Vector3.y).
const ACTIONS := {
	"swing": {"impact": 0.52, "keys": [
		[0.0, {}],
		[0.38, {"shoulder_r": Vector3(165, 0, 25), "elbow_r": Vector3(75, 0, 0), "hand_r": Vector3(10, 0, 0), "spine": Vector3(8, 28, 0), "shoulder_l": Vector3(40, 0, -25)}],
		[0.55, {"shoulder_r": Vector3(45, 0, -5), "elbow_r": Vector3(5, 0, 0), "hand_r": Vector3(-75, 0, 0), "spine": Vector3(-14, -30, 0), "shoulder_l": Vector3(-20, 0, -15)}],
		[1.0, {}]]},
	"chop": {"impact": 0.52, "keys": [
		[0.0, {}],
		[0.38, {"shoulder_r": Vector3(120, -40, 55), "elbow_r": Vector3(60, 0, 0), "hand_r": Vector3(-20, 0, 0), "spine": Vector3(0, 45, 0), "shoulder_l": Vector3(70, 30, -20), "elbow_l": Vector3(60, 0, 0)}],
		[0.55, {"shoulder_r": Vector3(80, 40, -10), "elbow_r": Vector3(10, 0, 0), "hand_r": Vector3(-80, 0, 0), "spine": Vector3(-8, -25, 0), "shoulder_l": Vector3(60, 0, -10), "elbow_l": Vector3(40, 0, 0)}],
		[1.0, {}]]},
	"mine": {"impact": 0.55, "keys": [
		[0.0, {}],
		[0.4, {"shoulder_r": Vector3(185, 0, 10), "elbow_r": Vector3(40, 0, 0), "hand_r": Vector3(0, 0, 0), "shoulder_l": Vector3(175, 0, -10), "elbow_l": Vector3(40, 0, 0), "spine": Vector3(10, 0, 0)}],
		[0.57, {"shoulder_r": Vector3(55, 0, -10), "elbow_r": Vector3(5, 0, 0), "hand_r": Vector3(-85, 0, 0), "shoulder_l": Vector3(50, 0, 15), "elbow_l": Vector3(10, 0, 0), "spine": Vector3(-28, 0, 0), "hips": Vector3(0, -0.06, 0)}],
		[1.0, {}]]},
	"thrust": {"impact": 0.5, "keys": [
		[0.0, {}],
		[0.35, {"shoulder_r": Vector3(15, 0, 15), "elbow_r": Vector3(75, 0, 0), "hand_r": Vector3(-90, 0, 0), "spine": Vector3(5, 30, 0), "shoulder_l": Vector3(60, 0, -20), "elbow_l": Vector3(50, 0, 0)}],
		[0.52, {"shoulder_r": Vector3(92, 0, 0), "elbow_r": Vector3(0, 0, 0), "hand_r": Vector3(-92, 0, 0), "spine": Vector3(-15, -15, 0), "shoulder_l": Vector3(80, 0, -30), "elbow_l": Vector3(10, 0, 0), "hips": Vector3(0, -0.04, 0)}],
		[1.0, {}]]},
	"stab": {"impact": 0.45, "keys": [
		[0.0, {}],
		[0.3, {"shoulder_r": Vector3(50, 0, 20), "elbow_r": Vector3(100, 0, 0), "hand_r": Vector3(-60, 0, 0), "spine": Vector3(0, 20, 0)}],
		[0.48, {"shoulder_r": Vector3(88, 0, -5), "elbow_r": Vector3(5, 0, 0), "hand_r": Vector3(-90, 0, 0), "spine": Vector3(-10, -20, 0)}],
		[1.0, {}]]},
	"punch": {"impact": 0.45, "keys": [
		[0.0, {}],
		[0.3, {"shoulder_r": Vector3(40, 0, 25), "elbow_r": Vector3(120, 0, 0), "spine": Vector3(0, 30, 0), "shoulder_l": Vector3(60, 0, -30), "elbow_l": Vector3(110, 0, 0)}],
		[0.48, {"shoulder_r": Vector3(90, 0, 0), "elbow_r": Vector3(5, 0, 0), "spine": Vector3(-10, -30, 0), "shoulder_l": Vector3(50, 0, -30), "elbow_l": Vector3(120, 0, 0)}],
		[1.0, {}]]},
	"gather": {"impact": 0.6, "keys": [
		[0.0, {}],
		[0.3, {"spine": Vector3(-45, 0, 0), "hips": Vector3(0, -0.28, 0), "hip_l": Vector3(70, 0, 0), "knee_l": Vector3(-100, 0, 0), "hip_r": Vector3(40, 0, 0), "knee_r": Vector3(-70, 0, 0), "shoulder_r": Vector3(70, 0, 5), "elbow_r": Vector3(20, 0, 0), "shoulder_l": Vector3(60, 0, -5), "elbow_l": Vector3(30, 0, 0), "head": Vector3(-10, 0, 0)}],
		[0.55, {"spine": Vector3(-50, 0, 0), "hips": Vector3(0, -0.3, 0), "hip_l": Vector3(75, 0, 0), "knee_l": Vector3(-105, 0, 0), "hip_r": Vector3(45, 0, 0), "knee_r": Vector3(-75, 0, 0), "shoulder_r": Vector3(40, 0, 10), "elbow_r": Vector3(70, 0, 0), "shoulder_l": Vector3(80, 0, -5), "elbow_l": Vector3(10, 0, 0), "head": Vector3(-15, 0, 0)}],
		[0.8, {"spine": Vector3(-40, 0, 0), "hips": Vector3(0, -0.24, 0), "hip_l": Vector3(65, 0, 0), "knee_l": Vector3(-95, 0, 0), "hip_r": Vector3(40, 0, 0), "knee_r": Vector3(-65, 0, 0), "shoulder_r": Vector3(55, 0, 5), "elbow_r": Vector3(90, 0, 0), "shoulder_l": Vector3(45, 0, -5), "elbow_l": Vector3(60, 0, 0)}],
		[1.0, {}]]},
	"search": {"impact": 0.75, "keys": [
		[0.0, {}],
		[0.2, {"spine": Vector3(-35, 0, 0), "hips": Vector3(0, -0.22, 0), "hip_l": Vector3(55, 0, 0), "knee_l": Vector3(-85, 0, 0), "hip_r": Vector3(50, 0, 0), "knee_r": Vector3(-80, 0, 0), "shoulder_r": Vector3(75, 0, 10), "elbow_r": Vector3(30, 0, 0), "shoulder_l": Vector3(70, 0, -10), "elbow_l": Vector3(40, 0, 0)}],
		[0.4, {"spine": Vector3(-38, 10, 0), "hips": Vector3(0, -0.22, 0), "hip_l": Vector3(55, 0, 0), "knee_l": Vector3(-85, 0, 0), "hip_r": Vector3(50, 0, 0), "knee_r": Vector3(-80, 0, 0), "shoulder_r": Vector3(55, 0, 20), "elbow_r": Vector3(60, 0, 0), "shoulder_l": Vector3(85, 0, -5), "elbow_l": Vector3(15, 0, 0)}],
		[0.6, {"spine": Vector3(-38, -10, 0), "hips": Vector3(0, -0.22, 0), "hip_l": Vector3(55, 0, 0), "knee_l": Vector3(-85, 0, 0), "hip_r": Vector3(50, 0, 0), "knee_r": Vector3(-80, 0, 0), "shoulder_r": Vector3(85, 0, 5), "elbow_r": Vector3(15, 0, 0), "shoulder_l": Vector3(55, 0, -20), "elbow_l": Vector3(60, 0, 0)}],
		[0.8, {"spine": Vector3(-35, 0, 0), "hips": Vector3(0, -0.22, 0), "hip_l": Vector3(55, 0, 0), "knee_l": Vector3(-85, 0, 0), "hip_r": Vector3(50, 0, 0), "knee_r": Vector3(-80, 0, 0), "shoulder_r": Vector3(70, 0, 10), "elbow_r": Vector3(40, 0, 0), "shoulder_l": Vector3(70, 0, -10), "elbow_l": Vector3(40, 0, 0)}],
		[1.0, {}]]},
	"use": {"impact": 0.6, "keys": [
		[0.0, {}],
		[0.35, {"shoulder_r": Vector3(70, 0, -25), "elbow_r": Vector3(135, 0, 0), "head": Vector3(12, 0, 0)}],
		[0.75, {"shoulder_r": Vector3(75, 0, -28), "elbow_r": Vector3(140, 0, 0), "head": Vector3(18, 0, 0)}],
		[1.0, {}]]},
	"bandage": {"impact": 0.85, "keys": [
		[0.0, {}],
		[0.2, {"shoulder_l": Vector3(45, 0, 20), "elbow_l": Vector3(90, 0, 0), "shoulder_r": Vector3(50, 0, -25), "elbow_r": Vector3(100, 0, 0), "head": Vector3(-25, 0, 0), "spine": Vector3(-10, 0, 0)}],
		[0.4, {"shoulder_l": Vector3(45, 0, 20), "elbow_l": Vector3(90, 0, 0), "shoulder_r": Vector3(65, 0, -10), "elbow_r": Vector3(80, 0, 0), "head": Vector3(-25, 0, 0), "spine": Vector3(-10, 0, 0)}],
		[0.6, {"shoulder_l": Vector3(45, 0, 20), "elbow_l": Vector3(90, 0, 0), "shoulder_r": Vector3(40, 0, -30), "elbow_r": Vector3(110, 0, 0), "head": Vector3(-25, 0, 0), "spine": Vector3(-10, 0, 0)}],
		[0.8, {"shoulder_l": Vector3(45, 0, 20), "elbow_l": Vector3(90, 0, 0), "shoulder_r": Vector3(65, 0, -10), "elbow_r": Vector3(80, 0, 0), "head": Vector3(-25, 0, 0), "spine": Vector3(-10, 0, 0)}],
		[1.0, {}]]},
	"shoot": {"impact": 0.0, "keys": [
		[0.0, {"shoulder_r": Vector3(105, 0, 0), "hand_r": Vector3(-75, 0, 0), "spine": Vector3(6, 0, 0)}],
		[1.0, {}]]},
	"reload": {"impact": 0.9, "keys": [
		[0.0, {}],
		[0.2, {"shoulder_r": Vector3(45, 0, -10), "elbow_r": Vector3(70, 0, 0), "hand_r": Vector3(-30, 0, 0), "shoulder_l": Vector3(35, 0, 20), "elbow_l": Vector3(70, 0, 0), "head": Vector3(-25, 0, 0)}],
		[0.5, {"shoulder_r": Vector3(45, 0, -10), "elbow_r": Vector3(70, 0, 0), "hand_r": Vector3(-30, 0, 0), "shoulder_l": Vector3(10, 0, 10), "elbow_l": Vector3(30, 0, 0), "head": Vector3(-25, 0, 0)}],
		[0.75, {"shoulder_r": Vector3(45, 0, -10), "elbow_r": Vector3(70, 0, 0), "hand_r": Vector3(-30, 0, 0), "shoulder_l": Vector3(40, 0, 25), "elbow_l": Vector3(80, 0, 0), "head": Vector3(-25, 0, 0)}],
		[1.0, {}]]},
	"claw": {"impact": 0.55, "keys": [
		[0.0, {}],
		[0.4, {"shoulder_r": Vector3(150, 0, 20), "elbow_r": Vector3(40, 0, 0), "shoulder_l": Vector3(145, 0, -20), "elbow_l": Vector3(40, 0, 0), "spine": Vector3(15, 0, 0), "head": Vector3(15, 0, 0)}],
		[0.58, {"shoulder_r": Vector3(70, 0, -10), "elbow_r": Vector3(10, 0, 0), "shoulder_l": Vector3(65, 0, 10), "elbow_l": Vector3(10, 0, 0), "spine": Vector3(-30, 0, 0), "head": Vector3(-10, 0, 0), "hips": Vector3(0, -0.05, 0)}],
		[1.0, {}]]},
	"slam": {"impact": 0.6, "keys": [
		[0.0, {}],
		[0.45, {"shoulder_r": Vector3(185, 0, 15), "elbow_r": Vector3(30, 0, 0), "shoulder_l": Vector3(185, 0, -15), "elbow_l": Vector3(30, 0, 0), "spine": Vector3(20, 0, 0), "head": Vector3(20, 0, 0)}],
		[0.62, {"shoulder_r": Vector3(60, 0, -5), "elbow_r": Vector3(0, 0, 0), "shoulder_l": Vector3(60, 0, 5), "elbow_l": Vector3(0, 0, 0), "spine": Vector3(-40, 0, 0), "hips": Vector3(0, -0.15, 0), "hip_l": Vector3(40, 0, 0), "knee_l": Vector3(-50, 0, 0), "hip_r": Vector3(-10, 0, 0), "knee_r": Vector3(-30, 0, 0)}],
		[1.0, {}]]},
	"scream": {"impact": 0.3, "keys": [
		[0.0, {}],
		[0.25, {"spine": Vector3(25, 0, 0), "head": Vector3(35, 0, 0), "shoulder_r": Vector3(40, 0, 60), "elbow_r": Vector3(40, 0, 0), "shoulder_l": Vector3(40, 0, -60), "elbow_l": Vector3(40, 0, 0)}],
		[0.8, {"spine": Vector3(28, 0, 0), "head": Vector3(40, 0, 0), "shoulder_r": Vector3(45, 0, 65), "elbow_r": Vector3(45, 0, 0), "shoulder_l": Vector3(45, 0, -65), "elbow_l": Vector3(45, 0, 0)}],
		[1.0, {}]]},
	"dodge": {"impact": 0.0, "keys": [
		[0.0, {}],
		[0.3, {"spine": Vector3(-35, 0, 0), "hips": Vector3(0, -0.3, 0), "hip_l": Vector3(70, 0, 0), "knee_l": Vector3(-110, 0, 0), "hip_r": Vector3(-20, 0, 0), "knee_r": Vector3(-60, 0, 0), "shoulder_r": Vector3(40, 0, 30), "shoulder_l": Vector3(40, 0, -30), "head": Vector3(-15, 0, 0)}],
		[1.0, {}]]},
	"sleep": {"impact": 0.0, "loop": true, "keys": [
		[0.0, {"spine": Vector3(-10, 0, 0), "head": Vector3(-30, 0, 0)}],
		[1.0, {"spine": Vector3(-12, 0, 0), "head": Vector3(-32, 0, 0)}]]},
}

@export var style := Style.HUMAN
var skin_color := Color("c09a7a")
var shirt_color := Color("4d5243")
var pants_color := Color("3a4a5e")
var boots_color := Color("2b2520")
var hair_color := Color("2a2018")
## Facteur de carrure (largeur du torse et des membres).
var bulk := 1.0
## Courbure du dos (posture voûtée des infectés).
var hunch := 0.0
## Boiterie (asymétrie de la démarche).
var limp := 0.0
var eye_color := Color(0, 0, 0)

## Squelette animé ; le corps entier est un seul maillage pondéré (voir SkinnedRig).
var skeleton: Skeleton3D
## Point d'attache de l'objet tenu (suit l'os de la main droite).
var hand_mount: Node3D
var material: ShaderMaterial
var _bones: Dictionary = {}
var _hips_bone := 0
# Accessoires portés : couvre-chef, sac à dos, gilet (identifiants d'objet).
var _acc_head := ""
var _acc_back := ""
var _acc_vest := ""

# Entrées d'animation
var move_velocity := Vector3.ZERO   ## vitesse dans le repère global
var sprinting := false
var sneaking := false
var aiming := false
var hold_style := "none"

var _pose: Dictionary = {}
var _hips_offset := 0.0
var _phase := 0.0
var _action := ""
var _action_t := 0.0
var _action_dur := 1.0
var _action_impact := 0.5
var _impact_sent := false
var _action_loop := false
var _hit := 0.0
var _flash := 0.0
var _dead := false
var _death_t := 0.0
var _death_dir := 1.0
var _time := 0.0
var _seed := 0.0
var _held_id := ""


func _ready() -> void:
	_seed = randf() * 100.0
	build()


## (Re)construit le personnage selon ses couleurs, proportions et accessoires.
## Les nœuds ajoutés de l'extérieur et marqués « attachment » (lampe torche) sont conservés.
func build() -> void:
	for c in get_children():
		if not c.has_meta("attachment"):
			c.queue_free()
	material = Materials.character()
	if style == Style.ZOMBIE:
		material.set_shader_parameter("eye_glow", eye_color if eye_color != Color(0, 0, 0) else Color(0.9, 0.25, 0.1))
	var w := bulk
	var rig := SkinnedRig.new()
	rig.bone("hips", "", Vector3(0, 0.93, 0))
	rig.part("hips", "pelvis", func(b: MeshBuilder) -> void:
		b.tapered_box(Vector3(0, -0.1, 0), Vector2(0.32 * w, 0.2 * w), Vector2(0.34 * w, 0.21 * w), 0.2, pants_color))
	rig.bone("spine", "hips", Vector3(0, 0.08, 0))
	rig.part("spine", "torso", func(b: MeshBuilder) -> void:
		b.tapered_box(Vector3(0, 0.0, 0), Vector2(0.33 * w, 0.2 * w), Vector2(0.44 * w, 0.25 * w), 0.5, shirt_color)
		b.box(Vector3(0, 0.03, 0), Vector3(0.345 * w, 0.06, 0.205 * w), pants_color.darkened(0.3)))
	rig.bone("head", "spine", Vector3(0, 0.55, 0))
	var zombie := style == Style.ZOMBIE
	rig.part("head", "head", func(b: MeshBuilder) -> void:
		b.box(Vector3(0, 0.03, 0), Vector3(0.11, 0.08, 0.11), skin_color.darkened(0.08))
		b.tapered_box(Vector3(0, 0.06, 0), Vector2(0.2, 0.22), Vector2(0.21, 0.23), 0.25, skin_color)
		b.box(Vector3(0, 0.29, 0.01), Vector3(0.22, 0.05, 0.24), hair_color)
		b.box(Vector3(0, 0.22, 0.1), Vector3(0.22, 0.12, 0.05), hair_color)
		var eye := Color(1, 0, 0) if zombie else Color("1a1512")
		b.box(Vector3(-0.05, 0.18, -0.112), Vector3(0.04, 0.025, 0.01), eye)
		b.box(Vector3(0.05, 0.18, -0.112), Vector3(0.04, 0.025, 0.01), eye))
	for side in [-1, 1]:
		var sname := "l" if side < 0 else "r"
		rig.bone("shoulder_" + sname, "spine", Vector3(0.25 * w * side, 0.44, 0))
		rig.part("shoulder_" + sname, "upper_arm_" + sname, func(b: MeshBuilder) -> void:
			b.tapered_box(Vector3(0, -0.3, 0), Vector2(0.09 * w, 0.09 * w), Vector2(0.12 * w, 0.12 * w), 0.32, shirt_color))
		rig.bone("elbow_" + sname, "shoulder_" + sname, Vector3(0, -0.29, 0))
		rig.part("elbow_" + sname, "forearm_" + sname, func(b: MeshBuilder) -> void:
			b.tapered_box(Vector3(0, -0.27, 0), Vector2(0.075 * w, 0.075 * w), Vector2(0.095 * w, 0.095 * w), 0.27, skin_color)
			b.box(Vector3(0, -0.06, 0), Vector3(0.1 * w, 0.12, 0.1 * w), shirt_color.darkened(0.05))
			b.box(Vector3(0, -0.31, -0.01), Vector3(0.08, 0.09, 0.07), skin_color.darkened(0.05)))
		if side > 0:
			rig.bone("hand_r", "elbow_r", Vector3(0, -0.31, 0))
		rig.bone("hip_" + sname, "hips", Vector3(0.1 * w * side, -0.08, 0))
		rig.part("hip_" + sname, "thigh_" + sname, func(b: MeshBuilder) -> void:
			b.tapered_box(Vector3(0, -0.44, 0), Vector2(0.12 * w, 0.13 * w), Vector2(0.15 * w, 0.16 * w), 0.44, pants_color))
		rig.bone("knee_" + sname, "hip_" + sname, Vector3(0, -0.43, 0))
		rig.part("knee_" + sname, "shin_" + sname, func(b: MeshBuilder) -> void:
			b.tapered_box(Vector3(0, -0.4, 0), Vector2(0.1 * w, 0.11 * w), Vector2(0.125 * w, 0.13 * w), 0.4, pants_color.darkened(0.05))
			b.box(Vector3(0, -0.4, -0.05), Vector3(0.12 * w, 0.09, 0.25), boots_color)
			b.box(Vector3(0, -0.32, 0.0), Vector3(0.125 * w, 0.1, 0.14), boots_color))
	if _acc_head != "":
		var hdef := Database.get_item(_acc_head)
		var hcol := Color(str(hdef.wear.get("color", "555555"))) if hdef else Color.GRAY
		rig.part("head", "acc_head", _build_headgear.bind(_acc_head, hcol))
	if _acc_back != "":
		rig.part("spine", "acc_back", _build_backpack.bind(_acc_back))
	if _acc_vest != "":
		rig.part("spine", "acc_vest", _build_vest.bind(_acc_vest))
	skeleton = rig.skeleton
	skeleton.name = "Skeleton"
	add_child(skeleton)
	var key := "h|%d|%s|%s|%s|%s|%s|%.3f|%s|%s|%s" % [style, skin_color.to_html(), shirt_color.to_html(), pants_color.to_html(),
		boots_color.to_html(), hair_color.to_html(), bulk, _acc_head, _acc_back, _acc_vest]
	rig.finish(key, material, 0.03)
	_bones = rig.bones
	_hips_bone = int(_bones["hips"])
	hand_mount = Node3D.new()
	hand_mount.name = "HandMount"
	rig.attachment("hand_r").add_child(hand_mount)
	for j in JOINTS:
		_pose[j] = Vector3.ZERO
	if _held_id != "":
		set_held_item(_held_id)


# --- Apparence ------------------------------------------------------------------

## Change l'objet tenu en main (identifiant d'objet, ou "" pour mains nues).
func set_held_item(item_id: String) -> void:
	_held_id = item_id
	if hand_mount == null:
		return
	for c in hand_mount.get_children():
		c.queue_free()
	hold_style = "none"
	if item_id == "":
		return
	var def := Database.get_item(item_id)
	if def == null:
		return
	var model := ModelFactory.instantiate("held_" + item_id)
	model.rotation_degrees = Vector3(0, 0, 0)
	hand_mount.add_child(model)
	if def.is_firearm():
		hold_style = "rifle" if str(def.weapon.get("anim", "")) == "rifle" else "pistol"
	elif str(def.weapon.get("anim", "")) == "thrust":
		hold_style = "spear"
	elif def.tags.has("flashlight"):
		hold_style = "light"
	else:
		hold_style = "one_hand"


## Accessoires visibles selon l'équipement porté (couvre-chef, sac à dos, gilet).
func set_equipment(head_id: String, body_id: String, legs_id: String, back_id: String) -> void:
	var changed := false
	if style == Style.HUMAN:
		var body_def := Database.get_item(body_id)
		var legs_def := Database.get_item(legs_id)
		var new_shirt := Color(str(body_def.wear.get("color", "4d5243"))) if body_def else Color("4d5243")
		var new_pants := Color(str(legs_def.wear.get("color", "3a3a36"))) if legs_def else Color("3a3a36")
		if new_shirt != shirt_color or new_pants != pants_color:
			shirt_color = new_shirt
			pants_color = new_pants
			changed = true
	var vest := body_id if body_id == "makeshift_armor" or body_id == "military_vest" else ""
	if head_id != _acc_head or back_id != _acc_back or vest != _acc_vest:
		_acc_head = head_id
		_acc_back = back_id
		_acc_vest = vest
		changed = true
	# Avant l'entrée dans l'arbre, _ready() construira le modèle avec ces réglages.
	if changed and is_node_ready():
		build()


func _build_headgear(b: MeshBuilder, id: String, col: Color) -> void:
	match id:
		"gas_mask":
			b.box(Vector3(0, 0.14, -0.12), Vector3(0.18, 0.16, 0.06), col)
			b.cylinder(Vector3(0, 0.08, -0.17), 0.05, 0.045, 0.08, 6, Color("3a3a36"), true, Vector3(PI / 2, 0, 0))
			b.box(Vector3(-0.045, 0.19, -0.155), Vector3(0.06, 0.05, 0.01), Color("2a3a3a"))
			b.box(Vector3(0.045, 0.19, -0.155), Vector3(0.06, 0.05, 0.01), Color("2a3a3a"))
		"military_helmet", "hard_hat":
			b.tapered_box(Vector3(0, 0.25, 0.0), Vector2(0.27, 0.29), Vector2(0.2, 0.22), 0.13, col)
			b.box(Vector3(0, 0.25, -0.02), Vector3(0.3, 0.025, 0.32), col.darkened(0.1))
		_:
			b.tapered_box(Vector3(0, 0.24, 0.0), Vector2(0.24, 0.26), Vector2(0.16, 0.18), 0.12, col)
			b.box(Vector3(0, 0.25, 0), Vector3(0.245, 0.04, 0.265), col.darkened(0.15))


func _build_backpack(b: MeshBuilder, id: String) -> void:
	var def := Database.get_item(id)
	var col := Color(str(def.wear.get("color", "5a3a2a"))) if def else Color.SADDLE_BROWN
	var size := 1.0 if id == "fiber_bag" else (1.25 if id == "backpack" else 1.4)
	b.box(Vector3(0, 0.28, 0.2 * bulk), Vector3(0.3, 0.36, 0.16) * size, col)
	b.box(Vector3(0, 0.15, 0.27 * bulk), Vector3(0.24, 0.12, 0.06) * size, col.darkened(0.12))
	b.box(Vector3(0, 0.48 * size, 0.2 * bulk), Vector3(0.28, 0.06, 0.14) * size, col.lightened(0.06))


func _build_vest(b: MeshBuilder, id: String) -> void:
	var col := Color("4a4c44") if id == "makeshift_armor" else Color("3a4430")
	b.tapered_box(Vector3(0, 0.1, 0), Vector2(0.36 * bulk, 0.23 * bulk), Vector2(0.46 * bulk, 0.28 * bulk), 0.36, col)
	if id == "makeshift_armor":
		for i in 3:
			b.box(Vector3(-0.1 + i * 0.1, 0.28, -0.145 * bulk), Vector3(0.09, 0.09, 0.02), Color("6a4a30"))


# --- Animation ------------------------------------------------------------------

## Lance une action à images-clés. duration : durée en secondes.
func play_action(action: String, duration: float) -> void:
	if not ACTIONS.has(action) or _dead:
		return
	_action = action
	_action_t = 0.0
	_action_dur = maxf(duration, 0.05)
	_action_impact = float(ACTIONS[action]["impact"])
	_action_loop = ACTIONS[action].get("loop", false)
	_impact_sent = false
	action_started.emit(action, _action_dur)


## Instant (0-1) où une action porte son coup.
func impact_fraction(action: String) -> float:
	return float(ACTIONS.get(action, {}).get("impact", 0.5))


func stop_action() -> void:
	if _action != "":
		var a := _action
		_action = ""
		action_finished.emit(a)


func current_action() -> String:
	return _action


func is_busy() -> bool:
	return _action != ""


func flash(amount: float = 1.0) -> void:
	_flash = maxf(_flash, amount)


## Réaction aux dégâts (recul du buste).
func hit_reaction(strength: float = 1.0) -> void:
	_hit = clampf(strength, 0.3, 1.5)
	flash(1.0)


func die(backward: bool = true) -> void:
	_dead = true
	_death_t = 0.0
	_death_dir = 1.0 if backward else -1.0
	_action = ""


func revive() -> void:
	_dead = false
	_death_t = 0.0
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	set_dissolve(0.0)


func set_dissolve(v: float) -> void:
	if material:
		material.set_shader_parameter("dissolve", v)


func _process(delta: float) -> void:
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		material.set_shader_parameter("flash", _flash)
	if _hit > 0.0:
		_hit = maxf(0.0, _hit - delta * 4.0)
	if skeleton == null:
		return
	var target := _compute_pose(delta)
	var k := 1.0 - exp(-(28.0 if _action != "" else 14.0) * delta)
	for j in JOINTS:
		var v: Vector3 = (_pose[j] as Vector3).lerp(target.get(j, Vector3.ZERO), k)
		_pose[j] = v
		skeleton.set_bone_pose_rotation(_bones[j], Quaternion.from_euler(v * DEG))
	_hips_offset = lerpf(_hips_offset, float(target.get("hips", Vector3.ZERO).y), k)
	skeleton.set_bone_pose_position(_hips_bone, Vector3(0, 0.93 + _hips_offset, 0))
	if _dead:
		_death_t = minf(_death_t + delta * 2.2, 1.0)
		var e := 1.0 - pow(1.0 - _death_t, 3.0)
		rotation.x = deg_to_rad(82.0) * e * _death_dir
		position.y = 0.12 * e
		position.z = 0.55 * e * _death_dir


func _compute_pose(delta: float) -> Dictionary:
	var pose := {}
	for j in JOINTS:
		pose[j] = Vector3.ZERO
	pose["hips"] = Vector3.ZERO
	if _dead:
		pose["shoulder_l"] = Vector3(160, 0, -40)
		pose["shoulder_r"] = Vector3(150, 0, 50)
		pose["elbow_l"] = Vector3(30, 0, 0)
		pose["elbow_r"] = Vector3(20, 0, 0)
		pose["hip_l"] = Vector3(10, 0, -8)
		pose["hip_r"] = Vector3(-5, 0, 10)
		pose["knee_l"] = Vector3(-20, 0, 0)
		pose["head"] = Vector3(-15, 25, 0)
		return pose

	# Vitesse locale (repère du personnage : avant = -Z).
	var local_v := global_transform.basis.inverse() * move_velocity
	var speed := Vector2(local_v.x, local_v.z).length()
	var forward := -local_v.z
	var side := local_v.x
	var zombie := style == Style.ZOMBIE

	# Respiration au repos
	var breath := sin(_time * 1.8 + _seed) * 1.5
	pose["spine"] = Vector3(breath - hunch, 0, 0)
	pose["head"] = Vector3(-breath * 0.5 + hunch * 0.6, 0, 0)
	pose["shoulder_l"] = Vector3(0, 0, -6)
	pose["shoulder_r"] = Vector3(0, 0, 6)
	pose["elbow_l"] = Vector3(8, 0, 0)
	pose["elbow_r"] = Vector3(8, 0, 0)
	if zombie:
		pose["head"] += Vector3(0, sin(_time * 0.7 + _seed) * 12.0, sin(_time * 0.9 + _seed) * 10.0 + 8.0)

	# Locomotion
	if speed > 0.15:
		var stride := 1.0 if not sprinting else 1.35
		var rate := 7.2 if sprinting else (5.0 if sneaking else 6.0)
		if zombie:
			rate *= 0.8
		_phase += delta * rate * clampf(speed / 2.0, 0.5, 2.2)
		var amp := clampf(speed / 4.0, 0.35, 1.0) * stride
		var dir_sign := 1.0 if forward >= -0.2 else -1.0
		var s := sin(_phase) * dir_sign
		var c := cos(_phase)
		var leg_amp := 38.0 * amp
		var limp_l := 1.0 - limp * 0.5
		pose["hip_l"] = Vector3(s * leg_amp * limp_l, 0, -side * 3.0)
		pose["hip_r"] = Vector3(-s * leg_amp, 0, -side * 3.0)
		pose["knee_l"] = Vector3(-maxf(0.0, -c) * 55.0 * amp - 5.0, 0, 0)
		pose["knee_r"] = Vector3(-maxf(0.0, c) * 55.0 * amp - 5.0, 0, 0)
		pose["hips"] = Vector3(0, -absf(sin(_phase)) * 0.045 * amp - (0.18 if sneaking else 0.0), 0)
		var lean := -forward * (5.0 if not sprinting else 9.0)
		pose["spine"] += Vector3(lean - (14.0 if sneaking else 0.0), s * 4.0, side * -3.0)
		pose["shoulder_l"] += Vector3(-s * 32.0 * amp, 0, 0)
		pose["shoulder_r"] += Vector3(s * 32.0 * amp, 0, 0)
		pose["elbow_l"] += Vector3(15.0 + (35.0 if sprinting else 0.0), 0, 0)
		pose["elbow_r"] += Vector3(15.0 + (35.0 if sprinting else 0.0), 0, 0)
		if limp > 0.0:
			pose["spine"] += Vector3(0, 0, sin(_phase) * 8.0 * limp)
	elif sneaking:
		pose["hips"] = Vector3(0, -0.2, 0)
		pose["hip_l"] = Vector3(35, 0, 0)
		pose["knee_l"] = Vector3(-60, 0, 0)
		pose["hip_r"] = Vector3(20, 0, 0)
		pose["knee_r"] = Vector3(-45, 0, 0)
		pose["spine"] += Vector3(-15, 0, 0)

	# Posture des bras
	if zombie:
		var reach := 80.0 + sin(_time * 1.3 + _seed) * 8.0
		pose["shoulder_l"] = Vector3(reach, 0, 8)
		pose["shoulder_r"] = Vector3(reach - 10.0, 0, -8)
		pose["elbow_l"] = Vector3(15, 0, 0)
		pose["elbow_r"] = Vector3(25, 0, 0)
	else:
		match hold_style:
			"one_hand":
				pose["shoulder_r"] = Vector3(18 + pose["shoulder_r"].x * 0.4, 0, 8)
				pose["elbow_r"] = Vector3(40, 0, 0)
				pose["hand_r"] = Vector3(-20, 0, 0)
			"spear":
				pose["shoulder_r"] = Vector3(25, 0, 10)
				pose["elbow_r"] = Vector3(70, 0, 0)
				pose["hand_r"] = Vector3(-95, 0, 0)
			"light":
				pose["shoulder_r"] = Vector3(55, 0, 5)
				pose["elbow_r"] = Vector3(25, 0, 0)
				pose["hand_r"] = Vector3(-80, 0, 0)
			"pistol":
				if aiming:
					pose["shoulder_r"] = Vector3(88, 0, -4)
					pose["elbow_r"] = Vector3(2, 0, 0)
					pose["hand_r"] = Vector3(-88, 0, 0)
					pose["shoulder_l"] = Vector3(75, 0, 30)
					pose["elbow_l"] = Vector3(25, 0, 0)
					pose["spine"] += Vector3(0, -10, 0)
				else:
					pose["shoulder_r"] = Vector3(20, 0, 8)
					pose["elbow_r"] = Vector3(45, 0, 0)
					pose["hand_r"] = Vector3(-55, 0, 0)
			"rifle":
				if aiming:
					pose["shoulder_r"] = Vector3(70, 25, 10)
					pose["elbow_r"] = Vector3(55, 0, 0)
					pose["hand_r"] = Vector3(-120, 0, 0)
					pose["shoulder_l"] = Vector3(82, 0, 40)
					pose["elbow_l"] = Vector3(15, 0, 0)
					pose["spine"] += Vector3(0, -20, 0)
					pose["head"] += Vector3(-5, 15, 0)
				else:
					pose["shoulder_r"] = Vector3(25, 0, 10)
					pose["elbow_r"] = Vector3(60, 0, 0)
					pose["hand_r"] = Vector3(-60, 0, 0)
					pose["shoulder_l"] = Vector3(45, 0, 35)
					pose["elbow_l"] = Vector3(50, 0, 0)

	# Action à images-clés
	if _action != "":
		_action_t += delta / _action_dur
		if not _impact_sent and _action_t >= _action_impact:
			_impact_sent = true
			action_impact.emit(_action)
		if _action_t >= 1.0:
			if _action_loop:
				_action_t = fmod(_action_t, 1.0)
			else:
				var finished := _action
				_action = ""
				action_finished.emit(finished)
		if _action != "":
			_apply_keys(pose, ACTIONS[_action]["keys"], _action_t)

	# Recul suite à un coup
	if _hit > 0.0:
		pose["spine"] += Vector3(18.0 * _hit, 0, 6.0 * _hit)
		pose["head"] += Vector3(22.0 * _hit, 0, 0)
		pose["shoulder_l"] += Vector3(-15.0 * _hit, 0, -20.0 * _hit)
		pose["shoulder_r"] += Vector3(-15.0 * _hit, 0, 20.0 * _hit)
	return pose


## Interpole les images-clés ; une image vide {} signifie « pose de base ».
func _apply_keys(pose: Dictionary, keys: Array, t: float) -> void:
	var a: Array = keys[0]
	var b: Array = keys[keys.size() - 1]
	for i in keys.size() - 1:
		if t >= float(keys[i][0]) and t <= float(keys[i + 1][0]):
			a = keys[i]
			b = keys[i + 1]
			break
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var f := clampf((t - float(a[0])) / span, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var ka: Dictionary = a[1]
	var kb: Dictionary = b[1]
	var names := {}
	for n in ka:
		names[n] = true
	for n in kb:
		names[n] = true
	for n in names:
		var base: Vector3 = pose.get(n, Vector3.ZERO)
		var va: Vector3 = ka.get(n, base)
		var vb: Vector3 = kb.get(n, base)
		pose[n] = va.lerp(vb, f)
