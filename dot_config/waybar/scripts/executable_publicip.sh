#!/usr/bin/env bash
# Waybar module: public IP address, with the flag of the exit country.
#
#   text : flag + IPv4 address (IPv6 if there is no IPv4)
#   hover: for IPv4 and IPv6, address, country, city, provider
#   click: refresh now
#
# Source: https://get.geojs.io (geojs). ifconfig.co, used first, had a stale
# database: a Proton address in Zurich (range sold by NCR to M247) came out
# as "United States". geojs, ipinfo and country.is placed it in
# Switzerland. 60 s interval in the config. tailscale.sh sends the module
# signal (RTMIN+17) when the exit changes: the address follows at once.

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
import json, os, sys

FR = os.environ.get("LANG", "").startswith("fr")
def t(fr, en):
    return fr if FR else en

def load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return None

def flag(iso):
    # A flag is two "regional indicator symbols" (U+1F1E6 = A).
    if not iso or len(iso) != 2:
        return "\U0001F3F3"   # white flag: unknown country
    return "".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in iso.upper())

def block(label, d):
    if not d:
        return f"{label}: {t('aucune', 'none')}"
    return "\n".join([
        f"{label}: {d.get('ip', '?')}",
        f"  {t('Pays', 'Country')}: {flag(d.get('country_code'))} {d.get('country', '?')}",
        f"  {t('Ville', 'City')}: {d.get('city') or '?'}",
        f"  {t('Fournisseur', 'Provider')}: {d.get('organization_name') or '?'} (AS{d.get('asn', '?')})",
    ])

v4, v6 = load(sys.argv[1]), load(sys.argv[2])
main = v4 or v6
if not main:
    print(json.dumps({"text": "\U0001F310 " + t("hors ligne", "offline"), "class": "offline",
                      "tooltip": t("Adresse publique introuvable (pas de réseau, ou geojs injoignable)", "Public address not found (no network, or geojs unreachable)")}, ensure_ascii=False))
else:
    print(json.dumps({
        "text": f"{flag(main.get('country_code'))} {main.get('ip')}",
        "class": "online",
        "tooltip": block("IPv4", v4) + "\n\n" + block("IPv6", v6) + "\n\n" + t("Clic : rafraîchir", "Click: refresh"),
    }, ensure_ascii=False))
EOF
        ;;
esac
