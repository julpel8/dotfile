#!/usr/bin/env bash
# Waybar module: which screen shows the desktop.
#
# The module only shows up with at least two screens plugged in (empty text =
# Waybar hides the module). Three modes:
#   both     : both screens on, side by side (extended desktop);
#   internal : laptop screen only;
#   external : plugged-in screen only.
#
#   status : JSON for Waybar (icon of the current mode)
#   cycle  : next mode (both -> external -> internal -> both)
#   pick   : choose the mode in rofi
#
# Positions and scales stay those of kanshi: we only turn outputs on or
# off. On unplug, kanshi goes back to its `solo` profile, which turns the
# internal screen back on: no risk of being left with everything off.

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

ICON_BOTH=$'\uf108'      # monitor            -> both
ICON_INTERNAL=$'\uf109'  # laptop             -> internal screen only
ICON_EXTERNAL=$'\uf26c'  # tv                 -> external screen only

outputs() {
    # One line per plugged output: name<TAB>active(true/false)
    swaymsg -t get_outputs -r | jq -r '.[] | "\(.name)\t\(.active)"'
}

is_internal() { [[ "$1" == eDP* || "$1" == LVDS* || "$1" == DSI* ]]; }

current_mode() {
    local name active int_on=0 ext_on=0
    while IFS=$'\t' read -r name active; do
        [ "$active" = true ] || continue
        if is_internal "$name"; then int_on=1; else ext_on=1; fi
    done < <(outputs)
    if   [ $int_on = 1 ] && [ $ext_on = 1 ]; then echo both
    elif [ $ext_on = 1 ]; then echo external
    else echo internal
    fi
}

apply() {
    local mode=$1 name active int ext
    while IFS=$'\t' read -r name active; do
        if is_internal "$name"; then int=$name; else ext+=" $name"; fi
    done < <(outputs)
    [ -n "${int:-}" ] && [ -n "${ext:-}" ] || return 1

    # Always turn on BEFORE turning off: never zero active screens, even for
    # a moment.
    case "$mode" in
        both)
            swaymsg "output $int enable" >/dev/null
            for o in $ext; do swaymsg "output $o enable" >/dev/null; done
            ;;
        internal)
            swaymsg "output $int enable" >/dev/null
            for o in $ext; do swaymsg "output $o disable" >/dev/null; done
            ;;
        external)
            for o in $ext; do swaymsg "output $o enable" >/dev/null; done
            swaymsg "output $int disable" >/dev/null
            ;;
    esac
    pkill -RTMIN+15 waybar 2>/dev/null
}

label() {
    case "$1" in
        both)     t 'Les deux écrans' 'Both screens' ;;
        internal) t 'Écran du portable seul' 'Laptop screen only' ;;
        external) t 'Écran externe seul' 'External screen only' ;;
    esac
}

case "${1:-status}" in
    status)
        if [ "$(outputs | wc -l)" -lt 2 ]; then
            echo '{"text":""}'
            exit 0
        fi
        mode=$(current_mode)
        case "$mode" in
            both)     icon=$ICON_BOTH ;;
            internal) icon=$ICON_INTERNAL ;;
            external) icon=$ICON_EXTERNAL ;;
        esac
        printf '{"text":"%s","class":"%s","tooltip":"%s %s\\n%s"}\n' \
            "$icon" "$mode" "$(t 'Affichage :' 'Display:')" "$(label "$mode")" "$(t 'Clic : mode suivant\nClic droit : choisir' 'Click: next mode\nRight click: choose')"
        ;;

    cycle)
        case "$(current_mode)" in
            both)     apply external ;;
            external) apply internal ;;
            *)        apply both ;;
        esac
        ;;

    pick)
        i=$(printf '%s\n' "$(label both)" "$(label internal)" "$(label external)" \
            | rofi -dmenu -format i -i -p "$(t Affichage Display)") || exit 0
        case "$i" in
            0) apply both ;;
            1) apply internal ;;
            2) apply external ;;
        esac
        ;;
esac
