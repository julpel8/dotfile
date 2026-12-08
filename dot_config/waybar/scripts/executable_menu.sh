#!/usr/bin/env bash
# Waybar "…" module: settings kept in a rofi menu instead of one icon each in
# the bar. Theme and its wallpaper, idle, power and battery (laptop).
# Light/dark switch and eye protection have their own button.
#
#   click : opens the menu
#   status: "…", plus an orange eye when idle is blocked (a state you want to
#           notice and undo, like the old idle_inhibitor module)
#
# Each row calls the script of its setting, which keeps its own logic.
# A single click accepts a row (-me-accept-entry): by default rofi only
# highlights it, and a double click sometimes hit the next row.

set -uo pipefail

DIR="$(dirname "$0")"

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

# Icons as Unicode escapes (see tailscale.sh). Check: fc-match ":charset=f141" family
ICON_MENU=$''   # ellipsis
ICON_EYE=$''    # eye: idle blocked

# summary <script> [command] [n]: line n (0 by default) of the tooltip of a
# module, the first one stating its state in plain words.
summary() {
    "$DIR/$1" "${2:-status}" 2>/dev/null | python3 -c '
import json,sys
try: print(json.load(sys.stdin).get("tooltip","").split("\n")[int(sys.argv[1])])
except Exception: print("")' "${3:-0}"
}

laptop() { "$DIR/powerprofile.sh" status 2>/dev/null | grep -qv '"absent"'; }

case "${1:-status}" in
    open)
        theme=$(summary theme.sh)                    # "Dark theme: Brogrammer"

        # Rows and their actions, in step: rofi returns the index (-format i).
        rows=("${theme:-$(t 'Thème' 'Theme')}…" "$(t "Fond d'écran du thème…" 'Theme wallpaper…')")
        acts=("theme.sh pick" "theme.sh wallpaper")
        if [ "$("$DIR/idle.sh" status)" = blocked ]; then
            rows+=("$(t 'Rétablir la veille (bloquée)' 'Restore idle (blocked)')")
        else
            rows+=("$(t 'Bloquer la veille' 'Block idle')")
        fi
        acts+=("idle.sh toggle")
        if laptop; then rows+=("$(summary powerprofile.sh)…"); acts+=("powerprofile.sh pick"); fi
        if [ -e /sys/class/power_supply/BAT0/charge_types ]; then
            rows+=("$(summary charge.sh)…"); acts+=("charge.sh pick")
        fi

        i=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -format i -me-select-entry '' -me-accept-entry MousePrimary -i -p "$(t 'Réglages' 'Settings')") || exit 0
        [ -n "$i" ] || exit 0
        read -r script cmd <<<"${acts[$i]}"
        "$DIR/$script" "$cmd"
        pkill -RTMIN+16 waybar 2>/dev/null
        ;;

    status)
        tip="$(t 'Réglages : thème, veille' 'Settings: theme, idle')"
        laptop && tip+="$(t ', alimentation' ', power')"
        if [ "$("$DIR/idle.sh" status)" = blocked ]; then
            printf '{"text":"%s %s","class":"inhibit","tooltip":"%s\\n%s"}\n' \
                "$ICON_EYE" "$ICON_MENU" "$(t 'Veille bloquée, l écran reste allumé' 'Idle blocked, the screen stays on')" "$tip"
        else
            printf '{"text":"%s","class":"normal","tooltip":"%s"}\n' "$ICON_MENU" "$tip"
        fi
        ;;
esac
