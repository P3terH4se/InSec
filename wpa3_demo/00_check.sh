#!/usr/bin/env bash
# STAGE 0 — Check prerequisites (does not change anything on the system)
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

banner "STAGE 0 — Prerequisite check"

ok=1

echo "[*] Required programs:"
for t in iw ip modprobe rfkill hostapd wpa_supplicant wpa_cli aireplay-ng tshark; do
  if have "$t"; then
    printf "    [ok]   %s\n" "$t"
  else
    printf "    [MISSING]%s\n" " $t"
    ok=0
  fi
done

echo
echo "[*] Kernel module mac80211_hwsim available?"
if modinfo mac80211_hwsim >/dev/null 2>&1; then
  echo "    [ok]   mac80211_hwsim is installed"
else
  echo "    [MISSING] mac80211_hwsim (package: linux-modules-extra-\$(uname -r))"
  ok=0
fi

echo
echo "[*] Version notes (SAE/PMF need up-to-date versions):"
hostapd -v 2>&1 | head -n1 | sed 's/^/    hostapd: /' || true
wpa_supplicant -v 2>&1 | head -n1 | sed 's/^/    wpa_supplicant: /' || true
echo "    -> Recommended: hostapd/wpa_supplicant >= 2.10 for stable SAE + transition mode."

echo
if [[ "$ok" -eq 1 ]]; then
  echo "[+] All prerequisites met. Continue with: sudo ./01_setup.sh"
else
  echo "[!] Something is missing (see above). On Debian/Ubuntu e.g.:"
  echo "    sudo apt install iw wireless-tools rfkill hostapd wpasupplicant \\"
  echo "                     aircrack-ng tshark linux-modules-extra-\$(uname -r)"
fi
