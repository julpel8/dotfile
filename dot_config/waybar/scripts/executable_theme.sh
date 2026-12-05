#!/usr/bin/env bash
# Thème de couleurs de la session : deux modules Waybar et un raccourci.
#
# Deux thèmes mémorisés, un clair et un sombre (voir theme/palette.sh).
#
#   module palette (custom/theme), sur la variante affichée :
#     clic gauche : thème SUIVANT de la variante, liste triée
#     clic droit  : choisir dans la liste ; le bureau prend le thème de la
#                   ligne survolée (aperçu), et Échap revient au thème de départ
#   switch jour/nuit (custom/variant), et Maj+Alt+T :
#     clic        : passer du thème clair au sombre, ou l'inverse
#   le choix des thèmes (pick) passe par le menu « … » (menu.sh)
#
# Les listes ne montrent que les thèmes de la variante affichée : clairs en
# clair, sombres en sombre. Rien ne dépend du mode nuit, qui ne fait que
# filtrer la lumière bleue (nightmode.sh). L'application passe par
# apply-theme.sh (sway, waybar, rofi, alacritty, dunst, GTK), puis waybar se
# rebâtit (SIGUSR2).
set -uo pipefail

source "${XDG_CONFIG_HOME:-$HOME/.config}/theme/palette.sh"

schemes_dir="${XDG_CONFIG_HOME:-$HOME/.config}/flavours/schemes"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/theme"
state_variant="$state_dir/variant"
state_slot="$state_dir/theme-$THEME_VARIANT"    # thème de la variante affichée
apply_theme="${XDG_CONFIG_HOME:-$HOME/.config}/waybar/scripts/apply-theme.sh"
# Nom affiché (échappé comme dans rofi) -> scheme, une ligne par thème, écrit
# par pick et relu par preview.
pick_map="${XDG_RUNTIME_DIR:-/tmp}/theme-pick.tsv"
recolor_lock="${XDG_RUNTIME_DIR:-/tmp}/theme-recolor.lock"

ICON=$'\U000f03d8'      # palette
ICON_LIGHT=$''    # soleil : thème clair affiché
ICON_DARK=$''     # lune : thème sombre affiché

[[ "$THEME_VARIANT" == light ]] && label="clair" || label="sombre"

name_of() {
    sed -n "s/^scheme: *\"\(.*\)\"$/\1/p" "$schemes_dir/$1/$1.yaml" | head -1
}

# schemes — les schemes de la variante affichée, triés. Un seul awk pour tous
# les fichiers (voir rows). Même calcul de luminosité que is_dark.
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

# rows <scheme-courant> <fichier-yaml>... — les lignes de la liste rofi, dans
# l'ordre des fichiers donnés : un aperçu du thème (des blocs pleins, un par
# couleur marquante, posés sur son fond), puis son nom lisible. Écrit aussi
# $pick_map, pour que preview retrouve le scheme à partir du nom.
#
# L'apostrophe est échappée en &#39; : preview reçoit la ligne entre
# apostrophes, une apostrophe brute la couperait.
#
# Un seul awk pour tous les fichiers, et non un sed par scheme : à près de cent
# palettes, l'ouverture de rofi prenait plus d'une seconde.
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

# apply <scheme> : pose le thème de la variante affichée en SYNCHRONE (rapide,
# un fichier de texte), puis recolorise. L'état étant écrit avant tout, le
# clic suivant lit toujours la valeur à jour, même en cadence rapide.
apply() {
    mkdir -p "$state_dir"
    echo "$1" > "$state_slot"
    recolor "$state_slot" "$1" 0
}

# recolor <fichier-état> <valeur> <délai> : recolorise après <délai>
# secondes, et seulement si le fichier vaut encore <valeur>. Pendant l'aperçu,
# flèche tenue, chaque ligne survolée lance un recolor : seul le dernier
# passe. Le verrou empêche deux recolorations de se croiser. Session
# détachée : le SIGUSR2 envoyé à waybar lui fait tuer ce qu'un de ses clics a
# lancé.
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

