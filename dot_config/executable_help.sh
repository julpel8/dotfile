#!/usr/bin/env bash
# Affiche une antisèche markdown de ~ dans un lecteur paginé.
# Appelé par $mod+F1 (fenêtres) et $mod+F2 (édition) depuis sway.
# Un seul script pour toutes les aides : le nom du document est l'argument.

DOC="$HOME/${1:-wm-cheatsheet.md}"

if [ ! -f "$DOC" ]; then
    echo "Antisèche introuvable : $DOC" >&2
    read -r -p "Entrée pour fermer…"
    exit 1
fi

if command -v glow >/dev/null 2>&1; then
    # -p : pagination ; quitter avec q
    exec glow -p "$DOC"
fi

# Repli : PAS bat — le paquet bat-0.26.1 de Fedora 44 installe un
# /usr/bin/bat de 0 octet, donc `command -v bat` réussit mais rien ne s'affiche.
# less est toujours présent et suffit à lire le markdown brut.
echo "glow n'est pas installé — affichage brut."
echo "Pour un rendu correct : sudo dnf install glow"
echo
exec less -R "$DOC"
