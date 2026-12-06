#!/usr/bin/env bash
# Lance toute la batterie de tests automatisés du jeu.
#
# Usage (depuis le dossier game/) :
#   tools/run_tests.sh                 # tests seuls
#   tools/run_tests.sh /tmp/captures   # tests + captures d'écran dans ce dossier
#
# Prérequis : la commande `godot` (4.7.x) dans le PATH. Sous Linux sans écran,
# les tests graphiques passent par xvfb-run (paquet xvfb).
# Les tests utilisent leurs propres emplacements de sauvegarde
# (user://saves_test/) : les parties du joueur ne sont jamais touchées.

set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
SHOTS="${1:-}"
LOG_DIR="$(mktemp -d)"
FAILED=0

run() {
	local name="$1" scene="$2" mode="$3"
	local log="$LOG_DIR/$(basename "$scene" .tscn).log"
	local -a cmd
	if [ "$mode" = "headless" ]; then
		cmd=("$GODOT" --headless --path . "$scene")
	else
		cmd=("$GODOT" --path . --resolution 1600x900 "$scene")
		if [ -z "${DISPLAY:-}" ] && command -v xvfb-run > /dev/null; then
			cmd=(xvfb-run -a -s "-screen 0 1600x900x24" "${cmd[@]}")
		fi
		[ -n "$SHOTS" ] && cmd+=(-- "$SHOTS")
	fi
	printf '%-28s' "$name"
	# Échec aussi si un script ou un shader ne compile pas, ou si aucune vérification n'a eu lieu.
	if timeout 900 "${cmd[@]}" > "$log" 2>&1 \
		&& ! grep -qE 'Parse Error|Compile Error|SHADER ERROR' "$log" \
		&& ! grep -qE '^0 / 0 vérifications' "$log"; then
		echo "OK   $(grep -hE 'vérifications réussies|Scripts vérifiés|Erreurs de données' "$log" | tail -1)"
	else
		echo "ÉCHEC (journal : $log)"
		grep -hE '✗|SCRIPT ERROR|Parse Error' "$log" | head -20 | sed 's/^/    /'
		FAILED=$((FAILED + 1))
	fi
}

# Les nouveaux class_name doivent être enregistrés avant l'exécution.
"$GODOT" --headless --path . --import > /dev/null 2>&1

run "Analyse des scripts"      res://tests/parse_check.tscn   headless
run "Chargement des données"   res://tests/smoke_test.tscn    headless
run "Parcours menu/sauvegarde" res://tests/flow_test.tscn     window
run "Boucle de jeu"            res://tests/gameplay_test.tscn window
run "Combat et ennemis"        res://tests/combat_test.tscn   window
# Avec un dossier de captures : aussi le menu principal et chaque écran de l'interface en jeu.
if [ -n "$SHOTS" ]; then
	run "Captures du menu"         res://tests/menu_shot.tscn     window
	run "Captures de l'interface"  res://tests/ui_shot.tscn       window
fi

echo
if [ "$FAILED" -eq 0 ]; then
	echo "Tous les tests sont passés."
else
	echo "$FAILED série(s) de tests en échec."
fi
exit "$FAILED"
