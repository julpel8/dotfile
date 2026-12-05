#!/usr/bin/env bash
# Nouvelle tâche TaskNotes : titre demandé par rofi, note écrite directement
# dans le vault (~/notes, synchronisé par Syncthing). Obsidian/TaskNotes la
# pousse ensuite dans Baïkal et pose caldav_uid.
set -uo pipefail

DIR="$HOME/notes/TaskNotes/Tasks"

title=$(rofi -dmenu -p "Tâche" -lines 0 </dev/null)
title=$(printf '%s' "$title" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
[ -z "$title" ] && exit 0

# Nom de fichier : titre sans caractères interdits ; suffixe si déjà pris.
name=$(printf '%s' "$title" | tr -d '/\\:*?"<>|#^[]')
file="$DIR/$name.md"
n=2
while [ -e "$file" ]; do file="$DIR/$name $n.md"; n=$((n + 1)); done

now=$(date +%Y-%m-%dT%H:%M:%S.000%:z)
yaml_title=$(printf '%s' "$title" | sed 's/\\/\\\\/g; s/"/\\"/g')

cat > "$file" <<NOTE
---
title: "$yaml_title"
status: open
priority: normal
scheduled: $(date +%F)
dateCreated: $now
dateModified: $now
tags:
  - task
---
NOTE

notify-send "Tâche créée" "$title"
