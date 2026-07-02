#!/usr/bin/env bash
# STAGE 5 — Verteidigung (Akt 3): derselbe Angriff gegen einen PMF-Client
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 5 — Verteidigung: Deauth gegen SAE+PMF-Client laeuft ins Leere"

TGT_BSSID=$(mac_in_ns "$NS_TGT" "$IF_TGT")
CLI_MAC=$(mac_in_ns "$NS_CLI" "$IF_CLI")

echo "[*] Starte Client neu als GEHAERTET (nur SAE, PMF verpflichtend) ..."
pkill -f "wpa_supplicant.*-i *$IF_CLI" 2>/dev/null || true
sleep 1
ip netns exec "$NS_CLI" wpa_supplicant -B -i "$IF_CLI" \
    -c "$DEMO_DIR/client_sae.conf" -f "$RUN_DIR/wpa_client_sae.log"

echo "[*] Warte auf WPA3-Verbindung ..."
for i in $(seq 1 15); do
  state=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
  [[ "$state" == "COMPLETED" ]] && break
  sleep 1
done
echo "[*] Verbunden als:"
client_status
bssid_before=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^bssid=//p')
echo

echo "[*] Feuere dieselben gefaelschten Deauth-Frames wie beim Angriff ..."
ip netns exec "$NS_ATK" aireplay-ng --deauth 10 \
    -a "$TGT_BSSID" -c "$CLI_MAC" \
    -D --ignore-negative-one "$IF_MON1" || true
sleep 3

echo
echo "[+] Client-Status NACH dem Deauth:"
client_status
bssid_after=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^bssid=//p')
state_after=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
echo
if [[ "$state_after" == "COMPLETED" && "${bssid_after,,}" == "${bssid_before,,}" ]]; then
  echo "[+] VERTEIDIGUNG WIRKT: Client blieb verbunden (gleicher BSSID)."
  echo "    PMF (802.11w) verwirft die unauthentifizierten Deauth-Frames -> kein Downgrade."
else
  echo "[i] Client-Zustand veraendert (state=$state_after). PMF-Verhalten haengt von"
  echo "    Treiber/Version ab; ggf. sae_require_mfp / ieee80211w=2 pruefen."
fi
echo
echo "    Danach Auswertung: sudo ./06_analyze.sh"
echo "    Hinweis: Das OS-seitige Downgrade-Caching echter Geraete (iPhone/Android)"
echo "    laesst sich nur mit echter Hardware zeigen — siehe README, Akt 3."
