#!/usr/bin/env bash
# STAGE 99 — Tear everything down cleanly
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 99 — Labor abbauen"

echo "[*] Beende Prozesse (hostapd / wpa_supplicant / tshark) ..."
pkill hostapd 2>/dev/null || true
pkill wpa_supplicant 2>/dev/null || true
pkill tshark 2>/dev/null || true
pkill dumpcap 2>/dev/null || true
sleep 1

echo "[*] Loesche Namespaces ..."
for ns in "$NS_TGT" "$NS_ROGUE" "$NS_CLI" "$NS_ATK"; do
  ip netns del "$ns" 2>/dev/null || true
done

echo "[*] Entlade mac80211_hwsim ..."
modprobe -r mac80211_hwsim 2>/dev/null || true

echo "[*] Starte NetworkManager wieder (falls vorhanden) ..."
systemctl start NetworkManager 2>/dev/null || true

echo
echo "[+] Aufgeraeumt. Mitschnitte bleiben unter: $RUN_DIR"
