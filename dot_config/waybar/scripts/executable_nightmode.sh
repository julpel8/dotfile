#!/usr/bin/env bash
# Waybar module: eye protection (blue light filter), with wlsunset.
#
# wlsunset is made to follow the sun, with a day and a night temperature.
# Here we want a manual switch, so we force a CONSTANT temperature by giving
# two adjacent values: it refuses -T equal to -t, but accepts a 1 K gap,
# which looks the same to the eye.
#
#   left click : on / off
#   right click: next step, like Shift+Alt+N (see cycle)
#
# Night mode does NOT touch colours: the theme is chosen separately
# (theme.sh).

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}"
LEVEL_FILE="$STATE_DIR/waybar-nightmode-level"
# The state is WRITTEN, not guessed from wlsunset running. Guessing was
# wrong for two reasons:
#   - started from a Waybar click, wlsunset inherited the process group of
#     the click handler and got killed with it; the mode stayed night but
#     `pgrep` saw nothing, so the icon went back to the sun and the next
#     click turned night on AGAIN instead of off;
#   - where the compositor has no gamma control (the Raspberry Pi: "gamma
#     control of output N failed"), wlsunset has no visible effect anyway,
#     and its fate says nothing about the wanted mode.
STATE_FILE="$STATE_DIR/waybar-nightmode-state"
# Steps of `cycle`, from mildest to warmest, in kelvins.
LEVELS=(4500 3500 2700)

# Same eye in both states: the module width does not move, the colour
# (on/off class, style.css) shows the state.
ICON_EYE=$''

read_level() { cat "$LEVEL_FILE" 2>/dev/null || echo "${LEVELS[1]}"; }
read_state() { cat "$STATE_FILE" 2>/dev/null || echo day; }
running() { [[ "$(read_state)" == "night" ]]; }

start() {
    local temp="$1"
    pkill -x wlsunset 2>/dev/null
    # `setsid` is required: without it, wlsunset stays in the process group
    # of the Waybar click handler, which the bar kills when done (and on each
    # SIGUSR2). In its own session, it survives.
    # -T must be strictly above -t: a 1 K gap is enough.
    setsid wlsunset -T "$((temp + 1))" -t "$temp" >/dev/null 2>&1 &
    echo "$temp" > "$LEVEL_FILE"
    echo night > "$STATE_FILE"
}

stop() {
    pkill -x wlsunset 2>/dev/null
    echo day > "$STATE_FILE"
}

# One notification on screen: the next one replaces the previous instead of
# piling up on repeated presses.
notify() {
    notify-send -a nightmode -h string:x-dunst-stack-tag:nightmode \
        "$(t 'Protection des yeux' 'Eye protection')" "$1" 2>/dev/null
}

# Only the icon changes: the module signal is enough, no bar rebuild.
refresh_waybar() {
    pkill -RTMIN+10 -x waybar 2>/dev/null
}

case "${1:-status}" in
    sync)
        # The state says night but wlsunset may have been killed (bar
        # restart, suspend): start it again without touching the state.
        if running && ! pgrep -x wlsunset >/dev/null 2>&1; then
            level="$(read_level)"
            setsid wlsunset -T "$((level + 1))" -t "$level" >/dev/null 2>&1 &
        fi
        ;;

    toggle)
        if running; then
            stop
            notify "$(t Désactivée Off)"
        else
            start "$(read_level)"
            notify "$(t Activée On), $(read_level) K"
        fi
        refresh_waybar
        ;;

    cycle)
        # Off: turn on at the mildest step. On: next, warmer step. After the
        # warmest: off.
        next=off
        if running; then
            cur="$(read_level)"
            for l in "${LEVELS[@]}"; do
                (( l < cur )) && { next="$l"; break; }
            done
        else
            next="${LEVELS[0]}"
        fi
        if [[ "$next" == off ]]; then
            stop
            notify "$(t Désactivée Off)"
        else
            start "$next"
            notify "$next K"
        fi
        refresh_waybar
        ;;

    status)
        if running; then
            printf '{"text":"%s","class":"on","tooltip":"%s"}\n' "$ICON_EYE" \
                "$(t "Protection des yeux active, $(read_level) K\\nClic : désactiver\\nClic droit ou Maj+Alt+N : plus chaud, puis éteinte" \
                     "Eye protection on, $(read_level) K\\nClick: turn off\\nRight click or Shift+Alt+N: warmer, then off")"
        else
            printf '{"text":"%s","class":"off","tooltip":"%s"}\n' "$ICON_EYE" \
                "$(t "Protection des yeux inactive\\nClic : activer ($(read_level) K)\\nClic droit ou Maj+Alt+N : activer (${LEVELS[0]} K)" \
                     "Eye protection off\\nClick: turn on ($(read_level) K)\\nRight click or Shift+Alt+N: turn on (${LEVELS[0]} K)")"
        fi
        ;;
esac
