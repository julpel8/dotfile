#!/usr/bin/env bash
# Lance Obsidian (flatpak). Avant un démarrage à froid, retire les fenêtres à
# part (popouts) de l'état sauvegardé du vault : TaskNotes gèle Obsidian
# quand il restaure son calendrier dans une fenêtre à part (cf.
# ~/.config/sway/scripts/calendar.sh, qui les ouvre une fois Obsidian lancé).
# Utilisé par le lanceur (~/.local/share/applications/md.obsidian.Obsidian.desktop)
# et donc aussi par les liens obsidian://.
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
