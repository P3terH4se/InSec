#!/usr/bin/env bash
# =============================================================================
# lib.sh  —  Gemeinsame Konfiguration & Hilfsfunktionen
# WPA3/WPA2 Transition-Mode Downgrade — REINE SIMULATION mit mac80211_hwsim.
#
# WICHTIG: hwsim erzeugt VIRTUELLE Funkkarten, die sich nur im selben Kernel
# gegenseitig "hoeren". Es wird KEIN echtes Funk gesendet. Kein reales Netz,
# kein reales Geraet in der Umgebung kann beeinflusst werden.
# =============================================================================

# ---- Frei einstellbare Parameter -------------------------------------------
export SSID="DemoTransition"      # identische SSID fuer legitimen + Rogue-AP
export PSK="SuperSecret123"       # identisches Passwort (min. 8 Zeichen) = der Kern der Luecke
export CH_TARGET=1                # Kanal des legitimen Transition-Mode-AP (2.4 GHz)
export CH_ROGUE=6                 # Kanal des Rogue-AP (anderer Kanal, wie im Konzept)
export COUNTRY="DE"

export NUM_RADIOS=5               # 5 virtuelle Radios: Ziel, Rogue, Client, Mon1, Mon2

# ---- Namespaces (trennen die Steuer-Ebene sauber voneinander) ---------------
export NS_TGT="ns_target"
export NS_ROGUE="ns_rogue"
export NS_CLI="ns_client"
export NS_ATK="ns_attacker"

# ---- Freundliche Interface-Namen (jeweils in ihrem Namespace) ---------------
export IF_TGT="wtgt"             # legitimer AP (Transition Mode, PMF optional)
export IF_ROGUE="wrogue"         # Rogue-AP (nur WPA2, kein PMF)
export IF_CLI="wcli"             # Test-Client
export IF_MON1="wmon1"           # Monitor auf CH_TARGET, injiziert auch die Deauths
export IF_MON2="wmon2"           # Monitor auf CH_ROGUE (faengt den WPA2-Handshake)

# ---- Laufzeit-Pfade ---------------------------------------------------------
export RUN_DIR="/tmp/wpa3demo"
export CAP_CH1="${RUN_DIR}/capture_ch${CH_TARGET}.pcapng"
export CAP_CH6="${RUN_DIR}/capture_ch${CH_ROGUE}.pcapng"

# Verzeichnis dieses Skript-Satzes (damit Configs unabhaengig vom CWD gefunden werden)
export DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---- Helfer -----------------------------------------------------------------
need_root(){ [[ ${EUID:-$(id -u)} -eq 0 ]] || { echo "[!] Bitte als root ausfuehren (sudo)."; exit 1; }; }

have(){ command -v "$1" >/dev/null 2>&1; }

banner(){
  echo
  echo "============================================================"
  echo ">>> $*"
  echo "============================================================"
}

# Liste der von hwsim erzeugten phys (sortiert)
hwsim_phys(){
  local p dev
  for p in /sys/class/ieee80211/*; do
    [[ -e "$p" ]] || continue
    dev=$(readlink -f "$p/device" 2>/dev/null || true)
    if [[ "$dev" == *mac80211_hwsim* ]]; then basename "$p"; fi
  done | sort -V
}

# Erstes wlan*-Interface innerhalb eines Namespace
first_wlan_in_ns(){ ip netns exec "$1" sh -c 'ls /sys/class/net 2>/dev/null | grep -E "^wlan" | head -n1'; }

# MAC-Adresse eines Interface in einem Namespace lesen
mac_in_ns(){ ip netns exec "$1" cat "/sys/class/net/$2/address" 2>/dev/null; }

# Status eines wpa_supplicant-Clients (key_mgmt / bssid / wpa_state)
client_status(){
  ip netns exec "$NS_CLI" wpa_cli -i "$IF_CLI" status 2>/dev/null \
    | grep -E '^(wpa_state|bssid|key_mgmt|ssid)=' || echo "(kein Status)"
}