# preview <ligne rofi> : appelé par rofi à chaque changement de ligne. La
# ligne arrive brute, balises comprises : le nom est ce qui suit le dernier
# </span>, après la puce du thème courant. Ligne déjà affichée (celle de
# l'ouverture) : rien à faire.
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
        next="${lines[(idx + 1) % ${#lines[@]}]}"   # wrap en fin de liste
    else
        next="${lines[0]}"                           # défaut inconnu -> premier
    fi
    apply "$next"
}

# Rofi rend chaque ligne en balisage Pango (-markup-rows) et répond l'INDEX de
# la ligne choisie (-format i) et non son texte : le texte porte des balises,
# et le comparer pour retrouver le scheme serait fragile.
#
# Aperçu : rofi lance preview à chaque changement de ligne
# (-on-selection-changed), dès l'ouverture aussi. Pas de -hover-select :
# survoler une ligne à la souris ne change pas le thème, seules les flèches
# le font. La liste s'ouvre donc sur le thème courant, sinon le bureau
# sauterait au premier thème. Échap ou clic ailleurs : retour au thème
# de départ, ou au défaut si aucun n'était posé.
#
# pick tourne dans sa propre session (voir le case) : chaque aperçu recharge
# waybar, qui tuerait sinon rofi avec le reste du groupe de son clic.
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
        rofi -dmenu -markup-rows -format i -no-custom -p "Thème $label" \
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

# Fond d'écran par thème : un lien $wall_dir/<scheme> vers une image de
# $wall_src. Pas de lien : apply-theme.sh pose le fond commun
# (~/.config/theme/wallpaper).
#
# wallpaper : liste rofi des images, même principe que pick. La ligne choisie
# aux flèches s'affiche tout de suite (swaymsg, sans recolorer le reste).
# Entrée garde l'image pour le thème affiché, « Fond commun » retire le lien,
# Échap remet le fond d'avant.
wall_dir="$state_dir/wallpapers"
wall_src=/usr/share/backgrounds
wall_default="Fond commun"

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
        rofi -dmenu -no-custom -i -p "Fond $(name_of "$THEME_SCHEME")" \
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

# toggle : passe à l'autre variante, avec le thème mémorisé pour elle.
toggle() {
    local v=light
    [[ "$THEME_VARIANT" == light ]] && v=dark
    mkdir -p "$state_dir"
    echo "$v" > "$state_variant"
    recolor "$state_variant" "$v" 0
}

case "${1:-status}" in
    status)
        printf '{"text":"%s","tooltip":"Thème %s : %s\\nClic gauche : thème %s suivant\\nClic droit : choisir le thème %s (aperçu en direct)"}\n' \
            "$ICON" "$label" "$(name_of "$THEME_SCHEME")" "$label" "$label"
        ;;
    variant-status)
        if [[ "$THEME_VARIANT" == light ]]; then
            icon="$ICON_LIGHT"; other="sombre"; other_name="$(name_of "$DARK_SCHEME")"
        else
            icon="$ICON_DARK"; other="clair"; other_name="$(name_of "$LIGHT_SCHEME")"
        fi
        printf '{"text":"%s","class":"%s","tooltip":"Thème %s : %s\\nClic ou Maj+Alt+T : passer au %s (%s)"}\n' \
            "$icon" "$THEME_VARIANT" "$label" "$(name_of "$THEME_SCHEME")" "$other" "$other_name"
        ;;
    cycle)   cycle ;;
    toggle)  toggle ;;
    pick)    setsid -f "$0" pick-detached >/dev/null 2>&1 < /dev/null ;;
    pick-detached) pick ;;
    preview) preview "$2" ;;
    wallpaper) setsid -f "$0" wallpaper-detached >/dev/null 2>&1 < /dev/null ;;
    wallpaper-detached) wallpaper ;;
    wallpaper-preview) wall_preview "$2" ;;
    *)       # usage direct : theme.sh <scheme>
        [[ -f "$schemes_dir/$1/$1.yaml" ]] && apply "$1" ;;
esac
