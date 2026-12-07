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
## Un pied touche le sol (sons de pas calés sur l'animation).
signal footstep

enum Style { HUMAN, ZOMBIE }

const DEG := PI / 180.0
const JOINTS := ["spine", "head", "shoulder_l", "elbow_l", "shoulder_r", "elbow_r", "hand_r", "hip_l", "knee_l", "hip_r", "knee_r"]

## Actions à images-clés : [instant normalisé, {articulation: rotation en degrés}].
## « hips » est un décalage du bassin (mètres), « pelvis » sa rotation (degrés) : tout
## le corps pivote autour du bassin (roulade, chute au sol).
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
	# Revers horizontal (2e coup d'un enchaînement) : l'arme part de la gauche vers la droite.
	"swing_b": {"impact": 0.48, "keys": [
		[0.0, {}],
		[0.32, {"shoulder_r": Vector3(95, 0, -45), "elbow_r": Vector3(100, 0, 0), "hand_r": Vector3(-30, 0, 0), "spine": Vector3(4, 35, 0), "shoulder_l": Vector3(30, 0, -20), "head": Vector3(0, -15, 0)}],
		[0.5, {"shoulder_r": Vector3(85, 0, 55), "elbow_r": Vector3(8, 0, 0), "hand_r": Vector3(-70, 0, 0), "spine": Vector3(-10, -35, 0), "shoulder_l": Vector3(10, 0, -30), "hips": Vector3(0, -0.04, 0)}],
		[1.0, {}]]},
	# Coup final d'un enchaînement : frappe à deux mains par-dessus la tête, en fente.
	"overhead": {"impact": 0.56, "keys": [
		[0.0, {}],
		[0.42, {"shoulder_r": Vector3(175, 0, 10), "elbow_r": Vector3(60, 0, 0), "hand_r": Vector3(20, 0, 0), "shoulder_l": Vector3(165, 0, -15), "elbow_l": Vector3(60, 0, 0), "spine": Vector3(14, 0, 0), "head": Vector3(8, 0, 0), "hips": Vector3(0, 0.02, 0)}],
		[0.58, {"shoulder_r": Vector3(40, 0, -8), "elbow_r": Vector3(5, 0, 0), "hand_r": Vector3(-80, 0, 0), "shoulder_l": Vector3(45, 0, 12), "elbow_l": Vector3(10, 0, 0), "spine": Vector3(-32, 0, 0), "head": Vector3(-10, 0, 0), "hips": Vector3(0, -0.14, 0), "hip_l": Vector3(45, 0, 0), "knee_l": Vector3(-55, 0, 0), "hip_r": Vector3(-15, 0, 0), "knee_r": Vector3(-25, 0, 0)}],
		[1.0, {}]]},
	"slash": {"impact": 0.44, "keys": [
		[0.0, {}],
		[0.28, {"shoulder_r": Vector3(80, 0, -30), "elbow_r": Vector3(90, 0, 0), "hand_r": Vector3(-40, 0, 0), "spine": Vector3(0, 25, 0)}],
		[0.46, {"shoulder_r": Vector3(80, 0, 45), "elbow_r": Vector3(10, 0, 0), "hand_r": Vector3(-80, 0, 0), "spine": Vector3(-8, -28, 0)}],
		[1.0, {}]]},
	"punch_l": {"impact": 0.45, "keys": [
		[0.0, {}],
		[0.3, {"shoulder_l": Vector3(40, 0, -25), "elbow_l": Vector3(120, 0, 0), "spine": Vector3(0, -30, 0), "shoulder_r": Vector3(60, 0, 30), "elbow_r": Vector3(110, 0, 0)}],
		[0.48, {"shoulder_l": Vector3(90, 0, 0), "elbow_l": Vector3(5, 0, 0), "spine": Vector3(-10, 30, 0), "shoulder_r": Vector3(50, 0, 30), "elbow_r": Vector3(120, 0, 0)}],
		[1.0, {}]]},
	# Fente à la lance (coup final) : grand pas en avant, bras tendu.
	"lunge": {"impact": 0.53, "keys": [
		[0.0, {}],
		[0.38, {"shoulder_r": Vector3(10, 0, 15), "elbow_r": Vector3(85, 0, 0), "hand_r": Vector3(-90, 0, 0), "spine": Vector3(8, 35, 0), "shoulder_l": Vector3(55, 0, -20), "elbow_l": Vector3(60, 0, 0), "hips": Vector3(0, -0.05, 0), "hip_r": Vector3(-20, 0, 0), "knee_r": Vector3(-20, 0, 0)}],
		[0.55, {"shoulder_r": Vector3(95, 0, 0), "elbow_r": Vector3(0, 0, 0), "hand_r": Vector3(-95, 0, 0), "spine": Vector3(-25, -20, 0), "shoulder_l": Vector3(85, 0, -30), "elbow_l": Vector3(5, 0, 0), "hips": Vector3(0, -0.16, 0), "hip_l": Vector3(55, 0, 0), "knee_l": Vector3(-60, 0, 0), "hip_r": Vector3(-25, 0, 0), "knee_r": Vector3(-15, 0, 0)}],
		[1.0, {}]]},
	# Roulade avant : le bassin fait un tour complet, corps groupé (voir _process).
	"roll": {"impact": 0.0, "keys": [
		[0.0, {}],
		[0.15, {"pelvis": Vector3(-40, 0, 0), "hips": Vector3(0, -0.3, 0), "spine": Vector3(-45, 0, 0), "head": Vector3(-35, 0, 0), "hip_l": Vector3(80, 0, 0), "knee_l": Vector3(-110, 0, 0), "hip_r": Vector3(70, 0, 0), "knee_r": Vector3(-110, 0, 0), "shoulder_l": Vector3(70, 0, -20), "elbow_l": Vector3(90, 0, 0), "shoulder_r": Vector3(70, 0, 20), "elbow_r": Vector3(90, 0, 0)}],
		[0.5, {"pelvis": Vector3(-190, 0, 0), "hips": Vector3(0, -0.45, 0), "spine": Vector3(-60, 0, 0), "head": Vector3(-45, 0, 0), "hip_l": Vector3(110, 0, 0), "knee_l": Vector3(-140, 0, 0), "hip_r": Vector3(110, 0, 0), "knee_r": Vector3(-140, 0, 0), "shoulder_l": Vector3(90, 0, -15), "elbow_l": Vector3(110, 0, 0), "shoulder_r": Vector3(90, 0, 15), "elbow_r": Vector3(110, 0, 0)}],
		[0.8, {"pelvis": Vector3(-330, 0, 0), "hips": Vector3(0, -0.32, 0), "spine": Vector3(-45, 0, 0), "head": Vector3(-20, 0, 0), "hip_l": Vector3(90, 0, 0), "knee_l": Vector3(-120, 0, 0), "hip_r": Vector3(60, 0, 0), "knee_r": Vector3(-100, 0, 0), "shoulder_l": Vector3(50, 0, -20), "elbow_l": Vector3(60, 0, 0), "shoulder_r": Vector3(50, 0, 20), "elbow_r": Vector3(60, 0, 0)}],
		[1.0, {"pelvis": Vector3(-360, 0, 0)}]]},
	# Titubation après un coup qui déséquilibre : recul, bras qui battent l'air.
	"stagger": {"impact": 0.0, "keys": [
		[0.0, {}],
		[0.25, {"spine": Vector3(22, 0, 8), "head": Vector3(25, 0, 0), "shoulder_l": Vector3(60, 0, -55), "elbow_l": Vector3(40, 0, 0), "shoulder_r": Vector3(50, 0, 60), "elbow_r": Vector3(40, 0, 0), "hips": Vector3(0, -0.06, 0), "hip_l": Vector3(-15, 0, 0), "knee_l": Vector3(-25, 0, 0), "hip_r": Vector3(25, 0, 0), "knee_r": Vector3(-35, 0, 0)}],
		[0.6, {"spine": Vector3(10, 0, -5), "head": Vector3(8, 0, 0), "shoulder_l": Vector3(30, 0, -25), "shoulder_r": Vector3(25, 0, 25), "hips": Vector3(0, -0.03, 0), "hip_l": Vector3(10, 0, 0), "knee_l": Vector3(-15, 0, 0)}],
		[1.0, {}]]},
	# Mise à terre : chute sur le dos (impact = contact avec le sol), puis relevé.
	"knockdown": {"impact": 0.3, "keys": [
		[0.0, {}],
		[0.12, {"pelvis": Vector3(25, 0, 0), "hips": Vector3(0, -0.15, 0), "spine": Vector3(25, 0, 0), "head": Vector3(30, 0, 0), "shoulder_l": Vector3(70, 0, -50), "shoulder_r": Vector3(70, 0, 50), "hip_l": Vector3(35, 0, 0), "knee_l": Vector3(-50, 0, 0), "hip_r": Vector3(20, 0, 0), "knee_r": Vector3(-40, 0, 0)}],
		[0.3, {"pelvis": Vector3(85, 0, 0), "hips": Vector3(0, -0.76, 0), "spine": Vector3(8, 0, 0), "head": Vector3(-25, 0, 0), "shoulder_l": Vector3(150, 0, -30), "shoulder_r": Vector3(145, 0, 30), "elbow_l": Vector3(20, 0, 0), "elbow_r": Vector3(20, 0, 0), "hip_l": Vector3(5, 0, -8), "hip_r": Vector3(-5, 0, 8), "knee_l": Vector3(-25, 0, 0), "knee_r": Vector3(-10, 0, 0)}],
		[0.62, {"pelvis": Vector3(85, 0, 0), "hips": Vector3(0, -0.76, 0), "spine": Vector3(4, 0, 0), "head": Vector3(-30, 0, 10), "shoulder_l": Vector3(140, 0, -35), "shoulder_r": Vector3(150, 0, 25), "elbow_l": Vector3(30, 0, 0), "elbow_r": Vector3(15, 0, 0), "hip_l": Vector3(5, 0, -8), "hip_r": Vector3(-5, 0, 8), "knee_l": Vector3(-35, 0, 0), "knee_r": Vector3(-10, 0, 0)}],
		[0.78, {"pelvis": Vector3(35, 0, 0), "hips": Vector3(0, -0.62, 0), "spine": Vector3(-45, 0, 0), "head": Vector3(-10, 0, 0), "hip_l": Vector3(90, 0, 0), "knee_l": Vector3(-100, 0, 0), "hip_r": Vector3(75, 0, 0), "knee_r": Vector3(-120, 0, 0), "shoulder_l": Vector3(40, 0, -20), "shoulder_r": Vector3(30, 0, 40), "elbow_l": Vector3(30, 0, 0), "elbow_r": Vector3(50, 0, 0)}],
		[0.9, {"hips": Vector3(0, -0.38, 0), "spine": Vector3(-30, 0, 0), "hip_l": Vector3(95, 0, 0), "knee_l": Vector3(-120, 0, 0), "hip_r": Vector3(50, 0, 0), "knee_r": Vector3(-85, 0, 0), "shoulder_l": Vector3(50, 0, -15), "shoulder_r": Vector3(45, 0, 15)}],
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
## Corps (CharacterBodies) ; vide = corps par défaut du style.
var body_id := ""
## Vêtements reteints aux couleurs shirt_color (x : haut) et pants_color (y : bas),
## 0 = couleurs d'origine du corps, 1 = couleurs du jeu.
var cloth_tint := Vector2.ZERO
## Salissures (poussière, boue) et sang sur le corps et les vêtements (0 à 1).
var grime := 0.25
var blood := 0.0
## Foulard sur le bas du visage (pillards).
var masked := false
var mask_color := Color("2a2622")

## Squelette animé ; le corps entier est un seul maillage pondéré (voir SkinnedRig).
var skeleton: Skeleton3D
## Point d'attache de l'objet tenu (suit l'os de la main droite).
var hand_mount: Node3D
var material: ShaderMaterial
var _bones: Dictionary = {}
var _hips_bone := 0
var _hips_rest := Vector3(0, 0.93, 0)
var _body: Dictionary = {}
var _acc_material: ShaderMaterial
static var _acc_cache: Dictionary = {}
# Accessoires portés : couvre-chef, sac à dos, gilet (identifiants d'objet).
var _acc_head := ""
var _acc_back := ""
var _acc_vest := ""

# Entrées d'animation
var move_velocity := Vector3.ZERO   ## vitesse dans le repère global
var sprinting := false
var sneaking := false
## Assis (souche, rondin) : décor du menu, scènes de bivouac.
var sitting := false
var aiming := false
var hold_style := "none"

var _pose: Dictionary = {}
var _hips_offset := Vector3.ZERO
var _pelvis := Vector3.ZERO
var _phase := 0.0
var _step_index := 0
var _run_blend := 0.0
var _prev_velocity := Vector3.ZERO
var _acc_lean := 0.0
var _bank := 0.0
var _prev_yaw := 0.0
var _action := ""
var _action_t := 0.0
var _action_dur := 1.0
var _action_impact := 0.5
var _impact_sent := false
var _action_loop := false
var _hit := 0.0
## Direction du dernier coup reçu dans le repère du personnage : x = poussé vers
## l'arrière (+1) ou l'avant (-1), y = poussé vers sa droite (+1) ou sa gauche (-1).
var _hit_dir := Vector2(1, 0)
## Arrêt sur image : l'animation est presque figée pendant ce temps (impact d'un coup).
var _freeze := 0.0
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


## (Re)construit le personnage selon son corps, ses couleurs et ses accessoires.
## Les nœuds ajoutés de l'extérieur et marqués « attachment » (lampe torche) sont conservés.
##
## Corps : modèle low-poly aux proportions réalistes (CharacterBodies, pack CC0), un seul
## maillage texturé pondéré sur 19 os. Ses os portent les noms et les repères qu'utilisent
## les animations procédurales (rotation de repos nulle, personnage tourné vers -Z) ;
## les accessoires (casque, gilet, sac) sont générés par code et ajustés à sa tête et son torse.
func build() -> void:
	for c in get_children():
		if not c.has_meta("attachment"):
			c.queue_free()
	if not CharacterBodies.has(body_id):
		body_id = CharacterBodies.pick("walker" if style == Style.ZOMBIE else "survivor")
	_body = CharacterBodies.meta(body_id)
	skeleton = CharacterBodies.instantiate(body_id)
	skeleton.name = "Skeleton"
	add_child(skeleton)
	material = ShaderMaterial.new()
	material.shader = Materials.CHARACTER_TEX_SHADER
	_setup_material()
	var body: MeshInstance3D = skeleton.get_node("Body")
	body.material_override = material
	# Les membres peuvent sortir de la boîte englobante de repos (bras levés, chute).
	body.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.8, 2.8))
	_bones.clear()
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	_hips_bone = int(_bones["hips"])
	_hips_rest = skeleton.get_bone_rest(_hips_bone).origin
	# Carrure : bassin et torse élargis, tête, bras et jambes gardent leur taille.
	if not is_equal_approx(bulk, 1.0):
		var wide := Vector3(bulk, 1.0, bulk * 1.06)
		var back := Vector3(1.0 / wide.x, 1.0, 1.0 / wide.z)
		skeleton.set_bone_pose_scale(_hips_bone, wide)
		for bn in ["head", "clavicle_l", "clavicle_r", "hip_l", "hip_r"]:
			skeleton.set_bone_pose_scale(int(_bones[bn]), back)
	_build_accessories()
	var att := BoneAttachment3D.new()
	att.bone_name = "hand_r"
	skeleton.add_child(att)
	hand_mount = Node3D.new()
	hand_mount.name = "HandMount"
	# L'os de la main est au poignet : la prise se fait au creux de la paume.
	hand_mount.position = Vector3(-0.008, -0.065, -0.03)
	att.add_child(hand_mount)
	for j in JOINTS:
		_pose[j] = Vector3.ZERO
	if _held_id != "":
		set_held_item(_held_id)


