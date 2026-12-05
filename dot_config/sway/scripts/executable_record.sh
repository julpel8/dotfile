#!/usr/bin/env bash
# Capture vidéo de l'écran ou d'une zone, par wf-recorder.
#
# Pendant de screenshot.sh pour l'image animée. Un seul raccourci sert à
# démarrer ET à arrêter : wf-recorder n'a pas de mode « toggle », c'est ce
# script qui tient l'état — la présence du processus suffit, on n'a donc pas de
# fichier de verrou à nettoyer après un plantage.
#
# L'arrêt passe par SIGINT et NON par SIGKILL : wf-recorder doit finaliser le
# conteneur MP4 (écriture de l'index) sinon le fichier est illisible.
#
# Usage :  record.sh {screen|area}   — relancer avec n'importe quel argument
#                                      arrête l'enregistrement en cours.

set -uo pipefail

mode="${1:-screen}"

DEST_DIR="${XDG_VIDEOS_DIR:-$HOME/Vidéos}"
[ -d "$DEST_DIR" ] || DEST_DIR="${XDG_PICTURES_DIR:-$HOME/Images}"
[ -d "$DEST_DIR" ] || DEST_DIR="$HOME"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a "Enregistrement" "$@"; }

if pgrep -x wf-recorder >/dev/null 2>&1; then
    pkill -INT -x wf-recorder
    notify "Enregistrement" "Arrêté — fichier enregistré dans $DEST_DIR"
    exit 0
fi

if ! command -v wf-recorder >/dev/null 2>&1; then
    notify "Enregistrement" "wf-recorder n'est pas installé"
    exit 1
fi

DEST="$DEST_DIR/capture-$(date +%F_%H-%M-%S).mp4"

geom=""
if [ "$mode" = "area" ]; then
    geom=$(slurp 2>/dev/null) || exit 0   # Échap pendant la sélection
fi

if [ -n "$geom" ]; then
    wf-recorder -g "$geom" -f "$DEST" >/dev/null 2>&1 &
else
    wf-recorder -f "$DEST" >/dev/null 2>&1 &
fi

# Laisser wf-recorder démarrer avant d'annoncer : s'il échoue (sortie occupée,
# encodeur absent), il meurt dans la seconde et la notification serait fausse.
sleep 1
if pgrep -x wf-recorder >/dev/null 2>&1; then
    notify "Enregistrement" "En cours — même raccourci pour arrêter"
else
    notify "Enregistrement" "Échec du démarrage de wf-recorder"
fi
