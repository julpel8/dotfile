#!/usr/bin/env bash
# Propage la palette du thème choisi à toute la session : bordures et fond de
# sway, feuille de style de waybar, terminal, rofi, dunst, GTK.
# Les palettes sont des schemes base16 (flavours) : voir theme/palette.sh.
# Appelé par theme.sh à chaque changement de thème, et par start.sh avant le
# lancement de la barre. La barre n'est PAS rechargée ici : voir theme.sh.
set -uo pipefail

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

# `flavours build <scheme> <template>` : génère un fichier complet pour un
# scheme donné. Repli si le binaire n'est pas dans le PATH : chemin cargo
# connu, puis rien (les sections qui en dépendent tombent sur leur repli).
FLAVOURS="$(command -v flavours 2>/dev/null || echo "$HOME/.cargo/bin/flavours")"
schemes="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes"
templates="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/templates/julpel/templates"

config="${XDG_CONFIG_HOME:-$HOME/.config}"
runtime="${XDG_RUNTIME_DIR:-/tmp}"
S="$THEME_SCHEME"

set_sway_theme() {
    command -v swaymsg >/dev/null 2>&1 || return 0
    local a f s0 o0 t0
    a=$(slot "$S" base0D); f=$(slot "$S" base05); s0=$(slot "$S" base02)
    o0=$(slot "$S" base04); t0=$(slot "$S" base00)
    swaymsg "client.focused #$a #$a #$t0 #$a #$a" >/dev/null 2>&1
    swaymsg "client.focused_inactive #$s0 #$s0 #$f #$s0 #$s0" >/dev/null 2>&1
    swaymsg "client.unfocused #$s0 #$t0 #$o0 #$s0 #$s0" >/dev/null 2>&1
    # Fond : l'image choisie pour ce thème (theme.sh wallpaper), sinon
    # ~/.config/theme/wallpaper, sinon la couleur de fond du thème (même règle
    # que dans la config sway).
    local wp="${XDG_STATE_HOME:-$HOME/.local/state}/theme/wallpapers/$S"
    [[ -e "$wp" ]] || wp="$HOME/.config/theme/wallpaper"
    swaymsg "output * bg '$wp' fill #$t0" >/dev/null 2>&1
}

# Deux clés, et non une seule : `color-scheme` est la préférence moderne, mais
# elle n'est lue que par libadwaita, donc par GTK4. Les applications GTK3 de la
# pile — pavucontrol, blueman-manager, nm-connection-editor — l'ignorent
# totalement et suivent `gtk-theme`. Ne poser que la première laissait donc
# trois fenêtres CLAIRES au milieu d'un bureau sombre.
set_os_color_scheme() {
    local scheme="$1" theme="$2" current
    command -v gsettings >/dev/null 2>&1 || return 0

    current="$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)"
    [[ "$current" == "'$scheme'" ]] || \
        gsettings set org.gnome.desktop.interface color-scheme "$scheme"

    current="$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null)"
    [[ "$current" == "'$theme'" ]] || \
        gsettings set org.gnome.desktop.interface gtk-theme "$theme"
}

set_waybar_theme() {
    local active="$config/waybar/accent-runtime.css" tmp
    # Le temporaire est créé DANS le répertoire de destination : `mv` n'est
    # atomique que sur un même système de fichiers, et $XDG_RUNTIME_DIR est un
    # tmpfs distinct de $HOME.
    tmp="$(mktemp "$config/waybar/.accent-runtime.XXXXXX")" || return 0
    chmod 644 "$tmp"
    local base mantle s0 s1 o0 text blue lavender green yellow peach red mauve barbg
    base=$(slot "$S" base00); mantle=$(slot "$S" base01); s0=$(slot "$S" base02)
    s1=$(slot "$S" base03); o0=$(slot "$S" base04); text=$(slot "$S" base05)
    blue=$(slot "$S" base0D); lavender=$(slot "$S" base0C); green=$(slot "$S" base0B)
    yellow=$(slot "$S" base0A); peach=$(slot "$S" base09); red=$(slot "$S" base08)
    mauve=$(slot "$S" base0E); barbg=$(slot "$S" base01)
    printf '%s\n' \
        "@define-color base #$base;" "@define-color mantle #$mantle;" \
        "@define-color surface0 #$s0;" "@define-color surface1 #$s1;" \
        "@define-color overlay0 #$o0;" "@define-color text #$text;" \
        "@define-color blue #$blue;" "@define-color lavender #$lavender;" \
        "@define-color green #$green;" "@define-color yellow #$yellow;" \
        "@define-color peach #$peach;" "@define-color red #$red;" \
        "@define-color mauve #$mauve;" "@define-color barbg #$barbg;" > "$tmp"
    # Remplacement ATOMIQUE : `cp` tronque puis réécrit, et la barre relit la
    # palette juste après (SIGUSR2, voir theme.sh). Sur un `cp` elle peut
    # tomber sur un fichier à mi-chemin, privé de ses @define-color, et perdre
    # tout son style. `mv` sur un même système de fichiers échange l'inode d'un
    # coup : la barre voit l'ancienne palette ou la nouvelle, jamais un moignon.
    if cmp -s "$tmp" "$active"; then
        rm -f "$tmp"
    else
        mv -f "$tmp" "$active"
    fi
}