## Réglages du shader : vêtements reteints, salissures, peau d'infecté, foulard.
func _setup_material() -> void:
	var m := material
	m.set_shader_parameter("albedo_tex", CharacterBodies.texture(body_id))
	var lum: Dictionary = _body.get("lum", {})
	m.set_shader_parameter("lum_upper", float(lum.get("upper", 0.3)))
	m.set_shader_parameter("lum_lower", float(lum.get("lower", 0.2)))
	# Couleurs converties en linéaire ici (le shader travaille en linéaire).
	m.set_shader_parameter("upper_color", shirt_color.srgb_to_linear())
	m.set_shader_parameter("lower_color", pants_color.srgb_to_linear())
	m.set_shader_parameter("cloth_tint", cloth_tint)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("blood", blood)
	m.set_shader_parameter("seed", fmod(float(hash(body_id)) * 0.001 + _seed, 97.0))
	m.set_shader_parameter("head_y", float((_body.get("head", {}) as Dictionary).get("y", 1.55)))
	m.set_shader_parameter("mask", 1.0 if masked else 0.0)
	m.set_shader_parameter("mask_color", mask_color.srgb_to_linear())
	if style == Style.ZOMBIE:
		m.set_shader_parameter("zombie", 1.0)
		m.set_shader_parameter("zombie_skin", skin_color.srgb_to_linear())
		var sk := Color(str(_body.get("skin", "c09a7a"))).srgb_to_linear()
		m.set_shader_parameter("skin_lum", sk.r * 0.2126 + sk.g * 0.7152 + sk.b * 0.0722)
		m.set_shader_parameter("eye_glow", eye_color if eye_color != Color(0, 0, 0) else Color(0.9, 0.25, 0.1))


