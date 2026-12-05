#!/usr/bin/env bash
# Module Waybar : adresse IP publique, avec le drapeau du pays de sortie.
#
#   texte   : drapeau + adresse IPv4 (IPv6 s'il n'y a pas d'IPv4)
#   survol  : pour IPv4 et IPv6, adresse, pays, ville, fournisseur
#   clic    : rafraîchir tout de suite
#
# Source : https://get.geojs.io (geojs). ifconfig.co, d'abord utilisé, avait une
# base périmée : une adresse Proton de Zurich (plage revendue par NCR à M247)
# sortait « États-Unis ». geojs, ipinfo et country.is la plaçaient bien en
# Suisse. Interval de 60 s dans la config. tailscale.sh envoie le
# signal du module (RTMIN+17) quand la sortie change : l'adresse suit aussitôt.

set -uo pipefail

case "${1:-status}" in
    refresh)
        pkill -RTMIN+17 waybar 2>/dev/null
        ;;

    status)
        tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
        curl -s -4 --max-time 6 https://get.geojs.io/v1/ip/geo.json > "$tmp/v4" &
        curl -s -6 --max-time 6 https://get.geojs.io/v1/ip/geo.json > "$tmp/v6" &
        wait
        python3 - "$tmp/v4" "$tmp/v6" <<'EOF'
import json, sys

def load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return None

def flag(iso):
    # Drapeau = deux « symboles indicateurs régionaux » (U+1F1E6 = A).
    if not iso or len(iso) != 2:
        return "\U0001F3F3"   # drapeau blanc : pays inconnu
    return "".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in iso.upper())

def block(label, d):
    if not d:
        return f"{label} : aucune"
    return "\n".join([
        f"{label} : {d.get('ip', '?')}",
        f"  Pays : {flag(d.get('country_code'))} {d.get('country', '?')}",
        f"  Ville : {d.get('city') or '?'}",
        f"  Fournisseur : {d.get('organization_name') or '?'} (AS{d.get('asn', '?')})",
    ])

v4, v6 = load(sys.argv[1]), load(sys.argv[2])
main = v4 or v6
if not main:
    print(json.dumps({"text": "\U0001F310 hors ligne", "class": "offline",
                      "tooltip": "Adresse publique introuvable (pas de réseau, ou geojs injoignable)"}))
else:
    print(json.dumps({
        "text": f"{flag(main.get('country_code'))} {main.get('ip')}",
        "class": "online",
        "tooltip": block("IPv4", v4) + "\n\n" + block("IPv6", v6) + "\n\nClic : rafraîchir",
    }, ensure_ascii=False))
EOF
        ;;
esac
