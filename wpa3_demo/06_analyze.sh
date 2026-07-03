#!/usr/bin/env bash
# STAGE 6 — Passive analysis (Act 1) + downgrade proof from the captures
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

banner "STAGE 6 — Analysis of the captures (RSNE/AKM, handshakes, deauths)"

for f in "$CAP_CH1" "$CAP_CH6"; do
  [[ -f "$f" ]] || echo "[!] Capture missing: $f (run stage 2?)"
done

echo
echo "### ACT 1 — Prove protocol state from BEACONS (target AP, channel $CH_TARGET)"
echo "    AKM type:  2 = PSK (WPA2),  8 = SAE (WPA3).  Both present => transition mode."
echo "    mfpc = PMF-capable, mfpr = PMF-required.  mfpc=1/mfpr=0 => PMF OPTIONAL."
echo "-----------------------------------------------------------------------------------"
tshark -r "$CAP_CH1" \
  -Y "wlan.fc.type_subtype==0x08 && wlan.ssid==\"$SSID\"" \
  -T fields -e wlan.bssid -e wlan.ssid \
  -e wlan.rsn.akms.type \
  -e wlan.rsn.capabilities.mfpc -e wlan.rsn.capabilities.mfpr \
  2>/dev/null | sort -u | head -n 5
echo

echo "### ACT 2 — Downgrade proof: AKM in the client's ASSOCIATION REQUEST"
echo "    Same client MAC, but AKM 8 (SAE) BEFORE the attack, AKM 2 (PSK) afterwards."
echo "-----------------------------------------------------------------------------------"
echo "  Before the attack (channel $CH_TARGET, should show AKM=8 / SAE):"
tshark -r "$CAP_CH1" \
  -Y "wlan.fc.type_subtype==0x00" \
  -T fields -e wlan.sa -e wlan.rsn.akms.type 2>/dev/null | sort -u | sed 's/^/    /'
echo "  After the attack (channel $CH_ROGUE, should show AKM=2 / PSK):"
tshark -r "$CAP_CH6" \
  -Y "wlan.fc.type_subtype==0x00" \
  -T fields -e wlan.sa -e wlan.rsn.akms.type 2>/dev/null | sort -u | sed 's/^/    /'
echo

echo "### Authentication algorithm (0 = Open/WPA2, 3 = SAE/WPA3)"
echo "-----------------------------------------------------------------------------------"
echo "  Channel $CH_TARGET:"
tshark -r "$CAP_CH1" -Y "wlan.fc.type_subtype==0x0b" \
  -T fields -e wlan.sa -e wlan.fixed.auth.alg 2>/dev/null | sort -u | sed 's/^/    /'
echo "  Channel $CH_ROGUE:"
tshark -r "$CAP_CH6" -Y "wlan.fc.type_subtype==0x0b" \
  -T fields -e wlan.sa -e wlan.fixed.auth.alg 2>/dev/null | sort -u | sed 's/^/    /'
echo

echo "### WPA2 4-way handshake after the downgrade (EAPOL, channel $CH_ROGUE)"
echo "-----------------------------------------------------------------------------------"
n=$(tshark -r "$CAP_CH6" -Y "eapol" 2>/dev/null | wc -l)
echo "    EAPOL frames on channel $CH_ROGUE: $n  (4 frames = complete handshake)"
echo

echo "### Forged deauth frames (subtype 0x0c, channel $CH_TARGET)"
echo "-----------------------------------------------------------------------------------"
d=$(tshark -r "$CAP_CH1" -Y "wlan.fc.type_subtype==0x0c" 2>/dev/null | wc -l)
echo "    Deauth frames on channel $CH_TARGET: $d"
echo

echo "[i] For the presentation: open the captures in Wireshark, filter on the"
echo "    client MAC, and save the 2-3 key frames (transition beacon,"
echo "    deauth, WPA2 handshake) zoomed in as screenshots/video."
echo
echo "    pcap files: $CAP_CH1"
echo "                  $CAP_CH6"
