#!/usr/bin/env bash
# Screenshots, whatever the distribution.
#
# Fedora packages `grimshot` (from sway-contrib); Debian and Raspberry Pi OS
# do not, but have grim, slurp and wl-copy. This script uses grimshot when
# present and does its job by hand otherwise, so the sway config needs no
# per-machine commands.
#
# Usage:  screenshot.sh {screen|area|active} [save]

set -uo pipefail

mode="${1:-screen}"
action="${2:-copy}"

# Pictures folder of the session language (~/Images in French, ~/Pictures in English).
DEST_DIR="${XDG_PICTURES_DIR:-$(xdg-user-dir PICTURES 2>/dev/null)}"
[ -d "$DEST_DIR" ] || DEST_DIR="$HOME"
DEST="$DEST_DIR/capture-$(date +%F_%H-%M-%S).png"

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH
notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a screenshot "$@"; }

if command -v grimshot >/dev/null 2>&1; then
    case "$action" in
        save) grimshot --notify save "$mode" "$DEST" ;;
        *)    grimshot --notify copy "$mode" ;;
    esac
    exit $?
fi

# --- Fallback without grimshot -------------------------------------------------
# Quoting note: the Python snippet is passed in double quotes, so it cannot
# contain any. Hence %s formatting rather than
# f-strings.
geom=""
case "$mode" in
    area)
        geom=$(slurp 2>/dev/null) || exit 0   # Esc during selection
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
        [ -z "$geom" ] && { notify "$(t 'Capture' 'Screenshot')" "$(t 'Aucune fenêtre focalisée' 'No focused window')"; exit 1; }
        ;;
esac

if [ -n "$geom" ]; then
    shot=(grim -g "$geom")
else
    shot=(grim)
fi

if [ "$action" = "save" ]; then
    "${shot[@]}" "$DEST" && notify "$(t 'Capture enregistrée' 'Screenshot saved')" "$DEST"
else
    "${shot[@]}" - | wl-copy && notify "$(t 'Capture copiée' 'Screenshot copied')" "$(t 'Dans le presse-papier' 'To the clipboard')"
fi
