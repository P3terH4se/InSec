#!/usr/bin/env bash
# STAGE 1 — Load mac80211_hwsim, build namespaces, distribute radios
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 1 — Build the simulation lab (SIMULATION, no real radio)"

mkdir -p "$RUN_DIR"
rfkill unblock all 2>/dev/null || true

# Stop services that would otherwise "hijack" the virtual radios.
# Unproblematic on an isolated lab machine.
echo "[*] Stopping NetworkManager (if active) ..."
systemctl stop NetworkManager 2>/dev/null || true

echo "[*] Reloading mac80211_hwsim ($NUM_RADIOS virtual radios) ..."
modprobe -r mac80211_hwsim 2>/dev/null || true
modprobe mac80211_hwsim radios="$NUM_RADIOS"
sleep 1

mapfile -t PHYS < <(hwsim_phys)
if [[ ${#PHYS[@]} -lt 5 ]]; then
  echo "[!] Expected >= 5 hwsim phys, found: ${#PHYS[@]} (${PHYS[*]:-none})"
  echo "    Tip: is an old instance perhaps still running? -> ./99_teardown.sh"
  exit 1
fi
echo "[*] Found hwsim phys: ${PHYS[*]}"

# Create namespaces
for ns in "$NS_TGT" "$NS_ROGUE" "$NS_CLI" "$NS_ATK"; do
  ip netns add "$ns" 2>/dev/null || true
done

# Assign radios to the namespaces (2x for the attacker: two monitors)
echo "[*] Distributing radios across namespaces ..."
iw phy "${PHYS[0]}" set netns name "$NS_TGT"
iw phy "${PHYS[1]}" set netns name "$NS_ROGUE"
iw phy "${PHYS[2]}" set netns name "$NS_CLI"
iw phy "${PHYS[3]}" set netns name "$NS_ATK"
iw phy "${PHYS[4]}" set netns name "$NS_ATK"
sleep 1

# Rename a single interface within a namespace
rename_single(){
  local ns="$1" new="$2" cur
  cur="$(first_wlan_in_ns "$ns")"
  [[ -n "$cur" ]] || { echo "[!] No wlan* found in $ns"; exit 1; }
  ip netns exec "$ns" ip link set "$cur" down
  ip netns exec "$ns" ip link set "$cur" name "$new"
}

rename_single "$NS_TGT"   "$IF_TGT"
rename_single "$NS_ROGUE" "$IF_ROGUE"
rename_single "$NS_CLI"   "$IF_CLI"

# Attacker namespace has TWO wlan interfaces -> rename both
echo "[*] Setting up two monitor interfaces on the attacker ..."
mapfile -t AIF < <(ip netns exec "$NS_ATK" sh -c 'ls /sys/class/net | grep -E "^wlan" | sort -V')
if [[ ${#AIF[@]} -lt 2 ]]; then
  echo "[!] Expected 2 interfaces in the attacker namespace, found: ${#AIF[@]}"
  exit 1
fi
ip netns exec "$NS_ATK" ip link set "${AIF[0]}" down
ip netns exec "$NS_ATK" ip link set "${AIF[0]}" name "$IF_MON1"
ip netns exec "$NS_ATK" ip link set "${AIF[1]}" down
ip netns exec "$NS_ATK" ip link set "${AIF[1]}" name "$IF_MON2"

# Regulatory domain (uncritical for 2.4 GHz channels 1/6)
iw reg set "$COUNTRY" 2>/dev/null || true

# Activate monitors and set them to the correct channels
echo "[*] Activating monitor 1 (channel $CH_TARGET) and monitor 2 (channel $CH_ROGUE) ..."
ip netns exec "$NS_ATK" iw dev "$IF_MON1" set type monitor
ip netns exec "$NS_ATK" ip link set "$IF_MON1" up
ip netns exec "$NS_ATK" iw dev "$IF_MON1" set channel "$CH_TARGET"

ip netns exec "$NS_ATK" iw dev "$IF_MON2" set type monitor
ip netns exec "$NS_ATK" ip link set "$IF_MON2" up
ip netns exec "$NS_ATK" iw dev "$IF_MON2" set channel "$CH_ROGUE"

echo
echo "[+] Lab is up:"
echo "    $NS_TGT/$IF_TGT      -> legitimate transition AP (channel $CH_TARGET)"
echo "    $NS_ROGUE/$IF_ROGUE  -> rogue AP, WPA2 only (channel $CH_ROGUE)"
echo "    $NS_CLI/$IF_CLI      -> test client"
echo "    $NS_ATK/$IF_MON1     -> monitor+injection (channel $CH_TARGET)"
echo "    $NS_ATK/$IF_MON2     -> monitor (channel $CH_ROGUE)"
echo
echo "    Continue with: sudo ./02_start_aps.sh"
