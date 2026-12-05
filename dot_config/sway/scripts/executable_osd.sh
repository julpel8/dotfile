#!/usr/bin/env bash
# Volume, micro et luminosité — avec retour visuel à l'écran quand SwayOSD est
# là, en silence sinon.
#
# Même parti pris que screenshot.sh vis-à-vis de grimshot : la config sway
# appelle UNE commande, et c'est ce script qui absorbe la différence entre
# machines. SwayOSD n'est pas empaqueté partout de la même façon (Debian et
# Ubuntu l'ont, Fedora passe par un COPR), et son démon peut très bien ne pas
# tourner sur une session mise à jour sans redémarrage. Le repli refait
# exactement ce que faisaient les bindings d'avant : wpctl et brightnessctl.
#
# Usage :  osd.sh {volume-up|volume-down|volume-mute|mic-mute|light-up|light-down}

set -uo pipefail

STEP=5
# Plafond du volume, repris de la config sway d'avant (wpctl -l 1.5). Les deux
# outils ne comptent pas pareil : swayosd-client attend un pourcentage entier,
# wpctl une fraction de 1.0.
MAX_VOLUME_PCT=150
MAX_VOLUME_FRAC=1.5

action="${1:-}"

# `swayosd-client` échoue s'il est installé mais que son démon ne tourne pas :
# on teste donc la présence ET on retombe sur wpctl si l'appel échoue.
has_osd() { command -v swayosd-client >/dev/null 2>&1; }

osd() { has_osd && swayosd-client "$@" >/dev/null 2>&1; }

case "$action" in
    volume-up)
        osd --max-volume "$MAX_VOLUME_PCT" --output-volume raise \
            || wpctl set-volume -l "$MAX_VOLUME_FRAC" @DEFAULT_AUDIO_SINK@ "${STEP}%+"
        ;;
    volume-down)
        osd --output-volume lower \
            || wpctl set-volume @DEFAULT_AUDIO_SINK@ "${STEP}%-"
        ;;
    volume-mute)
        osd --output-volume mute-toggle \
            || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        ;;
    mic-mute)
        osd --input-volume mute-toggle \
            || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        ;;
    light-up)
        osd --brightness raise \
            || brightnessctl set "${STEP}%+"
        ;;
    light-down)
        # SwayOSD s'arrête à 5 % par défaut : 0 laisse éteindre la dalle.
        osd --brightness lower --min-brightness 0 \
            || brightnessctl set "${STEP}%-"
        ;;
    *)
        echo "usage: ${0##*/} {volume-up|volume-down|volume-mute|mic-mute|light-up|light-down}" >&2
        exit 2
        ;;
esac
