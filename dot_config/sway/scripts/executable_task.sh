#!/usr/bin/env bash
# New TaskNotes task: title asked by rofi, note written straight into the
# vault (~/notes, synced by Syncthing). Obsidian/TaskNotes then pushes it
# to the CalDAV server and sets caldav_uid.
set -uo pipefail

case ${LANG:-} in
    fr*) PROMPT="Tâche"; CREATED="Tâche créée" ;;
    *)   PROMPT="Task";  CREATED="Task created" ;;
esac

DIR="$HOME/notes/TaskNotes/Tasks"

title=$(rofi -dmenu -p "$PROMPT" -lines 0 </dev/null)
title=$(printf '%s' "$title" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
[ -z "$title" ] && exit 0

# File name: title without forbidden characters; suffix if already taken.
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

notify-send "$CREATED" "$title"
