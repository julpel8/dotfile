#!/usr/bin/env bash
# Shows a markdown cheat sheet from ~ in a pager.
# Called by $mod+F1 from sway.
# One script for every help page: the document name is the argument. With a
# French locale, NAME.fr.md is used when it exists.
DOC="$HOME/${1:-wm-cheatsheet.md}"
case ${LANG:-} in fr*) [ -f "${DOC%.md}.fr.md" ] && DOC="${DOC%.md}.fr.md" ;; esac
DOC="$HOME/${1:-wm-cheatsheet.md}"

if [ ! -f "$DOC" ]; then
    echo "Cheat sheet not found: $DOC" >&2
    read -r -p "Press Enter to close…"
    exit 1
fi

if command -v glow >/dev/null 2>&1; then
    # -p: pager; quit with q
    exec glow -p "$DOC"
fi

# Fallback is NOT bat: the bat-0.26.1 package of Fedora 44 installs a
# 0-byte /usr/bin/bat, so `command -v bat` succeeds but nothing shows.
# less is always there and is enough to read raw markdown.
echo "glow is not installed, showing raw text."
echo "Pour un rendu correct : sudo dnf install glow"
echo
exec less -R "$DOC"
