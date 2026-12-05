#!/usr/bin/env bash
# Module Waybar : état Tailscale + bascule au clic.
#
# `tailscale up` / `down` ne demandent pas sudo ici parce que l'utilisateur est
# déclaré opérateur du démon (OperatorUser=julien). Si un jour la bascule
# échoue avec une erreur de permission, c'est ce réglage qui a sauté :
#   sudo tailscale set --operator=$USER

set -uo pipefail

# Icônes déclarées en ÉCHAPPEMENT UNICODE, jamais en caractère littéral : un
# glyphe de la zone à usage privé colle mal au copier-coller et disparaît
# silencieusement, laissant le module sans pictogramme.
#
# Ne prendre que des points de code réellement couverts par la Nerd Font.
# Vérifier avant d'en changer :   fc-match ":charset=f132" family
# (U+F3ED par exemple n'y est PAS : il tombait sur Jomolhari, une police
#  tibétaine, par simple hasard de recouvrement.)
ICON_SHIELD=$''   # bouclier
ICON_GLOBE=$'\uf0ac'   # globe : le trafic sort par une autre machine

# Dernière sortie vue par `status` : sert à notifier un changement, d'où qu'il
# vienne (menu, ligne de commande…), une seule fois.
EXIT_STATE="${XDG_RUNTIME_DIR:-/tmp}/tailscale-exit"

state() {
    # BackendState vaut Running, Stopped, NeedsLogin, NoState ou Starting.
    tailscale status --json 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("BackendState","Inconnu"))' 2>/dev/null \
        || echo "Absent"
}

# Sortie en cours : "nom|1" (en ligne) ou "nom|0" (hors ligne), vide sans sortie.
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

# Sorties proposées par le tailnet : une ligne "nom|1" ou "nom|0" par machine.
exit_nodes() {
    tailscale status --json 2>/dev/null | python3 -c '
import json,sys
for p in sorted((json.load(sys.stdin).get("Peer") or {}).values(), key=lambda p: p["HostName"]):
    if p.get("ExitNodeOption"):
        print("%s|%d" % (p["HostName"], 1 if p.get("Online") else 0))
' 2>/dev/null
}

# Notifie si la sortie a changé depuis le dernier passage. Au tout premier
# passage, on retient l'état sans rien dire.
notify_exit_change() {
    local now=$1 before
    before=$(cat "$EXIT_STATE" 2>/dev/null) || { echo "$now" > "$EXIT_STATE"; return; }
    [ "$now" = "$before" ] && return
    echo "$now" > "$EXIT_STATE"
    # L'adresse publique a changé avec la sortie : module publicip.sh à jour.
    pkill -RTMIN+17 waybar 2>/dev/null
    case "$now" in
        none)      notify-send -a Tailscale "Tailscale" "Sortie directe (aucune)" ;;
        offline:*) notify-send -a Tailscale -u critical "Tailscale" \
                       "Sortie ${now#offline:} hors ligne : plus d'accès à Internet" ;;
        *)         notify-send -a Tailscale "Tailscale" "Sortie : $now" ;;
    esac 2>/dev/null
}

case "${1:-status}" in
    menu)
        current=$(current_exit); current=${current%%|*}
        rows="Aucune (sortie directe)"
        while IFS='|' read -r name online; do
            [ -n "$name" ] || continue
            mark="  "; [ "$name" = "$current" ] && mark="● "
            label="$mark$name"; [ "$online" = 1 ] || label="$label (hors ligne)"
            rows+=$'\n'"$label"
        done < <(exit_nodes)
        rows+=$'\n'"Console d'administration"
        choice=$(printf '%s\n' "$rows" | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "Sortie Tailscale") || exit 0
        case "$choice" in
            "Aucune (sortie directe)") tailscale set --exit-node= >/dev/null 2>&1 ;;
            "Console d'administration") xdg-open https://login.tailscale.com/admin/machines >/dev/null 2>&1 & ;;
            *)
                name=${choice:2}; name=${name% (hors ligne)}
                # Garde l'accès au réseau local (imprimante, NAS…) pendant la sortie.
                tailscale set --exit-node="$name" --exit-node-allow-lan-access >/dev/null 2>&1 \
                    || notify-send -a Tailscale -u critical "Tailscale" "Impossible de sortir par $name" 2>/dev/null
                ;;
        esac
        pkill -RTMIN+8 waybar 2>/dev/null
        ;;

    toggle)
        if [ "$(state)" = "Running" ]; then
            tailscale down >/dev/null 2>&1
            notify-send -a Tailscale "Tailscale" "Déconnecté" 2>/dev/null
        else
            tailscale up >/dev/null 2>&1
            notify-send -a Tailscale "Tailscale" "Connecté" 2>/dev/null
        fi
        # Rafraîchit la barre sans attendre le prochain cycle.
        pkill -RTMIN+8 waybar 2>/dev/null
        ;;

    status)
        s=$(state)
        case "$s" in
            Running)
                ip=$(tailscale ip -4 2>/dev/null | head -1)
                # Comptage sur le JSON : `grep -v offline` sur la sortie texte
                # comptait aussi des lignes qui ne sont pas des pairs.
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
                    printf '{"text":"%s TS","class":"connected","tooltip":"Tailscale actif — %s\\n%s machine(s) en ligne\\nSortie directe\\nClic droit : choisir la sortie"}\n' \
                        "$ICON_SHIELD" "${ip:-sans adresse}" "$peers"
                elif [ "${exit##*|}" = 1 ]; then
                    notify_exit_change "$name"
                    printf '{"text":"%s TS %s","class":"exit","tooltip":"Tailscale actif — %s\\n%s machine(s) en ligne\\nSortie : %s\\nClic droit : choisir la sortie"}\n' \
                        "$ICON_SHIELD" "$ICON_GLOBE" "${ip:-sans adresse}" "$peers" "$name"
                else
                    # Sous Linux, rien ne sort tant que la sortie choisie ne répond pas.
                    notify_exit_change "offline:$name"
                    printf '{"text":"%s TS %s","class":"exit-offline","tooltip":"Sortie %s hors ligne : plus d accès à Internet\\nClic droit : choisir une autre sortie"}\n' \
                        "$ICON_SHIELD" "$ICON_GLOBE" "$name"
                fi
                ;;
            NeedsLogin)
                printf '{"text":"%s TS","class":"needslogin","tooltip":"Tailscale : authentification requise\\nClic : lancer la connexion"}\n' \
                    "$ICON_SHIELD"
                ;;
            Absent)
                printf '{"text":"%s TS","class":"absent","tooltip":"Le démon tailscaled ne répond pas"}\n' \
                    "$ICON_SHIELD"
                ;;
            *)
                printf '{"text":"%s TS","class":"disconnected","tooltip":"Tailscale arrêté (%s)\\nClic : connecter"}\n' \
                    "$ICON_SHIELD" "$s"
                ;;
        esac
        ;;
esac
