#!/usr/bin/env bash
# Crayon collé aux bureaux dans waybar (module custom/wsname) : renomme le
# bureau ouvert.
#
#   wsname.sh follow   sortie continue pour waybar : un crayon, et le nom du
#                      bureau ouvert dans la bulle de survol, remis à jour à
#                      chaque changement de bureau ou de nom
#   wsname.sh rename   saisie rofi en haut de l'écran, avec « N:nom » déjà
#                      écrit. Entrée applique, Échap annule.
#
# Ce qu'on peut taper :
#   4:mail   bureau numéro 4, nommé « mail »
#   4        bureau numéro 4, sans nom
#   mail     garde le numéro actuel, nommé « mail »
# Nom coupé à 10 caractères : les boutons de bureau de waybar ne savent pas
# couper un nom trop long. Un numéro déjà pris par un autre bureau est refusé : les raccourcis
# `workspace number N` de sway ne trouveraient que l'un des deux. Le bouton
# de gauche affiche le nom seul ({name} de waybar retire « N: »).

set -u

# Bureau ouvert : "numéro<TAB>nom sway"
focused() {
    swaymsg -t get_workspaces -r \
        | jq -r '.[] | select(.focused) | "\(.num)\t\(.name)"'
}

# "6:notes" → "notes" ; "6" → "" ; bureau sans numéro → son nom
label_of() {
    local num=$1 name=$2
    if [[ $name == "$num:"* ]]; then
        printf '%s' "${name#*:}"
    elif [[ $name != "$num" ]]; then
        printf '%s' "$name"
    fi
}

show() {
    local num name label
    IFS=$'\t' read -r num name < <(focused) || return 0
    label=$(label_of "$num" "$name")
    if [[ -n $label ]]; then
        jq -cn --arg t "$label" --arg n "$num" \
            '{text: "", class: "named", tooltip: "Bureau \($n) : \($t)\nClic pour renommer (numéro:nom)"}'
    else
        jq -cn --arg n "$num" \
            '{text: "", class: "empty", tooltip: "Bureau \($n) sans nom\nClic pour nommer (numéro:nom)"}'
    fi
}

# Quand waybar ferme le tuyau (rechargement), jq échoue à l'écriture et la
# boucle s'arrête ; swaymsg meurt à l'événement suivant (SIGPIPE).
follow() {
    show || exit 0
    swaymsg -t subscribe -m '["workspace"]' | while read -r _; do
        show || exit 0
    done
}

trim() { sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$1"; }

rename() {
    local num name label input new_num new_label target out
    IFS=$'\t' read -r num name < <(focused) || exit 0
    label=$(label_of "$num" "$name")
    if [[ $num == -1 ]]; then input=$label; else input="$num:$label"; fi

    # Thème rofi habituel, réduit à la ligne de saisie.
    input=$(rofi -dmenu -p "Bureau $num" -filter "$input" \
        -theme-str 'window { location: north; anchor: north; width: 24em; }
                    mainbox { children: [ inputbar ]; }
                    entry { placeholder: "numéro:nom"; }' \
        </dev/null) || exit 0

    # Guillemets retirés : ils casseraient la commande sway.
    input=$(trim "${input//\"/}")
    if [[ $input =~ ^([0-9]+)(:(.*))?$ ]]; then
        new_num=$((10#${BASH_REMATCH[1]}))
        new_label=$(trim "${BASH_REMATCH[3]}")
    else
        new_num=$num
        new_label=$input
    fi

    if (( ${#new_label} > 10 )); then
        notify-send "Nom de bureau coupé" "« ${new_label:0:10} » : 10 caractères au plus."
        new_label=$(trim "${new_label:0:10}")
    fi

    if [[ $new_num == -1 ]]; then
        [[ -n $new_label ]] || exit 0   # bureau sans numéro : il lui faut un nom
        target=$new_label
    elif [[ -n $new_label ]]; then
        target="$new_num:$new_label"
    else
        target=$new_num
    fi
    [[ $target == "$name" ]] && exit 0

    if [[ $new_num != "$num" ]] && swaymsg -t get_workspaces -r \
        | jq -e --argjson n "$new_num" 'any(.[]; .num == $n and (.focused | not))' >/dev/null; then
        notify-send "Bureau non renommé" "Le numéro $new_num est déjà pris par un autre bureau."
        exit 0
    fi
    if ! out=$(swaymsg -- "rename workspace to \"$target\"" 2>&1); then
        notify-send "Bureau non renommé" "$out"
    fi
}

case "${1:-}" in
    follow) follow ;;
    rename) rename ;;
    *) echo "usage: $0 follow|rename" >&2; exit 1 ;;
esac
