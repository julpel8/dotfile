#!/usr/bin/env bash
# Waybar module: incoming SSH connections + server switch.
#
# Single click: starts sshd again, only if it is stopped.
# Double click: stops sshd and cuts connections already open.
#
# The actual stop/start goes through a dedicated root script
# (/usr/local/sbin/waybar-ssh-toggle), allowed without password in
# /etc/sudoers.d/waybar-ssh. On purpose NO direct `sudo systemctl` here:
# the sudoers rule stays narrow, to these two exact commands, never to
# systemctl in general.

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

ICON=$''   # terminal, U+F120, covered by JetBrainsMono Nerd Font

STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-ssh-peers"
CURSOR_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-ssh-cursor"

is_active() {
    systemctl is-active --quiet ssh.socket || systemctl is-active --quiet ssh.service
}

# One "ip:port" line per established incoming connection.
current_peers() {
    ss -tn state established '( sport = :22 )' 2>/dev/null | tail -n +2 | awk '{print $4}'
}

# sshd log lines since the last call (cursor kept), with the password or
# key that tells HOW each connection was made: `ss` does not have that, it
# only sees the TCP socket.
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
                password)   method="$(t "mot de passe" password)" ;;
                publickey)  method="$(t clé key)" ;;
            esac
            notify-send -a SSH "$(t "Connexion SSH" "SSH login")" "${BASH_REMATCH[2]} $(t depuis from) ${BASH_REMATCH[3]}, $method" 2>/dev/null
        elif [[ "$line" =~ ^Failed\ password\ for\ (invalid\ user\ )?([^[:space:]]+)\ from\ ([^[:space:]]+)\ port ]]; then
            notify-send -a SSH -u critical "$(t "Échec de connexion SSH" "SSH login failed")" "${BASH_REMATCH[2]} $(t depuis from) ${BASH_REMATCH[3]}" 2>/dev/null
        fi
    done
}

case "${1:-status}" in
    click)
        # Does nothing if already running: single click only starts it again.
        is_active && exit 0
        sudo -n /usr/local/sbin/waybar-ssh-toggle start
        notify-send -a SSH "SSH" "$(t "Serveur réactivé" "Server started")" 2>/dev/null
        pkill -RTMIN+12 waybar 2>/dev/null
        ;;

    stop)
        is_active || exit 0
        sudo -n /usr/local/sbin/waybar-ssh-toggle stop
        rm -f "$STATE_FILE"
        notify-send -a SSH "SSH" "$(t "Serveur arrêté, sessions coupées" "Server stopped, sessions cut")" 2>/dev/null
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
                # Unique addresses (no port), one per line folded into a literal \n
                # to fit in a single JSON value.
                ip_list=$(printf '%s\n' "$peers_now" | sed -E 's/:[0-9]+$//' | awk '!seen[$0]++' | sed ':a;N;$!ba;s/\n/\\n/g')
                printf '{"text":"%s %s","class":"connected","tooltip":"%s\\n%s\\n%s"}\n' \
                    "$ICON" "$n" "$(t "SSH actif, $n connexion(s)" "SSH on, $n connection(s)")" "$ip_list" "$(t "Double clic : arrêter et couper les sessions" "Double click: stop and cut sessions")"
            else
                printf '{"text":"%s","class":"idle","tooltip":"%s"}\n' \
                    "$ICON" "$(t "SSH actif, aucune connexion\\nDouble clic : arrêter le serveur" "SSH on, no connection\\nDouble click: stop the server")"
            fi
        else
            printf '{"text":"%s","class":"stopped","tooltip":"%s"}\n' \
                "$ICON" "$(t "SSH arrêté\\nClic : réactiver" "SSH stopped\\nClick: start")"
        fi
        ;;
esac
