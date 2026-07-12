#!/usr/bin/env bash
# STAGE 5 — Verteidigung (Akt 3): derselbe Angriff gegen einen PMF-Client
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 5 — Defense: deauth against SAE+PMF client goes nowhere"

TGT_BSSID=$(mac_in_ns "$NS_TGT" "$IF_TGT")
CLI_MAC=$(mac_in_ns "$NS_CLI" "$IF_CLI")

echo "[*] Restarting client as HARDENED (SAE only, PMF mandatory) ..."
pkill -f "wpa_supplicant.*-i *$IF_CLI" 2>/dev/null || true
sleep 1
ip netns exec "$NS_CLI" wpa_supplicant -B -i "$IF_CLI" \
    -c "$DEMO_DIR/client_sae.conf" -f "$RUN_DIR/wpa_client_sae.log"

echo "[*] Waiting for WPA3 connection ..."
for i in $(seq 1 15); do
  state=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
  [[ "$state" == "COMPLETED" ]] && break
  sleep 1
done
echo "[*] Connected as:"
client_status
bssid_before=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^bssid=//p')
echo

echo "[*] Firing the same forged deauth frames as in the attack ..."
ip netns exec "$NS_ATK" aireplay-ng --deauth 10 \
    -a "$TGT_BSSID" -c "$CLI_MAC" \
    -D --ignore-negative-one "$IF_MON1" || true
sleep 3

echo
echo "[+] Client status AFTER the deauth:"
client_status
bssid_after=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^bssid=//p')
state_after=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
echo
if [[ "$state_after" == "COMPLETED" && "${bssid_after,,}" == "${bssid_before,,}" ]]; then
  echo "[+] DEFENSE WORKS: client stayed connected (same BSSID)."
  echo "    PMF (802.11w) discards the unauthenticated deauth frames -> no downgrade."
else
  echo "[i] Client state changed (state=$state_after). PMF behavior depends on"
  echo "    driver/version; check sae_require_mfp / ieee80211w=2 if needed."
fi
echo
echo "    Then analysis: sudo ./06_analyze.sh"
echo "    Note: the OS-side downgrade caching of real devices (iPhone/Android)"
echo "    can only be shown with real hardware — see README, Act 3."
