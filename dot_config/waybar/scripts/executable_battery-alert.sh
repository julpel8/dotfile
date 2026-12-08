#!/usr/bin/env bash
# Low battery alert, run every minute by battery-alert.timer.
# Notifies once per threshold (20, 10, 5 %); resets when plugged in.
t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH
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
for limit in 5 10 20; do
    if [ "$cap" -le "$limit" ] && [ "$last" -gt "$limit" ]; then
        if [ "$limit" -le 5 ]; then
            notify-send -u critical -a battery "$(t 'Batterie à' 'Battery at') ${cap} %" \
                "$(t "Branche le chargeur. À 2 % le PC se met en veille profonde (ou s'éteint)." 'Plug in the charger. At 2 % the PC hibernates (or powers off).')"
        else
            notify-send -u normal -a battery "$(t 'Batterie à' 'Battery at') ${cap} %" "$(t 'Pense au chargeur.' 'Time to plug in.')"
        fi
        echo "$limit" > "$state"
        break
    fi
done
