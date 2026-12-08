#!/usr/bin/env bash
# Waybar clock: green by day, yellow while wlsunset runs. Day and month
# names follow the session locale.

set -uo pipefail

if pgrep -x wlsunset >/dev/null 2>&1; then
    class=night
else
    class=day
fi

printf '{"text":"\uf017  %s","class":"%s","tooltip":"%s"}\n' \
    "$(date '+%a %d %b  %H:%M:%S')" "$class" "$(date '+%A %d %B %Y, %H:%M:%S')"
