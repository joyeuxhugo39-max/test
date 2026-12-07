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


## (Re)construit le personnage selon ses couleurs, proportions et accessoires.
## Les nœuds ajoutés de l'extérieur et marqués « attachment » (lampe torche) sont conservés.
##
## Corps lisse d'un seul tenant (MeshBuilder.loft) : chaque anneau de section est pondéré
## sur un ou deux os, si bien que taille, coudes, genoux et cou plient sans fente.
## Les os (noms et positions) sont ceux qu'utilisent les animations et les objets tenus.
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
	rig.bone("spine", "hips", Vector3(0, 0.08, 0))
	rig.bone("head", "spine", Vector3(0, 0.55, 0))
	for side in [-1, 1]:
		var sname := "l" if side < 0 else "r"
		rig.bone("shoulder_" + sname, "spine", Vector3(0.25 * w * side, 0.44, 0))
		rig.bone("elbow_" + sname, "shoulder_" + sname, Vector3(0, -0.29, 0))
		if side > 0:
			rig.bone("hand_r", "elbow_r", Vector3(0, -0.31, 0))
		rig.bone("hip_" + sname, "hips", Vector3(0.1 * w * side, -0.08, 0))
		rig.bone("knee_" + sname, "hip_" + sname, Vector3(0, -0.43, 0))
	var bn: Dictionary = rig.bones
	rig.part("", "torso", _build_torso.bind(bn))
	rig.part("", "head", _build_head.bind(bn))
	for side in [-1, 1]:
		rig.part("", "arm_%d" % side, _build_arm.bind(bn, side))
		rig.part("", "leg_%d" % side, _build_leg.bind(bn, side))
	if _acc_head != "":
		var hdef := Database.get_item(_acc_head)
		var hcol := Color(str(hdef.wear.get("color", "555555"))) if hdef else Color.GRAY
		rig.part("", "acc_head", _build_headgear.bind(bn, _acc_head, hcol))
	if _acc_vest != "":
		rig.part("", "acc_vest", _build_vest.bind(bn, _acc_vest))
	if _acc_back != "":
		rig.part("", "acc_back", _build_backpack.bind(bn, _acc_back))
	skeleton = rig.skeleton
	skeleton.name = "Skeleton"
	add_child(skeleton)
	var key := "h|%d|%s|%s|%s|%s|%s|%.3f|%s|%s|%s" % [style, skin_color.to_html(), shirt_color.to_html(), pants_color.to_html(),
		boots_color.to_html(), hair_color.to_html(), bulk, _acc_head, _acc_back, _acc_vest]
	rig.finish(key, material, 0.02)
	_bones = rig.bones
	_hips_bone = int(_bones["hips"])
	hand_mount = Node3D.new()
	hand_mount.name = "HandMount"
	rig.attachment("hand_r").add_child(hand_mount)
	for j in JOINTS:
		_pose[j] = Vector3.ZERO
	if _held_id != "":
		set_held_item(_held_id)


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


## Section du torse à la hauteur y (interpolée), ventre plus rond pour les fortes carrures.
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
	var belly := clampf(bulk - 1.15, 0.0, 0.35) * exp(-pow((y - 1.12) / 0.14, 2.0))
	var gaunt := 0.92 if style == Style.ZOMBIE and bulk < 1.2 and y > 1.0 and y < 1.25 else 1.0
	return [lerpf(a[1], b[1], f) * bulk * gaunt + belly * 0.08, lerpf(a[2], b[2], f) * bulk * gaunt + belly * 0.3,
		-lerpf(a[3], b[3], f) - belly * 0.12]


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


## Peau : marbrures discrètes ; plaies et teint cireux chez les infectés.
func _skin(base: Color) -> Callable:
	var zombie := style == Style.ZOMBIE
	return func(p: Vector3) -> Color:
		var n := _noise(p * 14.0)
		var c := base.darkened((n - 0.5) * 0.08)
		if zombie:
			c = c.lerp(Color("6a7060"), clampf(_noise(p * 5.0 + Vector3(3, 7, 1)) - 0.35, 0.0, 0.4))
			if _noise(p * 9.0 + Vector3(11, 2, 5)) > 0.7:
				c = c.lerp(Color("4a1612"), 0.7)
		return c


