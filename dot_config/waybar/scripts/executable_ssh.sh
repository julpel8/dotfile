#!/usr/bin/env bash
# Module Waybar : connexions SSH entrantes + bascule du serveur.
#
# Simple clic  : réactive sshd, seulement s'il est arrêté.
# Double clic  : arrête sshd et coupe les connexions déjà ouvertes.
#
# Le stop/start réel passe par un script root dédié
# (/usr/local/sbin/waybar-ssh-toggle), autorisé sans mot de passe dans
# /etc/sudoers.d/waybar-ssh. Volontairement PAS de `sudo systemctl` direct
# ici : la règle sudoers reste étroite à ces deux commandes exactes, jamais
# à systemctl en général.

set -uo pipefail

ICON=$''   # terminal, U+F120, couvert par JetBrainsMono Nerd Font

STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-ssh-peers"
CURSOR_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-ssh-cursor"

is_active() {
    systemctl is-active --quiet ssh.socket || systemctl is-active --quiet ssh.service
}

# Une ligne "ip:port" par connexion entrante établie.
current_peers() {
    ss -tn state established '( sport = :22 )' 2>/dev/null | tail -n +2 | awk '{print $4}'
}

# Journal sshd apparu depuis le dernier appel (curseur mémorisé), avec le
# mot de passe ou la clé qui dit COMMENT chaque connexion s'est faite — une
# information que `ss` n'a pas, lui ne voit que le socket TCP.
new_auth_lines() {
    local out
    if [ -s "$CURSOR_FILE" ]; then
        out=$(journalctl -t sshd -t sshd-session -t sshd-auth \
            --after-cursor="$(cat "$CURSOR_FILE")" --show-cursor -q -o cat 2>/dev/null)
    else
        out=$(journalctl -t sshd -t sshd-session -t sshd-auth -n 0 --show-cursor -q -o cat 2>/dev/null)
    fi
    printf '%s\n' "$out" | grep '^-- cursor: ' | sed 's/^-- cursor: //' > "$CURSOR_FILE"
    printf '%s\n' "$out" | grep -v '^-- cursor: '
}

notify_auth_events() {
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        if [[ "$line" =~ ^Accepted\ (password|publickey)\ for\ ([^[:space:]]+)\ from\ ([^[:space:]]+)\ port ]]; then
            case "${BASH_REMATCH[1]}" in
                password)   methode="mot de passe" ;;
                publickey)  methode="clé" ;;
            esac
            notify-send -a SSH "Connexion SSH" "${BASH_REMATCH[2]} depuis ${BASH_REMATCH[3]} — $methode" 2>/dev/null
        elif [[ "$line" =~ ^Failed\ password\ for\ (invalid\ user\ )?([^[:space:]]+)\ from\ ([^[:space:]]+)\ port ]]; then
            notify-send -a SSH -u critical "Échec de connexion SSH" "${BASH_REMATCH[2]} depuis ${BASH_REMATCH[3]}" 2>/dev/null
        fi
    done
}

case "${1:-status}" in
    click)
        # Ne fait rien si déjà actif : le simple clic ne sert qu'à réactiver.
        is_active && exit 0
        sudo -n /usr/local/sbin/waybar-ssh-toggle start
        notify-send -a SSH "SSH" "Serveur réactivé" 2>/dev/null
        pkill -RTMIN+12 waybar 2>/dev/null
        ;;

    stop)
        is_active || exit 0
        sudo -n /usr/local/sbin/waybar-ssh-toggle stop
        rm -f "$STATE_FILE"
        notify-send -a SSH "SSH" "Serveur arrêté, sessions coupées" 2>/dev/null
        pkill -RTMIN+12 waybar 2>/dev/null
        ;;

    status)
        new_auth_lines | notify_auth_events

        if is_active; then
            peers_now=$(current_peers)
        else
            peers_now=""
        fi
        printf '%s\n' "$peers_now" > "$STATE_FILE"

        n=$(printf '%s\n' "$peers_now" | grep -c .)
        if is_active; then
            if [ "$n" -gt 0 ]; then
                # Adresses uniques (sans le port), une par ligne repliée en \n
                # littéral pour tenir dans une seule valeur JSON.
                ip_list=$(printf '%s\n' "$peers_now" | sed -E 's/:[0-9]+$//' | awk '!seen[$0]++' | sed ':a;N;$!ba;s/\n/\\n/g')
                printf '{"text":"%s %s","class":"connected","tooltip":"SSH actif — %s connexion(s)\\n%s\\nDouble clic : arrêter et couper les sessions"}\n' \
                    "$ICON" "$n" "$n" "$ip_list"
            else
                printf '{"text":"%s","class":"idle","tooltip":"SSH actif — aucune connexion\\nDouble clic : arrêter le serveur"}\n' \
                    "$ICON"
            fi
        else
            printf '{"text":"%s","class":"stopped","tooltip":"SSH arrêté\\nClic : réactiver"}\n' \
                "$ICON"
        fi
        ;;
esac
