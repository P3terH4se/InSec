#!/usr/bin/env bash
# STAGE 7b — nur die MITM-Datenebene abbauen (Labor bleibt sonst stehen)
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
need_root

banner "STAGE 7b — Tear down MITM data plane only"

NS_SRV="ns_server"

echo "[*] Stopping dnsmasq / http server ..."
ip netns exec "$NS_ROGUE" pkill dnsmasq 2>/dev/null || true
ip netns exec "$NS_SRV"   pkill -f "http.server" 2>/dev/null || true

echo "[*] Flushing NAT + forwarding on the rogue ..."
ip netns exec "$NS_ROGUE" iptables -t nat -F 2>/dev/null || true
ip netns exec "$NS_ROGUE" sysctl -q -w net.ipv4.ip_forward=0 2>/dev/null || true
ip netns exec "$NS_ROGUE" ip addr del 10.0.0.1/24 dev "$IF_ROGUE" 2>/dev/null || true

echo "[*] Removing veth + server namespace ..."
ip netns exec "$NS_ROGUE" ip link del veth-wan 2>/dev/null || true
ip netns del "$NS_SRV" 2>/dev/null || true

echo "[*] Releasing client DHCP lease ..."
ip netns exec "$NS_CLI" pkill -f "dhclient.*$IF_CLI" 2>/dev/null || true
ip netns exec "$NS_CLI" ip addr flush dev "$IF_CLI" 2>/dev/null || true

echo
echo "[+] MITM data plane removed. Wi-Fi lab (APs/client/captures) still running."
