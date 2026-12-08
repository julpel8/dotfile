#!/usr/bin/env bash
# Volume, mic and brightness, with on-screen feedback when SwayOSD is there,
# silent otherwise.
#
# Same approach as screenshot.sh with grimshot: the sway config calls ONE
# command, and this script absorbs the differences between machines.
# SwayOSD is not packaged the same way everywhere (Debian and Ubuntu have it,
# Fedora needs a COPR), and its daemon may well not run on a session updated
# without reboot. The fallback does exactly what the old bindings did:
# wpctl and brightnessctl.
#
# Usage:  osd.sh {volume-up|volume-down|volume-mute|mic-mute|light-up|light-down}

set -uo pipefail

STEP=5
# Volume ceiling, kept from the old sway config (wpctl -l 1.5). The two tools
# count differently: swayosd-client wants a whole percentage, wpctl a
# fraction of 1.0.
MAX_VOLUME_PCT=150
MAX_VOLUME_FRAC=1.5

action="${1:-}"

# `swayosd-client` fails if installed but its daemon is not running: so we
# test presence AND fall back to wpctl if the call fails.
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
        # SwayOSD stops at 5 % by default: 0 lets the panel turn off.
        osd --brightness lower --min-brightness 0 \
            || brightnessctl set "${STEP}%-"
        ;;
    *)
        echo "usage: ${0##*/} {volume-up|volume-down|volume-mute|mic-mute|light-up|light-down}" >&2
        exit 2
        ;;
esac
