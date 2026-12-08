#!/usr/bin/env bash
# Colour theme of the session: two Waybar modules and a shortcut.
#
# Two remembered themes, one light and one dark (see theme/palette.sh).
#
#   palette module (custom/theme), on the shown variant:
#     left click : NEXT theme of the variant, sorted list
#     right click: choose from the list; the desktop takes the theme of the
#                  selected row (preview), and Esc goes back to the start theme
#   light/dark switch (custom/variant), and Ctrl+Win+N:
#     click      : go from the light theme to the dark one, or back
#   theme choice (pick) goes through the "…" menu (menu.sh)
#
# Lists only show themes of the shown variant: light ones in light, dark
# ones in dark. Nothing depends on night mode, which only filters blue
# light (nightmode.sh). Applying goes through apply-theme.sh (sway, waybar,
# rofi, alacritty, dunst, GTK), then waybar rebuilds itself (SIGUSR2).
set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

schemes_dir="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/theme"
state_variant="$state_dir/variant"
state_slot="$state_dir/theme-$THEME_VARIANT"    # theme of the shown variant
apply_theme="${XDG_CONFIG_HOME:-$HOME/.config}/waybar/scripts/apply-theme.sh"
# Shown name (escaped as in rofi) -> scheme, one line per theme, written by
# pick and read back by preview.
pick_map="${XDG_RUNTIME_DIR:-/tmp}/theme-pick.tsv"
recolor_lock="${XDG_RUNTIME_DIR:-/tmp}/theme-recolor.lock"

ICON=$'\U000f03d8'      # palette
ICON_LIGHT=$'\uf185'    # sun: light theme shown
ICON_DARK=$'\uf186'     # moon: dark theme shown

# "Thème sombre" / "Dark theme": French puts the adjective after the noun.
if [[ "$THEME_VARIANT" == light ]]; then
    label="$(t clair light)"; title="$(t 'Thème clair' 'Light theme')"
else
    label="$(t sombre dark)"; title="$(t 'Thème sombre' 'Dark theme')"
fi

name_of() {
    sed -n "s/^scheme: *\"\(.*\)\"$/\1/p" "$schemes_dir/$1/$1.yaml" | head -1
}

