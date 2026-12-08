#!/usr/bin/env bash
# Clipboard: rofi menu over the cliphist history, with a first entry that
# clears everything. Moved out of the sway config into its own script: doing
# it inline meant nesting single and double quotes across several levels
# of sh -c, unreadable for this one addition.
set -uo pipefail

case ${LANG:-} in
    fr*) WIPE="🗑 Vider l'historique"; TITLE="Presse-papier"; DONE="Historique vidé" ;;
    *)   WIPE="🗑 Clear history";       TITLE="Clipboard";     DONE="History cleared" ;;
esac

selection=$(
    { printf '%s\n' "$WIPE"; cliphist list; } | rofi -dmenu -p "$TITLE"
)

[ -z "$selection" ] && exit 0

if [ "$selection" = "$WIPE" ]; then
    cliphist wipe
    notify-send -a "$TITLE" "$TITLE" "$DONE" 2>/dev/null
else
    printf '%s' "$selection" | cliphist decode | wl-copy
fi
