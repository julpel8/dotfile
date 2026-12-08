#!/usr/bin/env bash
# Locks with the palette of the chosen theme, read from the flavours base16
# schemes (see theme/palette.sh).
set -uo pipefail

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

FLAVOURS="$(command -v flavours 2>/dev/null || echo "$HOME/.cargo/bin/flavours")"
schemes="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes"
templates="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/templates/julpel/templates"

conf="${XDG_CONFIG_HOME:-$HOME/.config}/swaylock"
base="$conf/config"
runtime="${XDG_RUNTIME_DIR:-/tmp}/swaylock-theme.conf"

S="$THEME_SCHEME"

# The base config holds the palette baked by `flavours apply`. For the
# active palette we regenerate the whole file (flavours build); if the
# binary is missing, fall back to the base file as is.
if [[ -x "$FLAVOURS" ]]; then
    "$FLAVOURS" build "$schemes/$S/$S.yaml" "$templates/swaylock-config.mustache" > "$runtime" || \
        cp "$base" "$runtime"
else
    cp "$base" "$runtime"
fi

# The "Password:" prompt is painted into the background image, since
# swaylock has no option for text at rest. If that fails (no PIL, unnamed
# output...), lock anyway: the plain background of the config takes over.
mapfile -t image < <("$conf/prompt.py" "$(slot "$S" base00)" "$(slot "$S" base05)" 2>/dev/null)

exec swaylock -f -C "$runtime" ${image[0]:+"${image[@]}"} --scaling=center