func _build_torso(b: MeshBuilder, bn: Dictionary) -> void:
	var H: int = bn["hips"]
	var S: int = bn["spine"]
	var Hd: int = bn["head"]
	var pants := _cloth(pants_color, 0.14)
	var shirt := _cloth(shirt_color, 0.12)
	var skin := _skin(skin_color)
	var belt := boots_color.lightened(0.08)
	var rings := [
		_torso_ring(0.76, pants, [H], [1.0]),
		_torso_ring(0.84, pants, [H], [1.0]),
		_torso_ring(0.93, pants, [H], [1.0]),
		_torso_ring(0.962, pants, [H, S], [0.8, 0.2]),
		_torso_ring(0.966, belt, [H, S], [0.8, 0.2], 0.006),
		_torso_ring(1.004, belt, [H, S], [0.65, 0.35], 0.006),
		_torso_ring(1.008, shirt, [H, S], [0.65, 0.35], 0.01),
		_torso_ring(1.08, shirt, [H, S], [0.25, 0.75]),
		_torso_ring(1.20, shirt, [S]),
		_torso_ring(1.31, shirt, [S]),
		_torso_ring(1.40, shirt, [S]),
		_torso_ring(1.46, shirt, [S]),
		_ring(1.495, 0.1 * bulk, 0.08 * bulk, shirt_color.darkened(0.2), [S]),
		_ring(1.50, 0.058 * bulk, 0.058 * bulk, skin, [S]),
		_ring(1.545, 0.052 * bulk, 0.054 * bulk, skin, [S, Hd], [0.6, 0.4]),
		_ring(Vector3(0, 1.6, 0.005), 0.05 * bulk, 0.052 * bulk, skin, [Hd]),
	]
	b.layer = MAT_CLOTH
	b.loft(rings.slice(0, 13), 12)
	b.layer = MAT_SKIN
	b.loft(rings.slice(12, 16), 8)
	# Boucle de ceinture, poches de poitrine.
	b.set_bone(H)
	b.layer = MAT_METAL
	var t := _torso_at(0.985)
	_plate(b, Vector3(0, 0.985, t[2] - t[1] - 0.009), Vector2(0.024, 0.016), Color("8a8270"))
	b.set_bone(S)
	b.layer = MAT_CLOTH
	t = _torso_at(1.33)
	for sx in [-1.0, 1.0]:
		var px: float = 0.085 * bulk * sx
		var zf: float = t[2] - t[1] * sqrt(maxf(0.0, 1.0 - pow(px / t[0], 2.0)))
		var yaw: float = -0.3 * sx
		_plate(b, Vector3(px, 1.33, zf - 0.004), Vector2(0.034, 0.036), shirt_color.darkened(0.12), yaw)
		_plate(b, Vector3(px, 1.362, zf - 0.006), Vector2(0.036, 0.01), shirt_color.darkened(0.22), yaw)
	b.layer = MAT_CLOTH


## Plaque (deux triangles) tournée vers l'avant (-Z), pivotée de `yaw` puis inclinée de
## `roll` : détails du visage et des vêtements, bien moins coûteux qu'une boîte.
func _plate(b: MeshBuilder, center: Vector3, half: Vector2, col: Color, yaw: float = 0.0, roll: float = 0.0) -> void:
	var basis := Basis.from_euler(Vector3(0, yaw, roll))
	var a := center + basis * Vector3(-half.x, -half.y, 0)
	var bb := center + basis * Vector3(half.x, -half.y, 0)
	var c := center + basis * Vector3(half.x, half.y, 0)
	var d := center + basis * Vector3(-half.x, half.y, 0)
	b.quad(a, d, c, bb, col)