## Casque, gilet et sac : pièces générées par code (repère de l'ancien corps), ajustées à la
## tête et au torse de ce corps puis rattachées à ses os (maillage pondéré à part).
func _build_accessories() -> void:
	if _acc_head == "" and _acc_vest == "" and _acc_back == "":
		return
	var head: Dictionary = _body.get("head", {})
	var torso: Dictionary = _body.get("torso", {})
	# Calage de la tête : voir plus bas. Sous un casque rigide ou un bonnet, le haut du crâne
	# du corps (cheveux volumineux) est masqué juste au-dessus du bord.
	var eye := float(head.get("y", 1.55)) + 0.14
	var sy := clampf((float(head.get("top", 1.8)) - eye) / 0.172, 0.85, 1.05)
	if _acc_head != "" and _acc_head != "gas_mask":
		var rim := 0.029 if _acc_head == "wool_hat" else 0.035
		material.set_shader_parameter("hat_clip", eye + 0.004 + (rim + 0.012) * sy)
	var key := "acc|%s|%s|%s|%s" % [body_id, _acc_head, _acc_back, _acc_vest]
	var mesh: ArrayMesh = _acc_cache.get(key)
	if mesh == null:
		var b := MeshBuilder.new(hash(key))
		b.color_jitter = 0.02
		b.set_bone(0)
		if _acc_head != "":
			# Ancienne tête : yeux à 1,733 m, sommet du crâne à 1,905 m, demi-largeur 0,093 m,
			# demi-profondeur 0,105 m. Calage sur les yeux (vers +0,14 m au-dessus de l'os de
			# la tête dans le pack), largeur du crâne sans les oreilles ni la coiffure.
			var hw := clampf(float(head.get("hw", 0.11)) * 0.92, 0.095, 0.118)
			var hd := clampf(float(head.get("hd", 0.125)) * 0.92, 0.105, 0.13)
			var s := Vector3(hw / 0.093, sy, hd / 0.105)
			var org := Vector3(0, eye + 0.004 - 1.733 * s.y, float(head.get("cz", 0.0)) - 0.004 * s.z)
			b.set_transform(Transform3D(Basis.from_scale(s), org))
			var hdef := Database.get_item(_acc_head)
			var hcol := Color(str(hdef.wear.get("color", "555555"))) if hdef else Color.GRAY
			_build_headgear(b, _bones, _acc_head, hcol)
		if _acc_vest != "" or _acc_back != "":
			# Ancien torse : bassin 0,93 m, base du cou 1,50 m, demi-largeur 0,2 m, demi-profondeur 0,115 m.
			var hips := float(torso.get("hips", 0.92))
			var neck := float(torso.get("neck", 1.45))
			var s := Vector3(float(torso.get("hw", 0.17)) / 0.19, (neck - hips) / 0.57, float(torso.get("hd", 0.115)) / 0.115)
			var org := Vector3(0, hips - 0.93 * s.y, float(torso.get("cz", 0.0)))
			b.set_transform(Transform3D(Basis.from_scale(s), org))
			if _acc_vest != "":
				_build_vest(b, _bones, _acc_vest)
			if _acc_back != "":
				_build_backpack(b, _bones, _acc_back)
		b.reset_transform()
		b.st.index()
		mesh = b.st.commit()
		if _acc_cache.size() > 64:
			_acc_cache.clear()
		_acc_cache[key] = mesh
	var mi := MeshInstance3D.new()
	mi.name = "Accessories"
	mi.mesh = mesh
	var mat := Materials.character()
	if style == Style.ZOMBIE:
		mat.set_shader_parameter("tint", Color(0.8, 0.78, 0.72))
	mi.material_override = mat
	mi.skeleton = NodePath("..")
	mi.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.8, 2.8))
	skeleton.add_child(mi)
	_acc_material = mat


