#!/usr/bin/env bash
# Starts Obsidian (flatpak). Before a cold start, removes the separate
# windows (popouts) from the saved vault state: TaskNotes freezes Obsidian
# when it restores its calendar in a separate window (see
# ~/.config/sway/scripts/calendar.sh, which opens them once Obsidian runs).
# Used by the launcher (~/.local/share/applications/md.obsidian.Obsidian.desktop)
# and so also by obsidian:// links.
set -uo pipefail

WS_JSON="$HOME/notes/.obsidian/workspace.json"

if ! pgrep -f '^/app/obsidian' >/dev/null && [ -f "$WS_JSON" ]; then
    if [ "$(jq '.floating.children // [] | length' "$WS_JSON")" != 0 ]; then
        tmp=$(mktemp "$WS_JSON.XXXXXX")
        jq '.floating.children = [] | .active = null' "$WS_JSON" > "$tmp" \
            && mv "$tmp" "$WS_JSON" || rm -f "$tmp"
    fi
fi

exec /usr/bin/flatpak run --branch=stable --arch=x86_64 --command=obsidian.sh \
    --file-forwarding md.obsidian.Obsidian @@u "$@" @@
