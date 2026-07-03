#!/usr/bin/env bash
# STAGE 99 — Tear everything down cleanly
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 99 — Tear down the lab"

echo "[*] Terminating processes (hostapd / wpa_supplicant / tshark) ..."
pkill hostapd 2>/dev/null || true
pkill wpa_supplicant 2>/dev/null || true
pkill tshark 2>/dev/null || true
pkill dumpcap 2>/dev/null || true
sleep 1

echo "[*] Deleting namespaces ..."
for ns in "$NS_TGT" "$NS_ROGUE" "$NS_CLI" "$NS_ATK"; do
  ip netns del "$ns" 2>/dev/null || true
done

echo "[*] Unloading mac80211_hwsim ..."
modprobe -r mac80211_hwsim 2>/dev/null || true

echo "[*] Restarting NetworkManager (if present) ..."
systemctl start NetworkManager 2>/dev/null || true

echo
echo "[+] Cleaned up. Captures remain under: $RUN_DIR"
