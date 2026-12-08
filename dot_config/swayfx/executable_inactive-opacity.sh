#!/usr/bin/env bash
# inactive-opacity.sh: inactive windows slightly transparent, the active
# one opaque. Started once per session from ~/.config/swayfx/config.
#
# sway has no setting for this: we listen to focus changes and set
# `opacity` by hand on the old and new window. swayfx blurs what is
# behind.

set -uo pipefail

INACTIVE="${1:-0.85}"

# At start: every window except the focused one.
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
