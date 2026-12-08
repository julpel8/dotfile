#!/usr/bin/env bash
# Power menu, shared by $mod+Shift+E and the power button. A script rather
# than a line of the sway config, so the buttons follow the session language.
t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH
exec swaynag -t warning \
    -m 'Session' \
    -B "$(t 'Déconnexion' 'Log out')"   'swaymsg exit' \
    -B "$(t 'Redémarrer' 'Restart')"    'systemctl reboot' \
    -B "$(t 'Éteindre' 'Power off')"    'systemctl poweroff' \
    -B "$(t 'Veille' 'Suspend')"        'systemctl suspend'
