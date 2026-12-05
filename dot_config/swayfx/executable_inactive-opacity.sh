#!/usr/bin/env bash
# inactive-opacity.sh — fenêtres inactives un peu transparentes, l'active
# opaque. Lancé une fois par session depuis ~/.config/swayfx/config.
#
# sway n'a pas de réglage pour ça : on écoute les changements de focus et on
# pose `opacity` à la main sur l'ancienne et la nouvelle fenêtre. swayfx floute
# ce qu'il y a derrière.

set -uo pipefail

INACTIVE="${1:-0.85}"

# Au démarrage : toutes les fenêtres sauf celle qui a le focus.
swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .focused == false) | .id' |
    while read -r id; do swaymsg "[con_id=$id] opacity $INACTIVE" >/dev/null; done

prev="$(swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .focused) | .id' | head -1)"

swaymsg -t subscribe -m '["window"]' |
    jq --unbuffered -r 'select(.change == "focus") | .container.id' |
    while read -r id; do
        if [[ -n "$prev" && "$prev" != "$id" ]]; then
            swaymsg "[con_id=$prev] opacity $INACTIVE" >/dev/null 2>&1
        fi
        swaymsg "[con_id=$id] opacity 1" >/dev/null 2>&1
        prev="$id"
    done
