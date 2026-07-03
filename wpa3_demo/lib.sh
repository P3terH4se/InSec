#!/usr/bin/env bash
# =============================================================================
# lib.sh  —  Shared configuration & helper functions
# WPA3/WPA2 transition-mode downgrade — PURE SIMULATION with mac80211_hwsim.
#
# IMPORTANT: hwsim creates VIRTUAL radio cards that only "hear" each other
# within the same kernel. NO real radio signal is transmitted. No real network,
# no real device in the surroundings can be affected.
# =============================================================================

# ---- Freely adjustable parameters ------------------------------------------
export SSID="DemoTransition"      # identical SSID for legitimate + rogue AP
export PSK="SuperSecret123"       # identical password (min. 8 chars) = the core of the flaw
export CH_TARGET=1                # channel of the legitimate transition-mode AP (2.4 GHz)
export CH_ROGUE=6                 # channel of the rogue AP (different channel, as in the concept)
export COUNTRY="DE"

export NUM_RADIOS=5               # 5 virtual radios: target, rogue, client, Mon1, Mon2

# ---- Namespaces (cleanly separate the control plane from each other) --------
export NS_TGT="ns_target"
export NS_ROGUE="ns_rogue"
export NS_CLI="ns_client"
export NS_ATK="ns_attacker"

# ---- Friendly interface names (each within its own namespace) --------------
export IF_TGT="wtgt"             # legitimate AP (transition mode, PMF optional)
export IF_ROGUE="wrogue"         # rogue AP (WPA2 only, no PMF)
export IF_CLI="wcli"             # test client
export IF_MON1="wmon1"           # monitor on CH_TARGET, also injects the deauths
export IF_MON2="wmon2"           # monitor on CH_ROGUE (captures the WPA2 handshake)

# ---- Runtime paths ----------------------------------------------------------
export RUN_DIR="/tmp/wpa3demo"
export CAP_CH1="${RUN_DIR}/capture_ch${CH_TARGET}.pcapng"
export CAP_CH6="${RUN_DIR}/capture_ch${CH_ROGUE}.pcapng"

# Directory of this script set (so configs are found independently of the CWD)
export DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---- Helpers ----------------------------------------------------------------
need_root(){ [[ ${EUID:-$(id -u)} -eq 0 ]] || { echo "[!] Bitte als root ausfuehren (sudo)."; exit 1; }; }

have(){ command -v "$1" >/dev/null 2>&1; }

banner(){
  echo
  echo "============================================================"
  echo ">>> $*"
  echo "============================================================"
}

# List of the phys created by hwsim (sorted)
hwsim_phys(){
  local p dev
  for p in /sys/class/ieee80211/*; do
    [[ -e "$p" ]] || continue
    dev=$(readlink -f "$p/device" 2>/dev/null || true)
    if [[ "$dev" == *mac80211_hwsim* ]]; then basename "$p"; fi
  done | sort -V
}

# First wlan* interface within a namespace
first_wlan_in_ns(){ ip netns exec "$1" sh -c 'ls /sys/class/net 2>/dev/null | grep -E "^wlan" | head -n1'; }

# Read the MAC address of an interface in a namespace
mac_in_ns(){ ip netns exec "$1" cat "/sys/class/net/$2/address" 2>/dev/null; }

# Status of a wpa_supplicant client (key_mgmt / bssid / wpa_state)
client_status(){
  ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null \
    | grep -E '^(wpa_state|bssid|key_mgmt|ssid)=' || echo "(kein Status)"
}
