#!/usr/bin/env bash
# Waybar module: Tailscale state + switch on click.
#
# `tailscale up` / `down` need no sudo here because the user is set as
# operator of the daemon (OperatorUser). If the switch ever fails with a
# permission error, that setting is gone:
#   sudo tailscale set --operator=$USER

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

# Icons written as UNICODE ESCAPES, never as literal characters: a glyph
# from the private use area copies badly and vanishes silently, leaving the
# module without a picture.
#
# Only use code points really covered by the Nerd Font.
# Check before changing one:   fc-match ":charset=f132" family
# (U+F3ED for instance is NOT there: it fell on Jomolhari, a Tibetan font,
#  by mere coverage chance.)
ICON_SHIELD=$'\uf132'   # shield
ICON_GLOBE=$'\uf0ac'   # globe: traffic exits through another machine

# Last exit seen by `status`: used to notify a change once, wherever it
# comes from (menu, command line…).
EXIT_STATE="${XDG_RUNTIME_DIR:-/tmp}/tailscale-exit"

state() {
    # BackendState is Running, Stopped, NeedsLogin, NoState or Starting.
    tailscale status --json 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("BackendState","Unknown"))' 2>/dev/null \
        || echo "Absent"
}

# Current exit: "name|1" (online) or "name|0" (offline), empty without exit.
current_exit() {
    tailscale status --json 2>/dev/null | python3 -c '
import json,sys
d = json.load(sys.stdin)
e = d.get("ExitNodeStatus")
if e:
    names = {p["ID"]: p["HostName"] for p in (d.get("Peer") or {}).values()}
    print("%s|%d" % (names.get(e["ID"], "?"), 1 if e.get("Online") else 0))
' 2>/dev/null
}

# Exits offered by the tailnet: one "name|1" or "name|0" line per machine.
exit_nodes() {
    tailscale status --json 2>/dev/null | python3 -c '
import json,sys
for p in sorted((json.load(sys.stdin).get("Peer") or {}).values(), key=lambda p: p["HostName"]):
    if p.get("ExitNodeOption"):
        print("%s|%d" % (p["HostName"], 1 if p.get("Online") else 0))
' 2>/dev/null
}

# Notifies if the exit changed since the last run. On the very first run,
# remember the state and say nothing.
notify_exit_change() {
    local now=$1 before
    before=$(cat "$EXIT_STATE" 2>/dev/null) || { echo "$now" > "$EXIT_STATE"; return; }
    [ "$now" = "$before" ] && return
    echo "$now" > "$EXIT_STATE"
    # The public address changed with the exit: refresh the publicip.sh module.
    pkill -RTMIN+17 waybar 2>/dev/null
    case "$now" in
        none)      notify-send -a Tailscale "Tailscale" "$(t 'Sortie directe (aucune)' 'Direct exit (none)')" ;;
        offline:*) notify-send -a Tailscale -u critical "Tailscale" \
                       "$(t "Sortie ${now#offline:} hors ligne : plus d'accès à Internet" "Exit ${now#offline:} offline: no Internet access")" ;;
        *)         notify-send -a Tailscale "Tailscale" "$(t 'Sortie :' 'Exit:') $now" ;;
    esac 2>/dev/null
}