# schemes: the schemes of the shown variant, sorted. One awk for all files
# (see rows). Same brightness computation as is_dark.
schemes() {
    local d s files=()
    for d in "$schemes_dir"/*/; do
        s="$(basename "$d")"; [[ -f "$d/$s.yaml" ]] && files+=( "$d/$s.yaml" )
    done
    (( ${#files[@]} )) || return 0
    awk -v want="$THEME_VARIANT" '
        function hex(s,   i, v) {
            s = tolower(s); v = 0
            for (i = 1; i <= length(s); i++)
                v = v * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1
            return v
        }
        /^base00:/ {
            h = $2; gsub(/"/, "", h)
            l = 299 * hex(substr(h, 1, 2)) + 587 * hex(substr(h, 3, 2)) \
                + 114 * hex(substr(h, 5, 2))
            if ((l < 128000) == (want == "dark")) {
                s = FILENAME; sub(/\.yaml$/, "", s); sub(/^.*\//, "", s); print s
            }
        }
    ' "${files[@]}" | sort
}

# rows <current-scheme> <yaml-file>...: the rows of the rofi list, in the
# order of the given files: a preview of the theme (solid blocks, one per
# main colour, on its background), then its readable name. Also writes
# $pick_map, so preview finds the scheme from the name.
#
# The apostrophe is escaped as &#39;: preview gets the row inside single
# quotes, a raw apostrophe would cut it.
#
# One awk for all files, not one sed per scheme: with nearly a hundred
# palettes, opening rofi took more than a second.
rows() {
    local cur="$1"; shift
    awk -v cur="$cur" -v map="$pick_map" '
        function esc(s) {
            gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s)
            gsub(/>/, "\\&gt;", s); gsub(/\047/, "\\&#39;", s); return s
        }
        FNR == 1 {
            n++
            slug = FILENAME
            sub(/\.yaml$/, "", slug); sub(/^.*\//, "", slug)
            id[n] = slug; name[n] = slug
        }
        /^base0[0-9A-Fa-f]:/ {
            k = $1; sub(/:$/, "", k)
            v = $2; gsub(/"/, "", v)
            c[n, k] = tolower(v)
        }
        /^scheme:/ {
            s = $0; sub(/^scheme: *"?/, "", s); sub(/"[^"]*$/, "", s)
            if (s != "") name[n] = s
        }
        END {
            split("base05 base08 base09 base0A base0B base0C base0D base0E", slots, " ")
            for (i = 1; i <= n; i++) {
                bg = ((i, "base00") in c) ? c[i, "base00"] : "000000"
                line = "<span background=\"#" bg "\"> "
                for (j = 1; j <= 8; j++) {
                    fg = ((i, slots[j]) in c) ? c[i, slots[j]] : bg
                    line = line "<span foreground=\"#" fg "\">██</span>"
                }
                line = line " </span>  " (id[i] == cur ? "● " : "  ") esc(name[i])
                print line
                print esc(name[i]) "\t" id[i] > map
            }
        }
    ' "$@"
}

# apply <scheme>: sets the theme of the shown variant SYNCHRONOUSLY (fast,
# one text file), then recolours. Since the state is written first, the
# next click always reads the current value, even at a fast pace.
apply() {
    mkdir -p "$state_dir"
    echo "$1" > "$state_slot"
    recolor "$state_slot" "$1" 0
}

# recolor <state-file> <value> <delay>: recolours after <delay> seconds, and
# only if the file still holds <value>. During preview, arrow held down,
# each selected row starts a recolor: only the last one goes through. The
# lock keeps two recolourings from crossing. Detached session: the SIGUSR2
# sent to waybar makes it kill whatever one of its clicks started.
recolor() {
    setsid sh -c '
        sleep "$3"
        exec 9>"$4"; flock 9
        [ "$(cat "$1" 2>/dev/null)" = "$2" ] || exit 0
        "$5"; pkill -USR2 -x waybar
    ' recolor "$1" "$2" "$3" "$recolor_lock" "$apply_theme" \
        >/dev/null 2>&1 < /dev/null &
    disown 2>/dev/null || true
}

# preview <rofi row>: called by rofi on each row change. The row comes raw,
# tags included: the name is what follows the last </span>, after the
# bullet of the current theme. Row already shown (the one at opening):
# nothing to do.
preview() {
    local name s
    name="${1##*</span>}"
    name="${name#"${name%%[! ]*}"}"
    name="${name#● }"
    s="$(awk -F'\t' -v n="$name" '$1 == n { print $2; exit }' "$pick_map")"
    [[ -n "$s" && "$s" != "$THEME_SCHEME" ]] || return 0
    mkdir -p "$state_dir"
    echo "$s" > "$state_slot"
    recolor "$state_slot" "$s" 0.2
}

cycle() {
    local lines=() idx=-1 i s next
    while IFS= read -r s; do lines+=( "$s" ); done < <(schemes)
    (( ${#lines[@]} )) || return 0
    for i in "${!lines[@]}"; do
        [[ "${lines[$i]}" == "$THEME_SCHEME" ]] && { idx="$i"; break; }
    done
    if (( idx >= 0 )); then
        next="${lines[(idx + 1) % ${#lines[@]}]}"   # wrap at end of list
    else
        next="${lines[0]}"                           # unknown default -> first
    fi
    apply "$next"
}

# Rofi renders each row as Pango markup (-markup-rows) and returns the INDEX
# of the chosen row (-format i), not its text: the text holds tags, and
# matching it to find the scheme would be fragile.
#
# Preview: rofi runs preview on each row change (-on-selection-changed),
# at opening too. No -hover-select: hovering a row with the mouse does not
# change the theme, only arrows do. So the list opens on the current
# theme, otherwise the desktop would jump to the first theme. Esc or click
# elsewhere: back to the start theme, or to the default if none was set.
#
# pick runs in its own session (see the case): each preview reloads waybar,
# which would otherwise kill rofi with the rest of its click group.
pick() {
    local cur idx s i sel=0 list=() files=()
    cur="$(cat "$state_slot" 2>/dev/null)"
    while IFS= read -r s; do
        list+=( "$s" ); files+=( "$schemes_dir/$s/$s.yaml" )
    done < <(schemes)
    (( ${#list[@]} )) || return 0
    for i in "${!list[@]}"; do
        [[ "${list[$i]}" == "$THEME_SCHEME" ]] && { sel="$i"; break; }
    done
    if ! idx="$(rows "$THEME_SCHEME" "${files[@]}" | \
        rofi -dmenu -markup-rows -format i -no-custom -p "$title" \
            -selected-row "$sel" \
            -on-selection-changed "'$0' preview '{entry}'")" \
        || ! [[ "$idx" =~ ^[0-9]+$ ]]; then
        if [[ -n "$cur" ]]; then
            apply "$cur"
        else
            rm -f "$state_slot"
            recolor "$state_slot" "" 0
        fi
        exit 0
    fi
    apply "${list[$idx]}"
}

# Wallpaper per theme: a link $wall_dir/<scheme> to an image in $wall_src.
# No link: apply-theme.sh sets the shared wallpaper
# (~/.config/theme/wallpaper).
#
# wallpaper: rofi list of images, same idea as pick. The row chosen with
# arrows shows at once (swaymsg, without recolouring the rest). Enter keeps
# the image for the shown theme, "Shared wallpaper" removes the link, Esc
# puts back the previous wallpaper.
wall_dir="$state_dir/wallpapers"
wall_src=/usr/share/backgrounds
wall_default="$(t 'Fond commun' 'Shared wallpaper')"

wall_show() {
    local f="$1"
    [[ -e "$f" ]] || f="${XDG_CONFIG_HOME:-$HOME/.config}/theme/wallpaper"
    swaymsg "output * bg '$f' fill #$(slot "$THEME_SCHEME" base00)" >/dev/null 2>&1
}

wall_preview() {
    [[ "$1" == "$wall_default" ]] && wall_show "" || wall_show "$wall_src/$1"
}

wallpaper() {
    local cur="" list=() f i sel=0 choice
    [[ -L "$wall_dir/$THEME_SCHEME" ]] && cur="$(basename "$(readlink "$wall_dir/$THEME_SCHEME")")"
    list=( "$wall_default" )
    for f in "$wall_src"/*.{jpg,jpeg,png,webp}; do
        [[ -f "$f" ]] && list+=( "$(basename "$f")" )
    done
    for i in "${!list[@]}"; do
        [[ "${list[$i]}" == "$cur" ]] && { sel="$i"; break; }
    done
    if ! choice="$(printf '%s\n' "${list[@]}" | \
        rofi -dmenu -no-custom -i -p "$(t Fond Wallpaper) $(name_of "$THEME_SCHEME")" \
            -selected-row "$sel" \
            -on-selection-changed "'$0' wallpaper-preview '{entry}'")"; then
        wall_show "$wall_dir/$THEME_SCHEME"
        exit 0
    fi
    mkdir -p "$wall_dir"
    if [[ "$choice" == "$wall_default" ]]; then
        rm -f "$wall_dir/$THEME_SCHEME"
    else
        ln -sfn "$wall_src/$choice" "$wall_dir/$THEME_SCHEME"
    fi
    wall_show "$wall_dir/$THEME_SCHEME"
}

# toggle: switch to the other variant, with the theme remembered for it.
toggle() {
    local v=light
    [[ "$THEME_VARIANT" == light ]] && v=dark
    mkdir -p "$state_dir"
    echo "$v" > "$state_variant"
    recolor "$state_variant" "$v" 0
}

case "${1:-status}" in
    status)
        printf '{"text":"%s","tooltip":"%s%s %s\\n%s"}\n' \
            "$ICON" "$title" "$(t " :" ":")" "$(name_of "$THEME_SCHEME")" "$(t "Clic gauche : thème $label suivant\\nClic droit : choisir le thème $label (aperçu en direct)" "Left click: next $label theme\\nRight click: choose the $label theme (live preview)")"
        ;;
    variant-status)
        if [[ "$THEME_VARIANT" == light ]]; then
            icon="$ICON_LIGHT"; other="$(t 'thème sombre' 'dark theme')"; other_name="$(name_of "$DARK_SCHEME")"
        else
            icon="$ICON_DARK"; other="$(t 'thème clair' 'light theme')"; other_name="$(name_of "$LIGHT_SCHEME")"
        fi
        printf '{"text":"%s","class":"%s","tooltip":"%s%s %s\\n%s %s (%s)"}\n' \
            "$icon" "$THEME_VARIANT" "$title" "$(t " :" ":")" "$(name_of "$THEME_SCHEME")" "$(t 'Clic ou Ctrl+Win+N : passer au' 'Click or Ctrl+Win+N: switch to the')" "$other" "$other_name"
        ;;
    cycle)   cycle ;;
    toggle)  toggle ;;
    pick)    setsid -f "$0" pick-detached >/dev/null 2>&1 < /dev/null ;;
    pick-detached) pick ;;
    preview) preview "$2" ;;
    wallpaper) setsid -f "$0" wallpaper-detached >/dev/null 2>&1 < /dev/null ;;
    wallpaper-detached) wallpaper ;;
    wallpaper-preview) wall_preview "$2" ;;
    *)       # direct use: theme.sh <scheme>
        [[ -f "$schemes_dir/$1/$1.yaml" ]] && apply "$1" ;;
esac
