#!/usr/bin/env bash
# Module Waybar : profil d alimentation.
#
# Deux gestionnaires possibles selon la machine, d ou la double implementation :
#   - tuned (Fedora 41+, ou il a remplace power-profiles-daemon) ;
#   - power-profiles-daemon (Debian et les Fedora anterieures).
# Le premier trouve gagne. Aucun des deux ne demande d elevation : leur regle
# polkit autorise deja une session locale active a changer de profil.
#
#   cycle  : passe au profil suivant (economie -> equilibre -> performance)
#   pick   : choisit le profil dans rofi
#   status : sort le JSON attendu par Waybar (icone du profil courant)
#
# Les noms de profils de tuned ne sont pas ceux de power-profiles-daemon, et
# tuned en expose une vingtaine dont la plupart visent des serveurs. On ne
# retient donc qu une liste courte, et on ecarte a l execution ceux que la
# machine ne propose pas : sur un portable sans "balanced-battery", le cycle se
# rabat proprement sur "balanced".

set -uo pipefail

# Du plus econome au plus performant. Les noms absents sont ignores.
TUNED_ORDER=(powersave balanced-battery balanced throughput-performance)
PPD_ORDER=(power-saver balanced performance)

# Icones Nerd Font, ecrites en echappement bash $'\uXXXX' : un glyphe colle
# serait invisible a l edition et disparaitrait a la premiere reecriture.
# L eclair (U+F0E7) est volontairement ecarte, le module batterie s en sert deja
# pour la charge en cours.
ICON_SAVE=$'\uf06c'    # feuille       -> economie
ICON_BALANCED=$'\uf24e' # balance      -> equilibre
ICON_PERF=$'\uf135'    # fusee         -> performance
ICON_NONE=$'\uf128'    # point d int.  -> aucun gestionnaire

# Les deux gestionnaires nommant differemment les memes trois intentions, on les
# ramene ici a un triplet unique : icone, classe CSS, libelle affiche.
describe() {
    case "$1" in
        powersave|power-saver)             echo "$ICON_SAVE|powersave|Economie" ;;
        balanced-battery)                  echo "$ICON_BALANCED|balanced|Equilibre (batterie)" ;;
        balanced)                          echo "$ICON_BALANCED|balanced|Equilibre" ;;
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
        *)     echo inconnu ;;
    esac
}

# Profils reellement disponibles, dans l ordre voulu.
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
            notify-send -a "Alimentation" "Profil d alimentation" \
                "Aucun gestionnaire de profils utilisable" 2>/dev/null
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
            notify-send -a "Alimentation" "Profil d alimentation" "$label" 2>/dev/null
        else
            notify-send -a "Alimentation" "Profil d alimentation" \
                "Echec du passage a $next" 2>/dev/null
        fi
        # Rafraichissement immediat de l icone, sans attendre l interval.
        pkill -RTMIN+11 waybar 2>/dev/null
        ;;

    pick)
        # Liste rofi des profils disponibles (menu « … », cf. menu.sh).
        now=$(current)
        rows=""
        while read -r p; do
            IFS='|' read -r _ _ label <<< "$(describe "$p")"
            mark="  "; [ "$p" = "$now" ] && mark="● "
            rows+="$mark$label|$p"$'\n'
        done < <(available)
        [ -n "$rows" ] || exit 0
        choice=$(printf '%s' "$rows" | cut -d'|' -f1 | rofi -dmenu -me-select-entry '' -me-accept-entry MousePrimary -i -p "Alimentation") || exit 0
        target=$(printf '%s' "$rows" | grep -F -m1 "$choice|" | cut -d'|' -f2)
        [ -n "$target" ] || exit 0
        IFS='|' read -r _ _ label <<< "$(describe "$target")"
        if apply "$target"; then
            notify-send -a "Alimentation" "Profil d alimentation" "$label" 2>/dev/null
        else
            notify-send -a "Alimentation" "Profil d alimentation" "Echec du passage a $target" 2>/dev/null
        fi
        pkill -RTMIN+11 waybar 2>/dev/null
        ;;

    status)
        if [ "$(backend)" = none ]; then
            printf '{"text":"%s","class":"absent","tooltip":"Aucun gestionnaire de profils d alimentation"}\n' \
                "$ICON_NONE"
            exit 0
        fi
        IFS='|' read -r icon class label <<< "$(describe "$(current)")"
        printf '{"text":"%s","class":"%s","tooltip":"Alimentation : %s\\nClic : profil suivant"}\n' \
            "$icon" "$class" "$label"
        ;;
esac
