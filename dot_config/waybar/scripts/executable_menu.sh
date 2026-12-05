#!/usr/bin/env bash
# Module Waybar « … » : réglages rangés dans un menu rofi au lieu d'une icône
# chacun dans la barre. Choix du thème et de son fond, veille, alimentation et batterie (portable).
# Le switch jour/nuit et la protection des yeux ont leur propre bouton.
#
#   clic   : ouvre le menu
#   status : « … », plus un œil orange quand la veille est bloquée (état qu'on
#            veut remarquer et défaire, comme l'ancien module idle_inhibitor)
#
# Chaque ligne appelle le script du réglage, qui garde sa propre logique.
# Un simple clic valide une ligne (-me-accept-entry) : par défaut rofi ne fait
# que la surligner, et le double clic tombait parfois sur la ligne voisine.

set -uo pipefail

DIR="$(dirname "$0")"

# Icônes en échappement Unicode (cf. tailscale.sh). Vérifier : fc-match ":charset=f141" family
ICON_MENU=$''   # points de suspension
ICON_EYE=$''    # œil : veille bloquée

# summary <script> [commande] [n] : ligne n (0 par défaut) de l'info-bulle
# d'un module, la première disant son état en clair.
summary() {
    "$DIR/$1" "${2:-status}" 2>/dev/null | python3 -c '
import json,sys
try: print(json.load(sys.stdin).get("tooltip","").split("\n")[int(sys.argv[1])])
except Exception: print("")' "${3:-0}"
}

laptop() { "$DIR/powerprofile.sh" status 2>/dev/null | grep -qv '"absent"'; }

case "${1:-status}" in
    open)
        theme=$(summary theme.sh)                    # « Thème sombre : Brogrammer »

        rows=("${theme:-Thème}…" "Fond d'écran du thème…")
        if [ "$("$DIR/idle.sh" status)" = blocked ]; then
            rows+=("Rétablir la veille (bloquée)")
        else
            rows+=("Bloquer la veille")
        fi
        laptop && rows+=("$(summary powerprofile.sh)…")
        [ -e /sys/class/power_supply/BAT0/charge_types ] && rows+=("$(summary charge.sh)…")

        choice=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "Réglages") || exit 0
        case "$choice" in
            Thème*)                      "$DIR/theme.sh" pick ;;
            Fond*)                       "$DIR/theme.sh" wallpaper ;;
            *"la veille"*)               "$DIR/idle.sh" toggle ;;
            Alimentation*)  "$DIR/powerprofile.sh" pick ;;
            Batterie*)      "$DIR/charge.sh" pick ;;
        esac
        pkill -RTMIN+16 waybar 2>/dev/null
        ;;

    status)
        tip="Réglages : thème, veille"
        laptop && tip+=", alimentation"
        if [ "$("$DIR/idle.sh" status)" = blocked ]; then
            printf '{"text":"%s %s","class":"inhibit","tooltip":"Veille bloquée — l écran reste allumé\\n%s"}\n' \
                "$ICON_EYE" "$ICON_MENU" "$tip"
        else
            printf '{"text":"%s","class":"normal","tooltip":"%s"}\n' "$ICON_MENU" "$tip"
        fi
        ;;
esac