func _build_head(b: MeshBuilder, bn: Dictionary) -> void:
	var Hd: int = bn["head"]
	var zombie := style == Style.ZOMBIE
	var skin := _skin(skin_color)
	var hair := hair_color
	var scalp := skin_color.darkened(0.12)
	var head_col := func(p: Vector3) -> Color:
		var y := p.y - 1.56
		var line := lerpf(0.235, 0.1, clampf((p.z + 0.05) / 0.12, 0.0, 1.0))
		if y > line:
			if zombie and _noise(p * 16.0) < 0.55:
				return scalp
			return hair.darkened((_noise(p * 30.0) - 0.5) * 0.25)
		return skin.call(p)
	var rings := [
		_ring(Vector3(0, 1.60, -0.022), 0.05, 0.055, head_col, [Hd]),
		_ring(Vector3(0, 1.63, -0.014), 0.068, 0.084, head_col, [Hd]),
		_ring(Vector3(0, 1.68, -0.006), 0.078, 0.095, head_col, [Hd]),
		_ring(Vector3(0, 1.73, 0.0), 0.083, 0.1, head_col, [Hd]),
		_ring(Vector3(0, 1.78, 0.004), 0.085, 0.102, head_col, [Hd]),
		_ring(Vector3(0, 1.83, 0.008), 0.077, 0.094, head_col, [Hd]),
		_ring(Vector3(0, 1.862, 0.01), 0.056, 0.07, head_col, [Hd]),
	]
	b.layer = MAT_SKIN
	b.loft(rings, 12, 0.5, 0.55, Vector3(0, 0, -1))
	b.set_bone(Hd)
	# Visage : yeux, sourcils, nez, bouche, oreilles.
	var eye := Color(1, 0, 0) if zombie else Color("1a1512")
	var brow := hair_color.darkened(0.1)
	for sx in [-1.0, 1.0]:
		var yaw: float = -0.32 * sx
		b.layer = MAT_SKIN
		_plate(b, Vector3(0.033 * sx, 1.733, -0.0915), Vector2(0.012, 0.0068), Color("e8e0d4") if not zombie else Color("c8c0a0"), yaw)
		b.layer = MAT_METAL
		_plate(b, Vector3(0.0335 * sx, 1.733, -0.0928), Vector2(0.0058, 0.0058), eye, yaw)
		b.layer = MAT_HAIR
		_plate(b, Vector3(0.034 * sx, 1.754, -0.0935), Vector2(0.016, 0.0042), brow, yaw, -0.12 * sx)
		b.layer = MAT_SKIN
		_plate(b, Vector3(0.0855 * sx, 1.715, 0.004), Vector2(0.015, 0.021), skin_color.darkened(0.08), -PI * 0.5 * sx)
	b.layer = MAT_SKIN
	var nose := skin_color.darkened(0.04)
	var top := Vector3(0, 1.728, -0.098)
	var bl := Vector3(-0.013, 1.69, -0.1)
	var br := Vector3(0.013, 1.69, -0.1)
	var tip := Vector3(0, 1.695, -0.121)
	b.tri(top, tip, bl, nose)
	b.tri(top, br, tip, nose)
	b.tri(bl, tip, br, nose.darkened(0.15))
	var mouth := Color("3a1a16") if zombie else skin_color.darkened(0.35)
	_plate(b, Vector3(0, 1.657, -0.1015), Vector2(0.017 if not zombie else 0.022, 0.0035 if not zombie else 0.008), mouth)
	b.layer = MAT_CLOTH


func _build_arm(b: MeshBuilder, bn: Dictionary, side: int) -> void:
	var sname := "l" if side < 0 else "r"
	var Sh: int = bn["shoulder_" + sname]
	var El: int = bn["elbow_" + sname]
	var Hn: int = bn["hand_r"] if side > 0 else El
	var S: int = bn["spine"]
	var aw := bulk * (0.86 if style == Style.ZOMBIE and bulk < 1.2 else 1.0)
	var x := 0.25 * bulk * side
	var zombie := style == Style.ZOMBIE
	var shirt := _cloth(shirt_color, 0.12)
	var skin := _skin(skin_color)
	# Manches courtes ; déchirées chez les infectés.
	var arm_col := func(p: Vector3) -> Color:
		var hem := 1.122
		if zombie:
			hem = 1.2 + (_noise(p * 22.0) - 0.5) * 0.14
		return shirt.call(p) if p.y > hem else skin.call(p)
	var rings := [
		_ring(Vector3(x, 1.46, 0), 0.062 * aw, 0.066 * aw, arm_col, [Sh, S], [0.6, 0.4]),
		_ring(Vector3(x, 1.41, 0), 0.066 * aw, 0.068 * aw, arm_col, [Sh, S], [0.85, 0.15]),
		_ring(Vector3(x, 1.32, 0), 0.056 * aw, 0.06 * aw, arm_col, [Sh]),
		_ring(Vector3(x, 1.23, 0), 0.05 * aw, 0.053 * aw, arm_col, [Sh]),
		_ring(Vector3(x, 1.135, 0), 0.054 * aw, 0.056 * aw, arm_col, [Sh, El], [0.55, 0.45]),
		_ring(Vector3(x, 1.12, 0), 0.044 * aw, 0.046 * aw, arm_col, [Sh, El], [0.45, 0.55]),
		_ring(Vector3(x, 1.06, -0.004), 0.046 * aw, 0.048 * aw, arm_col, [El]),
		_ring(Vector3(x, 0.98, 0), 0.04 * aw, 0.042 * aw, arm_col, [El]),
		_ring(Vector3(x, 0.915, 0), 0.031 * aw, 0.036 * aw, arm_col, [El, Hn], [0.7, 0.3]),
		_ring(Vector3(x, 0.89, -0.004), 0.038, 0.046, skin, [Hn]),
		_ring(Vector3(x, 0.85, -0.006), 0.043, 0.052, skin, [Hn]),
		_ring(Vector3(x, 0.81, -0.004), 0.038, 0.047, skin, [Hn]),
	]
	b.layer = MAT_CLOTH
	b.loft(rings, 6, 0.5, 0.7)


