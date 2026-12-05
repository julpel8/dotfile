#!/bin/sh
# Bouton Claude de la barre : ouvre un terminal avec le bilan des sessions
# récentes (skill /bilan, journal ~/notes/journal-claude).
#   claude.sh status   icône pour waybar
#   claude.sh open     terminal + bilan (tmux, contrôle à distance)
case "$1" in
  status)
    n=$(find "$HOME/notes/journal-claude" -name '*.md' -mtime -1 2>/dev/null | wc -l)
    printf '{"text":"󰚩","tooltip":"Bilan des sessions Claude\\n%s session(s) depuis 24 h"}\n' "$n"
    ;;
  open)
    # Tout est dans ~/.local/bin/bilan : session tmux « bilan », contrôle
    # à distance allumé. Même commande en SSH.
    exec alacritty --title "Bilan Claude" -e "$HOME/.local/bin/bilan"
    ;;
esac
