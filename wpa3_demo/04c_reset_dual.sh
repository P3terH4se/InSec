#!/usr/bin/env bash
# STAGE 4c — Client-Profil zurueck auf DUAL (SAE WPA-PSK) + BSSID-Pin loesen
#
# Ausgelagert aus 04_downgrade.sh: setzt das Client-Profil wieder auf dual
# (akzeptiert SAE UND WPA2) und entfernt den Rogue-BSSID-Pin. Damit startet
# der naechste Stage (05_pmf_contrast.sh) sauber bei der Baseline.
#
# Wann ausfuehren:
#   - Nach 04_downgrade.sh (und optional 04b_deauth_wpa2.sh), BEVOR Stage 5 laeuft.
#   - Ohne dieses Zuruecksetzen bliebe der Client reines WPA2 am Rogue.
#
# Hinweis: Dieses Skript aendert nur das laufende wpa_supplicant-Profil im
# Client-Namespace. Es startet den Client NICHT neu (das macht 03/05 selbst).
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 4c — Reset client profile back to dual (SAE WPA-PSK)"

# Netzwerk-ID fuer unsere SSID ermitteln (wie in 04_downgrade.sh).
NETID=$(ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" list_networks 2>/dev/null \
        | awk 'NR>1 && $2=="'"$SSID"'"{print $1; exit}')
[[ -n "${NETID:-}" ]] || NETID=0
echo "[*] Using network ID $NETID for SSID '$SSID'."
echo

echo "[*] Client status BEFORE the reset:"
client_status
echo

echo "[*] Resetting client profile to dual (SAE WPA-PSK) and releasing BSSID pin ..."
ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" set_network "$NETID" key_mgmt SAE WPA-PSK >/dev/null 2>&1 || true
ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" set_network "$NETID" ieee80211w 1 >/dev/null 2>&1 || true
ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" set_network "$NETID" bssid "00:00:00:00:00:00" >/dev/null 2>&1 || true
ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" bssid_ignore clear >/dev/null 2>&1 \
  || ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" blacklist clear >/dev/null 2>&1 || true
echo

echo "[+] Profile reset. The dual client now accepts SAE + WPA2 again."
echo "    (For a clean SAE baseline, 05_pmf_contrast.sh restarts the client anyway"
echo "     with client_sae.conf; alternatively 03_baseline_sae.sh for the dual client.)"
echo
echo "    Continue with: sudo ./05_pmf_contrast.sh   (defense contrast)"
