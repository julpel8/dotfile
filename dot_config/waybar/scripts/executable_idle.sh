#!/usr/bin/env bash
# Idle blocking, for the "…" menu (menu.sh).
#
# Replaces the built-in Waybar module `idle_inhibitor`, which a script cannot
# drive. Block = stop swayidle; restore = start it again with EXACTLY its
# original arguments, read from /proc when it was stopped. So the
# `exec swayidle …` line of sway/config stays the only one that knows the
# delays (lock at 5 min, screen off at 10 min).
#
#   toggle: block or restore idle
#   status: prints "blocked" or "normal"

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

set -uo pipefail

SAVED="${XDG_RUNTIME_DIR:-/tmp}/swayidle.cmdline"

pid() { pgrep -u "$USER" -x swayidle | head -1; }

case "${1:-status}" in
    toggle)
        p=$(pid)
        if [ -n "$p" ]; then
            # Arguments split by null bytes: they contain spaces.
            cp "/proc/$p/cmdline" "$SAVED" && kill "$p"
            notify-send -a idle "$(t 'Veille bloquée' 'Idle blocked')" "$(t "L'écran reste allumé et ne se verrouille plus" 'The screen stays on and no longer locks')" 2>/dev/null
        elif [ -s "$SAVED" ]; then
            mapfile -d '' -t args < "$SAVED"
            # setsid: otherwise swayidle dies with the Waybar click handler.
            setsid "${args[@]}" >/dev/null 2>&1 &
            notify-send -a idle "$(t 'Veille rétablie' 'Idle restored')" "$(t 'Verrouillage automatique de nouveau actif' 'Automatic lock is on again')" 2>/dev/null
        else
            notify-send -a idle -u critical "$(t 'Veille' 'Idle')" \
                "$(t 'swayidle ne tourne pas et ses arguments sont inconnus : recharger sway' 'swayidle is not running and its arguments are unknown: reload sway')" 2>/dev/null
        fi
        ;;
    status)
        if [ -z "$(pid)" ] && [ -s "$SAVED" ]; then echo blocked; else echo normal; fi
        ;;
esac
