#!/usr/bin/env bash
# Test multijoueur : lance deux instances du jeu (hôte + invité) reliées en local
# (ENet, 127.0.0.1) et affiche leurs résultats.
#
# Usage (depuis le dossier game/) :
#   tools/run_net_test.sh                 # test seul
#   tools/run_net_test.sh /tmp/captures   # test + captures des deux écrans
#
# Sous Linux sans écran, chaque instance tourne dans son propre xvfb-run.

set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
SHOTS="${1:-}"
LOG_DIR="$(mktemp -d)"

launch() {
	local role="$1"
	local -a cmd=("$GODOT" --path . --resolution 1280x720 res://tests/net_test.tscn -- "$role")
	[ -n "$SHOTS" ] && cmd+=("$SHOTS")
	if [ -z "${DISPLAY:-}" ] && command -v xvfb-run > /dev/null; then
		cmd=(xvfb-run -a -s "-screen 0 1280x720x24" "${cmd[@]}")
	fi
	timeout 400 "${cmd[@]}" > "$LOG_DIR/$role.log" 2>&1 &
}

"$GODOT" --headless --path . --import > /dev/null 2>&1
launch host
HOST_PID=$!
launch guest
GUEST_PID=$!
wait "$HOST_PID"
HOST_RC=$?
wait "$GUEST_PID"
GUEST_RC=$?

for role in host guest; do
	echo "--- ${role} ---"
	sed -n '/=== RÉSULTATS/,$p' "$LOG_DIR/$role.log" | grep -E '^\[|vérifications'
	grep -hE 'SCRIPT ERROR|Parse Error' "$LOG_DIR/$role.log" | sort | uniq -c | head -10
done
echo "Journaux : $LOG_DIR"
if [ "$HOST_RC" -eq 0 ] && [ "$GUEST_RC" -eq 0 ]; then
	echo "Test multijoueur réussi."
	exit 0
fi
echo "Test multijoueur en échec (hôte $HOST_RC, invité $GUEST_RC)."
exit 1
