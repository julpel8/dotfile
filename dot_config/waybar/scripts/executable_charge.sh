#!/usr/bin/env bash
# Limite de charge de la batterie, pour le menu « … » (cf. menu.sh).
#
#   pick   : choisit la limite dans rofi
#   status : JSON avec l'état en clair dans l'info-bulle, comme les autres
#            scripts du menu
#
# L'écriture passe par /usr/local/sbin/charge-limit, autorisé sans mot de passe
# (cf. desktop/charge-limit/install.sh dans la source chezmoi).

set -uo pipefail

BAT=/sys/class/power_supply/BAT0

mode() { grep -o '\[[^]]*\]' "$BAT/charge_types" 2>/dev/null | tr -d '[]'; }

label() {
    case "$(mode)" in
        Custom)   echo "Batterie : limite à $(cat "$BAT/charge_control_end_threshold") %" ;;
        Standard) echo "Batterie : charge à 100 %" ;;
        *)        echo "Batterie : mode $(mode)" ;;
    esac
}

case "${1:-status}" in
    pick)
        now=$(mode)
        mark80="  "; mark100="  "
        [ "$now" = Custom ] && mark80="● "
        [ "$now" = Standard ] && mark100="● "
        choice=$(printf '%s\n' "${mark80}Limiter à 80 %" "${mark100}Charger à 100 %" \
            | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "Batterie") || exit 0
        case "$choice" in
            *80*)  target=80 ;;
            *100*) target=100 ;;
            *)     exit 0 ;;
        esac
        if sudo -n /usr/local/sbin/charge-limit "$target"; then
            notify-send -a "Alimentation" "Batterie" "$(label)" 2>/dev/null
        else
            notify-send -a "Alimentation" "Batterie" "Échec : charge-limit installé ?" 2>/dev/null
        fi
        ;;

    status)
        printf '{"tooltip":"%s"}\n' "$(label)"
        ;;
esac
