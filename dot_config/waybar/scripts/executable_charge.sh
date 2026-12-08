#!/usr/bin/env bash
# Battery charge limit, for the "…" menu (see menu.sh).
#
#   pick  : choose the limit in rofi
#   status: JSON with the state in plain words in the tooltip, like the
#           other menu scripts
#
# Writing goes through /usr/local/sbin/charge-limit, allowed without password
# (set up by run_onchange_after_18-laptop-power.sh.tmpl in the private repo).

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

BAT=/sys/class/power_supply/BAT0

mode() { grep -o '\[[^]]*\]' "$BAT/charge_types" 2>/dev/null | tr -d '[]'; }

label() {
    case "$(mode)" in
        Custom)   echo "$(t 'Batterie : limite à' 'Battery: limit at') $(cat "$BAT/charge_control_end_threshold") %" ;;
        Standard) echo "$(t 'Batterie : charge à 100 %' 'Battery: charge to 100 %')" ;;
        *)        echo "$(t 'Batterie : mode' 'Battery: mode') $(mode)" ;;
    esac
}

case "${1:-status}" in
    pick)
        now=$(mode)
        mark80="  "; mark100="  "
        [ "$now" = Custom ] && mark80="● "
        [ "$now" = Standard ] && mark100="● "
        choice=$(printf '%s\n' "${mark80}$(t 'Limiter à 80 %' 'Limit to 80 %')" "${mark100}$(t 'Charger à 100 %' 'Charge to 100 %')" \
            | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "$(t 'Batterie' 'Battery')") || exit 0
        case "$choice" in
            *80*)  target=80 ;;
            *100*) target=100 ;;
            *)     exit 0 ;;
        esac
        if sudo -n /usr/local/sbin/charge-limit "$target"; then
            notify-send -a power "$(t 'Batterie' 'Battery')" "$(label)" 2>/dev/null
        else
            notify-send -a power "$(t 'Batterie' 'Battery')" "$(t 'Échec : charge-limit installé ?' 'Failed: is charge-limit installed?')" 2>/dev/null
        fi
        ;;

    status)
        printf '{"tooltip":"%s"}\n' "$(label)"
        ;;
esac
