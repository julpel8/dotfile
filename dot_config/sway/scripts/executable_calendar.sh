#!/usr/bin/env bash
# TaskNotes agenda on the sway workspace "agenda", three columns: calendar
# (40 %), daily note (Obsidian "Daily notes" settings, 30 %), task list (30 %).
# Each view is a separate Obsidian window (popout, through the Advanced URI
# plugin): no icon column, no file tree. TaskNotes refuses the calendar in
# a separate window by default (freeze risk): isPopoutWindow() forced to
# false in plugins/tasknotes-dev/main.js.
#
# Restoring the calendar in a separate window at start freezes Obsidian:
# obsidian-start.sh clears the popout state before each start, and this
# script opens them afterwards. Windows already open are reused (sway marks
# agenda-cal / agenda-tasks / agenda-day). Main window = lowest con_id.
set -uo pipefail

WS=agenda
adv="obsidian://advanced-uri?vault=notes"
view="$adv&filepath=TaskNotes%2FViews%2F"

windows() {
    swaymsg -t get_tree | jq -c '[.. | objects | select(.app_id? == "md.obsidian.Obsidian")
        | {id, name: (.name // ""), marks}] | sort_by(.id)'
}

# Obsidian not running: start it (obsidian-start.sh, no popouts restored)
# and wait for its main window and the end of loading.
if [ "$(windows | jq length)" = 0 ]; then
    ~/.config/sway/scripts/obsidian-start.sh >/dev/null 2>&1 &
    for _ in $(seq 120); do
        [ "$(windows | jq length)" != 0 ] && break
        sleep 0.25
    done
    sleep 4
fi

# Find (or open) a popout: title starting with $1, mark $2, link $3.
# Closes duplicates, and a marked window whose title no longer matches
# (yesterday's note).
take_view() {
    local prefix=$1 mark=$2 link=$3 ids id
    for old in $(windows | jq -r --arg p "$prefix" --arg m "$mark" \
        '.[] | select((.marks | index($m)) and (.name | startswith($p) | not)) | .id'); do
        swaymsg -q "[con_id=$old] kill"
    done
    ids=$(windows | jq -r --arg p "$prefix" '.[1:] | map(select(.name | startswith($p))) | .[].id')
    if [ -z "$ids" ]; then
        xdg-open "$link" >/dev/null 2>&1
        for _ in $(seq 60); do
            ids=$(windows | jq -r --arg p "$prefix" '.[1:] | map(select(.name | startswith($p))) | .[].id')
            [ -n "$ids" ] && break
            sleep 0.25
        done
    fi
    [ -z "$ids" ] && return 1
    id=$(head -1 <<<"$ids")
    for dup in $(tail -n +2 <<<"$ids"); do swaymsg -q "[con_id=$dup] kill"; done
    swaymsg -q "[con_id=$id] mark --add $mark, move container to workspace $WS"
}

take_view calendar-default agenda-cal "${view}calendar-default.base&openmode=window" || exit 1
take_view tasks-default agenda-tasks "${view}tasks-default.base&openmode=window" || exit 1
take_view "$(date +%F)" agenda-day "$adv&daily=true&openmode=window" || exit 1

# Three columns, rebuilt on each call: move the note and the list out, set
# the calendar to side-by-side layout, then put them back after it.
swaymsg -q "workspace $WS; \
    [con_mark=agenda-day] move container to workspace agenda-tmp; \
    [con_mark=agenda-tasks] move container to workspace agenda-tmp; \
    [con_mark=agenda-cal] focus; layout splith; \
    [con_mark=agenda-day] move container to mark agenda-cal; \
    [con_mark=agenda-tasks] move container to mark agenda-day; \
    [con_mark=agenda-cal] resize set width 40 ppt; \
    [con_mark=agenda-day] resize set width 30 ppt"
# Workspace tabbed by default: the columns end up in a tabbed container
# (extra title bar). Switch it back to side by side.
tabbed=$(swaymsg -t get_tree | jq -r '.. | objects | select(.type? == "workspace" and .name == "agenda")
    | .. | objects | select(.layout? == "tabbed" or .layout? == "stacked") | .id')
for c in $tabbed; do swaymsg -q "[con_id=$c] layout splith" 2>/dev/null; done
swaymsg -q "[con_mark=agenda-cal] focus"
