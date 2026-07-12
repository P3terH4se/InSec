#!/usr/bin/env bash
# STAGE 3 — Baseline: Client verbindet sich per WPA3-SAE mit dem legitimen AP
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 3 — Baseline (Act 2, part 1): client connects via WPA3-SAE"

# evtl. alten Client beenden
pkill -f "wpa_supplicant.*-i *$IF_CLI" 2>/dev/null || true
sleep 1

echo "[*] Starting client (dual-capable, prefers SAE) ..."
ip netns exec "$NS_CLI" wpa_supplicant -B -i "$IF_CLI" \
    -c "$DEMO_DIR/client_dual.conf" -f "$RUN_DIR/wpa_client.log"

echo "[*] Waiting for connection ..."
for i in $(seq 1 15); do
  state=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^wpa_state=//p')
  [[ "$state" == "COMPLETED" ]] && break
  sleep 1
done

echo
echo "[+] Client status:"
client_status
echo
km=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null | sed -n 's/^key_mgmt=//p')
if [[ "$km" == SAE* ]]; then
  echo "[+] EXPECTED: key_mgmt=SAE  ->  client is connected via WPA3 (baseline)."
else
  echo "[!] key_mgmt=$km (expected SAE). Check hostapd version / SAE support."
fi
echo
echo "    Continue with: sudo ./04_downgrade.sh"
