#!/usr/bin/env bash
# Captures d'écran, indépendamment de la distribution.
#
# Fedora empaquette `grimshot` (fourni par sway-contrib) ; Debian et Raspberry
# Pi OS ne l'ont pas, mais ont grim, slurp et wl-copy. Ce script utilise
# grimshot s'il est là, et refait son travail à la main sinon — ce qui évite de
# mettre des commandes différentes dans la config sway selon la machine.
#
# Usage :  screenshot.sh {screen|area|active} [save]

set -uo pipefail

mode="${1:-screen}"
action="${2:-copy}"

DEST_DIR="${XDG_PICTURES_DIR:-$HOME/Images}"
[ -d "$DEST_DIR" ] || DEST_DIR="$HOME"
DEST="$DEST_DIR/capture-$(date +%F_%H-%M-%S).png"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a Capture "$@"; }

if command -v grimshot >/dev/null 2>&1; then
    case "$action" in
        save) grimshot --notify save "$mode" "$DEST" ;;
        *)    grimshot --notify copy "$mode" ;;
    esac
    exit $?
fi

# --- Repli sans grimshot -----------------------------------------------------
# Note de quoting : le fragment Python est passé entre apostrophes simples, il
# ne peut donc en contenir aucune. D'où le formatage par %s plutôt que par
# f-string.
geom=""
case "$mode" in
    area)
        geom=$(slurp 2>/dev/null) || exit 0   # Échap pendant la sélection
        ;;
    active)
        geom=$(swaymsg -t get_tree 2>/dev/null | python3 -c "
import json, sys

def find(n):
    if n.get('focused'):
        return n.get('rect')
    for key in ('nodes', 'floating_nodes'):
        for child in n.get(key, []):
            hit = find(child)
            if hit:
                return hit
    return None

r = find(json.load(sys.stdin))
if r:
    print('%s,%s %sx%s' % (r['x'], r['y'], r['width'], r['height']))
")
        [ -z "$geom" ] && { notify "Capture" "Aucune fenêtre focalisée"; exit 1; }
        ;;
esac

if [ -n "$geom" ]; then
    shot=(grim -g "$geom")
else
    shot=(grim)
fi

if [ "$action" = "save" ]; then
    "${shot[@]}" "$DEST" && notify "Capture enregistrée" "$DEST"
else
    "${shot[@]}" - | wl-copy && notify "Capture copiée" "Dans le presse-papier"
fi
