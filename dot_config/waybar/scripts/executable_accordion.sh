#!/usr/bin/env bash
# Module Waybar : mode accordéon (tuilage maître-pile), piloté par accordion.py.
#
# L'état on/off EST la présence du daemon (comme nightmode l'est de wlsunset) :
#   clic gauche : active / désactive
#
# En activant, on coupe `focus_follows_mouse` : sinon le réarrangement des
# fenêtres par le daemon les fait glisser sous le curseur, ce qui déclenche un
# focus, donc une promotion, donc un réarrangement... boucle infinie. On le
# restaure à `yes` en désactivant. La promotion se fait alors au clavier et au
# clic (le survol ne focalise plus), ce qui est justement le comportement voulu.

set -uo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/sway-accordion"
ENABLED_FILE="$STATE_DIR/enabled"      # "0" = choisi désactivé ; absent/"1" = activé
LOG_FILE="$STATE_DIR/daemon.log"
PID_FILE="$STATE_DIR/pid"              # écrit par accordion.py à son démarrage
DAEMON="${XDG_CONFIG_HOME:-$HOME/.config}/sway/scripts/accordion.py"
PATTERN='sway/scripts/accordion.py'

ICON=$''      # deux colonnes -> évoque maître + pile

# État = le PID écrit par le daemon est-il vivant ? Plus fiable qu'un `pgrep -f`,
# qui matcherait tout process dont la ligne de commande contient le chemin (un
# éditeur ouvert dessus, un shell qui l'affiche...).
running() {
    local pid
    pid=$(cat "$PID_FILE" 2>/dev/null) || return 1
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

start_daemon() {
    # `setsid -f` : double-fork, le daemon est complètement détaché. Lancé depuis
    # le clic Waybar, un simple `&` mourait avec le sous-shell éphémère de
    # `on-click` — d'où l'impossibilité de réactiver le mode. On journalise la
    # sortie pour rendre visible un plantage éventuel (i3ipc absent, erreur IPC).
    if ! running; then
        setsid -f python3 "$DAEMON" >>"$LOG_FILE" 2>&1
        # Le daemon Python met ~200-400 ms à apparaître ; on attend qu'il soit
        # bien là avant de rendre la main, sinon le `status` qui suit (rafraîchi
        # par le signal) lirait un état encore « éteint » et l'icône ne suivrait
        # pas — ce que wlsunset (mode nuit) ne subit pas car il démarre d'un bloc.
        for _ in $(seq 20); do running && break; sleep 0.05; done
    fi
    swaymsg focus_follows_mouse no >/dev/null 2>&1
}

stop_daemon() {
    local pid
    pid=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
    pkill -f "$PATTERN" 2>/dev/null      # ceinture-bretelles (PID perdu)
    # On attend la mort effective avant de signaler la barre, faute de quoi le
    # status relirait « allumé ».
    for _ in $(seq 20); do running || break; sleep 0.05; done
    rm -f "$PID_FILE"
    swaymsg focus_follows_mouse yes >/dev/null 2>&1
}

mkdir -p "$STATE_DIR"

case "${1:-status}" in
    sync)
        # Appelé par la config sway au démarrage : rétablit l'état choisi.
        if [[ "$(cat "$ENABLED_FILE" 2>/dev/null)" == "0" ]]; then
            swaymsg focus_follows_mouse yes >/dev/null 2>&1
        else
            start_daemon
        fi
        ;;

    toggle)
        if running; then
            stop_daemon
            echo 0 > "$ENABLED_FILE"
            notify-send -a "Accordéon" "Mode accordéon" "Désactivé" 2>/dev/null
        else
            start_daemon
            echo 1 > "$ENABLED_FILE"
            notify-send -a "Accordéon" "Mode accordéon" "Activé" 2>/dev/null
        fi
        pkill -RTMIN+13 waybar 2>/dev/null
        ;;

    status)
        if running; then
            printf '{"text":"%s","class":"on","tooltip":"Mode accordéon actif\\nClic : désactiver"}\n' "$ICON"
        else
            printf '{"text":"%s","class":"off","tooltip":"Mode accordéon inactif\\nClic : activer"}\n' "$ICON"
        fi
        ;;
esac