set_sway_theme
set_waybar_theme

# Attribution des emplacements base16 aux rôles : voir le commentaire du
# fichier de scheme (dot_config/flavours/schemes/). « black » du terminal est
# le seul rôle sans emplacement fixe : le texte sur fond clair, un gris moyen
# sur fond sombre — base16 offre 16 emplacements pour plus de 16 rôles.
bg=$(slot "$S" base00)   fg=$(slot "$S" base05)   dim=$(slot "$S" base04)
surface=$(slot "$S" base03)  white=$(slot "$S" base06)  brwhite=$(slot "$S" base07)
red=$(slot "$S" base08)   green=$(slot "$S" base0B)  yellow=$(slot "$S" base0A)
blue=$(slot "$S" base0D)  magenta=$(slot "$S" base0E) cyan=$(slot "$S" base0C)
grey=$(slot "$S" base0F)
if is_dark "$S"; then
    black=$(slot "$S" base02)
    set_os_color_scheme "prefer-dark" "Adwaita-dark"
else
    black="$fg"
    set_os_color_scheme "default" "Adwaita"
fi
mantle=$(slot "$S" base01)  surface0=$(slot "$S" base02)  surface1=$(slot "$S" base03)
overlay=$(slot "$S" base04) subtext=$(slot "$S" base04)   accent=$(slot "$S" base0D)

printf '%s\n' \
    '[colors.primary]' "background=\"#$bg\"" "foreground=\"#$fg\"" \
    "dim_foreground=\"#$dim\"" "bright_foreground=\"#$fg\"" \
    '[colors.cursor]' "text=\"#$bg\"" "cursor=\"#$fg\"" \
    '[colors.selection]' "text=\"#$fg\"" "background=\"#$surface\"" \
    '[colors.normal]' "black=\"#$black\"" "red=\"#$red\"" "green=\"#$green\"" \
    "yellow=\"#$yellow\"" "blue=\"#$blue\"" "magenta=\"#$magenta\"" "cyan=\"#$cyan\"" "white=\"#$white\"" \
    '[colors.bright]' "black=\"#$grey\"" "red=\"#$red\"" "green=\"#$green\"" \
    "yellow=\"#$yellow\"" "blue=\"#$blue\"" "magenta=\"#$magenta\"" "cyan=\"#$cyan\"" "white=\"#$brwhite\"" \
    > "$config/alacritty/theme-runtime.toml"

printf '%s\n' '* {' "base: #$bg;" "mantle: #$mantle;" \
    "surface0: #$surface0;" "surface1: #$surface1;" "overlay0: #$overlay;" \
    "text: #$fg;" "subtext0: #$subtext;" "blue: #$accent;" \
    "lavender: #$cyan;" "red: #$red;" '}' > "$config/rofi/palette-runtime.rasi"

# Dunst : le fichier de base porte la palette « cuite » par `flavours apply`.
# Pour la palette active, on régénère le fichier complet depuis la template
# (flavours build) ; si le binaire manque, on garde la palette cuite.
dunst_runtime="$runtime/dunstrc-theme"
if [[ -x "$FLAVOURS" ]]; then
    "$FLAVOURS" build "$schemes/$S/$S.yaml" "$templates/dunstrc.mustache" > "$dunst_runtime" || \
        cp "$config/dunst/dunstrc" "$dunst_runtime"
else
    cp "$config/dunst/dunstrc" "$dunst_runtime"
fi
command -v dunstctl >/dev/null 2>&1 && \
    dunstctl reload "$dunst_runtime" >/dev/null 2>&1 || true
