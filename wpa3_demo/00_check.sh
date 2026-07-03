#!/usr/bin/env bash
# STAGE 0 — Check prerequisites (does not change anything on the system)
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

banner "STAGE 0 — Voraussetzungs-Check"

ok=1

echo "[*] Benoetigte Programme:"
for t in iw ip modprobe rfkill hostapd wpa_supplicant wpa_cli aireplay-ng tshark; do
  if have "$t"; then
    printf "    [ok]   %s\n" "$t"
  else
    printf "    [FEHLT]%s\n" " $t"
    ok=0
  fi
done

echo
echo "[*] Kernel-Modul mac80211_hwsim verfuegbar?"
if modinfo mac80211_hwsim >/dev/null 2>&1; then
  echo "    [ok]   mac80211_hwsim ist installiert"
else
  echo "    [FEHLT] mac80211_hwsim (Paket: linux-modules-extra-\$(uname -r))"
  ok=0
fi

echo
echo "[*] Versions-Hinweise (SAE/PMF brauchen aktuelle Versionen):"
hostapd -v 2>&1 | head -n1 | sed 's/^/    hostapd: /' || true
wpa_supplicant -v 2>&1 | head -n1 | sed 's/^/    wpa_supplicant: /' || true
echo "    -> Empfohlen: hostapd/wpa_supplicant >= 2.10 fuer stabiles SAE + Transition Mode."

echo
if [[ "$ok" -eq 1 ]]; then
  echo "[+] Alle Voraussetzungen erfuellt. Weiter mit: sudo ./01_setup.sh"
else
  echo "[!] Es fehlt etwas (siehe oben). Auf Debian/Ubuntu z.B.:"
  echo "    sudo apt install iw wireless-tools rfkill hostapd wpasupplicant \\"
  echo "                     aircrack-ng tshark linux-modules-extra-\$(uname -r)"
fi
