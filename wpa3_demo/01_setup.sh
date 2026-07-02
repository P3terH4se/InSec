#!/usr/bin/env bash
# STAGE 1 — mac80211_hwsim laden, Namespaces bauen, Radios verteilen
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 1 — Simulations-Labor aufbauen (SIMULATION, kein echtes Funk)"

mkdir -p "$RUN_DIR"
rfkill unblock all 2>/dev/null || true

# Dienste stoppen, die die virtuellen Radios sonst "kapern" wuerden.
# Auf einer isolierten Lab-Maschine unproblematisch.
echo "[*] Stoppe NetworkManager (falls aktiv) ..."
systemctl stop NetworkManager 2>/dev/null || true

echo "[*] Lade mac80211_hwsim neu ($NUM_RADIOS virtuelle Radios) ..."
modprobe -r mac80211_hwsim 2>/dev/null || true
modprobe mac80211_hwsim radios="$NUM_RADIOS"
sleep 1

mapfile -t PHYS < <(hwsim_phys)
if [[ ${#PHYS[@]} -lt 5 ]]; then
  echo "[!] Erwartet >= 5 hwsim-phys, gefunden: ${#PHYS[@]} (${PHYS[*]:-keine})"
  echo "    Tipp: laeuft evtl. noch eine alte Instanz? -> ./99_teardown.sh"
  exit 1
fi
echo "[*] Gefundene hwsim-phys: ${PHYS[*]}"

# Namespaces anlegen
for ns in "$NS_TGT" "$NS_ROGUE" "$NS_CLI" "$NS_ATK"; do
  ip netns add "$ns" 2>/dev/null || true
done

# Radios den Namespaces zuweisen (2x fuer den Angreifer: zwei Monitore)
echo "[*] Verteile Radios auf Namespaces ..."
iw phy "${PHYS[0]}" set netns name "$NS_TGT"
iw phy "${PHYS[1]}" set netns name "$NS_ROGUE"
iw phy "${PHYS[2]}" set netns name "$NS_CLI"
iw phy "${PHYS[3]}" set netns name "$NS_ATK"
iw phy "${PHYS[4]}" set netns name "$NS_ATK"
sleep 1

# Einzel-Interface in einem NS umbenennen
rename_single(){
  local ns="$1" new="$2" cur
  cur="$(first_wlan_in_ns "$ns")"
  [[ -n "$cur" ]] || { echo "[!] Kein wlan* in $ns gefunden"; exit 1; }
  ip netns exec "$ns" ip link set "$cur" down
  ip netns exec "$ns" ip link set "$cur" name "$new"
}

rename_single "$NS_TGT"   "$IF_TGT"
rename_single "$NS_ROGUE" "$IF_ROGUE"
rename_single "$NS_CLI"   "$IF_CLI"

# Angreifer-NS hat ZWEI wlan-Interfaces -> beide umbenennen
echo "[*] Richte zwei Monitor-Interfaces beim Angreifer ein ..."
mapfile -t AIF < <(ip netns exec "$NS_ATK" sh -c 'ls /sys/class/net | grep -E "^wlan" | sort -V')
if [[ ${#AIF[@]} -lt 2 ]]; then
  echo "[!] Erwartet 2 Interfaces im Angreifer-NS, gefunden: ${#AIF[@]}"
  exit 1
fi
ip netns exec "$NS_ATK" ip link set "${AIF[0]}" down
ip netns exec "$NS_ATK" ip link set "${AIF[0]}" name "$IF_MON1"
ip netns exec "$NS_ATK" ip link set "${AIF[1]}" down
ip netns exec "$NS_ATK" ip link set "${AIF[1]}" name "$IF_MON2"

# Regulatory Domain (fuer 2.4 GHz Kanaele 1/6 unkritisch)
iw reg set "$COUNTRY" 2>/dev/null || true

# Monitore aktivieren und auf die richtigen Kanaele setzen
echo "[*] Aktiviere Monitor 1 (Kanal $CH_TARGET) und Monitor 2 (Kanal $CH_ROGUE) ..."
ip netns exec "$NS_ATK" iw dev "$IF_MON1" set type monitor
ip netns exec "$NS_ATK" ip link set "$IF_MON1" up
ip netns exec "$NS_ATK" iw dev "$IF_MON1" set channel "$CH_TARGET"

ip netns exec "$NS_ATK" iw dev "$IF_MON2" set type monitor
ip netns exec "$NS_ATK" ip link set "$IF_MON2" up
ip netns exec "$NS_ATK" iw dev "$IF_MON2" set channel "$CH_ROGUE"

echo
echo "[+] Labor steht:"
echo "    $NS_TGT/$IF_TGT      -> legitimer Transition-AP (Kanal $CH_TARGET)"
echo "    $NS_ROGUE/$IF_ROGUE  -> Rogue-AP nur WPA2 (Kanal $CH_ROGUE)"
echo "    $NS_CLI/$IF_CLI      -> Test-Client"
echo "    $NS_ATK/$IF_MON1     -> Monitor+Injection (Kanal $CH_TARGET)"
echo "    $NS_ATK/$IF_MON2     -> Monitor (Kanal $CH_ROGUE)"
echo
echo "    Weiter mit: sudo ./02_start_aps.sh"
