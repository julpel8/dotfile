#!/usr/bin/env bash
# Pencil next to the workspaces in waybar (custom/wsname module): renames
# the open workspace.
#
#   wsname.sh follow   continuous output for waybar: a pencil, and the name of
#                      the open workspace in the tooltip, updated on each
#                      workspace or name change
#   wsname.sh rename   rofi input at the top of the screen, with "N:name"
#                      already typed. Enter applies, Esc cancels.
#
# What you can type:
#   4:mail   workspace number 4, named "mail"
#   4        workspace number 4, no name
#   mail     keeps the current number, named "mail"
# Name cut to 10 characters: waybar workspace buttons cannot cut a name that
# is too long. A number already used by another workspace is refused: sway
# `workspace number N` shortcuts would only find one of the two. The left
# button shows the name only (waybar {name} strips "N:").

set -u

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

# Open workspace: "number<TAB>sway name"
focused() {
    swaymsg -t get_workspaces -r \
        | jq -r '.[] | select(.focused) | "\(.num)\t\(.name)"'
}

# "6:notes" → "notes"; "6" → ""; workspace without number → its name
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
        jq -cn --arg t "$label" --arg n "$num" --arg w "$(t Bureau Workspace)" --arg c "$(t 'Clic pour renommer (numéro:nom)' 'Click to rename (number:name)')" \
            '{text: "\uf040", class: "named", tooltip: "\($w) \($n): \($t)\n\($c)"}'
    else
        jq -cn --arg n "$num" --arg w "$(t Bureau Workspace)" --arg u "$(t 'sans nom' 'has no name')" --arg c "$(t 'Clic pour nommer (numéro:nom)' 'Click to name it (number:name)')" \
            '{text: "\uf040", class: "empty", tooltip: "\($w) \($n) \($u)\n\($c)"}'
    fi
}

# When waybar closes the pipe (reload), jq fails to write and the loop
# stops; swaymsg dies at the next event (SIGPIPE).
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

    # Usual rofi theme, cut down to the input line.
    input=$(rofi -dmenu -p "$(t Bureau Workspace) $num" -filter "$input" \
        -theme-str 'window { location: north; anchor: north; width: 24em; }
                    mainbox { children: [ inputbar ]; }
                    entry { placeholder: "'"$(t numéro:nom number:name)"'"; }' \
        </dev/null) || exit 0

    # Quotes removed: they would break the sway command.
    input=$(trim "${input//\"/}")
    if [[ $input =~ ^([0-9]+)(:(.*))?$ ]]; then
        new_num=$((10#${BASH_REMATCH[1]}))
        new_label=$(trim "${BASH_REMATCH[3]}")
    else
        new_num=$num
        new_label=$input
    fi

    if (( ${#new_label} > 10 )); then
        notify-send "$(t 'Nom de bureau coupé' 'Workspace name cut')" "\"${new_label:0:10}\": $(t '10 caractères au plus.' '10 characters at most.')"
        new_label=$(trim "${new_label:0:10}")
    fi

    if [[ $new_num == -1 ]]; then
        [[ -n $new_label ]] || exit 0   # workspace without number: it needs a name
        target=$new_label
    elif [[ -n $new_label ]]; then
        target="$new_num:$new_label"
    else
        target=$new_num
    fi
    [[ $target == "$name" ]] && exit 0

    if [[ $new_num != "$num" ]] && swaymsg -t get_workspaces -r \
        | jq -e --argjson n "$new_num" 'any(.[]; .num == $n and (.focused | not))' >/dev/null; then
        notify-send "$(t 'Bureau non renommé' 'Workspace not renamed')" "$(t "Le numéro $new_num est déjà pris par un autre bureau." "Number $new_num is already used by another workspace.")"
        exit 0
    fi
    if ! out=$(swaymsg -- "rename workspace to \"$target\"" 2>&1); then
        notify-send "$(t 'Bureau non renommé' 'Workspace not renamed')" "$out"
    fi
}

case "${1:-}" in
    follow) follow ;;
    rename) rename ;;
    *) echo "usage: $0 follow|rename" >&2; exit 1 ;;
esac
