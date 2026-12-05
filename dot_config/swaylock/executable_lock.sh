#!/usr/bin/env bash
# Verrouille avec la palette du thème choisi, lue depuis les schemes base16
# de flavours (voir theme/palette.sh).
set -uo pipefail

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

FLAVOURS="$(command -v flavours 2>/dev/null || echo "$HOME/.cargo/bin/flavours")"
schemes="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes"
templates="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/templates/julpel/templates"

conf="${XDG_CONFIG_HOME:-$HOME/.config}/swaylock"
base="$conf/config"
runtime="${XDG_RUNTIME_DIR:-/tmp}/swaylock-theme.conf"

S="$THEME_SCHEME"

# La config de base porte la palette « cuite » par `flavours apply`. Pour la
# palette active on régénère le fichier complet (flavours build) ; repli si le
# binaire manque : le fichier de base tel quel.
if [[ -x "$FLAVOURS" ]]; then
    "$FLAVOURS" build "$schemes/$S/$S.yaml" "$templates/swaylock-config.mustache" > "$runtime" || \
        cp "$base" "$runtime"
else
    cp "$base" "$runtime"
fi

# L'invite « Mot de passe : » est peinte dans le fond d'écran, faute d'option
# swaylock pour un texte au repos. En cas d'échec (PIL absent, sortie sans
# nom...), on verrouille quand même : le fond uni du config prend le relais.
mapfile -t image < <("$conf/prompt.py" "$(slot "$S" base00)" "$(slot "$S" base05)" 2>/dev/null)

exec swaylock -f -C "$runtime" ${image[0]:+"${image[@]}"} --scaling=center
