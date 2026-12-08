#!/usr/bin/env bash
# Spreads the palette of the chosen theme over the whole session: sway
# borders and background, waybar style sheet, terminal, rofi, dunst, GTK.
# Palettes are base16 schemes (flavours): see theme/palette.sh.
# Called by theme.sh on each theme change, and by start.sh before the bar
# starts. The bar is NOT reloaded here: see theme.sh.
set -uo pipefail

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

# `flavours build <scheme> <template>`: builds a complete file for a given
# scheme. Fallback if the binary is not in PATH: known cargo path, then
# nothing (sections that need it use their own fallback).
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
    # Background: the image chosen for this theme (theme.sh wallpaper), else
    # ~/.config/theme/wallpaper, else the background colour of the theme
    # (same rule as in the sway config).
    local wp="${XDG_STATE_HOME:-$HOME/.local/state}/theme/wallpapers/$S"
    [[ -e "$wp" ]] || wp="$HOME/.config/theme/wallpaper"
    swaymsg "output * bg '$wp' fill #$t0" >/dev/null 2>&1
}

# Two keys, not one: `color-scheme` is the modern preference, but only
# libadwaita reads it, so GTK4 only. The GTK3 apps of the stack
# (pavucontrol, blueman-manager, nm-connection-editor) ignore it entirely
# and follow `gtk-theme`. Setting only the first one left three LIGHT
# windows in the middle of a dark desktop.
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
    # The temp file is created IN the target folder: `mv` is only atomic
    # within one file system, and $XDG_RUNTIME_DIR is a tmpfs apart from
    # $HOME.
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
    # ATOMIC replace: `cp` truncates then rewrites, and the bar reads the
    # palette right after (SIGUSR2, see theme.sh). With `cp` it may hit a
    # half-written file, without its @define-color, and lose all its style.
    # `mv` within one file system swaps the inode at once: the bar sees the
    # old palette or the new one, never a stump.
    if cmp -s "$tmp" "$active"; then
        rm -f "$tmp"
    else
        mv -f "$tmp" "$active"
    fi
}

set_sway_theme
set_waybar_theme

# Mapping of base16 slots to roles: see the comment of the scheme file
# (dot_config/flavours/schemes/). Terminal "black" is the only role without
# a fixed slot: the text colour on a light background, a mid grey on a dark
# one. base16 has 16 slots for more than 16 roles.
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

# Dunst: the base file holds the palette baked by `flavours apply`. For the
# active palette, we rebuild the whole file from the template (flavours
# build); if the binary is missing, we keep the baked palette.
dunst_runtime="$runtime/dunstrc-theme"
if [[ -x "$FLAVOURS" ]]; then
    "$FLAVOURS" build "$schemes/$S/$S.yaml" "$templates/dunstrc.mustache" > "$dunst_runtime" || \
        cp "$config/dunst/dunstrc" "$dunst_runtime"
else
    cp "$config/dunst/dunstrc" "$dunst_runtime"
fi
command -v dunstctl >/dev/null 2>&1 && \
    dunstctl reload "$dunst_runtime" >/dev/null 2>&1 || true
