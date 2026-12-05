#!/usr/bin/env bash
# Initialise la palette avant que Waybar ne lise sa feuille de style, et
# relance le filtre de lumiere bleue s il etait actif.

set -uo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
"$WAYBAR_DIR/scripts/apply-theme.sh"
"$WAYBAR_DIR/scripts/nightmode.sh" sync
exec waybar
