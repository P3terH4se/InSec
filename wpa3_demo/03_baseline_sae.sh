#!/usr/bin/env bash
# STAGE 3 — Baseline: Client connects via WPA3-SAE to the legitimate AP
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 3 — Baseline (Akt 2, Teil 1): Client verbindet per WPA3-SAE"

# Terminate any old client instance
pkill -f "wpa_supplicant.*-i *$IF_CLI" 2>/dev/null || true
sleep 1

echo "[*] Starte Client (dual-faehig, bevorzugt SAE) ..."
ip netns exec "$NS_CLI" wpa_supplicant -B -i "$IF_CLI" \
    -c "$DEMO_DIR/client_dual.conf" -f "$RUN_DIR/wpa_client.log"

echo "[*] Warte auf Verbindung ..."
for i in $(seq 1 15); do
  state=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
  [[ "$state" == "COMPLETED" ]] && break
  sleep 1
done

echo
echo "[+] Client-Status:"
client_status
echo
km=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^key_mgmt=//p')
if [[ "$km" == SAE* ]]; then
  echo "[+] ERWARTET: key_mgmt=SAE  ->  Client ist per WPA3 verbunden (Baseline)."
else
  echo "[!] key_mgmt=$km (erwartet SAE). Pruefe hostapd-Version/SAE-Support."
fi
echo
echo "    Weiter mit: sudo ./04_downgrade.sh"
