#!/usr/bin/env bash
# Video capture of the screen or an area, with wf-recorder.
#
# Counterpart of screenshot.sh for moving pictures. One shortcut starts AND
# stops: wf-recorder has no toggle mode, so this script keeps the state. The
# running process is enough, so there is no lock file to clean after a
# crash.
#
# Stopping uses SIGINT and NOT SIGKILL: wf-recorder must finalise the MP4
# container (write the index), otherwise the file is unreadable.
#
# Usage:  record.sh {screen|area}   running it again with any argument
#                                   stops the current recording.

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

mode="${1:-screen}"

# Videos folder of the session language (~/Vidéos in French, ~/Videos in English).
DEST_DIR="${XDG_VIDEOS_DIR:-$(xdg-user-dir VIDEOS 2>/dev/null)}"
[ -d "$DEST_DIR" ] || DEST_DIR="${XDG_PICTURES_DIR:-$(xdg-user-dir PICTURES 2>/dev/null)}"
[ -d "$DEST_DIR" ] || DEST_DIR="$HOME"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a recorder "$(t 'Enregistrement' 'Recording')" "$@"; }

if pgrep -x wf-recorder >/dev/null 2>&1; then
    pkill -INT -x wf-recorder
    notify "$(t 'Arrêté, fichier enregistré dans' 'Stopped, file saved in') $DEST_DIR"
    exit 0
fi

if ! command -v wf-recorder >/dev/null 2>&1; then
    notify "$(t "wf-recorder n'est pas installé" 'wf-recorder is not installed')"
    exit 1
fi

DEST="$DEST_DIR/capture-$(date +%F_%H-%M-%S).mp4"

geom=""
if [ "$mode" = "area" ]; then
    geom=$(slurp 2>/dev/null) || exit 0   # Esc during selection
fi

if [ -n "$geom" ]; then
    wf-recorder -g "$geom" -f "$DEST" >/dev/null 2>&1 &
else
    wf-recorder -f "$DEST" >/dev/null 2>&1 &
fi

# Let wf-recorder start before announcing: if it fails (output busy, no
# encoder), it dies within a second and the notification would be wrong.
sleep 1
if pgrep -x wf-recorder >/dev/null 2>&1; then
    notify "$(t 'En cours, même raccourci pour arrêter' 'Recording, same shortcut to stop')"
else
    notify "$(t 'Échec du démarrage de wf-recorder' 'wf-recorder failed to start')"
fi