func _build_leg(b: MeshBuilder, bn: Dictionary, side: int) -> void:
	var sname := "l" if side < 0 else "r"
	var H: int = bn["hips"]
	var Hp: int = bn["hip_" + sname]
	var Kn: int = bn["knee_" + sname]
	var w := bulk
	var x := 0.1 * w * side
	var zombie := style == Style.ZOMBIE
	var pants := _cloth(pants_color, 0.14)
	var skin := _skin(skin_color)
	var boot := _cloth(boots_color, 0.1)
	# Pantalon déchiré au bas des jambes chez les infectés.
	var leg_col := func(p: Vector3) -> Color:
		if zombie and p.y < 0.33 + (_noise(p * 20.0) - 0.5) * 0.12 and p.y > 0.2:
			return skin.call(p)
		return pants.call(p)
	var rings := [
		_ring(Vector3(x, 0.93, 0.004), 0.086 * w, 0.092 * w, leg_col, [H, Hp], [0.5, 0.5]),
		_ring(Vector3(x, 0.86, 0.004), 0.09 * w, 0.096 * w, leg_col, [H, Hp], [0.2, 0.8]),
		_ring(Vector3(x, 0.74, 0.0), 0.081 * w, 0.087 * w, leg_col, [Hp]),
		_ring(Vector3(x, 0.6, 0.0), 0.069 * w, 0.075 * w, leg_col, [Hp]),
		_ring(Vector3(x, 0.48, -0.002), 0.059 * w, 0.063 * w, leg_col, [Hp, Kn], [0.85, 0.15]),
		_ring(Vector3(x, 0.42, -0.008), 0.057 * w, 0.06 * w, leg_col, [Hp, Kn], [0.5, 0.5]),
		_ring(Vector3(x, 0.36, 0.004), 0.057 * w, 0.063 * w, leg_col, [Kn]),
		_ring(Vector3(x, 0.27, 0.006), 0.055 * w, 0.06 * w, leg_col, [Kn]),
		_ring(Vector3(x, 0.205, 0.002), 0.05 * w, 0.054 * w, leg_col, [Kn]),
	]
	b.layer = MAT_CLOTH
	b.loft(rings, 7)
	# Botte : tige, puis pied allongé vers l'avant (sur l'os du genou : pas de cheville).
	var shaft := [
		_ring(Vector3(x, 0.215, 0.002), 0.058 * w, 0.062 * w, boot, [Kn]),
		_ring(Vector3(x, 0.15, 0.004), 0.053 * w, 0.058 * w, boot, [Kn]),
		_ring(Vector3(x, 0.08, 0.008), 0.05 * w, 0.056 * w, boot, [Kn]),
	]
	b.layer = MAT_LEATHER
	b.loft(shaft, 7)
	var sole := boots_color.darkened(0.45)
	var foot_col := func(p: Vector3) -> Color:
		return sole if p.y < 0.024 else boot.call(p)
	var foot := [
		_ring(Vector3(x, 0.058, 0.06), 0.048 * w, 0.052, foot_col, [Kn]),
		_ring(Vector3(x, 0.05, -0.02), 0.054 * w, 0.05, foot_col, [Kn]),
		_ring(Vector3(x, 0.038, -0.11), 0.051 * w, 0.036, foot_col, [Kn]),
		_ring(Vector3(x, 0.032, -0.15), 0.043 * w, 0.028, foot_col, [Kn]),
	]
	b.loft(foot, 6, 0.6, 0.7, Vector3.UP)
	b.layer = MAT_CLOTH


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


