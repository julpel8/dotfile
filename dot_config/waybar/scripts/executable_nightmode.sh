#!/usr/bin/env bash
# Module Waybar : protection des yeux (filtre de lumiere bleue), via wlsunset.
#
# wlsunset est concu pour suivre le soleil, avec une temperature de jour et une
# de nuit. Ici on veut une bascule manuelle, donc on lui impose une temperature
# CONSTANTE en donnant deux valeurs adjacentes : il refuse -T egal a -t, mais
# accepte un ecart de 1 K, ce qui revient au meme a l oeil.
#
#   clic gauche : active / desactive
#   clic droit  : palier suivant, comme Maj+Alt+N (voir cycle)
#
# Le mode nuit ne touche PAS aux couleurs : le theme se choisit a part
# (theme.sh).

set -uo pipefail

STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}"
LEVEL_FILE="$STATE_DIR/waybar-nightmode-level"
# L etat est ECRIT, pas deduit de la presence de wlsunset. Deduire etait faux
# pour deux raisons :
#   - lance depuis un clic Waybar, wlsunset heritait du groupe de processus du
#     gestionnaire de clic et se faisait tuer avec lui ; le mode restait nuit
#     mais `pgrep` ne voyait plus rien, donc l icone repassait au soleil et
#     le clic suivant RE-activait la nuit au lieu de l eteindre ;
#   - la ou le compositeur ne fournit pas de controle gamma (le Raspberry Pi :
#     "gamma control of output N failed"), wlsunset n a de toute facon aucun
#     effet visible, et son sort ne dit rien du mode voulu.
STATE_FILE="$STATE_DIR/waybar-nightmode-state"
# Paliers de `cycle`, du plus doux au plus chaud, en kelvins.
LEVELS=(4500 3500 2700)

# Meme oeil dans les deux etats : la largeur du module ne bouge pas, la
# couleur (classe on/off, style.css) dit l etat.
ICON_EYE=$''

read_level() { cat "$LEVEL_FILE" 2>/dev/null || echo "${LEVELS[1]}"; }
read_state() { cat "$STATE_FILE" 2>/dev/null || echo day; }
running() { [[ "$(read_state)" == "night" ]]; }

start() {
    local temp="$1"
    pkill -x wlsunset 2>/dev/null
    # `setsid` est indispensable : sans lui, wlsunset reste dans le groupe de
    # processus du gestionnaire de clic de Waybar, que la barre tue en fin de
    # traitement (et a chaque SIGUSR2). Dans sa propre session, il survit.
    # -T doit etre strictement superieur a -t : 1 K d ecart suffit.
    setsid wlsunset -T "$((temp + 1))" -t "$temp" >/dev/null 2>&1 &
    echo "$temp" > "$LEVEL_FILE"
    echo night > "$STATE_FILE"
}

stop() {
    pkill -x wlsunset 2>/dev/null
    echo day > "$STATE_FILE"
}

# Une seule notification a l ecran : la suivante remplace la precedente au
# lieu de s empiler quand on enchaine les appuis.
notify() {
    notify-send -a "Protection des yeux" -h string:x-dunst-stack-tag:nightmode \
        "Protection des yeux" "$1" 2>/dev/null
}

# Seule l icone change : le signal du module suffit, sans rebatir la barre.
refresh_waybar() {
    pkill -RTMIN+10 -x waybar 2>/dev/null
}

case "${1:-status}" in
    sync)
        # L etat dit nuit mais wlsunset a pu etre tue (redemarrage de la
        # barre, veille) : on le relance sans retoucher l etat.
        if running && ! pgrep -x wlsunset >/dev/null 2>&1; then
            level="$(read_level)"
            setsid wlsunset -T "$((level + 1))" -t "$level" >/dev/null 2>&1 &
        fi
        ;;

    toggle)
        if running; then
            stop
            notify "Desactive"
        else
            start "$(read_level)"
            notify "Active - $(read_level) K"
        fi
        refresh_waybar
        ;;

    cycle)
        # Eteint : allume au palier le plus doux. Allume : palier suivant,
        # plus chaud. Apres le plus chaud : eteint.
        next=off
        if running; then
            cur="$(read_level)"
            for l in "${LEVELS[@]}"; do
                (( l < cur )) && { next="$l"; break; }
            done
        else
            next="${LEVELS[0]}"
        fi
        if [[ "$next" == off ]]; then
            stop
            notify "Desactive"
        else
            start "$next"
            notify "$next K"
        fi
        refresh_waybar
        ;;

    status)
        if running; then
            printf '{"text":"%s","class":"on","tooltip":"Protection des yeux active - %s K\\nClic : desactiver\\nClic droit ou Maj+Alt+N : plus chaud, puis eteint"}\n' \
                "$ICON_EYE" "$(read_level)"
        else
            printf '{"text":"%s","class":"off","tooltip":"Protection des yeux inactive\\nClic : activer (%s K)\\nClic droit ou Maj+Alt+N : activer (%s K)"}\n' \
                "$ICON_EYE" "$(read_level)" "${LEVELS[0]}"
        fi
        ;;
esac
