#!/usr/bin/env bash
# Blocage de la veille, pour le menu « … » (menu.sh).
#
# Remplace le module intégré `idle_inhibitor` de Waybar, qu'on ne peut pas
# piloter depuis un script. Bloquer = arrêter swayidle ; rétablir = le relancer
# avec EXACTEMENT ses arguments d'origine, relus dans /proc au moment de l'arrêt.
# Ainsi la ligne `exec swayidle …` de sway/config reste la seule à connaître les
# délais (verrou à 5 min, écran éteint à 10 min).
#
#   toggle : bloque ou rétablit la veille
#   status : affiche « blocked » ou « normal »

set -uo pipefail

SAVED="${XDG_RUNTIME_DIR:-/tmp}/swayidle.cmdline"

pid() { pgrep -u "$USER" -x swayidle | head -1; }

case "${1:-status}" in
    toggle)
        p=$(pid)
        if [ -n "$p" ]; then
            # Arguments séparés par des octets nuls : ils contiennent des espaces.
            cp "/proc/$p/cmdline" "$SAVED" && kill "$p"
            notify-send -a Veille "Veille bloquée" "L'écran reste allumé et ne se verrouille plus" 2>/dev/null
        elif [ -s "$SAVED" ]; then
            mapfile -d '' -t args < "$SAVED"
            # setsid : sinon swayidle meurt avec le gestionnaire de clic de Waybar.
            setsid "${args[@]}" >/dev/null 2>&1 &
            notify-send -a Veille "Veille rétablie" "Verrouillage automatique de nouveau actif" 2>/dev/null
        else
            notify-send -a Veille -u critical "Veille" \
                "swayidle ne tourne pas et ses arguments sont inconnus : recharger sway" 2>/dev/null
        fi
        ;;
    status)
        if [ -z "$(pid)" ] && [ -s "$SAVED" ]; then echo blocked; else echo normal; fi
        ;;
esac