func _build_headgear(b: MeshBuilder, bn: Dictionary, id: String, col: Color) -> void:
	var Hd: int = bn["head"]
	b.set_bone(Hd)
	match id:
		"gas_mask":
			b.layer = MAT_LEATHER
			var dark := Color("2e302c")
			b.loft([
				_ring(Vector3(0, 1.703, -0.045), 0.08, 0.085, col, [Hd]),
				_ring(Vector3(0, 1.7, -0.092), 0.074, 0.078, col, [Hd]),
				_ring(Vector3(0, 1.69, -0.114), 0.056, 0.058, col.darkened(0.1), [Hd]),
			], 10, -1.0, 0.5, Vector3.UP)
			b.loft([
				_ring(Vector3(0, 1.728, 0.0), 0.088, 0.106, dark, [Hd]),
				_ring(Vector3(0, 1.748, 0.0), 0.088, 0.106, dark, [Hd]),
			], 12)
			b.cylinder(Vector3(0, 1.665, -0.172), 0.032, 0.028, 0.06, 8, Color("3a3a36"), true, Vector3(PI / 2, 0, 0))
			b.layer = MAT_METAL
			for sx in [-1.0, 1.0]:
				b.box(Vector3(0.034 * sx, 1.735, -0.118), Vector3(0.036, 0.032, 0.008), Color("2a3a3a"))
		"military_helmet", "hard_hat":
			var hard := id == "hard_hat"
			b.layer = MAT_LEATHER if hard else MAT_METAL
			var rim := 0.122 if hard else 0.108
			b.loft([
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
	var zc := 0.108 * bulk + hd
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
		var px: float = 0.1 * bulk * sx
		var t := _torso_at(1.3)
		var zf: float = t[2] - t[1] * sqrt(maxf(0.0, 1.0 - pow(px / t[0], 2.0)))
		b.box(Vector3(px, 1.3, zf - 0.006), Vector3(0.035, 0.3, 0.012), strap, Vector3(0.12, 0, 0))
		b.box(Vector3(px, 1.488, 0.0), Vector3(0.04, 0.012, 0.2 * bulk), strap)
	b.layer = MAT_CLOTH


func _build_vest(b: MeshBuilder, bn: Dictionary, id: String) -> void:
	var S: int = bn["spine"]
	var H: int = bn["hips"]
	b.set_bone(S)
	var col := Color("4a4c44") if id == "makeshift_armor" else Color("3a4430")
	var fabric := _cloth(col, 0.16)
	b.layer = MAT_CLOTH
	b.loft([
		_torso_ring(1.05, fabric, [H, S], [0.3, 0.7], 0.016),
		_torso_ring(1.12, fabric, [S], [1.0], 0.018),
		_torso_ring(1.25, fabric, [S], [1.0], 0.02),
		_torso_ring(1.36, fabric, [S], [1.0], 0.02),
		_torso_ring(1.44, fabric, [S], [1.0], 0.018),
		_torso_ring(1.475, col.darkened(0.15), [S], [1.0], 0.006),
	], 12)
	var t := _torso_at(1.24)
	var front: float = t[2] - t[1] - 0.02
	if id == "makeshift_armor":
		b.layer = MAT_METAL
		for i in 3:
			b.box(Vector3(-0.1 + i * 0.1, 1.27, front - 0.006), Vector3(0.085, 0.1, 0.014), Color("6a5a48").darkened(i * 0.06), Vector3(0, 0, (i - 1) * 0.08))
		b.box(Vector3(0, 1.15, front - 0.004), Vector3(0.22, 0.05, 0.012), Color("5a4a3a"))
	else:
		b.layer = MAT_CLOTH
		for i in 3:
			b.box(Vector3(-0.08 + i * 0.08, 1.15, front - 0.012), Vector3(0.06, 0.08, 0.03), col.darkened(0.1))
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


func _process(delta: float) -> void:
	if _freeze > 0.0:
		_freeze -= delta
		delta *= 0.06
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		material.set_shader_parameter("flash", _flash)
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
	skeleton.set_bone_pose_position(_hips_bone, Vector3(_hips_offset.x, 0.93 + _hips_offset.y, 0))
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
