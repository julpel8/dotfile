#!/usr/bin/env bash
# Waybar module: accordion mode (master-stack tiling), driven by accordion.py.
#
# The on/off state IS the daemon running (as night mode is wlsunset):
#   left click: on / off
#
# When turning on, we disable `focus_follows_mouse`: otherwise the daemon
# rearranging windows slides them under the pointer, which triggers a focus,
# so a promotion, so a rearrangement... endless loop. We restore it to `yes`
# when turning off. Promotion then happens by keyboard and click (hover no
# longer focuses), which is exactly the wanted behaviour.

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/sway-accordion"
ENABLED_FILE="$STATE_DIR/enabled"      # "0" = chosen off; missing/"1" = on
LOG_FILE="$STATE_DIR/daemon.log"
PID_FILE="$STATE_DIR/pid"              # written by accordion.py at start
DAEMON="${XDG_CONFIG_HOME:-$HOME/.config}/sway/scripts/accordion.py"
PATTERN='sway/scripts/accordion.py'

ICON=$'\uf0db'      # two columns -> hints at master + stack

# State = is the PID written by the daemon alive? More reliable than
# `pgrep -f`, which would match any process whose command line holds the
# path (an editor open on it, a shell printing it...).
running() {
    local pid
    pid=$(cat "$PID_FILE" 2>/dev/null) || return 1
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

start_daemon() {
    # `setsid -f`: double fork, the daemon is fully detached. Started from the
    # Waybar click, a plain `&` died with the short-lived `on-click` subshell,
    # hence the mode could not be turned back on. Output is logged to show a
    # possible crash (missing i3ipc, IPC error).
    if ! running; then
        setsid -f python3 "$DAEMON" >>"$LOG_FILE" 2>&1
        # The Python daemon takes ~200-400 ms to appear; wait until it is
        # there before returning, otherwise the following `status` (refreshed
        # by the signal) would read a state still "off" and the icon would lag.
        # wlsunset (night mode) does not have this issue as it starts at once.
        for _ in $(seq 20); do running && break; sleep 0.05; done
    fi
    swaymsg focus_follows_mouse no >/dev/null 2>&1
}

stop_daemon() {
    local pid
    pid=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
    pkill -f "$PATTERN" 2>/dev/null      # belt and braces (lost PID)
    # Wait for actual death before signalling the bar, otherwise status
    # would read "on" again.
    for _ in $(seq 20); do running || break; sleep 0.05; done
    rm -f "$PID_FILE"
    swaymsg focus_follows_mouse yes >/dev/null 2>&1
}

mkdir -p "$STATE_DIR"

case "${1:-status}" in
    sync)
        # Called by the sway config at start: restores the chosen state.
        if [[ "$(cat "$ENABLED_FILE" 2>/dev/null)" == "0" ]]; then
            swaymsg focus_follows_mouse yes >/dev/null 2>&1
        else
            start_daemon
        fi
        ;;

    toggle)
        if running; then
            stop_daemon
            echo 0 > "$ENABLED_FILE"
            notify-send -a accordion "$(t 'Mode accordéon' 'Accordion mode')" "$(t Désactivé Off)" 2>/dev/null
        else
            start_daemon
            echo 1 > "$ENABLED_FILE"
            notify-send -a accordion "$(t 'Mode accordéon' 'Accordion mode')" "$(t Activé On)" 2>/dev/null
        fi
        pkill -RTMIN+13 waybar 2>/dev/null
        ;;

    status)
        if running; then
            printf '{"text":"%s","class":"on","tooltip":"%s"}\n' "$ICON" "$(t 'Mode accordéon actif\nClic : désactiver' 'Accordion mode on\nClick: turn off')"
        else
            printf '{"text":"%s","class":"off","tooltip":"%s"}\n' "$ICON" "$(t 'Mode accordéon inactif\nClic : activer' 'Accordion mode off\nClick: turn on')"
        fi
        ;;
esac
