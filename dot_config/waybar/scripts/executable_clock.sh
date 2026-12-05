#!/usr/bin/env bash
# Horloge Waybar : verte le jour, jaune quand wlsunset est actif.

set -uo pipefail

if locale -a 2>/dev/null | grep -Fxq 'fr_FR.utf8'; then
    export LC_TIME=fr_FR.utf8
fi

if pgrep -x wlsunset >/dev/null 2>&1; then
    class=night
else
    class=day
fi

printf '{"text":"\uf017  %s","class":"%s","tooltip":"%s"}\n' \
    "$(date '+%a %d %b  %H:%M:%S')" "$class" "$(date '+%A %d %B %Y — %H:%M:%S')"
