#!/usr/bin/env bash
# Presse-papier : menu rofi sur l'historique cliphist, avec une entrée en tête
# de liste pour tout vider. Sorti de sway config en script séparé : le faire
# en ligne demandait d'imbriquer guillemets simples et doubles sur plusieurs
# niveaux de sh -c, illisible pour ce seul ajout.
set -uo pipefail

WIPE="🗑 Vider l'historique"

selection=$(
    { printf '%s\n' "$WIPE"; cliphist list; } | rofi -dmenu -p "Presse-papier"
)

[ -z "$selection" ] && exit 0

if [ "$selection" = "$WIPE" ]; then
    cliphist wipe
    notify-send -a "Presse-papier" "Presse-papier" "Historique vidé" 2>/dev/null
else
    printf '%s' "$selection" | cliphist decode | wl-copy
fi
