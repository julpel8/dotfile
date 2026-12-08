#!/usr/bin/env bash
# Sets up the palette before Waybar reads its style sheet, and restarts the
# blue light filter if it was on.

set -uo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
"$WAYBAR_DIR/scripts/apply-theme.sh"
"$WAYBAR_DIR/scripts/nightmode.sh" sync
exec waybar
