#!/usr/bin/env bash
# STAGE 6 — Passive Auswertung (Akt 1) + Downgrade-Beweis aus den Mitschnitten
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

banner "STAGE 6 — Auswertung der Mitschnitte (RSNE/AKM, Handshakes, Deauths)"

for f in "$CAP_CH1" "$CAP_CH6"; do
  [[ -f "$f" ]] || echo "[!] Mitschnitt fehlt: $f (Stage 2 laufen lassen?)"
done

echo
echo "### AKT 1 — Protokollzustand aus BEACONS beweisen (Ziel-AP, Kanal $CH_TARGET)"
echo "    AKM-Typ:  2 = PSK (WPA2),  8 = SAE (WPA3).  Beide vorhanden => Transition Mode."
echo "    mfpc = PMF-faehig, mfpr = PMF-verpflichtend.  mfpc=1/mfpr=0 => PMF OPTIONAL."
echo "-----------------------------------------------------------------------------------"
tshark -r "$CAP_CH1" \
  -Y "wlan.fc.type_subtype==0x08 && wlan.ssid==\"$SSID\"" \
  -T fields -e wlan.bssid -e wlan.ssid \
  -e wlan.rsn.akms.type \
  -e wlan.rsn.capabilities.mfpc -e wlan.rsn.capabilities.mfpr \
  2>/dev/null | sort -u | head -n 5
echo

echo "### AKT 2 — Downgrade-Beweis: AKM im ASSOCIATION REQUEST des Clients"
echo "    Gleiche Client-MAC, aber AKM 8 (SAE) VOR dem Angriff, AKM 2 (PSK) danach."
echo "-----------------------------------------------------------------------------------"
echo "  Vor dem Angriff (Kanal $CH_TARGET, sollte AKM=8 / SAE zeigen):"
tshark -r "$CAP_CH1" \
  -Y "wlan.fc.type_subtype==0x00" \
  -T fields -e wlan.sa -e wlan.rsn.akms.type 2>/dev/null | sort -u | sed 's/^/    /'
echo "  Nach dem Angriff (Kanal $CH_ROGUE, sollte AKM=2 / PSK zeigen):"
tshark -r "$CAP_CH6" \
  -Y "wlan.fc.type_subtype==0x00" \
  -T fields -e wlan.sa -e wlan.rsn.akms.type 2>/dev/null | sort -u | sed 's/^/    /'
echo

echo "### Authentifizierungs-Algorithmus (0 = Open/WPA2, 3 = SAE/WPA3)"
echo "-----------------------------------------------------------------------------------"
echo "  Kanal $CH_TARGET:"
tshark -r "$CAP_CH1" -Y "wlan.fc.type_subtype==0x0b" \
  -T fields -e wlan.sa -e wlan.fixed.auth.alg 2>/dev/null | sort -u | sed 's/^/    /'
echo "  Kanal $CH_ROGUE:"
tshark -r "$CAP_CH6" -Y "wlan.fc.type_subtype==0x0b" \
  -T fields -e wlan.sa -e wlan.fixed.auth.alg 2>/dev/null | sort -u | sed 's/^/    /'
echo

echo "### WPA2 4-Way-Handshake nach dem Downgrade (EAPOL, Kanal $CH_ROGUE)"
echo "-----------------------------------------------------------------------------------"
n=$(tshark -r "$CAP_CH6" -Y "eapol" 2>/dev/null | wc -l)
echo "    EAPOL-Frames auf Kanal $CH_ROGUE: $n  (4 Frames = vollstaendiger Handshake)"
echo

echo "### Gefaelschte Deauth-Frames (subtype 0x0c, Kanal $CH_TARGET)"
echo "-----------------------------------------------------------------------------------"
d=$(tshark -r "$CAP_CH1" -Y "wlan.fc.type_subtype==0x0c" 2>/dev/null | wc -l)
echo "    Deauth-Frames auf Kanal $CH_TARGET: $d"
echo

echo "[i] Fuer die Praesentation: die Mitschnitte in Wireshark oeffnen, auf die"
echo "    Client-MAC filtern, und die 2-3 Schluessel-Frames (Transition-Beacon,"
echo "    Deauth, WPA2-Handshake) stark reingezoomt als Screenshots/Video sichern."
echo
echo "    pcap-Dateien: $CAP_CH1"
echo "                  $CAP_CH6"