# --- Corps ----------------------------------------------------------------------
# Repère du squelette : pieds en y = 0, le personnage regarde vers -Z, sa droite est +X.
# Matériaux (alpha des couleurs de sommet, lu par character.gdshader) : tissu, peau, cuir, métal, cheveux.
const MAT_CLOTH := 0
const MAT_SKIN := 1
const MAT_LEATHER := 2
const MAT_METAL := 3
const MAT_HAIR := 4

## Silhouette du torse : [hauteur, demi-largeur, demi-profondeur, avancée (−z)], largeurs × carrure.
const TORSO := [
	[0.76, 0.150, 0.100, 0.0], [0.84, 0.178, 0.118, -0.006], [0.93, 0.170, 0.112, -0.002],
	[1.08, 0.152, 0.100, 0.004], [1.20, 0.170, 0.110, 0.006], [1.31, 0.188, 0.118, 0.012],
	[1.40, 0.21, 0.112, 0.006], [1.46, 0.188, 0.095, 0.0], [1.50, 0.108, 0.075, 0.0],
]


## Section du torse (ancien corps, repère des accessoires) à la hauteur y (interpolée).
## La carrure est appliquée par l'échelle de l'os du bassin (voir build()).
func _torso_at(y: float) -> Array:
	var a: Array = TORSO[0]
	var b: Array = TORSO[TORSO.size() - 1]
	for i in TORSO.size() - 1:
		if y >= float(TORSO[i][0]) and y <= float(TORSO[i + 1][0]):
			a = TORSO[i]
			b = TORSO[i + 1]
			break
	var f := clampf((y - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	return [lerpf(a[1], b[1], f), lerpf(a[2], b[2], f), -lerpf(a[3], b[3], f)]


func _ring(y_or_p: Variant, rx: float, rz: float, col: Variant, bones: Array, weights: Array = [1.0]) -> Dictionary:
	var p: Vector3 = y_or_p if y_or_p is Vector3 else Vector3(0, float(y_or_p), 0)
	return {"p": p, "rx": rx, "rz": rz, "col": col, "bones": bones, "weights": weights}


func _torso_ring(y: float, col: Variant, bones: Array, weights: Array = [1.0], grow: float = 0.0) -> Dictionary:
	var t := _torso_at(y)
	return _ring(Vector3(0, y, t[2]), t[0] + grow, t[1] + grow, col, bones, weights)


## Bruit de valeur 3D déterministe : variations de teinte figées dans les couleurs de sommet
## (elles suivent le corps sans glisser quand il bouge).
static func _noise(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector3(3, 3, 3) - 2.0 * f)
	var v := 0.0
	for k in 8:
		var o := Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
		var h := sin((i + o).dot(Vector3(127.1, 311.7, 74.7))) * 43758.5453
		var wgt := (f.x if o.x > 0.0 else 1.0 - f.x) * (f.y if o.y > 0.0 else 1.0 - f.y) * (f.z if o.z > 0.0 else 1.0 - f.z)
		v += (h - floorf(h)) * wgt
	return v


## Tissu : légères variations et salissures, plus marquées vers le bas.
func _cloth(base: Color, dirt: float) -> Callable:
	var zombie := style == Style.ZOMBIE
	return func(p: Vector3) -> Color:
		var n := _noise(p * 11.0)
		var c := base.darkened((n - 0.5) * dirt + clampf((0.5 - p.y) * 0.3, 0.0, 0.12))
		if zombie and _noise(p * 7.0 + Vector3(5, 1, 3)) > 0.68:
			c = c.lerp(Color("3a1c16"), 0.55)
		return c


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


## Accessoires visibles selon l'équipement porté (couvre-chef, sac à dos, gilet) ; les
## vêtements portés reteignent ceux du corps (sans vêtement : tenue d'origine).
func set_equipment(head_id: String, body_id_item: String, legs_id: String, back_id: String) -> void:
	var changed := false
	if style == Style.HUMAN:
		var body_def := Database.get_item(body_id_item)
		var legs_def := Database.get_item(legs_id)
		var new_shirt := Color(str(body_def.wear.get("color", "4d5243"))) if body_def else shirt_color
		var new_pants := Color(str(legs_def.wear.get("color", "3a3a36"))) if legs_def else pants_color
		var new_tint := Vector2(0.9 if body_def else 0.0, 0.9 if legs_def else 0.0)
		if new_shirt != shirt_color or new_pants != pants_color or new_tint != cloth_tint:
			shirt_color = new_shirt
			pants_color = new_pants
			cloth_tint = new_tint
			changed = true
	var vest := body_id_item if body_id_item == "makeshift_armor" or body_id_item == "military_vest" else ""
	if head_id != _acc_head or back_id != _acc_back or vest != _acc_vest:
		_acc_head = head_id
		_acc_back = back_id
		_acc_vest = vest
		changed = true
	# Avant l'entrée dans l'arbre, _ready() construira le modèle avec ces réglages.
	if changed and is_node_ready():
		build()


func _build_headgear(b: MeshBuilder, bn: Dictionary, id: String, col: Color) -> void:
	var Hd: int = bn["head"]
	b.set_bone(Hd)
	match id:
		"gas_mask":
			# Masque complet : jupe en caoutchouc du menton au front, deux oculaires ronds,
			# cartouche filtrante devant la bouche, sangles autour du crâne.
			b.layer = MAT_LEATHER
			var rubber := col.lightened(0.12)
			var edge := rubber.darkened(0.25)
			b.loft([
				_ring(Vector3(0, 1.612, -0.052), 0.05, 0.052, edge, [Hd]),
				_ring(Vector3(0, 1.635, -0.048), 0.074, 0.078, rubber, [Hd]),
				_ring(Vector3(0, 1.69, -0.04), 0.094, 0.098, rubber, [Hd]),
				_ring(Vector3(0, 1.75, -0.03), 0.097, 0.1, rubber, [Hd]),
				_ring(Vector3(0, 1.79, -0.026), 0.09, 0.092, edge, [Hd]),
			], 14, 0.25, -1.0, Vector3.UP)
			for k in 2:
				var y := 1.752 + k * 0.03
				b.loft([
					_ring(Vector3(0, y, 0.004), 0.099, 0.112, Color("2a2a28"), [Hd]),
					_ring(Vector3(0, y + 0.012, 0.004), 0.099, 0.112, Color("2a2a28"), [Hd]),
				], 12)
			b.cylinder(Vector3(0, 1.664, -0.128), 0.036, 0.034, 0.052, 10, Color("55584e"), true, Vector3(-PI / 2, 0, 0))
			b.cylinder(Vector3(0, 1.664, -0.178), 0.03, 0.03, 0.006, 10, Color("6b6e62"), true, Vector3(-PI / 2, 0, 0))
			for sx in [-1.0, 1.0]:
				b.cylinder(Vector3(0.036 * sx, 1.738, -0.124), 0.029, 0.029, 0.016, 10, Color("3a3c38"), true, Vector3(-PI / 2, 0, 0))
				b.layer = MAT_METAL
				b.cylinder(Vector3(0.036 * sx, 1.738, -0.137), 0.023, 0.023, 0.005, 10, Color("a9bcbe"), true, Vector3(-PI / 2, 0, 0))
				b.layer = MAT_LEATHER
		"military_helmet", "hard_hat":
			var hard := id == "hard_hat"
			b.layer = MAT_LEATHER
			if not hard:
				col = col.lightened(0.14)
			var rim := 0.122 if hard else 0.108
			# Dessous du bord refermé vers le crâne (sinon on voit l'intérieur, noir).
			b.loft([
				_ring(Vector3(0, 1.762, 0.004), 0.088, 0.1, col.darkened(0.35), [Hd]),
				_ring(Vector3(0, 1.768, 0.004), rim, rim + 0.014, col.darkened(0.12), [Hd]),
				_ring(Vector3(0, 1.776, 0.004), rim, rim + 0.014, col.darkened(0.06), [Hd]),
				_ring(Vector3(0, 1.782, 0.004), 0.1, 0.116, col, [Hd]),
				_ring(Vector3(0, 1.84, 0.006), 0.096, 0.111, col, [Hd]),
				_ring(Vector3(0, 1.895, 0.008), 0.072, 0.085, col, [Hd]),
			], 14, -1.0, 0.75)
			if hard:
				b.box(Vector3(0, 1.86, 0.004), Vector3(0.02, 0.07, 0.22), col.lightened(0.08))
		_:
			b.layer = MAT_CLOTH
			var wool := _cloth(col, 0.18)
			b.loft([
				_ring(Vector3(0, 1.762, 0.004), 0.092, 0.108, col.darkened(0.15), [Hd]),
				_ring(Vector3(0, 1.80, 0.004), 0.093, 0.109, col.darkened(0.15), [Hd]),
				_ring(Vector3(0, 1.806, 0.004), 0.089, 0.105, wool, [Hd]),
				_ring(Vector3(0, 1.85, 0.007), 0.085, 0.1, wool, [Hd]),
				_ring(Vector3(0, 1.888, 0.01), 0.06, 0.072, wool, [Hd]),
			], 12, -1.0, 0.65)
	b.layer = MAT_CLOTH


func _build_backpack(b: MeshBuilder, bn: Dictionary, id: String) -> void:
	var S: int = bn["spine"]
	b.set_bone(S)
	var def := Database.get_item(id)
	var col := Color(str(def.wear.get("color", "5a3a2a"))) if def else Color.SADDLE_BROWN
	var size := 1.0 if id == "fiber_bag" else (1.2 if id == "backpack" else 1.35)
	var bottom := 1.1
	var top := bottom + 0.34 * size
	var hw := 0.14 * size
	var hd := 0.07 * size
	var zc := 0.108 + hd
	var fabric := _cloth(col, 0.16)
	b.layer = MAT_CLOTH if id == "fiber_bag" else MAT_LEATHER
	b.loft([
		_ring(Vector3(0, bottom, zc), hw * 0.92, hd * 0.85, fabric, [S]),
		_ring(Vector3(0, bottom + 0.05, zc), hw, hd, fabric, [S]),
		_ring(Vector3(0, top - 0.06, zc), hw, hd, fabric, [S]),
		_ring(Vector3(0, top, zc - 0.005), hw * 0.9, hd * 0.85, fabric, [S]),
	], 10, 0.35, 0.45)
	# Rabat, poche frontale, sangles d'épaules.
	b.box(Vector3(0, top - 0.04, zc + hd * 0.55), Vector3(hw * 1.7, 0.09, hd * 1.0), col.darkened(0.12))
	b.box(Vector3(0, bottom + 0.1 * size, zc + hd + 0.02), Vector3(hw * 1.3, 0.12 * size, 0.05), col.darkened(0.08))
	var strap := col.darkened(0.35)
	for sx in [-1.0, 1.0]:
		var px: float = 0.1 * sx
		var t := _torso_at(1.3)
		var zf: float = t[2] - t[1] * sqrt(maxf(0.0, 1.0 - pow(px / t[0], 2.0)))
		b.box(Vector3(px, 1.3, zf - 0.006), Vector3(0.035, 0.3, 0.012), strap, Vector3(0.12, 0, 0))
		b.box(Vector3(px, 1.488, 0.0), Vector3(0.04, 0.012, 0.2), strap)
	b.layer = MAT_CLOTH


func _build_vest(b: MeshBuilder, bn: Dictionary, id: String) -> void:
	var S: int = bn["spine"]
	var H: int = bn["hips"]
	b.set_bone(S)
	var makeshift := id == "makeshift_armor"
	# Porte-plaques : couleurs assez claires pour rester lisibles sous l'éclairage simple.
	var col := Color("6f6656") if makeshift else Color("66704e")
	var fabric := _cloth(col, 0.14)
	var dark := col.darkened(0.22)
	b.layer = MAT_CLOTH
	b.loft([
		_torso_ring(1.08, dark, [H, S], [0.3, 0.7], 0.022),
		_torso_ring(1.1, fabric, [S], [1.0], 0.026),
		_torso_ring(1.25, fabric, [S], [1.0], 0.028),
		_torso_ring(1.36, fabric, [S], [1.0], 0.028),
		_torso_ring(1.43, fabric, [S], [1.0], 0.024),
		_torso_ring(1.455, dark, [S], [1.0], 0.012),
	], 14)
	# Bretelles d'épaules (devant et dos).
	for sx in [-1.0, 1.0]:
		var px: float = 0.105 * sx
		b.box(Vector3(px, 1.475, 0.0), Vector3(0.06, 0.014, 0.21), dark)
	var t := _torso_at(1.24)
	var front: float = t[2] - t[1] - 0.028
	var tb := _torso_at(1.3)
	var back: float = tb[2] + tb[1] + 0.028
	if makeshift:
		# Plaques de tôle rivetées sur une toile.
		b.layer = MAT_METAL
		for i in 3:
			var plate := Color("8c8476").darkened(i * 0.07)
			b.box(Vector3(-0.1 + i * 0.1, 1.3, front - 0.008), Vector3(0.09, 0.12, 0.014), plate, Vector3(0, 0, (i - 1) * 0.07))
			b.box(Vector3(-0.1 + i * 0.1, 1.3, back + 0.008), Vector3(0.09, 0.12, 0.014), plate.darkened(0.08))
		b.box(Vector3(0, 1.17, front - 0.006), Vector3(0.24, 0.06, 0.014), Color("7a6a54"))
		b.layer = MAT_LEATHER
		b.box(Vector3(0, 1.235, front - 0.01), Vector3(0.26, 0.022, 0.01), Color("4a3a2c"))
	else:
		# Plaque avant marquée, trois porte-chargeurs, poche administrative, plaque dorsale.
		b.box(Vector3(0, 1.31, front - 0.006), Vector3(0.24, 0.17, 0.016), col.lightened(0.04))
		b.box(Vector3(0, 1.39, front - 0.016), Vector3(0.12, 0.05, 0.016), dark)
		for i in 3:
			var x := -0.075 + i * 0.075
			b.box(Vector3(x, 1.17, front - 0.022), Vector3(0.062, 0.1, 0.034), col.darkened(0.06 + i * 0.02))
			b.box(Vector3(x, 1.222, front - 0.024), Vector3(0.064, 0.012, 0.036), dark)
		b.box(Vector3(0, 1.28, back + 0.006), Vector3(0.24, 0.2, 0.016), col.darkened(0.08))
	b.layer = MAT_CLOTH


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


## Réaction aux dégâts : le buste part dans le sens du coup (`push`, repère du monde).
func hit_reaction(strength: float = 1.0, push: Vector3 = Vector3.ZERO) -> void:
	_hit = clampf(strength, 0.3, 1.5)
	_hit_dir = Vector2(1, 0)
	if push.length_squared() > 0.0001:
		var l := (global_transform.basis.inverse() * push).normalized()
		_hit_dir = Vector2(clampf(l.z, -1.0, 1.0), clampf(l.x, -1.0, 1.0))
	flash(1.0)


## Fige brièvement l'animation (impact d'un coup : poids de l'arme).
func hitstop(duration: float) -> void:
	_freeze = maxf(_freeze, duration)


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
	if _acc_material:
		_acc_material.set_shader_parameter("dissolve", v)


func _process(delta: float) -> void:
	if _freeze > 0.0:
		_freeze -= delta
		delta *= 0.06
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		material.set_shader_parameter("flash", _flash)
		if _acc_material:
			_acc_material.set_shader_parameter("flash", _flash)
	if _hit > 0.0:
		_hit = maxf(0.0, _hit - delta * 4.0)
	if skeleton == null:
		return
	var target := _compute_pose(delta)
	if _action != "roll" and absf(_pelvis.x) > 180.0:
		# Fin (ou interruption) de roulade : un tour complet vaut la pose de départ.
		_pelvis.x = wrapf(_pelvis.x, -180.0, 180.0)
	var k := 1.0 - exp(-(28.0 if _action != "" else 14.0) * delta)
	for j in JOINTS:
		var v: Vector3 = (_pose[j] as Vector3).lerp(target.get(j, Vector3.ZERO), k)
		_pose[j] = v
		skeleton.set_bone_pose_rotation(_bones[j], Quaternion.from_euler(v * DEG))
	_hips_offset = _hips_offset.lerp(target.get("hips", Vector3.ZERO), k)
	_pelvis = _pelvis.lerp(target.get("pelvis", Vector3.ZERO), k)
	# Décalages du bassin réglés pour un bassin à 0,93 m : proportionnels à la taille du corps.
	skeleton.set_bone_pose_position(_hips_bone, _hips_rest + Vector3(_hips_offset.x, _hips_offset.y, 0.0) * (_hips_rest.y / 0.93))
	skeleton.set_bone_pose_rotation(_hips_bone, Quaternion.from_euler(_pelvis * DEG))
	if _dead:
		_death_t = minf(_death_t + delta * 1.35, 1.0)
		# Les genoux lâchent d'abord, puis le corps bascule (chute accélérée) et rebondit à peine.
		var fall := clampf((_death_t - 0.22) / 0.58, 0.0, 1.0)
		var e := fall * fall
		var settle := clampf((_death_t - 0.8) / 0.2, 0.0, 1.0)
		e += sin(settle * PI) * 0.06
		rotation.x = deg_to_rad(84.0) * e * _death_dir
		position.y = 0.12 * minf(e, 1.0)
		position.z = 0.55 * minf(e, 1.0) * _death_dir


func _compute_pose(delta: float) -> Dictionary:
	var pose := {}
	for j in JOINTS:
		pose[j] = Vector3.ZERO
	pose["hips"] = Vector3.ZERO
	pose["pelvis"] = Vector3.ZERO
	if _dead:
		if _death_t < 0.3:
			# Effondrement : genoux qui plient, buste qui se tord.
			pose["hips"] = Vector3(0, -0.16, 0)
			pose["hip_l"] = Vector3(40, 0, -6)
			pose["hip_r"] = Vector3(30, 0, 8)
			pose["knee_l"] = Vector3(-60, 0, 0)
			pose["knee_r"] = Vector3(-45, 0, 0)
			pose["spine"] = Vector3(18 * _death_dir, 12, 0)
			pose["head"] = Vector3(25 * _death_dir, 0, 10)
			pose["shoulder_l"] = Vector3(40, 0, -30)
			pose["shoulder_r"] = Vector3(30, 0, 35)
			pose["elbow_l"] = Vector3(30, 0, 0)
			pose["elbow_r"] = Vector3(25, 0, 0)
			return pose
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
	var moving := speed > 0.15
	var dt := maxf(delta, 0.0001)
	_run_blend = lerpf(_run_blend, 1.0 if sprinting and moving else 0.0, 1.0 - exp(-5.0 * delta))
	# Inclinaison à l'accélération et au freinage, inclinaison dans les virages.
	var acc_v := (move_velocity - _prev_velocity) / dt
	_prev_velocity = move_velocity
	var acc_f := -(global_transform.basis.inverse() * acc_v).z
	_acc_lean = lerpf(_acc_lean, clampf(-acc_f * 0.9, -9.0, 9.0) if moving or absf(acc_f) > 0.5 else 0.0, 1.0 - exp(-5.0 * delta))
	var yaw := global_rotation.y
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / dt
	_prev_yaw = yaw
	_bank = lerpf(_bank, clampf(yaw_rate * speed * 0.8, -10.0, 10.0) if moving else 0.0, 1.0 - exp(-6.0 * delta))

	# Respiration au repos
	var breath := sin(_time * 1.8 + _seed) * 1.5
	pose["spine"] = Vector3(breath - hunch + _acc_lean, 0, _bank)
	pose["head"] = Vector3(-breath * 0.5 + hunch * 0.6, 0, 0)
	pose["shoulder_l"] = Vector3(breath * 0.6, 0, -6)
	pose["shoulder_r"] = Vector3(breath * 0.6, 0, 6)
	pose["elbow_l"] = Vector3(8, 0, 0)
	pose["elbow_r"] = Vector3(8, 0, 0)
	if zombie:
		pose["head"] += Vector3(0, sin(_time * 0.7 + _seed) * 12.0, sin(_time * 0.9 + _seed) * 10.0 + 8.0)

	# Locomotion : la cadence découle de la longueur du pas (les pieds ne glissent pas),
	# le genou plie pendant que la jambe revient vers l'avant, le bassin tourne et se
	# balance, le buste et la tête compensent.
	if moving:
		var leg_deg := clampf(12.0 + speed * 6.5, 16.0, 44.0) * (0.8 if zombie else 1.0)
		var flight := clampf((speed - 2.5) / 4.0, 0.0, 0.5)
		var step_len := 1.7 * sin(leg_deg * DEG) * (1.0 + flight)
		_phase += delta * PI * speed / maxf(step_len, 0.2)
		var step := floori((_phase - PI * 0.5) / PI)
		if step != _step_index:
			_step_index = step
			if speed > 0.8:
				footstep.emit()
		var amp := clampf(speed / 4.0, 0.35, 1.0)
		var dir_sign := 1.0 if forward >= -0.2 else -1.0
		var s := sin(_phase) * dir_sign
		var c := cos(_phase)
		var limp_l := 1.0 - limp * 0.5
		var lift := 30.0 + leg_deg * 0.9 + _run_blend * 25.0
		var roll := c * 3.0 * amp
		pose["pelvis"] = Vector3(0, -s * 5.0 * amp, roll)
		pose["hip_l"] = Vector3(s * leg_deg * limp_l, 0, -side * 3.0 - roll)
		pose["hip_r"] = Vector3(-s * leg_deg, 0, -side * 3.0 - roll)
		pose["knee_l"] = Vector3(-maxf(0.0, c) * lift * limp_l - maxf(0.0, -c) * 8.0 - 4.0, 0, 0)
		pose["knee_r"] = Vector3(-maxf(0.0, -c) * lift - maxf(0.0, c) * 8.0 - 4.0, 0, 0)
		pose["hips"] = Vector3(c * 0.018 * amp, -absf(sin(_phase)) * (0.04 + 0.03 * _run_blend) * amp - (0.18 if sneaking else 0.0), 0)
		var lean := -clampf(forward, -3.0, 7.0) * (2.0 + 1.2 * _run_blend)
		pose["spine"] += Vector3(lean - (14.0 if sneaking else 0.0), s * (5.0 * amp + 4.0), side * -3.0 - roll)
		pose["head"] += Vector3(0, -s * 4.0 * amp, 0)
		var arm := (28.0 + 14.0 * _run_blend) * amp
		var sa := sin(_phase - 0.35) * dir_sign
		pose["shoulder_l"] += Vector3(-sa * arm, 0, 0)
		pose["shoulder_r"] += Vector3(sa * arm, 0, 0)
		pose["elbow_l"] += Vector3(14.0 + 45.0 * _run_blend + maxf(0.0, -sa) * 18.0, 0, 0)
		pose["elbow_r"] += Vector3(14.0 + 45.0 * _run_blend + maxf(0.0, sa) * 18.0, 0, 0)
		if limp > 0.0:
			pose["spine"] += Vector3(0, 0, sin(_phase) * 8.0 * limp)
	elif sitting:
		# Assis, penché vers le feu, les mains tendues vers la chaleur ; respiration lente.
		var lean_in := sin(_time * 1.1 + _seed) * 1.5
		pose["hips"] = Vector3(0, -0.44, 0.04)
		pose["hip_l"] = Vector3(82, 0, -9)
		pose["hip_r"] = Vector3(76, 0, 7)
		pose["knee_l"] = Vector3(-92, 0, 0)
		pose["knee_r"] = Vector3(-80, 0, 0)
		pose["spine"] += Vector3(-16 + lean_in, 0, 0)
		pose["head"] += Vector3(-6 + sin(_time * 0.23 + _seed) * 3.0, sin(_time * 0.17 + _seed) * 8.0, 0)
		pose["shoulder_l"] = Vector3(52 + lean_in, 0, 14)
		pose["shoulder_r"] = Vector3(48 + lean_in, 0, -14)
		pose["elbow_l"] = Vector3(58, 0, 0)
		pose["elbow_r"] = Vector3(62, 0, 0)
		pose["hand_r"] = Vector3(-25, 0, 0)
	elif sneaking:
		pose["hips"] = Vector3(0, -0.2, 0)
		pose["hip_l"] = Vector3(35, 0, 0)
		pose["knee_l"] = Vector3(-60, 0, 0)
		pose["hip_r"] = Vector3(20, 0, 0)
		pose["knee_r"] = Vector3(-45, 0, 0)
		pose["spine"] += Vector3(-15, 0, 0)
	else:
		# Au repos : le poids passe d'une jambe à l'autre (pieds immobiles), regard qui erre.
		var t := _time * 0.45 + _seed
		var shift := sin(t) * 0.014
		var roll := sin(t) * 1.6
		pose["hips"] = Vector3(shift, 0, 0)
		pose["pelvis"] = Vector3(0, 0, roll)
		var keep := -rad_to_deg(asin(shift / 0.85)) - roll
		pose["hip_l"] = Vector3(0, 0, keep)
		pose["hip_r"] = Vector3(0, 0, keep)
		pose["knee_l"] = Vector3(-maxf(0.0, sin(t)) * 6.0, 0, 0)
		pose["knee_r"] = Vector3(-maxf(0.0, -sin(t)) * 6.0, 0, 0)
		pose["spine"] += Vector3(0, 0, -roll * 1.3)
		if not zombie and not aiming:
			pose["head"] += Vector3(sin(_time * 0.21 + _seed * 2.0) * 3.0, sin(_time * 0.31 + _seed) * 9.0 + sin(_time * 0.13 + _seed) * 6.0, 0)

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

	# Recul suite à un coup, dans le sens où il a été porté.
	if _hit > 0.0:
		var back := _hit_dir.x
		var lateral := _hit_dir.y
		pose["spine"] += Vector3(20.0 * back * _hit, -12.0 * lateral * _hit, (4.0 - 16.0 * lateral) * _hit)
		pose["head"] += Vector3(24.0 * back * _hit, -10.0 * lateral * _hit, -10.0 * lateral * _hit)
		pose["shoulder_l"] += Vector3(-15.0 * _hit, 0, -20.0 * _hit)
		pose["shoulder_r"] += Vector3(-15.0 * _hit, 0, 20.0 * _hit)
		pose["hips"] += Vector3(0.05 * lateral * _hit, -0.03 * _hit, 0)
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
