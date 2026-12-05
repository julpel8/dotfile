#!/usr/bin/env bash
# Alerte batterie faible, lancée chaque minute par battery-alert.timer.
# Notifie une fois par seuil (20, 10, 5 %) ; repart à zéro quand on branche.
set -u
BAT=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
[ -n "$BAT" ] || exit 0
cap=$(cat "$BAT/capacity")
status=$(cat "$BAT/status")
state="${XDG_RUNTIME_DIR:-/tmp}/battery-alert.last"

if [ "$status" != "Discharging" ]; then
    rm -f "$state"
    exit 0
fi

last=$(cat "$state" 2>/dev/null || echo 101)
for seuil in 5 10 20; do
    if [ "$cap" -le "$seuil" ] && [ "$last" -gt "$seuil" ]; then
        if [ "$seuil" -le 5 ]; then
            notify-send -u critical -a batterie "Batterie à ${cap} %" \
                "Branche le chargeur. À 2 % le PC se met en veille profonde (ou s'éteint)."
        else
            notify-send -u normal -a batterie "Batterie à ${cap} %" "Pense au chargeur."
        fi
        echo "$seuil" > "$state"
        break
    fi
done