case "${1:-status}" in
    menu)
        current=$(current_exit); current=${current%%|*}
        offline=" ($(t 'hors ligne' offline))"
        rows="$(t 'Aucune (sortie directe)' 'None (direct exit)')"
        while IFS='|' read -r name online; do
            [ -n "$name" ] || continue
            mark="  "; [ "$name" = "$current" ] && mark="● "
            label="$mark$name"; [ "$online" = 1 ] || label="$label$offline"
            rows+=$'\n'"$label"
        done < <(exit_nodes)
        rows+=$'\n'"$(t "Console d'administration" 'Admin console')"
        i=$(printf '%s\n' "$rows" | rofi -dmenu -format i -me-select-entry '' -me-accept-entry MousePrimary -i -p "$(t 'Sortie Tailscale' 'Tailscale exit')") || exit 0
        last=$(( $(printf '%s\n' "$rows" | wc -l) - 1 ))
        choice=$(printf '%s\n' "$rows" | sed -n "$((i + 1))p")
        case "$i" in
            0)       tailscale set --exit-node= >/dev/null 2>&1 ;;
            "$last") xdg-open https://login.tailscale.com/admin/machines >/dev/null 2>&1 & ;;
            *)
                name=${choice:2}; name=${name%"$offline"}
                # Keep access to the local network (printer, NAS…) while using the exit.
                tailscale set --exit-node="$name" --exit-node-allow-lan-access >/dev/null 2>&1 \
                    || notify-send -a Tailscale -u critical "Tailscale" "$(t 'Impossible de sortir par' 'Cannot exit through') $name" 2>/dev/null
                ;;
        esac
        pkill -RTMIN+8 waybar 2>/dev/null
        ;;

    toggle)
        if [ "$(state)" = "Running" ]; then
            tailscale down >/dev/null 2>&1
            notify-send -a Tailscale "Tailscale" "$(t Déconnecté Disconnected)" 2>/dev/null
        else
            tailscale up >/dev/null 2>&1
            notify-send -a Tailscale "Tailscale" "$(t Connecté Connected)" 2>/dev/null
        fi
        # Refresh the bar without waiting for the next cycle.
        pkill -RTMIN+8 waybar 2>/dev/null
        ;;

    status)
        s=$(state)
        peers_txt="$(t 'machine(s) en ligne' 'machine(s) online')"
        pick_txt="$(t 'Clic droit : choisir la sortie' 'Right click: choose the exit')"
        noaddr="$(t 'sans adresse' 'no address')"
        case "$s" in
            Running)
                ip=$(tailscale ip -4 2>/dev/null | head -1)
                # Count from the JSON: `grep -v offline` on the text output
                # also counted lines that are not peers.
                peers=$(tailscale status --json 2>/dev/null | python3 -c '
import json,sys
try:
    p = json.load(sys.stdin).get("Peer") or {}
    print(sum(1 for v in p.values() if v.get("Online")))
except Exception:
    print(0)
' 2>/dev/null || echo 0)
                exit=$(current_exit)
                name=${exit%%|*}
                if [ -z "$exit" ]; then
                    notify_exit_change none
                    printf '{"text":"%s TS","class":"connected","tooltip":"Tailscale %s, %s\\n%s %s\\n%s\\n%s"}\n' \
                        "$ICON_SHIELD" "$(t actif on)" "${ip:-$noaddr}" "$peers" "$peers_txt" "$(t 'Sortie directe' 'Direct exit')" "$pick_txt"
                elif [ "${exit##*|}" = 1 ]; then
                    notify_exit_change "$name"
                    printf '{"text":"%s TS %s","class":"exit","tooltip":"Tailscale %s, %s\\n%s %s\\n%s %s\\n%s"}\n' \
                        "$ICON_SHIELD" "$ICON_GLOBE" "$(t actif on)" "${ip:-$noaddr}" "$peers" "$peers_txt" "$(t 'Sortie :' 'Exit:')" "$name" "$pick_txt"
                else
                    # On Linux nothing goes out while the chosen exit does not answer.
                    notify_exit_change "offline:$name"
                    printf '{"text":"%s TS %s","class":"exit-offline","tooltip":"%s"}\n' \
                        "$ICON_SHIELD" "$ICON_GLOBE" "$(t "Sortie $name hors ligne : plus d accès à Internet\\nClic droit : choisir une autre sortie" "Exit $name offline: no Internet access\\nRight click: choose another exit")"
                fi
                ;;
            NeedsLogin)
                printf '{"text":"%s TS","class":"needslogin","tooltip":"%s"}\n' \
                    "$ICON_SHIELD" "$(t 'Tailscale : authentification requise\nClic : lancer la connexion' 'Tailscale: login required\nClick: start login')"
                ;;
            Absent)
                printf '{"text":"%s TS","class":"absent","tooltip":"%s"}\n' \
                    "$ICON_SHIELD" "$(t 'Le démon tailscaled ne répond pas' 'The tailscaled daemon does not answer')"
                ;;
            *)
                printf '{"text":"%s TS","class":"disconnected","tooltip":"%s (%s)\\n%s"}\n' \
                    "$ICON_SHIELD" "$(t 'Tailscale arrêté' 'Tailscale stopped')" "$s" "$(t 'Clic : connecter' 'Click: connect')"
                ;;
        esac
        ;;
esac
