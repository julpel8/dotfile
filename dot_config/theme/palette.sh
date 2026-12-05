# palette.sh — lecture de la palette du thème actif depuis les fichiers de
# scheme flavours. Soursé par apply-theme.sh, theme.sh et swaylock/lock.sh.
#
# Un scheme est un YAML dans ~/.config/flavours/schemes/<nom>/<nom>.yaml,
# format base16-colorschemes. Les fichiers STATIQUES (sway, dunst, swaylock)
# sont régénérés par `flavors apply <scheme>` depuis les templates julpel ;
# les scripts lisent eux les YAML, donc waybar/scripts/theme.sh recolore
# toute la session à chaud.
#
# Deux thèmes mémorisés, un clair et un sombre, et la variante affichée.
# Trois fichiers de ~/.local/state/theme/ (emplacement qui survit à la
# déconnexion) : theme-light et theme-dark (un nom de scheme chacun), variant
# (light ou dark). Rien ne dépend du mode nuit (waybar/scripts/nightmode.sh),
# qui ne fait que filtrer la lumière bleue.
set -uo pipefail

_state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/theme"
[[ -z "${THEME_VARIANT:-}" && -s "$_state_dir/variant" ]] && THEME_VARIANT="$(head -1 "$_state_dir/variant")"
[[ -z "${LIGHT_SCHEME:-}" && -s "$_state_dir/theme-light" ]] && LIGHT_SCHEME="$(head -1 "$_state_dir/theme-light")"
[[ -z "${DARK_SCHEME:-}" && -s "$_state_dir/theme-dark" ]] && DARK_SCHEME="$(head -1 "$_state_dir/theme-dark")"
[[ "${THEME_VARIANT:-}" == light ]] || THEME_VARIANT=dark
LIGHT_SCHEME="${LIGHT_SCHEME:-gruvbox-light-soft}"
DARK_SCHEME="${DARK_SCHEME:-gruvbox-dark-soft}"
if [[ "$THEME_VARIANT" == light ]]; then
    THEME_SCHEME="$LIGHT_SCHEME"
else
    THEME_SCHEME="$DARK_SCHEME"
fi

# slot <scheme> <base0X> — sort l'hex SANS # ni casse (minuscules, comme les
# fichiers générés par flavours) de l'emplacement base0X.
slot() {
    sed -n "s/^$2: \"\([0-9A-Fa-f]\{6\}\)\".*/\1/p" \
        "${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes/$1/$1.yaml" | head -1 | tr 'A-F' 'a-f'
}

# is_dark <scheme> — vrai si le fond (base00) est sombre. Les schemes ne
# disent pas s'ils sont clairs ou sombres : on juge à la luminosité perçue du
# fond (poids 299/587/114 du rouge, du vert et du bleu). Même calcul que
# schemes_of dans theme.sh.
is_dark() {
    local h
    h="$(slot "$1" base00)"
    [[ -n "$h" ]] || return 1
    (( 299 * 16#${h:0:2} + 587 * 16#${h:2:2} + 114 * 16#${h:4:2} < 128000 ))
}
