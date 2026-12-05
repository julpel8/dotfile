#!/usr/bin/env bash
# Agenda TaskNotes sur le bureau sway « agenda », trois colonnes : calendrier
# (40 %), note du jour (réglages « Notes quotidiennes » d'Obsidian, 30 %), liste des tâches (30 %).
# Chaque vue est une fenêtre Obsidian à part (popout, via le greffon Advanced
# URI) : ni colonne d'icônes ni arbre des fichiers. TaskNotes refuse d'origine
# le calendrier en fenêtre à part (risque de gel) : isPopoutWindow() forcé à
# false dans plugins/tasknotes-dev/main.js.
#
# Restaurer le calendrier en fenêtre à part au démarrage gèle Obsidian :
# obsidian-start.sh vide l'état des fenêtres à part avant chaque démarrage, et
# ce script les ouvre ensuite. Fenêtres déjà ouvertes : reprises (marques
# sway agenda-cal / agenda-tasks / agenda-day). Principale = plus petit con_id.
set -uo pipefail

WS=agenda
adv="obsidian://advanced-uri?vault=notes"
view="$adv&filepath=TaskNotes%2FViews%2F"

windows() {
    swaymsg -t get_tree | jq -c '[.. | objects | select(.app_id? == "md.obsidian.Obsidian")
        | {id, name: (.name // ""), marks}] | sort_by(.id)'
}

# Obsidian pas lancé : le démarrer (obsidian-start.sh, sans fenêtres à part
# restaurées) et attendre sa fenêtre principale et la fin du chargement.
if [ "$(windows | jq length)" = 0 ]; then
    ~/.config/sway/scripts/obsidian-start.sh >/dev/null 2>&1 &
    for _ in $(seq 120); do
        [ "$(windows | jq length)" != 0 ] && break
        sleep 0.25
    done
    sleep 4
fi

# Trouve (ou ouvre) une fenêtre à part : titre commençant par $1, marque $2,
# lien $3. Ferme les doubles, et une fenêtre marquée dont le titre ne
# correspond plus (note d'hier).
take_view() {
    local prefix=$1 mark=$2 link=$3 ids id
    for old in $(windows | jq -r --arg p "$prefix" --arg m "$mark" \
        '.[] | select((.marks | index($m)) and (.name | startswith($p) | not)) | .id'); do
        swaymsg -q "[con_id=$old] kill"
    done
    ids=$(windows | jq -r --arg p "$prefix" '.[1:] | map(select(.name | startswith($p))) | .[].id')
    if [ -z "$ids" ]; then
        xdg-open "$link" >/dev/null 2>&1
        for _ in $(seq 60); do
            ids=$(windows | jq -r --arg p "$prefix" '.[1:] | map(select(.name | startswith($p))) | .[].id')
            [ -n "$ids" ] && break
            sleep 0.25
        done
    fi
    [ -z "$ids" ] && return 1
    id=$(head -1 <<<"$ids")
    for dup in $(tail -n +2 <<<"$ids"); do swaymsg -q "[con_id=$dup] kill"; done
    swaymsg -q "[con_id=$id] mark --add $mark, move container to workspace $WS"
}

take_view calendar-default agenda-cal "${view}calendar-default.base&openmode=window" || exit 1
take_view tasks-default agenda-tasks "${view}tasks-default.base&openmode=window" || exit 1
take_view "$(date +%F)" agenda-day "$adv&daily=true&openmode=window" || exit 1

# Trois colonnes, refaites à chaque appel : on sort la note et la liste, on
# met le calendrier en disposition côte à côte, puis on les remet à sa suite.
swaymsg -q "workspace $WS; \
    [con_mark=agenda-day] move container to workspace agenda-tmp; \
    [con_mark=agenda-tasks] move container to workspace agenda-tmp; \
    [con_mark=agenda-cal] focus; layout splith; \
    [con_mark=agenda-day] move container to mark agenda-cal; \
    [con_mark=agenda-tasks] move container to mark agenda-day; \
    [con_mark=agenda-cal] resize set width 40 ppt; \
    [con_mark=agenda-day] resize set width 30 ppt"
# Bureau en onglets par défaut : les colonnes se retrouvent dans un conteneur
# à onglets (barre de titre en trop). On le repasse en côte à côte.
tabbed=$(swaymsg -t get_tree | jq -r '.. | objects | select(.type? == "workspace" and .name == "agenda")
    | .. | objects | select(.layout? == "tabbed" or .layout? == "stacked") | .id')
for c in $tabbed; do swaymsg -q "[con_id=$c] layout splith" 2>/dev/null; done
swaymsg -q "[con_mark=agenda-cal] focus"
