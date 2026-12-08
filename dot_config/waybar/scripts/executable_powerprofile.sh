#!/usr/bin/env bash
# Waybar module: power profile.
#
# Two possible managers depending on the machine, hence two implementations:
#   - tuned (Fedora 41+, where it replaced power-profiles-daemon);
#   - power-profiles-daemon (Debian, Ubuntu and older Fedora).
# The first one found wins. Neither needs root: their polkit rule already
# lets an active local session change profile.
#
#   cycle : next profile (power saver -> balanced -> performance)
#   pick  : choose the profile in rofi
#   status: prints the JSON Waybar expects (icon of the current profile)
#
# tuned profile names differ from power-profiles-daemon ones, and tuned has
# about twenty, most aimed at servers. So we keep a short list and drop at
# run time those the machine lacks: on a laptop without "balanced-battery",
# the cycle falls back cleanly to "balanced".

set -uo pipefail

t() { case ${LANG:-} in fr*) printf %s "$1" ;; *) printf %s "$2" ;; esac; }  # t FRENCH ENGLISH

# From most frugal to most powerful. Missing names are skipped.
TUNED_ORDER=(powersave balanced-battery balanced throughput-performance)
PPD_ORDER=(power-saver balanced performance)

# Nerd Font icons, written as bash $'\uXXXX' escapes: a pasted glyph would
# be invisible while editing and vanish at the first rewrite.
# The bolt (U+F0E7) is left out on purpose: the battery module already uses
# it for charging.
ICON_SAVE=$'\uf06c'    # leaf          -> power saver
ICON_BALANCED=$'\uf24e' # scales       -> balanced
ICON_PERF=$'\uf135'    # rocket        -> performance
ICON_NONE=$'\uf128'    # question mark -> no manager

# The two managers name the same three intents differently, so we map them
# here to one triple: icon, CSS class, shown label.
describe() {
    case "$1" in
        powersave|power-saver)             echo "$ICON_SAVE|powersave|$(t Économie "Power saver")" ;;
        balanced-battery)                  echo "$ICON_BALANCED|balanced|$(t "Équilibre (batterie)" "Balanced (battery)")" ;;
        balanced)                          echo "$ICON_BALANCED|balanced|$(t Équilibre Balanced)" ;;
        performance|throughput-performance) echo "$ICON_PERF|performance|Performance" ;;
        *)                                 echo "$ICON_NONE|absent|$1" ;;
    esac
}

backend() {
    if command -v tuned-adm >/dev/null 2>&1 && tuned-adm active >/dev/null 2>&1; then
        echo tuned
    elif command -v powerprofilesctl >/dev/null 2>&1; then
        echo ppd
    else
        echo none
    fi
}

current() {
    case "$(backend)" in
        tuned) tuned-adm active 2>/dev/null | sed 's/^Current active profile: //' ;;
        ppd)   powerprofilesctl get 2>/dev/null ;;
        *)     echo unknown ;;
    esac
}

# Profiles actually available, in the wanted order.
available() {
    local wanted listed p
    case "$(backend)" in
        tuned)
            listed=$(tuned-adm list 2>/dev/null | sed -n 's/^- \([^ ]*\).*/\1/p')
            wanted=("${TUNED_ORDER[@]}")
            ;;
        ppd)
            listed=$(powerprofilesctl list 2>/dev/null | sed -n 's/^[ *]*\([a-z-]*\):$/\1/p')
            wanted=("${PPD_ORDER[@]}")
            ;;
        *) return 1 ;;
    esac
    for p in "${wanted[@]}"; do
        grep -qx "$p" <<< "$listed" && echo "$p"
    done
}

apply() {
    case "$(backend)" in
        tuned) tuned-adm profile "$1" >/dev/null 2>&1 ;;
        ppd)   powerprofilesctl set "$1" >/dev/null 2>&1 ;;
    esac
}

case "${1:-status}" in
    cycle)
        mapfile -t profiles < <(available)
        if [ "${#profiles[@]}" -lt 2 ]; then
            notify-send -a power "$(t "Profil d'alimentation" "Power profile")" \
                "$(t 'Aucun gestionnaire de profils utilisable' 'No usable profile manager')" 2>/dev/null
            exit 0
        fi

        now=$(current)
        next="${profiles[0]}"
        for i in "${!profiles[@]}"; do
            if [ "${profiles[$i]}" = "$now" ]; then
                next="${profiles[$(( (i + 1) % ${#profiles[@]} ))]}"
                break
            fi
        done

        if apply "$next"; then
            IFS='|' read -r _ _ label <<< "$(describe "$next")"
            notify-send -a power "$(t "Profil d'alimentation" "Power profile")" "$label" 2>/dev/null
        else
            notify-send -a power "$(t "Profil d'alimentation" "Power profile")" \
                "$(t "Échec du passage à $next" "Failed to switch to $next")" 2>/dev/null
        fi
        # Refresh the icon now, without waiting for the interval.
        pkill -RTMIN+11 waybar 2>/dev/null
        ;;

    pick)
        # rofi list of available profiles ("…" menu, see menu.sh).
        now=$(current)
        rows=""
        while read -r p; do
            IFS='|' read -r _ _ label <<< "$(describe "$p")"
            mark="  "; [ "$p" = "$now" ] && mark="● "
            rows+="$mark$label|$p"$'\n'
        done < <(available)
        [ -n "$rows" ] || exit 0
        choice=$(printf '%s' "$rows" | cut -d'|' -f1 | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "$(t Alimentation Power)") || exit 0
        target=$(printf '%s' "$rows" | grep -F -m1 "$choice|" | cut -d'|' -f2)
        [ -n "$target" ] || exit 0
        IFS='|' read -r _ _ label <<< "$(describe "$target")"
        if apply "$target"; then
            notify-send -a power "$(t "Profil d'alimentation" "Power profile")" "$label" 2>/dev/null
        else
            notify-send -a power "$(t "Profil d'alimentation" "Power profile")" "$(t "Échec du passage à $target" "Failed to switch to $target")" 2>/dev/null
        fi
        pkill -RTMIN+11 waybar 2>/dev/null
        ;;

    status)
        if [ "$(backend)" = none ]; then
            printf '{"text":"%s","class":"absent","tooltip":"%s"}\n' \
                "$ICON_NONE" "$(t "Aucun gestionnaire de profils d'alimentation" 'No power profile manager')"
            exit 0
        fi
        IFS='|' read -r icon class label <<< "$(describe "$(current)")"
        printf '{"text":"%s","class":"%s","tooltip":"%s %s\\n%s"}\n' \
            "$icon" "$class" "$(t 'Alimentation :' 'Power:')" "$label" "$(t 'Clic : profil suivant' 'Click: next profile')"
        ;;
esac
