#!/bin/sh
# Claude button of the bar: opens a terminal with the summary of recent
# sessions (/bilan skill, log in ~/notes/journal-claude).
#   claude.sh status   icon for waybar
#   claude.sh open     terminal + summary (tmux, remote control)
t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH
case "$1" in
  status)
    n=$(find "$HOME/notes/journal-claude" -name '*.md' -mtime -1 2>/dev/null | wc -l)
    printf '{"text":"󰚩","tooltip":"%s\\n%s %s"}\n' "$(t 'Bilan des sessions Claude' 'Claude sessions summary')" "$n" "$(t 'session(s) depuis 24 h' 'session(s) in the last 24 h')"
    ;;
  open)
    # Everything is in ~/.local/bin/bilan: tmux session "bilan", remote
    # control on. Same command over SSH.
    exec alacritty --title "$(t 'Bilan Claude' 'Claude summary')" -e "$HOME/.local/bin/bilan"
    ;;
esac
