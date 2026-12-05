#!/usr/bin/env bash
# Module Waybar : sur quel écran afficher le bureau.
#
# Le module n'apparaît que si au moins deux écrans sont branchés (texte vide =
# Waybar masque le module). Trois modes :
#   both     : les deux écrans allumés, côte à côte (bureau étendu) ;
#   internal : seulement l'écran du portable ;
#   external : seulement l'écran branché.
#
#   status : JSON pour Waybar (icône du mode courant)
#   cycle  : mode suivant (both -> external -> internal -> both)
#   pick   : choisir le mode dans rofi
#
# Positions et échelles restent celles de kanshi : on ne fait qu'allumer ou
# éteindre des sorties. Au débranchement, kanshi repasse sur son profil `solo`,
# qui rallume l'écran interne : pas de risque de rester avec tout éteint.

set -uo pipefail

ICON_BOTH=$''      # écran              -> les deux
ICON_INTERNAL=$''  # portable           -> écran interne seul
ICON_EXTERNAL=$''  # télé               -> écran externe seul

outputs() {
    # Une ligne par sortie branchée : nom<TAB>active(true/false)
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

    # Toujours allumer AVANT d'éteindre : jamais zéro écran actif, même un
    # instant.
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
        both)     echo "Les deux écrans" ;;
        internal) echo "Écran du portable seul" ;;
        external) echo "Écran externe seul" ;;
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
        printf '{"text":"%s","class":"%s","tooltip":"Affichage : %s\\nClic : mode suivant\\nClic droit : choisir"}\n' \
            "$icon" "$mode" "$(label "$mode")"
        ;;

    cycle)
        case "$(current_mode)" in
            both)     apply external ;;
            external) apply internal ;;
            *)        apply both ;;
        esac
        ;;

    pick)
        choice=$(printf '%s\n' "Les deux écrans" "Écran du portable seul" "Écran externe seul" \
            | rofi -dmenu -i -p "Affichage") || exit 0
        case "$choice" in
            "Les deux écrans")        apply both ;;
            "Écran du portable seul") apply internal ;;
            "Écran externe seul")     apply external ;;
        esac
        ;;
esac
